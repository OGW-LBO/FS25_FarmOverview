-- Rows of the task list: fields with several steps are one block, everything else a single row.

TaskRows = {}

--- Order of the steps on a field and their names.
TaskRows.STEPS = {
    harvest = { order = 1, "fa_step_harvest", "harvest" },
    withered = { order = 1, "fa_step_withered", "withered" },
    weeds = { order = 2, "fa_step_weeds", "weed control" },
    roll = { order = 3, "fa_step_roll", "rolling" },
    shred = { order = 4, "fa_step_shred", "mulch stubble" },
    plow = { order = 5, "fa_step_plow", "plowing" },
    till = { order = 6, "fa_step_till", "cultivating" },
    lime = { order = 7, "fa_step_lime", "liming" },
    fert = { order = 8, "fa_step_fert", "fertilizing" },
    sow = { order = 9, "fa_step_sow", "sowing" },
    soil = { order = 10, "fa_step_soil", "rest soil" },
}

TaskRows.SECTIONS = {
    { "fa_task_sec_urgent", "URGENT", color = TaskAnalyzer.COL.urgent },
    { "fa_task_sec_soon", "SOON", color = TaskAnalyzer.COL.soon },
    { "fa_task_sec_info", "NOTES", color = TaskAnalyzer.COL.info },
}

local getText, formatText, truncate = OverviewFormat.getText, OverviewFormat.formatText, OverviewFormat.truncate

local function getStepName(task)
    local step = TaskRows.STEPS[task.kind]
    return getText(step[1], step[2])
end

local function getCategoryCell(category)
    local entry = TaskAnalyzer.KATEGORIEN[category]
    return { t = getText(entry.key, entry.fb), col = entry.col }
end

--- Fills numbers with zeros, so field 2 is sorted before field 10.
local function getSortText(task)
    local text = string.gsub(task.text, "%d+", function(number)
        return string.format("%05d", tonumber(number))
    end)
    return string.format("%d:%s", TaskAnalyzer.KATEGORIEN[task.cat].rang, text)
end

--- Returns the blocks of the fields and the other tasks by priority. A block has the highest
--- priority of its steps.
local function getGroups()
    local blocks, blocksByField = { {}, {}, {} }, {}
    local singles = { {}, {}, {} }
    for _, task in ipairs(TaskAnalyzer.tasks) do
        if task.fieldId == nil then
            table.insert(singles[task.prio], task)
        elseif blocksByField[task.fieldId] == nil then
            -- The tasks are sorted by priority, so the first one of a field is the most important.
            local block = { fieldId = task.fieldId, prio = task.prio, steps = { task } }
            blocksByField[task.fieldId] = block
            table.insert(blocks[task.prio], block)
        else
            table.insert(blocksByField[task.fieldId].steps, task)
        end
    end

    for prio = 1, #TaskRows.SECTIONS do
        for _, block in ipairs(blocks[prio]) do
            table.sort(block.steps, function(a, b)
                local orderA, orderB = TaskRows.STEPS[a.kind].order, TaskRows.STEPS[b.kind].order
                if orderA ~= orderB then
                    return orderA < orderB
                end
                return a.text < b.text
            end)
        end
        table.sort(blocks[prio], function(a, b)
            return (tonumber(a.fieldId) or 0) < (tonumber(b.fieldId) or 0)
        end)
        table.sort(singles[prio], function(a, b) return getSortText(a) < getSortText(b) end)
    end
    return blocks, singles
end

--- A closed block shows all steps and the crop to sow, an open one only the next step.
local function createBlockRow(block, isExpanded)
    local title = string.format("%s%s %s", isExpanded and "- " or "+ ", getText("fa_field", "Field"), block.fieldId)
    local detail
    if isExpanded then
        detail = truncate(formatText("fa_task_next", "next: %s", getStepName(block.steps[1])), 34)
    else
        local names, crop = {}, ""
        for _, task in ipairs(block.steps) do
            table.insert(names, getStepName(task))
            if task.kind == "sow" then
                crop = task.detail
            end
        end
        title = string.format("%s: %s", title, table.concat(names, " > "))
        detail = truncate(crop, 34)
    end

    local numSteps = #block.steps
    return { feldBlock = block.fieldId, cells = {
        { t = truncate(title, 58), col = TaskRows.SECTIONS[block.prio].color },
        { t = numSteps == 1 and getText("fa_task_step_one", "1 step") or formatText("fa_task_steps", "%d steps", numSteps),
            col = TaskAnalyzer.COL.white },
        getCategoryCell("field"),
        { t = detail, col = TaskAnalyzer.COL.grey },
        { t = "" },
        { t = "" },
    } }
end

local function createTaskRow(task, step, numSteps)
    local text, detail = truncate(task.text, 52), truncate(task.detail, 34)
    if step ~= nil then
        text = "   " .. text
        local stepText = formatText("fa_task_step_of", "step %d of %d", step, numSteps)
        detail = detail ~= "" and string.format("%s, %s", stepText, detail) or stepText
    end

    local status, playerName = TaskAnalyzer.statusOf(task)
    local statusCell = { t = getText("fa_task_open", "open"), col = TaskAnalyzer.COL.grey }
    if status == "taken" then
        local name = playerName ~= "" and playerName or getText("fa_task_taken", "taken")
        statusCell = { t = truncate(name, 24), col = TaskAnalyzer.COL.taken }
    end
    return { taskKey = task.key, cells = {
        { t = text, col = TaskRows.SECTIONS[task.prio].color },
        { t = task.value, col = TaskAnalyzer.COL.white },
        getCategoryCell(task.cat),
        { t = truncate(detail, 40), col = TaskAnalyzer.COL.grey },
        statusCell,
        { t = "" },
    } }
end

local function addBlock(rows, block, isExpanded)
    table.insert(rows, createBlockRow(block, isExpanded))
    for step, task in ipairs(isExpanded and block.steps or {}) do
        table.insert(rows, createTaskRow(task, step, #block.steps))
    end
end

--- @param expandedFields table? set of the field numbers whose steps are shown
function TaskRows.getRows(expandedFields)
    if #TaskAnalyzer.tasks == 0 then
        return { OverviewFormat.createTextRow(getText("fa_task_none", "Nothing to do."), TaskAnalyzer.COL.green) }
    end

    local rows = { { head = {
        getText("fa_task_h_task", "TASK"), getText("fa_task_h_value", "VALUE"), getText("fa_task_h_area", "AREA"),
        getText("fa_task_h_detail", "DETAIL"), getText("fa_task_h_status", "STATUS"), "",
    } } }
    local blocks, singles = getGroups()
    for prio, section in ipairs(TaskRows.SECTIONS) do
        local numTasks = #singles[prio]
        for _, block in ipairs(blocks[prio]) do
            numTasks = numTasks + #block.steps
        end
        if numTasks > 0 then
            table.insert(rows, { section = string.format("%s (%d)", getText(section[1], section[2]), numTasks),
                col = section.color })
            for _, block in ipairs(blocks[prio]) do
                addBlock(rows, block, expandedFields ~= nil and expandedFields[block.fieldId] == true)
            end
            for _, task in ipairs(singles[prio]) do
                table.insert(rows, createTaskRow(task))
            end
        end
    end
    return rows
end

function TaskRows.getSummaryLine()
    local numOpen, numTaken = 0, 0
    for _, task in ipairs(TaskAnalyzer.tasks) do
        if TaskAnalyzer.statusOf(task) == "taken" then
            numTaken = numTaken + 1
        else
            numOpen = numOpen + 1
        end
    end
    return string.format("%s   |   %s", formatText("fa_task_count", "%d open, %d taken", numOpen, numTaken),
        getText("fa_task_hint", "Click a task to take it over or hand it back."))
end

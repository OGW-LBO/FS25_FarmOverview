-- Collects the tasks of one farm during a calculation.

TaskList = {}
local TaskList_mt = Class(TaskList)

--- Share of the samples of a field from which a job is due, and from which it is done again.
TaskList.DUE_SHARE = 0.4
TaskList.DONE_SHARE = 0.2

--- Tasks that can be turned off in the settings of the server.
TaskList.OPTIONAL_KINDS = {
    weeds = "taskWeeds",
    roll = "taskRoll",
    fert = "taskFert",
    lime = "taskLime",
    plow = "taskPlow",
}

--- @param previousTasks table? tasks of the last calculation of the farm
function TaskList.new(farmId, previousTasks)
    local self = setmetatable({}, TaskList_mt)
    self.farmId = farmId
    self.tasks = {}
    self.currentKeys = {}
    self.previousKeys = {}
    for _, task in ipairs(previousTasks or {}) do
        self.previousKeys[task.key] = true
    end
    return self
end

--- A client only shows the optional tasks after it has received the settings.
function TaskList.getIsEnabled(kind)
    local setting = TaskList.OPTIONAL_KINDS[kind]
    if setting == nil then
        return true
    elseif g_server == nil and not SoilSettings.isReceived then
        return false
    end
    return SoilSettings.values[setting] ~= false
end

function TaskList:getKey(kind, subject)
    return string.format("%d:%s:%s", self.farmId, kind, tostring(subject))
end

--- Adds a task. Every key exists only once, the first task with it is kept.
function TaskList:add(kind, subject, priority, category, text, value, detail)
    local key = self:getKey(kind, subject)
    if not TaskList.getIsEnabled(kind) or self.currentKeys[key] then
        return
    end
    self.currentKeys[key] = true
    table.insert(self.tasks, {
        key = key,
        prio = priority,
        cat = category,
        kind = kind,
        fieldId = category == "field" and tostring(subject) or nil,
        text = text or "",
        value = value or "",
        detail = detail or "",
    })
end

--- Marks a subject as covered by another task, so a takeover of it is kept.
function TaskList:countAs(kind, subject)
    self.currentKeys[self:getKey(kind, subject)] = true
end

--- Returns if enough of a field needs a job. A listed task stays until only a small rest is left.
function TaskList:getIsShareDue(kind, subject, share)
    local isListed = self.previousKeys[self:getKey(kind, subject)]
    return share >= (isListed and TaskList.DONE_SHARE or TaskList.DUE_SHARE)
end

function TaskList:getIsDue(kind, subject, samples, condition)
    return self:getIsShareDue(kind, subject, FieldSampler.getShare(samples, condition))
end

--- Sorts the tasks by priority, category and text.
function TaskList:sort()
    table.sort(self.tasks, function(a, b)
        if a.prio ~= b.prio then
            return a.prio < b.prio
        end
        local rankA, rankB = TaskAnalyzer.KATEGORIEN[a.cat].rang, TaskAnalyzer.KATEGORIEN[b.cat].rang
        if rankA ~= rankB then
            return rankA < rankB
        elseif a.text ~= b.text then
            return a.text < b.text
        end
        return a.key < b.key
    end)
end

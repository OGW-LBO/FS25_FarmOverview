-- Keeps which player has taken over which task. The server decides and saves, clients ask.

TaskState = {}

TaskState.STATUS_OPEN = 0
TaskState.STATUS_TAKEN = 1

--- Takeovers older than this are not saved any more.
TaskState.KEEP_DAYS = 30

--- A task has to be missing this often in a row before its takeover is removed.
TaskState.MAX_MISSES = 2

TaskState.entries = {}
TaskState.misses = {}
TaskState.listeners = {}

--- Entries of the savegame whose barn, production or vehicle has not been found yet.
TaskState.unresolvedItems = {}

function TaskState.today()
    return g_currentMission.environment.currentMonotonicDay or 0
end

function TaskState.localName()
    if g_localPlayer ~= nil and g_localPlayer.getNickname ~= nil then
        local name = g_localPlayer:getNickname()
        if name ~= nil and name ~= "" then
            return name
        end
    end
    return OverviewFormat.getText("fa_task_me", "me")
end

function TaskState.getEffective(key)
    local entry = TaskState.entries[key]
    if entry ~= nil then
        return "taken", entry.who
    end
    return "open", ""
end

function TaskState.apply(key, status, who, day)
    if type(key) ~= "string" or key == "" then
        return
    end

    TaskState.misses[key] = nil
    if status == TaskState.STATUS_TAKEN then
        TaskState.entries[key] = { status = status, who = who or "", day = day or TaskState.today() }
    else
        TaskState.entries[key] = nil
    end
end

local function getBelongsToFarm(key, farmId)
    local prefix = tostring(farmId) .. ":"
    return string.sub(key, 1, #prefix) == prefix
end

--- Returns the entries of one farm as a list.
function TaskState.getItems(farmId)
    local items = {}
    for key, entry in pairs(TaskState.entries) do
        if getBelongsToFarm(key, farmId) then
            table.insert(items, { key = key, status = entry.status, who = entry.who, day = entry.day })
        end
    end
    return items
end

function TaskState.replaceAll(items)
    TaskState.entries = {}
    TaskState.misses = {}
    for _, item in ipairs(items) do
        TaskState.apply(item.key, item.status, item.who, item.day)
    end
end

function TaskState.addListener(callback)
    table.insert(TaskState.listeners, callback)
end

function TaskState.notifyChanged()
    for _, callback in ipairs(TaskState.listeners) do
        callback()
    end
end

--- Takes over a task or hands it back.
function TaskState.cycle(key)
    local status = TaskState.STATUS_TAKEN
    if TaskState.getEffective(key) == "taken" then
        status = TaskState.STATUS_OPEN
    end
    TaskState.request(key, status, TaskState.localName())
end

--- On a client the change is shown at once, the server confirms or corrects it.
function TaskState.request(key, status, who)
    local today = TaskState.today()
    TaskState.apply(key, status, who, today)

    local items = { { key = key, status = status, who = who, day = today } }
    if g_server ~= nil then
        TaskStateEvent.sendToFarm(FieldAnalyzer.getLocalFarmId(), items)
    else
        TaskStateEvent.sendChange(items)
    end
    TaskState.notifyChanged()
end

--- Server: removes the takeovers of tasks that are done.
--- @param currentKeys table set of the keys that are still on the list of the farm
function TaskState.cleanup(currentKeys, farmId)
    if g_server == nil then
        return
    end

    local removed = {}
    for key in pairs(TaskState.entries) do
        if getBelongsToFarm(key, farmId) then
            if currentKeys[key] then
                TaskState.misses[key] = nil
            else
                TaskState.misses[key] = (TaskState.misses[key] or 0) + 1
                if TaskState.misses[key] >= TaskState.MAX_MISSES then
                    table.insert(removed, { key = key, status = TaskState.STATUS_OPEN, who = "", day = 0 })
                end
            end
        end
    end

    if #removed == 0 then
        return
    end
    for _, item in ipairs(removed) do
        TaskState.apply(item.key, item.status)
    end
    TaskStateEvent.sendToFarm(farmId, removed)
    TaskState.notifyChanged()
end

--- Server: assigns the saved takeovers to the objects that have been loaded meanwhile.
function TaskState.resolveSavedItems()
    if #TaskState.unresolvedItems == 0 then
        return
    end

    local remaining = {}
    for _, item in ipairs(TaskState.unresolvedItems) do
        local key = TaskKeys.fromSavegame(item.key)
        if key ~= nil then
            TaskState.apply(key, item.status, item.who, item.day)
        else
            table.insert(remaining, item)
        end
    end
    TaskState.unresolvedItems = remaining
end

function TaskState.writeToXML(xml, base)
    local items = {}
    for key, entry in pairs(TaskState.entries) do
        local savedKey = TaskKeys.toSavegame(key)
        if savedKey ~= nil then
            table.insert(items, { key = savedKey, status = entry.status, who = entry.who, day = entry.day })
        end
    end
    for _, item in ipairs(TaskState.unresolvedItems) do
        table.insert(items, item)
    end
    table.sort(items, function(a, b) return a.key < b.key end)

    local today = TaskState.today()
    local index = 0
    for _, item in ipairs(items) do
        if today - item.day <= TaskState.KEEP_DAYS then
            local path = string.format("%s.task(%d)", base, index)
            setXMLString(xml, path .. "#key", item.key)
            setXMLInt(xml, path .. "#status", item.status)
            setXMLString(xml, path .. "#who", item.who)
            setXMLInt(xml, path .. "#day", item.day)
            index = index + 1
        end
    end
end

function TaskState.readFromXML(xml, base)
    TaskState.entries = {}
    TaskState.misses = {}
    TaskState.unresolvedItems = {}

    local index = 0
    while true do
        local path = string.format("%s.task(%d)", base, index)
        local key = getXMLString(xml, path .. "#key")
        if key == nil then
            break
        end

        local status = getXMLInt(xml, path .. "#status") or TaskState.STATUS_OPEN
        if status == TaskState.STATUS_TAKEN and string.match(key, "^%d+:[%w_]+:.+$") ~= nil then
            table.insert(TaskState.unresolvedItems, { key = key, status = status,
                who = getXMLString(xml, path .. "#who") or "", day = getXMLInt(xml, path .. "#day") or 0 })
        end
        index = index + 1
    end
end

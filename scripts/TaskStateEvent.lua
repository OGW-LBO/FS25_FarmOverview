-- Synchronizes which player has taken over a task.
--   MODE_REQUEST  client to server: requests the complete state
--   MODE_FULL     server to client: complete state, replaces the local one
--   MODE_CHANGE   client to server: requested change, server to the farm: confirmed change

TaskStateEvent = {}
local TaskStateEvent_mt = Class(TaskStateEvent, Event)

InitEventClass(TaskStateEvent, "TaskStateEvent")

TaskStateEvent.MODE_REQUEST = 0
TaskStateEvent.MODE_FULL = 1
TaskStateEvent.MODE_CHANGE = 2

TaskStateEvent.MAX_ITEMS = 2000
TaskStateEvent.MAX_ENTRIES_PER_FARM = 1000
TaskStateEvent.MAX_KEY_LENGTH = 200

function TaskStateEvent.emptyNew()
    return Event.new(TaskStateEvent_mt)
end

function TaskStateEvent.new(mode, items)
    local self = TaskStateEvent.emptyNew()
    self.mode = mode or TaskStateEvent.MODE_REQUEST
    self.items = items or {}
    return self
end

function TaskStateEvent:writeStream(streamId, connection)
    streamWriteUInt8(streamId, self.mode)
    if self.mode == TaskStateEvent.MODE_REQUEST then
        return
    end

    local numItems = math.min(#self.items, TaskStateEvent.MAX_ITEMS)
    streamWriteInt32(streamId, numItems)
    for i = 1, numItems do
        local item = self.items[i]
        streamWriteString(streamId, item.key)
        streamWriteUInt8(streamId, item.status)
        streamWriteString(streamId, item.who or "")
        streamWriteInt32(streamId, item.day or 0)
    end
end

function TaskStateEvent:readStream(streamId, connection)
    self.mode = streamReadUInt8(streamId)
    self.items = {}

    if self.mode ~= TaskStateEvent.MODE_REQUEST then
        local numItems = streamReadInt32(streamId)
        if numItems < 0 or numItems > TaskStateEvent.MAX_ITEMS then
            EventGuard.logRejected("TaskStateEvent", connection, "invalid number of items")
            return
        end

        for i = 1, numItems do
            local item = {}
            item.key = streamReadString(streamId)
            item.status = streamReadUInt8(streamId)
            item.who = streamReadString(streamId)
            item.day = streamReadInt32(streamId)
            self.items[i] = item
        end
    end

    self:run(connection)
end

function TaskStateEvent:run(connection)
    if EventGuard.isFromServer(connection) then
        self:runOnClient()
    elseif self.mode == TaskStateEvent.MODE_REQUEST then
        TaskStateEvent.sendFullState(connection)
    elseif self.mode == TaskStateEvent.MODE_CHANGE then
        self:runChangeOnServer(connection)
    else
        EventGuard.logRejected("TaskStateEvent", connection, "only the server sends the complete state")
    end
end

function TaskStateEvent:runOnClient()
    if self.mode == TaskStateEvent.MODE_FULL then
        TaskState.replaceAll(self.items)
    else
        for _, item in ipairs(self.items) do
            TaskState.apply(item.key, item.status, item.who, item.day)
        end
    end
    TaskState.notifyChanged()
end

local function getIsValidKey(key, farmId)
    return #key <= TaskStateEvent.MAX_KEY_LENGTH
        and string.find(key, "%c") == nil
        and string.match(key, "^(%d+):[%w_]+:.+$") == tostring(farmId)
end

function TaskStateEvent:runChangeOnServer(connection)
    local farmId = EventGuard.getSenderFarmId(connection)
    local senderName = EventGuard.getSenderName(connection)
    local today = TaskState.today()
    local numEntries = farmId ~= nil and #TaskState.getItems(farmId) or 0
    local accepted = {}
    local isRejected = false

    for _, item in ipairs(self.items) do
        local isTakeover = item.status == TaskState.STATUS_TAKEN
        local isNew = TaskState.entries[item.key] == nil
        local isValid = farmId ~= nil and getIsValidKey(item.key, farmId)
        if isTakeover and isNew and numEntries >= TaskStateEvent.MAX_ENTRIES_PER_FARM then
            isValid = false
        end

        if isValid then
            local status = isTakeover and TaskState.STATUS_TAKEN or TaskState.STATUS_OPEN
            local who = isTakeover and senderName or ""
            TaskState.apply(item.key, status, who, today)
            table.insert(accepted, { key = item.key, status = status, who = who, day = today })
            if isTakeover and isNew then
                numEntries = numEntries + 1
            end
        else
            isRejected = true
        end
    end

    if #accepted < #self.items then
        EventGuard.logRejected("TaskStateEvent", connection, "task does not belong to the sender's farm or limit reached")
    end

    if #accepted > 0 then
        TaskStateEvent.sendToFarm(farmId, accepted)
        TaskState.notifyChanged()
    end

    -- The client shows its change before the server confirms it.
    if isRejected then
        TaskStateEvent.sendFullState(connection)
    end
end

--- Server: sends the state of the player's own farm.
function TaskStateEvent.sendFullState(connection)
    local farmId = EventGuard.getSenderFarmId(connection)
    local items = farmId ~= nil and TaskState.getItems(farmId) or {}
    connection:sendEvent(TaskStateEvent.new(TaskStateEvent.MODE_FULL, items))
end

--- Client: requests the complete state from the server.
function TaskStateEvent.request()
    g_client:getServerConnection():sendEvent(TaskStateEvent.new(TaskStateEvent.MODE_REQUEST))
end

--- Client: requests a change from the server.
function TaskStateEvent.sendChange(items)
    g_client:getServerConnection():sendEvent(TaskStateEvent.new(TaskStateEvent.MODE_CHANGE, items))
end

--- Server: sends a confirmed change to the players of the farm.
function TaskStateEvent.sendToFarm(farmId, items)
    FarmSync.sendToFarm(farmId, { TaskStateEvent.new(TaskStateEvent.MODE_CHANGE, items) })
end

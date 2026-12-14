-- Sends the last known fruit of each field of a farm from the server to its players.

FruitMemoryEvent = {}
local FruitMemoryEvent_mt = Class(FruitMemoryEvent, Event)

InitEventClass(FruitMemoryEvent, "FruitMemoryEvent")

function FruitMemoryEvent.emptyNew()
    return Event.new(FruitMemoryEvent_mt)
end

--- @param text string? chunk of the serialized data, nil to request it
--- @param isFirst boolean true if the client has to clear its data first
--- @param isLast boolean true if the data is complete after this chunk
function FruitMemoryEvent.new(text, isFirst, isLast)
    local self = FruitMemoryEvent.emptyNew()
    self.hasData = text ~= nil
    self.text = text or ""
    self.isFirst = isFirst == true
    self.isLast = isLast == true
    return self
end

function FruitMemoryEvent:writeStream(streamId, connection)
    streamWriteBool(streamId, self.hasData)
    if self.hasData then
        streamWriteBool(streamId, self.isFirst)
        streamWriteBool(streamId, self.isLast)
        streamWriteString(streamId, self.text)
    end
end

function FruitMemoryEvent:readStream(streamId, connection)
    self.hasData = streamReadBool(streamId)
    if self.hasData then
        self.isFirst = streamReadBool(streamId)
        self.isLast = streamReadBool(streamId)
        self.text = streamReadString(streamId)
    end
    self:run(connection)
end

function FruitMemoryEvent:run(connection)
    if EventGuard.isFromServer(connection) then
        if self.hasData then
            FruitMemory.applyFromServer(self.text, self.isFirst, self.isLast)
        end
        return
    end

    if self.hasData then
        EventGuard.logRejected("FruitMemoryEvent", connection, "only the server sends the fruit memory")
        return
    end

    FruitMemoryEvent.sendTo(connection)
end

--- Server: creates the events with the data of one farm.
function FruitMemoryEvent.createForFarm(farmId)
    return TextChunks.createEvents(FruitMemoryEvent, FruitMemory.serialize(farmId))
end

--- Server: sends the data of the sender's farm to a single client.
function FruitMemoryEvent.sendTo(connection)
    local farmId = EventGuard.getSenderFarmId(connection)
    if farmId == nil then
        return
    end
    for _, event in ipairs(FruitMemoryEvent.createForFarm(farmId)) do
        connection:sendEvent(event)
    end
end

--- Client: requests the data of the own farm from the server.
function FruitMemoryEvent.request()
    g_client:getServerConnection():sendEvent(FruitMemoryEvent.new(nil, false, false))
end

-- Sends the recommended and planned crop of each field of a farm from the server to its players.

TopCropEvent = {}
local TopCropEvent_mt = Class(TopCropEvent, Event)

InitEventClass(TopCropEvent, "TopCropEvent")

function TopCropEvent.emptyNew()
    return Event.new(TopCropEvent_mt)
end

--- @param text string? chunk of the serialized data, nil to request it
--- @param isFirst boolean true if the client has to clear its data first
--- @param isLast boolean true if the data is complete after this chunk
function TopCropEvent.new(text, isFirst, isLast)
    local self = TopCropEvent.emptyNew()
    self.hasData = text ~= nil
    self.text = text or ""
    self.isFirst = isFirst == true
    self.isLast = isLast == true
    return self
end

function TopCropEvent:writeStream(streamId, connection)
    streamWriteBool(streamId, self.hasData)
    if self.hasData then
        streamWriteBool(streamId, self.isFirst)
        streamWriteBool(streamId, self.isLast)
        streamWriteString(streamId, self.text)
    end
end

function TopCropEvent:readStream(streamId, connection)
    self.hasData = streamReadBool(streamId)
    if self.hasData then
        self.isFirst = streamReadBool(streamId)
        self.isLast = streamReadBool(streamId)
        self.text = streamReadString(streamId)
    end
    self:run(connection)
end

function TopCropEvent:run(connection)
    if EventGuard.isFromServer(connection) then
        if self.hasData then
            CropPlan.applyFromServer(self.text, self.isFirst, self.isLast)
        end
        return
    end

    if self.hasData then
        EventGuard.logRejected("TopCropEvent", connection, "only the server sends crop recommendations")
        return
    end

    TopCropEvent.sendTo(connection)
end

--- Server: creates the events with the data of one farm.
function TopCropEvent.createForFarm(farmId)
    return TextChunks.createEvents(TopCropEvent, CropPlan.serialize(false, farmId))
end

--- Server: sends the data of the sender's farm to a single client.
function TopCropEvent.sendTo(connection)
    local farmId = EventGuard.getSenderFarmId(connection)
    if farmId == nil then
        return
    end
    for _, event in ipairs(TopCropEvent.createForFarm(farmId)) do
        connection:sendEvent(event)
    end
end

--- Client: requests the data of the own farm from the server.
function TopCropEvent.request()
    g_client:getServerConnection():sendEvent(TopCropEvent.new(nil, false, false))
end

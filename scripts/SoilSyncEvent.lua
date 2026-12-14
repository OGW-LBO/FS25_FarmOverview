-- Soil health of the farmlands of a farm. Without data a client requests it,
-- with data the server sends it to the players of the farm.

SoilSyncEvent = {}
local SoilSyncEvent_mt = Class(SoilSyncEvent, Event)

InitEventClass(SoilSyncEvent, "SoilSyncEvent")

function SoilSyncEvent.emptyNew()
    return Event.new(SoilSyncEvent_mt)
end

--- @param entries table? list of { id, health, lastHarvest, phase }, nil to request it
function SoilSyncEvent.new(entries)
    local self = SoilSyncEvent.emptyNew()
    self.entries = entries
    return self
end

function SoilSyncEvent:writeStream(streamId, connection)
    streamWriteBool(streamId, self.entries ~= nil)
    if self.entries ~= nil then
        streamWriteUInt16(streamId, #self.entries)
        for _, entry in ipairs(self.entries) do
            streamWriteInt32(streamId, entry.id)
            streamWriteFloat32(streamId, entry.health)
            streamWriteString(streamId, entry.lastHarvest)
            streamWriteString(streamId, entry.phase)
        end
    end
end

function SoilSyncEvent:readStream(streamId, connection)
    if streamReadBool(streamId) then
        self.entries = {}
        for i = 1, streamReadUInt16(streamId) do
            self.entries[i] = {
                id = streamReadInt32(streamId),
                health = streamReadFloat32(streamId),
                lastHarvest = streamReadString(streamId),
                phase = streamReadString(streamId),
            }
        end
    end
    self:run(connection)
end

function SoilSyncEvent:run(connection)
    if EventGuard.isFromServer(connection) then
        if self.entries ~= nil then
            SoilHealth.applyEntries(self.entries)
        end
        return
    end

    if self.entries ~= nil then
        EventGuard.logRejected("SoilSyncEvent", connection, "only the server sends soil data")
        return
    end

    local farmId = EventGuard.getSenderFarmId(connection)
    if farmId ~= nil then
        connection:sendEvent(SoilSyncEvent.new(SoilHealth.getEntries(farmId)))
    end
end

--- Client: requests the data of the own farm from the server.
function SoilSyncEvent.request()
    g_client:getServerConnection():sendEvent(SoilSyncEvent.new(nil))
end

-- Synchronizes the deselected crops. Without data a client requests the list,
-- with data an admin proposes a new list or the server distributes the valid one.

CropSelectionEvent = {}
local CropSelectionEvent_mt = Class(CropSelectionEvent, Event)

InitEventClass(CropSelectionEvent, "CropSelectionEvent")

function CropSelectionEvent.emptyNew()
    return Event.new(CropSelectionEvent_mt)
end

--- @param hasData boolean true to send the list, false to request it
function CropSelectionEvent.new(hasData)
    local self = CropSelectionEvent.emptyNew()
    self.hasData = hasData == true
    return self
end

function CropSelectionEvent:writeStream(streamId, connection)
    streamWriteBool(streamId, self.hasData)
    if self.hasData then
        streamWriteString(streamId, MapCrops.serializeDisabled())
    end
end

function CropSelectionEvent:readStream(streamId, connection)
    self.hasData = streamReadBool(streamId)
    if self.hasData then
        self.disabledCrops = streamReadString(streamId)
    end
    self:run(connection)
end

function CropSelectionEvent:run(connection)
    if EventGuard.isFromServer(connection) then
        if self.hasData then
            MapCrops.deserializeDisabled(self.disabledCrops)
            FarmCalculation.requestAll()
        end
        return
    end

    if not self.hasData then
        connection:sendEvent(CropSelectionEvent.new(true))
        return
    end

    if not EventGuard.isAdminConnection(connection) then
        EventGuard.logRejected("CropSelectionEvent", connection, "sender is not an admin")
        connection:sendEvent(CropSelectionEvent.new(true))
        return
    end

    MapCrops.deserializeDisabled(EventGuard.filterCropList(self.disabledCrops))
    FarmCalculation.requestAll()
    CropSelectionEvent.broadcast()
end

--- Server: sends the current list to all clients.
function CropSelectionEvent.broadcast()
    g_server:broadcastEvent(CropSelectionEvent.new(true), false)
end

--- Client: requests the list from the server.
function CropSelectionEvent.request()
    g_client:getServerConnection():sendEvent(CropSelectionEvent.new(false))
end

--- Publishes a local change. The server distributes it, a client proposes it to the server.
function CropSelectionEvent.send()
    if g_server ~= nil then
        CropSelectionEvent.broadcast()
    else
        g_client:getServerConnection():sendEvent(CropSelectionEvent.new(true))
    end
end

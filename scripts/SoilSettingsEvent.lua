-- Synchronizes the soil settings. Without data a client requests the current values,
-- with data an admin proposes new values or the server distributes the valid ones.

SoilSettingsEvent = {}
local SoilSettingsEvent_mt = Class(SoilSettingsEvent, Event)

InitEventClass(SoilSettingsEvent, "SoilSettingsEvent")

function SoilSettingsEvent.emptyNew()
    return Event.new(SoilSettingsEvent_mt)
end

--- @param hasData boolean true to send the values, false to request them
function SoilSettingsEvent.new(hasData)
    local self = SoilSettingsEvent.emptyNew()
    self.hasData = hasData == true
    return self
end

function SoilSettingsEvent:writeStream(streamId, connection)
    streamWriteBool(streamId, self.hasData)
    if self.hasData then
        SoilSettings.writeStream(streamId)
    end
end

function SoilSettingsEvent:readStream(streamId, connection)
    self.hasData = streamReadBool(streamId)
    if self.hasData then
        self.values = SoilSettings.readStream(streamId)
    end
    self:run(connection)
end

function SoilSettingsEvent:run(connection)
    if EventGuard.isFromServer(connection) then
        if self.hasData then
            SoilSettings.apply(self.values)
        end
        return
    end

    if not self.hasData then
        connection:sendEvent(SoilSettingsEvent.new(true))
        return
    end

    if not EventGuard.isAdminConnection(connection) then
        EventGuard.logRejected("SoilSettingsEvent", connection, "sender is not an admin")
        connection:sendEvent(SoilSettingsEvent.new(true))
        return
    end

    SoilSettings.apply(SoilSettings.limit(self.values))
    SoilSettings.broadcast()
end

--- Client: requests the settings from the server.
function SoilSettingsEvent.request()
    g_client:getServerConnection():sendEvent(SoilSettingsEvent.new(false))
end

-- Client to server: sets or removes the planned crop of a field.
-- Every player may plan the fields of the own farm. The result returns with TopCropEvent.

PlanCropEvent = {}
local PlanCropEvent_mt = Class(PlanCropEvent, Event)

InitEventClass(PlanCropEvent, "PlanCropEvent")

function PlanCropEvent.emptyNew()
    return Event.new(PlanCropEvent_mt)
end

--- @param fieldId number|string field number
--- @param crop string? fruit type name, nil to remove the plan
function PlanCropEvent.new(fieldId, crop)
    local self = PlanCropEvent.emptyNew()
    self.fieldId = tostring(fieldId or "")
    self.crop = tostring(crop or "")
    return self
end

function PlanCropEvent:writeStream(streamId, connection)
    streamWriteString(streamId, self.fieldId)
    streamWriteString(streamId, self.crop)
end

function PlanCropEvent:readStream(streamId, connection)
    self.fieldId = streamReadString(streamId)
    self.crop = streamReadString(streamId)
    self:run(connection)
end

function PlanCropEvent:run(connection)
    if EventGuard.isFromServer(connection) then
        return
    end

    local farmId = EventGuard.getSenderFarmId(connection)
    local fieldId = EventGuard.getOwnedFieldId(farmId, self.fieldId)
    if fieldId == nil then
        EventGuard.logRejected("PlanCropEvent", connection, "field does not belong to the sender's farm")
        TopCropEvent.sendTo(connection)
        return
    end

    if self.crop ~= "" and not EventGuard.isPlantableCrop(self.crop) then
        EventGuard.logRejected("PlanCropEvent", connection, "crop cannot be sown on this map")
        TopCropEvent.sendTo(connection)
        return
    end

    CropPlan.set(fieldId, self.crop ~= "" and self.crop or nil)
end

--- Client: sends the request to the server.
function PlanCropEvent.send(fieldId, crop)
    g_client:getServerConnection():sendEvent(PlanCropEvent.new(fieldId, crop))
end

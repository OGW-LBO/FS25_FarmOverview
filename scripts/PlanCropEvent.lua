-- PlanCropEvent.lua
-- Ein Client meldet dem Server, welche Saatfrucht er fuer ein Feld festgelegt
-- hat (oder dass der Plan wieder weg soll).
--
-- Nur eine Richtung: Client -> Server. Zurueck geht nichts, denn der Server
-- verteilt seinen Stand ohnehin ueber TopCropEvent, sobald sich etwas aendert
-- (FruchtfolgeAdvisor._topCropsDirty). Zwei Wege fuer dieselbe Sache waeren
-- nur eine Gelegenheit, dass sie auseinanderlaufen.
--
-- Planen darf jeder auf dem Hof. Das ist Arbeitsplanung wie das Uebernehmen
-- einer Aufgabe und keine serverweite Einstellung - anders als die Werte in
-- BodengesundheitCfgEvent, die nur ein Admin aendern darf.

PlanCropEvent = {}
local PlanCropEvent_mt = Class(PlanCropEvent, Event)

InitEventClass(PlanCropEvent, "PlanCropEvent")

function PlanCropEvent.emptyNew()
    return Event.new(PlanCropEvent_mt)
end

--- @param fieldId number|string  Feldnummer
--- @param crop    string|nil     Frucht, oder nil zum Aufheben des Plans
function PlanCropEvent.new(fieldId, crop)
    local self = PlanCropEvent.emptyNew()
    self.fieldId = tostring(fieldId or "")
    self.crop    = tostring(crop or "")
    return self
end

function PlanCropEvent:writeStream(streamId, connection)
    streamWriteString(streamId, self.fieldId)
    streamWriteString(streamId, self.crop)
end

function PlanCropEvent:readStream(streamId, connection)
    self.fieldId = streamReadString(streamId)
    self.crop    = streamReadString(streamId)
    self:run(connection)
end

function PlanCropEvent:run(connection)
    -- connection:getIsServer() == true  -> Empfaenger ist ein Client
    -- connection:getIsServer() == false -> Empfaenger ist der Server
    if connection:getIsServer() then return end
    if g_server == nil then return end
    if FruchtfolgeAdvisor == nil or FruchtfolgeAdvisor.setzePlan == nil then return end

    -- Schluessel wie in applyRemoteTopCrops: Zahl, wenn es eine ist.
    local key = tonumber(self.fieldId) or self.fieldId
    if key == nil or key == "" then return end
    FruchtfolgeAdvisor.setzePlan(key, (self.crop ~= "") and self.crop or nil)
end

local function serverConnection()
    if g_client == nil or g_client.getServerConnection == nil then return nil end
    return g_client:getServerConnection()
end

--- Client: Wunsch an den Server schicken. Auf dem Server selbst wird
--- FruchtfolgeAdvisor.setzePlan direkt gerufen, nicht dieser Weg.
function PlanCropEvent.send(fieldId, crop)
    if g_server ~= nil then return end
    local verbindung = serverConnection()
    if verbindung ~= nil then
        verbindung:sendEvent(PlanCropEvent.new(fieldId, crop))
    end
end

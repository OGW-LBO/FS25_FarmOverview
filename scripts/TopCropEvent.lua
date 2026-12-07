-- TopCropEvent.lua
-- Verteilt die gemerkten Saatfrucht-Empfehlungen des Servers
-- (FruchtfolgeAdvisor.lastTop) an die Clients.
--
-- Warum ueberhaupt: Die Punkte einer Frucht wandern staendig (der Lagerbestand
-- geht in die Bewertung ein), die Empfehlung selbst soll aber stehen bleiben.
-- Darum merkt sich der Mod je Feld, was einmal ermittelt wurde. Fuehrte das
-- jeder Rechner fuer sich, entschied der Zufall: Wer laenger auf dem Server
-- war, hing an seiner gemerkten Frucht; wer spaeter dazukam, sah eine andere.
-- Am 22.11.2026 im Spiel beobachtet - Feld 66 zeigte beim einen Sonnenblumen,
-- beim anderen Triticale, und daraus wurde sogar eine unterschiedliche
-- Schrittfolge (Triticale braucht mehr Stickstoff, also stand dort
-- zusaetzlich "duengen").
--
-- Verbindlich ist deshalb der Server. Er schickt seinen Stand auf Anfrage
-- (sendTo) und von sich aus, sobald sich etwas aendert (broadcast).
--
-- Aufbau und Stueckelung wie FruitMemoryEvent.

TopCropEvent = {}
local TopCropEvent_mt = Class(TopCropEvent, Event)

InitEventClass(TopCropEvent, "TopCropEvent")

TopCropEvent.STUECK_ZEICHEN = 800

function TopCropEvent.emptyNew()
    return Event.new(TopCropEvent_mt)
end

--- @param text string|nil   Teilstueck des Gedaechtnis-Strings (nil = Anfrage)
--- @param erstes boolean    true = Client leert sein Gedaechtnis vorher
--- @param letztes boolean   true = Client uebernimmt nach diesem Stueck
function TopCropEvent.new(text, erstes, letztes)
    local self = TopCropEvent.emptyNew()
    self.hasData = (text ~= nil)
    self.text    = text or ""
    self.erstes  = (erstes == true)
    self.letztes = (letztes == true)
    return self
end

function TopCropEvent:writeStream(streamId, connection)
    streamWriteBool(streamId, self.hasData)
    if self.hasData then
        streamWriteBool(streamId, self.erstes)
        streamWriteBool(streamId, self.letztes)
        streamWriteString(streamId, self.text)
    end
end

function TopCropEvent:readStream(streamId, connection)
    self.hasData = streamReadBool(streamId)
    if self.hasData then
        self.erstes  = streamReadBool(streamId)
        self.letztes = streamReadBool(streamId)
        self.text    = streamReadString(streamId)
        if FruchtfolgeAdvisor ~= nil and FruchtfolgeAdvisor.applyRemoteTopCrops ~= nil then
            FruchtfolgeAdvisor.applyRemoteTopCrops(self.text, self.erstes, self.letztes)
        end
    end
    self:run(connection)
end

function TopCropEvent:run(connection)
    -- connection:getIsServer() == true  -> Empfaenger ist ein Client
    -- connection:getIsServer() == false -> Empfaenger ist der Server
    local empfaengerIstClient = connection:getIsServer()
    if not self.hasData and not empfaengerIstClient and g_server ~= nil then
        TopCropEvent.sendTo(connection)
    end
end

local function serverConnection()
    if g_client == nil or g_client.getServerConnection == nil then return nil end
    return g_client:getServerConnection()
end

-- Eigenen Stand in Stuecke schneiden. Getrennt wird am Semikolon, damit kein
-- Eintrag zerschnitten wird.
local function stuecke()
    if FruchtfolgeAdvisor == nil or FruchtfolgeAdvisor.serializeTopCrops == nil then
        return nil
    end
    local text = FruchtfolgeAdvisor.serializeTopCrops() or ""
    local grenze = TopCropEvent.STUECK_ZEICHEN
    local out = {}
    while #text > grenze do
        local schnitt = nil
        for i = grenze, 1, -1 do
            if string.sub(text, i, i) == ";" then schnitt = i break end
        end
        if schnitt == nil then schnitt = grenze end
        out[#out + 1] = string.sub(text, 1, schnitt)
        text = string.sub(text, schnitt + 1)
    end
    out[#out + 1] = text
    return out
end

-- Server: eigenen Stand an EINE Verbindung schicken (Antwort auf eine Anfrage).
function TopCropEvent.sendTo(connection)
    if connection == nil or connection.sendEvent == nil then return end
    local teile = stuecke()
    if teile == nil then return end
    for i, stueck in ipairs(teile) do
        connection:sendEvent(TopCropEvent.new(stueck, i == 1, i == #teile))
    end
end

-- Server: Stand an ALLE Clients verteilen.
-- Frueher gab es das nicht: der Client fragte beim Beitreten und bei jedem
-- Oeffnen der Seite nach, das galt als genug. Seit die Empfehlung festgenagelt
-- ist, ist sie aber eine verbindliche Angabe und nicht mehr eine Momentaufnahme
-- - wechselt sie durch Aussaat oder Ernte, muss das sofort bei allen ankommen,
-- sonst arbeiten zwei Spieler nach verschiedenen Zetteln. Gesendet wird nur bei
-- echter Aenderung (FruchtfolgeAdvisor._topCropsDirty), also selten.
function TopCropEvent.broadcast()
    if g_server == nil or g_server.broadcastEvent == nil then return end
    local teile = stuecke()
    if teile == nil then return end
    for i, stueck in ipairs(teile) do
        g_server:broadcastEvent(TopCropEvent.new(stueck, i == 1, i == #teile), false)
    end
end

-- Client: Stand beim Server anfragen (beim Beitreten und beim Oeffnen der
-- Seite). Der Server schickt ausserdem von sich aus, wenn sich etwas aendert.
function TopCropEvent.request()
    if g_server ~= nil then return end
    local verbindung = serverConnection()
    if verbindung ~= nil then
        verbindung:sendEvent(TopCropEvent.new(nil, false, false))
    end
end

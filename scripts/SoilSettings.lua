-- Settings of the soil health and of the field tasks. They apply to the whole server.

SoilSettings = {}

SoilSettings.PRESET_CUSTOM = "custom"
SoilSettings.PRESET_DEFAULT = "standard"

--- Written to the stream in this order.
SoilSettings.SWITCHES = {
    "enabled", "affectYield", "hudEnabled",
    "taskWeeds", "taskRoll", "taskFert", "taskLime", "taskPlow",
}
SoilSettings.NUMBERS = { "startHealth", "yieldMin", "yieldMax", "healthScale" }

SoilSettings.PRESETS = {
    arcade = { startHealth = 85, yieldMin = 0.90, yieldMax = 1.08, healthScale = 0.3 },
    standard = { startHealth = 80, yieldMin = 0.80, yieldMax = 1.05, healthScale = 0.5 },
    realistisch = { startHealth = 75, yieldMin = 0.65, yieldMax = 1.05, healthScale = 0.7 },
}

SoilSettings.LIMITS = {
    startHealth = { 0, 100 },
    yieldMin = { 0, 2 },
    yieldMax = { 0, 2 },
    healthScale = { 0, 2 },
}

SoilSettings.values = { preset = SoilSettings.PRESET_DEFAULT }
for _, key in ipairs(SoilSettings.SWITCHES) do
    SoilSettings.values[key] = true
end

--- False on a client until the server has sent its settings.
SoilSettings.isReceived = false

SoilSettings.listeners = {}

local function applyPreset(name)
    for key, value in pairs(SoilSettings.PRESETS[name] or {}) do
        SoilSettings.values[key] = value
    end
end

applyPreset(SoilSettings.PRESET_DEFAULT)

function SoilSettings.addListener(callback)
    table.insert(SoilSettings.listeners, callback)
end

local function notifyListeners()
    for _, callback in ipairs(SoilSettings.listeners) do
        callback()
    end
end

--- Changes a single setting. A changed number ends the preset.
function SoilSettings.set(key, value)
    local values = SoilSettings.values
    local limits = SoilSettings.LIMITS[key]
    if key == "preset" then
        values.preset = value
        applyPreset(value)
    elseif limits ~= nil then
        values[key] = math.min(math.max(value, limits[1]), limits[2])
        values.preset = SoilSettings.PRESET_CUSTOM
    else
        values[key] = value == true
    end
end

--- Distributes a change of the local player. On a client the server decides about it.
function SoilSettings.publish()
    if g_server ~= nil then
        SoilSettings.broadcast()
    else
        g_client:getServerConnection():sendEvent(SoilSettingsEvent.new(true))
    end
    notifyListeners()
end

--- Server: sends the settings to all clients.
function SoilSettings.broadcast()
    g_server:broadcastEvent(SoilSettingsEvent.new(true), false)
end

function SoilSettings.writeStream(streamId)
    local values = SoilSettings.values
    for _, key in ipairs(SoilSettings.SWITCHES) do
        streamWriteBool(streamId, values[key])
    end
    streamWriteString(streamId, values.preset)
    for _, key in ipairs(SoilSettings.NUMBERS) do
        streamWriteFloat32(streamId, values[key])
    end
end

function SoilSettings.readStream(streamId)
    local values = {}
    for _, key in ipairs(SoilSettings.SWITCHES) do
        values[key] = streamReadBool(streamId)
    end
    values.preset = streamReadString(streamId)
    for _, key in ipairs(SoilSettings.NUMBERS) do
        values[key] = streamReadFloat32(streamId)
    end
    return values
end

--- Server: corrects values that cannot be set on the settings page.
function SoilSettings.limit(values)
    if SoilSettings.PRESETS[values.preset] == nil then
        values.preset = SoilSettings.PRESET_CUSTOM
    end
    for key, limits in pairs(SoilSettings.LIMITS) do
        local value = values[key]
        if value ~= value then
            value = SoilSettings.values[key]
        end
        values[key] = math.min(math.max(value, limits[1]), limits[2])
    end
    return values
end

--- Replaces all settings.
function SoilSettings.apply(values)
    for key, value in pairs(values) do
        SoilSettings.values[key] = value
    end
    SoilSettings.isReceived = true
    notifyListeners()
end

function SoilSettings.writeToXML(xml, base)
    local values = SoilSettings.values
    for _, key in ipairs(SoilSettings.SWITCHES) do
        setXMLBool(xml, base .. "#" .. key, values[key])
    end
    setXMLString(xml, base .. "#preset", values.preset)
    for _, key in ipairs(SoilSettings.NUMBERS) do
        setXMLFloat(xml, base .. "#" .. key, values[key])
    end
end

function SoilSettings.readFromXML(xml, base)
    local values = SoilSettings.values
    for _, key in ipairs(SoilSettings.SWITCHES) do
        local value = getXMLBool(xml, base .. "#" .. key)
        if value ~= nil then
            values[key] = value
        end
    end

    local preset = getXMLString(xml, base .. "#preset")
    if preset ~= nil and preset ~= "" then
        values.preset = preset
    end
    if SoilSettings.PRESETS[values.preset] ~= nil then
        applyPreset(values.preset)
    else
        for _, key in ipairs(SoilSettings.NUMBERS) do
            values[key] = getXMLFloat(xml, base .. "#" .. key) or values[key]
        end
    end
end

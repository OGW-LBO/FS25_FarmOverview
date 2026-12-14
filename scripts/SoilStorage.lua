-- Reads and writes the soil health of the savegame.

SoilStorage = {}

local function serializeStates()
    local parts = {}
    for farmlandId, state in pairs(SoilHealth.states) do
        table.insert(parts, string.format("%d=%.1f:%s:%s:%s", farmlandId, state.health,
            state.lastHarvest or "", state.prevHarvest or "", state.phase))
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

local function getValueOrNil(text)
    return text ~= "" and text or nil
end

local function deserializeStates(text)
    SoilHealth.states = {}
    local pattern = "^(%d+)=([%-%d%.]+):([^:]*):([^:]*):(.*)$"
    for entry in string.gmatch(text, "[^;]+") do
        local farmlandId, health, lastHarvest, prevHarvest, phase = string.match(entry, pattern)
        if farmlandId ~= nil then
            SoilHealth.states[tonumber(farmlandId)] = {
                health = tonumber(health) or SoilSettings.values.startHealth,
                lastHarvest = getValueOrNil(lastHarvest),
                prevHarvest = getValueOrNil(prevHarvest),
                phase = getValueOrNil(phase) or SoilHealth.PHASE_EMPTY,
                lastChange = 0,
            }
        end
    end
end

--- The growing crops are stored separately, so older versions can still read the states.
local function serializeSownCrops()
    local parts = {}
    for farmlandId, state in pairs(SoilHealth.states) do
        if state.phase == SoilHealth.PHASE_GROWING and state.growingCrop ~= nil then
            table.insert(parts, string.format("%d=%s:%.1f:%.1f:%d", farmlandId, state.growingCrop,
                state.healthBeforeSowing or state.health, state.lastChange, state.sowingDay or 0))
        end
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

local function deserializeSownCrops(text)
    local pattern = "(%d+)=([^:;]+):([%-%d%.]+):([%-%d%.]+):(%d+)"
    for farmlandId, crop, healthBeforeSowing, lastChange, sowingDay in string.gmatch(text, pattern) do
        local state = SoilHealth.states[tonumber(farmlandId)]
        if state ~= nil and state.phase == SoilHealth.PHASE_GROWING then
            state.growingCrop = crop
            state.healthBeforeSowing = tonumber(healthBeforeSowing)
            state.lastChange = tonumber(lastChange)
            state.sowingDay = tonumber(sowingDay)
        end
    end
end

function SoilStorage.writeToXML(xml, base)
    SoilSettings.writeToXML(xml, base)
    setXMLString(xml, base .. ".states", serializeStates())
    setXMLString(xml, base .. ".sown", serializeSownCrops())
end

function SoilStorage.readFromXML(xml, base)
    SoilSettings.readFromXML(xml, base)
    deserializeStates(getXMLString(xml, base .. ".states") or "")
    deserializeSownCrops(getXMLString(xml, base .. ".sown") or "")
end

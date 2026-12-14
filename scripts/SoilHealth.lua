-- Health of the soil for each farmland. It changes with the crop rotation and scales the yield.
-- The server calculates and saves it, clients only know the farmlands of their own farm.

SoilHealth = {}

SoilHealth.SEND_INTERVAL_MS = 1000
SoilHealth.INITIALIZE_INTERVAL_MS = 4000

SoilHealth.PHASE_EMPTY = "empty"
SoilHealth.PHASE_GROWING = "growing"
SoilHealth.PHASE_HARVESTED = "harvested"

SoilHealth.ARROW_UP = "\226\134\145"
SoilHealth.ARROW_DOWN = "\226\134\147"

--- Change for a growing crop without a known previous crop when the mod is used for the first time.
SoilHealth.INITIAL_EFFECTS = {
    GRASS = 10, MEADOW = 10, FIELDGRASS = 10, ALFALFA = 12, CLOVER = 12,
    SOYBEAN = 8, PEA = 8, GREENBEAN = 8,
    MAIZE = -8, SILAGEMAIZE = -8, SORGHUM = -6,
    POTATO = -10, SUGARBEET = -12, BEETROOT = -10, CARROT = -8, PARSNIP = -8,
    SUNFLOWER = -8, CANOLA = -6,
}

local LEVELS = {
    { 90, "fa_health_verygood", "Very good" },
    { 75, "fa_health_good", "Good" },
    { 55, "fa_health_mid", "Medium" },
    { 35, "fa_health_weak", "Weak" },
    { 0, "fa_health_exhausted", "Exhausted" },
}

--- States by farmland id.
SoilHealth.states = {}

SoilHealth.changedFarmlands = {}
SoilHealth.sendTimer = 0
SoilHealth.initializeTimer = 0
SoilHealth.isInitialized = false

local function limit(health)
    return math.min(math.max(health, 0), 100)
end

local function getFruitName(fruitTypeIndex)
    local fruitType = g_fruitTypeManager:getFruitTypeByIndex(fruitTypeIndex)
    return fruitType ~= nil and string.upper(fruitType.name) or nil
end

--- Returns the state of a farmland and creates it if it is not known yet.
function SoilHealth.getState(farmlandId)
    local state = SoilHealth.states[farmlandId]
    if state == nil then
        state = { health = SoilSettings.values.startHealth, phase = SoilHealth.PHASE_EMPTY, lastChange = 0 }
        SoilHealth.states[farmlandId] = state
    end
    return state
end

function SoilHealth.getYieldFactor(health)
    local values = SoilSettings.values
    return values.yieldMin + (values.yieldMax - values.yieldMin) * limit(health) / 100
end

local function getFarmlandId(field)
    if field.farmland ~= nil then
        return field.farmland.id
    end
    local x, z = field:getCenterOfFieldWorldPosition()
    return x ~= nil and g_farmlandManager:getFarmlandIdAtWorldPosition(x, z) or nil
end

--- Returns the health of a field and its state, which is nil as long as nothing is known.
function SoilHealth.getForField(field)
    local farmlandId = getFarmlandId(field)
    local state = farmlandId ~= nil and SoilHealth.states[farmlandId] or nil
    return state ~= nil and state.health or SoilSettings.values.startHealth, state
end

function SoilHealth.getLevelText(health)
    for _, level in ipairs(LEVELS) do
        if health >= level[1] then
            return OverviewFormat.getText(level[2], level[3])
        end
    end
    return ""
end

function SoilHealth.getTrendArrow(state)
    local change = state ~= nil and state.lastChange or 0
    if change > 0 then
        return SoilHealth.ARROW_UP
    elseif change < 0 then
        return SoilHealth.ARROW_DOWN
    end
    return ""
end

--- Rates the sown crop against the previous ones. Only the last crop sown before a harvest counts, so
--- two machines or a second attempt on the same land do not change the soil more than once.
function SoilHealth.onSow(farmlandId, fruitTypeIndex)
    local crop = getFruitName(fruitTypeIndex)
    if crop == nil then
        return
    end

    local state = SoilHealth.getState(farmlandId)
    if state.phase == SoilHealth.PHASE_GROWING then
        if state.growingCrop == crop then
            return
        elseif state.growingCrop == nil then
            state.growingCrop = crop
            return
        end
        state.health = state.healthBeforeSowing or state.health
    end

    local bonus = CropRotationData.getPFBonus(state.lastHarvest, crop, state.prevHarvest)
    state.healthBeforeSowing = state.health
    state.lastChange = bonus * SoilSettings.values.healthScale
    state.health = limit(state.health + state.lastChange)
    state.growingCrop = crop
    state.sowingDay = g_currentMission.environment.currentMonotonicDay
    state.phase = SoilHealth.PHASE_GROWING
    SoilHealth.changedFarmlands[farmlandId] = true
end

--- Returns true if a combine is still finishing the old crop while the next one is being sown.
local function getIsRemainder(state, crop)
    if state.phase == SoilHealth.PHASE_HARVESTED then
        return state.lastHarvest == crop or state.prevHarvest == crop
    elseif state.phase ~= SoilHealth.PHASE_GROWING or state.lastHarvest ~= crop or state.growingCrop == nil then
        return false
    end
    return state.growingCrop ~= crop or state.sowingDay == g_currentMission.environment.currentMonotonicDay
end

function SoilHealth.onHarvest(farmlandId, fruitTypeIndex)
    local crop = getFruitName(fruitTypeIndex)
    if crop == nil then
        return
    end

    local state = SoilHealth.getState(farmlandId)
    if getIsRemainder(state, crop) then
        return
    end

    state.prevHarvest = state.lastHarvest
    state.lastHarvest = crop
    state.growingCrop = nil
    state.healthBeforeSowing = nil
    state.sowingDay = nil
    state.phase = SoilHealth.PHASE_HARVESTED
    SoilHealth.changedFarmlands[farmlandId] = true
end

local function createEntry(farmlandId)
    local state = SoilHealth.states[farmlandId]
    return { id = farmlandId, health = state.health, lastHarvest = state.lastHarvest or "", phase = state.phase }
end

--- Returns the data of all farmlands of a farm for a SoilSyncEvent.
function SoilHealth.getEntries(farmId)
    local entries = {}
    for farmlandId in pairs(SoilHealth.states) do
        if g_farmlandManager:getFarmlandOwner(farmlandId) == farmId then
            table.insert(entries, createEntry(farmlandId))
        end
    end
    return entries
end

--- Server: sends the changed farmlands to the players of their owners.
local function sendChanges()
    local entriesByFarm = {}
    for farmlandId in pairs(SoilHealth.changedFarmlands) do
        local farmId = g_farmlandManager:getFarmlandOwner(farmlandId) or FarmManager.SPECTATOR_FARM_ID
        entriesByFarm[farmId] = entriesByFarm[farmId] or {}
        table.insert(entriesByFarm[farmId], createEntry(farmlandId))
    end
    SoilHealth.changedFarmlands = {}

    for farmId, entries in pairs(entriesByFarm) do
        FarmSync.sendToFarm(farmId, { SoilSyncEvent.new(entries) })
    end
end

--- Client: takes over the data of the server.
function SoilHealth.applyEntries(entries)
    for _, entry in ipairs(entries) do
        local state = SoilHealth.getState(entry.id)
        state.health = entry.health
        state.lastHarvest = entry.lastHarvest ~= "" and entry.lastHarvest or nil
        state.phase = entry.phase
    end
    FarmSync.notifyChanged()
end

local function initializeField(field)
    local farmlandId = getFarmlandId(field)
    if farmlandId == nil or farmlandId == 0 then
        return
    end

    local state = SoilHealth.states[farmlandId]
    if state ~= nil then
        if state.phase == SoilHealth.PHASE_GROWING and state.growingCrop == nil then
            state.growingCrop = FieldAnalyzer.getCurrentFruit(field)
        end
        return
    end

    local crop, previousCrop = FieldAnalyzer.getCurrentFruit(field), FieldAnalyzer.getPreviousFruit(field)
    state = SoilHealth.getState(farmlandId)
    state.lastHarvest = previousCrop
    if crop ~= nil then
        state.lastChange = SoilHealth.INITIAL_EFFECTS[crop] or 0
        if previousCrop ~= nil then
            state.lastChange = CropRotationData.getPFBonus(previousCrop, crop, nil) * SoilSettings.values.healthScale
        end
        state.health = limit(state.health + state.lastChange)
        state.growingCrop = crop
        state.phase = SoilHealth.PHASE_GROWING
    elseif previousCrop ~= nil then
        state.phase = SoilHealth.PHASE_HARVESTED
    end
    SoilHealth.changedFarmlands[farmlandId] = true
end

--- Server: gives every field a state as soon as the fields are loaded.
local function initialize()
    local fields = g_fieldManager:getFields()
    if fields ~= nil and next(fields) ~= nil then
        for _, field in pairs(fields) do
            initializeField(field)
        end
        SoilHealth.isInitialized = true
    end
end

function SoilHealth.update(dt)
    if g_server == nil then
        return
    end

    if not SoilHealth.isInitialized then
        SoilHealth.initializeTimer = SoilHealth.initializeTimer + dt
        if SoilHealth.initializeTimer >= SoilHealth.INITIALIZE_INTERVAL_MS then
            SoilHealth.initializeTimer = 0
            initialize()
        end
    end

    SoilHealth.sendTimer = SoilHealth.sendTimer + dt
    if SoilHealth.sendTimer >= SoilHealth.SEND_INTERVAL_MS then
        SoilHealth.sendTimer = 0
        sendChanges()
    end
end

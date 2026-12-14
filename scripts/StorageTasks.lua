-- Tasks for silos, outputs of productions and honey pallets that are almost full.

StorageTasks = {}

StorageTasks.HIGH_LEVEL = 0.9
StorageTasks.FULL_LEVEL = 0.98

local formatText = OverviewFormat.formatText

local function formatLevel(level)
    return string.format("%.0f%%", math.min(level, 1) * 100)
end

local function getTitle(fillTypeIndex)
    return g_fillTypeManager:getFillTypeTitleByIndex(fillTypeIndex) or ""
end

--- Returns the highest level of a storage and its fill type. A storage has either a capacity for
--- each fill type or one that is shared by all of them.
local function getHighestLevel(storage)
    local capacities = storage.capacities or {}
    local highestLevel, highestFillType = 0, nil
    local total, mostLiters, mostFillType = 0, 0, nil
    for fillTypeIndex, liters in pairs(storage.fillLevels or {}) do
        local capacity = capacities[fillTypeIndex] or 0
        if capacity > 0 and liters / capacity > highestLevel then
            highestLevel, highestFillType = liters / capacity, fillTypeIndex
        end
        if liters > mostLiters then
            mostLiters, mostFillType = liters, fillTypeIndex
        end
        total = total + liters
    end
    if next(capacities) == nil and (storage.capacity or 0) > 0 then
        return total / storage.capacity, mostFillType
    end
    return highestLevel, highestFillType
end

function StorageTasks.addSilos(list, placeables)
    for _, placeable in ipairs(placeables) do
        local level, fillTypeIndex = 0, nil
        local spec = placeable.spec_silo
        for _, storage in ipairs(spec ~= nil and spec.storages or {}) do
            local storageLevel, storageFillType = getHighestLevel(storage)
            if storageLevel > level then
                level, fillTypeIndex = storageLevel, storageFillType
            end
        end
        if level >= StorageTasks.HIGH_LEVEL then
            list:add("silofull", TaskKeys.getObjectKey(placeable), TaskAnalyzer.PRIO_SOON, "storage",
                formatText("fa_t_silofull", "Storage almost full: %s",
                    OverviewFormat.truncate(placeable:getName(), 26)),
                formatLevel(level), getTitle(fillTypeIndex))
        end
    end
end

--- Returns the fill types that stay in the production until a player collects them.
local function getCollectedOutputs(productionPoint)
    local fillTypes = {}
    local sold = productionPoint.outputFillTypeIdsDirectSell or {}
    local delivered = productionPoint.outputFillTypeIdsAutoDeliver or {}
    for _, production in pairs(productionPoint.productions or {}) do
        for _, output in pairs(production.outputs or {}) do
            if output.type ~= nil and not sold[output.type] and not delivered[output.type] then
                fillTypes[output.type] = true
            end
        end
    end
    return fillTypes
end

function StorageTasks.addProductionOutputs(list, farmId)
    for _, productionPoint in pairs(ProductionAnalyzer.getProductionPoints(farmId)) do
        local storage = productionPoint.storage
        local object = productionPoint.owningPlaceable or productionPoint
        for fillTypeIndex in pairs(storage ~= nil and getCollectedOutputs(productionPoint) or {}) do
            local capacity = storage:getCapacity(fillTypeIndex) or 0
            local level = capacity > 0 and (storage.fillLevels[fillTypeIndex] or 0) / capacity or 0
            if level >= StorageTasks.HIGH_LEVEL then
                local isFull = level >= StorageTasks.FULL_LEVEL
                local name = OverviewFormat.truncate(OverviewFormat.localize(object:getName()), 26)
                list:add("prodfull", string.format("%s#%d", TaskKeys.getObjectKey(object), fillTypeIndex),
                    isFull and TaskAnalyzer.PRIO_URGENT or TaskAnalyzer.PRIO_SOON, "production",
                    formatText("fa_t_prodfull", "Output full: %s", name), formatLevel(level),
                    getTitle(fillTypeIndex))
            end
        end
    end
end

function StorageTasks.addHoney(list, farmId, placeables)
    local hasBeehive = false
    for _, placeable in ipairs(placeables) do
        hasBeehive = hasBeehive or placeable.spec_beehive ~= nil
    end
    if not hasBeehive then
        return
    end

    local spawner = g_currentMission.beehiveSystem:getFarmBeehivePalletSpawner(farmId)
    if spawner == nil then
        list:add("honeyspot", "beehive", TaskAnalyzer.PRIO_SOON, "production",
            OverviewFormat.getText("fa_t_nohoneyspot", "Beehives without a pallet spot"))
    elseif spawner.spec_beehivePalletSpawner ~= nil and spawner.spec_beehivePalletSpawner.palletLimitReached then
        list:add("palletfull", "beehive", TaskAnalyzer.PRIO_URGENT, "production",
            OverviewFormat.getText("fa_t_honeyfull", "Honey: pallet spot full"))
    end
end

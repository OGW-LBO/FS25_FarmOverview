-- Adds up everything a farm has in silos, productions, bunkers, barns, bales and object storages.

StorageAnalyzer = {}

--- Returns the upper case name of a fill type, or nil.
function StorageAnalyzer.getFillTypeName(fillTypeIndex)
    if type(fillTypeIndex) ~= "number" or fillTypeIndex <= 0 then
        return nil
    end
    local fillType = g_fillTypeManager:getFillTypeByIndex(fillTypeIndex)
    return fillType ~= nil and string.upper(fillType.name) or nil
end

--- Adds an amount to the totals. Returns false if the fill type is unknown or the amount is empty.
function StorageAnalyzer.addAmount(totals, fillTypeIndex, liters)
    if type(liters) ~= "number" or liters <= 0 then
        return false
    end
    local name = StorageAnalyzer.getFillTypeName(fillTypeIndex)
    if name == nil then
        return false
    end
    totals[name] = (totals[name] or 0) + liters
    return true
end

local function addFillLevels(totals, fillLevels)
    for fillTypeIndex, liters in pairs(fillLevels or {}) do
        StorageAnalyzer.addAmount(totals, fillTypeIndex, liters)
    end
end

function StorageAnalyzer.getOwnPlaceables(farmId)
    local placeables = {}
    for _, placeable in pairs(g_currentMission.placeableSystem.placeables) do
        if placeable.ownerFarmId == farmId then
            table.insert(placeables, placeable)
        end
    end
    return placeables
end

local function getFarmStorages(farmId)
    local storageSystem = g_currentMission.storageSystem
    local all = storageSystem.getStorages ~= nil and storageSystem:getStorages(farmId) or storageSystem.storages
    local storages = {}
    for _, storage in pairs(all or {}) do
        local ownerFarmId = storage.getOwnerFarmId ~= nil and storage:getOwnerFarmId() or storage.ownerFarmId
        if ownerFarmId == nil or ownerFarmId == farmId then
            table.insert(storages, storage)
        end
    end
    return storages
end

local function getProductionStorages(farmId)
    local storages = {}
    for _, productionPoint in pairs(ProductionAnalyzer.getProductionPoints(farmId)) do
        if productionPoint.storage ~= nil then
            storages[productionPoint.storage] = true
        end
    end
    return storages
end

local function addBunkerSilos(totals, placeables)
    for _, placeable in ipairs(placeables) do
        local spec = placeable.spec_bunkerSilo
        local silo = spec ~= nil and spec.bunkerSilo or nil
        if silo ~= nil then
            local isFermented = silo.state == BunkerSilo.STATE_FERMENTED
            StorageAnalyzer.addAmount(totals, isFermented and silo.outputFillType or silo.inputFillType, silo.fillLevel)
        end
    end
end

--- Adds the bales that lie on the fields and in the yard.
local function addLooseObjects(totals, farmId)
    local isCounted = {}
    for _, object in pairs(g_currentMission.nodeToObject) do
        if not isCounted[object] then
            isCounted[object] = true
            local liters = object.fillLevel
            if type(liters) == "number" and liters > 0 then
                local ownerFarmId = object.getOwnerFarmId ~= nil and object:getOwnerFarmId() or object.ownerFarmId
                if ownerFarmId == farmId then
                    StorageAnalyzer.addAmount(totals, object.fillType or object.fillTypeIndex, liters)
                end
            end
        end
    end
end

--- The game books mixed rations to the first feed of each group, so a trough only counts for
--- products the farm also has somewhere else.
local function addTroughs(totals, placeables)
    local isStored = {}
    for name, liters in pairs(totals) do
        isStored[name] = liters > 0
    end
    for _, placeable in ipairs(placeables) do
        local spec = placeable.spec_husbandryFood
        for fillTypeIndex, liters in pairs(spec ~= nil and spec.fillLevels or {}) do
            if isStored[StorageAnalyzer.getFillTypeName(fillTypeIndex) or ""] then
                StorageAnalyzer.addAmount(totals, fillTypeIndex, liters)
            end
        end
    end
end

--- Returns the stocks of a farm in liters by fill type name.
function StorageAnalyzer.getTotals(farmId)
    local totals = {}
    local placeables = StorageAnalyzer.getOwnPlaceables(farmId)

    local productionStorages = getProductionStorages(farmId)
    for _, storage in ipairs(getFarmStorages(farmId)) do
        if not productionStorages[storage] then
            addFillLevels(totals, storage.fillLevels)
        end
    end
    for storage in pairs(productionStorages) do
        addFillLevels(totals, storage.fillLevels)
    end

    addLooseObjects(totals, farmId)
    StoredObjects.addTotals(totals, placeables)
    addBunkerSilos(totals, placeables)
    addTroughs(totals, placeables)
    return totals
end

local function addCapacities(capacities, storage)
    for fillTypeIndex, isSupported in pairs(storage.fillTypes or {}) do
        local name = isSupported == true and StorageAnalyzer.getFillTypeName(fillTypeIndex) or nil
        local capacity = name ~= nil and storage:getCapacity(fillTypeIndex) or 0
        if capacity > 0 then
            capacities[name] = (capacities[name] or 0) + capacity
        end
    end
end

--- Returns the space of the silos and productions of a farm in liters by fill type name.
function StorageAnalyzer.getCapacities(farmId)
    local capacities = {}
    local productionStorages = getProductionStorages(farmId)
    for _, storage in ipairs(getFarmStorages(farmId)) do
        if not productionStorages[storage] then
            addCapacities(capacities, storage)
        end
    end
    for storage in pairs(productionStorages) do
        addCapacities(capacities, storage)
    end
    return capacities
end

--- Console command: lists the stocks of the own farm, largest amount first.
function StorageAnalyzer:consoleCommandPrint()
    local farmId = FieldAnalyzer.getLocalFarmId()
    if farmId == nil then
        return "You do not belong to a farm."
    end

    local totals = StorageAnalyzer.getTotals(farmId)
    local capacities = StorageAnalyzer.getCapacities(farmId)
    local names = {}
    for name in pairs(totals) do
        table.insert(names, name)
    end
    table.sort(names, function(a, b) return totals[a] > totals[b] end)
    for _, name in ipairs(names) do
        print(string.format("  %-24s %12.0f l  capacity %12.0f l", name, totals[name], capacities[name] or 0))
    end
    return string.format("%d products", #names)
end

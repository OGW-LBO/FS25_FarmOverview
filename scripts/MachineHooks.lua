-- Server: watches combines, sowing machines and sprayers for the soil health and the field ledger.

MachineHooks = {}

MachineHooks.isInstalled = false

local function getFarmlandId(vehicle)
    local x, _, z = getWorldTranslation(vehicle.rootNode)
    local farmlandId = g_farmlandManager:getFarmlandIdAtWorldPosition(x, z)
    if farmlandId ~= nil and farmlandId > 0 then
        return farmlandId
    end
    return nil
end

local function addCutterArea(self, superFunc, area, liters, inputFruitType, outputFillType, ...)
    if g_server == nil or area == nil or area <= 0 or liters == nil or liters <= 0 then
        return superFunc(self, area, liters, inputFruitType, outputFillType, ...)
    end

    local farmlandId = getFarmlandId(self)
    if farmlandId == nil then
        return superFunc(self, area, liters, inputFruitType, outputFillType, ...)
    end

    local cfg = SoilSettings.values
    if cfg.enabled then
        if cfg.affectYield then
            local health = SoilHealth.getState(farmlandId).health
            liters = liters * SoilHealth.getYieldFactor(health)
        end
        SoilHealth.onHarvest(farmlandId, inputFruitType)
    end

    -- The result already contains the losses by rain, damage and a full tank.
    local harvestedLiters = superFunc(self, area, liters, inputFruitType, outputFillType, ...)
    FieldLedger.addHarvest(farmlandId, inputFruitType, outputFillType, harvestedLiters, area)
    return harvestedLiters
end

local function onAreaSown(vehicle, changedArea)
    if g_server == nil or changedArea == nil or changedArea <= 0 then
        return
    end

    local spec = vehicle.spec_sowingMachine
    local fruitTypeIndex = spec.workAreaParameters.seedsFruitType
    local farmlandId = getFarmlandId(vehicle)
    if fruitTypeIndex == nil or farmlandId == nil then
        return
    end

    if SoilSettings.values.enabled then
        SoilHealth.onSow(farmlandId, fruitTypeIndex)
    end

    local usageScale = (spec.seedUsageScale or 1) * (1 + vehicle:getVehicleDamage() * SowingMachine.DAMAGED_USAGE_INCREASE)
    FieldLedger.addSeeds(farmlandId, fruitTypeIndex, changedArea, usageScale, spec.seedFillType)
end

local function processSowingMachineArea(self, superFunc, ...)
    local changedArea, totalArea = superFunc(self, ...)
    onAreaSown(self, changedArea)
    return changedArea, totalArea
end

local function onEndSprayerProcessing(self)
    if g_server == nil then
        return
    end

    local parameters = self.spec_sprayer.workAreaParameters
    local liters = parameters.usage or 0
    if not parameters.isActive or liters <= 0 then
        return
    end

    local farmlandId = getFarmlandId(self)
    if farmlandId ~= nil then
        FieldLedger.addSpray(farmlandId, parameters.sprayFillType, liters)
    end
end

--- Has to run before the vehicle types copy the functions of the specializations.
function MachineHooks.install()
    if MachineHooks.isInstalled then
        return
    end
    MachineHooks.isInstalled = true

    Combine.addCutterArea = Utils.overwrittenFunction(Combine.addCutterArea, addCutterArea)
    SowingMachine.processSowingMachineArea = Utils.overwrittenFunction(SowingMachine.processSowingMachineArea,
        processSowingMachineArea)
    FertilizingSowingMachine.processSowingMachineArea = Utils.overwrittenFunction(
        FertilizingSowingMachine.processSowingMachineArea, processSowingMachineArea)
    Sprayer.onEndWorkAreaProcessing = Utils.appendedFunction(Sprayer.onEndWorkAreaProcessing, onEndSprayerProcessing)
end

TypeManager.validateTypes = Utils.prependedFunction(TypeManager.validateTypes, MachineHooks.install)

-- Reads the productions of a farm with their stocks and the monthly need of the active recipes.

ProductionAnalyzer = {}

--- An output above this share of its storage does not need more input for now.
ProductionAnalyzer.FULL_OUTPUT_SHARE = 0.9

function ProductionAnalyzer.getProductionPoints(farmId)
    return g_currentMission.productionChainManager:getProductionPointsForFarmId(farmId) or {}
end

local function getProductionName(productionPoint)
    local placeable = productionPoint.owningPlaceable
    local name = productionPoint.getName ~= nil and productionPoint:getName() or nil
    if (name == nil or name == "") and placeable ~= nil then
        name = placeable:getName()
    end
    if name == nil or name == "" then
        name = productionPoint.name
    end
    return name or "?"
end

local function getCyclesPerMonth(production)
    if (production.cyclesPerMonth or 0) > 0 then
        return production.cyclesPerMonth
    elseif (production.cyclesPerHour or 0) > 0 then
        return production.cyclesPerHour * 24
    end
    return (production.cyclesPerMinute or 0) * 60 * 24
end

local function readRecipe(production, storage, isActive)
    local fillLevels = storage ~= nil and storage.fillLevels or {}
    local recipe = { name = production.name, isActive = isActive, inputs = {}, outputs = {},
        monthlyInputs = {} }

    for _, input in pairs(production.inputs or {}) do
        local name = StorageAnalyzer.getFillTypeName(input.type) or "?"
        table.insert(recipe.inputs, { name = name, level = fillLevels[input.type] or 0 })
        local monthlyNeed = (input.amount or 0) * getCyclesPerMonth(production)
        if isActive and monthlyNeed > 0 and name ~= "?" then
            recipe.monthlyInputs[name] = (recipe.monthlyInputs[name] or 0) + monthlyNeed
        end
    end
    for _, output in pairs(production.outputs or {}) do
        table.insert(recipe.outputs, {
            name = StorageAnalyzer.getFillTypeName(output.type) or "?",
            level = fillLevels[output.type] or 0,
            capacity = storage ~= nil and storage:getCapacity(output.type) or 0,
        })
    end
    return recipe
end

function ProductionAnalyzer.getProductions(farmId)
    local productions = {}
    for _, productionPoint in pairs(ProductionAnalyzer.getProductionPoints(farmId)) do
        local isActive = {}
        for _, production in pairs(productionPoint.activeProductions or {}) do
            isActive[production] = true
        end

        local recipes = {}
        for _, production in pairs(productionPoint.productions or {}) do
            table.insert(recipes, readRecipe(production, productionPoint.storage, isActive[production] == true))
        end
        table.insert(productions, {
            name = getProductionName(productionPoint),
            placeable = productionPoint.owningPlaceable or productionPoint,
            recipes = recipes,
        })
    end
    return productions
end

function ProductionAnalyzer.getIsOutputFull(recipe)
    for _, output in ipairs(recipe.outputs) do
        if output.capacity > 0 and output.level / output.capacity >= ProductionAnalyzer.FULL_OUTPUT_SHARE then
            return true
        end
    end
    return false
end

--- Calls back for each active recipe.
function ProductionAnalyzer.forEachActiveRecipe(productions, callback)
    for _, production in ipairs(productions) do
        for _, recipe in ipairs(production.recipes) do
            if recipe.isActive then
                callback(recipe, production)
            end
        end
    end
end

--- Returns the monthly need of all active recipes whose output is not full.
function ProductionAnalyzer.getInputNeedsPerMonth(productions)
    local needs = {}
    ProductionAnalyzer.forEachActiveRecipe(productions, function(recipe)
        if not ProductionAnalyzer.getIsOutputFull(recipe) then
            for name, liters in pairs(recipe.monthlyInputs) do
                needs[name] = (needs[name] or 0) + liters
            end
        end
    end)
    return needs
end

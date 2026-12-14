-- Reads the crops and owners of the fields and finds the number the player knows.

FieldAnalyzer = {}

FieldAnalyzer.fieldsById = nil
FieldAnalyzer.lastLookupTime = nil

--- Returns the farm of the local player, or nil for spectators and on a dedicated server.
function FieldAnalyzer.getLocalFarmId()
    if FarmSync.getIsDedicatedServer() then
        return nil
    end

    local farmId = nil
    if g_localPlayer ~= nil then
        farmId = g_localPlayer.farmId
    elseif g_currentMission ~= nil then
        farmId = g_currentMission:getFarmId()
    end
    if farmId == nil or farmId == FarmManager.SPECTATOR_FARM_ID then
        return nil
    end
    return farmId
end

--- Returns the number shown on the map.
function FieldAnalyzer.getFieldNumber(field, fallback)
    if field ~= nil then
        local fieldId = field.getId ~= nil and field:getId() or nil
        if fieldId ~= nil then
            return fieldId
        elseif field.farmland ~= nil and field.farmland.id ~= nil then
            return field.farmland.id
        end
    end
    return fallback
end

function FieldAnalyzer.getFieldById(fieldId)
    local fields = FieldAnalyzer.fieldsById
    if (fields == nil or fields[fieldId] == nil) and FieldAnalyzer.lastLookupTime ~= g_time then
        FieldAnalyzer.lastLookupTime = g_time
        fields = {}
        for _, field in pairs(g_fieldManager:getFields()) do
            local number = FieldAnalyzer.getFieldNumber(field)
            if number ~= nil then
                fields[number] = field
            end
        end
        FieldAnalyzer.fieldsById = fields
    end
    return fields ~= nil and fields[fieldId] or nil
end

--- Returns the farm that owns a field, or nil if it is not owned.
local function getOwner(field)
    local farmlandId = field.farmland ~= nil and field.farmland.id or nil
    if farmlandId == nil then
        local x, z = field:getCenterOfFieldWorldPosition()
        farmlandId = x ~= nil and g_farmlandManager:getFarmlandIdAtWorldPosition(x, z) or nil
    end

    local farmId = farmlandId ~= nil and g_farmlandManager:getFarmlandOwner(farmlandId) or nil
    if farmId == FarmManager.SPECTATOR_FARM_ID then
        return nil
    end
    return farmId
end

function FieldAnalyzer.getFieldOwner(fieldId)
    local field = FieldAnalyzer.getFieldById(fieldId)
    return field ~= nil and getOwner(field) or nil
end

function FieldAnalyzer.isOwnField(field, farmId)
    return farmId ~= nil and getOwner(field) == farmId
end

local function getFruitName(fruitTypeIndex)
    if type(fruitTypeIndex) ~= "number" or fruitTypeIndex <= 0 then
        return nil
    end
    local fruitType = g_fruitTypeManager:getFruitTypeByIndex(fruitTypeIndex)
    return fruitType ~= nil and string.upper(fruitType.name) or nil
end

function FieldAnalyzer.getCurrentFruit(field)
    local state = field.getFieldState ~= nil and field:getFieldState() or field.fieldState
    local fruit = state ~= nil and getFruitName(state.fruitTypeIndex) or nil
    if fruit ~= nil then
        return fruit
    end

    if FSDensityMapUtil ~= nil and FSDensityMapUtil.getFruitTypeIndexAtWorldPos ~= nil then
        local x, z = field:getCenterOfFieldWorldPosition()
        if x ~= nil then
            fruit = getFruitName(FSDensityMapUtil.getFruitTypeIndexAtWorldPos(x, z))
        end
    end
    return fruit or getFruitName(field.plannedFruitTypeIndex)
end

--- Returns the previous crop from the mod Crop Rotation if it is active.
function FieldAnalyzer.getPreviousFruit(field)
    local history = g_cropRotation ~= nil and g_cropRotation.historyStateManager or nil
    local states = history ~= nil and history.historyStates or nil
    local map = states ~= nil and states[1] ~= nil and states[1].map or nil
    if map == nil or map.getStateAtPos == nil then
        return nil
    end

    local x, z = field:getCenterOfFieldWorldPosition()
    if x == nil then
        return nil
    end
    return getFruitName(map:getStateAtPos(x, z))
end

function FieldAnalyzer.getFieldInfo(field, fieldId)
    local currentFruit = FieldAnalyzer.getCurrentFruit(field)
    local prevFruit = FieldAnalyzer.getPreviousFruit(field)
    local lastFruit = nil
    if currentFruit ~= nil then
        FruitMemory.set(fieldId, currentFruit)
    else
        lastFruit = FruitMemory.get(fieldId)
        prevFruit = prevFruit or lastFruit
    end

    return {
        fieldId = fieldId,
        field = field,
        area = (field.areaHa or 0) * 10000,
        currentFruit = currentFruit,
        prevFruit = prevFruit,
        lastFruit = lastFruit,
    }
end

function FieldAnalyzer.getFieldInfoById(fieldId)
    local field = FieldAnalyzer.getFieldById(fieldId)
    return field ~= nil and FieldAnalyzer.getFieldInfo(field, fieldId) or nil
end

--- Returns the fields of a farm sorted by their number.
function FieldAnalyzer.getOwnFields(farmId)
    FruitMemory.prepare()

    local fieldInfos = {}
    for key, field in pairs(g_fieldManager:getFields()) do
        if FieldAnalyzer.isOwnField(field, farmId) then
            table.insert(fieldInfos, FieldAnalyzer.getFieldInfo(field, FieldAnalyzer.getFieldNumber(field, key)))
        end
    end
    table.sort(fieldInfos, function(a, b)
        return (tonumber(a.fieldId) or 0) < (tonumber(b.fieldId) or 0)
    end)

    FruitMemory.saveLocalIfChanged()
    return fieldInfos
end

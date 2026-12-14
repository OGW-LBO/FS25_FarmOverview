-- Keys that name the same task on the server and on every client.
--
-- A key is "<farmId>:<kind>:<subject>". Barns, silos, productions and vehicles are named by their
-- network id ("n123"), because the unique id differs between server and client. Network ids are only
-- valid for one session, so the savegame keeps the unique id instead.

TaskKeys = {}

TaskKeys.OBJECT_KINDS = {
    food = true, palletfull = true, ["in"] = true, out = true,
    sellplan = true, buyanimals = true, barnfull = true, productivity = true,
    silofull = true, prodfull = true, prodstop = true,
    repair = true, fuel = true, def = true,
}

--- Kinds that were saved as "<barn name>#<position in the list>" up to version 1.3.1.
TaskKeys.BARN_KINDS = { sellplan = true, buyanimals = true, barnfull = true, productivity = true }

function TaskKeys.getObjectKey(object)
    local networkId = NetworkUtil.getObjectId(object)
    if networkId ~= nil then
        return "n" .. tostring(networkId)
    end
    return tostring(object:getUniqueId())
end

local function getConditionFillTypes(placeable)
    local indices = {}
    local function add(spec, ...)
        for _, name in ipairs({ ... }) do
            if spec ~= nil and type(spec[name]) == "number" then
                table.insert(indices, spec[name])
            end
        end
    end

    add(placeable.spec_husbandryStraw, "inputFillType", "outputFillType")
    add(placeable.spec_husbandryLiquidManure, "fillType")
    add(placeable.spec_husbandryWater, "fillType")
    for _, spec in ipairs({ placeable.spec_husbandryMilk or {}, placeable.spec_husbandryPallets or {} }) do
        for _, fillTypeIndex in pairs(spec.fillTypes or {}) do
            table.insert(indices, fillTypeIndex)
        end
    end
    return indices
end

--- Returns the fill type name behind the translated title of a barn condition, or nil.
function TaskKeys.getConditionName(placeable, title)
    for _, fillTypeIndex in ipairs(getConditionFillTypes(placeable)) do
        local fillType = g_fillTypeManager:getFillTypeByIndex(fillTypeIndex)
        if fillType ~= nil and fillType.title ~= nil then
            local prefix = fillType.title .. " ("
            if title == fillType.title or string.sub(title, 1, #prefix) == prefix then
                return fillType.name
            end
        end
    end
    return nil
end

--- Converts a key for the savegame. Returns nil if the object no longer exists.
function TaskKeys.toSavegame(key)
    local prefix, kind, networkId, suffix = string.match(key, "^(%d+:([%w_]+):)n(%d+)(.*)$")
    if networkId == nil or not TaskKeys.OBJECT_KINDS[kind] then
        return key
    end

    local object = NetworkUtil.getObject(tonumber(networkId))
    local uniqueId = object ~= nil and object.getUniqueId ~= nil and object:getUniqueId() or nil
    if uniqueId == nil then
        return nil
    end
    return prefix .. uniqueId .. suffix
end

local function findByUniqueId(subject)
    for _, list in ipairs({ g_currentMission.placeableSystem.placeables, g_currentMission.vehicleSystem.vehicles }) do
        for _, object in pairs(list) do
            local uniqueId = object.getUniqueId ~= nil and object:getUniqueId() or nil
            if uniqueId ~= nil then
                if subject == uniqueId then
                    return object, ""
                elseif string.sub(subject, 1, #uniqueId + 1) == uniqueId .. "#" then
                    return object, string.sub(subject, #uniqueId + 1)
                end
            end
        end
    end
    return nil
end

local function findByListPosition(kind, subject, farmId)
    local name, position = string.match(subject, "^(.*)#(%d+)$")
    if name == nil then
        return nil
    end

    local list
    if TaskKeys.BARN_KINDS[kind] then
        list = AnimalAnalyzer.getHusbandries(farmId)
    elseif kind == "prodstop" then
        list = ProductionAnalyzer.getProductions(farmId)
    else
        return nil
    end

    local entry = list[tonumber(position)]
    if entry ~= nil and tostring(entry.name) == name then
        return entry.placeable, ""
    end
    return nil
end

--- Converts a key from the savegame, including the formats of older versions.
--- Returns nil as long as the object is not loaded.
function TaskKeys.fromSavegame(key)
    local prefix, farmId, kind, subject = string.match(key, "^((%d+):([%w_]+):)(.+)$")
    if not TaskKeys.OBJECT_KINDS[kind] or subject == "beehive" then
        return key
    end

    local object, suffix = findByUniqueId(subject)
    if object == nil then
        object, suffix = findByListPosition(kind, subject, tonumber(farmId))
    end
    if object == nil then
        return nil
    end

    if (kind == "in" or kind == "out") and suffix ~= "" then
        local name = TaskKeys.getConditionName(object, string.sub(suffix, 2))
        if name ~= nil then
            suffix = "#" .. name
        end
    end
    return prefix .. TaskKeys.getObjectKey(object) .. suffix
end

-- Reads the bales and pallets inside of object storages, including the ones of other mods.
-- Those keep their content in different places, so several known structures are tried.

StoredObjects = {}

local function getIsFilled(fillTypeIndex, liters)
    return type(fillTypeIndex) == "number" and fillTypeIndex > 0 and type(liters) == "number" and liters > 0
end

local function readFillData(data)
    if type(data) ~= "table" then
        return nil
    end
    local fillTypeIndex = data.fillTypeIndex or data.fillType
    if type(fillTypeIndex) ~= "number" and type(data.fillTypeName) == "string" then
        fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(data.fillTypeName)
    end
    if getIsFilled(fillTypeIndex, data.fillLevel) then
        return fillTypeIndex, data.fillLevel
    end
    return nil
end

local function readFillUnits(object)
    local spec = object.spec_fillUnit
    for _, fillUnit in pairs(type(spec) == "table" and spec.fillUnits or {}) do
        local fillTypeIndex, liters = readFillData(fillUnit)
        if fillTypeIndex ~= nil then
            return fillTypeIndex, liters
        end
    end
    return nil
end

local function readWithFunctions(object)
    local fillTypeIndex = nil
    if type(object.getFillType) == "function" then
        fillTypeIndex = object:getFillType()
    elseif type(object.getFillTypeIndex) == "function" then
        fillTypeIndex = object:getFillTypeIndex()
    end
    if fillTypeIndex == nil or type(object.getFillLevel) ~= "function" then
        return nil
    end
    local liters = object:getFillLevel(1)
    if getIsFilled(fillTypeIndex, liters) then
        return fillTypeIndex, liters
    end
    return nil
end

local function readNestedTables(object)
    for _, value in pairs(object) do
        local fillTypeIndex, liters = readFillData(value)
        if fillTypeIndex ~= nil then
            return fillTypeIndex, liters
        end
    end
    return nil
end

--- Returns fill type and liters of a stored object, or nil if nothing was found.
local function getContent(object)
    for _, read in ipairs({
        function() return readFillData(object.baleAttributes) end,
        function() return readFillData(object) end,
        function() return readFillUnits(object) end,
        function() return readFillData(object.spec_bale) end,
        function() return readWithFunctions(object) end,
        function() return readNestedTables(object) end,
    }) do
        local fillTypeIndex, liters = read()
        if fillTypeIndex ~= nil then
            return fillTypeIndex, liters
        end
    end
    return nil
end

local function addObjects(totals, objects, factor)
    local numRead = 0
    for _, object in pairs(objects) do
        local fillTypeIndex, liters = getContent(object)
        if fillTypeIndex ~= nil and StorageAnalyzer.addAmount(totals, fillTypeIndex, liters * factor) then
            numRead = numRead + 1
        end
    end
    return numRead
end

local function getNumReadable(objects)
    local numReadable = 0
    for _, object in pairs(objects) do
        if getContent(object) ~= nil then
            numReadable = numReadable + 1
        end
    end
    return numReadable
end

--- A client only knows some objects of each group and the number of all of them.
local function addObjectInfos(totals, objectInfos)
    for _, info in pairs(objectInfos) do
        if type(info) == "table" and type(info.objects) == "table" then
            local numReadable = getNumReadable(info.objects)
            if numReadable > 0 then
                addObjects(totals, info.objects, math.max(1, (info.numObjects or 0) / numReadable))
            end
        end
    end
end

local function addSpecialization(totals, spec)
    for _, list in ipairs({ spec.bales or {}, spec.items or {} }) do
        if type(list) == "table" then
            for _, bale in pairs(list) do
                local fillTypeIndex, liters = readFillData(bale)
                StorageAnalyzer.addAmount(totals, fillTypeIndex, liters)
            end
        end
    end

    if type(spec.objectInfos) == "table" then
        local storedObjects = type(spec.storedObjects) == "table" and spec.storedObjects or {}
        if addObjects(totals, storedObjects, 1) == 0 then
            addObjectInfos(totals, spec.objectInfos)
        end
    end
end

function StoredObjects.addTotals(totals, placeables)
    for _, placeable in ipairs(placeables) do
        for key, spec in pairs(placeable) do
            if type(key) == "string" and type(spec) == "table" and string.sub(key, 1, 5) == "spec_" then
                addSpecialization(totals, spec)
            end
        end
    end
end

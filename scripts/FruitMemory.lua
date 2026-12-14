-- Remembers the last crop of each field, because an empty field does not tell what grew there.
-- The server saves it with the game. A client keeps a copy in modSettings until the server answers.

FruitMemory = {}

FruitMemory.DIRECTORY = g_currentModSettingsDirectory
FruitMemory.UPDATE_INTERVAL_MS = 300000

--- Fruit type names by field number, as text.
FruitMemory.fruits = {}

FruitMemory.isLoaded = false
FruitMemory.isChanged = false

--- The first versions used the position in the list of fields instead of the field number.
FruitMemory.hasOldKeys = false

FruitMemory.updateTimer = 0

function FruitMemory.get(fieldId)
    return FruitMemory.fruits[tostring(fieldId)]
end

function FruitMemory.set(fieldId, fruit)
    local key = tostring(fieldId)
    if FruitMemory.fruits[key] ~= fruit then
        FruitMemory.fruits[key] = fruit
        FruitMemory.isChanged = true
    end
end

local function convertOldKeys()
    local fields = g_fieldManager:getFields()
    if not FruitMemory.hasOldKeys or fields == nil or next(fields) == nil then
        return
    end

    FruitMemory.hasOldKeys = false
    local fruits = {}
    for key, fruit in pairs(FruitMemory.fruits) do
        local fieldId = FieldAnalyzer.getFieldNumber(fields[tonumber(key)])
        if fieldId ~= nil then
            fruits[tostring(fieldId)] = fruit
        end
    end
    FruitMemory.fruits = fruits
    FruitMemory.isChanged = true
end

--- @param farmId integer? only the fields of this farm
function FruitMemory.serialize(farmId)
    convertOldKeys()

    local parts = {}
    for key, fruit in pairs(FruitMemory.fruits) do
        if farmId == nil or FieldAnalyzer.getFieldOwner(tonumber(key) or key) == farmId then
            table.insert(parts, key .. "=" .. fruit)
        end
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

--- @param keyType string? "fieldId" for the current format, nil for the first versions
function FruitMemory.deserialize(text, keyType)
    for key, fruit in string.gmatch(text or "", "([^=;]+)=([^=;]+)") do
        FruitMemory.fruits[key] = fruit
    end
    if keyType ~= "fieldId" and text ~= nil and text ~= "" then
        FruitMemory.hasOldKeys = true
    end
end

local function getLocalPath()
    local missionInfo = g_currentMission.missionInfo
    local map = missionInfo.mapId or missionInfo.mapTitle or ""
    map = map ~= "" and string.gsub(tostring(map), "[^%w_-]", "_") or "default"
    return FruitMemory.DIRECTORY .. "fruitMemory_" .. map .. ".xml"
end

local function loadLocal()
    local path = getLocalPath()
    if not fileExists(path) then
        return
    end

    local xml = loadXMLFile("faMem", path)
    if xml ~= nil and xml ~= 0 then
        FruitMemory.deserialize(getXMLString(xml, "faFruitMemory.data"), getXMLString(xml, "faFruitMemory#keys"))
        delete(xml)
    end
end

--- Has to be called before the fruits of the fields are read.
function FruitMemory.prepare()
    if not FruitMemory.isLoaded then
        FruitMemory.isLoaded = true
        loadLocal()
    end
    convertOldKeys()
end

function FruitMemory.saveLocalIfChanged()
    if not FruitMemory.isChanged then
        return
    end
    FruitMemory.isChanged = false
    if FarmSync.getIsDedicatedServer() then
        return
    end

    createFolder(FruitMemory.DIRECTORY)
    local xml = createXMLFile("faMem", getLocalPath(), "faFruitMemory")
    if xml ~= nil and xml ~= 0 then
        setXMLString(xml, "faFruitMemory#keys", "fieldId")
        setXMLString(xml, "faFruitMemory.data", FruitMemory.serialize())
        saveXMLFile(xml)
        delete(xml)
    end
end

--- Client: takes over one part of the data of the server.
function FruitMemory.applyFromServer(text, isFirst, isLast)
    if isFirst then
        FruitMemory.fruits = {}
        FruitMemory.isLoaded = true
        FruitMemory.hasOldKeys = false
    end
    FruitMemory.deserialize(text, "fieldId")
    if isLast then
        FruitMemory.isChanged = true
        FruitMemory.saveLocalIfChanged()
        FarmCalculation.request(FieldAnalyzer.getLocalFarmId())
    end
end

--- Server: records the crops of all fields, so the memory is complete when land is sold.
function FruitMemory.update(dt)
    FruitMemory.updateTimer = FruitMemory.updateTimer + dt
    if g_server == nil or FruitMemory.updateTimer < FruitMemory.UPDATE_INTERVAL_MS then
        return
    end
    FruitMemory.updateTimer = 0

    FruitMemory.prepare()
    for key, field in pairs(g_fieldManager:getFields()) do
        local fruit = FieldAnalyzer.getCurrentFruit(field)
        if fruit ~= nil then
            FruitMemory.set(FieldAnalyzer.getFieldNumber(field, key), fruit)
        end
    end
    FruitMemory.saveLocalIfChanged()
end

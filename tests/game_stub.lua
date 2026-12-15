-- Small stand-in for the parts of the game the mod touches. Two farms with fields,
-- barns, storages, a production and vehicles, so every section produces real rows.

g_currentModDirectory = "mod/"
g_currentModName = "FS25_FarmOverview"
g_currentModSettingsDirectory = "settings/"
g_time = 0
function getTimeSec() return os.clock() end
logLines = {}
print = function(...) table.insert(logLines, table.concat({ ... }, " ")) end
local function log(text, ...) table.insert(logLines, select("#", ...) > 0 and string.format(text, ...) or text) end
warnings = {}
Logging = { info = log, devInfo = log, error = log,
    warning = function(text, ...) table.insert(warnings, string.format(text, ...)) end }
unpack = unpack or table.unpack
function table.size(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

function Class(class, base)
    class = class or {}
    setmetatable(class, { __index = base })
    class.superClass = function() return base end
    class.class = function() return class end
    return { __index = class }
end
Utils = {
    appendedFunction = function(old, new) return function(...) local r = old(...) new(...) return r end end,
    prependedFunction = function(old, new) return function(...) new(...) return old(...) end end,
    overwrittenFunction = function(old, new) return function(self, ...) return new(self, old, ...) end end,
    getFilename = function(name, dir) return dir .. name end,
}
MathUtil = { areaToHa = function(area, sqm) return area * sqm / 10000 end, round = function(v) return math.floor(v + 0.5) end }
Event = { new = function(mt) return setmetatable({}, mt) end }
function InitEventClass() end
MessageDialog = { new = function(_, mt) return setmetatable({}, mt) end }
TabbedMenuFrameElement = { new = function(_, mt) return setmetatable({}, mt) end,
    onFrameOpen = function() end, onFrameClose = function() end, update = function() end,
    onGuiSetupFinished = function() end, copyAttributes = function() end }
TypeManager = { validateTypes = function() end }
FSCareerMissionInfo = { saveToXMLFile = function() end }
Platform = { gameplay = {} }
listeners = {}
function addModEventListener(listener) table.insert(listeners, listener) end
commands = {}
function addConsoleCommand(name, _, fn, target) commands[name] = { fn, target } end
function removeConsoleCommand(name) commands[name] = nil end
function createFolder() end

-- files and the XML interface of the engine
files = {}
local handles = {}
function fileExists(path) return files[path] ~= nil end
function createXMLFile(_, path) table.insert(handles, { path = path, data = {} }) return #handles end
function loadXMLFile(_, path)
    local data = {}
    for k, v in pairs(files[path]) do data[k] = v end
    table.insert(handles, { path = path, data = data })
    return #handles
end
numFileWrites = 0
function saveXMLFile(xml)
    files[handles[xml].path] = handles[xml].data
    if string.find(handles[xml].path, "savegame", 1, true) ~= nil then numFileWrites = numFileWrites + 1 end
end
function delete() end
local function normalized(path) return (string.gsub(path, "%(0%)", "")) end
for _, name in ipairs({ "String", "Int", "Float", "Bool" }) do
    _G["setXML" .. name] = function(xml, path, value)
        assert(value ~= nil, "nil written to " .. path)
        if name == "Float" then value = tonumber(string.format("%.6f", value)) end
        handles[xml].data[normalized(path)] = value
    end
    _G["getXML" .. name] = function(xml, path) return handles[xml].data[normalized(path)] end
end
function hasXMLProperty(xml, path)
    path = normalized(path)
    for key in pairs(handles[xml].data) do
        if string.sub(key, 1, #path) == path then return true end
    end
    return false
end

-- network
stream = {}
local function write(_, value) assert(value ~= nil, "nil written") table.insert(stream, value) end
local function read() assert(#stream > 0, "stream exhausted") return table.remove(stream, 1) end
for _, name in ipairs({ "Bool", "String", "Float32", "Int32", "UInt8", "UInt16" }) do
    _G["streamWrite" .. name] = write
    _G["streamRead" .. name] = read
end
networkObjects = {}
NetworkUtil = {
    getObjectId = function(object) return object.networkId end,
    getObject = function(id) return networkObjects[id] end,
}
FarmManager = { SPECTATOR_FARM_ID = 0 }
MessageType = { OWN_PLAYER_ENTERED = 1, PLAYER_FARM_CHANGED = 2, FARMLAND_OWNER_CHANGED = 3, PERIOD_CHANGED = 4 }
subscriptions = {}
g_messageCenter = {
    subscribe = function(_, message, callback, target) table.insert(subscriptions, { message, callback, target }) end,
    subscribeOneshot = function() end,
    unsubscribe = function() end, unsubscribeAll = function() end,
    publish = function(_, message, ...)
        for _, s in ipairs(subscriptions) do
            if s[1] == message then
                if s[3] ~= nil then s[2](s[3], ...) else s[2](...) end
            end
        end
    end,
}

-- fill types and fruits
local fillTypes = {}
local function fillType(name, title, price)
    local index = #fillTypes + 1
    fillTypes[index] = { index = index, name = name, title = title, pricePerLiter = price }
    return index
end
FT = {}
for _, d in ipairs({
    { "WHEAT", "Wheat", 0.4 }, { "BARLEY", "Barley", 0.35 }, { "CANOLA", "Canola", 0.8 }, { "MAIZE", "Corn", 0.38 },
    { "SOYBEAN", "Soybeans", 0.9 }, { "GRASS_WINDROW", "Grass", 0.05 }, { "DRYGRASS_WINDROW", "Hay", 0.12 },
    { "STRAW", "Straw", 0.06 }, { "SILAGE", "Silage", 0.15 }, { "CHAFF", "Chaff", 0.1 }, { "MILK", "Milk", 1 },
    { "MANURE", "Manure", 0.02 }, { "LIQUIDMANURE", "Slurry", 0.02 }, { "WATER", "Water", 0 }, { "DIESEL", "Diesel", 1.5 },
    { "DEF", "DEF", 0.5 }, { "SEEDS", "Seeds", 0.9 }, { "FERTILIZER", "Fertilizer", 1.9 }, { "FLOUR", "Flour", 1.1 },
    { "FORAGE", "Mixed ration", 0.3 }, { "EGG", "Eggs", 1.2 }, { "MUSTARD", "Mustard", 0.1 },
}) do FT[d[1]] = fillType(d[1], d[2], d[3]) end
g_fillTypeManager = {
    fillTypes = fillTypes,
    getFillTypeByIndex = function(_, i) return fillTypes[i] end,
    getFillTypeByName = function(_, n) return fillTypes[FT[string.upper(n)] or 0] end,
    getFillTypeIndexByName = function(_, n) return FT[string.upper(n)] end,
    getFillTypeTitleByIndex = function(_, i) return fillTypes[i].title end,
    getFillTypes = function() return fillTypes end,
}
FruitType = { UNKNOWN = 0 }
fruits = {}
local function fruit(name, d)
    d.index, d.name, d.fillType = #fruits + 1, name, fillTypes[FT[d.fill or name]]
    d.windrowFillType = d.windrow ~= nil and fillTypes[FT[d.windrow]] or nil
    d.seedUsagePerSqm = d.seedUsagePerSqm or 0.02
    d.getIsPlantableInPeriod = function(self, growthMode, period)
        if self.sow == nil or growthMode == 2 then return true end
        for _, p in ipairs(self.sow) do if p == period then return true end end
        return false
    end
    fruits[d.index] = d
end
fruit("WHEAT", { literPerSqm = 0.9, windrow = "STRAW", minHarvestingGrowthState = 8, maxHarvestingGrowthState = 8, cutState = 10, witheredState = 9, sow = { 7, 8 } })
fruit("BARLEY", { literPerSqm = 1.0, windrow = "STRAW", minHarvestingGrowthState = 7, maxHarvestingGrowthState = 7, cutState = 9, witheredState = 8, sow = { 7, 8 } })
fruit("CANOLA", { literPerSqm = 0.58, minHarvestingGrowthState = 9, maxHarvestingGrowthState = 9, cutState = 11, witheredState = 10, sow = { 6, 7 } })
fruit("MAIZE", { literPerSqm = 1.1, minHarvestingGrowthState = 7, maxHarvestingGrowthState = 7, cutState = 9, witheredState = 8, sow = { 2, 3 } })
fruit("SOYBEAN", { literPerSqm = 0.5, minHarvestingGrowthState = 7, maxHarvestingGrowthState = 7, cutState = 9, witheredState = 8, sow = { 2, 3 } })
fruit("GRASS", { literPerSqm = 1.4, fill = "GRASS_WINDROW", minHarvestingGrowthState = 4, maxHarvestingGrowthState = 4, cutState = 5, regrows = true })
fruit("MUSTARD", { literPerSqm = 0, isCatchCrop = true, minHarvestingGrowthState = 2, maxHarvestingGrowthState = 2, cutState = 3 })
fruit("MEADOW", { literPerSqm = 1.1, fill = "GRASS_WINDROW", allowsSeeding = false, regrows = true, minHarvestingGrowthState = 4, maxHarvestingGrowthState = 4, cutState = 5 })
g_fruitTypeManager = {
    categories = {}, categoryIndexToFruitTypeIndex = {},
    getFruitTypes = function() return fruits end,
    getFruitTypeByIndex = function(_, i) return fruits[i] end,
    getFruitTypeByName = function(_, n)
        for _, f in ipairs(fruits) do if f.name == string.upper(n) then return f end end
    end,
    getFruitTypeIndexByFillTypeIndex = function() return nil end,
}

-- fields: 100 x 100 m squares in a row, 200 m apart
FieldGroundType = { NONE = 0, STUBBLE_TILLAGE = 1, CULTIVATED = 2, PLOWED = 3, SEEDBED = 4, SOWN = 5, GRASS = 6 }
FieldDensityMap = { STUBBLE_SHRED_LEVEL = 9 }
fields, owners = {}, {}
local nodes = {}
function getWorldTranslation(node) return nodes[node][1], 0, nodes[node][2] end
function addNode(x, z) nodes[#nodes + 1] = { x, z } return #nodes end
function addField(id, owner, state)
    local x = id * 200
    local field = { farmland = { id = id }, posX = x, posZ = 0, areaHa = 1 + id % 5, state = state,
        polygonPoints = { addNode(x - 50, -50), addNode(x + 50, -50), addNode(x + 50, 50), addNode(x - 50, 50) } }
    function field:getId() return id end
    function field:getCenterOfFieldWorldPosition() return self.posX, self.posZ end
    function field:getFieldState() return { fruitTypeIndex = self.state.fruit or 0 } end
    fields[#fields + 1] = field
    owners[id] = owner
    return field
end
local function fieldAt(x, z)
    if math.abs(z) > 50 then return nil end
    for _, f in ipairs(fields) do if math.abs(f.posX - x) <= 50 then return f end end
end
numSamples = 0
FieldState = { new = function()
    return { update = function(self, x, z)
        numSamples = numSamples + 1
        local f = fieldAt(x, z)
        local s = f ~= nil and f.state or { ground = 0 }
        if s.sample ~= nil then s = s.sample(x - f.posX, z) end
        self.groundType, self.fruitTypeIndex, self.growthState = s.ground or 5, s.fruit or 0, s.growth or 0
        self.weedState, self.sprayLevel, self.limeLevel = s.weed or 0, s.spray or 2, s.lime or 3
        self.rollerLevel, self.plowLevel, self.stubbleShredLevel = s.roller or 0, s.plow or 1, s.shred or 1
    end }
end }
addField(1, 1, { fruit = 1, growth = 8 })                                  -- ripe wheat
addField(2, 1, { ground = 1, plow = 0, lime = 0, shred = 0 })              -- empty
addField(3, 1, { fruit = 3, growth = 4, weed = 3, roller = 1, spray = 0 }) -- growing canola
addField(4, 1, { fruit = 2, growth = 9, ground = 1, shred = 0 })           -- barley stubble
addField(5, 2, { fruit = 4, growth = 7 })                                  -- ripe corn of farm 2
addField(6, 2, { ground = 2 })
addField(7, 0, { fruit = 1, growth = 3 })
addField(8, 1, { fruit = 6, growth = 2, ground = 6 })                      -- grass
g_fieldManager = { sprayLevelMaxValue = 2, limeLevelMaxValue = 3, plowLevelMaxValue = 1,
    getFields = function() return fields end }
g_farmlandManager = {
    getFarmlandOwner = function(_, id) return owners[id] or 0 end,
    getFarmlandIdAtWorldPosition = function(_, x, z) local f = fieldAt(x, z) return f ~= nil and f.farmland.id or 0 end,
    getFarmlandById = function(_, id) return { id = id } end,
}

-- users and farms
farms = { { farmId = 1 }, { farmId = 2 } }
users, farmOfUser, players, playersByConnection = {}, {}, {}, {}
function newSender(userId, farmId, name, isAdmin)
    local connection = { userId = userId, sent = {} }
    function connection:getIsServer() return false end
    function connection:sendEvent(event) table.insert(self.sent, event) end
    users[connection] = { getIsMasterUser = function() return isAdmin end, getNickname = function() return name end }
    farmOfUser[userId] = { farmId = farmId }
    players[#players + 1] = { userId = userId, farmId = farmId, connection = connection }
    playersByConnection[connection] = players[#players]
    return connection
end
toServer = { sent = {}, getIsServer = function() return true end,
    sendEvent = function(self, event) table.insert(self.sent, event) end }
g_farmManager = {
    getFarms = function() return farms end,
    getFarmById = function(_, id) return farms[id] end,
    getFarmByUserId = function(_, id) return farmOfUser[id] end,
}

-- placeables
placeables, vehicles, productionPoints, storages = {}, {}, {}, {}
local function networkObject(object, id, uniqueId)
    object.networkId = id
    networkObjects[id] = object
    object.getUniqueId = function() return uniqueId end
    return object
end
local function placeable(id, owner, name, d)
    d.ownerFarmId = owner
    d.getOwnerFarmId = function(self) return self.ownerFarmId end
    d.getName = function() return name end
    placeables[#placeables + 1] = networkObject(d, id, "placeable" .. id)
    return d
end
local function storage(owner, levels, capacity)
    local s = { ownerFarmId = owner, fillLevels = {}, fillTypes = {}, capacities = {}, capacity = capacity }
    for name, level in pairs(levels) do s.fillLevels[FT[name]] = level s.fillTypes[FT[name]] = true end
    s.getCapacity = function(self) return self.capacity end
    s.getOwnerFarmId = function(self) return self.ownerFarmId end
    return s
end
local function cluster(age, num, subType, d)
    d = d or {}
    d.age, d.numAnimals, d.subTypeIndex, d.health = age, num, subType, d.health or 80
    d.getSellPrice = function() return 500 + age end
    return d
end
local function barn(id, owner, name, typeIndex, count, max, food, clusters, levels)
    return placeable(id, owner, name, {
        spec_husbandryAnimals = { animalTypeIndex = typeIndex },
        spec_husbandryFood = { litersPerHour = 20, fillTypes = { FT.GRASS_WINDROW, FT.DRYGRASS_WINDROW, FT.SILAGE },
            fillLevels = { [FT.GRASS_WINDROW] = food } },
        spec_husbandryStraw = { inputLitersPerHour = 8, inputFillType = FT.STRAW, outputFillType = FT.MANURE },
        spec_husbandryLiquidManure = { fillType = FT.LIQUIDMANURE },
        spec_husbandryWater = { litersPerHour = 10, fillType = FT.WATER },
        spec_husbandryPallets = { palletLimitReached = true, fillTypes = {} },
        getNumOfAnimals = function() return count end, getMaxNumOfAnimals = function() return max end,
        getAnimalTypeIndex = function() return typeIndex end, getClusters = function() return clusters end,
        getTotalFood = function() return food end, getFoodCapacity = function() return 10000 end,
        getProductionFactor = function() return 0.4 end,
        getConditionInfos = function()
            return { { title = "Straw", ratio = levels[1] }, { title = "Manure", ratio = levels[2], invertedBar = true },
                { title = "Slurry (no tank)", ratio = levels[3], invertedBar = true }, { title = "Animals", valueText = "5" } }
        end,
    })
end
barn(101, 1, "Cow barn", 1, 20, 20, 500, { cluster(30, 12, 1), cluster(60, 8, 1), }, { 0.05, 0.9, 0.99 })
barn(102, 1, "Cow barn", 1, 5, 20, 8000, { cluster(10, 5, 1) }, { 0.5, 0.1, 0.1 })
barn(103, 2, "Pig barn", 2, 10, 50, 100, { cluster(7, 10, 2) }, { 0.5, 0.95, 0.1 })
placeable(110, 1, "Silo", { spec_silo = { storages = { storage(1, { WHEAT = 95000, STRAW = 100 }, 100000) } } })
placeable(111, 2, "Silo", { spec_silo = { storages = { storage(2, { BARLEY = 1000 }, 100000) } } })
placeable(120, 1, "Bakery", {})
placeable(130, 1, "Beehive", { spec_beehive = {} })
placeable(140, 1, "Bunker", { spec_bunkerSilo = { bunkerSilo = { fillLevel = 4000, state = 1, inputFillType = FT.CHAFF, outputFillType = FT.SILAGE } } })
BunkerSilo = { STATE_FERMENTED = 3 }
storages = { placeables[4].spec_silo.storages[1], placeables[5].spec_silo.storages[1] }
local bread = { id = "flour", name = "Flour", cyclesPerMonth = 100, inputs = { { type = FT.WHEAT, amount = 50 } }, outputs = { { type = FT.FLOUR, amount = 40 } } }
local bread2 = { id = "flour2", name = "Flour from barley", cyclesPerMonth = 100, inputs = { { type = FT.BARLEY, amount = 50 } }, outputs = { { type = FT.FLOUR, amount = 40 } } }
local bakery = { ownerFarmId = 1, owningPlaceable = placeables[6], productions = { bread, bread2 }, activeProductions = { bread2 },
    storage = storage(1, { WHEAT = 100, BARLEY = 0, FLOUR = 9900 }, 10000), getName = function() return "Bakery" end }
networkObject(bakery, 121, "production121")
productionPoints = { bakery }
local function vehicle(id, owner, name, damage, fuel, def)
    vehicles[#vehicles + 1] = networkObject({ ownerFarmId = owner, spec_wearable = {}, spec_motorized = {},
        getOwnerFarmId = function(self) return self.ownerFarmId end,
        getName = function() return name end, getDamageAmount = function() return damage end,
        getConsumerFillUnitIndex = function(_, ft) return ft == FT.DIESEL and 1 or ft == FT.DEF and 2 or nil end,
        getFillUnitFillLevelPercentage = function(_, unit) return unit == 1 and fuel or def end }, id, "vehicle" .. id)
end
vehicle(201, 1, "Tractor", 0.85, 0.05, 0.02)
vehicle(202, 1, "Harvester", 0.1, 0.9, 0.9)
vehicle(203, 2, "Tractor", 0.7, 0.15, 0.9)
local sellingStation = { stationName = "Mill", acceptedFillTypes = { [FT.WHEAT] = true },
    getEffectiveFillTypePrice = function() return 0.52 end }
local function curve(fn) return { get = function(_, age) return fn(age) end } end
g_currentMission = {
    time = 0, terrainSize = 2048, isMasterUser = true, nodeToObject = {},
    getIsServer = function() return g_server ~= nil end,
    getFarmId = function() return g_localPlayer ~= nil and g_localPlayer.farmId or 0 end,
    getFruitPixelsToSqm = function() return 1 end,
    environment = { currentMonotonicDay = 42, currentDay = 42, dayTime = 36000000, daysPerPeriod = 1, currentPeriod = 2, currentYear = 4 },
    missionInfo = { savegameDirectory = "savegame1", mapId = "TestMap", growthMode = 1, weedsEnabled = true,
        limeRequired = true, plowingRequiredEnabled = true },
    missionDynamicInfo = { isMultiplayer = true },
    userManager = {
        getUserByConnection = function(_, c) return users[c] end,
        getUserIdByConnection = function(_, c) return users[c] ~= nil and c.userId or nil end,
    },
    playerSystem = { players = players, playersByConnection = playersByConnection },
    placeableSystem = { placeables = placeables },
    vehicleSystem = { vehicles = vehicles },
    storageSystem = { storages = storages, getUnloadingStations = function() return { sellingStation } end },
    productionChainManager = { productionPoints = productionPoints,
        getProductionPointsForFarmId = function(_, farmId)
            local out = {}
            for _, p in ipairs(productionPoints) do if p.ownerFarmId == farmId then out[#out + 1] = p end end
            return out
        end },
    beehiveSystem = { getFarmBeehivePalletSpawner = function() return nil end },
    weedSystem = { getHerbicideReplacements = function() return { weed = { replacements = { [3] = 7 } } } end },
    fieldGroundSystem = { getMaxValue = function() return 1 end },
    animalFoodSystem = { mixtures = {}, getMixturesByAnimalTypeIndex = function(_, t) return t == 1 and { FT.FORAGE } or {} end,
        getMixtureByFillType = function() return nil end },
    animalSystem = { animalTypes = { { name = "COW" }, { name = "PIG" } }, subTypes = {
        { name = "COW_HOLSTEIN", typeIndex = 1, reproductionDurationMonth = 10, reproductionMinAgeMonth = 18,
            output = { milk = { fillType = FT.MILK, curve = curve(function(a) return a < 24 and 0 or a < 48 and 100 or 30 end) } },
            sellPrice = curve(function(a) return a <= 36 and 500 + a * 20 or 1220 - (a - 36) * 10 end) },
        { name = "PIG_LANDRACE", typeIndex = 2, reproductionDurationMonth = 4, reproductionMinAgeMonth = 6,
            sellPrice = curve(function(a) return a <= 8 and 100 + a * 30 or 340 - (a - 8) * 10 end) },
    } },
}
broadcasts = {}
server = { broadcastEvent = function(_, event) table.insert(broadcasts, event) end }
g_server = server
g_client = { getServerConnection = function() return toServer end }
function setLocalFarm(farmId)
    g_localPlayer = farmId ~= nil and { farmId = farmId, getNickname = function() return "Host" end } or nil
end
setLocalFarm(1)

texts = {}
g_i18n = {
    hasText = function(_, key) return texts[key] ~= nil end,
    getText = function(_, key) return texts[key] or ("Missing '" .. key .. "'") end,
    formatMoney = function(_, v) return string.format("%d €", math.floor(v + 0.5)) end,
    formatNumber = function(_, v, precision) return string.format("%." .. (precision or 0) .. "f", v) end,
    formatPeriod = function(_, period) return ({ "March", "April", "May", "June", "July", "August", "September", "October",
        "November", "December", "January", "February" })[period or g_currentMission.environment.currentPeriod] end,
}

-- passes an event through the simulated stream
function transfer(event, connection)
    stream = {}
    event:writeStream(0, connection)
    getmetatable(event).__index.emptyNew():readStream(0, connection)
    assert(#stream == 0, "stream not read completely")
end

-- the working machines the mod hooks into
Combine = { RAIN_YIELD_REDUCTION = 0.25, DAMAGED_YIELD_REDUCTION = 0.2 }
function Combine:addCutterArea(area, liters) return liters * (self.threshingScale or 1) * (1 - (self.damage or 0) * 0.2) end
SowingMachine = { DAMAGED_USAGE_INCREASE = 0.3, processSowingMachineArea = function(self) return self.changedArea, self.changedArea end }
FertilizingSowingMachine = { processSowingMachineArea = function(self, superFunc, ...) return superFunc(self, ...) end }
Sprayer = { onEndWorkAreaProcessing = function() end }
function machineOn(fieldId, d)
    d = d or {}
    d.rootNode = addNode(fieldId * 200, 0)
    d.getVehicleDamage = function(self) return self.damage or 0 end
    d.spec_sowingMachine = { seedUsageScale = 1, seedFillType = FT.SEEDS, workAreaParameters = { seedsFruitType = d.sows } }
    return d
end

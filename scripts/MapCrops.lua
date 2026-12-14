-- The crops of the map with their families and yields, and which of them may be recommended.

MapCrops = {}

--- Crops that are only recommended after a player has enabled them.
MapCrops.DEFAULT_OFF = {
    POPLAR = true,
    COTTON = true,
    SUGARCANE = true,
    RICE = true, RICELONGGRAIN = true,
    GRAPE = true, OLIVE = true,
}

MapCrops.SOURCE_KNOWN = 1
MapCrops.SOURCE_DERIVED = 2
MapCrops.SOURCE_UNKNOWN = 3

--- Names of all crops that can be sown, sorted by name.
MapCrops.names = {}

--- Family, yield and properties by name.
MapCrops.infos = {}

MapCrops.disabledCrops = {}
MapCrops.hasDefaults = false

--- Families of the base tables, without the ones derived for the fruit types of the map.
MapCrops.knownFamilies = nil

local CATEGORY_FAMILY = {
    CEREALS = "cereal", GRAIN = "cereal", GRAINS = "cereal",
    OILSEEDS = "oil", OILSEED = "oil",
    ROOTCROPS = "root", ROOTCROP = "root", VEGETABLES = "root", VEGETABLE = "root",
    GRASSES = "grass", GRASS = "grass",
    LEGUMES = "legume", LEGUME = "legume",
    CATCHCROPS = "cover", COVERCROPS = "cover",
}

--- Parts of names, checked in this order.
local NAME_FAMILY = {
    { "OILSEEDRADISH", "cover" }, { "CATCHCROP", "cover" }, { "MUSTARD", "cover" },
    { "MAIZE", "maize" }, { "CORN", "maize" },
    { "WHEAT", "cereal" }, { "BARLEY", "cereal" }, { "RYE", "cereal" },
    { "OAT", "cereal" }, { "SPELT", "cereal" }, { "TRITICALE", "cereal" },
    { "SORGHUM", "cereal" }, { "MILLET", "cereal" }, { "RICE", "cereal" },
    { "SOY", "legume" }, { "BEAN", "legume" }, { "PEA", "legume" },
    { "LENTIL", "legume" }, { "LUPIN", "legume" }, { "CLOVER", "legume" },
    { "ALFALFA", "legume" }, { "VETCH", "legume" },
    { "GRASS", "grass" }, { "MEADOW", "grass" }, { "HAY", "grass" },
    { "POTATO", "root" }, { "BEET", "root" }, { "CARROT", "root" },
    { "PARSNIP", "root" }, { "ONION", "root" }, { "TURNIP", "root" },
    { "CABBAGE", "brassica" }, { "CANOLA", "brassica" }, { "RAPE", "brassica" },
    { "SUNFLOWER", "oil" }, { "OLIVE", "oil" }, { "PEANUT", "oil" },
    { "COTTON", "cotton" }, { "CANE", "cane" },
}

--- Returns the family of a fruit type and how it was found.
local function getFamily(name, categories)
    if MapCrops.knownFamilies[name] ~= nil then
        return MapCrops.knownFamilies[name], MapCrops.SOURCE_KNOWN
    end
    for _, category in ipairs(categories or {}) do
        if CATEGORY_FAMILY[category] ~= nil then
            return CATEGORY_FAMILY[category], MapCrops.SOURCE_DERIVED
        end
    end
    for _, entry in ipairs(NAME_FAMILY) do
        if string.find(name, entry[1], 1, true) ~= nil then
            return entry[2], MapCrops.SOURCE_DERIVED
        end
    end
    return name, MapCrops.SOURCE_UNKNOWN
end

--- Returns the names of the categories by fruit type index.
local function getCategoriesByFruitType()
    local result = {}
    for name, categoryIndex in pairs(g_fruitTypeManager.categories or {}) do
        local fruitTypeIndices = (g_fruitTypeManager.categoryIndexToFruitTypeIndex or {})[categoryIndex]
        for _, fruitTypeIndex in ipairs(fruitTypeIndices or {}) do
            result[fruitTypeIndex] = result[fruitTypeIndex] or {}
            table.insert(result[fruitTypeIndex], string.upper(name))
        end
    end
    return result
end

local function getProducts(fruitType)
    local products = {}
    if fruitType.fillType ~= nil then
        table.insert(products, string.upper(fruitType.fillType.name))
    end
    if fruitType.windrowFillType ~= nil then
        local name = string.upper(fruitType.windrowFillType.name)
        if name ~= products[1] then
            table.insert(products, name)
        end
    end
    return products
end

local function getYield(fruitType)
    local litersPerSqm = fruitType.literPerSqm or 0
    return litersPerSqm > 0 and math.floor(litersPerSqm * 10000 + 0.5) or nil
end

--- Returns nil for crops that are not harvested.
local function getKnownYield(name)
    local yield = CropRotationData.YIELD_L_PER_HA[name] or 0
    return yield > 0 and yield or nil
end

local function loadFruitType(fruitType, categories)
    local name = string.upper(fruitType.name)
    local products = getProducts(fruitType)
    if #products > 0 then
        CropRotationData.FRUIT_PRODUCTS[name] = products
    end
    CropRotationData.YIELD_L_PER_HA[name] = getYield(fruitType) or CropRotationData.YIELD_L_PER_HA[name]
    if fruitType.isCatchCrop then
        CropRotationData.COVER_CROPS[name] = true
    end

    local family, source = getFamily(name, categories)
    CropRotationData.FAMILY[name] = family
    CropRotationData.FAMILY_ROLE[family] = CropRotationData.FAMILY_ROLE[family] or "neutral"
    CropRotationData.FAMILY_BREAK[family] = CropRotationData.FAMILY_BREAK[family] or 1

    MapCrops.infos[name] = {
        family = family,
        source = source,
        yield = getKnownYield(name),
        isCoverCrop = CropRotationData.isCoverCrop(name),
        isPerennial = fruitType.regrows == true,
        isSeedable = fruitType.allowsSeeding ~= false,
    }
    if MapCrops.infos[name].isSeedable then
        table.insert(MapCrops.names, name)
    end
end

local function applyDefaults()
    for _, name in ipairs(MapCrops.names) do
        local info = MapCrops.infos[name]
        if MapCrops.DEFAULT_OFF[name] or (info.source == MapCrops.SOURCE_UNKNOWN and info.isPerennial) then
            MapCrops.disabledCrops[name] = true
        end
    end
end

--- Reads the fruit types of the map and extends the tables of CropRotationData with them.
function MapCrops.load()
    if MapCrops.knownFamilies == nil then
        MapCrops.knownFamilies = {}
        for name, family in pairs(CropRotationData.FAMILY) do
            MapCrops.knownFamilies[name] = family
        end
    end

    MapCrops.names = {}
    MapCrops.infos = {}
    local categories = getCategoriesByFruitType()
    for _, fruitType in ipairs(g_fruitTypeManager:getFruitTypes()) do
        loadFruitType(fruitType, categories[fruitType.index])
    end
    table.sort(MapCrops.names)

    if not MapCrops.hasDefaults then
        MapCrops.hasDefaults = true
        applyDefaults()
    end
    RecommendationEngine.resetMarketScores()
end

--- Other mods change the yields during the game.
function MapCrops.refreshYields()
    local hasChanged = false
    for _, fruitType in ipairs(g_fruitTypeManager:getFruitTypes()) do
        local name = string.upper(fruitType.name)
        local yield = getYield(fruitType)
        if yield ~= nil and yield ~= CropRotationData.YIELD_L_PER_HA[name] then
            CropRotationData.YIELD_L_PER_HA[name] = yield
            if MapCrops.infos[name] ~= nil then
                MapCrops.infos[name].yield = yield
            end
            hasChanged = true
        end
    end
    if hasChanged then
        RecommendationEngine.resetMarketScores()
    end
end

--- Returns the names of the crops that may be recommended.
function MapCrops.getEnabled()
    local names = {}
    for _, name in ipairs(MapCrops.names) do
        if not MapCrops.disabledCrops[name] then
            table.insert(names, name)
        end
    end
    return names
end

function MapCrops.getIsEnabled(name)
    return not MapCrops.disabledCrops[name]
end

function MapCrops.setIsEnabled(name, isEnabled)
    MapCrops.disabledCrops[name] = not isEnabled or nil
    RecommendationEngine.resetMarketScores()
end

function MapCrops.serializeDisabled()
    local names = {}
    for name in pairs(MapCrops.disabledCrops) do
        table.insert(names, name)
    end
    table.sort(names)
    return table.concat(names, ",")
end

function MapCrops.deserializeDisabled(text)
    MapCrops.disabledCrops = {}
    MapCrops.hasDefaults = true
    for name in string.gmatch(text or "", "[^,%s]+") do
        MapCrops.disabledCrops[string.upper(name)] = true
    end
    RecommendationEngine.resetMarketScores()
end

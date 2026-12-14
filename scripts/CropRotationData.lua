-- Crop families, products, yields and growing times, and the bonus of a crop after the previous ones.

CropRotationData = {}

CropRotationData.FAMILY = {
    WHEAT = "cereal", WINTERWHEAT = "cereal", BARLEY = "cereal", WINTERBARLEY = "cereal",
    OAT = "cereal", RYE = "cereal", TRITICALE = "cereal", SPELT = "cereal",
    GREENRYE = "cereal", VETCHRYE = "cereal", SORGHUM = "cereal",
    RICE = "cereal", RICELONGGRAIN = "cereal",
    SOYBEAN = "legume", GREENBEAN = "legume", PEA = "legume", ALFALFA = "legume", CLOVER = "legume",
    GRASS = "grass", FIELDGRASS = "grass", MEADOW = "grass",
    MAIZE = "maize", SILAGEMAIZE = "maize",
    POTATO = "root", SUGARBEET = "root", BEETROOT = "root", CARROT = "root", PARSNIP = "root", SPINACH = "root",
    CANOLA = "brassica",
    SUNFLOWER = "oil",
    SUGARCANE = "cane", COTTON = "cotton",
    OILSEEDRADISH = "cover", MUSTARD = "cover",
    HUMUSACTIVE = "cover", FLOWERINGCATCHCROP = "cover",
}

CropRotationData.COVER_CROPS = {
    OILSEEDRADISH = true, MUSTARD = true,
    HUMUSACTIVE = true, FLOWERINGCATCHCROP = true,
}

--- Builders improve the soil, feeders need a lot of nutrients.
CropRotationData.FAMILY_ROLE = {
    cereal = "neutral", legume = "builder", grass = "builder", cover = "builder",
    maize = "feeder", root = "feeder", brassica = "feeder", oil = "feeder",
    cane = "feeder", cotton = "feeder",
}

--- Years until a family should grow on the same field again.
CropRotationData.FAMILY_BREAK = {
    cereal = 1, legume = 2, grass = 0, cover = 0,
    maize = 1, root = 3, brassica = 4, oil = 4, cane = 1, cotton = 2,
}

--- Harvested products, the main product first. Extended with the fruit types of the map.
CropRotationData.FRUIT_PRODUCTS = {
    WHEAT = { "WHEAT", "STRAW" },
    WINTERWHEAT = { "WINTERWHEAT", "STRAW" },
    BARLEY = { "BARLEY", "STRAW" },
    WINTERBARLEY = { "WINTERBARLEY", "STRAW" },
    RYE = { "RYE", "STRAW" },
    TRITICALE = { "TRITICALE", "STRAW" },
    SPELT = { "SPELT", "STRAW" },
    OAT = { "OAT", "STRAW" },
    CANOLA = { "CANOLA" },
    SUNFLOWER = { "SUNFLOWER" },
    SOYBEAN = { "SOYBEAN" },
    MAIZE = { "MAIZE" },
    SILAGEMAIZE = { "SILAGE" },
    SORGHUM = { "SORGHUM" },
    POTATO = { "POTATO" },
    SUGARBEET = { "SUGARBEET" },
    BEETROOT = { "BEETROOT" },
    CARROT = { "CARROT" },
    PARSNIP = { "PARSNIP" },
    GREENBEAN = { "GREENBEAN" },
    PEA = { "PEA" },
    SPINACH = { "SPINACH" },
    COTTON = { "COTTON" },
    RICE = { "RICE" },
    RICELONGGRAIN = { "RICELONGGRAIN" },
    SUGARCANE = { "SUGARCANE" },
    GRASS = { "GRASS", "DRYGRASS", "SILAGE" },
    FIELDGRASS = { "GRASS", "DRYGRASS", "SILAGE" },
    MEADOW = { "GRASS", "DRYGRASS", "SILAGE" },
    ALFALFA = { "ALFALFA", "DRYALFALFA" },
    CLOVER = { "CLOVER", "DRYCLOVER" },
    VETCHRYE = { "GRASS", "SILAGE" },
    GREENRYE = { "GRASS", "SILAGE" },
    OILSEEDRADISH = {},
    MUSTARD = {},
    HUMUSACTIVE = {},
    FLOWERINGCATCHCROP = {},
}

--- Names of products without a translation in the game.
CropRotationData.DISPLAY_NAMES = {
    WHEAT = "Weizen",
    WINTERWHEAT = "Winterweizen",
    BARLEY = "Gerste",
    WINTERBARLEY = "Wintergerste",
    RYE = "Roggen",
    TRITICALE = "Triticale",
    SPELT = "Dinkel",
    OAT = "Hafer",
    CANOLA = "Raps",
    SUNFLOWER = "Sonnenblume",
    SOYBEAN = "Sojabohne",
    MAIZE = "Mais",
    SILAGEMAIZE = "Silomais",
    SORGHUM = "Sorghumhirse",
    POTATO = "Kartoffel",
    SUGARBEET = "Zuckerrübe",
    BEETROOT = "Rote Bete",
    CARROT = "Karotte",
    PARSNIP = "Pastinake",
    GREENBEAN = "Grüne Bohne",
    PEA = "Erbse",
    SPINACH = "Spinat",
    COTTON = "Baumwolle",
    RICE = "Reis",
    RICELONGGRAIN = "Langkornreis",
    SUGARCANE = "Zuckerrohr",
    GRASS = "Gras",
    FIELDGRASS = "Ackergras",
    MEADOW = "Wiese",
    ALFALFA = "Luzerne",
    CLOVER = "Klee",
    OILSEEDRADISH = "Ölrettich",
    MUSTARD = "Senf",
    HUMUSACTIVE = "Humusaktiv",
    FLOWERINGCATCHCROP = "Blühmischung",
    VETCHRYE = "Wickroggen",
    GREENRYE = "Grünroggen",
}

--- Yields in liters per hectare until the values of the map are known.
CropRotationData.YIELD_L_PER_HA = {
    WHEAT = 3250, WINTERWHEAT = 4500, BARLEY = 4000, WINTERBARLEY = 4800,
    RYE = 3500, TRITICALE = 4200, SPELT = 3600, OAT = 4750,
    CANOLA = 2400, SUNFLOWER = 1650, SOYBEAN = 2100,
    MAIZE = 7100, SILAGEMAIZE = 9200, SORGHUM = 1625,
    POTATO = 29420, SUGARBEET = 57800, BEETROOT = 28560,
    CARROT = 43480, PARSNIP = 28580,
    GREENBEAN = 4762, PEA = 5278, SPINACH = 23100,
    COTTON = 4970, RICE = 6600, RICELONGGRAIN = 9000, SUGARCANE = 113400,
    GRASS = 22500, FIELDGRASS = 25500, MEADOW = 19500,
    ALFALFA = 24800, CLOVER = 23700,
    VETCHRYE = 5332, GREENRYE = 5332,
    OILSEEDRADISH = 0, MUSTARD = 0, HUMUSACTIVE = 0, FLOWERINGCATCHCROP = 0,
}

CropRotationData.GROW_TIME_MONTHS = {
    WHEAT = 5, WINTERWHEAT = 9, BARLEY = 5, WINTERBARLEY = 9,
    RYE = 9, TRITICALE = 9, SPELT = 9, OAT = 4,
    CANOLA = 10, SUNFLOWER = 5, SOYBEAN = 5,
    MAIZE = 5, SILAGEMAIZE = 5, SORGHUM = 5,
    POTATO = 5, SUGARBEET = 6, BEETROOT = 4, CARROT = 4, PARSNIP = 5,
    GREENBEAN = 3, PEA = 3, SPINACH = 2,
    COTTON = 8, RICE = 5, RICELONGGRAIN = 6, SUGARCANE = 9,
    GRASS = 2, FIELDGRASS = 2, MEADOW = 2, ALFALFA = 2, CLOVER = 2,
    VETCHRYE = 6, GREENRYE = 6,
    OILSEEDRADISH = 2, MUSTARD = 2, HUMUSACTIVE = 2, FLOWERINGCATCHCROP = 2,
}

--- Yield of crops without any value, and the share of straw and other products besides the main one.
CropRotationData.DEFAULT_YIELD = 5000
CropRotationData.BYPRODUCT_SHARE = 0.4

--- Longest growing time if the seasonal growth is turned off.
CropRotationData.MAX_GROW_TIME_WITHOUT_SEASONS = 6

local function getFamily(crop)
    return crop ~= nil and CropRotationData.FAMILY[crop] or nil
end

local function getRole(crop)
    return CropRotationData.FAMILY_ROLE[getFamily(crop) or ""] or "neutral"
end

local function getIsSameFamily(crop, otherCrop)
    local family = getFamily(crop)
    return family ~= nil and family == getFamily(otherCrop)
end

function CropRotationData.isCoverCrop(crop)
    return crop ~= nil and CropRotationData.COVER_CROPS[crop] == true
end

function CropRotationData.getFamilyName(family)
    local key = family ~= nil and "fa_famname_" .. string.lower(family) or nil
    if key ~= nil and g_i18n:hasText(key) then
        return g_i18n:getText(key)
    end
    return nil
end

function CropRotationData.getCropName(crop)
    if crop == nil then
        return "?"
    end
    local key = string.upper(crop)
    local fillType = g_fillTypeManager:getFillTypeByName(key)
    if fillType ~= nil and fillType.title ~= nil and fillType.title ~= "" then
        return fillType.title
    end
    return CropRotationData.DISPLAY_NAMES[key] or crop
end

function CropRotationData.getGrowTimeMonths(crop)
    local months = CropRotationData.GROW_TIME_MONTHS[crop] or 5
    if SowingCalendar.getHasSeasons() then
        return months
    end
    return math.min(months, CropRotationData.MAX_GROW_TIME_WITHOUT_SEASONS)
end

function CropRotationData.getBreakPeriods(crop)
    return CropRotationData.FAMILY_BREAK[getFamily(crop) or ""] or 1
end

local function getPreviousCropBonus(previous, crop)
    if previous == crop then
        return -20
    elseif getIsSameFamily(previous, crop) then
        return -10
    end

    local previousRole, role = getRole(previous), getRole(crop)
    if previousRole == "builder" then
        return 12
    elseif previousRole == "feeder" then
        return role == "feeder" and -6 or 8
    end
    return role == "feeder" and 5 or 4
end

--- Returns the bonus in percent for a crop after the two previous crops of the field.
function CropRotationData.getPFBonus(previous, crop, beforePrevious)
    if getFamily(crop) == nil then
        return 0
    elseif previous == nil then
        return 5
    end

    local bonus = getPreviousCropBonus(previous, crop)
    if beforePrevious ~= nil and beforePrevious ~= previous then
        if beforePrevious == crop and CropRotationData.getBreakPeriods(crop) >= 2 then
            bonus = bonus - 8
        elseif getIsSameFamily(beforePrevious, crop) then
            bonus = bonus - 4
        elseif getRole(beforePrevious) == "builder" then
            bonus = bonus + 5
        end
    end
    return bonus
end

--- Adds the expected harvest of a field to the stocks.
function CropRotationData.addHarvest(storage, crop, area)
    local liters = (CropRotationData.YIELD_L_PER_HA[crop] or CropRotationData.DEFAULT_YIELD) * area / 10000
    for i, name in ipairs(CropRotationData.FRUIT_PRODUCTS[crop] or {}) do
        local share = i == 1 and 1 or CropRotationData.BYPRODUCT_SHARE
        storage[name] = (storage[name] or 0) + liters * share
    end
end

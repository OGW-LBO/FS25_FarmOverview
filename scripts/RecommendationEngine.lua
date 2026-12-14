-- Rates all crops for a field by crop rotation, stocks, needs of the animals and market value.

RecommendationEngine = {}

--- Stocks below or above these ranges in months are fully or not at all urgent.
RecommendationEngine.URGENT_MONTHS = 2
RecommendationEngine.SAFE_MONTHS = 8

--- Range of products that nobody needs on the farm.
RecommendationEngine.UNLIMITED_MONTHS = 99

--- Smaller amounts in liters count as no stock.
RecommendationEngine.MIN_STOCK = 500
RecommendationEngine.EMPTY_FARM_STOCK = 5000

--- Cover crops are rated by the condition of the soil instead of their products.
RecommendationEngine.COVER_CROP_SCORE = 0.3
RecommendationEngine.COVER_CROP_HEALING = 0.55
RecommendationEngine.DEFAULT_SOIL_HEALTH = 70
RecommendationEngine.POOR_SOIL_HEALTH = 65

--- Deduction for each field that already has the same recommendation.
RecommendationEngine.REPETITION_MALUS = 0.06
RecommendationEngine.MAX_REPETITION_MALUS = 0.25

--- Prices per liter for products without a price.
local FALLBACK_PRICES = {
    WHEAT = 0.39, WINTERWHEAT = 0.42, BARLEY = 0.36, WINTERBARLEY = 0.38, RYE = 0.36,
    TRITICALE = 0.40, SPELT = 0.65, OAT = 0.45, CANOLA = 0.75, SUNFLOWER = 0.80,
    SOYBEAN = 0.85, MAIZE = 0.38, SORGHUM = 0.45, POTATO = 0.18, SUGARBEET = 0.12,
    BEETROOT = 0.45, CARROT = 0.35, PARSNIP = 0.40, GREENBEAN = 0.90, PEA = 0.60,
    SPINACH = 0.55, COTTON = 1.25, SILAGE = 0.15, GRASS = 0.05, DRYGRASS = 0.12,
    ALFALFA = 0.14, CLOVER = 0.13,
}

RecommendationEngine.marketScores = nil

local function getPricePerLiter(name)
    local fillType = g_fillTypeManager:getFillTypeByName(name)
    if fillType ~= nil and (fillType.pricePerLiter or 0) > 0 then
        return fillType.pricePerLiter
    end
    return FALLBACK_PRICES[name] or 0
end

--- Returns the revenue per hectare of each crop compared to the best one.
local function getMarketScores()
    if RecommendationEngine.marketScores == nil then
        local scores, maxRevenue = {}, 0
        for _, crop in ipairs(MapCrops.getEnabled()) do
            local product = (CropRotationData.FRUIT_PRODUCTS[crop] or {})[1]
            local revenue = 0
            if product ~= nil then
                revenue = getPricePerLiter(product) * (CropRotationData.YIELD_L_PER_HA[crop] or 0)
            end
            scores[crop] = revenue
            maxRevenue = math.max(maxRevenue, revenue)
        end
        for crop, revenue in pairs(scores) do
            scores[crop] = maxRevenue > 0 and revenue / maxRevenue or 0
        end
        RecommendationEngine.marketScores = scores
    end
    return RecommendationEngine.marketScores
end

function RecommendationEngine.resetMarketScores()
    RecommendationEngine.marketScores = nil
end

local function getMonths(stock, monthlyNeed)
    if monthlyNeed > 0 then
        return stock / monthlyNeed
    end
    return stock > RecommendationEngine.MIN_STOCK and RecommendationEngine.UNLIMITED_MONTHS or 0
end

local function getUrgency(months)
    local urgentMonths, safeMonths = RecommendationEngine.URGENT_MONTHS, RecommendationEngine.SAFE_MONTHS
    return 1 - math.min(1, math.max(0, (months - urgentMonths) / (safeMonths - urgentMonths)))
end

--- Returns the monthly need of a product of animals, bedding and productions.
function RecommendationEngine.getMonthlyNeed(needs, name)
    return (needs.feed[name] or 0) + (needs.bedding[name] or 0) + (needs.production[name] or 0)
end

local function getRotationScore(fieldInfo, crop)
    local previous, beforePrevious = fieldInfo.prevFruit, nil
    if fieldInfo.currentFruit ~= nil then
        previous, beforePrevious = fieldInfo.currentFruit, fieldInfo.prevFruit
    end
    local bonus = CropRotationData.getPFBonus(previous, crop, beforePrevious)
    return math.min(1, math.max(0, (bonus + 25) / 40)), bonus
end

--- Returns the score and the range in months after the harvest of the product that runs out first.
local function getStorageScore(crop, products, storage, needs, area)
    local harvest = (CropRotationData.YIELD_L_PER_HA[crop] or CropRotationData.DEFAULT_YIELD) * area / 10000
    local growMonths = CropRotationData.getGrowTimeMonths(crop)
    local monthsNow, monthsAfterHarvest = RecommendationEngine.UNLIMITED_MONTHS, RecommendationEngine.UNLIMITED_MONTHS
    local isNeeded, totalStock = false, 0

    for _, name in ipairs(products) do
        local stock = storage[name] or 0
        local monthlyNeed = RecommendationEngine.getMonthlyNeed(needs, name)
        local stockAtHarvest = math.max(0, stock - monthlyNeed * growMonths)
        monthsNow = math.min(monthsNow, getMonths(stock, monthlyNeed))
        monthsAfterHarvest = math.min(monthsAfterHarvest, getMonths(stockAtHarvest + harvest, monthlyNeed))
        isNeeded = isNeeded or monthlyNeed > 0
        totalStock = totalStock + stock
    end

    local score = 0
    if isNeeded then
        score = getUrgency(monthsNow) * 0.6 + getUrgency(monthsAfterHarvest) * 0.4
    elseif #products > 0 and totalStock < RecommendationEngine.MIN_STOCK then
        score = 0.3
    end
    return score, monthsAfterHarvest
end

local function getAnimalScore(products, storage, needs)
    local score = 0
    for _, name in ipairs(products) do
        local monthlyNeed = (needs.feed[name] or 0) + (needs.bedding[name] or 0)
        if monthlyNeed > 0 then
            local months = getMonths(storage[name] or 0, monthlyNeed) + (needs.replacementMonths[name] or 0)
            score = math.max(score, getUrgency(months))
        end
    end
    return score
end

--- Rates the ingredients of the mixed ration that the animals do not eat on their own.
local function getRationScore(products, storage, needs)
    local score = 0
    for _, name in ipairs(needs.usesRation and products or {}) do
        local share = FeedAnalyzer.ration[name] or 0
        if share > 0 and (needs.feed[name] or 0) == 0 then
            local months = getMonths(storage[name] or 0, (needs.feed.SILAGE or 0) * share)
                + (needs.replacementMonths[name] or 0)
            score = math.max(score, getUrgency(months) * share)
        end
    end
    return math.min(score, 1)
end

local function getWeights(storage, needs)
    local hasAnimals = #needs.husbandries > 0
    local weights = {
        rotation = 0.32,
        storage = 0.22,
        animals = hasAnimals and 0.26 or 0,
        ration = hasAnimals and needs.usesRation and 0.08 or 0,
        market = hasAnimals and 0.12 or 0.30,
    }

    local totalStock = 0
    for _, liters in pairs(storage) do
        totalStock = totalStock + liters
    end
    if totalStock < RecommendationEngine.EMPTY_FARM_STOCK then
        weights.storage = weights.storage + 0.10
        weights.rotation = weights.rotation - 0.05
    end

    local sum = 0
    for _, weight in pairs(weights) do
        sum = sum + weight
    end
    for name, weight in pairs(weights) do
        weights[name] = weight / sum
    end
    return weights
end

local function getCoverCropScore(fieldInfo)
    local health = RecommendationEngine.DEFAULT_SOIL_HEALTH
    if fieldInfo.field ~= nil and SoilSettings.values.enabled then
        health = SoilHealth.getForField(fieldInfo.field) or health
    end
    local poorHealth = RecommendationEngine.POOR_SOIL_HEALTH
    local needForHealing = math.max(0, (poorHealth - health) / poorHealth)
    return RecommendationEngine.COVER_CROP_SCORE + needForHealing * RecommendationEngine.COVER_CROP_HEALING
end

--- Returns all crops for a field, the best one first.
--- @param numUses table? number of fields that already have the crop as recommendation
function RecommendationEngine.recommendForField(fieldInfo, storage, needs, numUses)
    local weights = getWeights(storage, needs)
    local marketScores = getMarketScores()
    local recommendations = {}

    for _, crop in ipairs(MapCrops.getEnabled()) do
        if crop ~= fieldInfo.currentFruit then
            local products = CropRotationData.FRUIT_PRODUCTS[crop] or {}
            local rotationScore, bonus = getRotationScore(fieldInfo, crop)
            local storageScore, months = getStorageScore(crop, products, storage, needs, fieldInfo.area)
            local score
            if CropRotationData.isCoverCrop(crop) then
                score = getCoverCropScore(fieldInfo)
            else
                score = rotationScore * weights.rotation + storageScore * weights.storage
                    + getAnimalScore(products, storage, needs) * weights.animals
                    + getRationScore(products, storage, needs) * weights.ration
                    + (marketScores[crop] or 0) * weights.market
            end

            local numRepetitions = numUses ~= nil and numUses[crop] or 0
            score = score - math.min(RecommendationEngine.MAX_REPETITION_MALUS,
                RecommendationEngine.REPETITION_MALUS * numRepetitions)
            table.insert(recommendations, { crop = crop, displayName = CropRotationData.getCropName(crop),
                score = score, bonus = bonus, months = months })
        end
    end

    table.sort(recommendations, function(a, b)
        if a.score ~= b.score then
            return a.score > b.score
        end
        return a.crop < b.crop
    end)
    return recommendations
end

-- Calculates how much feed and bedding the barns need per month and which products can replace each other.

FeedAnalyzer = {}

--- Monthly needs per animal for barns that do not tell their consumption.
FeedAnalyzer.DEFAULT_NEEDS = {
    COW = { feed = { GRASS = 300, DRYGRASS = 200, SILAGE = 400 }, bedding = { STRAW = 150 } },
    PIG = { feed = { WHEAT = 200, BARLEY = 200, MAIZE = 150, SOYBEAN = 100, POTATO = 100 }, bedding = { STRAW = 100 } },
    SHEEP = { feed = { GRASS = 200, DRYGRASS = 150 }, bedding = { STRAW = 80 } },
    HORSE = { feed = { GRASS = 200, DRYGRASS = 200, OAT = 100 }, bedding = { STRAW = 200 } },
    CHICKEN = { feed = { WHEAT = 50, MAIZE = 50 }, bedding = {} },
}

--- Shares of the mixed ration until the recipe of the map is known.
FeedAnalyzer.DEFAULT_RATION = { SILAGE = 0.5, DRYGRASS = 0.25, STRAW = 0.25 }

FeedAnalyzer.ration = FeedAnalyzer.DEFAULT_RATION
FeedAnalyzer.isRationLoaded = false

--- Returns the shares of the ingredients of a mixture, or nil if there are less than two.
local function getIngredientShares(mixture)
    local shares, sum, numNames = {}, 0, 0
    for _, ingredient in pairs(mixture.ingredients or {}) do
        local weight = ingredient.weight or 0
        for _, fillTypeIndex in pairs(weight > 0 and ingredient.fillTypes or {}) do
            local name = StorageAnalyzer.getFillTypeName(fillTypeIndex)
            if name ~= nil then
                if shares[name] == nil then
                    numNames = numNames + 1
                end
                shares[name] = (shares[name] or 0) + weight
                sum = sum + weight
            end
        end
    end
    if numNames < 2 then
        return nil
    end
    for name, weight in pairs(shares) do
        shares[name] = weight / sum
    end
    return shares
end

local function getCowFeeds(husbandries)
    local names = {}
    for _, husbandry in ipairs(husbandries) do
        if husbandry.animalType == "COW" then
            for _, list in ipairs({ husbandry.mixtureTypes, husbandry.foodTypes }) do
                for _, name in ipairs(list) do
                    names[name] = true
                end
            end
        end
    end
    return names
end

--- Reads the recipe of the mixed ration as soon as the farm has cows that eat it.
local function loadRation(husbandries)
    local mixtures = g_currentMission.animalFoodSystem.mixtures
    if FeedAnalyzer.isRationLoaded or mixtures == nil then
        return
    end

    local isCowFeed = getCowFeeds(husbandries)
    for _, mixture in pairs(mixtures) do
        local name = StorageAnalyzer.getFillTypeName(mixture.fillTypeIndex)
        local shares = name ~= nil and isCowFeed[name] and getIngredientShares(mixture) or nil
        if shares ~= nil then
            FeedAnalyzer.ration = shares
            FeedAnalyzer.isRationLoaded = true
            return
        end
    end
end

local function addShares(shares, names, amounts)
    local sum = 0
    for _, name in ipairs(names) do
        local amount = amounts[name] or 0
        if amount > 0 then
            shares[name] = (shares[name] or 0) + amount
            sum = sum + amount
        end
    end
    return sum
end

--- Splits the need of a barn by the content of the trough, otherwise by the stocks or evenly.
local function splitNeed(need, names, troughMix, storage)
    local shares = {}
    local sum = addShares(shares, names, troughMix)
    if sum <= 0 then
        sum = addShares(shares, names, storage)
    end
    if sum <= 0 then
        local evenAmounts = {}
        for _, name in ipairs(names) do
            evenAmounts[name] = 1
        end
        sum = addShares(shares, names, evenAmounts)
    end
    for name, share in pairs(shares) do
        shares[name] = need * share / sum
    end
    return shares
end

--- Returns the first stored mixture of the barn with the shares of its ingredients.
local function getStoredMixture(names, storage)
    for _, name in ipairs(names) do
        if (storage[name] or 0) > 0 then
            local fillTypeIndex = g_fillTypeManager:getFillTypeIndexByName(name)
            local mixture = g_currentMission.animalFoodSystem:getMixtureByFillType(fillTypeIndex)
            local shares = mixture ~= nil and getIngredientShares(mixture) or nil
            if shares ~= nil then
                return name, shares
            end
        end
    end
    return nil
end

--- A farm that stores the finished ration does not need its missing ingredients.
local function moveToMixture(needs, names, storage)
    local mixtureName, shares = getStoredMixture(names, storage)
    if mixtureName == nil then
        return
    end

    local moved = 0
    for name in pairs(shares) do
        if name ~= mixtureName and needs[name] ~= nil and (storage[name] or 0) <= 0 then
            moved = moved + needs[name]
            needs[name] = nil
        end
    end
    if moved > 0 then
        needs[mixtureName] = (needs[mixtureName] or 0) + moved
    end
end

local function addNeeds(total, needs, factor)
    for name, liters in pairs(needs) do
        total[name] = (total[name] or 0) + liters * factor
    end
end

local function addDefaultNeeds(total, husbandry, key)
    local defaults = FeedAnalyzer.DEFAULT_NEEDS[husbandry.animalType]
    if defaults ~= nil then
        addNeeds(total, defaults[key], husbandry.count)
    end
end

local function addFeedNeeds(total, husbandry, storage)
    if husbandry.foodPerMonth > 0 and #husbandry.foodTypes > 0 then
        local needs = splitNeed(husbandry.foodPerMonth, husbandry.foodTypes, husbandry.troughMix, storage)
        moveToMixture(needs, husbandry.foodTypes, storage)
        addNeeds(total, needs, 1)
    else
        addDefaultNeeds(total, husbandry, "feed")
    end
end

local function addBeddingNeeds(total, husbandry)
    if husbandry.beddingPerMonth > 0 and husbandry.beddingType ~= nil then
        total[husbandry.beddingType] = (total[husbandry.beddingType] or 0) + husbandry.beddingPerMonth
    else
        addDefaultNeeds(total, husbandry, "bedding")
    end
end

local function addToFeedGroup(group, husbandry)
    local defaults = {}
    addDefaultNeeds(defaults, husbandry, "feed")
    if husbandry.foodPerMonth > 0 then
        group.need = group.need + husbandry.foodPerMonth
    else
        for _, liters in pairs(defaults) do
            group.need = group.need + liters
        end
    end

    group.stock = group.stock + husbandry.trough
    for _, name in ipairs(husbandry.foodTypes) do
        group.names[name] = true
    end
    if next(group.names) == nil then
        for name in pairs(defaults) do
            group.names[name] = true
        end
    end
end

--- Returns how many months each feed is covered by the other feeds of the same animals.
local function getReplacementMonths(husbandries, storage)
    local groups = {}
    for _, husbandry in ipairs(husbandries) do
        local group = groups[husbandry.animalType] or { need = 0, stock = 0, names = {} }
        groups[husbandry.animalType] = group
        addToFeedGroup(group, husbandry)
    end

    local months = {}
    for _, group in pairs(groups) do
        for name in pairs(group.names) do
            group.stock = group.stock + (storage[name] or 0)
        end
        for name in pairs(group.need > 0 and group.names or {}) do
            local others = group.stock - (storage[name] or 0)
            if others > 0 then
                months[name] = math.max(months[name] or 0, others / group.need)
            end
        end
    end
    return months
end

--- Returns the barns of a farm with their monthly needs.
function FeedAnalyzer.getNeeds(farmId, storage)
    local husbandries = AnimalAnalyzer.getHusbandries(farmId)
    loadRation(husbandries)

    local needs = { husbandries = husbandries, feed = {}, bedding = {}, usesRation = false }
    for _, husbandry in ipairs(husbandries) do
        addFeedNeeds(needs.feed, husbandry, storage)
        addBeddingNeeds(needs.bedding, husbandry)
        if #husbandry.mixtureTypes > 0 or husbandry.animalType == "COW" then
            needs.usesRation = true
        end
    end
    needs.replacementMonths = getReplacementMonths(husbandries, storage)
    return needs
end

function FeedAnalyzer.reset()
    FeedAnalyzer.ration = FeedAnalyzer.DEFAULT_RATION
    FeedAnalyzer.isRationLoaded = false
end

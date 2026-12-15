-- Reads the barns of a farm with their animals, troughs and monthly needs.

AnimalAnalyzer = {}

AnimalAnalyzer.LOW_PRODUCTIVITY = 0.55

AnimalAnalyzer.ADVICE_SELL = 1
AnimalAnalyzer.ADVICE_BUY = 2
AnimalAnalyzer.ADVICE_FULL = 3
AnimalAnalyzer.ADVICE_FEED = 4

local function getAnimalTypeName(animalTypeIndex)
    local animalSystem = g_currentMission.animalSystem
    local animalType = animalSystem.animalTypes ~= nil and animalSystem.animalTypes[animalTypeIndex] or nil
    if animalType == nil and animalSystem.getTypeByIndex ~= nil then
        animalType = animalSystem:getTypeByIndex(animalTypeIndex)
    end
    return animalType ~= nil and animalType.name ~= nil and string.upper(animalType.name) or nil
end

local function readCluster(cluster)
    return {
        age = cluster.age or 0,
        count = cluster.numAnimals or 0,
        subTypeIndex = cluster.subTypeIndex,
        value = cluster.getSellPrice ~= nil and cluster:getSellPrice() or nil,
        health = cluster.health,
        reproduction = cluster.reproduction or 0,
        isInseminated = cluster.isInseminated == true,
        monthsSinceBirth = cluster.monthsSinceLastBirth,
    }
end

--- Mods keep every animal in its own cluster, so equal ones are counted together.
local function mergeClusters(clusters)
    local groups, groupsByKey = {}, {}
    for _, cluster in pairs(clusters) do
        local group = readCluster(cluster)
        local key = string.format("%s#%s#%s#%s", tostring(group.subTypeIndex), tostring(group.age),
            group.health ~= nil and math.floor(group.health + 0.5) or "-", tostring(group.isInseminated))
        local existing = groupsByKey[key]
        if group.count > 0 and existing == nil then
            groupsByKey[key] = group
            table.insert(groups, group)
        elseif group.count > 0 then
            existing.count = existing.count + group.count
            existing.reproduction = math.max(existing.reproduction, group.reproduction)
            if group.monthsSinceBirth ~= nil then
                existing.monthsSinceBirth = math.max(existing.monthsSinceBirth or 0, group.monthsSinceBirth)
            end
        end
    end
    return groups
end

local function getMonthsToBirth(group, pregnancyMonths)
    if (pregnancyMonths or 0) <= 0 then
        return nil
    elseif group.isInseminated and group.monthsSinceBirth ~= nil then
        return math.max(0, pregnancyMonths - group.monthsSinceBirth)
    elseif group.reproduction > 0 then
        return math.max(0, pregnancyMonths * (1 - group.reproduction / 100))
    end
    return nil
end

local function addBreedData(group)
    local breed = AnimalBreeds.get(group.subTypeIndex) or {}
    group.breedName = breed.name
    group.bestSaleAge = breed.maxPriceAge
    group.isMale = breed.isMale == true
    group.maleSubTypeIndex = breed.maleSubTypeIndex
    group.maxOutput = breed.maxOutput or 0
    group.maxOutputAge = breed.maxOutputAge or 0
    group.output = AnimalBreeds.getCurveSum(breed.outputCurves or {}, group.age)
    group.canBreed = breed.breedingAge ~= nil and group.age >= breed.breedingAge
    group.isPregnant = group.isInseminated or group.reproduction > 0
    group.totalValue = group.value ~= nil and group.value * group.count or nil
    group.monthsToBirth = getMonthsToBirth(group, breed.pregnancyMonths)
end

--- Returns groups of equal animals, oldest first.
local function getGroups(placeable)
    local groups = mergeClusters(placeable:getClusters() or {})
    for _, group in ipairs(groups) do
        addBreedData(group)
    end
    table.sort(groups, function(a, b)
        if a.age ~= b.age then
            return a.age > b.age
        end
        return a.count > b.count
    end)
    return groups
end

local function getAverageAge(groups)
    local sum, count = 0, 0
    for _, group in ipairs(groups) do
        sum = sum + group.age * group.count
        count = count + group.count
    end
    return count > 0 and sum / count or nil
end

local function getProductivity(placeable)
    local factor = nil
    if placeable.getProductionFactor ~= nil then
        factor = placeable:getProductionFactor()
    elseif placeable.getGlobalProductionFactor ~= nil then
        factor = placeable:getGlobalProductionFactor()
    end
    if factor ~= nil and factor > 1 then
        return factor / 100
    end
    return factor
end

--- Returns the amount of feed in the trough and its fill types.
local function readTrough(placeable)
    local total, mix = 0, {}
    local spec = placeable.spec_husbandryFood
    for fillTypeIndex, liters in pairs(spec ~= nil and spec.fillLevels or {}) do
        if StorageAnalyzer.addAmount(mix, fillTypeIndex, liters) then
            total = total + liters
        end
    end
    if total <= 0 and placeable.getTotalFood ~= nil then
        total = placeable:getTotalFood() or 0
    end
    return total, mix
end

local function getFillTypeNames(fillTypes)
    local names = {}
    for _, fillTypeIndex in pairs(fillTypes or {}) do
        local name = StorageAnalyzer.getFillTypeName(fillTypeIndex)
        if name ~= nil then
            table.insert(names, name)
        end
    end
    return names
end

--- The game counts the needs per hour of a day, and a month has the needs of one day.
local function getMonthlyNeed(litersPerHour)
    return math.max(0, litersPerHour or 0) * 24
end

local function readNeeds(husbandry, placeable, animalTypeIndex)
    local food = placeable.spec_husbandryFood
    if food ~= nil then
        husbandry.foodPerMonth = getMonthlyNeed(food.litersPerHour)
        husbandry.foodTypes = getFillTypeNames(food.fillTypes)
        husbandry.feedPrice = AnimalFeedValue.getFeedPrice(husbandry.foodTypes)
    end

    local straw = placeable.spec_husbandryStraw
    if straw ~= nil then
        husbandry.beddingPerMonth = getMonthlyNeed(straw.inputLitersPerHour)
        husbandry.beddingType = StorageAnalyzer.getFillTypeName(straw.inputFillType)
    end

    husbandry.mixtureTypes = getFillTypeNames(
        g_currentMission.animalFoodSystem:getMixturesByAnimalTypeIndex(animalTypeIndex))
end

local function readHusbandry(placeable)
    local animalTypeIndex = placeable:getAnimalTypeIndex()
    local animalType = animalTypeIndex ~= nil and getAnimalTypeName(animalTypeIndex) or nil
    local count = placeable:getNumOfAnimals() or 0
    if animalType == nil or count <= 0 then
        return nil
    end

    local husbandry = { name = placeable:getName(), placeable = placeable, animalType = animalType, count = count,
        maxCount = placeable:getMaxNumOfAnimals() or 0, productivity = getProductivity(placeable),
        groups = getGroups(placeable), foodPerMonth = 0, foodTypes = {}, beddingPerMonth = 0 }
    husbandry.averageAge = getAverageAge(husbandry.groups)
    husbandry.trough, husbandry.troughMix = readTrough(placeable)
    readNeeds(husbandry, placeable, animalTypeIndex)
    husbandry.salePlan = AnimalSalePlan.create(husbandry)
    return husbandry
end

--- Returns the barns of a farm that contain animals, sorted by animal type and name.
function AnimalAnalyzer.getHusbandries(farmId)
    local husbandries = {}
    for _, placeable in ipairs(StorageAnalyzer.getOwnPlaceables(farmId)) do
        local husbandry = placeable.spec_husbandryAnimals ~= nil and readHusbandry(placeable) or nil
        if husbandry ~= nil then
            table.insert(husbandries, husbandry)
        end
    end
    table.sort(husbandries, function(a, b)
        if a.animalType ~= b.animalType then
            return a.animalType < b.animalType
        end
        return tostring(a.name) < tostring(b.name)
    end)
    return husbandries
end

--- Returns the most important advice for a barn, or nil.
function AnimalAnalyzer.getAdvice(husbandry)
    local plan = husbandry.salePlan
    if plan.numToSell > 0 then
        return AnimalAnalyzer.ADVICE_SELL
    elseif #plan.purchases > 0 then
        return AnimalAnalyzer.ADVICE_BUY
    elseif husbandry.maxCount > 0 and husbandry.count >= husbandry.maxCount then
        return AnimalAnalyzer.ADVICE_FULL
    elseif husbandry.productivity ~= nil and husbandry.productivity < AnimalAnalyzer.LOW_PRODUCTIVITY then
        return AnimalAnalyzer.ADVICE_FEED
    end
    return nil
end

--- Returns the names of everything the barns of a farm produce.
function AnimalAnalyzer.getFarmProducts(farmId)
    local products = {}
    local function add(fillTypeIndex)
        local name = StorageAnalyzer.getFillTypeName(fillTypeIndex)
        if name ~= nil then
            products[name] = true
        end
    end

    for _, placeable in ipairs(StorageAnalyzer.getOwnPlaceables(farmId)) do
        if placeable.spec_husbandryStraw ~= nil then
            add(placeable.spec_husbandryStraw.outputFillType)
        end
        if placeable.spec_husbandryLiquidManure ~= nil then
            add(placeable.spec_husbandryLiquidManure.fillType)
        end
        for _, spec in ipairs({ placeable.spec_husbandryMilk or {}, placeable.spec_husbandryPallets or {} }) do
            for _, fillTypeIndex in pairs(spec.fillTypes or {}) do
                add(fillTypeIndex)
            end
        end
    end
    return products
end

--- Console command: lists the barns of the own farm.
function AnimalAnalyzer:consoleCommandPrint()
    local farmId = FieldAnalyzer.getLocalFarmId()
    if farmId == nil then
        return "You do not belong to a farm."
    end

    local husbandries = AnimalAnalyzer.getHusbandries(farmId)
    for _, husbandry in ipairs(husbandries) do
        print(string.format("  %s (%s): %d of %d animals, productivity %.2f, trough %.0f l, feed %.0f l/month, feed price %s",
            husbandry.name, husbandry.animalType, husbandry.count, husbandry.maxCount, husbandry.productivity or 0,
            husbandry.trough, husbandry.foodPerMonth, tostring(husbandry.feedPrice)))
        for _, group in ipairs(husbandry.groups) do
            local bestAge, price, gain = AnimalFeedValue.getBestSaleAge(AnimalBreeds.get(group.subTypeIndex), group.age,
                husbandry.feedPrice)
            print(string.format("    %-24s %4d animals, %3d months, output %.0f of %.0f, value %.0f, best sale %s",
                tostring(group.breedName), group.count, group.age, group.output, group.maxOutput, group.value or 0,
                bestAge ~= nil and string.format("at %d months for %.0f, %.0f after feed", bestAge, price, gain) or "-"))
        end
    end
    return string.format("%d barns", #husbandries)
end

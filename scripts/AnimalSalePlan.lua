-- Decides for each barn which animals should be sold, kept or bought.

AnimalSalePlan = {}

--- Shares of the best output below which an animal is replaced, or sold at once.
AnimalSalePlan.LOW_OUTPUT = 0.7
AnimalSalePlan.WORN_OUT_OUTPUT = 0.2

--- Shares of the places that are kept for breeding, or have to be free before animals are bought.
AnimalSalePlan.BREEDING_SHARE = 0.1
AnimalSalePlan.FREE_SHARE = 0.1

--- Reasons to sell, the most important one first.
AnimalSalePlan.SELL_SPACE = 1
AnimalSalePlan.SELL_MALE = 2
AnimalSalePlan.SELL_OUTPUT = 3
AnimalSalePlan.SELL_PAST_BEST_PRICE = 4
AnimalSalePlan.SELL_BEST_PRICE = 5
AnimalSalePlan.SELL_FEED = 6

AnimalSalePlan.KEEP_OUTPUT = 1
AnimalSalePlan.KEEP_OFFSPRING = 2
AnimalSalePlan.KEEP_BREEDING = 3
AnimalSalePlan.KEEP_SPARE_BREEDER = 4
AnimalSalePlan.KEEP_YOUNG_BREEDER = 5
AnimalSalePlan.KEEP_PREGNANT = 6
AnimalSalePlan.KEEP_GROWING = 7
AnimalSalePlan.KEEP_UNTIL_REPLACED = 8
AnimalSalePlan.KEEP_HORSE = 9

AnimalSalePlan.BUY_MALE = 1
AnimalSalePlan.BUY_REPLACEMENT = 2
AnimalSalePlan.BUY_FREE_PLACES = 3

--- Animals kept for these reasons are sold first when a barn is overcrowded.
AnimalSalePlan.IS_SOLD_FOR_SPACE = {
    [AnimalSalePlan.KEEP_GROWING] = true,
    [AnimalSalePlan.KEEP_OUTPUT] = true,
    [AnimalSalePlan.KEEP_OFFSPRING] = true,
    [AnimalSalePlan.KEEP_HORSE] = true,
}

local function getNumUndecided(group)
    return group.count - group.numToSell - group.numReserved
end

local function sell(plan, group, count, reason, includeReserved)
    local numAvailable = includeReserved and group.count - group.numToSell or getNumUndecided(group)
    count = math.min(math.floor(count), numAvailable)
    if count <= 0 then
        return 0
    end

    group.numToSell = group.numToSell + count
    group.numReserved = math.min(group.numReserved, group.count - group.numToSell)
    group.sellReason = math.min(group.sellReason or reason, reason)
    plan.mainReason = math.min(plan.mainReason or reason, reason)
    plan.numToSell = plan.numToSell + count
    plan.value = plan.value + (group.value or 0) * count
    return count
end

local function reserve(group, count, reason)
    count = math.min(count, getNumUndecided(group))
    if count <= 0 then
        return 0
    end
    group.numReserved = group.numReserved + count
    group.keepReason = group.keepReason or reason
    return count
end

--- Keeps the animals while their value grows faster than their feed costs, otherwise sells them.
--- Returns false if the breed or the barn lack the data for it.
local function planByFeedValue(plan, group, feedPrice, sellReason)
    local bestAge, price, gain = AnimalFeedValue.getBestSaleAge(AnimalBreeds.get(group.subTypeIndex), group.age, feedPrice)
    if bestAge == nil then
        return false
    end

    if bestAge > group.age then
        local numKept = reserve(group, getNumUndecided(group), AnimalSalePlan.KEEP_GROWING)
        if numKept > 0 then
            group.numKeptForValue = numKept
            group.keepUntilAge, group.keepPrice, group.keepGain = bestAge, price, gain
        end
    else
        sell(plan, group, getNumUndecided(group), sellReason)
    end
    return true
end

local function getFattenedSellReason(group)
    local phase = AnimalBreeds.getSalePhase(group.age, group.bestSaleAge)
    if phase == AnimalBreeds.PHASE_PAST then
        return AnimalSalePlan.SELL_PAST_BEST_PRICE
    elseif phase == AnimalBreeds.PHASE_WINDOW then
        return AnimalSalePlan.SELL_BEST_PRICE
    end
    return AnimalSalePlan.SELL_FEED
end

local function getOutputShare(group)
    return group.maxOutput > 0 and group.output / group.maxOutput or 0
end

local function getSorted(groups, isBefore)
    local sorted = {}
    for _, group in ipairs(groups) do
        table.insert(sorted, group)
    end
    table.sort(sorted, isBefore)
    return sorted
end

local function getYoungestFirst(groups)
    return getSorted(groups, function(a, b) return a.age < b.age end)
end

local function getOldestFirst(groups)
    return getSorted(groups, function(a, b) return a.age > b.age end)
end

local function getLowestOutputFirst(groups)
    return getSorted(groups, function(a, b) return getOutputShare(a) < getOutputShare(b) end)
end

--- Splits the animals into males, producing animals and animals that are kept for their meat.
--- Also returns the male breeds the females need, each breed covers only its own females.
local function splitGroups(groups)
    local males, producers, fattened, maleBreeds, hasMaleBreed = {}, {}, {}, {}, {}
    for _, group in ipairs(groups) do
        if group.isMale then
            table.insert(males, group)
        else
            local maleSubTypeIndex = group.maleSubTypeIndex
            if maleSubTypeIndex ~= nil and not hasMaleBreed[maleSubTypeIndex] then
                hasMaleBreed[maleSubTypeIndex] = true
                table.insert(maleBreeds, maleSubTypeIndex)
            end
            table.insert(group.maxOutput > 0 and producers or fattened, group)
        end
    end
    return males, producers, fattened, maleBreeds
end

local function getGroupsOfBreed(groups, subTypeIndex)
    local found = {}
    for _, group in ipairs(groups) do
        if group.subTypeIndex == subTypeIndex then
            table.insert(found, group)
        end
    end
    return found
end

--- Keeps the youngest adult male for breeding and young males as replacement.
local function reserveMales(males)
    local adults, young = {}, {}
    for _, group in ipairs(males) do
        table.insert(group.canBreed and adults or young, group)
    end

    local numMissing = 2
    local youngestAdult = getYoungestFirst(adults)[1]
    if youngestAdult ~= nil then
        numMissing = numMissing - reserve(youngestAdult, 1, AnimalSalePlan.KEEP_BREEDING)
    end
    for _, group in ipairs(getOldestFirst(young)) do
        while numMissing > 0 and getNumUndecided(group) > 0 do
            local reason = AnimalSalePlan.KEEP_SPARE_BREEDER
            if numMissing == 2 then
                reason = AnimalSalePlan.KEEP_YOUNG_BREEDER
            end
            numMissing = numMissing - reserve(group, 1, reason)
        end
    end
end

--- Keeps breeding males for every breed of females. Surplus males stay while their value grows
--- faster than their feed costs. Returns the surplus males that are not counted as fattened animals.
local function planMales(plan, husbandry, males, producers, fattened, maleBreeds)
    for _, maleSubTypeIndex in ipairs(maleBreeds) do
        local breedMales = getGroupsOfBreed(males, maleSubTypeIndex)
        reserveMales(breedMales)
        if #breedMales == 0 then
            table.insert(plan.purchases,
                { subTypeIndex = maleSubTypeIndex, count = 1, reason = AnimalSalePlan.BUY_MALE })
        end
    end

    local surplus = {}
    for _, group in ipairs(males) do
        if #maleBreeds > 0 and #producers > 0 then
            table.insert(surplus, group)
            if not planByFeedValue(plan, group, husbandry.feedPrice, AnimalSalePlan.SELL_MALE) then
                sell(plan, group, getNumUndecided(group), AnimalSalePlan.SELL_MALE)
            end
        else
            table.insert(fattened, group)
        end
    end
    return surplus
end

local function getNumRequiredFree(husbandry)
    return math.max(1, math.ceil(husbandry.maxCount * AnimalSalePlan.FREE_SHARE))
end

--- A full barn needs free places for offspring. Surplus males that are kept for their growing value
--- make room first, those with the lowest gain after feed before the others.
local function planMaleSpace(plan, husbandry, surplus)
    if husbandry.maxCount <= 0 then
        return
    end
    local numFree = husbandry.maxCount - husbandry.count + plan.numToSell
    local numMissing = getNumRequiredFree(husbandry) - numFree
    local growing = getSorted(surplus, function(a, b)
        if (a.keepGain or 0) ~= (b.keepGain or 0) then
            return (a.keepGain or 0) < (b.keepGain or 0)
        end
        return a.age > b.age
    end)
    for _, group in ipairs(growing) do
        if numMissing > 0 and group.numKeptForValue > 0 then
            local numSold = sell(plan, group, math.min(numMissing, group.numKeptForValue),
                AnimalSalePlan.SELL_MALE, true)
            group.numKeptForValue = group.numKeptForValue - numSold
            numMissing = numMissing - numSold
        end
    end
end

--- Replaces animals with falling output as soon as offspring is available.
--- Returns the number of young animals that are not needed as replacement.
local function planProducers(plan, producers)
    local numOffspring, declining = 0, {}
    for _, group in ipairs(producers) do
        local hasLowOutput = getOutputShare(group) < AnimalSalePlan.LOW_OUTPUT
        if hasLowOutput and group.age > group.maxOutputAge then
            table.insert(declining, group)
        elseif hasLowOutput and group.age < group.maxOutputAge then
            numOffspring = numOffspring + group.count
            reserve(group, group.count, AnimalSalePlan.KEEP_OFFSPRING)
        else
            reserve(group, group.count, AnimalSalePlan.KEEP_OUTPUT)
        end
    end

    for _, group in ipairs(getLowestOutputFirst(declining)) do
        if getOutputShare(group) < AnimalSalePlan.WORN_OUT_OUTPUT then
            sell(plan, group, group.count, AnimalSalePlan.SELL_OUTPUT)
        else
            local numSold = sell(plan, group, numOffspring, AnimalSalePlan.SELL_OUTPUT)
            numOffspring = numOffspring - numSold
            local numRemaining = group.count - numSold
            if numRemaining > 0 then
                reserve(group, numRemaining, AnimalSalePlan.KEEP_UNTIL_REPLACED)
                table.insert(plan.purchases, { subTypeIndex = group.subTypeIndex, count = numRemaining,
                    reason = AnimalSalePlan.BUY_REPLACEMENT })
            end
        end
    end
    return numOffspring
end

--- Keeps enough mothers, but none that are older than the age with the best price.
local function reserveMothers(fattened, maxCount)
    local numWanted = math.max(1, math.ceil(maxCount * AnimalSalePlan.BREEDING_SHARE))
    local numBreeding, mothers = 0, {}
    for _, group in ipairs(fattened) do
        if not group.isMale and group.isPregnant then
            numBreeding = numBreeding + reserve(group, group.count, AnimalSalePlan.KEEP_PREGNANT)
        elseif not group.isMale and group.canBreed then
            table.insert(mothers, group)
        end
    end
    for _, group in ipairs(getYoungestFirst(mothers)) do
        local phase = AnimalBreeds.getSalePhase(group.age, group.bestSaleAge)
        if numBreeding < numWanted and phase ~= AnimalBreeds.PHASE_PAST then
            numBreeding = numBreeding + reserve(group, numWanted - numBreeding, AnimalSalePlan.KEEP_BREEDING)
        end
    end
end

--- Sells animals without output when their value no longer pays for their feed,
--- or close to the age with the best price if that cannot be calculated.
local function planFattened(plan, fattened, maxCount, feedPrice)
    reserveMothers(fattened, maxCount)
    for _, group in ipairs(fattened) do
        if not planByFeedValue(plan, group, feedPrice, getFattenedSellReason(group)) then
            local phase = AnimalBreeds.getSalePhase(group.age, group.bestSaleAge)
            if phase == AnimalBreeds.PHASE_PAST then
                sell(plan, group, getNumUndecided(group), AnimalSalePlan.SELL_PAST_BEST_PRICE)
            elseif phase == AnimalBreeds.PHASE_WINDOW then
                sell(plan, group, getNumUndecided(group), AnimalSalePlan.SELL_BEST_PRICE)
            else
                reserve(group, getNumUndecided(group), AnimalSalePlan.KEEP_GROWING)
            end
        end
    end
end

local function sellForSpace(plan, group, count, isFirstRound)
    local numSold = 0
    if isFirstRound then
        numSold = sell(plan, group, count, AnimalSalePlan.SELL_SPACE)
        if numSold > 0 or not AnimalSalePlan.IS_SOLD_FOR_SPACE[group.keepReason] then
            return numSold
        end
    end
    return sell(plan, group, count, AnimalSalePlan.SELL_SPACE, true)
end

--- Sells the least valuable animals of an overcrowded barn, breeding animals only in the second round.
local function planSpace(plan, husbandry, lists)
    if husbandry.maxCount <= 0 then
        return
    end
    local numTooMany = husbandry.count - husbandry.maxCount - plan.numToSell
    for round = 1, 2 do
        for _, groups in ipairs(lists) do
            for _, group in ipairs(groups) do
                if numTooMany > 0 then
                    numTooMany = numTooMany - sellForSpace(plan, group, numTooMany, round == 1)
                end
            end
        end
    end
end

--- Suggests to fill up a barn with producing animals if it will not fill up by itself.
local function planFreePlaces(plan, husbandry, producers, numOffspring)
    local numFree = husbandry.maxCount - husbandry.count + plan.numToSell
    for _, purchase in ipairs(plan.purchases) do
        numFree = numFree - purchase.count
    end

    local hasOffspring = numOffspring > 0
    for _, group in ipairs(husbandry.groups) do
        hasOffspring = hasOffspring or group.isPregnant
    end
    local numRequired = getNumRequiredFree(husbandry)
    if hasOffspring or numFree < numRequired then
        return
    end

    local largest = producers[1]
    for _, group in ipairs(producers) do
        if group.count > largest.count then
            largest = group
        end
    end
    table.insert(plan.purchases,
        { subTypeIndex = largest.subTypeIndex, count = numFree, reason = AnimalSalePlan.BUY_FREE_PLACES })
end

--- Returns the plan of a barn and marks in each group how many animals should be sold and why.
function AnimalSalePlan.create(husbandry)
    local plan = { numToSell = 0, value = 0, purchases = {}, mainReason = nil }
    local groups = husbandry.groups
    for _, group in ipairs(groups) do
        group.numToSell, group.numReserved = 0, 0
        group.sellReason, group.keepReason = nil, nil
        group.numKeptForValue = 0
        group.keepUntilAge, group.keepPrice, group.keepGain = nil, nil, nil
    end

    if husbandry.animalType == "HORSE" then
        for _, group in ipairs(groups) do
            reserve(group, group.count, AnimalSalePlan.KEEP_HORSE)
        end
        planSpace(plan, husbandry, { getOldestFirst(groups) })
        return plan
    end

    local males, producers, fattened, maleBreeds = splitGroups(groups)
    local surplusMales = planMales(plan, husbandry, males, producers, fattened, maleBreeds)
    local numOffspring = planProducers(plan, producers)
    planFattened(plan, fattened, husbandry.maxCount, husbandry.feedPrice)
    planMaleSpace(plan, husbandry, surplusMales)
    planSpace(plan, husbandry, { getOldestFirst(males), getOldestFirst(fattened), getLowestOutputFirst(producers) })
    if #producers > 0 and husbandry.maxCount > 0 then
        planFreePlaces(plan, husbandry, producers, numOffspring)
    end
    return plan
end

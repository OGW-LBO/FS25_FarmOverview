-- Compares the growth in value of an animal with the cost of the feed it eats until then.

AnimalFeedValue = {}

AnimalFeedValue.MONTHS_AHEAD = 72

--- The game feeds the daily need of an animal once per month, whatever the number of days.
local function getMonthlyFactor()
    local environment = g_currentMission.environment
    local days = math.max(environment.daysPerPeriod or 1, 1)
    return (environment.timeAdjustment or 1 / days) * days
end

--- Returns the lowest price per liter of the feeds a barn takes, or nil.
function AnimalFeedValue.getFeedPrice(foodTypes)
    local price = nil
    for _, name in ipairs(foodTypes or {}) do
        local fillType = g_fillTypeManager:getFillTypeByName(name)
        local pricePerLiter = fillType ~= nil and fillType.pricePerLiter or 0
        if pricePerLiter > 0 and (price == nil or pricePerLiter < price) then
            price = pricePerLiter
        end
    end
    return price
end

--- Returns the age with the highest value after feed costs, the price at that age and the gain per animal.
--- Returns nil if the breed has no price or feed curve or the feed has no price.
function AnimalFeedValue.getBestSaleAge(breed, age, feedPrice)
    if breed == nil or breed.priceCurve == nil or breed.foodCurve == nil or feedPrice == nil then
        return nil
    end

    local costPerLiter = getMonthlyFactor() * feedPrice
    local startPrice = breed.priceCurve:get(age) or 0
    local bestAge, bestGain, feedCost = age, 0, 0
    for month = 1, AnimalFeedValue.MONTHS_AHEAD do
        feedCost = feedCost + (breed.foodCurve:get(age + month - 1) or 0) * costPerLiter
        local gain = (breed.priceCurve:get(age + month) or 0) - startPrice - feedCost
        if gain > bestGain then
            bestAge, bestGain = age + month, gain
        end
    end
    return bestAge, breed.priceCurve:get(bestAge) or 0, bestGain
end

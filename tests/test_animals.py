"""Sale plan of the animals: value growth against feed costs.

Usage: py -I tests/test_animals.py [path to the mod folder]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness

SETUP = """
local function line(points)
    return { get = function(_, age)
        if age <= points[1][1] then return points[1][2] end
        for i = 2, #points do
            local a0, v0, a1, v1 = points[i - 1][1], points[i - 1][2], points[i][1], points[i][2]
            if age <= a1 then return v0 + (v1 - v0) * (age - a0) / (a1 - a0) end
        end
        return points[#points][2]
    end }
end
AnimalBreeds.breeds = {
    [1] = { name = "Hen", maleSubTypeIndex = 2 },
    [2] = { name = "Rooster", isMale = true, priceCurve = line({ { 0, 5 }, { 6, 50 }, { 12, 25 }, { 18, 5 }, { 24, 0 } }),
        foodCurve = line({ { 0, 2 }, { 6, 8 } }) },
    [3] = { name = "Pig", priceCurve = line({ { 0, 100 }, { 6, 500 }, { 12, 2500 }, { 18, 2000 }, { 36, 500 } }),
        foodCurve = line({ { 0, 10 }, { 6, 120 } }) },
    [4] = { name = "Ram", isMale = true },
    [5] = { name = "Bohusdal hen", maleSubTypeIndex = 6 },
    [6] = { name = "Bohusdal rooster", isMale = true },
}
function hen(count) return { subTypeIndex = 1, breedName = "Hen", age = 10, count = count, value = 60, maxOutput = 1,
    output = 1, maxOutputAge = 12, maleSubTypeIndex = 2, canBreed = true, isPregnant = false, reproduction = 0 } end
function rooster(age, count, canBreed) return { subTypeIndex = 2, breedName = "Rooster", age = age, count = count,
    value = 5, isMale = true, maxOutput = 0, output = 0, maxOutputAge = 0, canBreed = canBreed, isPregnant = false,
    reproduction = 0, bestSaleAge = 6 } end
function pig(age, count) return { subTypeIndex = 3, breedName = "Pig", age = age, count = count, value = 100,
    maxOutput = 0, output = 0, maxOutputAge = 0, canBreed = false, isPregnant = false, reproduction = 0, bestSaleAge = 12 } end
function malePurchases(plan)
    local found = {}
    for _, purchase in ipairs(plan.purchases) do
        if purchase.reason == AnimalSalePlan.BUY_MALE then table.insert(found, purchase.subTypeIndex) end
    end
    return found
end
function coop(count, maxCount, feedPrice, groups)
    return { name = "Coop", animalType = "CHICKEN", count = count, maxCount = maxCount, feedPrice = feedPrice,
        averageAge = 5, groups = groups }
end
"""

TESTS = [
    ("young surplus roosters are kept while they gain more than they eat", """
        local young, old = rooster(1, 14, false), rooster(7, 5, true)
        local husbandry = coop(120, 330, 0.34, { hen(100), rooster(8, 1, true), young, old })
        local plan = AnimalSalePlan.create(husbandry)
        return young.numKeptForValue == 13 and young.keepUntilAge == 6 and math.abs(young.keepGain - 29) < 0.01
            and young.numToSell == 0 and old.numToSell == 4 and old.sellReason == AnimalSalePlan.SELL_MALE
            and plan.numToSell == 5 and plan.numToSell - old.numToSell == 1 """),
    ("every breed of hens keeps a breeding rooster of its own breed", """
        local bohusdal = hen(50) bohusdal.subTypeIndex, bohusdal.maleSubTypeIndex = 5, 6
        local lohmann = rooster(8, 1, true)
        local bohusdalRoosters = rooster(8, 20, true) bohusdalRoosters.subTypeIndex = 6
        local plan = AnimalSalePlan.create(coop(171, 330, 0.34, { hen(100), bohusdal, lohmann, bohusdalRoosters }))
        return lohmann.numToSell == 0 and lohmann.keepReason == AnimalSalePlan.KEEP_BREEDING
            and bohusdalRoosters.numToSell == 19 and bohusdalRoosters.keepReason == AnimalSalePlan.KEEP_BREEDING
            and #malePurchases(plan) == 0 """),
    ("a breed of hens without its rooster gets a purchase of that rooster", """
        local bohusdal = hen(50) bohusdal.subTypeIndex, bohusdal.maleSubTypeIndex = 5, 6
        local plan = AnimalSalePlan.create(coop(151, 330, 0.34, { hen(100), bohusdal, rooster(8, 1, true) }))
        local males = malePurchases(plan)
        return #males == 1 and males[1] == 6 """),
    ("a full barn sells the surplus roosters at once", """
        local young = rooster(1, 14, false)
        local husbandry = coop(330, 330, 0.34, { hen(300), rooster(8, 1, true), young })
        AnimalSalePlan.create(husbandry)
        return young.numToSell == 13 and young.numKeptForValue == 0 and young.sellReason == AnimalSalePlan.SELL_MALE """),
    ("a full barn frees only the places it needs, old and low-gain roosters first", """
        local old, grown, young = rooster(14, 3, true), rooster(4, 15, false), rooster(1, 14, false)
        local breeder = rooster(8, 1, true)
        local plan = AnimalSalePlan.create(coop(100, 100, 0.34, { hen(67), breeder, old, grown, young }))
        return old.numToSell == 3 and grown.numToSell == 7 and grown.numKeptForValue == 7
            and young.numToSell == 0 and young.numKeptForValue == 14 and breeder.numToSell == 0
            and plan.numToSell == 10 """),
    ("after selling the advice the list of a full barn stays the same", """
        local plan = AnimalSalePlan.create(coop(90, 100, 0.34,
            { hen(67), rooster(8, 1, true), rooster(4, 8, false), rooster(1, 14, false) }))
        return plan.numToSell == 0 """),
    ("without a feed price the surplus roosters are sold as before", """
        local young = rooster(1, 14, false)
        AnimalSalePlan.create(coop(120, 330, nil, { hen(100), rooster(8, 1, true), young }))
        return young.numToSell == 13 and young.keepUntilAge == nil """),
    ("fattening pigs are kept until the feed eats the gain", """
        local piglets, ready = pig(4, 10), pig(12, 6)
        local plan = AnimalSalePlan.create({ name = "Pigsty", animalType = "PIG", count = 16, maxCount = 100,
            feedPrice = 0.175, averageAge = 7, groups = { piglets, ready } })
        return piglets.keepUntilAge == 12 and piglets.numKeptForValue == 10 and ready.numToSell == 6
            and ready.sellReason == AnimalSalePlan.SELL_BEST_PRICE """),
    ("expensive feed sells young fattening animals", """
        local piglets = pig(2, 10)
        AnimalSalePlan.create({ name = "Pigsty", animalType = "PIG", count = 10, maxCount = 100,
            feedPrice = 100, averageAge = 2, groups = { piglets } })
        return piglets.numToSell == 10 and piglets.sellReason == AnimalSalePlan.SELL_FEED """),
    ("several days per month do not change the monthly feed", """
        g_currentMission.environment.daysPerPeriod = 3
        g_currentMission.environment.timeAdjustment = 1 / 3
        local bestAge, price, gain = AnimalFeedValue.getBestSaleAge(AnimalBreeds.breeds[2], 1, 0.34)
        return bestAge == 6 and price == 50 and math.abs(gain - 29) < 0.01 """),
    ("the feed price is the cheapest feed of the barn", """
        return AnimalFeedValue.getFeedPrice({ "WHEAT", "BARLEY" }) ~= nil
            and AnimalFeedValue.getFeedPrice({}) == nil """),
    ("kept roosters show age to sell, price and gain after feed", """
        local young = rooster(1, 14, false)
        local husbandry = coop(120, 330, 0.34, { hen(100), rooster(8, 1, true), young })
        husbandry.salePlan = AnimalSalePlan.create(husbandry)
        local rows = AnimalRows.getRows({ storage = {}, needs = { feed = {}, usesRation = false, husbandries = { husbandry } } })
        for _, row in ipairs(rows) do
            local c = row.cells
            if c ~= nil and c[1].t == "      keep: Rooster, 1 month" then
                return c[2].t == "13 animals" and c[3].t == "50 € per head" and c[4].t == "until 6 months"
                    and c[5].t == "+377 € after feed"
            end
        end
        return false """),
]

sys.exit(1 if harness.run_tests(TESTS, lambda: harness.new_game(setup="", after=SETUP)) else 0)

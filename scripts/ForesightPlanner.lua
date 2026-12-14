-- Plans the crops of a field for the next seasons with the stocks expected by then.

ForesightPlanner = {}

--- Number of seasons to plan, changed in the settings.
ForesightPlanner.SEASONS_AHEAD = 3

ForesightPlanner.MONTHS_PER_SEASON = 3

--- Deduction for each time a crop was grown within its break.
ForesightPlanner.BREAK_MALUS = 0.25

local function removeConsumption(storage, needs)
    for _, list in ipairs({ needs.feed, needs.bedding, needs.production }) do
        for name, monthlyNeed in pairs(list) do
            storage[name] = math.max(0, (storage[name] or 0) - monthlyNeed * ForesightPlanner.MONTHS_PER_SEASON)
        end
    end
end

--- Returns the best crop that was not grown on the field for long enough.
local function getBestCrop(history, area, storage, needs)
    local fieldInfo = { currentFruit = history[1], prevFruit = history[2], area = area }
    local best, bestScore = nil, nil
    for _, recommendation in ipairs(RecommendationEngine.recommendForField(fieldInfo, storage, needs)) do
        local score = recommendation.score
        for i = 1, math.min(CropRotationData.getBreakPeriods(recommendation.crop), #history) do
            if history[i] == recommendation.crop then
                score = score - ForesightPlanner.BREAK_MALUS
            end
        end
        if best == nil or score > bestScore then
            best, bestScore = recommendation, score
        end
    end
    return best
end

--- Returns the recommended crop of each of the next seasons.
function ForesightPlanner.planField(fieldInfo, storage, needs)
    local plan, history, expectedStorage = {}, {}, {}
    for name, liters in pairs(storage) do
        expectedStorage[name] = liters
    end
    if fieldInfo.currentFruit ~= nil then
        table.insert(history, fieldInfo.currentFruit)
    end
    if fieldInfo.prevFruit ~= nil then
        table.insert(history, fieldInfo.prevFruit)
    end

    for _ = 1, ForesightPlanner.SEASONS_AHEAD do
        removeConsumption(expectedStorage, needs)
        local best = getBestCrop(history, fieldInfo.area, expectedStorage, needs)
        if best == nil then
            break
        end
        CropRotationData.addHarvest(expectedStorage, best.crop, fieldInfo.area)
        table.insert(plan, best)
        table.insert(history, 1, best.crop)
    end
    return plan
end

-- Tells in which months of the year a crop can be sown with the growth settings of the savegame.

SowingCalendar = {}

SowingCalendar.NUM_PERIODS = 12

--- Plantable periods by crop for the growth mode they were read with.
SowingCalendar.periods = {}
SowingCalendar.growthMode = nil

--- Returns for each period if the crop can be sown, or nil if the crop is unknown.
local function getPeriods(crop)
    local growthMode = g_currentMission.missionInfo.growthMode
    if growthMode ~= SowingCalendar.growthMode then
        SowingCalendar.growthMode = growthMode
        SowingCalendar.periods = {}
    end

    local periods = SowingCalendar.periods[crop]
    local fruitType = periods == nil and g_fruitTypeManager:getFruitTypeByName(crop) or nil
    if fruitType ~= nil then
        periods = {}
        for period = 1, SowingCalendar.NUM_PERIODS do
            periods[period] = fruitType:getIsPlantableInPeriod(growthMode, period) == true
        end
        SowingCalendar.periods[crop] = periods
    end
    return periods
end

--- Without seasonal growth every crop can be sown all year round.
function SowingCalendar.getHasSeasons()
    local periods = getPeriods("WINTERWHEAT") or getPeriods("WHEAT")
    if periods == nil then
        return true
    end
    for period = 1, SowingCalendar.NUM_PERIODS do
        if not periods[period] then
            return true
        end
    end
    return false
end

--- Returns nil if the crop can be sown now, otherwise the next period in which it can be sown.
function SowingCalendar.getNextPeriod(crop)
    local periods = getPeriods(crop)
    local currentPeriod = g_currentMission.environment.currentPeriod
    if periods == nil or currentPeriod == nil or periods[currentPeriod] then
        return nil
    end
    for offset = 1, SowingCalendar.NUM_PERIODS - 1 do
        local period = (currentPeriod + offset - 1) % SowingCalendar.NUM_PERIODS + 1
        if periods[period] then
            return period
        end
    end
    return nil
end

--- Moves the crops that cannot be sown now behind the others. A field with a growing crop is sown
--- after its harvest, so its recommendations only get the period as a hint.
function SowingCalendar.sortRecommendations(recommendations, fieldInfo)
    for rank, recommendation in ipairs(recommendations) do
        recommendation.rank = recommendation.rank or rank
        recommendation.nextPeriod = SowingCalendar.getNextPeriod(recommendation.crop)
    end

    local isFree = fieldInfo.currentFruit == nil
    table.sort(recommendations, function(a, b)
        local isLateA, isLateB = a.nextPeriod ~= nil, b.nextPeriod ~= nil
        if isFree and isLateA ~= isLateB then
            return isLateB
        end
        return a.rank < b.rank
    end)
end

function SowingCalendar.reset()
    SowingCalendar.periods = {}
    SowingCalendar.growthMode = nil
end

--- Returns the hint for a crop that can be sown from the given period on.
function SowingCalendar.getHint(period)
    return OverviewFormat.formatText("fa_sow_from", "sowable from %s", g_i18n:formatPeriod(period))
end

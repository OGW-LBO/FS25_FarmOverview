-- Finds out which jobs are due on a field.

FieldTasks = {}

--- Share of the nitrogen target below which a crop has to be fertilized with Precision Farming.
FieldTasks.LOW_NITROGEN = 0.5

--- Condition of the soil in percent below which a field should rest.
FieldTasks.POOR_SOIL_HEALTH = 35

local formatText = OverviewFormat.formatText

local function getHasWeeds()
    local weedSystem = g_currentMission.weedSystem
    return g_currentMission.missionInfo.weedsEnabled == true and weedSystem ~= nil
        and (weedSystem.getMapHasWeed == nil or weedSystem:getMapHasWeed())
end

local function getMaxShredLevel()
    local fieldGroundSystem = g_currentMission.fieldGroundSystem
    if fieldGroundSystem == nil or FieldDensityMap.STUBBLE_SHRED_LEVEL == nil
        or Platform.gameplay.useStubbleShred == false then
        return 0
    end
    return fieldGroundSystem:getMaxValue(FieldDensityMap.STUBBLE_SHRED_LEVEL) or 0
end

--- Adds the fertilizing with Precision Farming if too much of the field is below the target of the crop.
local function addNitrogenTask(list, context, crop, condition, priority, detail)
    local target = FieldSampler.getNitrogenTarget(crop)
    if target == nil then
        return
    end

    local numSamples, numLow, sum = 0, 0, 0
    for _, sample in ipairs(context.samples) do
        if sample.nitrogen ~= nil and (condition == nil or condition(sample)) then
            numSamples = numSamples + 1
            sum = sum + sample.nitrogen
            if sample.nitrogen < target * FieldTasks.LOW_NITROGEN then
                numLow = numLow + 1
            end
        end
    end
    if numSamples == 0 or not list:getIsShareDue("fert", context.fieldId, numLow / numSamples) then
        return
    end

    local value = context.area
    local averageKg = FieldSampler.getNitrogenKg(sum / numSamples)
    local targetKg = FieldSampler.getNitrogenKg(target)
    if averageKg ~= nil and targetKg ~= nil then
        value = string.format("%.0f/%.0f kg", averageKg, targetKg)
    end
    list:add("fert", context.fieldId, priority, "field",
        formatText("fa_t_fert", "Fertilize field %s", context.fieldId), value, detail)
end

local function addGrowingCropTasks(list, context, fruitType, checks)
    local fieldId, samples, area, cropName = context.fieldId, context.samples, context.area, context.cropName
    if getHasWeeds() then
        local treatableWeeds = FieldSampler.getTreatableWeeds()
        if list:getIsDue("weeds", fieldId, samples, function(sample)
            return checks.isGrowing(sample) and treatableWeeds[sample.weed] == true
        end) then
            list:add("weeds", fieldId, TaskAnalyzer.PRIO_SOON, "field",
                formatText("fa_t_weeds", "Treat weeds on field %s", fieldId), area, cropName)
        end
    end

    if fruitType.needsRolling ~= false and list:getIsDue("roll", fieldId, samples, function(sample)
        return checks.isGrowing(sample) and sample.roller == 1
    end) then
        list:add("roll", fieldId, TaskAnalyzer.PRIO_SOON, "field",
            formatText("fa_t_roll", "Roll field %s", fieldId), area, cropName)
    end

    local maxSprayLevel = g_fieldManager.sprayLevelMaxValue or 0
    if FieldSampler.getPrecisionFarming() ~= nil then
        addNitrogenTask(list, context, fruitType.name, checks.isGrowing, TaskAnalyzer.PRIO_SOON, cropName)
    elseif maxSprayLevel > 0 and list:getIsDue("fert", fieldId, samples, function(sample)
        return checks.isGrowing(sample) and sample.spray < maxSprayLevel
    end) then
        list:add("fert", fieldId, TaskAnalyzer.PRIO_INFO, "field",
            formatText("fa_t_fert", "Fertilize field %s", fieldId), area, cropName)
    end
end

--- A field whose crop can only be sown later in the year is not due yet.
local function addSowingTask(list, context)
    local detail, priority = "", TaskAnalyzer.PRIO_SOON
    local top = context.recommendation
    if top ~= nil then
        detail = top.displayName
        local nextPeriod = SowingCalendar.getNextPeriod(top.crop)
        if nextPeriod ~= nil then
            detail = string.format("%s, %s", detail, SowingCalendar.getHint(nextPeriod))
            priority = TaskAnalyzer.PRIO_INFO
        end
    end
    list:add("sow", context.fieldId, priority, "field",
        formatText("fa_t_sow", "Sow field %s", context.fieldId), context.area, detail)
end

local function addCropTasks(list, context, fruitType, checks)
    local fieldId, samples, area = context.fieldId, context.samples, context.area
    if list:getIsDue("harvest", fieldId, samples, checks.isRipe) then
        list:add("harvest", fieldId, TaskAnalyzer.PRIO_URGENT, "field",
            formatText("fa_t_harvest", "Harvest field %s", fieldId), area, context.cropName)
    elseif list:getIsDue("withered", fieldId, samples, checks.isWithered) then
        list:add("withered", fieldId, TaskAnalyzer.PRIO_URGENT, "field",
            formatText("fa_t_withered", "Field %s withered", fieldId), area, context.cropName)
    elseif FieldSampler.getShare(samples, checks.isGrowing) >= TaskList.DUE_SHARE then
        addGrowingCropTasks(list, context, fruitType, checks)
    elseif context.isStubble then
        if getMaxShredLevel() > 0 and list:getIsDue("shred", fieldId, samples, function(sample)
            return checks.isHarvested(sample) and sample.shred == 0
        end) then
            list:add("shred", fieldId, TaskAnalyzer.PRIO_INFO, "field",
                formatText("fa_t_shred", "Mulch stubble on field %s", fieldId), area)
        end
        addSowingTask(list, context)
    end
end

local function addSoilTasks(list, context, isFree)
    local fieldId, samples, area = context.fieldId, context.samples, context.area
    local missionInfo = g_currentMission.missionInfo
    if missionInfo.limeRequired == true and (g_fieldManager.limeLevelMaxValue or 0) > 0
        and list:getIsDue("lime", fieldId, samples, function(sample) return sample.lime == 0 end) then
        list:add("lime", fieldId, TaskAnalyzer.PRIO_SOON, "field",
            formatText("fa_t_lime", "Lime field %s", fieldId), area)
    end

    local needsPlowing = isFree and missionInfo.plowingRequiredEnabled == true
        and (g_fieldManager.plowLevelMaxValue or 0) > 0
        and list:getIsDue("plow", fieldId, samples, function(sample) return sample.plow == 0 end)
    if needsPlowing then
        list:add("plow", fieldId, TaskAnalyzer.PRIO_INFO, "field",
            formatText("fa_t_plow", "Plow field %s", fieldId), area)
    elseif not context.hasStandingCrop and list:getIsDue("till", fieldId, samples, function(sample)
        return not FieldSampler.getIsSowable(sample.ground)
    end) then
        list:add("till", fieldId, TaskAnalyzer.PRIO_SOON, "field",
            formatText("fa_t_till", "Cultivate field %s", fieldId), area)
    end
end

local function addSoilHealthTask(list, field, fieldId)
    if not SoilSettings.values.enabled then
        return
    end
    local health = SoilHealth.getForField(field)
    if health ~= nil and health < FieldTasks.POOR_SOIL_HEALTH then
        list:add("soil", fieldId, TaskAnalyzer.PRIO_INFO, "field",
            formatText("fa_t_soil", "Rest soil on field %s", fieldId),
            string.format("%d%%", math.floor(health + 0.5)),
            OverviewFormat.getText("fa_d_soil", "legume or grass next"))
    end
end

--- Adds all jobs of a field.
function FieldTasks.add(list, entry)
    local fieldInfo = entry.fieldInfo
    local context = {
        fieldId = tostring(fieldInfo.fieldId),
        area = string.format("%.1f ha", fieldInfo.area / 10000),
        samples = FieldSampler.getSamples(fieldInfo.field),
        recommendation = entry.recommendations[1],
        isStubble = false,
        hasStandingCrop = false,
    }

    if #context.samples > 0 then
        local fruitType = FieldSampler.getMainFruitType(context.samples)
        if fruitType ~= nil then
            local checks = FieldSampler.createGrowthChecks(fruitType)
            context.cropName = CropRotationData.getCropName(fruitType.name)
            context.isStubble = fruitType.regrows ~= true
                and FieldSampler.getShare(context.samples, checks.isHarvested) >= TaskList.DUE_SHARE
            context.hasStandingCrop = fruitType.regrows == true
                or FieldSampler.getShare(context.samples, checks.isStanding) >= TaskList.DONE_SHARE
            addCropTasks(list, context, fruitType, checks)
        else
            addSowingTask(list, context)
        end

        if FieldSampler.getPrecisionFarming() ~= nil and not context.hasStandingCrop
            and context.recommendation ~= nil then
            addNitrogenTask(list, context, context.recommendation.crop, nil, TaskAnalyzer.PRIO_INFO)
        end
        addSoilTasks(list, context, fruitType == nil or context.isStubble)
    end
    addSoilHealthTask(list, fieldInfo.field, context.fieldId)
end

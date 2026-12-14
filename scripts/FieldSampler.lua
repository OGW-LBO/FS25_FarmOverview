-- Measures the state of a field at several points and judges the growth of the crop there.

FieldSampler = {}

FieldSampler.POINTS_PER_HA = 6
FieldSampler.MIN_POINTS = 25
FieldSampler.MAX_POINTS = 50

--- Distance of the points to the border of the field in meters.
FieldSampler.BORDER_DISTANCE = 3

FieldSampler.pointsByField = {}
FieldSampler.fieldState = nil
FieldSampler.nitrogenTargets = nil
FieldSampler.treatableWeeds = nil
FieldSampler.sowableGrounds = nil

local function getPolygon(field)
    local polygon = {}
    for _, node in ipairs(field.polygonPoints or {}) do
        local x, _, z = getWorldTranslation(node)
        table.insert(polygon, { x, z })
    end
    return polygon
end

local function getIsInside(polygon, x, z)
    local isInside = false
    local j = #polygon
    for i = 1, #polygon do
        local xi, zi, xj, zj = polygon[i][1], polygon[i][2], polygon[j][1], polygon[j][2]
        if (zi > z) ~= (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi) + xi then
            isInside = not isInside
        end
        j = i
    end
    return isInside
end

local function getHasDistanceToBorder(polygon, x, z)
    local distance = FieldSampler.BORDER_DISTANCE
    return getIsInside(polygon, x - distance, z) and getIsInside(polygon, x + distance, z)
        and getIsInside(polygon, x, z - distance) and getIsInside(polygon, x, z + distance)
end

--- Returns the points of a regular grid, with every second row moved by half the spacing
--- to avoid measuring always in the same working track.
local function getGridPoints(polygon, spacing)
    local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
    for _, point in ipairs(polygon) do
        minX, maxX = math.min(minX, point[1]), math.max(maxX, point[1])
        minZ, maxZ = math.min(minZ, point[2]), math.max(maxZ, point[2])
    end

    local points = {}
    local row = 0
    for z = minZ + spacing * 0.5, maxZ, spacing do
        local offset = row % 2 == 0 and spacing * 0.25 or spacing * 0.75
        for x = minX + offset, maxX, spacing do
            if getIsInside(polygon, x, z) and getHasDistanceToBorder(polygon, x, z) then
                table.insert(points, { x, z })
            end
        end
        row = row + 1
    end
    return points
end

local function reduceEvenly(points, maxPoints)
    if #points <= maxPoints then
        return points
    end
    local reduced = {}
    for i = 1, maxPoints do
        table.insert(reduced, points[math.floor((i - 0.5) * #points / maxPoints) + 1])
    end
    return reduced
end

local function getPolygonArea(polygon)
    local sum = 0
    local j = #polygon
    for i = 1, #polygon do
        sum = sum + polygon[j][1] * polygon[i][2] - polygon[i][1] * polygon[j][2]
        j = i
    end
    return math.abs(sum) / 2
end

local function createPoints(field)
    local polygon = getPolygon(field)
    local area = #polygon >= 3 and getPolygonArea(polygon) or 0
    if area > 0 then
        local numPoints = math.max(FieldSampler.MIN_POINTS,
            math.min(FieldSampler.MAX_POINTS, math.ceil(area / 10000 * FieldSampler.POINTS_PER_HA)))
        local spacing = math.sqrt(area / numPoints)
        -- Narrow fields lose many points at the border, so the grid is refined until enough are left.
        for _ = 1, 4 do
            local points = getGridPoints(polygon, spacing)
            if #points >= FieldSampler.MIN_POINTS then
                return reduceEvenly(points, FieldSampler.MAX_POINTS)
            end
            spacing = spacing * 0.75
        end
        local points = getGridPoints(polygon, spacing)
        if #points > 0 then
            return reduceEvenly(points, FieldSampler.MAX_POINTS)
        end
    end

    local x, z = field:getCenterOfFieldWorldPosition()
    return x ~= nil and { { x, z } } or {}
end

--- The outline of a field does not change during the game, so the points are calculated only once.
function FieldSampler.getPoints(field)
    local points = FieldSampler.pointsByField[field]
    if points == nil then
        points = createPoints(field)
        FieldSampler.pointsByField[field] = points
    end
    return points
end

local function getNitrogenMap()
    local precisionFarming = FieldSampler.getPrecisionFarming()
    return precisionFarming ~= nil and precisionFarming.nitrogenMap or nil
end

function FieldSampler.getPrecisionFarming()
    if g_precisionFarming ~= nil then
        return g_precisionFarming
    end
    local environment = ModEnvironment.get("FS25_precisionFarming") or ModEnvironment.get("pdlc_precisionFarming")
    return environment ~= nil and environment.g_precisionFarming or nil
end

--- Returns the internal value of a map of Precision Farming at a position.
function FieldSampler.getMapValue(map, x, z)
    if map == nil or map.bitVectorMap == nil then
        return nil
    end
    local sizeX, sizeZ = getBitVectorMapSize(map.bitVectorMap)
    if sizeX == nil or sizeX < 2 then
        return nil
    end

    local terrainSize = g_currentMission.terrainSize
    local function getPixel(position, size)
        local pixel = math.floor((position / terrainSize + 0.5) * (size - 1) + 0.5)
        return math.max(0, math.min(size - 1, pixel))
    end
    return getBitVectorMapPoint(map.bitVectorMap, getPixel(x, sizeX), getPixel(z, sizeZ),
        map.firstChannel or 0, map.numChannels or 1)
end

--- Returns the nitrogen level a crop needs with Precision Farming, or nil.
function FieldSampler.getNitrogenTarget(fruitName)
    if fruitName == nil then
        return nil
    end

    if FieldSampler.nitrogenTargets == nil then
        FieldSampler.nitrogenTargets = {}
        local map = getNitrogenMap()
        for _, requirement in pairs(map ~= nil and map.fruitRequirements or {}) do
            local target = tonumber(requirement.averageTargetLevel)
            if requirement.fruitTypeName ~= nil and target ~= nil and target > 0 then
                FieldSampler.nitrogenTargets[string.upper(requirement.fruitTypeName)] = target
            end
        end
    end
    return FieldSampler.nitrogenTargets[string.upper(fruitName)]
end

--- Converts an internal nitrogen level to kg/ha.
function FieldSampler.getNitrogenKg(level)
    local map = getNitrogenMap()
    if map == nil or level == nil then
        return nil
    end
    if map.getNitrogenValueFromInternalValue ~= nil then
        return map:getNitrogenValueFromInternalValue(level)
    end
    local amountPerState = tonumber(map.amountPerState)
    return amountPerState ~= nil and level * amountPerState or nil
end

--- Measures all points of a field. Points outside of the cultivated area are left out.
function FieldSampler.getSamples(field)
    if FieldSampler.fieldState == nil then
        FieldSampler.fieldState = FieldState.new()
    end

    local state = FieldSampler.fieldState
    local nitrogenMap = getNitrogenMap()
    local samples = {}
    for _, point in ipairs(FieldSampler.getPoints(field)) do
        state:update(point[1], point[2])
        if state.groundType ~= FieldGroundType.NONE then
            table.insert(samples, {
                fruit = state.fruitTypeIndex or 0,
                growth = state.growthState or 0,
                weed = state.weedState or 0,
                spray = state.sprayLevel or 0,
                lime = state.limeLevel or 0,
                roller = state.rollerLevel or 0,
                plow = state.plowLevel or 0,
                shred = state.stubbleShredLevel or 0,
                ground = state.groundType,
                nitrogen = FieldSampler.getMapValue(nitrogenMap, point[1], point[2]),
            })
        end
    end
    return samples
end

--- Returns the share of the samples that fulfil a condition.
function FieldSampler.getShare(samples, condition)
    if #samples == 0 then
        return 0
    end
    local numMatches = 0
    for _, sample in ipairs(samples) do
        if condition(sample) then
            numMatches = numMatches + 1
        end
    end
    return numMatches / #samples
end

--- Returns the fruit type that was found most often, or nil.
function FieldSampler.getMainFruitType(samples)
    local counts, bestIndex, bestCount = {}, nil, 0
    for _, sample in ipairs(samples) do
        local index = sample.fruit
        if index ~= 0 and index ~= FruitType.UNKNOWN then
            counts[index] = (counts[index] or 0) + 1
            if counts[index] > bestCount then
                bestIndex, bestCount = index, counts[index]
            end
        end
    end
    return bestIndex ~= nil and g_fruitTypeManager:getFruitTypeByIndex(bestIndex) or nil
end

--- Returns functions that judge the growth of a fruit type in a sample.
function FieldSampler.createGrowthChecks(fruitType)
    local index = fruitType.index
    local minHarvest = fruitType.minHarvestingGrowthState or 0
    local maxHarvest = fruitType.maxHarvestingGrowthState or 0
    local minPreparing = fruitType.minPreparingGrowthState or -1
    local maxPreparing = fruitType.maxPreparingGrowthState or -1
    local withered = fruitType.witheredState
    local cut = fruitType.cutState or 0

    --- Root crops are ready as soon as the haulm can be removed.
    local function isPreparable(growth)
        return minPreparing > 0 and growth >= minPreparing and growth <= maxPreparing
    end

    local checks = {}
    function checks.isRipe(sample)
        if sample.fruit ~= index then
            return false
        end
        return (minHarvest > 0 and sample.growth >= minHarvest and sample.growth <= maxHarvest)
            or isPreparable(sample.growth)
    end
    function checks.isWithered(sample)
        return sample.fruit == index and withered ~= nil and sample.growth == withered
    end
    function checks.isGrowing(sample)
        local growth = sample.growth
        return sample.fruit == index and growth > 0 and (minHarvest == 0 or growth < minHarvest)
            and not isPreparable(growth) and growth ~= cut and growth ~= withered
    end
    function checks.isHarvested(sample)
        local growth = sample.growth
        if sample.fruit ~= index or growth <= 0 or growth == withered then
            return false
        end
        return (maxHarvest > 0 and growth > maxHarvest) or (cut > 0 and growth == cut)
    end
    --- Anything that would be destroyed by plowing or cultivating.
    function checks.isStanding(sample)
        local growth = sample.growth
        return sample.fruit == index and growth > 0 and growth ~= cut and growth ~= withered
    end
    return checks
end

--- Returns true if a crop can be sown on this ground without cultivating it before.
function FieldSampler.getIsSowable(groundType)
    if FieldSampler.sowableGrounds == nil then
        FieldSampler.sowableGrounds = {}
        for _, name in ipairs({ "CULTIVATED", "PLOWED", "SEEDBED", "ROLLED_SEEDBED", "SOWN", "PLANTED", "RIDGE",
            "ROLLER_LINES" }) do
            if FieldGroundType[name] ~= nil then
                FieldSampler.sowableGrounds[FieldGroundType[name]] = true
            end
        end
    end
    return groundType == nil or FieldSampler.sowableGrounds[groundType] == true
end

--- Returns the weed states that can be removed with herbicide.
function FieldSampler.getTreatableWeeds()
    if FieldSampler.treatableWeeds == nil then
        FieldSampler.treatableWeeds = {}
        local weedSystem = g_currentMission.weedSystem
        local data = weedSystem ~= nil and weedSystem:getHerbicideReplacements() or nil
        if data ~= nil and data.weed ~= nil then
            for source, target in pairs(data.weed.replacements or {}) do
                if source ~= 0 and target ~= 0 then
                    FieldSampler.treatableWeeds[source] = true
                end
            end
        end
    end
    return FieldSampler.treatableWeeds
end

function FieldSampler.reset()
    FieldSampler.pointsByField = {}
    FieldSampler.fieldState = nil
    FieldSampler.nitrogenTargets = nil
    FieldSampler.treatableWeeds = nil
end

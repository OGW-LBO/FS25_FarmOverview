-- Data of the animal breeds of the map: price and output by age, breeding age and pregnancy.

AnimalBreeds = {}

AnimalBreeds.MAX_AGE = 120

--- Months before the best age in which a sale is already worth it.
AnimalBreeds.SALE_WINDOW_MONTHS = 3

AnimalBreeds.PHASE_YOUNG = 1
AnimalBreeds.PHASE_WINDOW = 2
AnimalBreeds.PHASE_PAST = 3

--- Breeds by sub type index, filled with the first request.
AnimalBreeds.breeds = nil

function AnimalBreeds.getCurveSum(curves, age)
    local sum = 0
    for _, curve in ipairs(curves) do
        sum = sum + (curve:get(age) or 0)
    end
    return sum
end

--- Returns the highest value of the summed curves and the age it is reached at.
local function getMaximum(curves)
    local maxValue, maxAge = 0, nil
    for age = 0, AnimalBreeds.MAX_AGE do
        local value = AnimalBreeds.getCurveSum(curves, age)
        if value > maxValue then
            maxValue, maxAge = value, age
        end
    end
    return maxValue, maxAge
end

local function getOutputCurves(subType)
    local curves = {}
    for _, name in ipairs({ "milk", "pallets" }) do
        local output = subType.output ~= nil and subType.output[name] or nil
        if type(output) == "table" and output.curve ~= nil then
            table.insert(curves, output.curve)
        end
    end
    return curves
end

--- The base game has no male animals, mods name the male counterpart of a breed as malePart.
local function getMaleSubTypeIndex(subType)
    if type(subType.malePart) ~= "string" then
        return nil
    end
    local male = g_currentMission.animalSystem:getSubTypeByName(subType.malePart)
    return male ~= nil and male.subTypeIndex or nil
end

local function loadBreeds()
    local breeds, isMale = {}, {}
    for index, subType in pairs(g_currentMission.animalSystem.subTypes) do
        local breed = {
            name = subType.fillTypeIndex ~= nil and g_fillTypeManager:getFillTypeTitleByIndex(subType.fillTypeIndex)
                or subType.name,
            pregnancyMonths = subType.reproductionDurationMonth,
            breedingAge = subType.reproductionMinAgeMonth,
            outputCurves = getOutputCurves(subType),
            maleSubTypeIndex = getMaleSubTypeIndex(subType),
            priceCurve = subType.sellPrice,
            foodCurve = subType.input ~= nil and subType.input.food or nil,
        }
        breed.maxOutput, breed.maxOutputAge = getMaximum(breed.outputCurves)
        if subType.sellPrice ~= nil then
            breed.maxPrice, breed.maxPriceAge = getMaximum({ subType.sellPrice })
        end
        if breed.maleSubTypeIndex ~= nil then
            isMale[breed.maleSubTypeIndex] = true
        end
        breeds[index] = breed
    end
    for index, breed in pairs(breeds) do
        breed.isMale = isMale[index] == true
    end
    return breeds
end

function AnimalBreeds.get(subTypeIndex)
    if AnimalBreeds.breeds == nil then
        AnimalBreeds.breeds = loadBreeds()
    end
    return AnimalBreeds.breeds[subTypeIndex]
end

function AnimalBreeds.getName(subTypeIndex)
    local breed = AnimalBreeds.get(subTypeIndex)
    return breed ~= nil and breed.name or nil
end

--- Returns the phase of an animal compared to the age with the best price, or nil.
function AnimalBreeds.getSalePhase(age, bestAge)
    if age == nil or bestAge == nil or bestAge <= 0 then
        return nil
    elseif age > bestAge then
        return AnimalBreeds.PHASE_PAST
    elseif age >= bestAge - AnimalBreeds.SALE_WINDOW_MONTHS then
        return AnimalBreeds.PHASE_WINDOW
    end
    return AnimalBreeds.PHASE_YOUNG
end

function AnimalBreeds.reset()
    AnimalBreeds.breeds = nil
end

--- Console command: lists price and output by age of all breeds.
function AnimalBreeds:consoleCommandPrint()
    local numBreeds = 0
    for index, subType in pairs(g_currentMission.animalSystem.subTypes) do
        local breed = AnimalBreeds.get(index)
        local prices, feed = {}, {}
        for _, age in ipairs({ 0, 6, 12, 18, 24, 36, 48, 60 }) do
            table.insert(prices, string.format("%d:%.0f", age, subType.sellPrice:get(age) or 0))
            if breed.foodCurve ~= nil then
                table.insert(feed, string.format("%d:%.0f", age, breed.foodCurve:get(age) or 0))
            end
        end
        print(string.format("  %-24s best price at %s months, best output at %s months, price by age %s, feed by age %s",
            tostring(breed.name), tostring(breed.maxPriceAge), tostring(breed.maxOutputAge), table.concat(prices, " "),
            #feed > 0 and table.concat(feed, " ") or "-"))
        numBreeds = numBreeds + 1
    end
    return string.format("%d breeds", numBreeds)
end

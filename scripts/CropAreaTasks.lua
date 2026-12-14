-- Compares the yearly need of the farm with stocks, growing crops and free fields.

CropAreaTasks = {}

--- A field counts for a crop if it is one of this many best recommendations.
CropAreaTasks.NUM_FITTING_CROPS = 3

CropAreaTasks.MIN_MISSING_HA = 0.1
CropAreaTasks.MONTHS_PER_YEAR = 12

local formatText, getText = OverviewFormat.formatText, OverviewFormat.getText

--- Returns the needs without the inputs of recipes whose products are not needed.
local function getPlannedNeeds(result)
    local totalNeeds = SupplyTasks.getTotalNeeds(result.needs)
    local dispensable = SupplyTasks.getDispensableInputs(result, totalNeeds, true)
    local planned = {}
    for name, monthlyNeed in pairs(totalNeeds) do
        local needOfAnimals = monthlyNeed - (result.needs.production[name] or 0)
        planned[name] = math.max(needOfAnimals, monthlyNeed - (dispensable[name] or 0))
    end
    return planned
end

local function getMainProduct(crop)
    return (CropRotationData.FRUIT_PRODUCTS[crop] or {})[1]
end

--- Returns the enabled crops by their main product.
local function getCropsByProduct()
    local crops = {}
    for _, crop in ipairs(MapCrops.getEnabled()) do
        local product = getMainProduct(crop)
        if product ~= nil then
            crops[product] = crops[product] or {}
            crops[product][crop] = true
        end
    end
    return crops
end

local function getGrowingHarvest(fields)
    local harvest, farmHa = {}, 0
    for _, entry in ipairs(fields) do
        local ha = entry.fieldInfo.area / 10000
        local crop = entry.fieldInfo.currentFruit
        local product = crop ~= nil and getMainProduct(crop) or nil
        if product ~= nil then
            harvest[product] = (harvest[product] or 0) + (CropRotationData.YIELD_L_PER_HA[crop] or 0) * ha
        end
        farmHa = farmHa + ha
    end
    return harvest, farmHa
end

--- The season does not matter here, because the area is planned for the whole year.
local function getFitsField(recommendations, crops)
    local top = recommendations[1]
    if top == nil then
        return false
    end
    local maxRank = CropAreaTasks.NUM_FITTING_CROPS
    if top.rank > maxRank then
        maxRank = maxRank - 1
    end
    for _, recommendation in ipairs(recommendations) do
        if crops[recommendation.crop] and (recommendation == top or recommendation.rank <= maxRank) then
            return true
        end
    end
    return false
end

local function getFreeFields(fields, crops)
    local fieldIds, ha = {}, 0
    for _, entry in ipairs(fields) do
        if entry.fieldInfo.currentFruit == nil and getFitsField(entry.recommendations, crops) then
            if #fieldIds < 3 then
                table.insert(fieldIds, tostring(entry.fieldInfo.fieldId))
            end
            ha = ha + entry.fieldInfo.area / 10000
        end
    end
    return fieldIds, ha
end

local function getBestYield(crops)
    local yield = 0
    for crop in pairs(crops) do
        yield = math.max(yield, CropRotationData.YIELD_L_PER_HA[crop] or 0)
    end
    return yield
end

local function addProduct(list, result, product, crops, requiredHa, farmHa, monthlyNeed)
    local text = formatText("fa_t_plan", "Area missing: %s", CropRotationData.getCropName(product))
    if farmHa > 0 and requiredHa > farmHa then
        list:add("plan", product, TaskAnalyzer.PRIO_INFO, "plan", text, "",
            getText("fa_d_plan_over", "production needs more than the farm can grow"))
        return
    end

    local fieldIds, freeHa = getFreeFields(result.fields, crops)
    if requiredHa - freeHa <= CropAreaTasks.MIN_MISSING_HA then
        return
    end
    local detail = getText("fa_d_plan_nofield", "no free field fits")
    if #fieldIds > 0 then
        detail = formatText("fa_d_plan_part", "free: %s = %.1f ha", table.concat(fieldIds, ", "), freeHa)
    end
    local isLow = (result.storage[product] or 0) / monthlyNeed < OverviewFormat.LOW_MONTHS
    list:add("plan", product, isLow and TaskAnalyzer.PRIO_SOON or TaskAnalyzer.PRIO_INFO, "plan", text,
        string.format("%.1f ha", requiredHa - freeHa), detail)
end

function CropAreaTasks.add(list, result)
    local cropsByProduct = getCropsByProduct()
    local growing, farmHa = getGrowingHarvest(result.fields)
    for product, monthlyNeed in pairs(getPlannedNeeds(result)) do
        local crops = cropsByProduct[product]
        local yield = crops ~= nil and getBestYield(crops) or 0
        local missing = monthlyNeed * CropAreaTasks.MONTHS_PER_YEAR - (result.storage[product] or 0)
            - (growing[product] or 0)
        if monthlyNeed > 0 and yield > 0 and missing > 0 then
            addProduct(list, result, product, crops, missing / yield, farmHa, monthlyNeed)
        end
    end
end

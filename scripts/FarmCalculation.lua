-- Collects fields, stocks, animals and productions of a farm and derives the recommendations
-- and tasks from them. The work is split into small steps that are spread over several frames.

FarmCalculation = {}

--- Time per frame that may be spent on the steps, in seconds.
FarmCalculation.FRAME_BUDGET = 0.001

FarmCalculation.INTERVAL_MS = 60000
FarmCalculation.MAX_LISTED_SHORTAGES = 5

--- Finished results by farm id.
FarmCalculation.results = {}

FarmCalculation.queue = {}
FarmCalculation.job = nil
FarmCalculation.intervalTimer = 0
FarmCalculation.numKnownFruitTypes = nil

local function refreshCropData()
    local numFruitTypes = #g_fruitTypeManager:getFruitTypes()
    if numFruitTypes ~= FarmCalculation.numKnownFruitTypes then
        FarmCalculation.numKnownFruitTypes = numFruitTypes
        MapCrops.load()
    end
    MapCrops.refreshYields()
end

local function calculateNeeds(job)
    local result = job.result
    result.needs = FeedAnalyzer.getNeeds(job.farmId, result.storage)
    result.needs.production = ProductionAnalyzer.getInputNeedsPerMonth(result.productions)
    result.needs.farmProducts = AnimalAnalyzer.getFarmProducts(job.farmId)
end

--- The expected harvest is added to the stocks, so the following fields do not all get the same crop.
local function calculateField(job, fieldInfo)
    local recommendations = RecommendationEngine.recommendForField(fieldInfo, job.expectedStorage,
        job.result.needs, job.numUses)
    SowingCalendar.sortRecommendations(recommendations, fieldInfo)
    local top = CropPlan.hold(fieldInfo, recommendations)
    if top ~= nil then
        job.numUses[top.crop] = (job.numUses[top.crop] or 0) + 1
        CropRotationData.addHarvest(job.expectedStorage, top.crop, fieldInfo.area)
    end
    table.insert(job.result.fields, { fieldInfo = fieldInfo, recommendations = recommendations })
end

--- Lists the products of the fields that run out soon, shortest range first.
local function calculateShortages(job)
    local result = job.result
    local needs = result.needs
    local shortages, isChecked = {}, {}

    for _, products in pairs(CropRotationData.FRUIT_PRODUCTS) do
        local product = products[1]
        if product ~= nil and not isChecked[product] then
            isChecked[product] = true
            local monthlyNeed = RecommendationEngine.getMonthlyNeed(needs, product)
            if monthlyNeed > 0 then
                local months = (result.storage[product] or 0) / monthlyNeed
                if (needs.production[product] or 0) <= 0 then
                    months = months + (needs.replacementMonths[product] or 0)
                end
                if months < OverviewFormat.LOW_MONTHS then
                    table.insert(shortages, { product = product, name = CropRotationData.getCropName(product),
                        months = months, monthlyNeed = monthlyNeed })
                end
            end
        end
    end

    table.sort(shortages, function(a, b)
        if a.months ~= b.months then
            return a.months < b.months
        elseif a.monthlyNeed ~= b.monthlyNeed then
            return a.monthlyNeed > b.monthlyNeed
        end
        return a.product < b.product
    end)
    result.shortages = shortages

    local listedMonths = {}
    for i = 1, math.min(#shortages, FarmCalculation.MAX_LISTED_SHORTAGES) do
        listedMonths[shortages[i].product] = shortages[i].months
    end
    result.shortageByCrop = {}
    for crop, products in pairs(CropRotationData.FRUIT_PRODUCTS) do
        result.shortageByCrop[crop] = products[1] ~= nil and listedMonths[products[1]] or nil
    end
end

--- Runs the given steps next, before the remaining ones of the job.
local function insertSteps(job, steps)
    for i = #steps, 1, -1 do
        table.insert(job.steps, 1, steps[i])
    end
end

local function insertFieldSteps(job)
    job.expectedStorage = {}
    for name, liters in pairs(job.result.storage) do
        job.expectedStorage[name] = liters
    end

    local steps = {}
    for _, fieldInfo in ipairs(FieldAnalyzer.getOwnFields(job.farmId)) do
        table.insert(steps, function() calculateField(job, fieldInfo) end)
    end
    insertSteps(job, steps)
end

local function createJob(farmId)
    local result = { farmId = farmId, fields = {}, plans = {}, tasks = {} }
    local job = { farmId = farmId, result = result, numUses = {} }
    job.steps = {
        refreshCropData,
        function() result.storage = StorageAnalyzer.getTotals(farmId) end,
        function() result.capacities = StorageAnalyzer.getCapacities(farmId) end,
        function() result.productions = ProductionAnalyzer.getProductions(farmId) end,
        function() calculateNeeds(job) end,
        function() insertFieldSteps(job) end,
        function() result.marketTips = MarketAnalyzer.getTips(result.storage) end,
        function() calculateShortages(job) end,
        function() CropPlan.checkForChanges(farmId) end,
        function() insertSteps(job, TaskAnalyzer.createSteps(result)) end,
    }
    return job
end

--- Runs the steps until the time is up. Returns true if the job is finished.
local function runJob(job, maxSeconds)
    local startTime = maxSeconds ~= nil and getTimeSec() or 0
    while #job.steps > 0 do
        local step = table.remove(job.steps, 1)
        step()
        if maxSeconds ~= nil and getTimeSec() - startTime >= maxSeconds then
            break
        end
    end
    return #job.steps == 0
end

local function finishJob(job)
    job.result.time = g_time
    FarmCalculation.results[job.farmId] = job.result
    if job.farmId == FieldAnalyzer.getLocalFarmId() then
        TaskAnalyzer.tasks = job.result.tasks
        FarmSync.notifyChanged()
    end
end

local function removeFromQueue(farmId)
    for i = #FarmCalculation.queue, 1, -1 do
        if FarmCalculation.queue[i] == farmId then
            table.remove(FarmCalculation.queue, i)
        end
    end
end

--- Calculates a farm at once.
function FarmCalculation.calculate(farmId)
    if farmId == nil then
        return nil
    end

    removeFromQueue(farmId)
    if FarmCalculation.job ~= nil and FarmCalculation.job.farmId == farmId then
        FarmCalculation.job = nil
    end

    local job = createJob(farmId)
    runJob(job)
    finishJob(job)
    return job.result
end

--- Calculates a farm during the next frames.
function FarmCalculation.request(farmId)
    if farmId ~= nil and farmId ~= FarmManager.SPECTATOR_FARM_ID then
        removeFromQueue(farmId)
        table.insert(FarmCalculation.queue, farmId)
    end
end

--- Shows a changed crop at once, everything that depends on it follows with the next calculation.
function FarmCalculation.updateField(farmId, fieldId)
    local result = FarmCalculation.results[farmId or 0]
    if result ~= nil then
        for i, entry in ipairs(result.fields) do
            if entry.fieldInfo.fieldId == fieldId then
                SowingCalendar.sortRecommendations(entry.recommendations, entry.fieldInfo)
                CropPlan.hold(entry.fieldInfo, entry.recommendations)
                result.plans[i] = nil
            end
        end
    end
    if FarmCalculation.job ~= nil and FarmCalculation.job.farmId == farmId then
        FarmCalculation.job = nil
    end
    FarmCalculation.request(farmId)
end

--- Returns the last result of the farm of the local player, or nil for spectators.
function FarmCalculation.getLocalResult()
    local farmId = FieldAnalyzer.getLocalFarmId()
    if farmId == nil then
        return nil
    end
    return FarmCalculation.results[farmId] or FarmCalculation.calculate(farmId)
end

--- Returns the crops that fit on a field of the local farm during the next seasons.
function FarmCalculation.getForesight(fieldIndex)
    local result = FarmCalculation.getLocalResult()
    local entry = result ~= nil and result.fields[fieldIndex] or nil
    if entry == nil then
        return nil
    end

    if result.plans[fieldIndex] == nil then
        result.plans[fieldIndex] = ForesightPlanner.planField(entry.fieldInfo, result.storage, result.needs)
    end
    return result.plans[fieldIndex]
end

--- Calculates all farms on a server, because it decides about their crops and tasks.
function FarmCalculation.requestAll()
    if FarmSync.getIsMultiplayerServer() then
        for _, farm in pairs(g_farmManager:getFarms()) do
            FarmCalculation.request(farm.farmId)
        end
    else
        FarmCalculation.request(FieldAnalyzer.getLocalFarmId())
    end
end

function FarmCalculation.update(dt)
    FarmCalculation.intervalTimer = FarmCalculation.intervalTimer + dt
    if FarmCalculation.intervalTimer >= FarmCalculation.INTERVAL_MS then
        FarmCalculation.intervalTimer = 0
        FarmCalculation.requestAll()
    end

    if FarmCalculation.job == nil and #FarmCalculation.queue > 0 then
        FarmCalculation.job = createJob(table.remove(FarmCalculation.queue, 1))
    end

    local job = FarmCalculation.job
    if job ~= nil and runJob(job, FarmCalculation.FRAME_BUDGET) then
        FarmCalculation.job = nil
        finishJob(job)
    end
end

--- Drops everything that has been calculated, for example after a change of the farm.
function FarmCalculation.reset()
    FarmCalculation.results = {}
    FarmCalculation.queue = {}
    FarmCalculation.job = nil
end

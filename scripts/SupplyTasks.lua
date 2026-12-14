-- Tasks for products that run out, productions without input and good selling prices.

SupplyTasks = {}

--- Products of a recipe that last longer than this do not need more input.
SupplyTasks.SUPPLIED_MONTHS = 6

SupplyTasks.MIN_PRICE_RATIO = 1.10
SupplyTasks.MAX_PRICE_TIPS = 3

--- Productions and barns get these on their own.
SupplyTasks.IGNORED_PRODUCTS = { WATER = true }

local formatText, getText = OverviewFormat.formatText, OverviewFormat.getText

--- Returns the monthly need of all products that are needed anywhere on the farm.
function SupplyTasks.getTotalNeeds(needs)
    local total = {}
    for _, list in ipairs({ needs.feed, needs.bedding, needs.production }) do
        for name in pairs(list) do
            total[name] = RecommendationEngine.getMonthlyNeed(needs, name)
        end
    end
    return total
end

--- Returns the monthly input of the running recipes whose products nobody is waiting for.
--- @param includeUnneeded boolean true to include recipes whose products are not needed on the farm
function SupplyTasks.getDispensableInputs(result, totalNeeds, includeUnneeded)
    local inputs = {}
    ProductionAnalyzer.forEachActiveRecipe(result.productions, function(recipe)
        local isNeeded, isSupplied = false, true
        for _, output in ipairs(recipe.outputs) do
            local monthlyNeed = totalNeeds[output.name] or 0
            if monthlyNeed > 0 then
                isNeeded = true
                local months = (result.storage[output.name] or 0) / monthlyNeed
                isSupplied = isSupplied and months >= SupplyTasks.SUPPLIED_MONTHS
            end
        end

        -- The needs do not contain recipes with a full output.
        local isDispensable = isNeeded and isSupplied or (includeUnneeded and not isNeeded)
        if isDispensable and not ProductionAnalyzer.getIsOutputFull(recipe) then
            for name, liters in pairs(recipe.monthlyInputs) do
                inputs[name] = (inputs[name] or 0) + liters
            end
        end
    end)
    return inputs
end

--- Returns the products that grow on fields, and the ones of perennial crops that cannot be sown.
local function getFieldProducts()
    local sown, perennial = {}, {}
    for crop, products in pairs(CropRotationData.FRUIT_PRODUCTS) do
        local info = MapCrops.infos[crop]
        local target = (info == nil or info.isSeedable) and sown or perennial
        for _, name in ipairs(products) do
            target[name] = true
        end
    end
    return sown, perennial
end

--- Products with the same title are one entry, for example several kinds of grass.
local function getProductGroups(result)
    local totalNeeds = SupplyTasks.getTotalNeeds(result.needs)
    local dispensable = SupplyTasks.getDispensableInputs(result, totalNeeds, false)
    local sown, perennial = getFieldProducts()
    local groups = {}
    for name, totalNeed in pairs(totalNeeds) do
        local monthlyNeed = totalNeed - (dispensable[name] or 0)
        if monthlyNeed > 0 and not SupplyTasks.IGNORED_PRODUCTS[name] then
            local title = OverviewFormat.getFillTypeTitle(name)
            local group = groups[title] or { title = title, names = {}, monthlyNeed = 0, stock = 0,
                productionNeed = 0, isSown = false, isPerennial = false }
            groups[title] = group
            table.insert(group.names, name)
            group.monthlyNeed = group.monthlyNeed + monthlyNeed
            group.stock = group.stock + (result.storage[name] or 0)
            group.productionNeed = group.productionNeed
                + math.max(0, (result.needs.production[name] or 0) - (dispensable[name] or 0))
            group.isSown = group.isSown or sown[name] == true
            group.isPerennial = group.isPerennial or perennial[name] == true
        end
    end
    for _, group in pairs(groups) do
        table.sort(group.names)
    end
    return groups
end

local function addGroup(list, result, group)
    local name = group.names[1]
    local months = group.stock / group.monthlyNeed
    if group.productionNeed <= 0 then
        months = months + (result.needs.replacementMonths[name] or 0)
    end
    if months >= OverviewFormat.CRITICAL_MONTHS then
        return
    end

    local priority, detail = TaskAnalyzer.PRIO_URGENT, getText("fa_d_buy", "buy or produce")
    if result.needs.farmProducts[name] then
        priority, detail = TaskAnalyzer.PRIO_INFO, getText("fa_d_ownProduce", "from your animals")
    elseif group.isPerennial and not group.isSown then
        priority, detail = TaskAnalyzer.PRIO_INFO, getText("fa_d_perennial", "perennial crop")
    elseif group.isSown then
        detail = getText("fa_plan_supply", "plan supply")
    end
    list:add("low", name, priority, "storage", formatText("fa_t_low", "Running low: %s", group.title),
        OverviewFormat.formatRange(months), detail)
    for _, otherName in ipairs(group.names) do
        list:countAs("low", otherName)
    end
end

function SupplyTasks.addShortages(list, result)
    for _, group in pairs(getProductGroups(result)) do
        addGroup(list, result, group)
    end
end

function SupplyTasks.addStoppedProductions(list, result)
    ProductionAnalyzer.forEachActiveRecipe(result.productions, function(recipe, production)
        for _, input in ipairs(recipe.inputs) do
            if input.level <= 0 then
                local name = OverviewFormat.truncate(OverviewFormat.localize(production.name), 26)
                list:add("prodstop", TaskKeys.getObjectKey(production.placeable), TaskAnalyzer.PRIO_URGENT,
                    "production", formatText("fa_t_prodstop", "Production stopped: %s", name), "",
                    formatText("fa_missing", "missing: %s", OverviewFormat.getFillTypeTitle(input.name)))
                return
            end
        end
    end)
end

function SupplyTasks.addPriceTips(list, result)
    for i = 1, math.min(#result.marketTips, SupplyTasks.MAX_PRICE_TIPS) do
        local tip = result.marketTips[i]
        if tip.ratio >= SupplyTasks.MIN_PRICE_RATIO then
            list:add("sell", tip.name, TaskAnalyzer.PRIO_INFO, "market",
                formatText("fa_t_sell", "Good price: %s", OverviewFormat.getFillTypeTitle(tip.name)),
                string.format("+%.0f%%", (tip.ratio - 1) * 100),
                OverviewFormat.truncate(tip.stationName or "", 22))
        end
    end
end

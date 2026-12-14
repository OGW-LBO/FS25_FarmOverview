-- Tasks of the barns: sales, purchases, feed, bedding and full storages.

AnimalTasks = {}

--- Fill levels below or above which something has to be refilled or collected.
AnimalTasks.LOW_LEVEL = 0.15
AnimalTasks.HIGH_LEVEL = 0.85
AnimalTasks.FULL_LEVEL = 0.98

AnimalTasks.MAX_NAME_LENGTH = 26

local formatText, getText = OverviewFormat.formatText, OverviewFormat.getText

local function addSale(list, husbandry, objectKey, name)
    local plan = husbandry.salePlan
    local isUrgent = plan.mainReason == AnimalSalePlan.SELL_SPACE
    list:add("sellplan", objectKey, isUrgent and TaskAnalyzer.PRIO_URGENT or TaskAnalyzer.PRIO_SOON, "animal",
        formatText("fa_t_sellplan", "Sell animals: %s", name),
        string.format("%d %s", plan.numToSell, getText("fa_unit_animals", "animals")),
        string.format("%s, %s", AnimalTexts.getSellReason(plan.mainReason, husbandry.animalType),
            OverviewFormat.formatMoney(plan.value)))
end

local function addPurchase(list, husbandry, objectKey, name)
    local purchase = husbandry.salePlan.purchases[1]
    list:add("buyanimals", objectKey, TaskAnalyzer.PRIO_INFO, "animal",
        formatText("fa_t_buyanimals", "Buy animals: %s", name),
        string.format("%d x %s", purchase.count, AnimalBreeds.getName(purchase.subTypeIndex) or "?"),
        AnimalTexts.getPurchaseReason(purchase.reason, husbandry.animalType))
end

--- Adds the advice for the herd of a barn.
function AnimalTasks.addAdvice(list, husbandry)
    local advice = AnimalAnalyzer.getAdvice(husbandry)
    local name = OverviewFormat.truncate(husbandry.name or husbandry.animalType, AnimalTasks.MAX_NAME_LENGTH)
    local objectKey = TaskKeys.getObjectKey(husbandry.placeable)

    if advice == AnimalAnalyzer.ADVICE_SELL then
        addSale(list, husbandry, objectKey, name)
    elseif advice == AnimalAnalyzer.ADVICE_BUY then
        addPurchase(list, husbandry, objectKey, name)
    elseif advice == AnimalAnalyzer.ADVICE_FULL then
        list:add("barnfull", objectKey, TaskAnalyzer.PRIO_SOON, "animal",
            formatText("fa_t_barnfull", "Barn full: %s", name),
            string.format("%d/%d", husbandry.count, husbandry.maxCount),
            getText("fa_d_allneeded", "all animals needed, expand the barn"))
    elseif advice == AnimalAnalyzer.ADVICE_FEED then
        list:add("productivity", objectKey, TaskAnalyzer.PRIO_INFO, "animal",
            formatText("fa_t_productivity", "Low productivity: %s", name),
            string.format("%.0f%%", husbandry.productivity * 100),
            getText("fa_d_feedbetter", "feed better - selling does not help"))
    end
end

local function addCondition(list, placeable, index, info, hasAnimals)
    if info.valueText ~= nil or info.disabled == true or type(info.ratio) ~= "number" then
        return
    end

    local title = tostring(info.title or "?")
    local name = OverviewFormat.truncate(placeable:getName(), AnimalTasks.MAX_NAME_LENGTH)
    local subject = string.format("%s#%s", TaskKeys.getObjectKey(placeable),
        TaskKeys.getConditionName(placeable, title) or tostring(index))
    local value = string.format("%.0f%%", info.ratio * 100)

    if info.invertedBar == true then
        if info.ratio >= AnimalTasks.HIGH_LEVEL then
            local isFull = info.ratio >= AnimalTasks.FULL_LEVEL
            list:add("out", subject, isFull and TaskAnalyzer.PRIO_URGENT or TaskAnalyzer.PRIO_SOON, "animal",
                formatText("fa_t_collect", "Collect %s: %s", title, name), value)
        end
    elseif hasAnimals and info.ratio < AnimalTasks.LOW_LEVEL then
        list:add("in", subject, TaskAnalyzer.PRIO_URGENT, "animal",
            formatText("fa_t_refill", "Refill %s: %s", title, name), value)
    end
end

--- Adds the trough, the pallets and all other levels of a barn.
function AnimalTasks.addLevels(list, placeable)
    local hasAnimals = placeable.getNumOfAnimals ~= nil and (placeable:getNumOfAnimals() or 0) > 0
    local name = OverviewFormat.truncate(placeable:getName(), AnimalTasks.MAX_NAME_LENGTH)
    local objectKey = TaskKeys.getObjectKey(placeable)

    local foodCapacity = hasAnimals and placeable.getFoodCapacity ~= nil and placeable:getFoodCapacity() or 0
    if foodCapacity > 0 then
        local level = (placeable:getTotalFood() or 0) / foodCapacity
        if level < AnimalTasks.LOW_LEVEL then
            list:add("food", objectKey, TaskAnalyzer.PRIO_URGENT, "animal",
                formatText("fa_t_food", "Refill feed: %s", name), string.format("%.0f%%", level * 100))
        end
    end

    local pallets = placeable.spec_husbandryPallets
    if pallets ~= nil and pallets.palletLimitReached == true then
        list:add("palletfull", objectKey, TaskAnalyzer.PRIO_URGENT, "animal",
            formatText("fa_t_palletfull", "Pallet spot full: %s", name))
    end

    for index, info in ipairs(placeable:getConditionInfos() or {}) do
        addCondition(list, placeable, index, info, hasAnimals)
    end
end

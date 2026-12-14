-- Rows of the animal section: value of the herd, advice for every barn and the feed stocks.

AnimalRows = {}

AnimalRows.MAX_SALE_GROUPS = 6
AnimalRows.INDENT = "      "

local COLOR = OverviewFormat.COLOR
local getText = OverviewFormat.getText
local formatText = OverviewFormat.formatText
local formatMoney = OverviewFormat.formatMoney
local formatLiters = OverviewFormat.formatLiters

--- These animals should be sold at once instead of when it suits.
local URGENT_REASONS = {
    [AnimalSalePlan.SELL_SPACE] = true,
    [AnimalSalePlan.SELL_PAST_BEST_PRICE] = true,
}

local function getValue(groups)
    local value = nil
    for _, group in ipairs(groups) do
        if group.totalValue ~= nil then
            value = (value or 0) + group.totalValue
        end
    end
    return value
end

local function addHerdValue(rows, husbandries)
    local herdValue, numToSell, saleValue = nil, 0, 0
    for _, husbandry in ipairs(husbandries) do
        local value = getValue(husbandry.groups)
        if value ~= nil then
            herdValue = (herdValue or 0) + value
        end
        numToSell = numToSell + husbandry.salePlan.numToSell
        saleValue = saleValue + husbandry.salePlan.value
    end
    if herdValue == nil then
        return
    end

    table.insert(rows, { cells = {
        { t = getText("fa_herd_value", "Herd value"), col = COLOR.grey },
        { t = "" },
        { t = formatMoney(herdValue), col = COLOR.white },
        { t = "" },
        { t = numToSell > 0 and formatText("fa_herd_sell", "%d animals to sell = %s", numToSell,
            formatMoney(saleValue)) or "", col = numToSell > 0 and COLOR.green or COLOR.grey },
        { t = "" },
    } })
end

local function getAdviceCell(husbandry)
    local advice = AnimalAnalyzer.getAdvice(husbandry)
    if advice == AnimalAnalyzer.ADVICE_SELL then
        local plan = husbandry.salePlan
        return { t = formatText("fa_stall_sell", "sell %d (%s)", plan.numToSell, formatMoney(plan.value)),
            col = URGENT_REASONS[plan.mainReason] and COLOR.red or COLOR.green }
    elseif advice == AnimalAnalyzer.ADVICE_BUY then
        return { t = getText("fa_stall_buy", "buy animals"), col = COLOR.yellow }
    elseif advice == AnimalAnalyzer.ADVICE_FULL then
        return { t = getText("fa_stall_full", "full, all needed"), col = COLOR.yellow }
    elseif advice == AnimalAnalyzer.ADVICE_FEED then
        return { t = formatText("fa_lage_quali", "low output %d%% - feed better",
            math.floor(husbandry.productivity * 100 + 0.5)), col = COLOR.yellow }
    end
    return { t = getText("fa_stall_ok", "nothing to sell"), col = COLOR.grey }
end

local function getAgeText(averageAge)
    if averageAge == nil then
        return "-"
    end
    local months = math.floor(averageAge + 0.5)
    return string.format("%d %s", months,
        months == 1 and getText("fa_unit_month", "month") or getText("fa_unit_months", "months"))
end

local function createBarnRow(husbandry)
    local name = husbandry.name
    if name == nil or name == "" then
        name = AnimalTexts.getAnimalName(husbandry.animalType)
    end
    local value = getValue(husbandry.groups)

    return { stall = husbandry.placeable, cells = {
        { t = OverviewFormat.truncate(name, 34), col = COLOR.white },
        { t = string.format("%d / %d", husbandry.count, husbandry.maxCount), col = COLOR.white },
        { t = value ~= nil and formatMoney(value) or "", col = COLOR.white },
        { t = getAgeText(husbandry.averageAge), col = COLOR.blue },
        getAdviceCell(husbandry),
        { t = getText("fa_stall_open", "open"), col = COLOR.grey },
    } }
end

local function createSaleRow(group, animalType)
    local color = URGENT_REASONS[group.sellReason] and COLOR.red or COLOR.green
    local condition = string.format("%d %s", group.age, getText("fa_unit_mo_short", "mo."))
    if group.health ~= nil then
        condition = string.format("%s, %d %%", condition, math.floor(group.health + 0.5))
    end

    return { cells = {
        { t = AnimalRows.INDENT .. (group.breedName or getText("fa_unknown_breed", "unknown")), col = COLOR.blue },
        { t = formatText("fa_sell_of", "%d of %d", group.numToSell, group.count), col = color },
        { t = group.value ~= nil and formatMoney(group.value) .. getText("fa_per_head", "/head") or "", col = COLOR.grey },
        { t = condition, col = COLOR.grey },
        { t = AnimalTexts.getSellReason(group.sellReason, animalType), col = color },
        { t = group.monthsToBirth ~= nil and formatText("fa_calving_short", "+%d mo",
            math.floor(group.monthsToBirth + 0.5)) or "", col = COLOR.blue },
    } }
end

local function addSales(rows, husbandry)
    local numGroups = 0
    for _, group in ipairs(husbandry.groups) do
        if (group.numToSell or 0) > 0 then
            numGroups = numGroups + 1
            if numGroups <= AnimalRows.MAX_SALE_GROUPS then
                table.insert(rows, createSaleRow(group, husbandry.animalType))
            end
        end
    end
    if numGroups > AnimalRows.MAX_SALE_GROUPS then
        table.insert(rows, OverviewFormat.createTextRow(AnimalRows.INDENT ..
            formatText("fa_more_groups", "+ %d more", numGroups - AnimalRows.MAX_SALE_GROUPS), COLOR.grey))
    end
end

local function addKeptAnimals(rows, husbandry)
    local counts, reasons = {}, {}
    for _, group in ipairs(husbandry.groups) do
        local numToKeep = group.count - (group.numToSell or 0)
        if numToKeep > 0 then
            local reason = group.keepReason or AnimalSalePlan.KEEP_GROWING
            if counts[reason] == nil then
                counts[reason] = 0
                table.insert(reasons, reason)
            end
            counts[reason] = counts[reason] + numToKeep
        end
    end

    for _, reason in ipairs(reasons) do
        table.insert(rows, { cells = {
            { t = AnimalRows.INDENT .. formatText("fa_keep_line", "keep: %s", AnimalTexts.getKeepReason(reason)),
                col = COLOR.grey },
            { t = tostring(counts[reason]), col = COLOR.grey },
            { t = "" }, { t = "" }, { t = "" }, { t = "" },
        } })
    end
end

local function addPurchases(rows, husbandry)
    for _, purchase in ipairs(husbandry.salePlan.purchases) do
        local breedName = AnimalBreeds.getName(purchase.subTypeIndex) or getText("fa_unknown_breed", "unknown")
        table.insert(rows, { cells = {
            { t = AnimalRows.INDENT .. formatText("fa_buy_line", "buy: %d x %s", purchase.count, breedName),
                col = COLOR.yellow },
            { t = "" }, { t = "" }, { t = "" },
            { t = AnimalTexts.getPurchaseReason(purchase.reason, husbandry.animalType), col = COLOR.yellow },
            { t = "" },
        } })
    end
end

local function addHusbandries(rows, husbandries)
    if #husbandries == 0 then
        return
    end

    table.insert(rows, { section = getText("fa_sec_herd") })
    addHerdValue(rows, husbandries)
    table.insert(rows, { head = {
        getText("fa_h_animal"), getText("fa_h_count"), getText("fa_h_value"),
        getText("fa_h_agehealth", "Age, health"), getText("fa_h_advice", "Advice"), "",
    } })
    for _, husbandry in ipairs(husbandries) do
        table.insert(rows, createBarnRow(husbandry))
        addSales(rows, husbandry)
        if husbandry.salePlan.numToSell > 0 or #husbandry.salePlan.purchases > 0 then
            addKeptAnimals(rows, husbandry)
        end
        addPurchases(rows, husbandry)
    end
end

--- Feeds with the same title, for example grass and its windrow, share a row.
local function getFeedItems(result)
    local items, itemByTitle = {}, {}
    for name, need in pairs(result.needs.feed) do
        if need > 0 then
            local title = OverviewFormat.getFillTypeTitle(name)
            local item = itemByTitle[title]
            if item == nil then
                item = { title = title, need = 0, stock = 0 }
                itemByTitle[title] = item
                table.insert(items, item)
            end
            item.need = item.need + need
            item.stock = item.stock + (result.storage[name] or 0)
        end
    end
    for _, item in ipairs(items) do
        item.months = item.stock / item.need
    end
    table.sort(items, function(a, b)
        if a.months ~= b.months then
            return a.months < b.months
        end
        return a.title < b.title
    end)
    return items
end

local function addFeed(rows, result)
    local items = getFeedItems(result)
    if #items == 0 then
        return
    end

    table.insert(rows, { section = getText("fa_sec_feeddemand") })
    table.insert(rows, { head = {
        getText("fa_h_feed"), getText("fa_h_demand"), getText("fa_h_stock"), getText("fa_h_range"), "", "",
    } })
    for _, item in ipairs(items) do
        table.insert(rows, { cells = {
            { t = item.title, col = COLOR.white },
            { t = formatLiters(item.need) .. " L", col = COLOR.grey },
            { t = formatLiters(item.stock) .. " L", col = COLOR.white },
            { t = OverviewFormat.formatRange(item.months), col = OverviewFormat.getRangeColor(item.months) },
            { t = "" }, { t = "" },
        } })
    end
end

local function addRation(rows, result)
    if not result.needs.usesRation then
        return
    end

    local names = {}
    for name in pairs(FeedAnalyzer.ration) do
        table.insert(names, name)
    end
    table.sort(names)

    table.insert(rows, { section = getText("fa_sec_tmr") })
    for _, name in ipairs(names) do
        table.insert(rows, { cells = {
            { t = OverviewFormat.getFillTypeTitle(name), col = COLOR.white },
            { t = string.format("%.0f%%", FeedAnalyzer.ration[name] * 100), col = COLOR.grey },
            { t = formatLiters(result.storage[name] or 0) .. " L", col = COLOR.white },
            { t = "" }, { t = "" }, { t = "" },
        } })
    end
end

function AnimalRows.getRows(result)
    local rows = {}
    addHusbandries(rows, result.needs.husbandries)
    addFeed(rows, result)
    addRation(rows, result)
    return rows
end

--- Opens the animal dialog of the game for a barn of the own farm.
function AnimalRows.openBarn(placeable)
    if not g_currentMission:getHasPlayerPermission("tradeAnimals")
            or placeable:getOwnerFarmId() ~= g_currentMission:getFarmId() then
        return
    end
    g_gui:changeScreen(nil)
    AnimalScreen.show(placeable, nil, false)
end

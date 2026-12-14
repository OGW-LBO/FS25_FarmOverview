-- Rows of the storage section: stock, demand, range and market price of every product.

StorageRows = {}

--- Price above the usual one from which a product is marked.
StorageRows.MIN_PRICE_RATIO = 1.05

--- Filling from which a storage is shown as full.
StorageRows.FULL_RATIO = 0.95

--- Objects outside of a silo also count, so the stock can be larger than the capacity.
StorageRows.CAPACITY_TOLERANCE = 1.001

local FEED = {
    GRASS = true, DRYGRASS = true, SILAGE = true, STRAW = true, CHAFF = true,
    FORAGE = true, FORAGE_MIXING = true, PIGFOOD = true, PIGFOODWF = true,
    CHICKENFOOD = true, ALFALFA = true, DRYALFALFA = true, CLOVER = true,
    DRYCLOVER = true, MEADOW = true,
}

local FEED_PATTERNS = { "GRAS", "HAY", "HEU", "STRAW", "STROH", "SILAGE", "FORAGE", "FUTTER", "FOOD" }

local ANIMAL_PRODUCTS = {
    MILK = true, GOATMILK = true, BUFFALOMILK = true, EGG = true, WOOL = true,
    HONEY = true, MANURE = true, LIQUIDMANURE = true, DIGESTATE = true,
    COMPOST = true, COMPOSTRAW = true, COMPOST_BOXED = true,
}

local SUPPLIES = {
    FERTILIZER = true, LIQUIDFERTILIZER = true, HERBICIDE = true, LIME = true,
    SEEDS = true, DIESEL = true, DEF = true, WATER = true, ROADSALT = true,
    TREESAPLINGS = true,
}

local GROUP_TITLES = { "fa_grp_feed", "fa_grp_crops", "fa_grp_animalprod", "fa_grp_supplies", "fa_grp_other" }

local COLOR = OverviewFormat.COLOR
local getText = OverviewFormat.getText

local function getIsFeed(name, needs)
    if FEED[name] then
        return true
    end

    local title = string.upper(OverviewFormat.getFillTypeTitle(name))
    for _, pattern in ipairs(FEED_PATTERNS) do
        if string.find(name, pattern, 1, true) ~= nil or string.find(title, pattern, 1, true) ~= nil then
            return true
        end
    end
    if CropRotationData.DISPLAY_NAMES[name] ~= nil then
        return false
    end
    return (needs.feed[name] or 0) > 0 or (needs.bedding[name] or 0) > 0
end

local function getGroupIndex(name, needs)
    if getIsFeed(name, needs) then
        return 1
    elseif CropRotationData.DISPLAY_NAMES[name] ~= nil then
        return 2
    elseif ANIMAL_PRODUCTS[name] then
        return 3
    elseif SUPPLIES[name] then
        return 4
    end
    return 5
end

local function getPriceRatios(tips)
    local ratios = {}
    for _, tip in ipairs(tips) do
        if tip.ratio >= StorageRows.MIN_PRICE_RATIO then
            ratios[tip.name] = tip.ratio
        end
    end
    return ratios
end

local function createRow(item, result, priceRatios)
    local liters = OverviewFormat.formatLiters(item.liters)
    local stockText = liters .. " L"
    local fullText, fullColor = "", COLOR.grey
    local capacity = result.capacities[item.name] or 0
    if capacity > 0 and item.liters <= capacity * StorageRows.CAPACITY_TOLERANCE then
        local ratio = item.liters / capacity
        stockText = string.format("%s / %s L", liters, OverviewFormat.formatLiters(capacity))
        fullText = string.format("%.0f%%", math.min(ratio, 1) * 100)
        fullColor = ratio >= StorageRows.FULL_RATIO and COLOR.red or COLOR.grey
    end

    local needText, rangeText, months = "", "", nil
    local monthlyNeed = RecommendationEngine.getMonthlyNeed(result.needs, item.name)
    if monthlyNeed > 0 then
        months = item.liters / monthlyNeed
        needText = OverviewFormat.formatLiters(monthlyNeed) .. " L"
        rangeText = OverviewFormat.formatRange(months)
    end

    local priceRatio = priceRatios[item.name]
    return { cells = {
        { t = OverviewFormat.getFillTypeTitle(item.name), col = COLOR.white },
        { t = stockText, col = COLOR.white },
        { t = needText, col = COLOR.grey },
        { t = rangeText, col = OverviewFormat.getRangeColor(months) },
        { t = priceRatio ~= nil and string.format("€ +%.0f%%", (priceRatio - 1) * 100) or "", col = COLOR.green },
        { t = fullText, col = fullColor },
    } }
end

function StorageRows.getRows(result)
    local groups = {}
    for name, liters in pairs(result.storage) do
        if liters > 0 then
            local index = getGroupIndex(name, result.needs)
            groups[index] = groups[index] or {}
            table.insert(groups[index], { name = name, liters = liters })
        end
    end

    local rows = { { head = {
        getText("fa_h_goods"), getText("fa_h_stock"), getText("fa_h_demand"),
        getText("fa_h_range"), getText("fa_h_market"), getText("fa_h_full", "FULL"),
    } } }
    local priceRatios = getPriceRatios(result.marketTips)
    for index, title in ipairs(GROUP_TITLES) do
        if groups[index] ~= nil then
            table.sort(groups[index], function(a, b)
                if a.liters ~= b.liters then
                    return a.liters > b.liters
                end
                return a.name < b.name
            end)
            table.insert(rows, { section = getText(title) })
            for _, item in ipairs(groups[index]) do
                table.insert(rows, createRow(item, result, priceRatios))
            end
        end
    end
    return rows
end

-- Rows of the finance section. The numbers come from the report of the mod FS25_FarmEconomy.

FinanceBridge = {}

FinanceBridge.MOD_NAME = "FS25_FarmEconomy"

local COLOR = {
    good = { 0.45, 0.80, 0.30 },
    bad = { 0.95, 0.40, 0.30 },
    normal = OverviewFormat.COLOR.white,
    grey = OverviewFormat.COLOR.grey,
    total = OverviewFormat.COLOR.green,
}

local UNIT_HECTARES = "ha"

--- Keys of the assets in the report and their texts.
local ASSETS = {
    { key = "vermoegen", title = "ao_rep_vermoegen", isTotal = true },
    { key = "geld", title = "ao_rep_geld" },
    { key = "kredit", title = "ao_rep_kredit", isDebt = true },
    { key = "fahrzeuge", title = "ao_rep_fahrzeuge" },
    { key = "gebaeude", title = "ao_rep_gebaeude" },
    { key = "land", title = "ao_rep_land" },
    { key = "landHa", title = "ao_rep_landHa", unit = UNIT_HECTARES },
    { key = "feldHa", title = "ao_rep_feldHa", unit = UNIT_HECTARES },
}

local ASSET_COLUMNS = { "ao_rep_colJetzt", "ao_rep_colVorEinemJahr", "ao_rep_colAenderung" }
local YEAR_COLUMNS = { "ao_rep_colJahr", "ao_rep_colVorjahr", "ao_rep_colAenderung" }

--- Kinds of the booking groups in the report.
local KIND_INCOME = "ein"
local KIND_EXPENSES = "aus"
local KIND_INVESTMENT = "inv"

--- The first two groups are the sales of the harvest and of its products.
local NUM_HARVEST_GROUPS = 2

local function getFinanceMod()
    local environment = ModEnvironment.get(FinanceBridge.MOD_NAME)
    local report = environment ~= nil and environment.AOBericht or nil
    if report ~= nil and report.GRUPPEN ~= nil and report.STAND ~= nil then
        return environment
    end
    return nil
end

function FinanceBridge.isAvailable()
    return getFinanceMod() ~= nil
end

--- Asks the other mod for new numbers, on a client they arrive later.
function FinanceBridge.request()
    local mod = getFinanceMod()
    if mod ~= nil and mod.AOBericht.anfordern ~= nil then
        mod.AOBericht.anfordern()
    end
end

--- Returns the last report. A new one is a new table.
function FinanceBridge.getReport()
    local mod = getFinanceMod()
    return mod ~= nil and mod.AOBericht.paket or nil
end

local function getText(mod, key)
    if mod.AOSettingsPage ~= nil and mod.AOSettingsPage.getText ~= nil then
        return mod.AOSettingsPage.getText(key)
    end
    return key
end

local function formatMoney(mod, value)
    if mod.AgrarOekonomie ~= nil and mod.AgrarOekonomie.formatGeld ~= nil then
        return mod.AgrarOekonomie.formatGeld(value)
    end
    return string.format("%d", math.floor(value + 0.5))
end

local function formatValue(mod, value, unit)
    if unit == UNIT_HECTARES then
        return string.format("%.1f ha", value)
    end
    return formatMoney(mod, value)
end

--- Returns the text and color of the change since the previous year.
local function getChange(mod, item)
    if not item.hasPrevious then
        return "-", COLOR.grey
    end

    local difference = item.value - item.previous
    if item.unit == UNIT_HECTARES then
        if math.abs(difference) < 0.05 then
            return "0.0 ha", COLOR.grey
        end
        return string.format("%+.1f ha", difference), COLOR.normal
    elseif math.abs(difference) < 1 then
        return "0 %", COLOR.grey
    end

    local isBetter = (difference > 0) ~= (item.isDebt == true)
    local color = isBetter and COLOR.good or COLOR.bad
    if math.abs(item.previous) < 1 then
        return getText(mod, "ao_rep_neu"), color
    elseif (item.value > 0) ~= (item.previous > 0) then
        return (difference > 0 and "+" or "") .. formatMoney(mod, difference), color
    end
    local percent = (math.abs(item.value) - math.abs(item.previous)) / math.abs(item.previous) * 100
    return string.format("%+.0f %%", percent), color
end

local function createRow(title, titleColor, value, previous, change, changeColor)
    return { cells = {
        { t = title, col = titleColor },
        { t = value, col = COLOR.normal },
        { t = previous, col = COLOR.grey },
        { t = change, col = changeColor or COLOR.grey },
        { t = "" }, { t = "" },
    } }
end

--- @param item table title, value, previous, hasPrevious, unit, isDebt and isTotal
local function addItem(rows, mod, item)
    local changeText, changeColor = getChange(mod, item)
    table.insert(rows, createRow(item.title, item.isTotal and COLOR.total or COLOR.normal,
        formatValue(mod, item.value, item.unit), item.hasPrevious and formatValue(mod, item.previous, item.unit) or "-",
        changeText, changeColor))
end

local function addHeader(rows, mod, section, columns)
    table.insert(rows, { section = section })
    table.insert(rows, { head = { "", getText(mod, columns[1]), getText(mod, columns[2]), getText(mod, columns[3]), "", "" } })
end

--- Inserts the first and the last month if the text has places for them.
local function getPeriodTitle(mod, key)
    local report = mod.AOBericht
    local template = getText(mod, key)
    local firstMonth, lastMonth = report.paket.von, report.paket.bis
    if report.monatsName ~= nil then
        firstMonth, lastMonth = report.monatsName(firstMonth), report.monatsName(lastMonth)
    end

    local _, numTexts = string.gsub(template, "%%s", "")
    local _, numPlaceholders = string.gsub((string.gsub(template, "%%%%", "")), "%%", "")
    if numTexts == 2 and numPlaceholders == 2 then
        return string.format(template, tostring(firstMonth), tostring(lastMonth))
    end
    return template
end

local function getAssetIndex(report, key)
    for i, assetKey in ipairs(report.STAND) do
        if assetKey == key then
            return i
        end
    end
    return nil
end

local function addAssets(rows, mod)
    local report = mod.AOBericht
    local data = report.paket
    addHeader(rows, mod, getText(mod, data.standVergleich and "ao_rep_secStand" or "ao_rep_secStandOhne"), ASSET_COLUMNS)
    for _, asset in ipairs(ASSETS) do
        local index = getAssetIndex(report, asset.key)
        if index ~= nil then
            addItem(rows, mod, {
                title = getText(mod, asset.title),
                value = data.stand[index] or 0,
                previous = data.standVorjahr[index] or 0,
                hasPrevious = data.standVergleich,
                unit = asset.unit,
                isDebt = asset.isDebt,
                isTotal = asset.isTotal,
            })
        end
    end
end

--- Returns the values of a booking group for this and the previous year.
local function getGroupValues(data, index)
    local group = data.gruppen[index]
    if group == nil then
        return 0, 0
    end
    return group.jetzt or 0, group.vorjahr or 0
end

local function addGroups(rows, mod, kind)
    local data = mod.AOBericht.paket
    for i, group in ipairs(mod.AOBericht.GRUPPEN) do
        local value, previous = getGroupValues(data, i)
        if group.art == kind and (math.abs(value) >= 0.5 or (data.vergleich and math.abs(previous) >= 0.5)) then
            addItem(rows, mod, { title = "  " .. getText(mod, group.label), value = value, previous = previous,
                hasPrevious = data.vergleich })
        end
    end
end

--- Adds the sum of all groups whose kind is in the set.
local function addSum(rows, mod, kinds, title, isTotal)
    local data = mod.AOBericht.paket
    local sum, previousSum = 0, 0
    for i, group in ipairs(mod.AOBericht.GRUPPEN) do
        if kinds[group.art] then
            local value, previous = getGroupValues(data, i)
            sum, previousSum = sum + value, previousSum + previous
        end
    end
    addItem(rows, mod, { title = getText(mod, title), value = sum, previous = previousSum,
        hasPrevious = data.vergleich, isTotal = isTotal })
end

local function addHarvestPerHectare(rows, mod)
    local data = mod.AOBericht.paket
    local index = getAssetIndex(mod.AOBericht, "feldHa")
    if index == nil then
        return
    end

    local sales, previousSales = 0, 0
    for i = 1, NUM_HARVEST_GROUPS do
        local value, previous = getGroupValues(data, i)
        sales, previousSales = sales + value, previousSales + previous
    end
    local hectares, previousHectares = data.stand[index] or 0, data.standVorjahr[index] or 0
    addItem(rows, mod, {
        title = getText(mod, "ao_rep_proHa"),
        value = hectares > 0 and sales / hectares or 0,
        previous = previousHectares > 0 and previousSales / previousHectares or 0,
        hasPrevious = data.vergleich and data.standVergleich and previousHectares > 0,
    })
end

function FinanceBridge.getRows()
    local mod = getFinanceMod()
    if mod == nil then
        return { createRow(OverviewFormat.getText("fa_fin_none", "Farm Economy is not installed."), COLOR.grey, "", "", "") }
    elseif mod.AOBericht.paket == nil then
        return { { section = getText(mod, "ao_rep_secLaden") } }
    end

    local rows = {}
    addAssets(rows, mod)
    addHeader(rows, mod, getPeriodTitle(mod, "ao_rep_secEinnahmen"), YEAR_COLUMNS)
    addGroups(rows, mod, KIND_INCOME)
    addSum(rows, mod, { [KIND_INCOME] = true }, "ao_rep_summeEin", true)
    addHeader(rows, mod, getPeriodTitle(mod, "ao_rep_secAusgaben"), YEAR_COLUMNS)
    addGroups(rows, mod, KIND_EXPENSES)
    addSum(rows, mod, { [KIND_EXPENSES] = true }, "ao_rep_summeAus", true)
    addHeader(rows, mod, getPeriodTitle(mod, "ao_rep_secErgebnis"), YEAR_COLUMNS)
    addSum(rows, mod, { [KIND_INCOME] = true, [KIND_EXPENSES] = true }, "ao_rep_ergebnis", true)
    addGroups(rows, mod, KIND_INVESTMENT)
    addSum(rows, mod, { [KIND_INVESTMENT] = true }, "ao_rep_investSumme", false)
    addHarvestPerHectare(rows, mod)
    return rows
end

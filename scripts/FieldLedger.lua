-- Harvest, seeds and sprayed products of each field and year, shown by the command faKonto.
-- Amounts are stored in liters and valued with the current base prices.

FieldLedger = {}

FieldLedger.MAX_YEARS = 10

--- Accounts by year and farmland id.
FieldLedger.accounts = {}

--- Difference between the numbering of the ledger and the year of the game.
FieldLedger.yearOffset = nil

--- Up to version 1.3.1 the year was calculated from the number of days, which jumps as soon as the
--- days per month are changed. Old years keep their number, new ones follow the year of the game.
local function getInitialYearOffset()
    local environment = g_currentMission.environment
    local daysPerYear = math.max(environment.daysPerPeriod or 1, 1) * 12
    local year = math.floor(((environment.currentMonotonicDay or 1) - 1) / daysPerYear) + 1
    for savedYear in pairs(FieldLedger.accounts) do
        year = math.max(year, savedYear)
    end
    return year - environment.currentYear
end

function FieldLedger.getCurrentYear()
    if FieldLedger.yearOffset == nil then
        FieldLedger.yearOffset = getInitialYearOffset()
    end
    return g_currentMission.environment.currentYear + FieldLedger.yearOffset
end

function FieldLedger.getAccount(farmlandId, year)
    local accounts = FieldLedger.accounts[year]
    if accounts == nil then
        accounts = {}
        FieldLedger.accounts[year] = accounts
    end

    local account = accounts[farmlandId]
    if account == nil then
        account = { harvest = {}, seeds = {}, spray = {}, harvestedHa = 0, sownHa = 0 }
        accounts[farmlandId] = account
    end
    return account
end

local function getFillTypeName(fillTypeIndex)
    local fillType = fillTypeIndex ~= nil and g_fillTypeManager:getFillTypeByIndex(fillTypeIndex) or nil
    return fillType ~= nil and string.upper(fillType.name) or nil
end

local function getFruitTypeName(fruitTypeIndex)
    local fruitType = g_fruitTypeManager:getFruitTypeByIndex(fruitTypeIndex)
    return fruitType ~= nil and string.upper(fruitType.name) or nil
end

local function getHectares(area)
    return MathUtil.areaToHa(area, g_currentMission:getFruitPixelsToSqm())
end

--- Work on land without an owner is contract work and does not belong to any farm.
local function getIsOwned(farmlandId)
    local farmId = g_farmlandManager:getFarmlandOwner(farmlandId)
    return farmId ~= nil and farmId ~= FarmManager.SPECTATOR_FARM_ID
end

local function addLiters(list, name, liters)
    list[name] = (list[name] or 0) + liters
end

function FieldLedger.addHarvest(farmlandId, fruitTypeIndex, fillTypeIndex, liters, area)
    local name = getFillTypeName(fillTypeIndex) or getFruitTypeName(fruitTypeIndex)
    if name == nil or not getIsOwned(farmlandId) then
        return
    end

    local account = FieldLedger.getAccount(farmlandId, FieldLedger.getCurrentYear())
    account.harvestedHa = account.harvestedHa + getHectares(area)
    if liters ~= nil and liters > 0 then
        addLiters(account.harvest, name, liters)
    end
end

function FieldLedger.addSeeds(farmlandId, fruitTypeIndex, area, usageScale, fillTypeIndex)
    local fruitType = g_fruitTypeManager:getFruitTypeByIndex(fruitTypeIndex)
    if fruitType == nil or (fruitType.seedUsagePerSqm or 0) <= 0 or not getIsOwned(farmlandId) then
        return
    end

    local hectares = getHectares(area)
    local account = FieldLedger.getAccount(farmlandId, FieldLedger.getCurrentYear())
    local name = getFillTypeName(fillTypeIndex) or string.upper(fruitType.name)
    addLiters(account.seeds, name, fruitType.seedUsagePerSqm * hectares * 10000 * usageScale)
    account.sownHa = account.sownHa + hectares
end

function FieldLedger.addSpray(farmlandId, fillTypeIndex, liters)
    local name = getFillTypeName(fillTypeIndex)
    if name ~= nil and getIsOwned(farmlandId) then
        addLiters(FieldLedger.getAccount(farmlandId, FieldLedger.getCurrentYear()).spray, name, liters)
    end
end

local function getPricePerLiter(name)
    local fillType = g_fillTypeManager:getFillTypeByName(name)
    return fillType ~= nil and fillType.pricePerLiter or 0
end

local function getValue(list)
    local value = 0
    for name, liters in pairs(list) do
        value = value + liters * getPricePerLiter(name)
    end
    return value
end

--- Returns revenue, costs and margin per hectare of one field, or nil without entries.
function FieldLedger.getResult(farmlandId, year)
    local account = FieldLedger.accounts[year] ~= nil and FieldLedger.accounts[year][farmlandId] or nil
    if account == nil then
        return nil
    end

    local result = {
        farmlandId = farmlandId,
        hectares = math.max(account.harvestedHa, account.sownHa),
        revenue = getValue(account.harvest),
        seedCosts = getValue(account.seeds),
        sprayCosts = getValue(account.spray),
        harvest = account.harvest,
    }
    result.margin = result.revenue - result.seedCosts - result.sprayCosts
    result.marginPerHa = result.hectares > 0.01 and result.margin / result.hectares or result.margin
    return result
end

local function writeLiters(xml, base, list)
    local names = {}
    for name, liters in pairs(list) do
        if liters > 0 then
            table.insert(names, name)
        end
    end
    table.sort(names)

    for i, name in ipairs(names) do
        local path = string.format("%s.posten(%d)", base, i - 1)
        setXMLString(xml, path .. "#name", name)
        setXMLFloat(xml, path .. "#liter", list[name])
    end
end

local function readLiters(xml, base)
    local list, index = {}, 0
    while true do
        local path = string.format("%s.posten(%d)", base, index)
        local name = getXMLString(xml, path .. "#name")
        if name == nil then
            return list
        end
        list[name] = getXMLFloat(xml, path .. "#liter") or 0
        index = index + 1
    end
end

local function getSortedKeys(list, isDescending)
    local keys = {}
    for key in pairs(list) do
        table.insert(keys, key)
    end
    table.sort(keys, function(a, b)
        if isDescending then
            return a > b
        end
        return a < b
    end)
    return keys
end

function FieldLedger.writeToXML(xml, base)
    FieldLedger.getCurrentYear()
    setXMLInt(xml, base .. "#yearOffset", FieldLedger.yearOffset)

    for i, year in ipairs(getSortedKeys(FieldLedger.accounts, true)) do
        if i > FieldLedger.MAX_YEARS then
            break
        end

        local yearPath = string.format("%s.jahr(%d)", base, i - 1)
        setXMLInt(xml, yearPath .. "#nr", year)
        for j, farmlandId in ipairs(getSortedKeys(FieldLedger.accounts[year])) do
            local account = FieldLedger.accounts[year][farmlandId]
            local path = string.format("%s.feld(%d)", yearPath, j - 1)
            setXMLInt(xml, path .. "#id", farmlandId)
            setXMLFloat(xml, path .. "#haGeerntet", account.harvestedHa)
            setXMLFloat(xml, path .. "#haGesaet", account.sownHa)
            writeLiters(xml, path .. ".ernte", account.harvest)
            writeLiters(xml, path .. ".saat", account.seeds)
            writeLiters(xml, path .. ".spray", account.spray)
        end
    end
end

function FieldLedger.readFromXML(xml, base)
    FieldLedger.accounts = {}
    FieldLedger.yearOffset = getXMLInt(xml, base .. "#yearOffset")

    local yearIndex = 0
    while true do
        local yearPath = string.format("%s.jahr(%d)", base, yearIndex)
        local year = getXMLInt(xml, yearPath .. "#nr")
        if year == nil then
            return
        end

        local fieldIndex = 0
        while true do
            local path = string.format("%s.feld(%d)", yearPath, fieldIndex)
            local farmlandId = getXMLInt(xml, path .. "#id")
            if farmlandId == nil then
                break
            end

            local account = FieldLedger.getAccount(farmlandId, year)
            account.harvestedHa = getXMLFloat(xml, path .. "#haGeerntet") or 0
            account.sownHa = getXMLFloat(xml, path .. "#haGesaet") or 0
            account.harvest = readLiters(xml, path .. ".ernte")
            account.seeds = readLiters(xml, path .. ".saat")
            account.spray = readLiters(xml, path .. ".spray")
            fieldIndex = fieldIndex + 1
        end
        yearIndex = yearIndex + 1
    end
end

--- Console command: lists the fields of the own farm, best margin per hectare first.
function FieldLedger:consoleCommandPrint(yearText)
    if g_server == nil then
        return "The ledger is kept on the server."
    end

    local year = tonumber(yearText) or FieldLedger.getCurrentYear()
    local farmId = FieldAnalyzer.getLocalFarmId()
    local results = {}
    for farmlandId in pairs(FieldLedger.accounts[year] or {}) do
        if farmId == nil or g_farmlandManager:getFarmlandOwner(farmlandId) == farmId then
            table.insert(results, FieldLedger.getResult(farmlandId, year))
        end
    end
    table.sort(results, function(a, b) return a.marginPerHa > b.marginPerHa end)

    print(string.format("Field ledger, year %d", year))
    print(string.format("  %-6s %7s %11s %11s %11s %11s", "field", "ha", "revenue", "seeds", "spray", "margin/ha"))
    for _, result in ipairs(results) do
        print(string.format("  %-6d %7.1f %11.0f %11.0f %11.0f %11.0f", result.farmlandId, result.hectares,
            result.revenue, result.seedCosts, result.sprayCosts, result.marginPerHa))
        for _, name in ipairs(getSortedKeys(result.harvest)) do
            print(string.format("         %-16s %10.0f l", name, result.harvest[name]))
        end
    end
    return string.format("%d fields", #results)
end

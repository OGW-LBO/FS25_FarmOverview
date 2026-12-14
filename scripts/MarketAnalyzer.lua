-- Compares the prices of the selling stations with the base price of the stored products.

MarketAnalyzer = {}

--- Smaller stocks are not worth a trip.
MarketAnalyzer.MIN_LITERS = 1000

--- Prices outside of this range come from stations with special rules and are ignored.
MarketAnalyzer.MIN_RATIO = 0.2
MarketAnalyzer.MAX_RATIO = 3

local function getSellingStations()
    local stations, isListed = {}, {}
    local function add(station, placeable)
        if station ~= nil and not isListed[station] and station.getEffectiveFillTypePrice ~= nil then
            isListed[station] = true
            table.insert(stations, { station = station, placeable = placeable })
        end
    end

    for _, placeable in pairs(g_currentMission.placeableSystem.placeables) do
        local spec = placeable.spec_sellingStation
        if spec ~= nil then
            add(spec.sellingStation, placeable)
        end
    end
    local storageSystem = g_currentMission.storageSystem
    for _, station in pairs(storageSystem:getUnloadingStations() or {}) do
        add(station, station.owningPlaceable)
    end
    return stations
end

local function getStationName(station, placeable)
    if type(station.stationName) == "string" then
        return station.stationName
    elseif station.getName ~= nil then
        return station:getName()
    end
    return placeable ~= nil and placeable:getName() or nil
end

local function getIsAccepted(station, fillTypeIndex)
    if station.acceptedFillTypes ~= nil and station.acceptedFillTypes[fillTypeIndex] == true then
        return true
    elseif station.getIsFillTypeSupported ~= nil and station:getIsFillTypeSupported(fillTypeIndex) then
        return true
    end
    return station.fillTypePrices ~= nil and station.fillTypePrices[fillTypeIndex] ~= nil
end

local function getBestPrice(stations, fillTypeIndex)
    local bestPrice, bestName = 0, nil
    for _, entry in ipairs(stations) do
        if getIsAccepted(entry.station, fillTypeIndex) then
            local price = entry.station:getEffectiveFillTypePrice(fillTypeIndex) or 0
            if price > bestPrice then
                bestPrice = price
                bestName = getStationName(entry.station, entry.placeable)
            end
        end
    end
    return bestPrice, bestName
end

--- Returns the best station for each larger stock, highest price compared to the base price first.
function MarketAnalyzer.getTips(storage)
    local tips = {}
    local stations = getSellingStations()
    for name, liters in pairs(storage) do
        local fillType = liters >= MarketAnalyzer.MIN_LITERS and g_fillTypeManager:getFillTypeByName(name) or nil
        local basePrice = fillType ~= nil and fillType.pricePerLiter or 0
        if basePrice > 0 then
            local price, stationName = getBestPrice(stations, fillType.index)
            local ratio = price / basePrice
            if ratio >= MarketAnalyzer.MIN_RATIO and ratio <= MarketAnalyzer.MAX_RATIO then
                table.insert(tips, { name = name, liters = liters, ratio = ratio, stationName = stationName })
            end
        end
    end
    table.sort(tips, function(a, b)
        if a.ratio ~= b.ratio then
            return a.ratio > b.ratio
        end
        return a.name < b.name
    end)
    return tips
end

--- Console command: lists the best prices for the stocks of the own farm.
function MarketAnalyzer:consoleCommandPrint()
    local result = FarmCalculation.getLocalResult()
    if result == nil then
        return "You do not belong to a farm."
    end
    for _, tip in ipairs(result.marketTips) do
        print(string.format("  %-24s %10.0f l  %3.0f%% of the base price at %s", tip.name, tip.liters,
            tip.ratio * 100, tostring(tip.stationName)))
    end
    return string.format("%d products", #result.marketTips)
end

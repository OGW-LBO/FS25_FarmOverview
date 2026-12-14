-- Console commands that show what the mod has read from the game.

OverviewConsole = {}

--- Name, usage, function and table of each command.
local function getCommands()
    return {
        { "faDump", "Prints a summary of the own farm", "consoleCommandSummary", OverviewConsole },
        { "faLager", "Prints the stocks by storage", "consoleCommandPrint", StorageAnalyzer },
        { "faMarkt", "Prints the prices of the selling stations", "consoleCommandPrint", MarketAnalyzer },
        { "faPF", "Prints the values of Precision Farming at the own position", "consoleCommandPrecisionFarming",
            OverviewConsole },
        { "faCrops", "Prints the crops of the map", "consoleCommandCrops", OverviewConsole },
        { "faTiere", "Prints the barns of the own farm", "consoleCommandPrint", AnimalAnalyzer },
        { "faPreise", "Prints the best sale age of the animals", "consoleCommandPrint", AnimalBreeds },
        { "faAufgaben", "Prints the task list", "consoleCommandTasks", OverviewConsole },
        { "faKonto", "Prints the field ledger: faKonto [year]", "consoleCommandPrint", FieldLedger },
        { "faFeld", "Prints the data of a field: faFeld fieldId", "consoleCommandField", OverviewConsole },
        { "faNeuEmpfehlen", "Discards the held recommendations: faNeuEmpfehlen [fieldId]", "consoleCommandReset",
            OverviewConsole },
        { "faVerworfen", "Prints the dropped recommendations", "consoleCommandDiscarded", OverviewConsole },
        { "faReiter", "Prints the pages of the menu", "consoleCommandPrint", OverviewMenu },
    }
end

function OverviewConsole.load()
    for _, command in ipairs(getCommands()) do
        addConsoleCommand(command[1], command[2], command[3], command[4])
    end
end

function OverviewConsole.delete()
    for _, command in ipairs(getCommands()) do
        removeConsoleCommand(command[1])
    end
end

function OverviewConsole:consoleCommandSummary()
    local result = FarmCalculation.getLocalResult()
    if result == nil then
        return "You do not belong to a farm."
    end

    print(string.format("Farm %d, %d products in the storages", result.farmId, table.size(result.storage)))
    for _, entry in ipairs(result.fields) do
        local fieldInfo, top = entry.fieldInfo, entry.recommendations[1]
        print(string.format("  field %s: %.2f ha, crop %s, previous crop %s, next crop %s", tostring(fieldInfo.fieldId),
            fieldInfo.area / 10000, tostring(fieldInfo.currentFruit), tostring(fieldInfo.prevFruit),
            top ~= nil and top.crop or "-"))
    end
    for _, production in ipairs(result.productions) do
        print(string.format("  production %s: %d recipes", tostring(production.name), #production.recipes))
    end
    return string.format("%d fields, %d barns, %d tasks", #result.fields, #result.needs.husbandries, #result.tasks)
end

local function getLocalPosition()
    if g_localPlayer == nil then
        return nil
    end
    local vehicle = g_localPlayer:getCurrentVehicle()
    if vehicle ~= nil then
        local x, _, z = getWorldTranslation(vehicle.rootNode)
        return x, z
    end
    local x, _, z = g_localPlayer:getPosition()
    return x, z
end

function OverviewConsole:consoleCommandPrecisionFarming()
    local precisionFarming = FieldSampler.getPrecisionFarming()
    local x, z = getLocalPosition()
    if precisionFarming == nil then
        return "Precision Farming is not active."
    elseif x == nil then
        return "There is no local player."
    end

    local phLevel = FieldSampler.getMapValue(precisionFarming.pHMap, x, z)
    local nitrogenLevel = FieldSampler.getMapValue(precisionFarming.nitrogenMap, x, z)
    return string.format("pH level %s, nitrogen level %s (%s kg/ha)", tostring(phLevel), tostring(nitrogenLevel),
        tostring(nitrogenLevel ~= nil and FieldSampler.getNitrogenKg(nitrogenLevel) or nil))
end

function OverviewConsole:consoleCommandCrops()
    for _, crop in ipairs(MapCrops.names) do
        local info = MapCrops.infos[crop]
        print(string.format("  %-20s %7s l/ha  family %-12s %s%s%s%s", crop, tostring(info.yield or "-"), info.family,
            table.concat(CropRotationData.FRUIT_PRODUCTS[crop] or {}, "+"),
            info.isCoverCrop and "  cover crop" or "", info.isPerennial and "  perennial" or "",
            MapCrops.getIsEnabled(crop) and "" or "  disabled"))
    end
    return string.format("%d crops", #MapCrops.names)
end

function OverviewConsole:consoleCommandTasks()
    for _, task in ipairs(TaskAnalyzer.build()) do
        print(string.format("  %d %-10s %s | %s | %s | %s", task.prio, task.cat, task.text, task.value or "",
            task.detail or "", task.key))
    end
    return string.format("%d tasks", #TaskAnalyzer.tasks)
end

function OverviewConsole:consoleCommandField(fieldIdText)
    local fieldId = tonumber(fieldIdText)
    local result = FarmCalculation.getLocalResult()
    for _, entry in ipairs(result ~= nil and result.fields or {}) do
        local fieldInfo = entry.fieldInfo
        if fieldInfo.fieldId == fieldId then
            print(string.format("Field %d: %.2f ha, crop %s, previous crop %s", fieldId, fieldInfo.area / 10000,
                tostring(fieldInfo.currentFruit), tostring(fieldInfo.prevFruit)))
            for rank, recommendation in ipairs(entry.recommendations) do
                print(string.format("  %2d. %-16s score %.3f  bonus %+d%%  %s", rank, recommendation.crop,
                    recommendation.score, recommendation.bonus, recommendation.nextPeriod ~= nil
                    and SowingCalendar.getHint(recommendation.nextPeriod) or ""))
            end
            for i, sample in ipairs(FieldSampler.getSamples(fieldInfo.field)) do
                print(string.format("  point %d: ground %s, fruit %s, growth %s, weeds %s, spray %s, lime %s, plow %s", i,
                    tostring(sample.ground), tostring(sample.fruit), tostring(sample.growth),
                    tostring(sample.weed), tostring(sample.spray), tostring(sample.lime),
                    tostring(sample.plow)))
            end
            return "Done."
        end
    end
    return "The field does not belong to your farm. Usage: faFeld fieldId"
end

function OverviewConsole:consoleCommandReset(fieldIdText)
    if g_server == nil then
        return "The recommendations are held on the server."
    end
    CropPlan.reset(tonumber(fieldIdText))
    FarmCalculation.requestAll()
    return "The recommendations are calculated again."
end

function OverviewConsole:consoleCommandDiscarded()
    if g_server == nil then
        return "The list is kept on the server."
    end
    for _, text in ipairs(CropPlan.discarded) do
        print("  " .. text)
    end
    return string.format("%d dropped recommendations", #CropPlan.discarded)
end

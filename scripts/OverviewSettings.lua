-- Saves plans, soil data, tasks and settings with the game.

OverviewSettings = {}

OverviewSettings.ROOT = "fruchtfolgeAdvisor"
OverviewSettings.MAX_SEASONS = 6

--- Not used any more, but kept for older versions that read the savegame.
OverviewSettings.lowStockThreshold = 0.2

local function getPath()
    local directory = g_currentMission.missionInfo.savegameDirectory
    return directory ~= nil and directory .. "/fruchtfolgeAdvisor.xml" or nil
end

--- The savegame can be one of an older version, so every value may be missing.
function OverviewSettings.load()
    local path = getPath()
    if g_server == nil or path == nil or not fileExists(path) then
        return
    end

    local xml = loadXMLFile("faXML", path)
    if xml == nil or xml == 0 then
        return
    end
    local root = OverviewSettings.ROOT

    local lowStock = getXMLFloat(xml, root .. ".lowStockThreshold")
    if lowStock ~= nil and lowStock > 0 then
        OverviewSettings.lowStockThreshold = lowStock
    end
    local numSeasons = getXMLInt(xml, root .. ".seasonsAhead")
    if numSeasons ~= nil and numSeasons >= 1 and numSeasons <= OverviewSettings.MAX_SEASONS then
        ForesightPlanner.SEASONS_AHEAD = numSeasons
    end

    FruitMemory.deserialize(getXMLString(xml, root .. ".fruitMemory"), getXMLString(xml, root .. ".fruitMemory#keys"))
    if hasXMLProperty(xml, root .. ".disabledCrops") then
        MapCrops.deserializeDisabled(getXMLString(xml, root .. ".disabledCrops"))
    end
    CropPlan.deserialize(getXMLString(xml, root .. ".plan") or "")
    SoilStorage.readFromXML(xml, root .. ".bodengesundheit")
    TaskState.readFromXML(xml, root .. ".aufgaben")
    FieldLedger.readFromXML(xml, root .. ".feldkonto")
    delete(xml)
end

function OverviewSettings.save()
    local path = getPath()
    if g_server == nil or path == nil then
        return
    end

    local root = OverviewSettings.ROOT
    local xml = createXMLFile("faXML", path, root)
    if xml == nil or xml == 0 then
        Logging.error("[FarmOverview] Could not save '%s'", path)
        return
    end
    setXMLFloat(xml, root .. ".lowStockThreshold", OverviewSettings.lowStockThreshold)
    setXMLInt(xml, root .. ".seasonsAhead", ForesightPlanner.SEASONS_AHEAD)
    setXMLString(xml, root .. ".fruitMemory", FruitMemory.serialize())
    setXMLString(xml, root .. ".fruitMemory#keys", "fieldId")
    setXMLString(xml, root .. ".disabledCrops", MapCrops.serializeDisabled())
    setXMLString(xml, root .. ".plan", CropPlan.serialize(true))
    SoilStorage.writeToXML(xml, root .. ".bodengesundheit")
    TaskState.writeToXML(xml, root .. ".aufgaben")
    FieldLedger.writeToXML(xml, root .. ".feldkonto")
    saveXMLFile(xml)
    delete(xml)
end

-- Starts and updates the parts of the overview. Other mods read the rows of the sections with
-- FruchtfolgeAdvisor.getSectionRows, so the name of this table and of the function must not change.

FruchtfolgeAdvisor = {}

FruchtfolgeAdvisor.SECTION_FIELDS = 1
FruchtfolgeAdvisor.SECTION_STORAGE = 2
FruchtfolgeAdvisor.SECTION_ANIMALS = 3
FruchtfolgeAdvisor.SECTION_PRODUCTION = 4
FruchtfolgeAdvisor.SECTION_TASKS = 5
FruchtfolgeAdvisor.SECTION_CROPS = 6
FruchtfolgeAdvisor.SECTION_SETTINGS = 7
FruchtfolgeAdvisor.SECTION_FINANCE = 8

local RESULT_ROWS = {
    [FruchtfolgeAdvisor.SECTION_FIELDS] = FieldRows.getRows,
    [FruchtfolgeAdvisor.SECTION_STORAGE] = StorageRows.getRows,
    [FruchtfolgeAdvisor.SECTION_ANIMALS] = AnimalRows.getRows,
    [FruchtfolgeAdvisor.SECTION_PRODUCTION] = ProductionRows.getRows,
}

local function createRows(section)
    if RESULT_ROWS[section] ~= nil then
        local result = FarmCalculation.getLocalResult()
        return result ~= nil and RESULT_ROWS[section](result) or {}
    elseif section == FruchtfolgeAdvisor.SECTION_TASKS then
        TaskAnalyzer.build()
        return TaskRows.getRows()
    elseif section == FruchtfolgeAdvisor.SECTION_CROPS then
        return CropRows.getRows()
    elseif section == FruchtfolgeAdvisor.SECTION_FINANCE then
        FinanceBridge.request()
        return FinanceBridge.getRows()
    end
    return {}
end

--- Returns the rows of a section for the farm of the local player, or nil if there are none.
--- A row is { head }, { section, col } or { cells } with the text t and the color col of each column.
function FruchtfolgeAdvisor.getSectionRows(section)
    local rows = createRows(section)
    return #rows > 0 and rows or nil
end

function FruchtfolgeAdvisor:loadMap()
    MapCrops.load()
    OverviewSettings.load()
    FarmSync.load()
    SoilSettings.addListener(FarmCalculation.requestAll)
    OverviewConsole.load()
    OverviewMenu.load()
    FSCareerMissionInfo.saveToXMLFile = Utils.appendedFunction(FSCareerMissionInfo.saveToXMLFile, OverviewSettings.save)
end

function FruchtfolgeAdvisor:update(dt)
    OverviewMenu.update()
    FarmSync.update(dt)
    SoilHealth.update(dt)
    FruitMemory.update(dt)
    FarmCalculation.update(dt)
    CropPlan.update(dt)
end

function FruchtfolgeAdvisor:deleteMap()
    OverviewConsole.delete()
    FarmSync.delete()
    FarmCalculation.reset()
    FieldSampler.reset()
    AnimalBreeds.reset()
    FeedAnalyzer.reset()
    SowingCalendar.reset()
end

addModEventListener(FruchtfolgeAdvisor)

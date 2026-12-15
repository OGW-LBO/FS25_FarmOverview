"""Opens the page of the in-game menu with simulated elements for every id of the GUI file.

Usage: py -I tests/test_page.py [path to the mod folder]
"""
import os
import re
import sys
import xml.etree.ElementTree as ET

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness

# Methods the elements have in the game. Everything else is an error.
METHODS = {
    "Text": "setVisible setText setTextColor",
    "Bitmap": "setVisible setImageFilename setImageColor getIsVisibleNonRec",
    "Button": "setVisible setTextColor setSelected",
    "BoxLayout": "setVisible invalidateLayout",
    "SmoothList": "setVisible setDataSource setDelegate reloadData setSelectedIndex",
    "Slider": "setVisible setDataElement",
    "ThreePartBitmap": "setVisible",
    "ScrollingLayout": "setVisible invalidateLayout",
    "BinaryOption": "setVisible setDisabled setIsChecked getIsChecked",
    "MultiTextOption": "setVisible setDisabled setTexts setState",
    "GuiElement": "setVisible",
}

LUA = """
BinaryOptionElement = { NUM_SLIDER_STATES = 8 }
InGameMenuSettingsFrame = { COLOR_ALTERNATING = { [true] = { 0, 0, 0, 0 }, [false] = { 1, 1, 1, 0.07 } } }
function newElement(kind, methods, name)
    local element = { kind = kind, name = name, isVisible = true, elements = {}, absSize = { 0.1, 0.02 } }
    local function recorder(method)
        return function(self, value, ...)
            assert(self == element, "wrong call of " .. method)
            if method == "getIsVisibleNonRec" then return self.isVisible end
            if method == "getIsChecked" then return self.isChecked end
            if method == "setVisible" then assert(type(value) == "boolean") self.isVisible = value end
            if method == "setDisabled" then assert(type(value) == "boolean") self.isDisabled = value end
            if method == "setText" then assert(type(value) == "string") self.text = value end
            if method == "setTexts" then self.texts = {} for i, t in ipairs(value) do self.texts[i] = t end end
            if method == "setState" then assert(self.texts[value] ~= nil, "no text for state " .. tostring(value)) self.state = value end
            if method == "setIsChecked" then assert(type(value) == "boolean") self.isChecked = value end
            if method == "setImageColor" or method == "setTextColor" then assert(select("#", ...) >= 3) end
            if method == "setSelectedIndex" then
                self.selectedIndex = value page:onListSelectionChanged(self, 1, value)
            end
            if method == "reloadData" then
                cells = {}
                for i = 1, page:getNumberOfItemsInSection(self, 1) do
                    local cell = { texts = {} }
                    cell.getAttribute = function(_, column)
                        return setmetatable({ setText = function(_, t) assert(type(t) == "string") cell.texts[column] = t end },
                            { __index = function(_, m) assert(string.find(m, "^setText.*Color$") ~= nil, m) return function() end end })
                    end
                    page:populateCellForItemInSection(self, 1, i, cell)
                    cells[i] = cell.texts
                end
            end
        end
    end
    for method in string.gmatch(methods, "%S+") do element[method] = recorder(method) end
    if kind == "BinaryOption" then
        element.sliderElement = { absSize = { 0.05, 0.02 }, setPosition = function() end }
    end
    return setmetatable(element, { __index = function(_, key)
        if type(key) == "string" and string.find(key, "^[gs]et") ~= nil then error(kind .. " has no " .. key) end
    end })
end
"""

PREPARE = """
FruchtfolgeAdvisor:loadMap() SoilSettings.isReceived = true
page:onGuiSetupFinished() page:onFrameOpen()
function click(match)
    for i, row in ipairs(page.rows) do
        if match(row) then
            page.selectionDelay = 0 g_time = g_time + 1000
            page.faList:setSelectedIndex(i) g_time = g_time + 10
            page.selectionDelay = 0
            for j, other in ipairs(page.rows) do if other == row or match(other) then page:onListClick(page.faList, 1, j) return true end end
        end
    end
    return false
end
"""


def prepare():
    lua = harness.new_game()
    lua.execute(LUA)
    lua.execute("page = FarmOverviewPage.new()")
    root = ET.fromstring(re.sub(r"<\?xml.*?\?>", "", harness.read(os.path.join(harness.ROOT, "gui", "FarmOverviewPage.xml"))))
    new_element = lua.globals().newElement
    page = lua.globals().page
    for node in root.iter():
        if node.get("id"):
            page[node.get("id")] = new_element(node.tag, METHODS[node.tag], node.get("name"))
        for name in ("onClick", "onDoubleClick"):
            if node.get(name):
                assert page[node.get(name)] is not None, "callback %s is missing" % node.get(name)
    layout = page["faSettingsLayout"]
    for i, node in enumerate(next(n for n in root.iter() if n.get("id") == "faSettingsLayout"), 1):
        layout.elements[i] = page[node.get("id")] if node.get("id") else new_element(node.tag, METHODS[node.tag], node.get("name"))
    lua.execute(PREPARE)
    return lua


TESTS = [
    ("the page starts with the tasks", """
        return page.section == 5 and #cells > 5 and cells[1].colA == "TASK" and page.faShortage.isVisible
            and not page.btnTab8.isVisible and not page.faSettingsLayout.isVisible"""),
    ("every section shows its rows", """
        for _, name in ipairs({ "Fields", "Animals", "Production", "Storage", "Tasks" }) do
            page["onClick" .. name](page) if #cells < 2 then return false end
        end
        return true"""),
    ("a click opens and closes a field", """
        page:onClickFields() local numRows = #page.rows
        page.selectionDelay = 0 page.faList:setSelectedIndex(3)
        local opened = page.expandedFieldId == 2 and #page.rows > numRows
        page.selectionDelay = 0 page:onListClick(page.faList, 1, 3)
        return opened and page.expandedFieldId == nil and #page.rows == numRows"""),
    ("a click on a crop plans it and a second one removes it", """
        page:onClickFields() page:setExpandedField(2)
        local function clickPlan(crop)
            for i, row in ipairs(page.rows) do
                if row.planField == 2 and row.planCrop == crop then
                    page.selectionDelay = 0 g_time = g_time + 1000 page:onListClick(page.faList, 1, i) return true
                end
            end
        end
        local planned = clickPlan("MAIZE") and CropPlan.getIsManual(2) and CropPlan.entries[2].crop == "MAIZE"
        return planned and clickPlan("") and not CropPlan.getIsManual(2) and page.expandedFieldId == 2"""),
    ("crops outside of their season carry a hint", """
        page:onClickFields() page:setExpandedField(2)
        for _, texts in ipairs(cells) do if string.find(texts.colA, "sowable from September", 1, true) then return true end end
        return false"""),
    ("a click takes a task over, a double click does not count twice", """
        local index
        for i, row in ipairs(page.rows) do if row.taskKey ~= nil then index = i break end end
        local key = page.rows[index].taskKey
        g_time = 5000 page:onListClick(page.faList, 1, index) page:onListDoubleClick(page.faList, 1, index)
        return TaskState.getEffective(key) == "taken" """),
    ("a click opens the steps of a field", """
        local numRows = #page.rows
        for i, row in ipairs(page.rows) do
            if row.feldBlock ~= nil then g_time = 5000 page:onListClick(page.faList, 1, i) break end
        end
        return #page.rows > numRows"""),
    ("the list is only rebuilt when something has changed", """
        local rows = page.rows FarmCalculation.calculate(1) local same = page.rows == rows
        local key for _, row in ipairs(rows) do key = key or row.taskKey end
        TaskState.apply(key, 1, "Anna", 42) TaskState.notifyChanged()
        return same and page.rows ~= rows"""),
    ("a closed page does nothing", """
        page:onFrameClose() local rows = page.rows
        fields[1].state = { ground = 2 } FarmCalculation.calculate(1) return page.rows == rows"""),
    ("a barn is opened with the permission only", """
        local shown = 0 AnimalScreen = { show = function() shown = shown + 1 end }
        g_gui = { changeScreen = function() end } local allowed = false
        g_currentMission.getHasPlayerPermission = function(_, name) return allowed and name == "tradeAnimals" end
        page:onClickAnimals()
        for i, row in ipairs(page.rows) do if row.stall ~= nil then
            g_time = g_time + 1000 page:onListClick(page.faList, 1, i) allowed = true
            g_time = g_time + 1000 page:onListClick(page.faList, 1, i) break
        end end
        return shown == 1"""),
    ("the settings show the current values", """
        page:onClickSettings()
        return page.optPreset.state == 2 and page.optStartHealth.texts[page.optStartHealth.state] == "80 %"
            and page.optYieldMin.texts[page.optYieldMin.state] == "0.80" and page.chkEnabled.isChecked
            and page.cropRow7.isVisible and not page.cropRow8.isVisible and not page.faList.isVisible
            and not page.faAdminHinweis.isVisible"""),
    ("a number ends the preset and a preset sets the numbers", """
        page:onClickSettings() page:onClickOption(1, page.optYieldMin)
        local custom = SoilSettings.values.preset == "custom" and SoilSettings.values.yieldMin == 0 and page.optPreset.state == 4
        page:onClickOption(1, page.optPreset)
        return custom and SoilSettings.values.yieldMin == 0.9 and page.optYieldMin.texts[page.optYieldMin.state] == "0.90"
            and #broadcasts == 2"""),
    ("switches change settings and crops", """
        page:onClickSettings() page.chkTaskLime.isChecked = false page:onClickSwitch(1, page.chkTaskLime)
        page.cropOpt1.isChecked = false page:onClickSwitch(1, page.cropOpt1)
        return SoilSettings.values.taskLime == false and MapCrops.serializeDisabled() == "BARLEY" """),
    ("without admin rights nothing can be changed", """
        g_server = nil g_currentMission.isMasterUser = false page:onClickSettings()
        page.chkTaskLime.isChecked = false page:onClickSwitch(1, page.chkTaskLime)
        return page.faAdminHinweis.isVisible and page.chkTaskLime.isDisabled and page.cropOpt1.isDisabled
            and page.optPreset.isDisabled and SoilSettings.values.taskLime and #toServer.sent == 0"""),
    ("finances appear with Farm Economy", """
        FS25_FarmEconomy = { AOBericht = { STAND = { "geld", "feldHa" }, anfordern = function() end,
            GRUPPEN = { { art = "ein", label = "crops" }, { art = "ein", label = "products" }, { art = "aus", label = "wages" } } } }
        page:onFrameOpen() page:onClickFinance() local waiting = #page.rows == 1
        FS25_FarmEconomy.AOBericht.paket = { von = 1, bis = 12, stand = { 1000, 10 }, standVorjahr = { 500, 10 },
            standVergleich = true, vergleich = true,
            gruppen = { { jetzt = 300, vorjahr = 200 }, { jetzt = 0, vorjahr = 0 }, { jetzt = -100, vorjahr = -50 } } }
        page:update(16)
        local function change(title) for _, texts in ipairs(cells) do if texts.colA == title then return texts.colD end end end
        return waiting and page.btnTab8.isVisible and change("ao_rep_geld") == "+100 %" and change("  wages") == "+100 %"
            and change("ao_rep_ergebnis") == "+33 %" and change("ao_rep_proHa") == "+50 %" """),
    ("the sale advice names count, price per head and revenue", """
        local plan = { numToSell = 19, value = 199, purchases = {}, mainReason = AnimalSalePlan.SELL_MALE }
        local groups = {
            { breedName = "Rooster", count = 14, numToSell = 13, value = 13.4, totalValue = 182, age = 1, health = 100, sellReason = AnimalSalePlan.SELL_MALE },
            { breedName = "Rooster", count = 6, numToSell = 6, value = 5, age = 0, health = 100, sellReason = AnimalSalePlan.SELL_MALE },
            { breedName = "Hen", count = 1, numToSell = 0, value = 4, age = 6, health = 100, keepReason = AnimalSalePlan.KEEP_OUTPUT },
        }
        local single = { numToSell = 1, value = 9, purchases = {}, mainReason = AnimalSalePlan.SELL_MALE }
        local rows = AnimalRows.getRows({ storage = {}, needs = { feed = {}, usesRation = false, husbandries = {
            { name = "Coop", animalType = "CHICKEN", count = 21, maxCount = 40, averageAge = 2, groups = groups, salePlan = plan },
            { name = "Pen", animalType = "SHEEP", count = 1, maxCount = 5, averageAge = 3, salePlan = single, groups = {
                { breedName = "Ram", count = 1, numToSell = 1, value = 9, age = 3, sellReason = AnimalSalePlan.SELL_MALE } } } } } })
        local function cell(i, c) return rows[i].cells[c].t end
        return cell(2, 5) == "Sell 20 animals, revenue 208 €"
            and cell(4, 5) == "sell 19 animals = 199 €"
            and cell(5, 1) == "      Rooster, 1 month" and cell(6, 1) == "      Rooster, 0 months"
            and cell(5, 4) == "100 %, " .. AnimalTexts.getSellReason(AnimalSalePlan.SELL_MALE, "CHICKEN")
            and cell(4, 3) == "182 €" and cell(2, 3) == "182 €"
            and cell(5, 2) == "14 animals" and cell(5, 3) == "13 € per head"
            and cell(5, 5) == "13 x 13 € = 169 €" and cell(6, 5) == "6 x 5 € = 30 €"
            and cell(9, 5) == "sell 1 animal = 9 €" and cell(10, 2) == "1 animal" and cell(10, 4) == AnimalTexts.getSellReason(AnimalSalePlan.SELL_MALE, "SHEEP") """),
    ("the page is added behind the statistics", """
        local frames = { { name = "map" }, { name = "statistics" }, { name = "settings" } }
        InGameMenuStatisticsFrame = {}
        FocusManager = { setGui = function() end } GuiUtils = { getUVs = function() end }
        g_gui = { loadGui = function(_, _, _, frame) frame.isLoaded = true end }
        local paging = { elements = { unpack(frames) }, pages = {}, updateAbsolutePosition = function() end, updatePageMapping = function() end }
        for i, frame in ipairs(frames) do paging.pages[i] = { element = frame } end
        function paging:addElement(frame) table.insert(self.elements, frame) table.insert(self.pages, { element = frame }) end
        g_inGameMenu = { pagingElement = paging, pageFrames = frames, controlIDs = {},
            pageTypeControllers = { [InGameMenuStatisticsFrame] = frames[2] }, pageSettings = frames[3],
            exposeControlsAsFields = function() end, addPageTab = function() end, rebuildTabList = function() end,
            registerPage = function(self, frame, position) table.insert(self.pageFrames, position, frame) end }
        OverviewMenu.numAttempts = 0 OverviewMenu.update() OverviewMenu.update()
        local new = OverviewMenu.page
        return new.isLoaded and frames[3] == new and paging.elements[3] == new and paging.pages[3].element == new
            and paging.pages[3].title == "Farm Overview" and #frames == 4"""),
]

sys.exit(1 if harness.run_tests(TESTS, prepare) else 0)

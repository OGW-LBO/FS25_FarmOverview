-- Page of the in-game menu with the sections of the overview.

FarmOverviewPage = {}
local FarmOverviewPage_mt = Class(FarmOverviewPage, TabbedMenuFrameElement)

FarmOverviewPage.NAME = "FarmOverviewPage"
FarmOverviewPage.MOD_DIRECTORY = g_currentModDirectory
FarmOverviewPage.REFRESH_INTERVAL_MS = 5000

--- Changing the rows also changes the selection, which must not open the next field.
FarmOverviewPage.SELECTION_DELAY_MS = 120

--- The list reports a double click in addition to the second click.
FarmOverviewPage.SAME_CLICK_MS = 60

FarmOverviewPage.COLOR_ACTIVE_TAB = { 0.42, 0.69, 0.20 }
FarmOverviewPage.COLOR_TAB = { 1, 1, 1 }

local COLUMNS = { "colA", "colB", "colC", "colD", "colE", "colF" }

local SECTION_TITLES = {
    [FruchtfolgeAdvisor.SECTION_FIELDS] = "fa_tab_fields",
    [FruchtfolgeAdvisor.SECTION_STORAGE] = "fa_tab_storage",
    [FruchtfolgeAdvisor.SECTION_ANIMALS] = "fa_tab_animals",
    [FruchtfolgeAdvisor.SECTION_PRODUCTION] = "fa_tab_production",
    [FruchtfolgeAdvisor.SECTION_TASKS] = "fa_tab_tasks",
    [FruchtfolgeAdvisor.SECTION_SETTINGS] = "fa_tab_settings",
    [FruchtfolgeAdvisor.SECTION_FINANCE] = "fa_tab_finance",
}

function FarmOverviewPage.new()
    local self = TabbedMenuFrameElement.new(nil, FarmOverviewPage_mt)
    self.section = FruchtfolgeAdvisor.SECTION_TASKS
    self.rows = {}
    self.expandedFieldId = nil
    self.expandedBlocks = {}
    self.isOpen = false
    self.refreshTimer = 0
    self.selectionDelay = 0
    self.settings = OverviewSettingsPanel.new(self)
    return self
end

function FarmOverviewPage:onGuiSetupFinished()
    FarmOverviewPage:superClass().onGuiSetupFinished(self)
    self.faList:setDataSource(self)
    self.faList:setDelegate(self)

    local function refresh()
        self:refreshIfChanged()
    end
    FarmSync.addListener(refresh)
    TaskState.addListener(refresh)
    SoilSettings.addListener(function()
        if self.isOpen and self.section == FruchtfolgeAdvisor.SECTION_SETTINGS then
            self.settings:refresh()
        end
    end)
end

function FarmOverviewPage:onFrameOpen()
    FarmOverviewPage:superClass().onFrameOpen(self)
    self.faHeaderIcon:setImageFilename(Utils.getFilename("images/menuIcon.dds", FarmOverviewPage.MOD_DIRECTORY))

    local hasFinances = FinanceBridge.isAvailable()
    self.btnTab8:setVisible(hasFinances)
    self.faTabBox:invalidateLayout()
    if not hasFinances and self.section == FruchtfolgeAdvisor.SECTION_FINANCE then
        self.section = FruchtfolgeAdvisor.SECTION_TASKS
    end

    self.isOpen = true
    self.refreshTimer = 0
    FarmCalculation.request(FieldAnalyzer.getLocalFarmId())
    self:setSection(self.section)
end

function FarmOverviewPage:onFrameClose()
    self.isOpen = false
    FarmOverviewPage:superClass().onFrameClose(self)
end

function FarmOverviewPage:update(dt)
    FarmOverviewPage:superClass().update(self, dt)
    self.selectionDelay = math.max(self.selectionDelay - dt, 0)
    if not self.isOpen then
        return
    end

    if self.section == FruchtfolgeAdvisor.SECTION_FINANCE then
        local report = FinanceBridge.getReport()
        if report ~= self.financeReport then
            self.financeReport = report
            self:reloadRows()
        end
        return
    end

    self.refreshTimer = self.refreshTimer + dt
    if self.refreshTimer >= FarmOverviewPage.REFRESH_INTERVAL_MS then
        self.refreshTimer = 0
        FarmCalculation.request(FieldAnalyzer.getLocalFarmId())
    end
end

function FarmOverviewPage:setSection(section)
    self.section = section
    self.expandedFieldId = nil
    if section == FruchtfolgeAdvisor.SECTION_FINANCE then
        FinanceBridge.request()
    end

    local isSettings = section == FruchtfolgeAdvisor.SECTION_SETTINGS
    self.faList:setVisible(not isSettings)
    self.faListSlider:setVisible(not isSettings)
    self.faListSliderBox:setVisible(not isSettings)
    self.faSettingsLayout:setVisible(isSettings)
    self.faSetSlider:setVisible(isSettings)
    self.faSetSliderBox:setVisible(isSettings)

    self.rows = {}
    if isSettings then
        self.settings:refresh()
    end
    self:reloadRows()
    if #self.rows > 0 then
        self.faList:setSelectedIndex(1)
    end
    self.faListSlider:setDataElement(self.faList)
    self.faSetSlider:setDataElement(self.faSettingsLayout)
    self:updateTitles()
end

function FarmOverviewPage:updateTitles()
    self.dialogTitleElement:setText(string.format("%s  -  %s", OverviewFormat.getText("fa_title", "Farm Overview"),
        OverviewFormat.getText(SECTION_TITLES[self.section])))

    for section in pairs(SECTION_TITLES) do
        local button = self["btnTab" .. section]
        local isActive = section == self.section
        local color = isActive and FarmOverviewPage.COLOR_ACTIVE_TAB or FarmOverviewPage.COLOR_TAB
        button:setTextColor(color[1], color[2], color[3], 1)
        button:setSelected(isActive)
    end
end

--- Shows the summary of the tasks or the products that run out above the list.
function FarmOverviewPage:updateInfoLine()
    local text, color = nil, OverviewFormat.COLOR.grey
    if self.section == FruchtfolgeAdvisor.SECTION_TASKS then
        text = TaskRows.getSummaryLine()
    elseif self.section == FruchtfolgeAdvisor.SECTION_FIELDS then
        text, color = FieldRows.getShortageLine(FarmCalculation.getLocalResult())
    end

    self.faShortage:setVisible(text ~= nil)
    if text ~= nil then
        self.faShortage:setText(text)
        self.faShortage:setTextColor(color[1], color[2], color[3], 1)
    end
end

function FarmOverviewPage:createRows()
    if self.section == FruchtfolgeAdvisor.SECTION_SETTINGS then
        return {}
    elseif self.section == FruchtfolgeAdvisor.SECTION_TASKS then
        TaskAnalyzer.build()
        return TaskRows.getRows(self.expandedBlocks)
    elseif self.section == FruchtfolgeAdvisor.SECTION_FIELDS then
        local result = FarmCalculation.getLocalResult()
        return result ~= nil and FieldRows.getRows(result, self.expandedFieldId) or {}
    elseif self.section == FruchtfolgeAdvisor.SECTION_FINANCE then
        return FinanceBridge.getRows()
    end
    return FruchtfolgeAdvisor.getSectionRows(self.section) or {}
end

local function getIsSameRow(a, b)
    if a.taskKey ~= nil or a.feldBlock ~= nil then
        return a.taskKey == b.taskKey and a.feldBlock == b.feldBlock
    end
    return a.fieldId ~= nil and a.fieldId == b.fieldId
end

--- Returns the new position of a row, or its old one if it does not exist any more.
local function getNewIndex(rows, row, index)
    for i, other in ipairs(rows) do
        if row ~= nil and getIsSameRow(row, other) then
            return i
        end
    end
    return math.min(index, math.max(#rows, 1))
end

--- @param rows table? the rows if they have already been created
--- @param selectedRow table? the row to select, by default the one that was selected before
function FarmOverviewPage:reloadRows(rows, selectedRow)
    local selectedIndex = self.faList.selectedIndex or 1
    selectedRow = selectedRow or self.rows[selectedIndex]

    self.rows = rows or self:createRows()
    self.selectionDelay = FarmOverviewPage.SELECTION_DELAY_MS
    self.faList:reloadData()
    local newIndex = getNewIndex(self.rows, selectedRow, selectedIndex)
    if #self.rows > 0 and newIndex ~= self.faList.selectedIndex then
        self.faList:setSelectedIndex(newIndex)
    end
    self:updateInfoLine()
end

local function getFingerprint(rows)
    local parts = {}
    for _, row in ipairs(rows) do
        table.insert(parts, tostring(row.taskKey or row.feldBlock or row.section or ""))
        for _, cell in ipairs(row.cells or {}) do
            table.insert(parts, cell.t)
        end
    end
    return table.concat(parts, "|")
end

--- Keeps the list still as long as there is nothing new to show.
function FarmOverviewPage:refreshIfChanged()
    if not self.isOpen or self.section == FruchtfolgeAdvisor.SECTION_SETTINGS then
        return
    end

    local rows = self:createRows()
    if getFingerprint(rows) ~= getFingerprint(self.rows) then
        self:reloadRows(rows)
    else
        self:updateInfoLine()
    end
end

function FarmOverviewPage:getNumberOfSections()
    return #self.rows > 0 and 1 or 0
end

function FarmOverviewPage:getNumberOfItemsInSection(list, section)
    return #self.rows
end

local function setCell(cell, name, text, color)
    local element = cell:getAttribute(name)
    element:setText(text or "")
    if color ~= nil then
        local r, g, b = color[1], color[2], color[3]
        element:setTextColor(r, g, b, 1)
        element:setTextSelectedColor(r, g, b, 1)
        element:setTextHighlightedColor(r, g, b, 1)
        element:setTextHighlightedSelectedColor(r, g, b, 1)
        element:setTextFocusedColor(r, g, b, 1)
        element:setTextFocusedSelectedColor(r, g, b, 1)
    end
end

function FarmOverviewPage:populateCellForItemInSection(list, section, index, cell)
    local row = self.rows[index]
    if row == nil then
        return
    end

    setCell(cell, "colS", row.section, row.col or OverviewFormat.COLOR.green)
    for i, name in ipairs(COLUMNS) do
        local column = row.cells ~= nil and row.cells[i] or nil
        if row.head ~= nil then
            setCell(cell, name, row.head[i], OverviewFormat.COLOR.grey)
        elseif column ~= nil then
            setCell(cell, name, column.t, column.col or OverviewFormat.COLOR.white)
        else
            setCell(cell, name, "")
        end
    end
end

function FarmOverviewPage:setExpandedField(fieldId)
    self.expandedFieldId = fieldId
    self:reloadRows(nil, { fieldId = fieldId })
end

function FarmOverviewPage:onListSelectionChanged(list, section, index)
    local row = self.rows[index]
    if self.section ~= FruchtfolgeAdvisor.SECTION_FIELDS or self.selectionDelay > 0 or row == nil then
        return
    end

    if row.collapse then
        self:setExpandedField(nil)
    elseif row.fieldId ~= nil and row.fieldId ~= self.expandedFieldId then
        self:setExpandedField(row.fieldId)
    end
end

function FarmOverviewPage:onListClick(list, section, index)
    local lastClick = self.lastClick
    self.lastClick = { index = index, section = self.section, time = g_time }
    if lastClick ~= nil and lastClick.index == index and lastClick.section == self.section
            and g_time - lastClick.time < FarmOverviewPage.SAME_CLICK_MS then
        return
    end

    local row = self.rows[index]
    if row == nil then
        return
    elseif self.section == FruchtfolgeAdvisor.SECTION_FIELDS then
        self:onClickFieldRow(row)
    elseif row.feldBlock ~= nil then
        self.expandedBlocks[row.feldBlock] = not self.expandedBlocks[row.feldBlock] or nil
        self:reloadRows()
    elseif row.taskKey ~= nil then
        TaskState.cycle(row.taskKey)
    elseif row.stall ~= nil then
        AnimalRows.openBarn(row.stall)
    end
end

function FarmOverviewPage:onClickFieldRow(row)
    if self.selectionDelay > 0 then
        return
    end

    if row.planField ~= nil then
        CropPlan.change(row.planField, row.planCrop ~= "" and row.planCrop or nil)
        self:reloadRows(nil, { fieldId = row.planField })
    elseif row.fieldId ~= nil and row.fieldId == self.expandedFieldId then
        self:setExpandedField(nil)
    end
end

--- The second click of a double click on a task has to count as well.
function FarmOverviewPage:onListDoubleClick(list, section, index)
    if self.section == FruchtfolgeAdvisor.SECTION_TASKS then
        self:onListClick(list, section, index)
    end
end

function FarmOverviewPage:onClickTasks()
    self:setSection(FruchtfolgeAdvisor.SECTION_TASKS)
end

function FarmOverviewPage:onClickFields()
    self:setSection(FruchtfolgeAdvisor.SECTION_FIELDS)
end

function FarmOverviewPage:onClickAnimals()
    self:setSection(FruchtfolgeAdvisor.SECTION_ANIMALS)
end

function FarmOverviewPage:onClickProduction()
    self:setSection(FruchtfolgeAdvisor.SECTION_PRODUCTION)
end

function FarmOverviewPage:onClickStorage()
    self:setSection(FruchtfolgeAdvisor.SECTION_STORAGE)
end

function FarmOverviewPage:onClickFinance()
    self:setSection(FruchtfolgeAdvisor.SECTION_FINANCE)
end

function FarmOverviewPage:onClickSettings()
    self:setSection(FruchtfolgeAdvisor.SECTION_SETTINGS)
end

function FarmOverviewPage:onClickSwitch(state, element)
    self.settings:onClickSwitch(element)
end

function FarmOverviewPage:onClickOption(state, element)
    self.settings:onClickOption(state, element)
end

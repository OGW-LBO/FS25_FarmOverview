-- Controls of the settings section: soil health, field tasks and the recommended crops.

OverviewSettingsPanel = {}
local OverviewSettingsPanel_mt = Class(OverviewSettingsPanel)

--- The page has a fixed number of rows for the crops of the map.
OverviewSettingsPanel.MAX_CROPS = 64

local SWITCHES = {
    chkEnabled = "enabled",
    chkAffectYield = "affectYield",
    chkTaskRoll = "taskRoll",
    chkTaskWeeds = "taskWeeds",
    chkTaskFert = "taskFert",
    chkTaskLime = "taskLime",
    chkTaskPlow = "taskPlow",
}

local PRESETS = {
    { "arcade", "fa_preset_arcade", "Arcade" },
    { "standard", "fa_preset_standard", "Standard" },
    { "realistisch", "fa_preset_realistisch", "Realistic" },
    { "custom", "fa_preset_custom", "Custom" },
}

local NUMBERS = {
    optStartHealth = { key = "startHealth", maximum = 100, step = 5, format = "%d %%" },
    optYieldMin = { key = "yieldMin", maximum = 2, step = 0.05, format = "%.2f" },
    optYieldMax = { key = "yieldMax", maximum = 2, step = 0.05, format = "%.2f" },
    optHealthScale = { key = "healthScale", maximum = 2, step = 0.05, format = "%.2f" },
}

function OverviewSettingsPanel.new(page)
    local self = setmetatable({}, OverviewSettingsPanel_mt)
    self.page = page
    self.switches = {}
    self.crops = {}
    self.options = {}
    self.isPublishing = false
    self.hasWarned = false
    return self
end

--- The settings apply to the whole server, so only an admin may change them.
local function getIsAllowed()
    return g_currentMission:getIsServer() or g_currentMission.isMasterUser == true
end

--- The width of a switch is only known after the page has been laid out.
local function setSwitch(element, isChecked)
    element.sliderDelta = (element.absSize[1] - element.sliderElement.absSize[1]) / BinaryOptionElement.NUM_SLIDER_STATES
    element:setIsChecked(isChecked, true)
    element.sliderMovingDirection = 0
    element.sliderState = isChecked and BinaryOptionElement.NUM_SLIDER_STATES or 0
    element.sliderElement:setPosition(element.sliderDelta * element.sliderState)
end

local function setNumber(element, number, value)
    local texts = {}
    for i = 0, math.floor(number.maximum / number.step + 0.5) do
        table.insert(texts, string.format(number.format, i * number.step))
    end
    element:setTexts(texts)
    element:setState(math.floor(value / number.step + 0.5) + 1)
end

function OverviewSettingsPanel:refreshNumbers()
    for id, number in pairs(NUMBERS) do
        self.options[self.page[id]] = number
        setNumber(self.page[id], number, SoilSettings.values[number.key])
    end
end

function OverviewSettingsPanel:refreshPreset()
    local texts, state = {}, #PRESETS
    for i, preset in ipairs(PRESETS) do
        texts[i] = OverviewFormat.getText(preset[2], preset[3])
        if preset[1] == SoilSettings.values.preset then
            state = i
        end
    end
    self.page.optPreset:setTexts(texts)
    self.page.optPreset:setState(state)
end

local function getCropTitle(crop)
    local info = MapCrops.infos[crop]
    local parts = { CropRows.getFamilyText(info) }
    if info.yield ~= nil then
        table.insert(parts, string.format("%d l/ha", info.yield))
    end
    if info.isPerennial then
        table.insert(parts, OverviewFormat.getText("fa_fam_perennial"))
    end
    return string.format("%s  (%s)", CropRotationData.getCropName(crop), table.concat(parts, ", "))
end

function OverviewSettingsPanel:refreshCrops()
    local crops = CropRows.getSortedCrops()
    self.crops = {}
    for i = 1, OverviewSettingsPanel.MAX_CROPS do
        local crop = crops[i]
        self.page["cropRow" .. i]:setVisible(crop ~= nil)
        if crop ~= nil then
            local element = self.page["cropOpt" .. i]
            self.page["cropTitle" .. i]:setText(getCropTitle(crop))
            setSwitch(element, MapCrops.getIsEnabled(crop))
            self.crops[element] = crop
        end
    end

    if #crops > OverviewSettingsPanel.MAX_CROPS and not self.hasWarned then
        self.hasWarned = true
        Logging.warning("[FarmOverview] The map has %d crops, only %d of them can be shown in the settings.",
            #crops, OverviewSettingsPanel.MAX_CROPS)
    end
end

function OverviewSettingsPanel:refreshPermission()
    local isDisabled = not getIsAllowed()
    for element in pairs(self.switches) do
        element:setDisabled(isDisabled)
    end
    for element in pairs(self.options) do
        element:setDisabled(isDisabled)
    end
    for element in pairs(self.crops) do
        element:setDisabled(isDisabled)
    end
    self.page.optPreset:setDisabled(isDisabled)
    self.page.faAdminHinweis:setVisible(isDisabled)
end

function OverviewSettingsPanel:refreshRowColors()
    local layout = self.page.faSettingsLayout
    local isAlternate = true
    for _, element in ipairs(layout.elements) do
        if element.name == "sectionHeader" then
            isAlternate = true
        elseif element:getIsVisibleNonRec() then
            element:setImageColor(nil, unpack(InGameMenuSettingsFrame.COLOR_ALTERNATING[isAlternate]))
            isAlternate = not isAlternate
        end
    end
    layout:invalidateLayout()
end

--- Shows the current values. A change of the local player is already visible.
function OverviewSettingsPanel:refresh()
    if self.isPublishing then
        return
    end

    for id, key in pairs(SWITCHES) do
        self.switches[self.page[id]] = key
        setSwitch(self.page[id], SoilSettings.values[key])
    end
    self:refreshPreset()
    self:refreshNumbers()
    self:refreshCrops()
    self:refreshPermission()
    self:refreshRowColors()
end

function OverviewSettingsPanel:change(key, value)
    SoilSettings.set(key, value)
    self.isPublishing = true
    SoilSettings.publish()
    self.isPublishing = false
end

function OverviewSettingsPanel:onClickSwitch(element)
    if not getIsAllowed() then
        self:refresh()
        return
    end

    local crop = self.crops[element]
    if crop ~= nil then
        MapCrops.setIsEnabled(crop, element:getIsChecked())
        CropSelectionEvent.send()
        FarmCalculation.requestAll()
    elseif self.switches[element] ~= nil then
        self:change(self.switches[element], element:getIsChecked())
    end
end

function OverviewSettingsPanel:onClickOption(state, element)
    if not getIsAllowed() then
        self:refresh()
    elseif element == self.page.optPreset then
        self:change("preset", PRESETS[state][1])
        self:refreshNumbers()
    elseif self.options[element] ~= nil then
        local number = self.options[element]
        self:change(number.key, (state - 1) * number.step)
        self:refreshPreset()
    end
end

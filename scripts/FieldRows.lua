-- Rows of the field section: crop, soil and recommendation of every field. An expanded field
-- also lists the other crops that fit and the outlook for the next seasons.

FieldRows = {}

FieldRows.MAX_RECOMMENDATIONS = 7
FieldRows.MIN_LATER_CROPS = 3
FieldRows.INDENT = "      "

local COLOR = OverviewFormat.COLOR
local getText = OverviewFormat.getText

local function getCropText(fieldInfo)
    if fieldInfo.currentFruit ~= nil then
        return CropRotationData.getCropName(fieldInfo.currentFruit)
    end
    local lastFruit = fieldInfo.lastFruit or fieldInfo.prevFruit
    if lastFruit ~= nil then
        return OverviewFormat.formatText("fa_worked", nil, CropRotationData.getCropName(lastFruit))
    end
    return getText("fa_fallow")
end

local function getSoilCell(fieldInfo)
    if not SoilSettings.values.enabled then
        return { t = "-", col = COLOR.grey }
    end

    local health, state = SoilHealth.getForField(fieldInfo.field)
    local text = string.format("%d%% %s", math.floor(health + 0.5), SoilHealth.getLevelText(health))
    local arrow = SoilHealth.getTrendArrow(state)
    if arrow ~= "" then
        text = text .. " " .. arrow
    end

    local color = COLOR.green
    if health < 35 then
        color = COLOR.red
    elseif health < 55 then
        color = COLOR.yellow
    elseif health < 75 then
        color = COLOR.blue
    end
    return { t = text, col = color }
end

local function getBonusCell(recommendation)
    local bonus = recommendation.bonus or 0
    local color = COLOR.grey
    if bonus > 0 then
        color = COLOR.green
    elseif bonus < 0 then
        color = COLOR.red
    end
    return { t = string.format("%+d%%", bonus), col = color }
end

local function createFieldRow(index, entry, result, isExpanded)
    local fieldInfo = entry.fieldInfo
    local top = entry.recommendations[1]
    local cropCell, bonusCell, marker = { t = "-", col = COLOR.green }, { t = "", col = COLOR.grey }, ""
    if top ~= nil then
        local isManual = CropPlan.getIsManual(fieldInfo.fieldId)
        cropCell.t = (isManual and "> " or "") .. top.displayName
        cropCell.col = isManual and COLOR.blue or COLOR.green
        bonusCell = getBonusCell(top)

        local shortageMonths = result.shortageByCrop[top.crop]
        if shortageMonths ~= nil then
            marker = "! "
            cropCell.col = shortageMonths < OverviewFormat.CRITICAL_MONTHS and COLOR.red or COLOR.yellow
        end
    end

    return { fieldIndex = index, fieldId = fieldInfo.fieldId, cells = {
        { t = string.format("%s%s%s %s", isExpanded and "- " or "+ ", marker, getText("fa_field"),
            tostring(fieldInfo.fieldId)), col = COLOR.white },
        { t = string.format("%.1f ha", fieldInfo.area / 10000), col = COLOR.white },
        { t = getCropText(fieldInfo), col = COLOR.blue },
        getSoilCell(fieldInfo),
        cropCell,
        bonusCell,
    } }
end

--- Explains why the recommendation is not the one the player has seen before.
local function addChangeRow(rows, fieldId, top)
    local entry = CropPlan.entries[fieldId]
    if top == nil or entry == nil or entry.changedFrom == nil or entry.changeKind == nil
            or entry.changedFrom == top.crop then
        return
    end

    local kind = string.lower(entry.changeKind)
    local wasManual = kind ~= entry.changeKind
    local key = kind == CropPlan.CHANGE_SOWN and "fa_wechsel_saat" or "fa_wechsel_vor"
    local text = OverviewFormat.formatText(key, nil, CropRotationData.getCropName(entry.changedFrom),
        CropRotationData.getCropName(top.crop), CropRotationData.getCropName(entry.changeFruit or ""))
    if wasManual then
        text = text .. " " .. getText("fa_wechsel_hand")
    end
    table.insert(rows, OverviewFormat.createTextRow(FieldRows.INDENT .. text, wasManual and COLOR.yellow or COLOR.grey))
end

--- Limits the list without hiding that other crops can be sown later.
local function getListedRecommendations(recommendations)
    local listed, numNow = {}, 0
    for i, recommendation in ipairs(recommendations) do
        if i == 1 or (recommendation.nextPeriod == nil and numNow < FieldRows.MAX_RECOMMENDATIONS) then
            table.insert(listed, recommendation)
            numNow = numNow + 1
        end
    end

    local numLater = math.max(FieldRows.MIN_LATER_CROPS, FieldRows.MAX_RECOMMENDATIONS - numNow)
    for i, recommendation in ipairs(recommendations) do
        if i > 1 and recommendation.nextPeriod ~= nil and numLater > 0 then
            table.insert(listed, recommendation)
            numLater = numLater - 1
        end
    end
    return listed
end

local function createRecommendationRow(rank, recommendation, fieldId, isChosen)
    local color = COLOR.grey
    if isChosen then
        color = COLOR.blue
    elseif recommendation.nextPeriod == nil and rank <= 2 then
        color = rank == 1 and COLOR.green or COLOR.white
    end

    local title = string.format("%s%d. %s", FieldRows.INDENT, rank, recommendation.displayName)
    if isChosen then
        title = title .. "  " .. getText("fa_plan_mark")
    end
    if recommendation.nextPeriod ~= nil then
        title = string.format("%s  (%s)", title, SowingCalendar.getHint(recommendation.nextPeriod))
    end

    local months = recommendation.months or 0
    return { planField = fieldId, planCrop = recommendation.crop, cells = {
        { t = title, col = color },
        { t = "" }, { t = "" },
        { t = string.format("%s %.0f%%", getText("fa_lbl_score"), recommendation.score * 100), col = COLOR.blue },
        getBonusCell(recommendation),
        { t = (months >= 99 and ">99" or string.format("%.1f", months)) .. " " .. getText("fa_unit_mo"),
            col = COLOR.grey },
    } }
end

local function addDetails(rows, index, entry)
    local fieldId = entry.fieldInfo.fieldId
    local isManual = CropPlan.getIsManual(fieldId)

    local collapseRow = OverviewFormat.createTextRow(FieldRows.INDENT .. getText("fa_collapse"), COLOR.yellow)
    collapseRow.collapse = true
    table.insert(rows, collapseRow)
    addChangeRow(rows, fieldId, entry.recommendations[1])

    local planRow = OverviewFormat.createTextRow(
        FieldRows.INDENT .. getText(isManual and "fa_plan_off" or "fa_plan_hint"),
        isManual and COLOR.yellow or COLOR.grey)
    planRow.planField = fieldId
    planRow.planCrop = isManual and "" or nil
    table.insert(rows, planRow)

    for rank, recommendation in ipairs(getListedRecommendations(entry.recommendations)) do
        table.insert(rows, createRecommendationRow(rank, recommendation, fieldId, isManual and rank == 1))
    end

    local names = {}
    for _, recommendation in ipairs(FarmCalculation.getForesight(index) or {}) do
        table.insert(names, recommendation.displayName)
    end
    if #names > 0 then
        table.insert(rows, OverviewFormat.createTextRow(string.format("%s%s %s", FieldRows.INDENT,
            getText("fa_outlook"), table.concat(names, " -> ")), COLOR.grey))
    end
end

--- @param expandedFieldId integer? number of the field that is shown with its details
function FieldRows.getRows(result, expandedFieldId)
    local rows = { { head = {
        getText("fa_h_field"), getText("fa_h_area"), getText("fa_h_current"),
        getText("fa_h_soil"), getText("fa_h_recommend"), getText("fa_h_bonus"),
    } } }
    for index, entry in ipairs(result.fields) do
        local isExpanded = entry.fieldInfo.fieldId == expandedFieldId
        table.insert(rows, createFieldRow(index, entry, result, isExpanded))
        if isExpanded then
            addDetails(rows, index, entry)
        end
    end
    for _, row in ipairs(YieldBridge.getRows()) do
        table.insert(rows, row)
    end
    return rows
end

--- Returns the line above the list with the products that run out, and its color.
function FieldRows.getShortageLine(result)
    local shortages = result ~= nil and result.shortages or {}
    if #shortages == 0 then
        return getText("fa_shortage_none", "Stocks are sufficient."), COLOR.grey
    end

    local parts = {}
    local numListed = math.min(#shortages, FarmCalculation.MAX_LISTED_SHORTAGES)
    for i = 1, numListed do
        table.insert(parts, string.format("%s %s", OverviewFormat.truncate(shortages[i].name, 14),
            OverviewFormat.formatRange(shortages[i].months)))
    end

    local text = getText("fa_low", "Low:") .. " " .. table.concat(parts, "   |   ")
    if #shortages > numListed then
        text = text .. "   " .. OverviewFormat.formatText("fa_shortage_more", "(+%d more)", #shortages - numListed)
    end
    return text, shortages[1].months < OverviewFormat.CRITICAL_MONTHS and COLOR.red or COLOR.yellow
end

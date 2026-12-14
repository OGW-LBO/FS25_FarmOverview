-- The next crop of each field: chosen by a player or held from an earlier recommendation.
-- The server decides and saves, every client only knows the fields of its own farm.

CropPlan = {}

CropPlan.MAX_DISCARDED = 40
CropPlan.SEND_INTERVAL_MS = 1000

--- Reasons why a held crop was dropped. Upper case marks a crop that was chosen by a player.
CropPlan.CHANGE_SOWN = "s"
CropPlan.CHANGE_PREVIOUS_CROP = "v"

--- Entries by field number.
CropPlan.entries = {}

CropPlan.discarded = {}
CropPlan.sentTexts = {}
CropPlan.changedFarms = {}
CropPlan.sendTimer = 0

local function getIsForFarm(fieldId, farmId)
    return farmId == nil or FieldAnalyzer.getFieldOwner(fieldId) == farmId
end

--- @param onlyManual boolean? true to leave out the recommendations
--- @param farmId integer? only the fields of this farm
function CropPlan.serialize(onlyManual, farmId)
    local parts = {}
    for fieldId, entry in pairs(CropPlan.entries) do
        if (entry.isManual or not onlyManual) and getIsForFarm(fieldId, farmId) then
            local text = string.format("%s=%s,%s,%s,%s", tostring(fieldId), entry.crop,
                entry.currentFruit or "", entry.prevFruit or "", entry.isManual and "1" or "0")
            if entry.changedFrom ~= nil and entry.changeKind ~= nil then
                text = text .. string.format(",%s,%s,%s", entry.changedFrom, entry.changeKind, entry.changeFruit or "")
            end
            table.insert(parts, text)
        end
    end
    table.sort(parts)
    return table.concat(parts, ";")
end

local function getValueOrNil(text)
    if text == nil or text == "" then
        return nil
    end
    return text
end

--- Reads the current format and the two shorter ones of older versions.
function CropPlan.deserialize(text)
    for fieldIdText, rest in string.gmatch(text, "([^=;]+)=([^;]*)") do
        local values = {}
        for value in string.gmatch(rest .. ",", "([^,]*),") do
            table.insert(values, value)
        end

        if #values >= 3 and values[1] ~= "" then
            CropPlan.entries[tonumber(fieldIdText) or fieldIdText] = {
                crop = values[1],
                currentFruit = getValueOrNil(values[2]),
                prevFruit = getValueOrNil(values[3]),
                isManual = values[4] == "1",
                changedFrom = getValueOrNil(values[5]),
                changeKind = getValueOrNil(values[6]),
                changeFruit = getValueOrNil(values[7]),
            }
        end
    end
end

--- Client: takes over one part of the data of the server.
function CropPlan.applyFromServer(text, isFirst, isLast)
    if isFirst then
        CropPlan.entries = {}
    end
    CropPlan.deserialize(text)
    if isLast then
        FarmCalculation.request(FieldAnalyzer.getLocalFarmId())
    end
end

--- Sets the crop of a field, or removes it with nil. On a client the server corrects it if needed.
function CropPlan.set(fieldId, crop)
    local farmId = FieldAnalyzer.getFieldOwner(fieldId)
    if crop == nil or crop == "" then
        CropPlan.entries[fieldId] = nil
    else
        local fieldInfo = FieldAnalyzer.getFieldInfoById(fieldId)
        CropPlan.entries[fieldId] = {
            crop = crop,
            currentFruit = fieldInfo ~= nil and fieldInfo.currentFruit or nil,
            prevFruit = fieldInfo ~= nil and fieldInfo.prevFruit or nil,
            isManual = true,
        }
    end

    if g_server ~= nil and farmId ~= nil then
        CropPlan.sentTexts[farmId] = nil
        CropPlan.changedFarms[farmId] = true
    end
    FarmCalculation.updateField(farmId, fieldId)
end

--- Called by the page when a player selects a crop.
function CropPlan.change(fieldId, crop)
    if g_server == nil then
        PlanCropEvent.send(fieldId, crop)
    end
    CropPlan.set(fieldId, crop)
end

function CropPlan.getIsManual(fieldId)
    local entry = CropPlan.entries[fieldId]
    return entry ~= nil and entry.isManual
end

--- Server: the new owner of a field does not take over the plan.
function CropPlan.removeFarmland(farmlandId)
    for _, field in pairs(g_fieldManager:getFields()) do
        if field.farmland ~= nil and field.farmland.id == farmlandId then
            CropPlan.entries[FieldAnalyzer.getFieldNumber(field)] = nil
        end
    end
end

local function logDiscarded(fieldId, entry, reason)
    local environment = g_currentMission.environment
    local minutes = math.floor((environment.dayTime or 0) / 60000)
    local text = string.format("Day %s, %02d:%02d - field %s: %s dropped, %s%s", tostring(environment.currentDay),
        math.floor(minutes / 60) % 24, minutes % 60, tostring(fieldId), entry.crop, reason,
        entry.isManual and " (chosen by a player)" or "")
    Logging.info("[FarmOverview] %s", text)

    table.insert(CropPlan.discarded, 1, text)
    if #CropPlan.discarded > CropPlan.MAX_DISCARDED then
        table.remove(CropPlan.discarded)
    end
end

--- Returns why a held crop does not fit any more, or nil.
local function getChange(entry, fieldInfo)
    local current, previous = fieldInfo.currentFruit, fieldInfo.prevFruit
    if current ~= nil and entry.currentFruit ~= current then
        return CropPlan.CHANGE_SOWN, current, string.format("field now has %s", current)
    end
    if previous ~= nil and entry.prevFruit ~= previous and previous ~= entry.currentFruit then
        return CropPlan.CHANGE_PREVIOUS_CROP, previous, string.format("previous crop is now %s", previous)
    end
    return nil
end

--- A crop that was not chosen by a player makes room for one that can be sown now.
local function moveToTop(recommendations, entry, fieldInfo)
    for i, recommendation in ipairs(recommendations) do
        if recommendation.crop == entry.crop then
            local isTooEarly = recommendation.nextPeriod ~= nil and fieldInfo.currentFruit == nil
            if isTooEarly and not entry.isManual and recommendations[1].nextPeriod == nil then
                return
            end
            table.remove(recommendations, i)
            table.insert(recommendations, 1, recommendation)
            return
        end
    end
end

--- Keeps the crop of a field at the top of the list until something else is sown there,
--- so the recommendation does not change with every small difference in the stocks.
function CropPlan.hold(fieldInfo, recommendations)
    if #recommendations == 0 then
        return nil
    end

    local fieldId = fieldInfo.fieldId
    local previous = CropPlan.entries[fieldId]
    local held, change = previous, nil
    if g_server ~= nil and held ~= nil then
        local kind, fruit, reason = getChange(held, fieldInfo)
        if kind ~= nil then
            logDiscarded(fieldId, held, reason)
            change = { from = held.crop, kind = held.isManual and string.upper(kind) or kind, fruit = fruit }
            held = nil
        end
    end

    if held ~= nil then
        moveToTop(recommendations, held, fieldInfo)
    end
    local top = recommendations[1]

    if g_server ~= nil or previous == nil then
        CropPlan.entries[fieldId] = {
            crop = top.crop,
            currentFruit = fieldInfo.currentFruit or (held ~= nil and held.currentFruit or nil),
            prevFruit = fieldInfo.prevFruit or (held ~= nil and held.prevFruit or nil),
            isManual = held ~= nil and held.isManual and held.crop == top.crop,
            changedFrom = change ~= nil and change.from or (previous ~= nil and previous.changedFrom or nil),
            changeKind = change ~= nil and change.kind or (previous ~= nil and previous.changeKind or nil),
            changeFruit = change ~= nil and change.fruit or (previous ~= nil and previous.changeFruit or nil),
        }
    end
    return top
end

--- Server: remembers to send the plans of a farm if they are different from the last time.
function CropPlan.checkForChanges(farmId)
    if g_server == nil then
        return
    end

    local text = CropPlan.serialize(false, farmId)
    if text ~= CropPlan.sentTexts[farmId] then
        CropPlan.sentTexts[farmId] = text
        CropPlan.changedFarms[farmId] = true
    end
end

--- Server: sends the changed plans to the players of the farm.
function CropPlan.update(dt)
    CropPlan.sendTimer = CropPlan.sendTimer + dt
    if CropPlan.sendTimer < CropPlan.SEND_INTERVAL_MS then
        return
    end
    CropPlan.sendTimer = 0

    for farmId in pairs(CropPlan.changedFarms) do
        FarmSync.sendToFarm(farmId, TopCropEvent.createForFarm(farmId))
    end
    CropPlan.changedFarms = {}
end

--- Discards the held crops, so they are determined again.
function CropPlan.reset(fieldId)
    if fieldId ~= nil then
        CropPlan.entries[fieldId] = nil
    else
        CropPlan.entries = {}
    end
    CropPlan.sentTexts = {}
end

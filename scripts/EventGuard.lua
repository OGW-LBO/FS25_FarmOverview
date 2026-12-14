-- Server side checks shared by all network events of this mod.

EventGuard = {}

EventGuard.LOG_INTERVAL_MS = 10000

EventGuard.lastLogTimes = {}

local function getUserManager()
    return g_currentMission ~= nil and g_currentMission.userManager or nil
end

--- Returns true if the event came from the server, so the receiver is a client.
function EventGuard.isFromServer(connection)
    return connection:getIsServer()
end

--- Returns true if the sender is logged in as admin.
function EventGuard.isAdminConnection(connection)
    local userManager = getUserManager()
    if userManager == nil then
        return false
    end

    local user = userManager:getUserByConnection(connection)
    return user ~= nil and user:getIsMasterUser() == true
end

--- Returns the farm of the sender, or nil for spectators and unknown users.
function EventGuard.getSenderFarmId(connection)
    local userManager = getUserManager()
    if userManager == nil or g_farmManager == nil then
        return nil
    end

    local userId = userManager:getUserIdByConnection(connection)
    if userId == nil then
        return nil
    end

    local farm = g_farmManager:getFarmByUserId(userId)
    if farm == nil or farm.farmId == nil or farm.farmId == FarmManager.SPECTATOR_FARM_ID then
        return nil
    end

    return farm.farmId
end

--- Returns the nickname the server knows for the sender.
function EventGuard.getSenderName(connection)
    local userManager = getUserManager()
    local user = userManager ~= nil and userManager:getUserByConnection(connection) or nil
    return user ~= nil and user:getNickname() or ""
end

--- Returns the id of the field with the given number if the farm owns it, otherwise nil.
function EventGuard.getOwnedFieldId(farmId, fieldIdText)
    if farmId == nil or g_fieldManager == nil then
        return nil
    end

    for _, field in pairs(g_fieldManager:getFields() or {}) do
        local fieldId = FieldAnalyzer.getFieldNumber(field, nil)
        if fieldId ~= nil and tostring(fieldId) == fieldIdText then
            return FieldAnalyzer.isOwnField(field, farmId) and fieldId or nil
        end
    end

    return nil
end

--- Returns true if the crop exists on this map and can be sown.
function EventGuard.isPlantableCrop(crop)
    local fruitType = g_fruitTypeManager:getFruitTypeByName(crop)
    return fruitType ~= nil and crop == string.upper(crop) and fruitType.allowsSeeding ~= false
end

--- Removes everything from a comma separated crop list that cannot be sown on this map.
function EventGuard.filterCropList(text)
    local crops = {}
    for crop in string.gmatch(text, "[^,]+") do
        if EventGuard.isPlantableCrop(crop) then
            table.insert(crops, crop)
        end
    end
    return table.concat(crops, ",")
end

--- Logs a rejected request, at most once per interval and event.
function EventGuard.logRejected(eventName, connection, reason)
    local lastTime = EventGuard.lastLogTimes[eventName]
    if lastTime ~= nil and g_time - lastTime < EventGuard.LOG_INTERVAL_MS then
        return
    end

    EventGuard.lastLogTimes[eventName] = g_time
    Logging.warning("[FarmOverview] %s from '%s' rejected: %s", eventName, EventGuard.getSenderName(connection), reason)
end

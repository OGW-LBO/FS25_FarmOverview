-- Sends data of a farm only to the players of this farm and keeps clients up to date
-- when the player changes the farm or land is sold.

FarmSync = {}

FarmSync.REQUEST_DELAY_MS = 3000

FarmSync.requestTimer = nil
FarmSync.listeners = {}

--- Returns true on a server without a screen.
function FarmSync.getIsDedicatedServer()
    return g_dedicatedServer ~= nil
end

--- Returns true if other players can join this game.
function FarmSync.getIsMultiplayerServer()
    if g_server == nil then
        return false
    end
    return FarmSync.getIsDedicatedServer() or g_currentMission.missionDynamicInfo.isMultiplayer == true
end

--- Server: sends events to all remote players of a farm.
function FarmSync.sendToFarm(farmId, events)
    if g_server == nil or farmId == nil or farmId == FarmManager.SPECTATOR_FARM_ID then
        return
    end

    for connection, player in pairs(g_currentMission.playerSystem.playersByConnection) do
        if not player.isOwner and EventGuard.getSenderFarmId(connection) == farmId then
            for _, event in ipairs(events) do
                connection:sendEvent(event)
            end
        end
    end
end

--- Calls back whenever plans or soil data have changed, so an open page can be refreshed.
function FarmSync.addListener(callback)
    table.insert(FarmSync.listeners, callback)
end

function FarmSync.notifyChanged()
    for _, callback in ipairs(FarmSync.listeners) do
        callback()
    end
end

--- Client: requests everything the server stores for the own farm.
function FarmSync.requestAll()
    if g_server ~= nil then
        return
    end
    SoilSettingsEvent.request()
    SoilSyncEvent.request()
    CropSelectionEvent.request()
    FruitMemoryEvent.request()
    TopCropEvent.request()
    TaskStateEvent.request()
end

function FarmSync.onPlayerFarmChanged(_, player)
    if player ~= g_localPlayer then
        return
    end

    if g_server == nil then
        CropPlan.entries = {}
        SoilHealth.states = {}
        FruitMemory.fruits = {}
        TaskState.replaceAll({})
        FarmCalculation.reset()
        FarmSync.requestAll()
    end
    FarmCalculation.request(FieldAnalyzer.getLocalFarmId())
    TaskState.notifyChanged()
    FarmSync.notifyChanged()
end

--- Server: the new owner gets the data of the soil, but not the plans of the previous one.
function FarmSync.onFarmlandOwnerChanged(_, farmlandId, farmId, loadFromSavegame)
    if g_server == nil or loadFromSavegame then
        return
    end

    CropPlan.removeFarmland(farmlandId)
    FarmSync.sendToFarm(farmId, { SoilSyncEvent.new(SoilHealth.getEntries(farmId)) })
    FarmSync.sendToFarm(farmId, FruitMemoryEvent.createForFarm(farmId))
    FarmCalculation.requestAll()
end

function FarmSync.load()
    g_messageCenter:subscribe(MessageType.PLAYER_FARM_CHANGED, FarmSync.onPlayerFarmChanged, FarmSync)
    g_messageCenter:subscribe(MessageType.FARMLAND_OWNER_CHANGED, FarmSync.onFarmlandOwnerChanged, FarmSync)
    if g_server == nil then
        FarmSync.requestTimer = FarmSync.REQUEST_DELAY_MS
    end
end

function FarmSync.delete()
    g_messageCenter:unsubscribeAll(FarmSync)
    FarmSync.listeners = {}
    FarmSync.requestTimer = nil
end

function FarmSync.update(dt)
    if FarmSync.requestTimer ~= nil then
        FarmSync.requestTimer = FarmSync.requestTimer - dt
        if FarmSync.requestTimer <= 0 then
            FarmSync.requestTimer = nil
            FarmSync.requestAll()
        end
    end
end

"""Separation of the farms, spread calculation and sowing calendar.

Usage: py -I tests/test_farms.py [path to the mod folder]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness

PREPARE = """
anna = newSender(1, 1, "Anna", false)
ben = newSender(2, 2, "Ben", false)
spectator = newSender(3, 0, "Guest", false)
FruchtfolgeAdvisor:loadMap()
SoilSettings.isReceived = true
function run(seconds)
    for _ = 1, seconds * 10 do g_time = g_time + 100 FruchtfolgeAdvisor:update(100) end
end
function countClass(sender, class)
    local n = 0
    for _, event in ipairs(sender.sent) do if getmetatable(event).__index == class then n = n + 1 end end
    return n
end
function setDedicated()
    g_dedicatedServer, g_localPlayer = {}, nil
end
function setClient(farmId)
    setLocalFarm(farmId)
    g_server = nil
end
function getEntry(fieldId, farmId)
    for _, entry in ipairs(FarmCalculation.results[farmId or 1].fields) do
        if entry.fieldInfo.fieldId == fieldId then return entry end
    end
end
"""

TESTS = [
    ("a dedicated server calculates all farms separately", """
        setDedicated() run(130)
        local one, two = FarmCalculation.results[1], FarmCalculation.results[2]
        for _, entry in ipairs(one.fields) do if owners[entry.fieldInfo.fieldId] ~= 1 then return false end end
        for _, entry in ipairs(two.fields) do if owners[entry.fieldInfo.fieldId] ~= 2 then return false end end
        return #one.fields == 5 and #two.fields == 2 and one.storage.BARLEY == nil and two.storage.BARLEY == 1000
            and #TaskAnalyzer.tasks == 0"""),
    ("a dedicated server removes finished takeovers of every farm", """
        setDedicated() TaskState.apply("2:harvest:5", 1, "Ben", 42) TaskState.apply("2:harvest:6", 1, "Ben", 42) run(200)
        return TaskState.entries["2:harvest:5"] ~= nil and TaskState.entries["2:harvest:6"] == nil"""),
    ("every farm only receives its own plans", """
        setDedicated() run(130)
        for _, case in ipairs({ { anna, 1 }, { ben, 2 } }) do
            local numEvents = 0
            for _, event in ipairs(case[1].sent) do
                if getmetatable(event).__index == TopCropEvent then
                    numEvents = numEvents + 1
                    for fieldId in string.gmatch(event.text, "(%d+)=") do
                        if owners[tonumber(fieldId)] ~= case[2] then return false end
                    end
                end
            end
            if numEvents == 0 then return false end
        end
        return #spectator.sent == 0"""),
    ("a dedicated server has no rows and no local farm", """
        setDedicated() run(1)
        for section = 1, 5 do
            local rows = FruchtfolgeAdvisor.getSectionRows(section)
            if rows ~= nil and section ~= 5 then return false end
        end
        return FieldAnalyzer.getLocalFarmId() == nil"""),
    ("a spectator sees no data of a farm", """
        setLocalFarm(0) TaskAnalyzer.build()
        return FruchtfolgeAdvisor.getSectionRows(1) == nil and FruchtfolgeAdvisor.getSectionRows(3) == nil
            and #TaskAnalyzer.tasks == 0"""),
    ("a client requests everything again after changing the farm", """
        setClient(1) FarmSync.requestTimer = 100 run(5)
        local first = #toServer.sent
        SoilHealth.states[1] = { health = 10, phase = "empty" } CropPlan.entries[1] = { crop = "WHEAT" }
        TaskState.apply("1:harvest:1", 1, "Anna", 42)
        g_localPlayer.farmId = 2
        g_messageCenter:publish(MessageType.PLAYER_FARM_CHANGED, g_localPlayer)
        return first == 6 and #toServer.sent == 12 and SoilHealth.states[1] == nil and CropPlan.entries[1] == nil
            and next(TaskState.entries) == nil and FarmCalculation.results[1] == nil"""),
    ("the farm change of another player is ignored", """
        setClient(1) local before = #toServer.sent
        g_messageCenter:publish(MessageType.PLAYER_FARM_CHANGED, { farmId = 2 })
        return #toServer.sent == before"""),
    ("sold land takes its soil and fruit along, but not its plan", """
        SoilHealth.states = { [1] = { health = 33, phase = "empty" } } FruitMemory.set(1, "WHEAT")
        CropPlan.set(1, "MAIZE") owners[1] = 2 ben.sent, anna.sent = {}, {}
        g_messageCenter:publish(MessageType.FARMLAND_OWNER_CHANGED, 1, 2, false)
        local soil = ben.sent[1]
        return CropPlan.entries[1] == nil and #soil.entries == 1 and soil.entries[1].health == 33
            and countClass(ben, FruitMemoryEvent) == 1 and #anna.sent == 0"""),
    ("loading a savegame does not remove plans", """
        CropPlan.set(1, "MAIZE") g_messageCenter:publish(MessageType.FARMLAND_OWNER_CHANGED, 1, 1, true)
        return CropPlan.entries[1] ~= nil"""),
    ("a client shows its own choice at once", """
        setClient(1) FarmCalculation.calculate(1) toServer.sent = {} CropPlan.change(2, "BARLEY")
        return getEntry(2).recommendations[1].crop == "BARLEY" and #toServer.sent == 1"""),
    ("a chosen crop stays after the next calculation", """
        FarmCalculation.calculate(1) CropPlan.change(2, "BARLEY") FarmCalculation.calculate(1)
        return getEntry(2).recommendations[1].crop == "BARLEY" and CropPlan.getIsManual(2)"""),
    ("removing the choice brings the recommendation back", """
        FarmCalculation.calculate(1) local before = getEntry(2).recommendations[1].crop
        CropPlan.change(2, "BARLEY") CropPlan.change(2, nil)
        return getEntry(2).recommendations[1].crop == before and not CropPlan.getIsManual(2)"""),
    ("the calculation is spread over several frames", """
        local now = 0 getTimeSec = function() now = now + 0.001 return now end
        FarmCalculation.request(1) local numFrames = 0
        while FarmCalculation.results[1] == nil and numFrames < 1000 do FarmCalculation.update(16) numFrames = numFrames + 1 end
        return numFrames > 10 and numFrames < 1000"""),
    ("spread and direct calculation have the same result", """
        local function keys()
            local out = {}
            for _, task in ipairs(FarmCalculation.results[1].tasks) do out[#out + 1] = task.key .. task.text end
            for _, entry in ipairs(FarmCalculation.results[1].fields) do out[#out + 1] = entry.recommendations[1].crop end
            return table.concat(out, ";")
        end
        FarmCalculation.calculate(1) local direct = keys()
        FarmCalculation.request(1) run(5) return direct == keys()"""),
    ("crops that cannot be sown now stand behind the others", """
        FarmCalculation.calculate(1) local isLate = false
        for _, recommendation in ipairs(getEntry(2).recommendations) do
            if recommendation.nextPeriod == nil and isLate then return false end
            isLate = isLate or recommendation.nextPeriod ~= nil
        end
        return isLate"""),
    ("a field with a growing crop keeps the order", """
        FarmCalculation.calculate(1) CropPlan.reset() FarmCalculation.calculate(1)
        for i, recommendation in ipairs(getEntry(3).recommendations) do if recommendation.rank ~= i then return false end end
        return true"""),
    ("without seasonal growth every crop can be sown in every month", """
        g_currentMission.missionInfo.growthMode = 2
        for period = 1, 12 do
            g_currentMission.environment.currentPeriod = period FarmCalculation.calculate(1)
            for _, entry in ipairs(FarmCalculation.results[1].fields) do
                for i, recommendation in ipairs(entry.recommendations) do
                    if recommendation.nextPeriod ~= nil then return false end
                end
            end
            for _, task in ipairs(FarmCalculation.results[1].tasks) do
                if string.find(task.detail or "", "sowable from", 1, true) then return false end
            end
        end
        return not SowingCalendar.getHasSeasons()"""),
    ("the growth mode can be changed during the game", """
        FarmCalculation.calculate(1) local before = SowingCalendar.getNextPeriod("WHEAT")
        g_currentMission.missionInfo.growthMode = 2 local without = SowingCalendar.getNextPeriod("WHEAT")
        g_currentMission.missionInfo.growthMode = 1
        return before == 7 and without == nil and SowingCalendar.getNextPeriod("WHEAT") == 7"""),
    ("the hint names the month", """
        return SowingCalendar.getNextPeriod("WHEAT") == 7 and SowingCalendar.getNextPeriod("MAIZE") == nil
            and SowingCalendar.getNextPeriod("GRASS") == nil and SowingCalendar.getHint(7) == "sowable from September" """),
    ("the next month can be in the next year", """
        g_currentMission.environment.currentPeriod = 9 return SowingCalendar.getNextPeriod("MAIZE") == 2"""),
    ("a held crop makes room for one that can be sown now", """
        CropPlan.entries[2] = { crop = "WHEAT", isManual = false } FarmCalculation.calculate(1)
        local top = getEntry(2).recommendations[1] return top.crop ~= "WHEAT" and top.nextPeriod == nil"""),
    ("all console commands work", """
        local numCommands = 0
        FieldLedger.getAccount(1, FieldLedger.getCurrentYear()).harvest.WHEAT = 5
        g_localPlayer.getCurrentVehicle = function() return nil end
        g_localPlayer.getPosition = function() return 400, 0, 0 end
        g_inGameMenu = { pageFrames = { {} } }
        for name, command in pairs(commands) do
            local text = command[2][command[1]](command[2], name == "faFeld" and "2" or nil)
            assert(type(text) == "string", name) numCommands = numCommands + 1
        end
        return numCommands == 13"""),
    ("nothing is left after leaving the map", """
        FarmCalculation.calculate(1) FruchtfolgeAdvisor:deleteMap()
        return next(commands) == nil and next(FarmCalculation.results) == nil"""),
]

sys.exit(1 if harness.run_tests(TESTS, lambda: harness.new_game(after=PREPARE)) else 0)

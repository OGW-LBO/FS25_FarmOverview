"""Runs the network events outside the game with a simulated stream.

Usage: py -I tests/test_events.py [path to the mod folder]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness

PREPARE = """
fields, owners = {}, {}
g_fieldManager.getFields = function() return fields end
g_farmlandManager.getFarmlandOwner = function(_, id) return owners[id] or 0 end
addField(46, 2, {}) addField(66, 3, {}) addField(99, 0, {})

CropPlan.entries = { [46] = { crop = "WHEAT" }, [66] = { crop = "CANOLA" } }
FruitMemory.fruits = { ["46"] = "WHEAT", ["66"] = "BARLEY" }
FruitMemory.isLoaded = true

anna = newSender(1, 2, "Anna", false)
admin = newSender(2, 3, "Admin", true)
spectator = newSender(3, 0, "Guest", false)
ben = newSender(4, 2, "Ben", false)
function change(key, status, who) return TaskStateEvent.new(2, { { key = key, status = status, who = who, day = 1 } }) end
"""

TESTS = [
    ("soil data from a client is ignored", """
        SoilHealth.states[7] = { health = 80, phase = "growing" }
        transfer(SoilSyncEvent.new({ { id = 7, health = 0, lastHarvest = "X", phase = "empty" } }), anna)
        return SoilHealth.states[7].health == 80"""),
    ("soil data from the server is applied", """
        transfer(SoilSyncEvent.new({ { id = 7, health = 55, lastHarvest = "", phase = "empty" } }), toServer)
        return SoilHealth.states[7].health == 55"""),
    ("soil request is answered with the own farmlands", """
        SoilHealth.states = { [46] = { health = 1, phase = "empty" }, [66] = { health = 2, phase = "empty" } }
        transfer(SoilSyncEvent.new(), anna)
        return #anna.sent == 1 and #anna.sent[1].entries == 1 and anna.sent[1].entries[1].id == 46"""),
    ("a spectator gets no farm data", """
        for _, class in ipairs({ SoilSyncEvent, FruitMemoryEvent, TopCropEvent }) do transfer(class.new(), spectator) end
        return #spectator.sent == 0"""),
    ("fruit memory from a client is ignored", """
        transfer(FruitMemoryEvent.new("46=MAIZE", true, true), anna)
        return FruitMemory.get(46) == "WHEAT" and #anna.sent == 0"""),
    ("fruit memory is requested for the own farm and applied", """
        transfer(FruitMemoryEvent.new(), anna) transfer(anna.sent[1], toServer)
        return FruitMemory.get(46) == "WHEAT" and FruitMemory.get(66) == nil"""),
    ("long fruit memory arrives unchanged in chunks", """
        FruitMemory.fruits = {}
        for i = 101, 400 do addField(i, 2, {}) FruitMemory.set(i, "WHEAT") end
        local before = FruitMemory.serialize(2)
        transfer(FruitMemoryEvent.new(), anna)
        for _, event in ipairs(anna.sent) do transfer(event, toServer) end
        return #anna.sent > 1 and FruitMemory.serialize() == before"""),
    ("crop recommendations from a client are ignored", """
        transfer(TopCropEvent.new("46=MAIZE,,,1", true, true), anna) return CropPlan.entries[46].crop == "WHEAT" """),
    ("crop recommendations are requested for the own farm and applied", """
        transfer(TopCropEvent.new(), anna) transfer(anna.sent[1], toServer)
        return CropPlan.entries[46].crop == "WHEAT" and CropPlan.entries[66] == nil"""),
    ("plan for an own field is accepted and sent to the farm", """
        transfer(PlanCropEvent.new(46, "MAIZE"), anna) CropPlan.update(1000)
        return CropPlan.entries[46].crop == "MAIZE" and CropPlan.getIsManual(46) and #anna.sent == 1 and #ben.sent == 1
            and #admin.sent == 0 and #broadcasts == 0"""),
    ("plan for an own field can be removed", """
        CropPlan.set(46, "MAIZE") transfer(PlanCropEvent.new(46, nil), anna) return not CropPlan.getIsManual(46)"""),
    ("plan for a field of another farm is rejected and corrected", """
        transfer(PlanCropEvent.new(66, "MAIZE"), anna)
        return CropPlan.entries[66].crop == "CANOLA" and #anna.sent == 1"""),
    ("plan for an unowned or unknown field is rejected", """
        transfer(PlanCropEvent.new(99, "MAIZE"), anna) transfer(PlanCropEvent.new("abc", "MAIZE"), anna)
        transfer(PlanCropEvent.new(99, "MAIZE"), spectator) return CropPlan.entries[99] == nil"""),
    ("plan with an unknown, unsowable or forged crop is rejected", """
        for _, crop in ipairs({ "NOPE", "MEADOW", "wheat", "WHEAT,,,1;66=MAIZE" }) do
            transfer(PlanCropEvent.new(46, crop), anna)
        end
        return CropPlan.entries[46].crop == "WHEAT" and not CropPlan.getIsManual(46)"""),
    ("task takeover uses the name and day of the server", """
        transfer(change("2:sow:46", 1, "Somebody"), anna)
        local entry = TaskState.entries["2:sow:46"]
        return entry ~= nil and entry.who == "Anna" and entry.day == 42 and #anna.sent == 1 and #ben.sent == 1 and #admin.sent == 0"""),
    ("own task can be released", """
        TaskState.apply("2:sow:46", 1, "Anna", 1); transfer(change("2:sow:46", 0, ""), anna)
        return TaskState.entries["2:sow:46"] == nil and #ben.sent == 1"""),
    ("task of another farm cannot be taken or released", """
        TaskState.apply("3:sow:66", 1, "Admin", 1)
        transfer(change("3:sow:66", 0, ""), anna); transfer(change("3:plow:66", 1, "Anna"), anna)
        return TaskState.entries["3:sow:66"] ~= nil and TaskState.entries["3:plow:66"] == nil and #admin.sent == 0"""),
    ("rejected change returns the valid state", """
        transfer(change("3:sow:66", 0, ""), anna); local afterRelease = #anna.sent
        transfer(change("3:sow:66", 1, ""), anna)
        return afterRelease == 1 and #anna.sent == 2 and anna.sent[2].mode == 1"""),
    ("malformed task keys are rejected", """
        for _, key in ipairs({ "", "2", "2:sow", "2:sow:", "02:sow:46", "2:sow:4\\n6", "2:sow:" .. string.rep("x", 300) }) do
            transfer(change(key, 1, ""), anna)
        end
        return next(TaskState.entries) == nil"""),
    ("object names in task keys are accepted", """
        local key = "2:trough:Kuhstall (gro\\195\\159): S\\195\\188d#3"
        transfer(change(key, 1, ""), anna); return TaskState.entries[key] ~= nil"""),
    ("number of tasks per farm is limited", """
        local items = {}
        for i = 1, 1500 do items[i] = { key = "2:sow:" .. i, status = 1, who = "", day = 0 } end
        transfer(TaskStateEvent.new(2, items), anna)
        local n = 0; for _ in pairs(TaskState.entries) do n = n + 1 end
        return n == 1000"""),
    ("oversized item count is not read", """
        stream = { 2, 2000000000 }; TaskStateEvent.emptyNew():readStream(0, anna); return #anna.sent == 0"""),
    ("complete task state from a client is ignored", """
        TaskState.apply("3:sow:66", 1, "Admin", 1); transfer(TaskStateEvent.new(1, {}), anna)
        return TaskState.entries["3:sow:66"] ~= nil"""),
    ("complete task state from the server is applied", """
        transfer(TaskStateEvent.new(1, { { key = "2:sow:46", status = 1, who = "Ben", day = 5 } }), toServer)
        return TaskState.entries["2:sow:46"].who == "Ben" """),
    ("settings from a player are rejected and corrected", """
        SoilSettings.values.startHealth = 80
        local event = SoilSettingsEvent.new(true); stream = {}
        event:writeStream(0); stream[#stream - 3] = 10
        SoilSettingsEvent.emptyNew():readStream(0, anna)
        return SoilSettings.values.startHealth == 80 and #anna.sent == 1"""),
    ("settings from an admin are limited", """
        stream = {}; SoilSettingsEvent.new(true):writeStream(0)
        local n = #stream; stream[n - 4] = "bogus"; stream[n - 3] = 5000; stream[n - 2] = -1; stream[n] = 0/0
        local scale = SoilSettings.values.healthScale
        SoilSettingsEvent.emptyNew():readStream(0, admin); local cfg = SoilSettings.values
        return cfg.preset == "custom" and cfg.startHealth == 100 and cfg.yieldMin == 0 and cfg.healthScale == scale
            and #broadcasts == 1"""),
    ("settings listener sees the complete values", """
        local seen; SoilSettings.addListener(function() seen = SoilSettings.values.startHealth end)
        stream = {}; SoilSettingsEvent.new(true):writeStream(0); stream[#stream - 3] = 33
        SoilSettingsEvent.emptyNew():readStream(0, toServer); return seen == 33"""),
    ("crop selection from a player is rejected", """
        MapCrops.disabledCrops = {}; stream = { true, "WHEAT" }
        CropSelectionEvent.emptyNew():readStream(0, anna)
        return next(MapCrops.disabledCrops) == nil and #anna.sent == 1"""),
    ("crop selection from an admin keeps known crops only", """
        stream = { true, "WHEAT,NOPE,MAIZE" }; CropSelectionEvent.emptyNew():readStream(0, admin)
        return MapCrops.serializeDisabled() == "MAIZE,WHEAT" and #broadcasts == 1"""),
    ("rejections are logged once per interval", """
        for _ = 1, 50 do transfer(PlanCropEvent.new(66, "MAIZE"), anna) end
        local first = #warnings; g_time = 10001; transfer(PlanCropEvent.new(66, "MAIZE"), anna)
        return first == 1 and #warnings == 2"""),
]

sys.exit(1 if harness.run_tests(TESTS, lambda: harness.new_game(after=PREPARE)) else 0)

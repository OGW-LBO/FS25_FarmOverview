"""Task keys and the cleanup of finished takeovers.

Usage: py -I tests/test_tasks.py [path to the mod folder]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness

# A client has its own unique ids, another language and another order of the object lists.
CLIENT = """
g_server = nil
for _, list in ipairs({ placeables, vehicles }) do
    for _, object in ipairs(list) do object.getUniqueId = function() return "client" .. object.networkId end end
    for i = 1, math.floor(#list / 2) do list[i], list[#list + 1 - i] = list[#list + 1 - i], list[i] end
end
for _, fillType in ipairs(g_fillTypeManager.fillTypes) do fillType.title = "xx " .. fillType.title end
for _, placeable in ipairs(placeables) do
    local getInfos = placeable.getConditionInfos
    if getInfos ~= nil then
        placeable.getConditionInfos = function()
            local infos = getInfos()
            for _, info in ipairs(infos) do info.title = "xx " .. info.title end
            return infos
        end
    end
end
"""
START = "FruchtfolgeAdvisor:loadMap() SoilSettings.isReceived = true FarmCalculation.calculate(1) TaskAnalyzer.build()"
KEYS = """(function()
    local keys = {}
    for _, task in ipairs(TaskAnalyzer.tasks) do table.insert(keys, task.key) end
    table.sort(keys)
    return table.concat(keys, "\\n")
end)()"""

server = harness.new_game(after=START).eval(KEYS).split("\n")
client = harness.new_game(setup=CLIENT, after=START).eval(KEYS).split("\n")
same = server == client
print(("ok    " if same else "FAIL  ") + "server and client use the same %d task keys" % len(server))
if not same:
    print(sorted(set(server) ^ set(client)))

TESTS = [
    ("takeover is removed after the task is missing twice", """
        TaskState.apply("1:harvest:1", 1, "Anna", 42)
        fields[1].state = { ground = 5, fruit = 1, growth = 3 }
        FarmCalculation.calculate(1)
        local afterFirst = TaskState.entries["1:harvest:1"] ~= nil
        FarmCalculation.calculate(1)
        return afterFirst and TaskState.entries["1:harvest:1"] == nil"""),
    ("a client never removes takeovers", """
        TaskState.apply("1:harvest:99", 1, "Anna", 42) g_server = nil
        for _ = 1, 5 do FarmCalculation.calculate(1) end
        return TaskState.entries["1:harvest:99"] ~= nil and #toServer.sent == 0"""),
    ("takeover of a sold vehicle is not saved", """
        TaskState.apply("1:repair:n201", 1, "Anna", 42) networkObjects[201] = nil
        return TaskKeys.toSavegame("1:repair:n201") == nil and TaskKeys.toSavegame("1:repair:n202") == "1:repair:vehicle202" """),
    ("two barns with the same name have different tasks", """
        local n = 0
        for _, task in ipairs(TaskAnalyzer.tasks) do if string.find(task.key, ":palletfull:n") then n = n + 1 end end
        return n == 2"""),
    ("a supply group keeps all its keys alive", """
        TaskState.apply("1:low:STRAW", 1, "Anna", 42)
        for _ = 1, 3 do FarmCalculation.calculate(1) end
        return TaskState.entries["1:low:STRAW"] ~= nil"""),
    ("clicking a task takes it over and hands it back", """
        TaskState.cycle("1:harvest:1") local status, who = TaskState.getEffective("1:harvest:1")
        TaskState.cycle("1:harvest:1")
        return status == "taken" and who == "Host" and TaskState.getEffective("1:harvest:1") == "open" """),
]

failed = harness.run_tests(TESTS, lambda: harness.new_game(after=START))
sys.exit(1 if failed or not same else 0)

"""Soil health rating, field ledger and the moment of saving.

Usage: py -I tests/test_soil_and_ledger.py [path to the mod folder]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness

PREPARE = """
FruchtfolgeAdvisor:loadMap()
SoilHealth.isInitialized = true
SoilHealth.states = { [1] = { health = 60, lastHarvest = "CANOLA", prevHarvest = "BARLEY", phase = "harvested", lastChange = 0 } }
state = SoilHealth.states[1]
WHEAT, BARLEY, CANOLA, MAIZE, SOYBEAN = 1, 2, 3, 4, 5
function sow(fruit, times)
    local drill = machineOn(1, { sows = fruit, changedArea = 1000 })
    for _ = 1, times or 1 do SowingMachine.processSowingMachineArea(drill, {}, 16) end
end
function harvest(fruit, times, d)
    local combine = machineOn(1, d)
    for _ = 1, times or 1 do Combine.addCutterArea(combine, 100, 1000, fruit, fruits[fruit].fillType.index) end
end
function nextDay() g_currentMission.environment.currentMonotonicDay = g_currentMission.environment.currentMonotonicDay + 1 end
"""

TESTS = [
    ("sowing the same crop again counts once", """
        sow(WHEAT) local once = state.health sow(WHEAT, 20) return once ~= 60 and state.health == once"""),
    ("changing the crop replaces the rating instead of adding to it", """
        sow(MAIZE) local maize = state.health
        for _ = 1, 10 do sow(WHEAT) sow(MAIZE) end
        return state.health == maize"""),
    ("rest of the old crop does not end the new cycle", """
        sow(WHEAT) nextDay() harvest(CANOLA)
        return state.phase == "growing" and state.lastHarvest == "CANOLA" and state.prevHarvest == "BARLEY" """),
    ("alternating combines shift the previous crops once", """
        sow(WHEAT) nextDay() harvest(WHEAT) harvest(WHEAT)
        return state.lastHarvest == "WHEAT" and state.prevHarvest == "CANOLA" and state.phase == "harvested" """),
    ("same crop two years in a row", """
        sow(CANOLA) nextDay() harvest(CANOLA)
        return state.lastHarvest == "CANOLA" and state.prevHarvest == "CANOLA" """),
    ("growing crop survives saving", """
        sow(WHEAT) local health = state.health
        FSCareerMissionInfo:saveToXMLFile() SoilHealth.states = {} OverviewSettings.load()
        state = SoilHealth.states[1]
        local restored = state.growingCrop == "WHEAT" and math.abs(state.health - health) < 0.06
        sow(WHEAT, 5)
        return restored and math.abs(state.health - health) < 0.06 and state.healthBeforeSowing == 60"""),
    ("changes are sent once per second, not per machine step", """
        local own, other = newSender(1, 1, "Anna", false), newSender(2, 2, "Ben", false)
        sow(WHEAT, 50)
        SoilHealth.update(500) local early = #own.sent
        SoilHealth.update(600)
        return early == 0 and #own.sent == 1 and #other.sent == 0"""),
    ("ledger takes the amount that reached the tank", """
        SoilSettings.values.affectYield = false
        harvest(WHEAT, 1, { threshingScale = 0.75, damage = 0.5 })
        local account = FieldLedger.getAccount(1, FieldLedger.getCurrentYear())
        return math.abs(account.harvest.WHEAT - 675) < 0.01"""),
    ("soil factor is applied once", """
        local factor = SoilHealth.getYieldFactor(60) harvest(WHEAT)
        local account = FieldLedger.getAccount(1, FieldLedger.getCurrentYear())
        return math.abs(account.harvest.WHEAT - 1000 * factor) < 0.01"""),
    ("seed costs include the damage of the machine", """
        local drill = machineOn(1, { sows = WHEAT, changedArea = 1000, damage = 1 })
        SowingMachine.processSowingMachineArea(drill, {}, 16)
        local account = FieldLedger.getAccount(1, FieldLedger.getCurrentYear())
        return math.abs(account.seeds.SEEDS - 0.02 * 1000 * 1.3) < 0.01 and math.abs(account.sownHa - 0.1) < 0.0001"""),
    ("contract work is not booked", """
        local combine = machineOn(7) Combine.addCutterArea(combine, 100, 1000, WHEAT, FT.WHEAT)
        return FieldLedger.accounts[FieldLedger.getCurrentYear()] == nil"""),
    ("year does not jump with the days per month", """
        local before = FieldLedger.getCurrentYear()
        g_currentMission.environment.daysPerPeriod = 3 local same = FieldLedger.getCurrentYear() == before
        g_currentMission.environment.currentYear = g_currentMission.environment.currentYear + 1
        return same and FieldLedger.getCurrentYear() == before + 1"""),
    ("nothing is written outside of saving the game", """
        numFileWrites = 0 FarmCalculation.calculate(1)
        CropPlan.change(2, "WHEAT") SoilSettings.set("enabled", false)
        SoilSettings.publish() CropSelectionEvent.send()
        local before = numFileWrites FSCareerMissionInfo:saveToXMLFile()
        return before == 0 and numFileWrites == 1"""),
]

sys.exit(1 if harness.run_tests(TESTS, lambda: harness.new_game(after=PREPARE)) else 0)

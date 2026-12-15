"""Loads a savegame written by version 1.3.1.2 and compares the result.

Usage: py -I tests/test_savegame.py [path to the mod folder]
"""
import io
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import harness

PATH = "savegame1/fruchtfolgeAdvisor.xml"
with io.open(os.path.join(harness.HERE, "reference_1_3_1_2.json"), encoding="utf-8") as file:
    REFERENCE = json.load(file)

failed = 0


def check(title, condition, note=""):
    global failed
    failed += not condition
    print(("ok    " if condition else "FAIL  ") + title + ("" if condition else " " + str(note)))


def load(save):
    lua = harness.new_game()
    lua.globals().files[PATH] = lua.table_from(save)
    lua.execute("FruchtfolgeAdvisor:loadMap() g_time = 1")
    return lua


def saved(lua):
    lua.execute("FSCareerMissionInfo:saveToXMLFile()")
    return dict(lua.globals().files[PATH].items())


def flat_tasks(save):
    out, index = {}, 0
    while True:
        path = "fruchtfolgeAdvisor.aufgaben.task" + ("(%d)" % index if index else "")
        if path + "#key" not in save:
            return out
        out[save[path + "#key"]] = tuple(save[path + "#" + name] for name in ("status", "who", "day"))
        index += 1


def without_tasks(save):
    return {k: v for k, v in save.items() if ".aufgaben." not in k}


def difference(a, b):
    return {k: (a.get(k), b.get(k)) for k in sorted(set(a) | set(b)) if a.get(k) != b.get(k)}


old = REFERENCE["save"]
ADDED = {"fruchtfolgeAdvisor.feldkonto#yearOffset", "fruchtfolgeAdvisor.bodengesundheit.sown"}

untouched = saved(load(old))
diff = {k: v for k, v in difference(without_tasks(old), without_tasks(untouched)).items() if k not in ADDED}
check("everything is written back unchanged", not diff, diff)
check("takeovers survive without loaded objects", flat_tasks(untouched) == flat_tasks(old), flat_tasks(untouched))

lua = load(old)
lua.execute("for _, farm in ipairs(farms) do FarmCalculation.calculate(farm.farmId) end TaskAnalyzer.build()")
taken = {k: v["who"] for k, v in harness.to_python(lua.globals().TaskState.entries).items()}
for key, who in {"1:harvest:1": "Anna", "2:harvest:5": "Ben", "1:repair:n201": "Anna", "1:food:n101": "Carl",
                 "1:out:n101#MANURE": "Carl", "1:prodfull:n120#19": "Carl", "1:prodstop:n120": "Dora",
                 "1:silofull:n110": "Dora"}.items():
    check("old takeover is found again: " + key, taken.get(key) == who, taken)
twice = saved(load(saved(lua)))
check("second round is identical", not difference(saved(lua), twice), difference(saved(lua), twice))

lua = load(old)
lua.execute("for _ = 1, 3 do FarmCalculation.calculate(1) end")
taken = harness.to_python(lua.globals().TaskState.entries)
check("takeover of a finished task is removed", "1:sellplan:n101" not in taken and "1:repair:n201" in taken, taken)
check("takeover of the other farm stays", "2:harvest:5" in taken, taken)

for name, content in {"without file": {}, "only old plan format": {"fruchtfolgeAdvisor.plan": "2=CANOLA,,MAIZE"}}.items():
    lua = load(content)
    lua.execute("for _, farm in ipairs(farms) do FarmCalculation.calculate(farm.farmId) end TaskAnalyzer.build()")
    check("starts " + name, lua.eval("#TaskAnalyzer.tasks") > 10)

# interface used by FS25_FarmEconomy
lua = load(old)
lua.execute("FarmCalculation.calculate(1)")
section_rows = lua.eval("""function(tab)
    local rows = FruchtfolgeAdvisor.getSectionRows(tab)
    for _, row in ipairs(rows or {}) do if row.stall ~= nil then row.stall = true end end
    return rows
end""")


def texts(rows):
    out = []
    for row in rows or []:
        if row is not None:
            cells = row.get("cells") or [{"t": t} for t in row.get("head", [])] or [{"t": row.get("section", "")}]
            out.append(tuple(c.get("t", "") for c in cells))
    return out


# Intended changes: the name of the hay is translated, crops tell from when on they can be sown,
# the link of a barn has no arrow because the font of the game does not contain it,
# values of barns and herd are exact amounts with the currency.
EXPECTED = {
    ("Cow barn", "20 / 20", "10.8 k", "42 months", "buy animals", "open \u203a"):
        ("Cow barn", "20 / 20", "10840 €", "42 months", "buy animals", "open"),
    ("Cow barn", "5 / 20", "2.5 k", "10 months", "low output 40% - feed better", "open \u203a"):
        ("Cow barn", "5 / 20", "2550 €", "10 months", "low output 40% - feed better", "open"),
    ("Herd value", "", "13.4 k", "", "", ""): ("Herd value", "", "13390 €", "", "", ""),
    ("Heu", "25%", "0 L", "", "", ""): ("Hay", "25%", "0 L", "", "", ""),
    ("+ Field 2: liming > sowing > rest soil", "3 steps", "Field", "Canola", "", ""):
        ("+ Field 2: liming > sowing > rest soil", "3 steps", "Field", "Canola, sowable from August", "", ""),
}
EXPECTED_TASKS = {(2, "field", "Sow field 2", "3.0 ha", "Canola"): (3, "field", "Sow field 2", "3.0 ha", "Canola, sowable from August")}
for tab in (1, 2, 3, 4, 5, 6, 8):
    before, now = texts(REFERENCE["rows"][str(tab)]), texts(harness.to_python(section_rows(tab)))
    before = [EXPECTED.get(row, row) for row in before]
    if tab == 3:  # the ingredients of the ration had no fixed order
        before, now = sorted(before), sorted(now)
    changes = [(a, b) for a, b in zip(before, now) if a != b]
    check("rows of section %d match version 1.3.1.2" % tab, len(before) == len(now) and not changes, changes or (before, now))
lua.execute("TaskAnalyzer.build()")
tasks = harness.to_python(lua.globals().TaskAnalyzer.tasks)
FIELDS = ("prio", "cat", "text", "value", "detail")
check("task list for the farm tablet matches version 1.3.1.2",
      sorted(tuple(t[f] for f in FIELDS) for t in tasks)
      == sorted(EXPECTED_TASKS.get(row, row) for row in (tuple(t[f] for f in FIELDS) for t in REFERENCE["rows"]["tasks"])))
check("task status and colors for the farm tablet", lua.eval("""(function()
    for _, task in ipairs(TaskAnalyzer.tasks) do
        if TaskAnalyzer.statusOf(task) == nil or #TaskAnalyzer.KATEGORIEN[task.cat].col ~= 3 then return false end
    end
    return #TaskAnalyzer.COL.urgent == 3
end)()"""))

print("%d failed" % failed)
sys.exit(1 if failed else 0)

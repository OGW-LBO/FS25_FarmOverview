"""Loads the mod the way modDesc.xml lists it, on top of the simulated game."""
import io
import os
import re
import sys
import xml.etree.ElementTree as ET

from lupa import lua51 as lupa

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..")


def read(path):
    with io.open(path, encoding="utf-8-sig") as file:
        return file.read()


def new_game(root=None, setup="", after=""):
    """Returns a Lua runtime with the simulated game and all scripts of the mod."""
    root = root or ROOT
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(read(os.path.join(HERE, "game_stub.lua")))
    mod_desc = ET.fromstring(read(os.path.join(root, "modDesc.xml")).encode("utf-8"))
    texts = lua.globals().texts
    for node in mod_desc.iter("text"):
        english = node.find("en")
        if node.get("name") and english is not None:
            texts[node.get("name")] = english.text
    if setup:
        lua.execute(setup)
    for node in mod_desc.iter("sourceFile"):
        path = os.path.join(root, node.get("filename"))
        lua.globals().load_chunk = lua.eval("function(code, name) local f, e = loadstring(code, name) if f == nil then error(e) end f() end")
        lua.globals().load_chunk(read(path), "=" + os.path.basename(path))
    lua.execute("TypeManager.validateTypes()")
    if after:
        lua.execute(after)
    return lua


def to_python(value):
    """Turns a Lua table into lists and dicts, functions and recursive objects are dropped."""
    if lupa.lua_type(value) != "table":
        return None if lupa.lua_type(value) == "function" else value
    keys = list(value.keys())
    if keys and all(isinstance(k, int) for k in keys) and sorted(keys) == list(range(1, len(keys) + 1)):
        return [to_python(value[k]) for k in range(1, len(keys) + 1)]
    return {str(k): to_python(value[k]) for k in keys}


def run_tests(tests, prepare):
    """tests: list of (title, Lua code returning true). prepare(code) returns a fresh runtime."""
    failed = 0
    for title, code in tests:
        try:
            ok, note = prepare().execute(code) is True, ""
        except lupa.LuaError as error:
            ok, note = False, " (%s)" % str(error).splitlines()[0]
        failed += not ok
        print(("ok    " if ok else "FAIL  ") + title + note)
    print("%d of %d passed" % (len(tests) - failed, len(tests)))
    return failed

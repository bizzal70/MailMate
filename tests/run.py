"""Runs the addon's tests in real Lua 5.1 against a fake WoW API.

Setup (once):  pip install lupa
Run:           python tests/run.py

The fake API (wow_stub.lua) only proves the addon's own logic. It says
nothing about whether the real client's API behaves the way the stub does.
"""
import pathlib
import sys

import lupa.lua51 as lua51

TESTS = pathlib.Path(__file__).resolve().parent
ADDON = TESTS.parent   # the addon's files sit at the top of the project

lua = lua51.LuaRuntime(unpack_returned_tuples=True)
lua.globals().ADDON_DIR = ADDON.as_posix()
lua.execute((TESTS / "wow_stub.lua").read_text(encoding="utf-8"))
try:
    lua.execute((TESTS / "test_mailmate.lua").read_text(encoding="utf-8"))
    print("test_mailmate.lua: ALL PASSED")
except Exception as error:
    print(f"test_mailmate.lua: ERROR: {error}")
    sys.exit(1)


# Where the controller's D-pad goes (Pad.lua): plain geometry, its own run.
_pad = lua51.LuaRuntime(unpack_returned_tuples=True)
_pad.globals().ADDON_DIR = ADDON.as_posix()
try:
    _pad.execute((TESTS / "test_pad.lua").read_text(encoding="utf-8"))
    print("test_pad.lua: ALL PASSED")
except Exception as error:
    print(f"test_pad.lua: ERROR: {error}")
    sys.exit(1)


# The controller record (PadWatch.lua), the same file in each window addon.
_watch = lua51.LuaRuntime(unpack_returned_tuples=True)
_watch.globals().ADDON_DIR = ADDON.as_posix()
try:
    _watch.execute((TESTS / "test_padwatch.lua").read_text(encoding="utf-8"))
    print("test_padwatch.lua: ALL PASSED")
except Exception as error:
    print(f"test_padwatch.lua: ERROR: {error}")
    sys.exit(1)

# Nothing of the test builds may go out to the public.
for _file in sorted(ADDON.glob("*.lua")):
    _text = _file.read_text(encoding="utf-8")
    if _file.name == "Debug.lua" or any(_word in _text for _word in ("ns.Debug", "bugButton", "saveButton", "Screenshot(")):
        print(f"{_file.name} still has parts of the test builds.")
        sys.exit(1)
if "-test" in (ADDON / "MailMate.toc").read_text(encoding="utf-8"):
    print("The TOC still says it is a test version.")
    sys.exit(1)

# Texture paths in Lua strings need doubled backslashes ("Interface\\Icons\\X").
# Lua drops a single backslash without an error, so the path breaks and the
# texture never draws (ZoomPad 0.2.0-0.2.2 shipped an invisible minimap button
# this way). Fail the run if any addon file has one.
# What the controller's buttons are called and do (PadHints.lua).
_hints = lua51.LuaRuntime(unpack_returned_tuples=True)
_hints.globals().ADDON_DIR = ADDON.as_posix()
try:
    _hints.execute((TESTS / "test_hints.lua").read_text(encoding="utf-8"))
    print("test_hints.lua: ALL PASSED")
except Exception as error:
    print(f"test_hints.lua: ERROR: {error}")
    sys.exit(1)

import re as _re
_single = _re.compile(r'"Interface\\[A-Za-z]')
_broken = []
for _file in sorted(ADDON.rglob("*.lua")):
    if "tests" in _file.relative_to(ADDON).parts:
        continue
    for _n, _line in enumerate(_file.read_text(encoding="utf-8").splitlines(), 1):
        if _single.search(_line):
            _broken.append(f"{_file.relative_to(ADDON)}:{_n}: {_line.strip()}")
if _broken:
    print("Texture paths with single backslashes (write them as \\\\):")
    for _entry in _broken:
        print("  " + _entry)
    sys.exit(1)
print("texture paths: OK")

# Which characters still exist (Roster.lua).
import lupa.lua51 as _lua51
_roster = _lua51.LuaRuntime(unpack_returned_tuples=True)
_roster.globals().ADDON_DIR = pathlib.Path(__file__).resolve().parent.parent.as_posix()
try:
    _roster.execute((pathlib.Path(__file__).resolve().parent / "test_roster.lua").read_text(encoding="utf-8"))
    print("test_roster.lua: ALL PASSED")
except Exception as error:
    print(f"test_roster.lua: ERROR: {error}")
    sys.exit(1)

# The game's addon list groups addons by this line. It has to be spelled the
# same in all of Bizzal's addons, or a second heading appears.
_category = "## Category: Bizzal's Forever Toolkit"
_toc = next(ADDON.glob("*.toc"))
if _toc.read_text(encoding="utf-8").splitlines().count(_category) != 1:
    print(f"{_toc.name}: needs this line, once: {_category}")
    sys.exit(1)
print("addon list category: OK")

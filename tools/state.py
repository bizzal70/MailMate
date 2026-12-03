"""The test builds' notes (Debug.lua), as a report to read.

    python tools/state.py <MailMate.lua saved data> <report.md>

Needs lupa, as the tests do. The saved data is the game's own file, read in
a Lua with nothing in it but tables.
"""
import datetime
import pathlib
import sys

import lupa.lua51 as lua51

SCREENS = {"3440x1440": "PC", "1920x1200": "Legion Go", "2560x1600": "Legion Go", "1200x1920": "Legion Go"}
WANTED = ["open the window", "tab inbox", "tab send", "tab quick", "tab alts", "LB and RB tabs", "back with B", "read a mail", "take one thing",
          "take the gold from one", "take everything", "take the gold", "reply", "send back", "delete", "choose who", "put on the mail", "press Send",
          "send things", "send gold", "send C.O.D.", "send a letter", "quick send", "bank alt", "scroll bar", "swap to the game's window"]


def plain(value):
    if lua51.lua_type(value) == "table":
        return {key: plain(item) for key, item in value.items()}
    return value


def when(stamp):
    return datetime.datetime.fromtimestamp(stamp).strftime("%b %d %H:%M") if stamp else "?"


def main(source, target):
    lua = lua51.LuaRuntime(unpack_returned_tuples=True, register_eval=False, register_builtins=False)
    load = lua.eval("function(text) local f = assert(loadstring(text)); local env = {}; setfenv(f, env); f(); return env.MailMateDB end")
    db = plain(load(pathlib.Path(source).read_text(encoding="utf-8")))
    state, log = db.get("debugState") or {}, list((db.get("debugLog") or {}).values())
    out = ["# MailMate test state", "", f"Saved data from {when(pathlib.Path(source).stat().st_mtime)}; {len(log)} notes.", ""]
    devices = {}
    for screen, device in state.items():
        devices[f"{SCREENS.get(screen, 'Unknown')} {screen}"] = device
    if not devices:
        out.append("No test build has saved anything yet.")
    for name, device in devices.items():
        out += [f"## {name}", "", f"Last seen {when(device.get('seen'))} on {device.get('version')}; controller UI {device.get('controllerUI')}; "
                f"UI scale {device.get('uiScale')}; size {device.get('size')} ({'large' if device.get('roomy') else 'small'} rows).", "",
                "| Feature | Input | Worked | Failed | Last | Version |", "|---|---|---|---|---|---|"]
        features = device.get("features") or {}
        used = set()
        for key, entry in sorted(features.items()):
            feature, _, how = key.rpartition(" / ")
            used.add(feature)
            bad = entry.get("bad") or 0
            why = f" ({entry['lastBad']})" if entry.get("lastBad") else ""
            out.append(f"| {feature} | {how} | {entry.get('ok', 0)} | {bad}{why} | {when(entry.get('last'))} | {entry.get('version')} |")
        missing = [feature for feature in WANTED if feature not in used]
        out += ["", "Not tried yet: " + (", ".join(missing) if missing else "nothing, all tried"), ""]
        marks = list((device.get("marks") or {}).values())
        if marks:
            out += ["Bugs marked:", ""] + [f"- {when(m.get('at'))}, {m.get('version')}, tab {m.get('tab')}: {m.get('words') or '(no words; see the screenshot)'}" for m in marks] + [""]
    counts = {}
    for line in log:
        kind = line.split(" | ")[0].split(" ", 2)[-1]
        counts[kind] = counts.get(kind, 0) + 1
    out += ["## What the notes hold", "", ", ".join(f"{kind} {n}" for kind, n in sorted(counts.items(), key=lambda kv: -kv[1])), ""]
    pathlib.Path(target).with_name("MailMate Test Log.txt").write_text("\n".join(map(str, log)), encoding="utf-8")
    trouble = [line for line in log if any(f" {word}" in line for word in ("error |", "slow |", "stutter |", "overlaps |", "cut short |", "outside |", "said (bad) |", "marked:", "audit failed"))
               or "BLOCKED" in line or "FORBIDDEN" in line or "DROPPED" in line]
    out += ["## Trouble in the notes", ""] + ([f"- `{line}`" for line in trouble[-80:]] or ["None."])
    out += ["", "## Blocked calls", ""] + ([f"- {list(entry.values())}" for entry in (db.get("blocked") or {}).values()] or ["None."])
    errors = [entry for entry in (db.get("errorLog") or {}).values()]
    out += ["", "## Errors", ""] + ([f"- {entry}" for entry in errors] or ["None."])
    out += ["", "## Last 60 notes", "", "```"] + [str(line) for line in log[-60:]] + ["```", ""]
    pathlib.Path(target).write_text("\n".join(out), encoding="utf-8")
    print(f"{target}: {len(devices)} devices, {len(log)} notes, {len(trouble)} to look at")


main(*sys.argv[1:3])

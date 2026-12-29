-- Roster.lua by itself: which characters still exist, and nothing kept of the
-- ones that don't. The same file in each addon that has it.
local now, today, account = 100, 1800000000, {}
GetTime = function() return now end
time = function() return today + now end
local me, faction, name = "Player-7-0001", "Horde", "Mine Wolf"
UnitGUID = function() return me end
UnitFactionGroup = function() return faction end
GetUnitName = function() return name end
Enum = { AutoCompleteEntryFlag = { AccountCharacter = 128 } }
C_AutoComplete = { IsRecognizedName = function(full) return account[full] == true end, GetAutoCompleteResults = function() return {} end }
local passed = 0
local function check(ok, what) if not ok then error("CHECK FAILED: " .. what, 2) end passed = passed + 1 end
local ns, db
local function Login() ns = {}; now = now + 1000; assert(loadfile(ADDON_DIR .. "/Roster.lua"))("Test", ns) end
local function Play(who, full) me, name = who, full; ns.KeepRoster(db, "chars") end
local function Check(seconds) now = now + seconds; ns.KeepRoster(db, "chars") end

-- Each one played once, then one of them deleted. No other addon installed.
db = { chars = { ["Player-7-0001"] = {}, ["Player-7-0002"] = {}, ["Player-7-0003"] = {} } }
Login(); Play("Player-7-0002", "Second Wolf"); Play("Player-7-0003", "Third Wolf"); Play("Player-7-0001", "Mine Wolf")
account = { ["Mine Wolf"] = true, ["Third Wolf"] = true }
Login(); Check(10); Check(6)
check(db.absent["Player-7-0002"] and db.chars["Player-7-0002"], "marked, nothing lost yet")
account["Second Wolf"] = true
Check(64)
check(not db.absent["Player-7-0002"] and db.chars["Player-7-0002"], "a name that came late: nothing lost")
account["Second Wolf"] = nil
Login(); Check(10); Check(6); Check(64)
check(db.chars["Player-7-0002"] == nil and db.roster["Player-7-0002"] == nil, "deleted: nothing is kept of them")
check(db.chars["Player-7-0001"] and db.chars["Player-7-0003"], "the others keep theirs")
-- The names haven't arrived at the next login: nobody else is lost.
account = {}
Login(); Check(10); Check(6); Check(64); Check(600)
check(db.chars["Player-7-0003"] and not db.absent["Player-7-0003"], "a login without any names: nobody is lost")
-- Logging out in between: what was marked is looked at afresh, for a minute.
account = { ["Mine Wolf"] = true, ["Other Wolf"] = true }
Play("Player-7-0004", "Other Wolf"); db.chars["Player-7-0004"] = {}; Play("Player-7-0001", "Mine Wolf")
Login(); Check(10); Check(6)
check(db.absent["Player-7-0003"], "marked just before logging out")
Login(); Check(10)
check(db.chars["Player-7-0003"], "not erased as soon as the next login")
account["Third Wolf"] = true
Check(6)
check(not db.absent["Player-7-0003"] and db.chars["Player-7-0003"], "so a late name still brings them back")
-- The other faction is not judged from here.
db.roster["Player-7-0009"] = { fullName = "Foe Wolf", faction = "Alliance", seen = 1 }
db.chars["Player-7-0009"] = {}
Check(10); Check(100)
check(db.chars["Player-7-0009"], "the other faction's are left alone")
-- Another addon's note counts, unless they were played since.
MailMateDB = { absent = { ["Player-7-0009"] = time() }, chars = {} }
Check(1); Check(61)
check(db.chars["Player-7-0009"] == nil, "found out by another addon: erased here too")
JunkMateDB = { forgotten = { ["Player-7-0004"] = 500 }, chars = { ["Player-7-0004"] = { seen = 600 } } }
Check(1); Check(61)
check(db.chars["Player-7-0004"], "removed once but played since: kept")
JunkMateDB, MailMateDB = nil, nil
-- Everything that names them, in lists of any shape.
db = { absent = { X = 1, ["Player-7-0005"] = time() }, mailTo = { ["Player-7-0003"] = "Player-7-0005" }, bankAlt = { side = "Player-7-0005" },
    sent = { side = { { to = "Player-7-0005" }, { to = "Player-7-0003", from = "Player-7-0005" } } }, chars = { ["Player-7-0005"] = {}, ["Player-7-0003"] = {} } }
Login(); ns.EraseGone(db, { "chars", "mailTo", "bankAlt", "sent", "missing" }); now = now + 61
check(#ns.EraseGone(db, { "chars", "mailTo", "bankAlt", "sent", "missing" }) == 1, "says who was erased")
check(next(db.mailTo) == nil and next(db.bankAlt) == nil and #db.sent.side == 1 and db.sent.side[1].from == nil and db.chars["Player-7-0005"] == nil and db.chars["Player-7-0003"],
    "out of every list, and only them")
now = now + 61
check(#ns.EraseGone(db, { "chars" }) == 0, "once")
now = now + 31 * 86400
ns.EraseGone(db, { "chars" })
check(next(db.absent) == nil, "a month later the number goes too")
-- A small account: one other character. The game never names the one you play.
C_AutoComplete = { IsRecognizedName = function(full) return account[full] == true and full ~= name end, GetAutoCompleteResults = function() return {} end }
local function Small() return { chars = { ["Player-7-0001"] = {}, ["Player-7-0003"] = {} }, roster = { ["Player-7-0003"] = { fullName = "Third Wolf", faction = "Horde", seen = 1 } } } end
me, name, db, account = "Player-7-0001", "Mine Wolf", Small(), { ["Mine Wolf"] = true }
Login(); Check(10); Check(6); Check(64); now = now + 90000; Login(); Check(10); Check(64); Check(64)
check(db.chars["Player-7-0003"], "small: never known to the game: can't tell, so nobody is lost")
account["Third Wolf"] = true
Login(); Check(10)
account["Third Wolf"] = nil
Login(); Check(10); Check(6); Check(64); Check(600)
check(db.chars["Player-7-0003"] and not db.absent["Player-7-0003"], "small: one bad evening for the game: nobody is lost")
now = now + 90000; Login(); Check(10); Check(6)
check(not db.absent["Player-7-0003"], "small: the next day, not in seconds")
Check(64); Check(10); Check(61)
check(db.chars["Player-7-0003"] == nil and db.known["Player-7-0003"] == nil, "small: still unknown the next day: deleted, nothing kept")
-- Known again in between: counted from the start.
db, account = Small(), { ["Third Wolf"] = true }
Login(); Check(10); account = {}; Login(); Check(10); Check(64)
account["Third Wolf"] = true; now = now + 90000; Login(); Check(10); account = {}; Check(6); Check(64); Check(64)
check(db.chars["Player-7-0003"], "small: known in between: counted from the start")
-- Three others and the game knows none of them all day: its fault, not theirs.
db = Small(); db.known = {}
for i = 3, 5 do local key = "Player-7-000" .. i; db.chars[key], db.known[key], db.roster[key] = {}, true, { fullName = i .. " Wolf", faction = "Horde", seen = 1 } end
Login(); Check(10); now = now + 90000; Login(); Check(10); Check(64); Check(64); Check(64)
check(db.chars["Player-7-0003"] and db.chars["Player-7-0004"] and db.chars["Player-7-0005"], "none of several known, for days: nobody is lost")
-- A client that can't answer.
C_AutoComplete = nil
db = { chars = { ["Player-7-0003"] = {} }, roster = { ["Player-7-0003"] = { fullName = "Third Wolf", faction = "Horde", seen = 1 } } }
Login(); Check(10); Check(6); Check(64); Check(600)
check(db.chars["Player-7-0003"], "a game that can't say: nobody is lost")
print(("roster checks passed: %d"):format(passed))

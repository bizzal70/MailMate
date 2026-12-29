local _, ns = ...

-- Which of your characters still exist (the same file in AltGlance,
-- AuctionMate, BagMate, GatherLog, JunkMate, MailMate and TalentMate, so each
-- works on its own). The
-- game sends no word when a character is deleted, but it does know the names
-- on your account: they are what its own Send Mail box offers as you type
-- (C_AutoComplete, the AccountCharacter flag).
--
-- One "no" is not trusted: the names may not have arrived yet, or this client
-- may not give them. A character only counts as gone when the game said no
-- twice, five seconds or more apart, and knows at least as many of the others
-- as it doesn't. With only one or two others that can never be so. Then only
-- somebody the game did know before counts (it never names the one you're
-- playing, seen 28 Dec 2026): no for a minute when it knows another of yours,
-- and no on a later day too when it knows nobody, as that can be its fault.

local TWICE, SLOWLY, ERASE, DAY, FEW = 5, 60, 60, 86400, 2
local function Usable(value) return value ~= nil and not (issecretvalue and issecretvalue(value)) end
local firstNo = {}   -- character key -> when the game first didn't know them

-- Whether a name is on this account: true, false, or nil (can't tell).
-- `short`: only the first name is known, so anybody called that will do.
function ns.OnAccount(full, short)
    local flag = type(Enum) == "table" and type(Enum.AutoCompleteEntryFlag) == "table" and Enum.AutoCompleteEntryFlag.AccountCharacter
    if type(C_AutoComplete) ~= "table" or type(flag) ~= "number" or type(full) ~= "string" or full == "" then return nil end
    local answered = false
    if C_AutoComplete.IsRecognizedName then
        local ok, known = pcall(C_AutoComplete.IsRecognizedName, full, flag, 0)
        if ok and Usable(known) and type(known) == "boolean" then
            if known then return true end
            answered = not short
        end
    end
    if C_AutoComplete.GetAutoCompleteResults then
        local ok, list = pcall(C_AutoComplete.GetAutoCompleteResults, full, 20, #full, true, flag, 0)
        if ok and Usable(list) and type(list) == "table" then
            answered = true
            local wanted = full:lower()
            for _, result in ipairs(list) do
                local name = type(result) == "table" and result.name
                -- A realm may follow the name, after a hyphen.
                name = Usable(name) and type(name) == "string" and name:gsub("%-.*$", ""):lower()
                if name and (name == wanted or (short and name:sub(1, #wanted + 1) == wanted .. " ")) then return true end
            end
        end
    end
    if answered then return false end
    return nil
end

-- people = { { key, fullName, short }, ... }, all on this realm and faction
-- and not the character being played. `notes` (saved: db.known) keeps, for each
-- key, true while the game knows them, and when it first didn't after that.
-- Returns the ones that are gone, how many the game knows and how many not.
function ns.GoneFromAccount(people, notes)
    local known, unknown, gone = 0, {}, {}
    for _, one in ipairs(people) do
        local on = ns.OnAccount(one.fullName, one.short)
        if on then
            known = known + 1
            firstNo[one.key], notes[one.key] = nil, true
        elseif on == false then
            unknown[#unknown + 1] = one
        end
    end
    local most = known > 0 and #unknown <= known
    for _, one in ipairs(unknown) do
        local was = notes[one.key]
        if was == true then was = time(); notes[one.key] = was end
        local wait
        if most then wait = TWICE
        elseif was and known > 0 then wait = SLOWLY
        elseif was and #unknown <= FEW and time() - was >= DAY then wait = SLOWLY end
        local first = firstNo[one.key]
        if not wait then
            firstNo[one.key] = nil   -- not to be believed now: doesn't count as the first
        elseif not first then
            firstNo[one.key] = GetTime()
        elseif GetTime() - first >= wait then
            gone[#gone + 1] = one
            firstNo[one.key], notes[one.key] = nil, nil   -- back one day: counted from the start again
        end
    end
    return gone, known, #unknown
end

-- Now, and again when a "no" may be believed.
function ns.AskAccount(check)
    check()
    if C_Timer and C_Timer.After then
        C_Timer.After(6, check)
        C_Timer.After(70, check)
    end
end

-- Brings a list up to date. people: as above with { seen, keep, aside }:
-- `keep` = never taken off by itself, `aside` = taken off before. `absent`
-- ({ [key] = when }) is changed: deleted ones go in, ones the game knows
-- again come out. `notes`: see ns.GoneFromAccount. True when somebody went or
-- came back, and what the game said, to be saved for a report.
function ns.SweepAccount(mine, people, absent, notes)
    local changed, newest, ask = false, {}, {}
    if mine then newest[mine] = math.huge end
    for _, one in ipairs(people) do
        if not one.aside and not one.short then newest[one.fullName] = math.max(newest[one.fullName] or 0, one.seen or 0) end
        if not one.aside and not one.keep then ask[#ask + 1] = one end
    end
    for _, one in ipairs(people) do
        if one.aside and not one.short and not newest[one.fullName] and ns.OnAccount(one.fullName) then
            absent[one.key], changed = nil, true
        end
    end
    local gone, known, unknown = ns.GoneFromAccount(ask, notes)
    for _, one in ipairs(gone) do absent[one.key], changed = time(), true end
    -- Deleted and made again under the same name: only the newer one is real.
    for _, one in ipairs(ask) do
        if not one.short and (one.seen or 0) < newest[one.fullName] then absent[one.key], changed = time(), true end
    end
    return changed, { at = time(), known = known, unknown = unknown }
end

----------------------------------------------------------------------------
-- Nothing is kept of a deleted character
----------------------------------------------------------------------------

local SISTERS = { "AltGlanceDB", "AuctionMateDB", "BagMateDB", "GatherLogDB", "JunkMateDB", "MailMateDB", "TalentMateDB" }
local marked = {}   -- character key -> when, this session, they were first seen marked as gone
local done = {}     -- character key -> the note already dealt with

local function Table(value) return type(value) == "table" and value or {} end

-- Out of one table: their own entry, entries that name them, mail to them.
local function Clean(list, key, deep)
    if type(list) ~= "table" then return end
    list[key] = nil
    for index = #list, 1, -1 do
        local value = list[index]
        if value == key or (type(value) == "table" and value.to == key) then table.remove(list, index) end
    end
    for name, value in pairs(list) do
        if value == key then
            list[name] = nil
        elseif type(value) == "table" then
            if value.from == key then value.from = nil end
            if deep then Clean(value, key) end
        end
    end
end

-- Erases what `db` keeps of characters taken off as deleted (or removed by
-- hand), here or in one of these addons, and not played since. `fields`: the
-- parts of db that hold characters. It waits a minute of play first: a name
-- that arrives late brings them back (ns.SweepAccount) with nothing lost.
-- Only their number and the day stay, for a month, so another addon's old
-- note can't bring them back. Returns the keys erased.
function ns.EraseGone(db, fields)
    local me = UnitGUID and UnitGUID("player")
    local server = Usable(me) and type(me) == "string" and me:match("^Player%-(%d+)%-")
    local erased, notes = {}, {}
    if type(db) ~= "table" or not server then return erased end
    local function Notes(from)
        for _, field in ipairs({ "forgotten", "absent" }) do
            for key, when in pairs(Table(from[field])) do
                if type(key) == "string" and tonumber(when) then notes[key] = math.max(notes[key] or 0, tonumber(when)) end
            end
        end
    end
    Notes(db)
    for _, name in ipairs(SISTERS) do Notes(Table(_G[name])) end
    local function Seen(key)
        local seen = tonumber(Table(Table(db.chars)[key]).seen) or 0
        for _, name in ipairs(SISTERS) do seen = math.max(seen, tonumber(Table(Table(Table(_G[name]).chars)[key]).seen) or 0) end
        return seen
    end
    for key in pairs(marked) do if not notes[key] then marked[key] = nil end end
    for key, when in pairs(notes) do
        if key == me or key:match("^Player%-(%d+)%-") ~= server or Seen(key) > when then
            marked[key] = nil
        elseif not marked[key] then
            marked[key] = GetTime()
        elseif done[key] ~= when and GetTime() - marked[key] >= ERASE then
            done[key] = when
            for _, field in ipairs(fields) do Clean(db[field], key, true) end
            Clean(db.known, key)
            erased[#erased + 1] = key
        end
    end
    for _, field in ipairs({ "forgotten", "absent" }) do
        for key, when in pairs(Table(db[field])) do
            if time() - (tonumber(when) or 0) > 30 * 86400 then db[field][key] = nil end
        end
    end
    return erased
end

-- For an addon that shows no list of characters but keeps something for each
-- (`field`): notes who you play, and does all of the above.
function ns.KeepRoster(db, field)
    local me = UnitGUID and UnitGUID("player")
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if type(db) ~= "table" or not (Usable(me) and type(me) == "string" and Usable(faction)) then return end
    local server = me:match("^Player%-(%d+)%-")
    if not server then return end
    db.roster, db.absent, db.known = Table(db.roster), Table(db.absent), Table(db.known)
    local ok, full = pcall(GetUnitName or function() end, "player", true)
    full = ok and Usable(full) and type(full) == "string" and full ~= "" and full or nil
    local own = Table(db.roster[me])
    db.roster[me] = { fullName = full or own.fullName, faction = faction, seen = time(), keep = own.keep or db.absent[me] ~= nil or nil }
    db.absent[me] = nil
    -- Kept since before names were: another of these addons may know them.
    for key in pairs(Table(db[field])) do
        for _, name in ipairs(SISTERS) do
            local other = Table(Table(_G[name]).chars)[key]
            if not db.roster[key] and type(other) == "table" and type(other.fullName) == "string" and other.faction then
                db.roster[key] = { fullName = other.fullName, faction = other.faction, seen = tonumber(other.seen) or 0 }
            end
        end
    end
    local people = {}
    for key, record in pairs(db.roster) do
        if key ~= me and type(key) == "string" and key:match("^Player%-(%d+)%-") == server and type(record) == "table"
                and record.faction == faction and type(record.fullName) == "string" then
            people[#people + 1] = { key = key, fullName = record.fullName, seen = record.seen, keep = record.keep, aside = db.absent[key] ~= nil }
        end
    end
    local _
    _, db.accountCheck = ns.SweepAccount(db.roster[me].fullName, people, db.absent, db.known)
    ns.EraseGone(db, { field, "roster" })
end

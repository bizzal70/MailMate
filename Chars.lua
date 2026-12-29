local _, ns = ...

-- Your characters: who mail can reach from here, who is the bank alt, and
-- what waits in each one's mail.
--
-- Nothing crosses realms or factions: every list here is this realm's (the
-- server number in the character's GUID) and this faction's only. Characters
-- come from MailMate's own records and, when it is installed, AltGlance's.
-- First names are not unique in Forever, so mail only goes to full names.
--
-- Saved: db.chars[guid] = { fullName, faction, classFile, mail = { seen,
-- mails, money, items = { [id] = n }, cod, soonest } }, db.bankAlt[side] =
-- guid or false, db.mailTo[guid] = guid, db.sent[side] = { ... },
-- db.recent[side] = { full names, newest first }.

local Usable = ns.Usable
local KEEP_SENT, KEEP_RECENT = 100, 15

function ns.MyKey()
    local guid = UnitGUID and UnitGUID("player")
    return Usable(guid) and type(guid) == "string" and guid or nil
end

local function Server(key)
    return type(key) == "string" and key:match("^Player%-(%d+)%-") or nil
end

function ns.MyFaction()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    return Usable(faction) and faction or nil
end

-- This realm and faction, as one key.
function ns.Side()
    return (Server(ns.MyKey()) or "?") .. "|" .. (ns.MyFaction() or "?")
end

local function FullName()
    if GetUnitName then
        local ok, text = pcall(GetUnitName, "player", true)
        if ok and Usable(text) and type(text) == "string" and text ~= "" then return text end
    end
    local first, second = UnitName and UnitName("player")
    if Usable(first) and Usable(second) and type(second) == "string" and second ~= "" then return first .. " " .. second end
    return Usable(first) and first or nil
end

function ns.RecordMe()
    local key = ns.MyKey()
    if not (key and ns.db) then return end
    ns.db.chars = type(ns.db.chars) == "table" and ns.db.chars or {}
    local record = ns.db.chars[key] or {}
    ns.db.chars[key] = record
    -- Being played, so not deleted: never taken off by itself again.
    if type(ns.db.absent) == "table" and ns.db.absent[key] then
        ns.db.absent[key] = nil
        record.keep = true
    end
    local _, class = nil, nil
    if UnitClass then _, class = UnitClass("player") end
    record.fullName = FullName() or record.fullName
    record.faction = ns.MyFaction() or record.faction
    record.classFile = Usable(class) and class or record.classFile
    record.seen = time()
    return record
end

local function Glance()
    local chars = type(AltGlanceDB) == "table" and AltGlanceDB.chars
    return type(chars) == "table" and chars or {}
end

-- Whether a character was removed, here or in another of these addons
-- (AltGlance's x, JunkMate's forget) or by ns.CheckAccount, and hasn't been
-- played since.
local function Gone(key, record)
    if key == ns.MyKey() then return false end
    local seen = math.max(tonumber(record.seen) or 0, tonumber(type(record.mail) == "table" and record.mail.seen) or 0,
        tonumber(type(Glance()[key]) == "table" and Glance()[key].seen) or 0)
    local absent = type(ns.db.absent) == "table" and tonumber(ns.db.absent[key])
    if absent and seen <= absent then return true end
    for _, db in ipairs({ ns.db, type(AltGlanceDB) == "table" and AltGlanceDB or {}, type(JunkMateDB) == "table" and JunkMateDB or {} }) do
        local when = type(db.forgotten) == "table" and tonumber(db.forgotten[key])
        if when and seen <= when then return true end
    end
    return false
end

-- What waits in a character's mail, as last known: MailMate's own note, or
-- AltGlance's when that is the newer.
local function MailOf(key)
    local own = ns.db.chars and ns.db.chars[key] and ns.db.chars[key].mail
    local other = Glance()[key]
    local items = type(other) == "table" and type(other.mailItems) == "table" and other.mailItems
    if items and (not own or (tonumber(other.mailSeen) or 0) > (tonumber(own.seen) or 0) + 5) then
        return { items = items, seen = other.mailSeen, part = true }
    end
    return own
end
ns.MailOf = MailOf

-- Your other characters mail can reach from here, by name.
-- The character being played, by the name mail goes to.
function ns.MyFullName()
    local key = ns.MyKey()
    return key and (ns.db and ns.db.chars and ns.db.chars[key] or {}).fullName or FullName()
end

function ns.Characters()
    local me, faction, server = ns.MyKey(), ns.MyFaction(), Server(ns.MyKey())
    local found, list = {}, {}
    if not (me and faction and server and ns.db) then return list end
    local mine = (ns.db.chars and ns.db.chars[me] or {}).fullName or FullName()
    local function Take(key, record)
        if found[key] or key == me or type(record) ~= "table" or Gone(key, record) then return end
        if Server(key) ~= server or record.faction ~= faction then return end
        local full = record.fullName
        if type(full) ~= "string" or full == "" or full == mine then return end
        found[key] = true
        list[#list + 1] = { key = key, fullName = full, classFile = record.classFile, level = record.level, mail = MailOf(key) }
    end
    for key, record in pairs(ns.db.chars or {}) do Take(key, record) end
    for key, record in pairs(Glance()) do Take(key, record) end
    -- Deleted and made again under the same name: only the newer one is real.
    local function Seen(entry)
        return math.max(tonumber((ns.db.chars[entry.key] or {}).seen) or 0, tonumber((Glance()[entry.key] or {}).seen) or 0)
    end
    local newest = {}
    for _, entry in ipairs(list) do
        local other = newest[entry.fullName]
        if not other or Seen(entry) > Seen(other) then newest[entry.fullName] = entry end
    end
    for index = #list, 1, -1 do
        if newest[list[index].fullName] ~= list[index] then table.remove(list, index) end
    end
    table.sort(list, function(a, b) return a.fullName < b.fullName end)
    return list
end

-- What is known of one of your characters, for a tooltip or the strip along
-- the bottom of the window: AltGlance's notes, else the little kept here.
function ns.AboutCharacter(tip, key, name)
    local own, noted = (ns.db.chars or {})[key], Glance()[key]
    own, noted = type(own) == "table" and own or {}, type(noted) == "table" and noted or {}
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[noted.classFile or own.classFile or ""] or {}
    tip:SetText(name or noted.fullName or own.fullName or "?", color.r or 1, color.g or 1, color.b or 1)
    local level = tonumber(noted.level) or tonumber(own.level)
    if level then
        local xp, most = tonumber(noted.xp), tonumber(noted.xpMax)
        tip:AddLine(("Level %d%s%s"):format(level, type(noted.class) == "string" and (" " .. noted.class) or "",
            xp and most and most > 0 and (", %d%% of the way to %d"):format(xp / most * 100, level + 1) or ""), 1, 1, 1)
    end
    if tonumber(noted.money) then tip:AddLine("Has " .. ns.MoneyText(noted.money), 1, 1, 1) end
    local seen = tonumber(noted.seen)
    if type(noted.zone) == "string" and noted.zone ~= "" then
        tip:AddLine("Last in " .. noted.zone .. (seen and (", " .. ns.Ago(seen)) or ""), 0.8, 0.8, 0.8)
    elseif seen then
        tip:AddLine("Last played " .. ns.Ago(seen), 0.8, 0.8, 0.8)
    end
    if tonumber(noted.bagFree) and tonumber(noted.bagTotal) then
        tip:AddLine(("Bags: %d of %d free"):format(noted.bagFree, noted.bagTotal), 0.8, 0.8, 0.8)
    end
    for _, profession in ipairs(type(noted.professions) == "table" and noted.professions or {}) do
        if type(profession) == "table" and type(profession.name) == "string" and tonumber(profession.level) then
            tip:AddLine(profession.name .. " " .. profession.level .. (tonumber(profession.max) and (" / " .. profession.max) or ""), 1, 0.82, 0)
        end
    end
    if next(noted) == nil then tip:AddLine("With the AltGlance addon you'd see their gold, professions and more here.", 0.6, 0.6, 0.6, true) end
end

-- AltGlance may be all that knew the name: kept here for GoneNamed.
local function KeepName(entry)
    ns.db.chars[entry.key] = ns.db.chars[entry.key] or { fullName = entry.fullName, faction = ns.MyFaction(), classFile = entry.classFile }
end

-- Takes a character you no longer have off every list here. Playing them
-- again brings them back.
function ns.Forget(key)
    for _, entry in ipairs(ns.Characters()) do
        if entry.key == key then
            ns.db.forgotten = type(ns.db.forgotten) == "table" and ns.db.forgotten or {}
            ns.db.forgotten[key] = time()
            KeepName(entry)
            return entry.fullName
        end
    end
end

-- Compares your characters with the ones the game says are on the account
-- (Roster.lua): deleted ones leave every list, and ones it knows again come
-- back. True when something changed.
function ns.CheckAccount()
    if not (ns.db and ns.MyKey() and ns.MyFaction()) then return false end
    ns.db.absent = type(ns.db.absent) == "table" and ns.db.absent or {}
    local changed, back, people = false, {}, {}
    for key in pairs(ns.db.absent) do
        local record = ns.db.chars[key]
        if type(record) == "table" and Server(key) == Server(ns.MyKey()) and record.faction == ns.MyFaction()
            and record.fullName ~= ns.MyFullName() and not ns.CharacterNamed(record.fullName) and ns.OnAccount(record.fullName) then back[#back + 1] = key end
    end
    for _, key in ipairs(back) do ns.db.absent[key] = nil; changed = true end
    for _, entry in ipairs(ns.Characters()) do
        if not (ns.db.chars[entry.key] or {}).keep and not (Glance()[entry.key] or {}).keep then people[#people + 1] = entry end
    end
    ns.db.known = type(ns.db.known) == "table" and ns.db.known or {}
    local gone, known, unknown = ns.GoneFromAccount(people, ns.db.known)
    ns.db.accountCheck = { at = time(), known = known, unknown = unknown }
    for _, entry in ipairs(gone) do
        KeepName(entry)
        ns.db.absent[entry.key] = time()
        changed = true
    end
    -- Names sent to before: a removed character's goes too.
    for side, names in pairs(type(ns.db.recent) == "table" and ns.db.recent or {}) do
        if side == ns.Side() then
            for index = #names, 1, -1 do if ns.GoneNamed(names[index]) then table.remove(names, index) end end
        end
    end
    if #ns.EraseGone(ns.db, { "chars", "mailTo", "sent", "bankAlt" }) > 0 then changed = true end
    return changed
end

-- Now, and again once a "no" may be believed. The tabs are drawn again when
-- somebody went or came back.
function ns.CheckAccountSoon()
    local function Check()
        local ok, changed = ns.Try("CheckAccount", ns.CheckAccount)
        if ok and changed and ns.H and ns.H.CharactersChanged then ns.Try("CharactersChanged", ns.H.CharactersChanged) end
    end
    ns.AskAccount(Check)
end

-- Whether a name belongs to a removed character of yours (and not to
-- another one you still have: a deleted name can be used again).
function ns.GoneNamed(name)
    if ns.CharacterNamed(name) then return false end
    for key, record in pairs(ns.db.chars or {}) do
        if type(record.fullName) == "string" and record.fullName:lower() == name:lower()
            and Server(key) == Server(ns.MyKey()) and Gone(key, record) then return true end
    end
    return false
end

function ns.CharacterNamed(name)
    if type(name) ~= "string" then return nil end
    local wanted = name:match("^%s*(.-)%s*$"):gsub("%-[^%-]*$", ""):lower()
    for _, entry in ipairs(ns.Characters()) do
        if entry.fullName:lower() == wanted then return entry end
    end
end

-- Why there is nobody of yours to send to.
function ns.NobodyReason()
    return "Log in to your other characters on this realm and faction once, and they appear here."
end

----------------------------------------------------------------------------
-- The bank alt, and who was sent to last
----------------------------------------------------------------------------

-- The bank alt on this side: an entry of ns.Characters, or nil.
function ns.BankAlt()
    ns.db.bankAlt = type(ns.db.bankAlt) == "table" and ns.db.bankAlt or {}
    local chosen = ns.db.bankAlt[ns.Side()]
    local list = ns.Characters()
    if chosen == nil then
        -- Not chosen here yet: AltGlance's.
        for _, key in pairs(type(AltGlanceDB) == "table" and type(AltGlanceDB.bankAlt) == "table" and AltGlanceDB.bankAlt or {}) do
            for _, entry in ipairs(list) do if entry.key == key then return entry end end
        end
        return nil
    end
    for _, entry in ipairs(list) do if entry.key == chosen then return entry end end
end

function ns.SetBankAlt(key)
    ns.db.bankAlt = type(ns.db.bankAlt) == "table" and ns.db.bankAlt or {}
    ns.db.bankAlt[ns.Side()] = key or false
end

-- The next bank alt in name order, then none, then the first again (the
-- Options row). Returns the new one, or nil for none.
function ns.NextBankAlt()
    local list, bank = ns.Characters(), ns.BankAlt()
    if #list == 0 then return nil end
    local nextOne = list[1]
    if bank then
        nextOne = nil
        for index, entry in ipairs(list) do
            if entry.key == bank.key then nextOne = list[index + 1]; break end
        end
    end
    ns.SetBankAlt(nextOne and nextOne.key or nil)
    return nextOne
end

-- Who Quick send goes to: last chosen, else the bank alt, else the first.
function ns.QuickTarget()
    ns.db.mailTo = type(ns.db.mailTo) == "table" and ns.db.mailTo or {}
    local list = ns.Characters()
    local wanted = ns.db.mailTo[ns.MyKey() or ""]
    for index, entry in ipairs(list) do if entry.key == wanted then return entry, list, index end end
    local bank = ns.BankAlt()
    for index, entry in ipairs(list) do if bank and entry.key == bank.key then return entry, list, index end end
    return list[1], list, 1
end

function ns.SetQuickTarget(key)
    ns.db.mailTo = type(ns.db.mailTo) == "table" and ns.db.mailTo or {}
    ns.db.mailTo[ns.MyKey() or ""] = key
end

----------------------------------------------------------------------------
-- What waits in the mail
----------------------------------------------------------------------------

local function Link(id, link)
    if type(link) ~= "string" then return end
    ns.db.links = type(ns.db.links) == "table" and ns.db.links or {}
    ns.db.links[id] = link
end

-- An item's name, icon and quality, from the game or the links noted.
function ns.ItemFacts(id)
    local name, icon, quality
    if C_Item and C_Item.GetItemInfo then
        local ok, itemName, _, itemQuality = pcall(C_Item.GetItemInfo, id)
        if ok and Usable(itemName) then name, quality = itemName, itemQuality end
    end
    if C_Item and C_Item.GetItemIconByID then
        local ok, texture = pcall(C_Item.GetItemIconByID, id)
        if ok then icon = texture end
    end
    local link = (type(ns.db.links) == "table" and ns.db.links[id])
        or (type(AltGlanceDB) == "table" and type(AltGlanceDB.itemLinks) == "table" and AltGlanceDB.itemLinks[id])
    if not name and type(link) == "string" then name = link:match("%[(.-)%]") end
    return name or ("item " .. tostring(id)), icon, quality
end

-- Notes this character's mailbox, read while it is open.
function ns.ReadMailbox()
    local record = ns.RecordMe()
    if not (record and GetInboxNumItems and GetInboxHeaderInfo) then return end
    local ok, count, total = pcall(GetInboxNumItems)
    if not ok or type(count) ~= "number" then return end
    local mail = { seen = time(), mails = tonumber(total) or count, money = 0, items = {}, cod = 0 }
    for index = 1, count do
        local header = ns.Header(index)
        if header then
            mail.money = mail.money + header.money
            if header.cod > 0 then mail.cod = mail.cod + 1 end
            if header.items > 0 or header.money > 0 then
                local ends = time() + header.days * 86400
                if not mail.soonest or ends < mail.soonest then mail.soonest = ends end
            end
            if header.items > 0 and GetInboxItem then
                for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                    local okItem, _, id, _, n = pcall(GetInboxItem, index, slot)
                    if okItem and type(id) == "number" and type(n) == "number" and Usable(id) and Usable(n) then
                        mail.items[id] = (mail.items[id] or 0) + n
                        if GetInboxItemLink then
                            local okLink, link = pcall(GetInboxItemLink, index, slot)
                            if okLink and Usable(link) then Link(id, link) end
                        end
                    end
                end
            end
        end
    end
    record.mail = mail
end

-- A mail that went: noted in the sent list, and in what waits for one of
-- your own characters.
function ns.NoteSent(letter)
    local side = ns.Side()
    ns.db.sent = type(ns.db.sent) == "table" and ns.db.sent or {}
    ns.db.sent[side] = ns.db.sent[side] or {}
    local sent = ns.db.sent[side]
    sent[#sent + 1] = { at = time(), from = ns.MyKey(), to = letter.to, subject = letter.subject, money = letter.money, cod = letter.cod, items = letter.items }
    while #sent > KEEP_SENT do table.remove(sent, 1) end

    ns.db.recent = type(ns.db.recent) == "table" and ns.db.recent or {}
    local recent = ns.db.recent[side] or {}
    ns.db.recent[side] = recent
    for index = #recent, 1, -1 do if recent[index]:lower() == letter.to:lower() then table.remove(recent, index) end end
    table.insert(recent, 1, letter.to)
    while #recent > KEEP_RECENT do table.remove(recent) end

    local entry = ns.CharacterNamed(letter.to)
    if not entry then return end
    -- Their note as it was last known, plus this.
    local before = MailOf(entry.key)
    -- AltGlance keeps that count, and has counted this mail already.
    if before and before.part then return end
    local chars = ns.db.chars
    chars[entry.key] = chars[entry.key] or { fullName = entry.fullName, faction = ns.MyFaction(), classFile = entry.classFile }
    local mail = { seen = before and before.seen, mails = (before and before.mails or 0) + 1, cod = before and before.cod or 0,
        money = (before and before.money or 0) + (letter.money or 0), soonest = before and before.soonest, items = {}, sent = time() }
    for id, n in pairs(before and before.items or {}) do mail.items[id] = n end
    for _, item in ipairs(letter.items or {}) do mail.items[item.id] = (mail.items[item.id] or 0) + item.count end
    chars[entry.key].mail = mail
end

function ns.SentList()
    local sent = type(ns.db.sent) == "table" and ns.db.sent[ns.Side()] or {}
    local list = {}
    for index = #sent, 1, -1 do list[#list + 1] = sent[index] end
    return list
end

-- Whether mail has gone to this name before.
function ns.SentBefore(name)
    for _, known in ipairs(type(ns.db.recent) == "table" and ns.db.recent[ns.Side()] or {}) do
        if known:lower() == name:lower() then return true end
    end
    return false
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED" }) do pcall(events.RegisterEvent, events, event) end
-- The mailbox changes after every take (Take all takes one at a time):
-- read it once things settle, or at once as it closes.
local readSoon, mailOpen = false, false
events:SetScript("OnEvent", function(_, event)
    if not ns.db then return end
    if event == "MAIL_INBOX_UPDATE" then
        if readSoon then return end
        readSoon = true
        C_Timer.After(0.5, function()
            if not readSoon then return end
            readSoon = false
            if mailOpen then ns.Try("ReadMailbox", ns.ReadMailbox) end
        end)
    elseif event == "MAIL_CLOSED" then
        if readSoon and mailOpen then ns.Try("ReadMailbox", ns.ReadMailbox) end
        readSoon, mailOpen = false, false
    else
        if event == "MAIL_SHOW" then mailOpen = true end
        ns.Try("RecordMe", ns.RecordMe)
    end
end)

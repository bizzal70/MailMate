local addonName, ns = ...

-- The test builds' recorder. NOT for public releases: put a # in front of
-- Debug.lua in the TOC and all of this is gone (nothing else calls it;
-- tests/run.py fails a public version that still lists it).
--
-- Notes what the window does, into db.debugLog in the saved data (written
-- when you log out or /reload): screens and sizes, presses and whether the
-- controller's cursor was on what was pressed, what was asked of the mailbox
-- and how it answered, errors, blocked calls, slow work, and words that
-- don't fit. Never a letter's words; other players' names are blotted out.

local H = ns.H
local KEEP = 8000
local SLOW = 15              -- milliseconds

local held = {}              -- before the saved data is there
local session
local asked                  -- { what, when }: the last look-up out
local padActive = false

-- Other players' names, seen as senders or typed: never noted.
local hidden, shy = {}, {}
local function Hide(name)
    if type(name) ~= "string" or #name < 3 or name == "Unknown" or hidden[name] then return end
    if ns.db and ns.CharacterNamed and ns.CharacterNamed(name) then return end
    hidden[name] = true
    shy[#shy + 1] = name
end
local function Blot(line)
    for _, name in ipairs(shy) do
        local from, to = line:find(name, 1, true)
        while from do
            line = line:sub(1, from - 1) .. "<someone>" .. line:sub(to + 1)
            from, to = line:find(name, from + 9, true)
        end
    end
    return line
end
ns.DebugHide, ns.DebugBlot = Hide, Blot

local unsaved, marked = 0, false   -- notes since the last /reload, and whether a bug was marked
local function Log(kind, ...)
    unsaved = unsaved + 1
    local parts = { kind }
    for index = 1, select("#", ...) do parts[#parts + 1] = tostring((select(index, ...))) end
    local line = Blot(("%s %.2f %s"):format(session or "?", GetTime(), table.concat(parts, " | ")))
    local store = ns.db and ns.db.debugLog
    if type(store) ~= "table" then held[#held + 1] = line; return end
    store[#store + 1] = line
    -- Trimmed a lot at a time, not on every line.
    if #store > KEEP + 1000 then
        local kept = {}
        for index = #store - KEEP + 1, #store do kept[#kept + 1] = store[index] end
        ns.db.debugLog = kept
    end
end
ns.DebugLog = Log

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end
local function Round(value) return type(value) == "number" and math.floor(value * 100 + 0.5) / 100 or value end
local function Clock() return debugprofilestop and debugprofilestop() or 0 end

-- The running state (db.debugState): what has been used, on which screen,
-- by controller or mouse (touch counts as mouse), how often it worked, and
-- in which version. tools/state.py turns it into a report.
local input = "mouse"
local function Version() return tostring(C_AddOns and Safe(C_AddOns.GetAddOnMetadata, addonName, "Version") or "?") end
local function State()
    local state = type(ns.db.debugState) == "table" and ns.db.debugState or {}
    ns.db.debugState = state
    local width, height = Safe(GetPhysicalScreenSize)
    local screen = tostring(width) .. "x" .. tostring(height)
    state[screen] = type(state[screen]) == "table" and state[screen] or { features = {} }
    local device = state[screen]
    device.version, device.seen = Version(), time()
    device.uiScale = Round(Safe(UIParent.GetEffectiveScale, UIParent))
    device.controllerUI = H.PadUI()
    device.size, device.roomy = ns.db.houseSize, H.IsRoomy()
    return device
end
local function Feature(name, bad)
    if not ns.db then return end
    local features = State().features
    local key = name .. " / " .. input
    local entry = features[key] or { ok = 0, bad = 0 }
    features[key] = entry
    if bad then entry.bad, entry.lastBad = entry.bad + 1, type(bad) == "string" and bad or nil else entry.ok = entry.ok + 1 end
    entry.version, entry.last = Version(), time()
end
ns.DebugFeature = Feature

-- What the window looks like now.
local function Snapshot(why)
    local frame = H.Frame()
    local width, height = Safe(GetPhysicalScreenSize)
    Log("state", why, "screen " .. tostring(width) .. "x" .. tostring(height),
        "ui " .. tostring(Round(Safe(UIParent.GetWidth, UIParent))) .. "x" .. tostring(Round(Safe(UIParent.GetHeight, UIParent))),
        "ui scale " .. tostring(Round(Safe(UIParent.GetEffectiveScale, UIParent))),
        "window " .. tostring(Round(frame and Safe(frame.GetWidth, frame))) .. "x" .. tostring(Round(frame and Safe(frame.GetHeight, frame)))
            .. " at scale " .. tostring(Round(frame and Safe(frame.GetScale, frame))),
        "left " .. tostring(Round(frame and Safe(frame.GetLeft, frame))), "top " .. tostring(Round(frame and Safe(frame.GetTop, frame))),
        "fps " .. tostring(Round(Safe(GetFramerate))), "tab " .. tostring(H.Current()), "pad active " .. tostring(padActive), H.Info())
end

-- Words cut short and things outside the window, each once a session.
local told = {}
local function Tell(kind, what, where)
    local key = kind .. what
    if told[key] then return end
    told[key] = true
    Log(kind, where, what)
end
local function Audit()
    local frame = H.Frame()
    if not (frame and frame:IsShown()) then return end
    local left, right = Safe(frame.GetLeft, frame), Safe(frame.GetRight, frame)
    local top, bottom = Safe(frame.GetTop, frame), Safe(frame.GetBottom, frame)
    if not (type(left) == "number" and type(right) == "number" and type(top) == "number" and type(bottom) == "number") then return end
    local tab, seen = tostring(H.Current()), 0
    local function Words(region)
        return region.GetText and Safe(region.GetText, region) or nil
    end
    local function Walk(parent, scrolled)
        seen = seen + 1
        if seen > 2500 then return end
        for _, region in ipairs({ parent:GetRegions() }) do
            if not rawget(parent, "private") and region.IsTruncated and Safe(region.IsVisible, region) and Safe(region.IsTruncated, region) then
                local text = Words(region)
                if type(text) == "string" then Tell("cut short", text, tab .. (H.IsRoomy() and " large" or " small")) end
            end
        end
        for _, child in ipairs({ parent:GetChildren() }) do
            if Safe(child.IsVisible, child) then
                local inScroll = scrolled or Safe(child.GetObjectType, child) == "ScrollFrame"
                local l, r, t, b = Safe(child.GetLeft, child), Safe(child.GetRight, child), Safe(child.GetTop, child), Safe(child.GetBottom, child)
                if not inScroll and type(l) == "number" and type(r) == "number" and type(t) == "number" and type(b) == "number"
                        and (l < left - 1 or r > right + 1 or t > top + 1 or b < bottom - 1) then
                    local label = rawget(child, "label")
                    Tell("outside", label and Words(label) or "a piece", tab)
                end
                Walk(child, inScroll)
            end
        end
    end
    Walk(frame, false)
end
local auditDue = false
local function AuditSoon()
    if auditDue or not (C_Timer and C_Timer.After) then return end
    auditDue = true
    C_Timer.After(0.6, function()
        auditDue = false
        local ok, why = pcall(Audit)
        if not ok then Log("audit failed", why) end
    end)
end

-- Every piece of the addon's work goes through ns.Try: presses, rows, and
-- anything slow or failed.
local Try = ns.Try
function ns.Try(where, fn, ...)
    local press = type(where) == "string" and (where == "row" or where:find("^press "))
    if press then
        local first, second = ...
        local target = where == "row" and second or first
        local cursor = type(SmartNavigation) == "table" and SmartNavigation.currentButton
        -- The game moves its cursor to whatever the mouse is over, so a tap
        -- counts as the mouse whatever the cursor is on.
        input = cursor ~= nil and cursor == target and GetTime() - (ns.debugTapAt or -1) > 1 and "controller" or "mouse"
        local navigation = type(SmartNavigation) == "table" and SmartNavigation.currentButton
        Log(where, where == "row" and type(first) == "table" and (first.name or first.label) or "", "tab " .. tostring(H.Current()),
            input == "controller" and "by controller" or "by mouse or touch")
    end
    local started = Clock()
    local results = { Try(where, fn, ...) }
    local took = Clock() - started
    if took > SLOW then Log("slow", where, ("%.0f ms"):format(took)) end
    if results[1] == false then Log("error", where, results[2]); Feature(tostring(where), tostring(results[2])) end
    if press then
        AuditSoon()
        if ns.DebugPicture then ns.DebugPicture(where, true) end
    end
    return (table.unpack or unpack)(results, 1, 12)
end

local function Wrap(name, after)
    local original = H[name]
    if type(original) ~= "function" then return end
    H[name] = function(...)
        local a, b = original(...)
        pcall(after, ...)
        return a, b
    end
end
Wrap("ShowTab", function(key) Log("tab", key); Feature("tab " .. tostring(key)); AuditSoon() end)
Wrap("Say", function(text, bad) if text and text ~= "" then Log(bad and "said (bad)" or "said", text) end end)
local Header = ns.Header
function ns.Header(index)
    local header = Header(index)
    -- The auction house and Blizzard's own senders aren't people, but their
    -- names say nothing here either.
    if header and not header.what then Hide(header.sender) end
    return header
end
local List = H.List
function H.List(...)
    local list = List(...)
    if list and list.bar then list.bar:HookScript("OnMouseDown", function() input = "mouse"; Feature("scroll bar") end) end
    return list
end
Wrap("ChooseMail", function(mail) Feature("read a mail"); Log("mail", mail.what or "letter", "money " .. mail.money, "items " .. mail.items, "cod " .. mail.cod,
    ("%.1f days"):format(mail.days), mail.canDelete and "can delete" or "returns") end)
Wrap("TakeThing", function(thing) Feature(thing.gold and "take the gold from one" or "take one thing") end)
Wrap("ReplyTo", function() Feature("reply") end)
Wrap("PickForMail", function(thing) Feature(thing.bag and "put on the mail" or "choose who") end)
Wrap("SetTo", function(name) Hide(name) end)
Wrap("ClearSend", function() Feature("start again") end)
Wrap("PressSend", function() Feature("press Send") end)
Wrap("PressQuick", function() Feature("press Quick send") end)
Wrap("QuickDone", function(run) Feature("quick send", run.bad and tostring(run.why) or nil)
    Log("quick send done", "stacks " .. run.stacks, "mails " .. run.mails, "refused " .. run.refused, "gone " .. run.gone, tostring(run.why)) end)
Wrap("SendDone", function(letter) Feature(letter and letter.cod > 0 and "send C.O.D." or letter and letter.money > 0 and "send gold" or letter and #letter.items > 0 and "send things" or "send a letter") end)
Wrap("SendFailed", function(why) Feature("send", tostring(why)) end)
local TakeAll = ns.TakeAll
function ns.TakeAll(goldOnly)
    Feature(goldOnly and "take the gold" or "take everything")
    return TakeAll(goldOnly)
end
local SetBank = ns.SetBankAlt
function ns.SetBankAlt(...) Feature("bank alt"); return SetBank(...) end
local MailChanged = ns.MailChanged
function ns.MailChanged(what, about)
    if what == "taken" then
        Log("taken", tostring(about.why), "items " .. about.items, "mails with gold " .. about.mails, "earned " .. tostring(about.earned), "refused " .. tostring(about.refused), "cod " .. about.cod, "left " .. tostring(about.left))
        Feature("take finished", about.why ~= "done" and tostring(about.why) or nil)
    elseif what ~= "taking" then
        Log("news", what, type(about) == "string" and about or "")
    end
    return MailChanged(what, about)
end
Wrap("PadAttach", function() Log("controller", H.padLog) end)
Wrap("Back", function() input = "controller"; Feature("back with B"); Log("back") end)
Wrap("UseGame", function(yes) Feature(yes and "swap to the game's window" or "swap back"); Log("game's window", yes) end)

-- What is asked of the mailbox. Hooks only watch. SendMail's names and
-- words are left out.
for _, name in ipairs({ "TakeInboxItem", "TakeInboxMoney", "AutoLootMailItem", "DeleteInboxItem", "ReturnInboxItem", "CheckInbox", "CloseMail",
        "ClickSendMailItemButton", "ClearSendMail", "SetSendMailShowing", "SetSendMailMoney", "SetSendMailCOD", "SendMail" }) do
    if hooksecurefunc and type(_G[name]) == "function" then
        pcall(hooksecurefunc, name, function(first, ...)
            local frame = H.Frame()
            if not (frame and frame:IsShown()) then return end
            if name == "SendMail" then
                Hide(first)
                Log("call", name, ns.CharacterNamed(first) and "own character" or "someone", "attached " .. #ns.OnMail(),
                    "money " .. tostring(GetSendMailMoney and Safe(GetSendMailMoney)), "cod " .. tostring(GetSendMailCOD and Safe(GetSendMailCOD)))
            else
                if name == "TakeInboxItem" or name == "TakeInboxMoney" then asked = { name, GetTime() } end
                if name == "ReturnInboxItem" then Feature("send back") elseif name == "DeleteInboxItem" then Feature("delete") end
                local values = {}
                for index = 1, select("#", ...) do values[#values + 1] = tostring((select(index, ...))) end
                Log("call", name, tostring(first), table.concat(values, " "))
            end
        end)
    end
end

-- "Bug" in the header: a screenshot and everything about this moment, for
-- a controller with no keyboard by it.
local bugButton, saveButton
local function Mark(words)
    local state = State()
    state.marks = state.marks or {}
    table.insert(state.marks, { at = time(), version = Version(), tab = H.Current(), words = words and words ~= "" and words or nil })
    while #state.marks > 40 do table.remove(state.marks, 1) end
    marked = true
    Snapshot("marked: " .. (words and words ~= "" and words or "Bug button"))
    told = {}
    pcall(Audit)
    local target = type(SmartNavigation) == "table" and SmartNavigation.currentButton
    local label = type(target) == "table" and (target.label or target.name)
    Log("cursor on", type(label) == "table" and label.GetText and Safe(label.GetText, label) or tostring(label))
    if Screenshot then pcall(Screenshot) end
    H.Say("Noted, with a screenshot. /reload or log out to save the notes.")
end
Wrap("Open", function()
    if not bugButton and H.Frame() and H.sizeButton then
        bugButton = H.Button(H.Frame(), "Bug", 46, function() Mark() end)
        bugButton:SetPoint("RIGHT", H.sizeButton, "LEFT", -6, 0)
        if H.sizeButton.GetFrameLevel then bugButton:SetFrameLevel((tonumber(H.sizeButton:GetFrameLevel()) or 1) + 1) end
        saveButton = H.Button(H.Frame(), "Save", 50, function() ReloadUI() end)
        saveButton:SetPoint("RIGHT", bugButton, "LEFT", -6, 0)
        H.bugButton, H.saveButton = bugButton, saveButton
        saveButton:SetFrameLevel((tonumber(H.sizeButton:GetFrameLevel()) or 1) + 1)
        H.Layout()
    end
    for _, name in ipairs({ "MailMateHousePrev", "MailMateHouseNext" }) do
        local button = _G[name]
        if button and not button.noted then
            button.noted = true
            button:HookScript("OnClick", function() input = "controller"; Feature("LB and RB tabs") end)
        end
    end
    Feature("open the window")
    Snapshot("opened")
    AuditSoon()
end)

-- "Reload now": the notes reach the disk only at a /reload or logging out.
-- It asks on leaving the mailbox with a bug marked or a good few notes,
-- and every ten minutes of play while there are any worth saving. Never in
-- combat, and never over the window (its own Save turns gold instead).
local EVERY, LEAVING, WORTH = 600, 100, 400
local banner, bannerText, nextAsk
local function Due(leaving)
    if marked then return true end
    if leaving then return unsaved >= LEAVING end
    return unsaved >= WORTH and GetTime() >= nextAsk
end
local function HideBanner() if banner then banner:Hide() end end
local function ShowBanner()
    if not banner then
        banner = CreateFrame("Frame", "MailMateReloadBanner", UIParent)
        banner:SetFrameStrata("DIALOG")
        banner:SetSize(460, 92)
        banner:SetPoint("TOP", 0, -90)
        banner:EnableMouse(true)
        ns.Fill(banner, 0.10, 0.07, 0.03, 0.96)
        ns.Outline(banner, 1)
        bannerText = H.Text(banner, "GameFontNormalLarge", "CENTER")
        bannerText:SetPoint("TOPLEFT", 12, -12)
        bannerText:SetPoint("TOPRIGHT", -12, -12)
        -- Sized here: not for the window's sizes to change.
        local reload = H.Button(banner, "Reload now", 180, function() ReloadUI() end, "go")
        reload:SetPoint("BOTTOMRIGHT", banner, "BOTTOM", -4, 10)
        local later = H.Button(banner, "Later", 120, function() nextAsk = GetTime() + EVERY; marked = false; HideBanner() end)
        later:SetPoint("BOTTOMLEFT", banner, "BOTTOM", 4, 10)
    end
    bannerText:SetText(("MailMate test: %d notes to save"):format(unsaved))
    banner:Show()
end
local function AskReload(leaving)
    if not (session and nextAsk) then return end
    local frame = H.Frame()
    local open = frame and frame:IsShown()
    local due = Due(leaving)
    if saveButton then saveButton.label:SetTextColor(1, due and 0.82 or 1, due and 0.2 or 1) end
    if open or (InCombatLockdown and InCombatLockdown()) then HideBanner(); return end
    if due and not (banner and banner:IsShown()) then ShowBanner() end
end
ns.DebugAskReload = AskReload
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(15, function() pcall(AskReload) end) end

local slash = SlashCmdList.MAILMATE
SlashCmdList.MAILMATE = function(text, ...)
    local command, rest = (text or ""):match("^%s*(%S*)%s*(.-)%s*$")
    if command == "bug" then
        Mark(rest)
    elseif command == "log" and rest == "clear" then
        ns.db.debugLog = {}
        ns.Print("The test notes are cleared.")
    elseif command == "log" then
        ns.Print(("%d test notes, saved when you /reload or log out. /mailmate bug <what's wrong> adds one with a screenshot; /mailmate log clear empties them."):format(#ns.db.debugLog))
    else
        return slash(text, ...)
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_FAILED", "MAIL_SUCCESS",
        "MAIL_SEND_INFO_UPDATE", "MAIL_LOCK_SEND_ITEMS", "MAIL_UNLOCK_SEND_ITEMS", "CLOSE_INBOX_ITEM", "UPDATE_PENDING_MAIL", "SEND_MAIL_MONEY_CHANGED",
        "SEND_MAIL_COD_CHANGED", "SECURE_TRANSFER_CONFIRM_SEND_MAIL", "SECURE_TRANSFER_CONFIRM_TAKE_MAIL_MONEY", "SECURE_TRANSFER_CANCEL", "MAIL_OPEN_ALL_CANCELED",
        "GAME_PAD_ACTIVE_CHANGED", "GAME_PAD_CONNECTED", "GAME_PAD_DISCONNECTED", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "PLAYER_REGEN_DISABLED" }) do
    pcall(events.RegisterEvent, events, event)
end
local ANSWERS = { MAIL_SUCCESS = true, MAIL_FAILED = true }
-- What an event says of a feature: its name, and whether it went wrong.
local RESULTS = {
    MAIL_SEND_SUCCESS = { "mail went" }, MAIL_FAILED = { "mail refused", true }, SECURE_TRANSFER_CONFIRM_SEND_MAIL = { "game asks before sending" },
    SECURE_TRANSFER_CONFIRM_TAKE_MAIL_MONEY = { "game asks before taking gold" }, MAIL_LOCK_SEND_ITEMS = { "game asks about a refundable item" },
    ADDON_ACTION_BLOCKED = { "blocked", true }, ADDON_ACTION_FORBIDDEN = { "blocked", true },
}
local function Note(event, first, second)
    if event == "PLAYER_LOGIN" then
        session = date and date("%m%d-%H%M") or "?"
        local old = type(ns.db.debugLog) == "table" and ns.db.debugLog or {}
        ns.db.debugLog = old
        for _, line in ipairs(held) do old[#old + 1] = line end
        held = {}
        local _, _, _, toc = Safe(GetBuildInfo)
        unsaved, marked, nextAsk = 0, false, GetTime() + EVERY
        Log("login", "version " .. tostring(C_AddOns and Safe(C_AddOns.GetAddOnMetadata, addonName, "Version")), "toc " .. tostring(toc),
            "controller on " .. tostring(C_GamePad and Safe(C_GamePad.IsEnabled)), "JunkMate " .. type(JunkMate_MailForAlts), "AltGlance " .. type(AltGlanceDB),
            "other mail addon " .. tostring(ns.OtherMailAddon()), "own characters here " .. #ns.Characters())
        return
    end
    if not session then return end
    if event == "PLAYER_REGEN_DISABLED" then HideBanner() end
    if event == "GAME_PAD_ACTIVE_CHANGED" then padActive = first and true or false end
    -- Away from the mailbox only what's about blocked calls is wanted.
    local frame = H.Frame()
    local blocked = event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN"
    if blocked and first ~= addonName then return end
    if not blocked and event ~= "MAIL_SHOW" and event ~= "MAIL_CLOSED" and not (frame and frame:IsShown()) then return end
    local result = RESULTS[event]
    if result then Feature(result[1], result[2] and (event .. " " .. tostring(blocked and second or first)) or nil) end
    local extra = ""
    if ANSWERS[event] and asked then
        extra = ("%.2f s after %s"):format(GetTime() - asked[2], asked[1])
        asked = nil
    end
    if event == "MAIL_INBOX_UPDATE" then
        local mails, total = ns.Inbox()
        local lines = {}
        for index, mail in ipairs(mails) do
            if index > 12 then break end
            lines[index] = ("%s money %d items %d cod %d %.1fd%s"):format(mail.what or "letter", mail.money, mail.items, mail.cod, mail.days, mail.read and "" or " unread")
        end
        extra = #mails .. " of " .. tostring(total) .. " | " .. table.concat(lines, "; ")
    end
    if event == "MAIL_CLOSED" then
        if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
            Safe(UpdateAddOnMemoryUsage)
            extra = ("memory %.0f KB"):format(tonumber(Safe(GetAddOnMemoryUsage, addonName)) or 0)
        end
    end
    if event == "MAIL_CLOSED" and C_Timer and C_Timer.After then C_Timer.After(1, function() pcall(AskReload, true) end) end
    Log("event " .. event, type(first) == "table" and first.itemID or first, type(second) ~= "table" and second or "", extra)
end
events:SetScript("OnEvent", function(_, event, ...) pcall(Note, event, ...) end)

----------------------------------------------------------------------------
-- Everything, without being asked
----------------------------------------------------------------------------

-- A value in a few words. Never a seller's name: only these fields of a
-- table are read.
local function Brief(value)
    local kind = type(value)
    if kind == "string" then return #value > 160 and value:sub(1, 160) .. "..." or value end
    if kind ~= "table" then return tostring(value) end
    if type(rawget(value, 0)) == "userdata" then
        local label = rawget(value, "label")
        local words = type(label) == "table" and label.GetText and Safe(label.GetText, label)
        return "<" .. tostring(words or Safe(value.GetName, value) or "piece") .. ">"
    end
    local parts = {}
    for _, key in ipairs({ "name", "label", "head", "title", "what", "money", "cod", "items", "days", "read", "gold", "itemID", "id", "bag", "slot", "count", "quality",
            "locked", "on", "kept", "skipped", "mails", "stacks", "refused", "gone", "at", "why", "bad" }) do
        local field = rawget(value, key)
        if field ~= nil and type(field) ~= "table" and type(field) ~= "function" then parts[#parts + 1] = key .. "=" .. tostring(field) end
    end
    if #value > 0 then parts[#parts + 1] = "#" .. #value end
    return "{" .. table.concat(parts, " ") .. "}"
end
local function BriefAll(...)
    local parts = {}
    for index = 1, math.min(8, select("#", ...)) do parts[index] = Brief((select(index, ...))) end
    return table.concat(parts, ", ")
end

-- Every function of the addon's: what it was given and what it gave back,
-- when that differs from the last time. Left out: the building pieces, the
-- ones asked every frame, and this file's own.
local QUIET = {}
for name in ([[Call Text Button Box Panel Fill Outline MoneyText Money Plural Ago Left TextWidth Usable Try Conceal Current Frame Info Armed PadUI IsRoomy OnLayout
    AddView View QualityColor Tip Active OtherMailAddon Wanted HideOthers List Say DebugLog DebugFeature DebugAskReload DebugHide DebugBlot DebugBrief LogError
    ErrorText SetTo People Characters CharacterNamed NoteSent SentBefore SentList SetQuickTarget QuickTarget BankAlt SendNow Run Header Inbox ReplyTo
    ItemFacts BagItems MailOf Side MyKey MyFaction OnMail Postage Sending Running Taking CheckWait InboxDirty SendDirty QuickDirty ReadMailbox RecordMe
    MailChanged Offers Attachments]]):gmatch("%S+") do QUIET[name] = true end
local RATE = 25              -- notes a second from any one function
local function Trace(owner, prefix, name, original)
    local lastIn, lastSecond, inSecond, skipped = nil, 0, 0, 0
    local function Done(signature, started, ...)
        local took = Clock() - started
        local line = signature .. " -> " .. BriefAll(...)
        if line ~= lastIn then
            lastIn = line
            local second = math.floor(GetTime())
            if second ~= lastSecond then
                if skipped > 0 then Log("fn", prefix .. name, skipped .. " more that second") end
                lastSecond, inSecond, skipped = second, 0, 0
            end
            inSecond = inSecond + 1
            if inSecond <= RATE then
                Log("fn", prefix .. name, "(" .. line .. ")", took > 2 and ("%.1f ms"):format(took) or "")
            else
                skipped = skipped + 1
            end
        end
        return ...
    end
    owner[name] = function(...)
        if not session then return original(...) end
        local ok, signature = pcall(BriefAll, ...)
        return Done(ok and signature or "?", Clock(), original(...))
    end
end

-- What the window says, whenever it says something else (names blotted).
local lastScreen
local function ReadScreen()
    local frame = H.Frame()
    if not (frame and frame:IsShown()) then return end
    local words, seen = {}, 0
    local function Walk(parent)
        seen = seen + 1
        if seen > 2500 or #words > 220 then return end
        for _, region in ipairs({ parent:GetRegions() }) do
            if not rawget(parent, "private") and region.GetText and Safe(region.IsVisible, region) then
                local text = Safe(region.GetText, region)
                if type(text) == "string" and text ~= "" then
                    words[#words + 1] = (text:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
                end
            end
        end
        for _, child in ipairs({ parent:GetChildren() }) do if Safe(child.IsVisible, child) then Walk(child) end end
    end
    Walk(frame)
    local all = table.concat(words, " ; "):sub(1, 3500)
    if all ~= lastScreen then lastScreen = all; Log("screen", tostring(H.Current()), all) end
end

-- Other windows over or under this one, each once a session.
local function Overlaps()
    local frame = H.Frame()
    if not (frame and frame:IsShown()) then return end
    local scale = Safe(frame.GetEffectiveScale, frame) or 1
    local l, r, t, b = Safe(frame.GetLeft, frame), Safe(frame.GetRight, frame), Safe(frame.GetTop, frame), Safe(frame.GetBottom, frame)
    if not (l and r and t and b) then return end
    l, r, t, b = l * scale, r * scale, t * scale, b * scale
    for _, other in ipairs({ UIParent:GetChildren() }) do
        local forbidden = other.IsForbidden and Safe(other.IsForbidden, other)
        if other ~= frame and not forbidden and Safe(other.IsVisible, other) then
            local s = Safe(other.GetEffectiveScale, other)
            local ol, oright, ot, ob = Safe(other.GetLeft, other), Safe(other.GetRight, other), Safe(other.GetTop, other), Safe(other.GetBottom, other)
            if type(s) == "number" and type(ol) == "number" and type(oright) == "number" and type(ot) == "number" and type(ob) == "number" then
                local name = Safe(other.GetName, other)
                local wide, high = (oright - ol) * s, (ot - ob) * s
                -- Full-screen holders overlap everything and mean nothing.
                -- Nor do windows under this one, or the game's own cursor and tips.
                local strata = Safe(other.GetFrameStrata, other)
                local under = strata == "BACKGROUND" or strata == "LOW" or strata == "MEDIUM" or strata == "TOOLTIP"
                    or name == "PrivateRaidBossEmoteFrameAnchor"
                if name and not under and wide < 1500 * s and wide > 8 and high > 8 and ol * s < r and oright * s > l and ob * s < t and ot * s > b then
                    Tell("overlaps", name, "strata " .. tostring(Safe(other.GetFrameStrata, other)) .. (" %dx%d"):format(wide, high))
                end
            end
        end
    end
end

-- A picture of every screen and every press, as the user asked: the press's
-- result a moment after it, and a screen once more when it has settled (an
-- answer from the game may take a while). And two as the window opens, to
-- see anything that flashes by.
local shots, shotAt, pressed = 0, 0, 0
local function Shoot(what)
    local frame = H.Frame()
    if not (frame and frame:IsShown()) or GetTime() - shotAt < 0.2 then return end
    shotAt = GetTime()
    Log("screenshot", what)
    pcall(Screenshot)
end
local function Picture(what, settled)
    if not (Screenshot and C_Timer and C_Timer.After) then return end
    -- A press and the screen it opens are one picture.
    if pressed == GetTime() then return end
    pressed = GetTime()
    local of = pressed
    C_Timer.After(0.4, function() Shoot(what) end)
    if settled then
        C_Timer.After(2, function() if pressed == of then Shoot(what .. ", settled") end end)
    end
end
ns.DebugPicture = Picture
local function Trouble(what)
    shots = shots + 1
    if shots > 4 or not (Screenshot and C_Timer and C_Timer.After) then return end
    C_Timer.After(0.3, function() Log("screenshot", what); pcall(Screenshot) end)
end
Wrap("Open", function()
    if not (Screenshot and C_Timer and C_Timer.After) then return end
    Shoot("opening")
    C_Timer.After(0.2, function() Shoot("just opened") end)
end)
Wrap("Back", function() Picture("back with B") end)
Wrap("ShowTab", function(key) Picture("tab " .. tostring(key), true) end)
Wrap("ChooseMail", function() Picture("a mail", true) end)

-- Typing.
local Box = H.Box
function H.Box(parent, width, ...)
    local box = Box(parent, width, ...)
    local function Say(what) return function()
        -- Names and letters aren't noted.
        if box.private then Hide(box:GetText()) end
        Log("box", what, tostring(H.Current()), box.private and (#(box:GetText() or "") .. " letters") or Brief(box:GetText()))
    end end
    box:HookScript("OnEditFocusGained", Say("entered"))
    box:HookScript("OnEditFocusLost", Say("left with"))
    box:HookScript("OnEnterPressed", Say("enter"))
    return box
end

-- Where the time goes when the window opens: how long the game and each addon
-- took, frame by frame, around the opening. Written a second later, so the
-- writing itself isn't counted.
do
    local last, marks, left, startedAt = 0, nil, 0, 0
    local function Top(at)
        local profiler, metrics = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
        if not (profiler and metrics and profiler.GetAddOnMetric and C_AddOns) then return end
        local rows = {}
        for index = 1, C_AddOns.GetNumAddOns() do
            local name = Safe(C_AddOns.GetAddOnInfo, index)
            local took = name and Safe(profiler.GetAddOnMetric, name, metrics.LastTime)
            if type(took) == "number" and took >= 0.5 then rows[#rows + 1] = { name, took } end
        end
        table.sort(rows, function(a, b) return a[2] > b[2] end)
        for index = 1, #rows do rows[index] = ("%s %.1f"):format(rows[index][1], rows[index][2]) end
        marks[#marks + 1] = ("%s addons: %s; all the game %s"):format(at, #rows > 0 and table.concat(rows, ", ", 1, math.min(#rows, 8)) or "none over 0.5",
            tostring(profiler.GetApplicationMetric and Safe(profiler.GetApplicationMetric, metrics.LastTime)))
    end
    local watchTime = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "GOSSIP_SHOW", "GOSSIP_CLOSED", "BANKFRAME_OPENED", "MAIL_SHOW", "AUCTION_HOUSE_SHOW",
            "BANKFRAME_CLOSED", "MAIL_CLOSED", "AUCTION_HOUSE_CLOSED" }) do
        pcall(watchTime.RegisterEvent, watchTime, event)
    end
    watchTime:SetScript("OnEvent", function(_, event)
        if not session then return end
        local now = Clock()
        if not marks then
            marks, left, startedAt = {}, 4, now
            marks[1] = ("%s, %.1f after the last frame"):format(event, now - last)
            C_Timer.After(1, function()
                for _, line in ipairs(marks) do Log("timing", line) end
                marks = nil
            end)
        else
            marks[#marks + 1] = ("%s at %.1f"):format(event, now - startedAt)
        end
    end)
    watchTime:SetScript("OnUpdate", function(_, elapsed)
        local now = Clock()
        if marks and left > 0 then
            left = left - 1
            marks[#marks + 1] = ("frame at %.1f, the one before took %.0f"):format(now - startedAt, elapsed * 1000)
            pcall(Top, "  its")
        end
        last = now
    end)
end

-- Cursor, scrolling, stutters and how the game is running, while it's open.
local watch = CreateFrame("Frame")
local since, beat, screenAt, lastCursor, lastFocus = 0, 0, 0, nil, nil
local function Name(thing)
    if thing == nil then return "nothing" end
    local label = type(thing) == "table" and (rawget(thing, "label") or rawget(thing, "name"))
    local words = type(label) == "table" and label.GetText and Safe(label.GetText, label)
    return tostring(words or (type(thing) == "table" and Safe(thing.GetDebugName, thing)) or "?")
end
local function Watch(elapsed)
    local frame = H.Frame()
    if not (session and frame and frame:IsShown()) then return end
    if elapsed > 0.1 then Log("stutter", ("%.0f ms"):format(elapsed * 1000), tostring(H.Current())) end
    since, beat = since + elapsed, beat + elapsed
    if since < 0.25 then return end
    since = 0
    local cursor = type(SmartNavigation) == "table" and SmartNavigation.currentButton or nil
    if cursor ~= lastCursor then lastCursor = cursor; Log("cursor", Name(cursor)) end
    local focus = GetCurrentKeyBoardFocus and Safe(GetCurrentKeyBoardFocus) or nil
    if focus ~= lastFocus then lastFocus = focus; Log("keyboard in", focus and Name(focus) or "nothing") end
    -- Reading every word costs a little: once a second is plenty.
    if GetTime() - screenAt >= 1 then screenAt = GetTime(); ReadScreen() end
    if beat >= 20 then
        beat = 0
        if UpdateAddOnMemoryUsage then Safe(UpdateAddOnMemoryUsage) end
        Log("running", ("fps %.0f"):format(tonumber(Safe(GetFramerate)) or 0),
            ("memory %.0f KB"):format(GetAddOnMemoryUsage and tonumber(Safe(GetAddOnMemoryUsage, addonName)) or 0),
            "money " .. tostring(GetMoney and Safe(GetMoney)))
        Overlaps()
        AuditSoon()
    end
end
watch:SetScript("OnUpdate", function(_, elapsed) pcall(Watch, elapsed) end)

-- Taps and clicks, what was under them, and how far they slid: shows the
-- ones that hit nothing.
local down
local function Pointer(event, button)
    ns.debugTapAt = GetTime()
    local frame = H.Frame()
    if not (session and frame and frame:IsShown()) then return end
    local x, y = GetCursorPosition()
    if event == "GLOBAL_MOUSE_DOWN" then
        local foci = GetMouseFoci and Safe(GetMouseFoci)
        local under = type(foci) == "table" and foci[1] or nil
        down = { x = x, y = y, at = GetTime(), under = Name(under) }
    elseif down then
        Log("tap", button, "on " .. down.under, ("at %.0f,%.0f"):format(down.x, down.y),
            ("slid %.0f,%.0f in %.2f s"):format(x - down.x, y - down.y, GetTime() - down.at))
        down = nil
    end
end

local more = CreateFrame("Frame")
for _, event in ipairs({ "GLOBAL_MOUSE_DOWN", "GLOBAL_MOUSE_UP", "BAG_UPDATE_DELAYED", "PLAYER_MONEY", "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE",
        "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "CVAR_UPDATE", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "PLAYER_LOGIN" }) do
    pcall(more.RegisterEvent, more, event)
end
local OUTSIDE = { DISPLAY_SIZE_CHANGED = true, UI_SCALE_CHANGED = true }
local function More(event, ...)
    if event == "PLAYER_LOGIN" then
        local settings = {}
        for _, name in ipairs({ "uiScale", "useUiScale", "GamePadEnable", "gxFullscreenResolution", "gxWindowedResolution", "GamePadEmulateClick", "ActionButtonUseKeyDown" }) do
            settings[#settings + 1] = name .. "=" .. tostring(C_CVar and Safe(C_CVar.GetCVar, name))
        end
        Log("settings", table.concat(settings, " "), "language " .. tostring(Safe(GetLocale)))
        local mine = {}
        for key, value in pairs(ns.db) do if type(value) ~= "table" then mine[#mine + 1] = key .. "=" .. tostring(value) end end
        table.sort(mine)
        Log("options", table.concat(mine, " "))
        local names = {}
        for index = 1, tonumber(C_AddOns and Safe(C_AddOns.GetNumAddOns)) or 0 do
            local name = Safe(C_AddOns.GetAddOnInfo, index)
            if name and Safe(C_AddOns.IsAddOnLoaded, index) then names[#names + 1] = name .. " " .. tostring(Safe(C_AddOns.GetAddOnMetadata, index, "Version")) end
        end
        Log("addons", table.concat(names, ", "))
        return
    end
    if event == "GLOBAL_MOUSE_DOWN" or event == "GLOBAL_MOUSE_UP" then Pointer(event, ...); return end
    local frame = H.Frame()
    if event:find("^ADDON_ACTION") then
        if (...) == addonName then Trouble(event) end
        return
    end
    if not OUTSIDE[event] and not (frame and frame:IsShown()) then return end
    Log("event " .. event, BriefAll(...))
end
more:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" or session then pcall(More, event, ...) end
end)

-- Last, so it goes round everything above too.
for name, fn in pairs(H) do if type(fn) == "function" and not QUIET[name] then Trace(H, "H.", name, fn) end end
for name, fn in pairs(ns) do if type(fn) == "function" and not QUIET[name] then Trace(ns, "ns.", name, fn) end end
ns.DebugBrief = Brief

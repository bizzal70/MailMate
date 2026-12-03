local addonName, ns = ...

-- MailMate: a mail window of its own, in place of the game's. This file
-- holds the settings, the shared look and the slash command.

local DEFAULTS = {
    enabled = true,
    -- The window (House.lua); its size: "auto", "compact" or "roomy".
    house = true,
    houseSize = "auto",
    -- Close the bags the game opens with its window.
    hideBags = true,
}
ns.ISSUES = "github.com/bizzal70/MailMate/issues"

function ns.Print(message)
    print("|cffffcc66MailMate|r: " .. message)
end

local function Usable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end
ns.Usable = Usable

-- 12345 copper -> "1g 23s 45c".
function ns.Money(copper)
    copper = math.floor(math.abs(copper or 0) + 0.5)
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. "g" end
    if silver > 0 then parts[#parts + 1] = silver .. "s" end
    if rest > 0 or #parts == 0 then parts[#parts + 1] = rest .. "c" end
    return table.concat(parts, " ")
end

-- Money with the game's coin pictures where it offers them.
function ns.MoneyText(copper)
    local coins = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString
    if coins then
        local ok, text = pcall(coins, math.floor(copper + 0.5))
        if ok and Usable(text) and type(text) == "string" then return text end
    end
    return ns.Money(copper)
end

-- "3 stacks", "1 mail".
function ns.Plural(count, word)
    return ("%d %s%s"):format(count, word, count == 1 and "" or "s")
end

-- "5 min ago".
function ns.Ago(stamp)
    local seconds = math.max(0, time() - (tonumber(stamp) or 0))
    if seconds < 90 then return "just now" end
    if seconds < 5400 then return ("%d min ago"):format(seconds / 60) end
    if seconds < 172800 then return ("%d h ago"):format(seconds / 3600) end
    return ("%d days ago"):format(seconds / 86400)
end

-- How long is left, from a number of days.
function ns.Left(days)
    if days >= 1 then return ns.Plural(math.floor(days), "day") end
    if days * 24 >= 1 then return ns.Plural(math.floor(days * 24), "hour") end
    return ("%d min"):format(math.max(0, math.floor(days * 1440)))
end

----------------------------------------------------------------------------
-- The look shared with the author's other addons
----------------------------------------------------------------------------

local ACCENT_R, ACCENT_G, ACCENT_B = 0.85, 0.63, 0.40

function ns.Fill(frame, r, g, b, a, layer)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a)
    return texture
end

function ns.Outline(frame, alpha)
    local function Edge(point1, point2, isVertical)
        local edge = frame:CreateTexture(nil, "BORDER")
        edge:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, alpha)
        edge:SetPoint(point1)
        edge:SetPoint(point2)
        if isVertical then edge:SetWidth(1) else edge:SetHeight(1) end
    end
    Edge("TOPLEFT", "TOPRIGHT", false)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", false)
    Edge("TOPLEFT", "BOTTOMLEFT", true)
    Edge("TOPRIGHT", "BOTTOMRIGHT", true)
end

-- A label's drawn width, or nil when the game can't say yet.
function ns.TextWidth(label)
    local ok, width = pcall(label.GetStringWidth, label)
    return ok and type(width) == "number" and width > 0 and width or nil
end

-- Another mail window addon takes over the same window: stay out of its way.
function ns.OtherMailAddon()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if not loaded then return nil end
    for _, name in ipairs({ "Postal", "TradeSkillMaster", "BetterMailbox" }) do
        local ok, yes = pcall(loaded, name)
        if ok and yes then return name end
    end
end

function ns.Active()
    return ns.db ~= nil and ns.db.enabled and not ns.OtherMailAddon()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == addonName then
        local newInstall = MailMateDB == nil
        MailMateDB = MailMateDB or {}
        ns.db = MailMateDB
        ns.db.debugLog, ns.db.debugState = nil, nil   -- left by the test versions
        for key, value in pairs(DEFAULTS) do
            if ns.db[key] == nil then ns.db[key] = value end
        end
        if ns.db.welcomed == nil then ns.db.welcomed = not newInstall end
    elseif event == "PLAYER_LOGIN" then
        if not ns.db.welcomed then
            ns.db.welcomed = true
            ns.Print("A clean mail window opens at the mailbox. Type /mailmate for settings.")
        end
    end
end)

SLASH_MAILMATE1 = "/mailmate"
SlashCmdList.MAILMATE = function(message)
    local command = (message or ""):lower():match("^%s*(%S*)")
    if command == "" or command == "options" then
        ns.OpenOptions()
    elseif command == "on" or command == "off" then
        ns.db.enabled = command == "on"
        ns.Print(ns.db.enabled and "On: its window opens at the mailbox." or "Off: the game's mail window opens, until /mailmate on.")
        if ns.mailOpen then ns.H.UseGame(not ns.db.enabled) end
    elseif command == "window" then
        ns.db.house = ns.db.house == false
        ns.Print(ns.db.house and "MailMate's own mail window is on." or "The game's mail window is back.")
        if ns.mailOpen then ns.H.UseGame(not ns.db.house) end
    elseif command == "debug" then
        local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"
        ns.Print(("version %s; %s; AltGlance %s; JunkMate %s; other mail addon %s; characters on this side %d."):format(tostring(version),
            ns.db.enabled and "on" or "off", type(AltGlanceDB) == "table" and "yes" or "no",
            type(JunkMate_MailForAlts) == "function" and "yes" or "no", tostring(ns.OtherMailAddon() or "none"), #ns.Characters()))
        ns.Print(ns.H.Info())
        for _, entry in ipairs(type(ns.db.blocked) == "table" and ns.db.blocked or {}) do
            ns.Print("blocked: " .. table.concat({ tostring(entry[1]), tostring(entry[2]), tostring(entry[3]), tostring(entry[4]) }, ", "))
        end
    else
        ns.Print("/mailmate - settings")
        ns.Print("/mailmate on, off - MailMate's window, or the game's")
        ns.Print("/mailmate window - the same, kept for next time")
        ns.Print("/mailmate debug - version and key facts, for a bug report at " .. ns.ISSUES)
    end
end

function MailMate_OnAddonCompartmentClick()
    ns.OpenOptions()
end

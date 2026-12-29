local addonName, ns = ...

-- Which button does what, for the controller in your hands. One file, the
-- same in every addon that has it.
--
--   * Pictures: the game keeps its own for Xbox, PlayStation and Nintendo
--     style controllers and picks the set itself. A hint is written with the
--     button's place, "{A} Choose  {B} Close", and shows the game's picture:
--     on a PlayStation controller, Cross and Circle.
--   * Names, where there can be no picture (chat, or no picture found).
--   * A bar under a window that says what the buttons do right now: A for
--     what the cursor is on, Y for the green button, B to close.
--   * Tooltips that keep off the window, with X for the details.
--   * Tips for a new player, one at a time, each pointing at its button.
--
-- Beyond that, read only: nothing of the game's is changed, and nothing shows without a
-- controller.

local Hints = {}
ns.PadHints = Hints

-- Written by the button's place on an Xbox controller.
local KEYS = {
    A = "PAD1", B = "PAD2", X = "PAD3", Y = "PAD4",
    LB = "PADLSHOULDER", RB = "PADRSHOULDER", LT = "PADLTRIGGER", RT = "PADRTRIGGER",
    DPAD = "DIRPAD",
}
local NAMES = {
    xbox = { DPAD = "D-pad" },
    ps = { A = "Cross", B = "Circle", X = "Square", Y = "Triangle", LB = "L1", RB = "R1", LT = "L2", RT = "R2", DPAD = "D-pad" },
    -- The same places, with Nintendo's letters on them.
    switch = { A = "B", B = "A", X = "Y", Y = "X", LB = "L", RB = "R", LT = "ZL", RT = "ZR", DPAD = "D-pad" },
}

function Hints.PadUI()
    if not (InputUtil and InputUtil.IsGamepadUIEnabled) then return false end
    local ok, yes = pcall(InputUtil.IsGamepadUIEnabled)
    return ok and yes and true or false
end

-- The game's picture for a button now (nil when it has none), by its name
-- here ("A") or the game's ("PAD1").
local known = {}
function Hints.Atlas(key)
    local util = InputIconTextureSetUtility
    if type(util) ~= "table" or type(util.GetNormalActiveInputIconButtonTexture) ~= "function" then return nil end
    local ok, atlas = pcall(util.GetNormalActiveInputIconButtonTexture, KEYS[key] or key)
    if not ok or type(atlas) ~= "string" or atlas == "" then return nil end
    if known[atlas] == nil then
        local info = false
        if C_Texture and C_Texture.GetAtlasInfo then
            local okInfo, found = pcall(C_Texture.GetAtlasInfo, atlas)
            info = okInfo and found and true or false
        end
        known[atlas] = info
    end
    return known[atlas] and atlas or nil
end

-- "xbox", "ps" or "switch": told by the picture the game would show.
local function Pictures()
    local atlas = Hints.Atlas("A") or ""
    return atlas:find("^gamepad%-ps") and "ps" or atlas:find("^gamepad%-switch") and "switch" or "xbox"
end

-- With its controller menus off, the game shows the plain set for every
-- controller. Then the controller itself is asked, as the game does.
local LABELS = { Shapes = "ps", Reverse = "switch" }
function Hints.Style()
    local style = Pictures()
    if style ~= "xbox" or not (C_GamePad and C_GamePad.GetActiveDeviceID and C_GamePad.GetDeviceMappedState) then return style end
    local ok, device = pcall(function() return C_GamePad.GetDeviceMappedState(C_GamePad.GetActiveDeviceID()) end)
    return ok and type(device) == "table" and LABELS[device.labelStyle or ""] or style
end

function Hints.Name(key)
    return NAMES[Hints.Style()][key] or key
end

-- "{A} Choose" with pictures (size: how tall, for the text it's in).
function Hints.Fill(text, size)
    size = size or 26
    local right = Pictures() == Hints.Style()   -- else the name: no picture of another controller
    return (text:gsub("{(%u+)}", function(key)
        if not KEYS[key] then return nil end
        local atlas = right and Hints.Atlas(key)
        return atlas and ("|A:%s:%d:%d:0:0|a"):format(atlas, size, size) or Hints.Name(key)
    end))
end

-- The same with names, for chat.
function Hints.Say(text)
    return (text:gsub("{(%u+)}", function(key) return KEYS[key] and Hints.Name(key) or nil end))
end

---------------------------------------------------------------------------
-- What the buttons do right now
---------------------------------------------------------------------------

local MAX = 26

-- A button's own words, plain and short; nil when it has none that fit.
local function Words(button)
    if type(button.padDoes) == "function" then
        local ok, words = pcall(button.padDoes, button)
        return ok and type(words) == "string" and words or nil
    elseif type(button.padDoes) == "string" then return button.padDoes end
    local text
    local label = type(button.label) == "table" and button.label or nil
    for _, from in ipairs({ label or false, button }) do
        if from and not text then
            local ok, words = pcall(function() return from.GetText and from:GetText() end)
            if ok and type(words) == "string" and words ~= "" then text = words end
        end
    end
    if not text then return nil end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|A.-|a", ""):gsub("|T.-|t", ""):gsub("^[%s<]+", ""):gsub("%s+$", "")
    if text:lower() == "x" then return "Close" end
    if #text < 2 or #text > MAX or text:find("\n", 1, true) then return nil end
    return text
end
Hints.Words = Words

local function Is(button, kind)
    local ok, yes = pcall(function() return button:IsObjectType(kind) end)
    return ok and yes and true or false
end

local function Enabled(button)
    local ok, yes = pcall(function() return not button.IsEnabled or button:IsEnabled() end)
    return not ok or yes ~= false
end

-- The button the game's cursor is on, and whether it is in `window`.
function Hints.Current(window)
    local nav = SmartNavigation
    if type(nav) ~= "table" or type(nav.GetCurrentButton) ~= "function" then return nil, false end
    local ok, button = pcall(nav.GetCurrentButton, nav)
    if not ok or type(button) ~= "table" then return nil, false end
    local up, steps = button, 0
    while up and up ~= window and steps < 30 do
        local okUp, parent = pcall(up.GetParent, up)
        up, steps = okUp and parent or nil, steps + 1
    end
    return button, up == window
end

-- The hint for a window, still with {A}; nil when its buttons aren't in
-- use (no controller, a fight, or the cursor is in another window).
-- options: go (the green button Y presses), front and back (hints of its
-- own, before and after), close (what B does; "Close").
function Hints.Line(window, options)
    options = options or {}
    if not Hints.PadUI() or (InCombatLockdown and InCombatLockdown()) then return nil end
    local button, mine = Hints.Current(window)
    if button and not mine then return nil end
    local parts = {}
    if options.front then parts[#parts + 1] = options.front end
    local close = options.close or "Close"
    if button and Enabled(button) then
        local does = Words(button) or Is(button, "EditBox") and "Type" or "Choose"
        -- On the x (or a Back button) A and B do the same: said once.
        if does ~= close then parts[#parts + 1] = "{A} " .. does end
    end
    local go = options.go
    if go and go ~= button and go.allowed ~= false and Enabled(go) then parts[#parts + 1] = "{Y} " .. (Words(go) or "Green button") end
    local details = Hints.DetailsWord and Hints.DetailsWord(window)
    if details then parts[#parts + 1] = "{X} " .. details end
    if options.back then parts[#parts + 1] = options.back end
    parts[#parts + 1] = "{B} " .. close
    return table.concat(parts, "    ")
end

---------------------------------------------------------------------------
-- Tooltips that don't cover the window
---------------------------------------------------------------------------
-- With a controller there is no pointer to move out of the way, so a tooltip
-- lies on the list you are going through. So:
--   * room beside the window: it goes there;
--   * no room: it stays away and the hints say "X Details". X turns details
--     on, under or over what the cursor is on, until X or closing the window;
--   * the game's "Equipped" tooltips never lie on the window unasked.
-- A window can start with details on (window.padTipsOn = true), where the
-- tooltip is what you came to read. Only tooltips of this addon's own
-- windows are touched. X goes back to its usual job when there is nothing to
-- show, and in a fight.
-- Every tooltip of a window asks Hints.Own first, so one that has to wait is
-- never opened (opened and closed again, it flashed at each step; 28 Dec 2026)
-- and one that shows is in its place from the start.

local ROOM = 294            -- a tooltip's usual width, with its gap
local windows = {}
local held, heldAt          -- what has a tooltip waiting for X, and the cursor then
local shrunk = false
local xOwner, xButton, xBound

local function Fighting() return InCombatLockdown and InCombatLockdown() and true or false end

-- A frame's box in screen units: left, right, bottom, top.
local function Box(frame)
    local ok, l, b, w, h = pcall(frame.GetRect, frame)
    local okScale, scale = pcall(frame.GetEffectiveScale, frame)
    if not (ok and okScale and type(l) == "number" and type(b) == "number" and type(w) == "number" and type(h) == "number" and type(scale) == "number") then return nil end
    return { l = l * scale, r = (l + w) * scale, b = b * scale, t = (b + h) * scale }
end

local function Covers(one, other)
    return one and other and one.l < other.r - 1 and one.r > other.l + 1 and one.b < other.t - 1 and one.t > other.b + 1 or false
end

local function Visible(frame)
    local ok, yes = pcall(frame.IsVisible, frame)
    return ok and yes and true or false
end

-- The window of ours a button is in.
local function WindowOf(owner)
    local up, steps = type(owner) == "table" and owner or nil, 0
    while up and steps < 30 do
        if windows[up] then return Visible(up) and up or nil end
        local ok, parent = pcall(up.GetParent, up)
        up, steps = ok and parent or nil, steps + 1
    end
end

-- The window of ours the tooltip belongs to, and what it is about.
local function Mine(tooltip)
    local any = false
    for window in pairs(windows) do if Visible(window) then any = true break end end
    if not any then return nil end
    local ok, owner = pcall(tooltip.GetOwner, tooltip)
    local window = ok and WindowOf(owner) or nil
    return window, window and owner
end

-- X is ours only while it has something to do.
local function BindX(on)
    if not (SetOverrideBindingClick and ClearOverrideBindings) or Fighting() then return end
    if not on then
        if xBound then xBound = false; ClearOverrideBindings(xOwner) end
        return
    end
    if not xButton then
        local name = (type(addonName) == "string" and addonName or "Addon") .. "PadDetails"
        xOwner = CreateFrame("Frame")
        xButton = CreateFrame("Button", name, UIParent)
        xButton.name = name
        if xButton.EnableMouse then xButton:EnableMouse(false) end
        if xButton.RegisterForClicks then xButton:RegisterForClicks("AnyDown") end
        xButton:SetScript("OnClick", function() Hints.Details() end)
        pcall(xOwner.RegisterEvent, xOwner, "PLAYER_REGEN_DISABLED")
        xOwner:SetScript("OnEvent", function() if xBound then xBound = false; pcall(ClearOverrideBindings, xOwner) end end)
        -- And whatever else happens: never ours with no window of ours open.
        xOwner:SetScript("OnUpdate", function()
            if not xBound then return end
            for window in pairs(windows) do if Visible(window) then return end end
            held = nil
            BindX(false)
        end)
    end
    -- The game binds the face buttons again as its cursor moves about.
    local ok, action = pcall(GetBindingAction, "PAD3", true)
    if xBound and ok and action == "CLICK " .. xButton.name .. ":LeftButton" then return end
    ClearOverrideBindings(xOwner)
    SetOverrideBindingClick(xOwner, true, "PAD3", xButton.name)
    xBound = true
end

-- The room beside the window: how much, and whether it's on the right. False
-- when there is none, nil when it can't be told.
local function Room(window)
    local box = Box(window)
    local ok, wide = pcall(UIParent.GetWidth, UIParent)
    local okScale, scale = pcall(UIParent.GetEffectiveScale, UIParent)
    if not (box and ok and okScale and type(wide) == "number" and type(scale) == "number" and scale > 0) then return nil end
    local right, left = wide - box.r / scale - 6, box.l / scale - 6
    if right >= ROOM then return right, true, scale end
    if left >= ROOM then return left, false, scale end
    return false
end

-- Beside the window, level with its top for a list (so it doesn't jump about
-- as you go down) or with what it is about.
local function Beside(window, owner, right, scale)
    local box, own = Box(window), Box(owner)
    local y = box and own and not owner.padList and (own.t - box.t) / scale or 0
    GameTooltip:ClearAllPoints()
    if right then GameTooltip:SetPoint("TOPLEFT", window, "TOPRIGHT", 6, y)
    else GameTooltip:SetPoint("TOPRIGHT", window, "TOPLEFT", -6, y) end
end

-- Under what it is about, or over it in the lower half: never on it.
local function ByTheRow(window, owner)
    local box, own = Box(window), Box(owner)
    if not (box and own) then return end
    local low = own.t + own.b < box.t + box.b
    local side = own.r - own.l < (box.r - box.l) * 0.4 and own.l + own.r > box.l + box.r and "RIGHT" or "LEFT"
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint((low and "BOTTOM" or "TOP") .. side, owner, (low and "TOP" or "BOTTOM") .. side, 0, low and 4 or -4)
end

local function Compared(window)
    local sides = GameTooltip.shoppingTooltips
    if type(sides) ~= "table" then return end
    local ok, asked = pcall(function() return IsModifiedClick and IsModifiedClick("COMPAREITEMS") end)
    if ok and asked then return end
    local box, over = Box(window), false
    for _, side in ipairs(sides) do
        if Visible(side) and Covers(Box(side), box) then over = true end
    end
    if over then for _, side in ipairs(sides) do side:Hide() end end
end

-- Once the tooltip has its lines: too wide for the room beside the window, a
-- bit smaller; and the "Equipped" ones off the window.
function Hints.Settle()
    if not (GameTooltip and GameTooltip.GetOwner) or not Visible(GameTooltip) then return end
    local window = Mine(GameTooltip)
    if not window then return end
    local room = Hints.PadUI() and not Fighting() and Room(window) or nil
    local width = room and tonumber((GameTooltip:GetWidth())) or 0
    if room and width > room and (tonumber((GameTooltip:GetScale())) or 1) == 1 then
        shrunk = true
        GameTooltip:SetScale(math.max(0.75, room / width))
    end
    if room or not (window.padDetails and Hints.PadUI()) then Compared(window) end
end

-- What one copy of this file answers: true (the tooltip is given its owner and
-- its place), false (it waits for X), nil (not its business).
local function Answer(owner)
    local window = WindowOf(owner)
    if not window or not Hints.PadUI() or Fighting() then return nil end
    local room, right, scale = Room(window)
    if room == nil then return nil end
    -- A window with a strip says it there, wherever the window is.
    local strip = window.padStrip and window.padStrip.on
    if (strip or not room) and not window.padDetails then
        held, heldAt = owner, Hints.Current(window)
        BindX(true)
        return false
    end
    held = nil
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    if room then Beside(window, owner, right, scale) else ByTheRow(window, owner) end
    if strip or not room then BindX(true) end
    return true
end
-- One addon's panel can sit in another's window (AuctionMate's costs in
-- CraftingMate): each copy can ask the others.
local answers = type(_G.ForeverPadTips) == "table" and _G.ForeverPadTips or {}
_G.ForeverPadTips = answers
answers[#answers + 1] = Answer

-- In place of GameTooltip:SetOwner(owner, anchor), before anything else is
-- done to the tooltip. False: leave it, nothing is to be shown now. Without
-- an anchor, nil means the caller places it itself.
function Hints.Own(owner, anchor)
    local answer = Answer(owner)
    if answer == nil then
        for _, ask in ipairs(answers) do
            if ask ~= Answer and answer == nil then
                local ok, said = pcall(ask, owner)
                if ok then answer = said end
            end
        end
    end
    if answer == nil and anchor then
        GameTooltip:SetOwner(owner, anchor)
        return true
    end
    return answer
end

local function Safely(fn, ...)
    if ns.Try then ns.Try("tooltips", fn, ...) else pcall(fn, ...) end
end

-- What X does now: "Details", "Hide details", or nil.
function Hints.DetailsWord(window)
    if Hints.TipAsks(window) then return "Got it" end
    if held and windows[window] then return Visible(held) and "Details" or nil end
    if not (window.padDetails and GameTooltip and GameTooltip.GetOwner) or Mine(GameTooltip) ~= window or not Visible(GameTooltip) then return nil end
    return ((window.padStrip and window.padStrip.on) or Covers(Box(GameTooltip), Box(window))) and "Hide details" or nil
end

-- X: details on for what the cursor is on (and what it comes to next), or
-- off again.
function Hints.Details()
    for window in pairs(windows) do
        if Visible(window) and Hints.TipAsks(window) then Hints.GotIt(window) return end
    end
    if held then
        local owner, window = held, held
        while window and not windows[window] do window = window:GetParent() end
        held = nil
        if not window or not Visible(owner) then return end
        window.padDetails = true
        local enter = owner.padTip or owner:GetScript("OnEnter")
        if enter then Safely(enter, owner) end
        Safely(Hints.Settle)
        return
    end
    local window, owner = Mine(GameTooltip)
    if window and window.padDetails and Visible(GameTooltip) then
        window.padDetails = false
        GameTooltip:Hide()
        held, heldAt = owner, Hints.Current(window)
    end
end

---------------------------------------------------------------------------
-- The strip: along the bottom of a window, what the cursor is on, always in
-- sight with a controller, wherever the window sits (it came and went with
-- the room beside the window until 28 Dec 2026). Nothing covered and nothing to press
-- (28 Dec 2026). X Details stays for an item's whole tooltip, with what
-- other addons add to it and what you're wearing.
---------------------------------------------------------------------------

local STRIP, COLUMNS = 96, 3
local IDLE = "|cff999999Move onto something to see what it is.|r"

local function Words(value)
    if type(value) ~= "string" or (issecretvalue and issecretvalue(value)) then return nil end
    return value:find("%S") and value or nil
end

local function Tint(text, r, g, b)
    r, g, b = tonumber(r) or 1, tonumber(g) or 1, tonumber(b) or 1
    if r > 0.99 and g > 0.99 and b > 0.99 then return text end
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255)) .. text .. "|r"
end

-- What `fill` would put in a tooltip, as lines: the game gives the words of
-- an item without a tooltip. Also whether it is an item, and whether the
-- game is still loading it.
local function Read(fill)
    local lines, seen, item, loading = {}, {}, false, false
    local function Add(text)
        if text and not seen[text] then seen[text] = true; lines[#lines + 1] = text end
    end
    local tip = {}
    function tip:SetText(text, r, g, b) if Words(text) then Add(Tint(text, r, g or 0.82, b or 0)) end end
    function tip:AddLine(text, r, g, b) if Words(text) then Add(Tint(text, r, g, b)) end end
    function tip:AddDoubleLine(left, right, r, g, b, r2, g2, b2)
        left, right = Words(left), Words(right)
        if left then Add(Tint(left, r, g, b) .. (right and ("  " .. Tint(right, r2, g2, b2)) or "")) end
    end
    -- The strip's own: right under the name, so it's never what doesn't fit.
    local top = 1
    function tip:First(text, r, g, b)
        text = Words(text) and Tint(text, r, g, b)
        if not text or seen[text] then return end
        seen[text] = true
        top = math.min(top, #lines) + 1
        table.insert(lines, top, text)
    end
    -- Something it says is still loading: read again in a moment.
    function tip:Again() loading = true end
    for method, getter in pairs({ SetBagItem = "GetBagItem", SetItemByID = "GetItemByID", SetHyperlink = "GetHyperlink",
            SetInboxItem = "GetInboxItem", SetSendMailItem = "GetSendMailItem", SetItemKey = "GetItemKey" }) do
        tip[method] = function(_, ...)
            item = true
            local get = C_TooltipInfo and C_TooltipInfo[getter]
            local ok, data = pcall(get or error, ...)
            if not ok or type(data) ~= "table" or type(data.lines) ~= "table" or not data.lines[1] then loading = true return end
            for _, line in ipairs(data.lines) do
                local left, right = Words(line.leftText), Words(line.rightText)
                if left and left == RETRIEVING_ITEM_INFO then loading = true end
                local c, c2 = type(line.leftColor) == "table" and line.leftColor or {}, type(line.rightColor) == "table" and line.rightColor or {}
                if left then tip:AddDoubleLine(left, right, c.r, c.g, c.b, c2.r, c2.g, c2.b) end
            end
            -- An addon's own lines for an item (AuctionMate's "For you").
            local first = ...
            local link = method == "SetHyperlink" and first or Words(data.hyperlink)
            local id = tonumber(data.id) or (link and tonumber(link:match("item:(%d+)"))) or ((method == "SetItemByID" or method == "SetItemKey") and first) or nil
            if id and Hints.itemLines and not loading then pcall(Hints.itemLines, tip, id, link) end
        end
    end
    setmetatable(tip, { __index = function(_, key) return type(key) == "string" and key:find("^%u") and key ~= "GetItem" and function() end or nil end })
    pcall(fill, tip)
    return lines, item, loading
end

-- Down one column, then the next. True when all of it is there.
local function Write(strip, lines)
    local room, at, all = STRIP - 14, 1, true
    local texts = { "", "", "" }
    for _, line in ipairs(lines) do
        local placed = false
        while at <= COLUMNS and not placed do
            local more = texts[at] == "" and line or (texts[at] .. "\n" .. line)
            strip.columns[at]:SetText(more)
            if (tonumber((strip.columns[at]:GetStringHeight())) or 0) <= room then
                texts[at], placed = more, true
            else
                strip.columns[at]:SetText(texts[at])
                at = at + 1
            end
        end
        if not placed then all = false break end
    end
    for index = 1, COLUMNS do strip.columns[index]:SetText(texts[index]) end
    return all
end

local function Clear(strip)
    strip.owner, strip.fill, strip.at, strip.tries = nil, nil, nil, 0
    -- On something whose own words say it all: nothing, not "move onto".
    strip.idle = Hints.Current(strip:GetParent()) == nil
    Write(strip, { strip.idle and IDLE or nil })
end

-- Makes a window's strip, `up` over its bottom edge. `relayout` lays the
-- window out again when the strip has to come or go.
function Hints.Strip(window, up, relayout)
    local strip = CreateFrame("Frame", nil, window)
    window.padStrip = strip
    strip.relayout, strip.columns, strip.on, strip.tries = relayout, {}, false, 0
    strip:SetPoint("BOTTOMLEFT", 10, up)
    strip:SetPoint("BOTTOMRIGHT", -10, up)
    strip:SetHeight(STRIP)
    local fill = strip:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.09, 0.08, 0.08, 0.9)
    local line = strip:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    line:SetHeight(1)
    line:SetColorTexture(0.85, 0.63, 0.40, 0.5)
    for index = 1, COLUMNS do
        local text = strip:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        text:SetJustifyH("LEFT")
        text:SetJustifyV("TOP")
        text:SetWordWrap(true)
        strip.columns[index] = text
    end
    strip:Hide()
    -- The cursor moved on to something with nothing to say.
    strip:SetScript("OnUpdate", function()
        if strip.owner then
            if not Visible(strip.owner) or Hints.Current(window) ~= strip.at then Clear(strip) end
        elseif strip.idle and Hints.Current(window) then
            Clear(strip)
        end
    end)
    return strip
end

-- For the window's layout, once it has its size without the strip: how much
-- taller it has to be (0: no controller).
function Hints.StripHeight(window)
    local strip = window.padStrip
    if not strip then return 0 end
    local on = Hints.PadUI() and true or false
    if on and not strip.on then Clear(strip) end
    strip.on = on
    strip:SetShown(on)
    if not on then strip.owner = nil return 0 end
    local wide = ((tonumber((window:GetWidth())) or 900) - 20 - 20 - 16 * (COLUMNS - 1)) / COLUMNS
    for index, text in ipairs(strip.columns) do
        text:ClearAllPoints()
        text:SetPoint("TOPLEFT", 10 + (index - 1) * (wide + 16), -7)
        text:SetWidth(wide)
    end
    return STRIP + 6
end

-- Writes what `owner` is on its window's strip. True when that says it all;
-- false when there is no strip, or a tooltip has more.
function Hints.Told(owner, fill)
    local window = WindowOf(owner)
    local strip = window and window.padStrip
    if not (strip and strip.on) then return false end
    local lines, item, loading = Read(fill)
    if not lines[1] and not loading then Clear(strip) return false end
    strip.tries = loading and 15 or 0
    strip.owner, strip.fill, strip.at = owner, fill, Hints.Current(window)
    local all = Write(strip, lines)
    if Fighting() or (all and not item) then
        if held == owner then held = nil end
        return true
    end
    return false
end

-- Whether the strip is about `owner` now.
function Hints.Telling(owner)
    local window = WindowOf(owner)
    return window ~= nil and window.padStrip ~= nil and window.padStrip.on and window.padStrip.owner == owner
end

local function TickStrip(window)
    local strip = window.padStrip
    if not strip then return end
    if not Fighting() and strip.relayout then
        local pad = Hints.PadUI()
        if (strip.on and not pad) or (not strip.on and pad) then Safely(strip.relayout) end
    end
    -- An item the game was still loading.
    if strip.on and strip.owner and strip.tries > 0 then
        strip.tries = strip.tries - 1
        local lines, _, loading = Read(strip.fill)
        if not loading then strip.tries = 0 end
        if lines[1] then Write(strip, lines) end
    end
end

-- Now and then: the cursor may have moved on, or a tooltip changed in place.
local function Tick(window)
    TickStrip(window)
    Hints.TickTip(window)
    if not Hints.PadUI() then held = nil; BindX(false) return end
    if held then
        local now, mine = Hints.Current(window)
        if not Visible(held) or now ~= heldAt or (now and not mine) then held = nil end
    end
    Hints.Settle()
    BindX(Hints.DetailsWord(window) ~= nil)
end

local hooked = false
local function Guard(window)
    if windows[window] or not (GameTooltip and GameTooltip.HookScript and GameTooltip.GetOwner) then return end
    windows[window] = true
    window.padDetails = window.padTipsOn and true or false
    if hooked then return end
    hooked = true
    -- The game adds the "Equipped" ones, or more lines, a moment later.
    GameTooltip:HookScript("OnShow", function()
        if C_Timer and C_Timer.After and Mine(GameTooltip) then C_Timer.After(0, function() Safely(Hints.Settle) end) end
    end)
    GameTooltip:HookScript("OnHide", function()
        if shrunk then shrunk = false; GameTooltip:SetScale(1) end
    end)
end

-- Runs `refresh` a few times a second while `window` is open.
function Hints.Watch(window, refresh)
    Guard(window)
    local watch = CreateFrame("Frame", nil, window)
    local since = 0
    -- Closed: X goes back. On this frame of our own, not on the window: a
    -- window that sets its own OnHide after this wiped a hook there, and X
    -- was dead until a reload (28 Dec 2026).
    watch:SetScript("OnHide", function()
        window.padDetails = window.padTipsOn and true or false
        held = nil
        BindX(false)
    end)
    watch:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.2 then return end
        since = 0
        if windows[window] then Safely(Tick, window) end
        if ns.Try then ns.Try("hints", refresh) else pcall(refresh) end
    end)
    return watch
end

---------------------------------------------------------------------------
-- Tips for a new player: one at a time, in a band of its own along the bottom
-- of the window (nothing is covered), with a gold frame round the button it
-- is about. X or a click is "Got it"; a tip never comes back by itself.
---------------------------------------------------------------------------

local TIP = 50

-- The tip to show on the window's page now, with its place among the page's.
local function TipNow(window)
    local tips = window.padTips
    local store = tips and tips.store()
    if type(store) ~= "table" then return nil end
    local page = tips.page()
    if not page or not (store.on or tips.again == page) then return nil end
    local pad, now, at, count = Hints.PadUI(), nil, 0, 0
    for _, tip in ipairs(tips.pages[page] or {}) do
        if pad or not tip.padOnly then
            count = count + 1
            if not now and not store.seen[tip.id] then now, at = tip, count end
        end
    end
    -- What it is about isn't there yet: it waits.
    if now and now.when then
        local ok, yes = pcall(now.when)
        if not (ok and yes) then return nil end
    end
    return now, at, count
end

-- Whether X is "Got it" now: a tip is up, and the cursor isn't elsewhere.
function Hints.TipAsks(window)
    local tips = window.padTips
    if not (tips and tips.now) or not Hints.PadUI() or Fighting() then return false end
    local button, mine = Hints.Current(window)
    return not button or mine
end

local function Mark(window)
    local tips = window.padTips
    local ok, at = pcall(tips.now and tips.now.at or error)
    if not (ok and type(at) == "table" and at.GetObjectType and Visible(at)) then tips.mark:Hide() return end
    if tips.mark.at ~= at then
        tips.mark.at = at
        tips.mark:ClearAllPoints()
        tips.mark:SetPoint("TOPLEFT", at, "TOPLEFT", -3, 3)
        tips.mark:SetPoint("BOTTOMRIGHT", at, "BOTTOMRIGHT", 3, -3)
    end
    tips.mark:Show()
end

-- options: store (gives the saved { on =, seen = {} }), page (gives the name
-- of the page on screen), pages ({ name = { tips } }), button (makes one like
-- the window's own: parent, words, width, press), relayout, refresh (the
-- controller's cursor, after). A tip: id, text (with {Y}), mouse (its words
-- without a controller), at (gives what it points at), when, padOnly.
function Hints.Tips(window, options)
    local band = CreateFrame("Frame", nil, window)
    window.padTips = options
    options.band = band
    band:SetHeight(TIP)
    local fill = band:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.24, 0.18, 0.06, 1)
    band.text = band:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    band.text:SetJustifyH("LEFT")
    band.text:SetJustifyV("MIDDLE")
    band.text:SetWordWrap(true)
    band.got = options.button(band, "Got it", 110, function() Hints.GotIt(window) end)
    band.got:SetPoint("RIGHT", -8, 0)
    band.text:SetPoint("TOPLEFT", 12, -4)
    band.text:SetPoint("BOTTOMLEFT", 12, 4)
    band.text:SetPoint("RIGHT", band.got, "LEFT", -14, 0)
    band:Hide()
    local mark = CreateFrame("Frame", nil, window)
    options.mark = mark
    if mark.EnableMouse then mark:EnableMouse(false) end
    mark:SetFrameLevel((tonumber((window:GetFrameLevel())) or 1) + 60)
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true } }) do
        local edge = mark:CreateTexture(nil, "OVERLAY")
        edge:SetPoint(side[1])
        edge:SetPoint(side[2])
        if side[3] then edge:SetWidth(3) else edge:SetHeight(3) end
        edge:SetColorTexture(1, 0.82, 0.2, 1)
    end
    local since = 0
    mark:SetScript("OnUpdate", function(_, elapsed)
        since = (since + (elapsed or 0)) % 1.6
        mark:SetAlpha(0.45 + 0.55 * math.abs(since / 0.8 - 1))
    end)
    mark:Hide()
end

local function Say(window)
    local tips = window.padTips
    local pad = Hints.PadUI()
    local words = ("|cffffd14dTip %d of %d:|r  "):format(tips.place, tips.count)
        .. Hints.Fill(not pad and tips.now.mouse or tips.now.text, 20)
    if tips.words ~= words then
        tips.words = words
        tips.band.text:SetText(words)
        local got = pad and Hints.Fill("{X}  Got it", 20) or "Got it"
        if tips.band.got.SetLabel then tips.band.got:SetLabel(got) else tips.band.got:SetText(got) end
    end
    Mark(window)
end

-- For the window's layout: how much taller it has to be. up: how far over the
-- window's bottom edge the band goes.
function Hints.TipHeight(window, up)
    local tips = window.padTips
    if not tips then return 0 end
    tips.now, tips.place, tips.count = TipNow(window)
    if not tips.now then
        tips.words = nil
        tips.band:Hide()
        tips.mark:Hide()
        return 0
    end
    tips.band:ClearAllPoints()
    tips.band:SetPoint("BOTTOMLEFT", 10, up)
    tips.band:SetPoint("BOTTOMRIGHT", -10, up)
    tips.band:Show()
    Say(window)
    return TIP + 6
end

-- Another page, a tip read, or its button came on screen.
function Hints.TickTip(window)
    local tips = window.padTips
    if not tips or Fighting() then return end
    local now = TipNow(window)
    if now ~= tips.now then
        Safely(tips.relayout)
        if tips.refresh then Safely(tips.refresh) end
    elseif now then
        Say(window)
    end
end

function Hints.GotIt(window)
    local tips = window.padTips
    if not (tips and tips.now) then return end
    tips.store().seen[tips.now.id] = true
    Hints.TickTip(window)
end

-- The window's Tips button: this page's tips again; with one up, no more of
-- them. Returns whether they show now.
function Hints.ToggleTips(window)
    local tips = window.padTips
    local store, page = tips.store(), tips.page()
    if tips.now then
        store.on, tips.again = false, nil
    else
        tips.again = page
        for _, tip in ipairs(tips.pages[page] or {}) do store.seen[tip.id] = nil end
    end
    Hints.TickTip(window)
    return tips.now ~= nil
end

---------------------------------------------------------------------------
-- The bar: under the window, or over it where there is no room
---------------------------------------------------------------------------

local HEIGHT = 30

local function Place(bar, window)
    local ok, bottom = pcall(window.GetBottom, window)
    local over = ok and type(bottom) == "number" and bottom < HEIGHT + 4
    if bar.over == over then return end
    bar.over = over
    bar:ClearAllPoints()
    if over then bar:SetPoint("BOTTOM", window, "TOP", 0, 2) else bar:SetPoint("TOP", window, "BOTTOM", 0, -2) end
end

-- window.padHints (optional): options for Hints.Line, or a function giving
-- them.
function Hints.Bar(window)
    if window.padBar then return window.padBar end
    local bar = CreateFrame("Frame", nil, window)
    window.padBar = bar
    bar:SetHeight(HEIGHT)
    if bar.EnableMouse then bar:EnableMouse(false) end
    local fill = bar:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.05, 0.05, 0.06, 0.97)
    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bar.text:SetPoint("CENTER")
    if bar.text.SetWordWrap then bar.text:SetWordWrap(false) end
    bar:Hide()
    local function Refresh()
        local options = window.padHints
        if type(options) == "function" then options = options() end
        local with = {}
        for key, value in pairs(options or {}) do with[key] = value end
        if with.go == nil and ns.DPad and ns.DPad.GoTarget then
            local go = ns.DPad.GoTarget()
            -- Only this window's own green button.
            local up, steps = go, 0
            while up and up ~= window and steps < 30 do up, steps = up:GetParent(), steps + 1 end
            with.go = up and go or nil
        end
        -- With the cursor put away (a tap on the world does that) the game's B
        -- does its usual job: only a window that borrows B itself
        -- (PadClose.lua) still closes with it.
        local reach = Hints.Current(window) or window.padCloseName or window.padClose
        local line = reach and Hints.Line(window, with)
        if not line then bar:Hide() return end
        local text = Hints.Fill(line)
        if bar.words ~= text then
            bar.words = text
            bar.text:SetText(text)
            local ok, width = pcall(bar.text.GetStringWidth, bar.text)
            bar:SetWidth((ok and tonumber(width) or 300) + 28)
        end
        Place(bar, window)
        bar:Show()
    end
    bar.Refresh = Refresh
    Hints.Watch(window, Refresh)
    return bar
end

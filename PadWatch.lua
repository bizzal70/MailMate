local addonName, ns = ...

-- The controller record, the same file in TalentMate, MailMate, AuctionMate
-- and BagMate. For finding a rare fault: now and then the controller was left
-- with no X prompt and its buttons dead in the game until the screen was
-- tapped (a tap leaves controller mode for a moment, which clears the game's
-- button layers).
--
-- The game's controller keeps a stack of button layers
-- (GamepadSharedUtility.InputBindingManager). A window's layer takes A, B and
-- the D-pad, and while any such layer is on the stack the X prompt is gone.
-- The stuck layer seen so far is the ring menu's (RadialBindings), left on
-- with the ring closed.
--
-- Each addon keeps its own record (<Addon>DB.padStuck, .padLog). One of them,
-- the first loaded, also writes to chat while testing (/padlog off stops it),
-- so nothing is said four times. Watching only: the game's functions are
-- followed with hooksecurefunc, which never changes what they do.

local H = ns.H
local TRAIL, KEEP, LAYERS, LOG = 30, 10, 40, 200
local trail, layers = {}, {}

local shared = _G.ForeverPadWatch
if type(shared) ~= "table" then
    shared = { leader = addonName, members = {} }
    _G.ForeverPadWatch = shared
end
shared.members[#shared.members + 1] = addonName
local leader = shared.leader == addonName

local function Verbose()
    return type(shared.db) == "table" and shared.db.padVerbose ~= false or shared.db == nil
end

local function Now() return date and date("%H:%M:%S") or "" end

-- A line kept in this addon's log, and said in chat while testing.
local function Say(line, quiet)
    if ns.db then
        ns.db.padLog = type(ns.db.padLog) == "table" and ns.db.padLog or {}
        local log = ns.db.padLog
        log[#log + 1] = Now() .. " " .. line
        while #log > LOG do table.remove(log, 1) end
    end
    if not quiet and Verbose() and DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        pcall(DEFAULT_CHAT_FRAME.AddMessage, DEFAULT_CHAT_FRAME, "|cff66bbffpad|r [" .. addonName .. "] " .. line)
    end
end
ns.PadSay = Say

local function Manager()
    return type(GamepadMode) == "table" and type(GamepadMode.FrameControlsManager) == "table" and GamepadMode.FrameControlsManager or nil
end

local function Name(frame)
    if type(frame) ~= "table" then return tostring(frame) end
    local ok, name = pcall(frame.GetName, frame)
    name = ok and name or "unnamed"
    local okShown, shown = pcall(frame.IsShown, frame)
    return tostring(name) .. ((okShown and shown) and "" or " (hidden)")
end

-- What the game's controller manager holds right now.
function ns.PadState()
    local manager = Manager()
    local state = { frames = {}, open = 0 }
    if not manager then state.none = true; return state end
    state.focused = manager.isUIFocused and true or false
    if type(manager.shownFrames) == "table" then
        for _, frame in ipairs(manager.shownFrames) do
            state.frames[#state.frames + 1] = Name(frame)
            local ok, shown = pcall(frame.IsShown, frame)
            if ok and shown then state.open = state.open + 1 end
        end
    end
    if manager.focusedFrame then state.active = Name(manager.focusedFrame) end
    state.sets = {}
    local bindings = GamepadSharedUtility and GamepadSharedUtility.InputBindingManager
    if type(bindings) == "table" and type(bindings.bindingSetStack) == "table" then
        for _, set in ipairs(bindings.bindingSetStack) do
            if type(set) == "table" and not set.treatBindsAsCore then state.sets[#state.sets + 1] = tostring(set.name) end
        end
    end
    -- The ring menu open holds its own layer, as it should.
    local ring = GamepadRadial
    if type(ring) == "table" and ring.IsShown then
        local ok, shown = pcall(ring.IsShown, ring)
        state.ring = ok and shown and true or false
    end
    local nav = SmartNavigation
    -- The pointer is up only when shown and not faded out (the game's own
    -- IsCursorHidden looks at the fade alone, and the pointer starts hidden
    -- but unfaded after a reload).
    if type(nav) == "table" and nav.IsShown and nav.GetAlpha then
        local okShown, shown = pcall(nav.IsShown, nav)
        local okAlpha, alpha = pcall(nav.GetAlpha, nav)
        state.pointer = okShown and okAlpha and shown and type(alpha) == "number" and alpha > 0.5 or false
    end
    return state
end

-- Stuck: none of the windows the game holds is on screen and the ring menu is
-- closed, yet it still holds one, or a window's button layer, or its pointer.
function ns.PadStuck(state)
    if state.none or state.open > 0 or state.ring then return false end
    return #state.frames > 0 or #(state.sets or {}) > 0 or state.pointer or false
end

-- The files and lines that asked, outermost last: "Blizzard_X/File.lua:12".
function ns.PadCallers(text)
    local out, seen = {}, {}
    if type(text) ~= "string" then return out end
    for path, line in text:gmatch("AddOns[/\\]([^:\"%]%[]+%.lua)[\"%]]*:(%d+)") do
        local where = path:gsub("\\", "/") .. ":" .. line
        if not seen[where] and not where:find("/PadWatch.lua", 1, true) then
            seen[where] = true
            out[#out + 1] = where
            if #out >= 8 then break end
        end
    end
    return out
end

-- True when anything but the game's own code is on the list.
function ns.PadAddonCalled(callers)
    for _, where in ipairs(callers or {}) do
        if not where:find("^Blizzard_") then return true end
    end
    return false
end

-- For chat: the first addon on the list, else the game's first line.
function ns.PadShortCaller(callers)
    for _, where in ipairs(callers or {}) do
        if not where:find("^Blizzard_") then return where end
    end
    return callers and callers[1] or "?"
end

local function State(state)
    return ("%d held, %d open, layers %s%s%s%s"):format(#state.frames, state.open, table.concat(state.sets or {}, "+"),
        state.focused and ", focused" or "", state.pointer and ", pointer" or "", state.ring and ", ring" or "")
end

function ns.PadNote(what, quiet)
    local line = what .. ": " .. State(ns.PadState())
    trail[#trail + 1] = Now() .. " " .. line
    while #trail > TRAIL do table.remove(trail, 1) end
    Say(line, quiet)
end

local function Layer(sign, set)
    if type(set) ~= "table" or set.treatBindsAsCore then return end
    local ok, text = pcall(debugstack or function() return "" end, 3, 14, 0)
    local callers = ns.PadCallers(ok and text or "")
    local fight = InCombatLockdown and InCombatLockdown() and " (fight)" or ""
    local addon = ns.PadAddonCalled(callers) and " ADDON" or ""
    layers[#layers + 1] = ("%s %s%s%s%s <- %s"):format(Now(), sign, tostring(set.name), fight, addon, table.concat(callers, " < "))
    while #layers > LAYERS do table.remove(layers, 1) end
    -- Every addon keeps the full list; the first one also says it in chat.
    Say(("%s%s%s%s <- %s"):format(sign, tostring(set.name), fight, addon, ns.PadShortCaller(callers)), not leader)
end

-- This addon's own window handing the controller over and back.
local function Wrap(name, what)
    local original = H and H[name]
    if type(original) ~= "function" then return end
    H[name] = function(...)
        local results = { pcall(original, ...) }
        pcall(ns.PadNote, what .. (H.padLog and (" (" .. tostring(H.padLog) .. ")") or ""))
        if not results[1] then error(results[2], 0) end
        return unpack(results, 2)
    end
end

local hooked = false
local function Hook()
    if hooked then return end
    local bindings = GamepadSharedUtility and GamepadSharedUtility.InputBindingManager
    if not (hooksecurefunc and type(bindings) == "table" and bindings.AddBindingSet and bindings.RemoveSet) then return end
    hooked = true
    hooksecurefunc(bindings, "AddBindingSet", function(_, set) pcall(Layer, "+", set) end)
    hooksecurefunc(bindings, "RemoveSet", function(_, set) pcall(Layer, "-", set) end)
    if bindings.ClearBindings then
        hooksecurefunc(bindings, "ClearBindings", function() pcall(Layer, "-", { name = "ALL (tap or mode change)" }) end)
    end
    local ring = GamepadRadial
    if type(ring) == "table" and ring.HookScript then
        pcall(ring.HookScript, ring, "OnShow", function() if ns.db then pcall(ns.PadNote, "ring opened", not leader) end end)
        pcall(ring.HookScript, ring, "OnHide", function() if ns.db then pcall(ns.PadNote, "ring closed", not leader) end end)
    end
end
ns.PadHook = Hook
Wrap("PadAttach", "window given the controller")
Wrap("PadDetach", "window let the controller go")

-- Lets go of the windows the game holds that are no longer on screen.
local function Release()
    local manager = Manager()
    if not (manager and manager.FrameHidden and type(manager.shownFrames) == "table") then return 0 end
    local gone = {}
    for _, frame in ipairs(manager.shownFrames) do
        local ok, shown = pcall(frame.IsShown, frame)
        if ok and not shown then gone[#gone + 1] = frame end
    end
    for _, frame in ipairs(gone) do pcall(manager.FrameHidden, manager, frame) end
    -- The game's yellow pointer left up with no window of its own open: put
    -- away with the game's own HideCursor, which gives back the stick and D-pad.
    local nav = SmartNavigation
    local okCount, count = pcall(manager.GetShownFrameCount, manager)
    if okCount and count == 0 and type(nav) == "table" and nav.HideCursor and ns.PadState().pointer then
        pcall(nav.HideCursor, nav)
        return #gone + 1
    end
    return #gone
end

local stuckSince, noted = nil, false
local function Check()
    Hook()
    if leader and ns.db and shared.db == nil then shared.db = ns.db end
    if not (ns.db and H and H.PadUI and H.PadUI()) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    local state = ns.PadState()
    if not ns.PadStuck(state) then stuckSince, noted = nil, false; return end
    local now = GetTime and GetTime() or 0
    stuckSince = stuckSince or now
    if noted or now - stuckSince < 2 then return end
    noted = true
    ns.db.padStuck = type(ns.db.padStuck) == "table" and ns.db.padStuck or {}
    local copy, layerCopy = {}, {}
    for index, line in ipairs(trail) do copy[index] = line end
    for index, line in ipairs(layers) do layerCopy[index] = line end
    table.insert(ns.db.padStuck, 1, {
        when = date and date("%Y-%m-%d %H:%M:%S") or "",
        held = state.frames, layers = state.sets, active = state.active, focused = state.focused, pointer = state.pointer,
        trail = copy, layerLog = layerCopy,
    })
    while #ns.db.padStuck > KEEP do table.remove(ns.db.padStuck) end
    if not leader then return end
    local released = Release()
    ns.db.padStuck[1].released = released
    local after = ns.PadState()
    ns.db.padStuck[1].fixed = not ns.PadStuck(after)
    if ns.db.padStuck[1].fixed then
        ns.Print("the controller was stuck after a window closed. Freed it; noted for a fix.")
    else
        ns.Print("the controller looks stuck (" .. State(state) .. "). Noted for a fix: tap the screen or type /reload to carry on.")
    end
end

if leader then
    SLASH_FOREVERPADLOG1 = "/padlog"
    SlashCmdList.FOREVERPADLOG = function(message)
        message = type(message) == "string" and message:lower():match("^%s*(.-)%s*$") or ""
        if type(shared.db) ~= "table" then shared.db = ns.db end
        if not shared.db then return end
        if message == "off" then
            shared.db.padVerbose = false
            ns.Print("controller notes in chat off (still kept). /padlog on to see them again.")
        elseif message == "on" then
            shared.db.padVerbose = true
            ns.Print("controller notes in chat on.")
        else
            ns.Print("controller notes " .. (Verbose() and "on" or "off") .. "; kept by " .. table.concat(shared.members, ", ")
                .. ". Now: " .. State(ns.PadState()) .. ". /padlog on or off.")
        end
    end
end

local EVENTS = {
    "GOSSIP_SHOW", "GOSSIP_CLOSED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "MERCHANT_SHOW", "MERCHANT_CLOSED",
    "MAIL_SHOW", "MAIL_CLOSED", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_FINISHED",
    "TRAINER_SHOW", "TRAINER_CLOSED", "LOOT_OPENED", "LOOT_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GAME_PAD_ACTIVE_CHANGED",
}
local watch = CreateFrame("Frame")
for _, event in ipairs(EVENTS) do pcall(watch.RegisterEvent, watch, event) end
watch:SetScript("OnEvent", function(_, event, arg)
    if not ns.db then return end
    local what = event == "GAME_PAD_ACTIVE_CHANGED" and ("controller " .. (arg and "in use" or "put down")) or event
    pcall(ns.PadNote, what, not leader)
end)
local since = 0
watch:SetScript("OnUpdate", function(_, elapsed)
    since = since + (elapsed or 0)
    if since < 1 then return end
    since = 0
    pcall(Check)
end)

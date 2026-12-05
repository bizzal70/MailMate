-- The controller record (PadWatch.lua), the same file in each window addon:
-- two copies loaded side by side, as in the game. No game needed.

local failed = 0
local function check(ok, what)
    print((ok and "pass  " or "FAIL  ") .. what)
    if not ok then failed = failed + 1 end
end

local said = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) said[#said + 1] = text end }
date = function() return "12:00:00" end
GetTime = function() return 0 end
InCombatLockdown = function() return false end
SlashCmdList = {}
unpack = unpack or table.unpack
local scripts = {}
CreateFrame = function()
    local f = { RegisterEvent = function() end }
    f.SetScript = function(self, name, fn) scripts[#scripts + 1] = { self, name, fn } end
    return f
end
hooksecurefunc = function(owner, name, hook)
    local original = owner[name]
    owner[name] = function(...)
        local results = { original(...) }
        hook(...)
        return unpack(results)
    end
end
debugstack = function()
    return '[string "@Interface/AddOns/Blizzard_Gamepad/UI/Radials/GamepadRadial.lua"]:530: in function <x>\n'
        .. 'Interface\\AddOns\\TalentMate\\House.lua:917: in function <y>\n'
end

local function Load(name)
    local ns = { db = {}, H = {}, printed = {} }
    ns.Print = function(text) ns.printed[#ns.printed + 1] = text end
    local attached = 0
    ns.H.PadAttach = function() attached = attached + 1; return "done" end
    ns.H.PadDetach = function() end
    ns.H.PadUI = function() return true end
    local chunk = assert(loadfile(ADDON_DIR .. "/PadWatch.lua"))
    chunk(name, ns)
    return ns, function() return attached end
end

local first, attachedFirst = Load("TalentMate")
local second = Load("BagMate")
first.PadHook()
said = {}
first.PadNote("quiet unless asked")
check(#said == 0 and #first.db.padLog == 1, "out of the box: kept, never said in chat")
first.db.padLog = nil
SlashCmdList.FOREVERPADLOG("on")
check(first.db.padVerbose == true, "/padlog on is remembered")
check(ForeverPadWatch.leader == "TalentMate" and #ForeverPadWatch.members == 2, "the first loaded leads, both are listed")
check(SlashCmdList.FOREVERPADLOG ~= nil, "/padlog is there")

-- Who asked for a layer, from the game's call list.
local callers = first.PadCallers(debugstack())
check(callers[1] == "Blizzard_Gamepad/UI/Radials/GamepadRadial.lua:530", "the game's file and line: " .. tostring(callers[1]))
check(callers[2] == "TalentMate/House.lua:917", "an addon's file and line: " .. tostring(callers[2]))
check(first.PadAddonCalled(callers) and not first.PadAddonCalled({ callers[1] }), "an addon on the list is flagged, the game alone is not")
check(first.PadShortCaller(callers) == "TalentMate/House.lua:917", "chat names the addon that asked")

-- The layer hooks: the game's own calls still run; each addon keeps them, one says them.
local ran = 0
GamepadSharedUtility = { InputBindingManager = { bindingSetStack = {},
    AddBindingSet = function() ran = ran + 1 end, RemoveSet = function() ran = ran + 1 end, ClearBindings = function() ran = ran + 1 end } }
local ringScripts = {}
GamepadRadial = { IsShown = function() return false end,
    HookScript = function(_, script, fn) ringScripts[#ringScripts + 1] = { script, fn } end }
GamepadMode = { FrameControlsManager = { shownFrames = {} } }
first.PadHook()
second.PadHook()
local bindings = GamepadSharedUtility.InputBindingManager
said = {}
bindings:AddBindingSet({ name = "RadialBindings_67" })
bindings:RemoveSet({ name = "RadialBindings_67" })
bindings:AddBindingSet({ name = "Core", treatBindsAsCore = true })
bindings:ClearBindings()
check(ran == 4, "the game's own layer calls all ran")
check(#said == 3, "said once each in chat, the core layer left out: " .. #said)
check(said[1] and said[1]:find("+RadialBindings_67 ADDON <- TalentMate/House.lua:917", 1, true), "a layer line names who: " .. tostring(said[1]))
check(#first.db.padLog == 3 and #second.db.padLog == 3, "each addon keeps every layer line")
check(#ringScripts == 4, "the ring's opening and closing are watched by both")

-- Its own window handing the controller over is noted by each addon.
said = {}
check(first.H.PadAttach() == "done" and attachedFirst() == 1, "the window's own call still runs, with its result")
check(said[1] and said[1]:find("[TalentMate] window given the controller", 1, true), "and is said: " .. tostring(said[1]))

-- /padlog off: kept, not said.
SlashCmdList.FOREVERPADLOG("off")
said = {}
bindings:AddBindingSet({ name = "SmartNavigationBindings" })
check(#said == 0 and #first.db.padLog == 5, "off: kept, not said")
SlashCmdList.FOREVERPADLOG("on")

-- Stuck: the ring's layer left with the ring closed; the ring open is not.
local state = first.PadState()
state.sets = { "RadialBindings_67" }
check(first.PadStuck(state) == true, "the ring's layer left with the ring gone: stuck")
GamepadRadial.IsShown = function() return true end
state = first.PadState()
state.sets = { "RadialBindings_67" }
check(first.PadStuck(state) == false, "the ring menu open: not stuck")
check(first.PadStuck({ none = true, frames = {}, open = 0 }) == false, "no controller manager: never stuck")
check(first.PadStuck({ frames = { "X (hidden)" }, open = 0 }) == true, "a window held but gone: stuck")

if failed > 0 then error(failed .. " check(s) failed") end

-- The controller hints (PadHints.lua), against the game's own three sets of
-- pictures (names from Blizzard's InputIconTexture.lua, forever branch).
local failed = 0
local function check(ok, what)
    print((ok and "pass  hints: " or "FAIL  hints: ") .. what)
    if not ok then failed = failed + 1 end
end

local SETS = {
    xbox = { PAD1 = "gamepad-xbox1-buttona-normal", PAD2 = "gamepad-xbox1-buttonb-normal", PAD4 = "gamepad-xbox1-buttony-normal", DIRPAD = "gamepad-xbox1-dpadall-normal" },
    ps = { PAD1 = "gamepad-ps-buttoncrox-normal", PAD2 = "gamepad-ps-buttoncircle-normal", PAD4 = "gamepad-ps-buttontriangle-normal" },
    switch = { PAD1 = "gamepad-switch-128x-face-b-normal", PAD2 = "gamepad-switch-128x-face-a-normal", PAD4 = "gamepad-switch-128x-face-x-normal" },
}
local style, pad, art = "xbox", true, true
InputUtil = { IsGamepadUIEnabled = function() return pad end }
InputIconTextureSetUtility = { GetNormalActiveInputIconButtonTexture = function(key)
    local found = SETS[style][key]
    if not found then error("no such key: " .. tostring(key)) end   -- as the game does
    return found
end }
C_Texture = { GetAtlasInfo = function(atlas) return art and { width = 76 } or nil end }
local fighting = false
InCombatLockdown = function() return fighting end

-- Frames, just enough of them.
local function Frame(kind, parent)
    local f = { kind = kind, parent = parent, shown = true, scripts = {}, points = 0 }
    local any = function() end
    return setmetatable(f, { __index = {
        GetParent = function(self) return self.parent end,
        IsObjectType = function(self, what) return self.kind == what end,
        IsEnabled = function(self) return self.disabled ~= true end,
        GetText = function(self) return self.text end,
        SetText = function(self, text) self.text = text; self.sets = (self.sets or 0) + 1 end,
        GetStringWidth = function(self) return #(self.text or "") * 5 end,
        SetWidth = function(self, w) self.width = w end,
        Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
        SetScript = function(self, what, fn) self.scripts[what] = fn end,
        GetBottom = function(self) return self.bottom or 300 end,
        SetPoint = function(self, point) self.point = point end, ClearAllPoints = any,
        CreateTexture = function() return Frame("Texture") end,
        CreateFontString = function() return Frame("FontString") end,
        SetHeight = any, EnableMouse = any, SetAllPoints = any, SetColorTexture = any, SetWordWrap = any,
    } })
end
local made = {}
CreateFrame = function(kind, _, parent) local f = Frame(kind, parent); made[#made + 1] = f; return f end

local ns = {}
assert(loadfile(ADDON_DIR .. "/PadHints.lua"))("Test", ns)
local Hints = ns.PadHints

-- Pictures and names.
check(Hints.Fill("{A} Buy  {B} Close", 20) == "|A:gamepad-xbox1-buttona-normal:20:20:0:0|a Buy  |A:gamepad-xbox1-buttonb-normal:20:20:0:0|a Close", "Xbox: the game's own A and B pictures")
check(Hints.Style() == "xbox" and Hints.Say("Press {Y}.") == "Press Y.", "Xbox: chat says Y")
style = "ps"
check(Hints.Fill("{A}", 20):find("buttoncrox", 1, true) and Hints.Say("Press {Y}, {LB} or {DPAD}.") == "Press Triangle, L1 or D-pad.", "PlayStation: Cross's picture, and chat says Triangle and L1")
style = "switch"
check(Hints.Fill("{A}", 20):find("face-b", 1, true) and Hints.Say("{A} {B} {Y} {RT}") == "B A X ZR", "Nintendo: the letters printed on that controller, in the same places")
style = "xbox"
check(Hints.Fill("{DPAD} {LB}", 20):find("dpadall", 1, true) and Hints.Fill("{LB}", 20) == "LB", "a button with no picture gets its name, without an error")
check(Hints.Fill("Set {this} and {FOO}") == "Set {this} and {FOO}", "other words in braces are left alone")
art = false
Hints = nil; ns = {}; assert(loadfile(ADDON_DIR .. "/PadHints.lua"))("Test", ns); Hints = ns.PadHints
check(Hints.Fill("{A} Buy") == "A Buy", "a picture this game doesn't have: the name instead of a gap")
art = true
ns = {}; assert(loadfile(ADDON_DIR .. "/PadHints.lua"))("Test", ns); Hints = ns.PadHints

-- The game's controller menus off: its pictures are the plain ones, whatever
-- the controller. The controller itself says which it is.
do
    local label
    C_GamePad = { GetActiveDeviceID = function() return 1 end, GetDeviceMappedState = function() return label and { labelStyle = label } or nil end }
    label = "Shapes"
    check(Hints.Style() == "ps" and Hints.Fill("{B} closes, {LB}", 20) == "Circle closes, L1", "menus off, PlayStation: Circle, not a picture of B")
    label = "Reverse"
    check(Hints.Fill("{B} closes", 20) == "A closes", "menus off, Nintendo: the letter on that button")
    label = "Letters"
    check(Hints.Fill("{B}", 20):find("buttonb", 1, true), "menus off, Xbox: the picture as before")
    label = nil
    check(Hints.Style() == "xbox", "no controller: Xbox names")
    C_GamePad.GetDeviceMappedState = function() error("no") end
    check(Hints.Style() == "xbox", "and a surprise from the game is no error")
    C_GamePad = nil
end

-- What the buttons do now.
local window, other = Frame("Frame"), Frame("Frame")
local inner = Frame("Frame", window)
local current
SmartNavigation = { GetCurrentButton = function() return current end }
local buy, row, box, close = Frame("Button", inner), Frame("Button", inner), Frame("EditBox", inner), Frame("Button", window)
buy.label = Frame("FontString"); buy.label.text = "|cffffffffBuy now|r"
close.label = Frame("FontString"); close.label.text = "x"
check(Hints.Line(window) == "{B} Close", "before the cursor is anywhere, only B")
current = buy
check(Hints.Line(window) == "{A} Buy now    {B} Close", "on a button, A says that button's words, without color codes")
current = row
check(Hints.Line(window, { go = buy }) == "{A} Choose    {Y} Buy now    {B} Close", "on a row, A chooses; Y says what the green button does")
current = buy
check(Hints.Line(window, { go = buy }) == "{A} Buy now    {B} Close", "on the green button itself it isn't said twice")
current = box
check(Hints.Line(window):find("{A} Type", 1, true) == 1, "on a text box, A types")
current = close
check(Hints.Words(close) == "Close" and Hints.Line(window) == "{B} Close", "the x is called Close, and Close isn't said twice")
close.label.text = "< Back"
check(Hints.Line(window, { close = "Back" }) == "{B} Back", "a < Back button is the same as B there")
close.label.text = "x"
check(Hints.Line(window, { close = "Back" }) == "{A} Close    {B} Back", "unless B does something else there")
row.padDoes = function() return "Take it" end
current = row
check(Hints.Line(window):find("{A} Take it", 1, true) == 1, "a button can say what it does itself")
row.padDoes = nil; row.text = "A very long name of an item that would fill the bar"
check(Hints.Line(window):find("{A} Choose", 1, true) == 1, "words too long for the bar are left out")
row.text = nil
buy.disabled = true; current = buy
check(Hints.Line(window) == "{B} Close", "a grayed-out button isn't offered")
current = row
check(Hints.Line(window, { go = buy }) == "{A} Choose    {B} Close", "nor is a grayed-out green button")
current = buy
buy.disabled = nil
check(Hints.Line(window, { front = "{LB}{RB} Tabs", back = "{LT}{RT} Bags", close = "Back" }) == "{LB}{RB} Tabs    {A} Buy now    {LT}{RT} Bags    {B} Back", "a window can add hints of its own")
check(Hints.Line(other) == nil, "nothing while the cursor is in another window")
fighting = true
check(Hints.Line(window) == nil, "nor in a fight, when the buttons have their usual jobs")
fighting = false; pad = false
check(Hints.Line(window) == nil, "nor without a controller")
pad = true

-- The bar.
ns.DPad = { GoTarget = function() return buy end }
current = row
local bar = Hints.Bar(window)
check(Hints.Bar(window) == bar and not bar.shown, "one bar for each window, hidden until there is something to say")
local watch = made[#made]
watch.scripts.OnUpdate(watch, 0.1)
check(not bar.shown, "it looks a few times a second, not every frame")
watch.scripts.OnUpdate(watch, 0.15)
check(bar.shown and bar.text.text:find("buttony%-normal:26:26:0:0|a Buy now") and bar.point == "TOP", "it shows under the window: " .. bar.text.text)
for _ = 1, 5 do watch.scripts.OnUpdate(watch, 0.25) end
check(bar.text.sets == 1, "and is only written again when it changes")
style = "ps"; watch.scripts.OnUpdate(watch, 0.25)
check(bar.text.text:find("triangle", 1, true), "another controller: its pictures, at once")
style = "xbox"
window.bottom = 5; watch.scripts.OnUpdate(watch, 0.25)
check(bar.point == "BOTTOM", "no room under the window: it goes over it")
ns.DPad.GoTarget = function() return Frame("Button", other) end
watch.scripts.OnUpdate(watch, 0.25)
check(not bar.text.text:find("Green button", 1, true) and not bar.text.text:find("buttony", 1, true), "another window's green button isn't offered here")
window.padHints = function() return { close = "Back to the list" } end
watch.scripts.OnUpdate(watch, 0.25)
check(bar.text.text:find("Back to the list", 1, true), "B says where it goes")
fighting = true; watch.scripts.OnUpdate(watch, 0.25)
check(not bar.shown, "it goes away in a fight")
fighting = false; current = nil; watch.scripts.OnUpdate(watch, 0.25)
check(not bar.shown, "with the cursor put away it doesn't promise a B that won't work")
window.padCloseName = "X"; watch.scripts.OnUpdate(watch, 0.25)
check(bar.shown and bar.text.text:find("Back to the list", 1, true), "a window that borrows B itself still says so")

-- The strip: what the cursor is on, written along the bottom of the window.
do
    local saved = { UIParent, CreateFrame, GameTooltip, C_TooltipInfo, SmartNavigation, C_Timer, SetOverrideBindingClick, ClearOverrideBindings }
    local function Restore()
        UIParent, CreateFrame, GameTooltip, C_TooltipInfo, SmartNavigation, C_Timer, SetOverrideBindingClick, ClearOverrideBindings = unpack(saved, 1, 8)
    end
    local made, cursor, opened, laid = {}, nil, 0, 0
    local function Any(parent, w)
        local f = { parent = parent, shown = true, scripts = {}, w = w or 0, x = 100 }
        function f:GetParent() return self.parent end
        function f:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
        f.IsShown = f.IsVisible
        function f:Show() self.shown = true end
        function f:Hide() self.shown = false end
        function f:SetShown(on) self.shown = on end
        function f:GetRect() return self.x, 0, self.w, 600 end
        function f:GetWidth() return self.w end
        function f:GetEffectiveScale() return 1 end
        function f:SetScript(k, fn) self.scripts[k] = fn end
        function f:GetScript(k) return self.scripts[k] end
        function f:HookScript(k, fn) self.scripts[k] = fn end
        function f:SetText(t) self.text = t end
        -- Five lines of 14 in a column 280 wide.
        function f:GetStringHeight()
            local n = 0
            for line in ((self.text or "") .. "\n"):gmatch("(.-)\n") do n = n + math.max(1, math.ceil(#line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") / 45)) end
            return n * 14
        end
        return setmetatable(f, { __index = function(_, k)
            if k == "CreateFontString" or k == "CreateTexture" then return function(self) return Any(self) end end
            return type(k) == "string" and k:find("^%u") and function() end or nil
        end })
    end
    UIParent = Any(nil, 1000)
    CreateFrame = function(_, _, parent) local f = Any(parent); made[#made + 1] = f; return f end
    GameTooltip = Any(nil)
    GameTooltip.shown = false
    function GameTooltip:SetOwner(o) opened = opened + 1; self.owner = o end
    function GameTooltip:GetOwner() return self.owner end
    SetOverrideBindingClick, ClearOverrideBindings = function() end, function() end
    SmartNavigation = { GetCurrentButton = function() return cursor end }
    C_Timer = nil
    local loaded = true
    C_TooltipInfo = { GetItemByID = function(id)
        if not loaded then return nil end
        return { id = id, lines = { { leftText = "Item " .. id, leftColor = { r = 0, g = 1, b = 0 } }, { leftText = " " },
            { leftText = "Cloth", rightText = "Chest" }, { leftText = "Use: heals 50" } } }
    end }
    local space = {}
    assert(loadfile(ADDON_DIR .. "/PadHints.lua"))("Strip", space)
    local S = space.PadHints
    S.PadUI = function() return true end
    local win = Any(nil, 800)
    local strip = S.Strip(win, 34, function() laid = laid + 1; S.StripHeight(win) end)
    local watch = S.Watch(win, function() end)
    local a, b = Any(win), Any(win)
    local function Item(tip) tip:SetItemByID(7); tip:AddLine("Press to move", 0.5, 1, 0.5) end
    local function Say() local t = "" for _, c in ipairs(strip.columns) do t = t .. (c.text or "") .. "/" end return t end

    check(not S.Told(a, Item), "strip: not laid out yet, nothing is written")
    check(S.StripHeight(win) > 0 and strip.shown and Say():find("Move onto something", 1, true), "strip: no room beside the window: it's there, and says what it's for")
    cursor = a
    check(S.Told(a, Item) == false and Say():find("Item 7", 1, true) and Say():find("Cloth  Chest", 1, true) and Say():find("Use: heals 50", 1, true)
        and Say():find("Press to move", 1, true), "strip: an item in the game's words, with ours; its whole tooltip stays on X")
    check(opened == 0, "strip: no tooltip opened for it")
    strip.scripts.OnUpdate(strip)
    check(Say():find("Item 7", 1, true), "strip: it stays while the cursor does")
    cursor = b
    strip.scripts.OnUpdate(strip)
    check(not Say():find("Item 7", 1, true) and not Say():find("Move onto", 1, true), "strip: gone when the cursor moves on, and no \"Move onto something\" while it is on something")
    check(S.Told(b, function(tip) tip:SetText("Clean up bank"); tip:AddLine("Puts part stacks together.", 1, 1, 1, true) end) == true
        and Say():find("Puts part stacks", 1, true), "strip: what a button does, all of it, so nothing more to press")
    check(S.Telling(b) and not S.Telling(a), "strip: it knows what it's about")
    -- An item the game hasn't loaded: written when it arrives.
    loaded = false
    S.Told(b, Item)
    loaded = true
    watch.scripts.OnUpdate(watch, 0.25)
    check(Say():find("Use: heals 50", 1, true), "strip: an item still loading is written when it arrives")
    -- Long: down the columns, and the rest on X.
    check(S.Told(b, function(tip) for i = 1, 12 do tip:AddLine("Line " .. i) end end) == true and strip.columns[2].text:find("Line ", 1, true), "strip: a long one goes on in the next column")
    check(S.Told(b, function(tip) for i = 1, 40 do tip:AddLine("Line " .. i) end end) == false, "strip: too long for it: X has the rest")
    fighting = true
    check(S.Told(b, Item) == true, "strip: in a fight it's the strip, never a tooltip over the window")
    fighting = false
    S.itemLines = function(tip, id) tip:AddLine("For you: Better " .. id) end
    S.Told(b, Item)
    check(Say():find("For you: Better 7", 1, true), "strip: an addon's own lines for an item")
    -- Why it's there: under the name, whatever else doesn't fit.
    S.Told(b, function(tip) tip:SetItemByID(7); for i = 1, 40 do tip:AddLine("Line " .. i) end tip:First("Why one"); tip:First("Why two") end)
    
    check(Say():find("Item 7.-Why one.-Why two.-Cloth"), "strip: in the order given: " .. Say():sub(1, 200))
    -- Room beside the window, or no controller.
    S.PadUI = function() return false end
    watch.scripts.OnUpdate(watch, 0.25)
    check(laid == 1 and not strip.shown and not S.Told(b, Item), "strip: the controller put down: gone, tooltips as before")
    S.PadUI = function() return true end
    win.w = 500
    watch.scripts.OnUpdate(watch, 0.25)
    check(laid == 2 and strip.shown and S.StripHeight(win) > 0, "strip: the controller back, with room beside the window: it's there all the same")
    check(S.Told(b, Item) == false and S.Own(b) == false and opened == 0, "strip: and no tooltip opens by itself; X has it")
    win.w = 800
    check(S.StripHeight(win) > 0 and strip.shown, "strip: and without room")
    Restore()
end

-- Tooltips that keep off the window. A fresh copy, on a screen 1000 wide.
do
    local later, bound, enters = {}, {}, 0
    ForeverPadTips = nil
    local savedTip, savedTimer, savedParent, savedBinding = GameTooltip, C_Timer, UIParent, GetBindingAction
    local savedSet, savedClear, savedShift, savedCreate = SetOverrideBindingClick, ClearOverrideBindings, IsModifiedClick, CreateFrame
    -- Frames with a place (x, y from the bottom left, width, height).
    local function Placed(x, y, w, h, parent)
        local f = { x = x, y = y, w = w, h = h, parent = parent, shown = true, scripts = {}, scale = 1, alpha = 1, points = {} }
        function f:GetRect() return self.x, self.y, self.w, self.h end
        function f:GetEffectiveScale() return 1 end
        function f:GetWidth() return self.w end
        function f:GetScale() return self.scale end
        function f:SetScale(s) self.scale = s end
        function f:SetAlpha(a) self.alpha = a end
        function f:GetParent() return self.parent end
        function f:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
        function f:IsObjectType(kind) return kind == "Button" end
        function f:IsEnabled() return true end
        function f:GetScript(what) return self.scripts[what] end
        function f:SetScript(what, fn) self.scripts[what] = fn end
        function f:HookScript(what, fn)
            local old = self.scripts[what]
            self.scripts[what] = function(...) if old then old(...) end fn(...) end
        end
        function f:Show() if not self.shown then self.shown = true; self.opened = (self.opened or 0) + 1; if self.scripts.OnShow then self.scripts.OnShow(self) end end end
        function f:Hide() if self.shown then self.shown = false; self.owner = nil; if self.scripts.OnHide then self.scripts.OnHide(self) end end end
        function f:GetOwner() return self.owner end
        function f:SetOwner(owner, anchor) self:Hide(); self.owner = owner; self.anchor = anchor; self.points = {} end
        function f:ClearAllPoints() self.points = {} end
        function f:SetPoint(point, to, at) self.points = { point, to, at } end
        function f:RegisterEvent() end
        function f:RegisterForClicks() end
        function f:EnableMouse() end
        return f
    end
    UIParent = Placed(0, 0, 1000, 600)
    local tip = Placed(0, 0, 250, 200); tip.shown = false
    local equipped = Placed(300, 100, 200, 200)
    equipped.shown = false
    tip.shoppingTooltips = { equipped }
    GameTooltip = tip
    C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
    local function Soon() local list = later; later = {}; for _, fn in ipairs(list) do fn() end end
    GetBindingAction = function(key) return bound[key] and "CLICK " .. bound[key] .. ":LeftButton" or "" end
    local owner
    SetOverrideBindingClick = function(from, _, key, name) owner = from; bound[key] = name end
    ClearOverrideBindings = function() bound = {} end
    IsModifiedClick = function() return false end
    local buttons = {}
    CreateFrame = function(_, name) local f = Placed(0, 0, 1, 1); if name then buttons[name] = f end; f.last = true; buttons.last = f; return f end
    fighting, pad = false, true

    local fresh = {}
    assert(loadfile(ADDON_DIR .. "/PadHints.lua"))("Test", fresh)
    local H2 = fresh.PadHints
    local function Row(win, y)
        local r = Placed(win.x + 10, y, win.w - 20, 20, win)
        r.scripts.OnEnter = function(self) enters = enters + 1; if not H2.Own(self, "ANCHOR_RIGHT") then return end tip.x, tip.y = win.x + 20, 100; tip:Show() end
        return r
    end
    local wide = Placed(0, 50, 900, 500)
    H2.Watch(wide, function() end)
    local tick = buttons.last
    local function Tick() tick.scripts.OnUpdate(tick, 0.25) end
    local high, low = Row(wide, 500), Row(wide, 80)

    current = high
    high.scripts.OnEnter(high)
    check((tip.opened or 0) == 0, "tooltips: no room beside the window, so it never opens, not even for a moment")
    for _, r in ipairs({ low, high, low, high }) do current = r; r.scripts.OnEnter(r); Soon(); Tick() end
    check((tip.opened or 0) == 0, "tooltips: nor on any step up and down the list")
    enters = 1
    check(not tip.shown and tip.alpha == 1 and bound.PAD3 == "TestPadDetails", "tooltips: no room beside the window, so it stays off the list and X is ready")
    check(H2.Line(wide):find("{X} Details", 1, true), "tooltips: and the hints say so: " .. H2.Line(wide))
    Tick()
    check(bound.PAD3 and H2.DetailsWord(wide) == "Details", "tooltips: X stays ready while the cursor is there")
    buttons.TestPadDetails.scripts.OnClick()
    check(tip.shown and enters == 2 and tip.points[1] == "TOPLEFT" and tip.points[3] == "BOTTOMLEFT" and tip.points[2] == high, "tooltips: X shows it, under the row and not on it")
    Soon()
    check(tip.shown and tip.alpha == 1 and H2.DetailsWord(wide) == "Hide details", "tooltips: and it stays, with X to hide it")
    tip:Hide(); current = low; low.scripts.OnEnter(low)
    check(tip.shown and tip.points[1] == "BOTTOMLEFT" and tip.points[2] == low, "tooltips: details follow the cursor; low in the window they go over the row")
    buttons.TestPadDetails.scripts.OnClick()
    check(not tip.shown and H2.DetailsWord(wide) == "Details", "tooltips: X again hides them")
    current = Placed(20, 60, 20, 20, wide); Tick()
    check(not bound.PAD3 and H2.DetailsWord(wide) == nil, "tooltips: on something without a tooltip X has its usual job")

    current = high; high.scripts.OnEnter(high); Soon(); buttons.TestPadDetails.scripts.OnClick()
    -- As in the game: the window has an OnHide of its own, set after Watch,
    -- and hiding it hides the frames in it.
    local function Close()
        wide:SetScript("OnHide", function() tip:Hide() end)
        wide:Hide()
        if tick.scripts.OnHide then tick.scripts.OnHide(tick) end
    end
    check(bound.PAD3 == "TestPadDetails", "tooltips: X is ours as the window closes")
    Close(); wide.shown = true
    check(not bound.PAD3 and wide.padDetails == false, "tooltips: closing the window gives X back and starts afresh")
    high.scripts.OnEnter(high)
    check(bound.PAD3 == "TestPadDetails", "tooltips: open again, X is ready again")
    -- Even if nothing told us it closed.
    wide.shown = false
    owner.scripts.OnUpdate(owner, 0.02)
    check(not bound.PAD3, "tooltips: X is never kept with no window of ours open")
    wide.shown = true
    fighting = true; high.scripts.OnEnter(high); Soon()
    check(tip.shown and tip.alpha == 1 and not bound.PAD3, "tooltips: in a fight they show as the game does, and X is left alone")
    fighting = false; tip:Hide()
    pad = false; high.scripts.OnEnter(high); equipped.shown = true; Soon()
    check(tip.shown and tip.alpha == 1 and not equipped.shown and #tip.points == 0, "tooltips: with a mouse it stays where it was, only the Equipped one goes")
    tip:Hide(); equipped.shown = true
    IsModifiedClick = function() return true end; high.scripts.OnEnter(high); Soon()
    check(equipped.shown, "tooltips: unless Shift asks for it")
    IsModifiedClick = function() return false end; tip:Hide(); equipped.shown = false; pad = true
    wide.shown = false

    local small = Placed(50, 50, 400, 500)
    H2.Watch(small, function() end)
    local mid = Row(small, 300)
    current = mid; mid.scripts.OnEnter(mid); Soon()
    check(tip.shown and tip.points[1] == "TOPLEFT" and tip.points[2] == small and tip.points[3] == "TOPRIGHT" and not bound.PAD3, "tooltips: with room it goes beside the window")
    tip:Hide(); small.x = 590; mid.x = 600; mid.scripts.OnEnter(mid); Soon()
    check(tip.points[1] == "TOPRIGHT" and tip.points[3] == "TOPLEFT", "tooltips: on the left when that's where the room is")
    tip:Hide(); tip.w = 700; mid.scripts.OnEnter(mid); Soon()
    check(tip.scale < 1 and tip.scale >= 0.75, "tooltips: wider than the room, a bit smaller")
    tip:Hide()
    check(tip.scale == 1, "tooltips: and its own size again afterwards")
    tip.w = 250; small.shown = false

    local talents = Placed(0, 50, 900, 500); talents.padTipsOn = true
    H2.Watch(talents, function() end)
    local node = Row(talents, 400); current = node
    node.scripts.OnEnter(node); Soon()
    -- Another addon's panel in this window asks this copy.
    local guest = {}
    assert(loadfile(ADDON_DIR .. "/PadHints.lua"))("Guest", guest)
    tip:Hide()
    check(guest.PadHints.Own(node, "ANCHOR_RIGHT") and tip.points[2] == node, "tooltips: a panel of another addon in the window follows the window's rule")
    node.scripts.OnEnter(node)
    check(tip.shown and H2.DetailsWord(talents) == "Hide details", "tooltips: a window made for reading them starts with details on")
    tip:Hide()
    local elsewhere = Placed(0, 0, 10, 10); H2.Own(elsewhere, "ANCHOR_TOP"); tip:Show(); Soon()
    check(tip.shown and tip.anchor == "ANCHOR_TOP" and #tip.points == 0, "tooltips: anyone else's are left alone")

    GameTooltip, C_Timer, UIParent, GetBindingAction = savedTip, savedTimer, savedParent, savedBinding
    SetOverrideBindingClick, ClearOverrideBindings, IsModifiedClick, CreateFrame = savedSet, savedClear, savedShift, savedCreate
end

if failed > 0 then error(failed .. " failed") end

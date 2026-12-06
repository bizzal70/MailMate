local _, ns = ...

-- Where the controller's D-pad goes next. The game's own cursor jumps to the
-- nearest middle point within 45 degrees, so from a wide row it lands on
-- something off to the side, and in the bags it counts slots instead of
-- looking. This works it out the way the eye does and tells the game, button
-- by button, as the cursor arrives on each:
--   * Down and Up keep to the same column: what is straight below or above
--     wins, then the nearest to the side.
--   * Left and Right keep to the same row, and only cross to another part of
--     the window when nothing is level.
--   * Back the way you came goes back to where you were.
--   * In a list, Up and Down go row by row, scrolling as needed.
-- Only the game's own settings for this are used (made safe for addons), and
-- never in a fight; in a fight the game's own cursor takes over again.

local H = ns.H or {}
local Pad = {}
H.Pad = Pad
ns.DPad = Pad

local BACK = { UP = "DOWN", DOWN = "UP", LEFT = "RIGHT", RIGHT = "LEFT" }
local WAYS = { "UP", "DOWN", "LEFT", "RIGHT" }
Pad.WAYS = WAYS

local function Fighting() return InCombatLockdown and InCombatLockdown() and true or false end

function Pad.Allowed()
    return type(SMART_NAV_INPUT_DIRECTION) == "table" and type(SmartNavigation_AddJumpNavigationOverride) == "function" and not Fighting()
end

-- A box: l, r, b, t and its middle, from a frame (nil when not on screen).
function Pad.Box(frame)
    local get = frame.GetScaledRect or frame.GetRect
    if not get then return nil end
    local ok, l, b, w, h = pcall(get, frame)
    if not (ok and type(l) == "number" and type(b) == "number" and type(w) == "number" and type(h) == "number") then return nil end
    if w <= 0 or h <= 0 then return nil end
    return { l = l, b = b, r = l + w, t = b + h, w = w, h = h, cx = l + w / 2, cy = b + h / 2, frame = frame }
end

-- The best of `boxes` to go to from `from`, going `way`. strict: Left and
-- Right only go to what is level (for the bags, a grid).
function Pad.Best(from, boxes, way, strict)
    local best, bestScore
    local vertical = way == "UP" or way == "DOWN"
    for _, c in ipairs(boxes) do
        if c ~= from and c.frame ~= from.frame then
            local ahead, gap
            if way == "DOWN" then ahead, gap = c.cy < from.b + 1 and c.t < from.cy, from.b - c.t
            elseif way == "UP" then ahead, gap = c.cy > from.t - 1 and c.b > from.cy, c.b - from.t
            elseif way == "RIGHT" then ahead, gap = c.cx > from.r - 1 and c.l > from.cx, c.l - from.r
            else ahead, gap = c.cx < from.l + 1 and c.r < from.cx, from.l - c.r end
            if ahead then
                gap = math.max(0, gap)
                local side, diff
                if vertical then
                    side = math.max(0, c.l - from.r, from.l - c.r)
                    diff = math.abs(c.cx - from.cx)
                    -- From a wide row, what lines up with its left end.
                    if from.w > 2 * c.w then diff = math.min(diff, math.abs(c.l - from.l)) end
                else
                    side = math.max(0, c.b - from.t, from.b - c.t)
                    diff = math.abs(c.cy - from.cy)
                end
                local fine = side == 0 or vertical
                    or (not strict and (from.part == nil or c.part == from.part))
                if fine then
                    local score = gap + 3 * side + 0.15 * diff
                    -- What is level (or in line, going Up and Down) always first;
                    -- else what is nearest that way, however far across.
                    if side > 0 then score = 100000 + 3 * side + 0.2 * gap end
                    if not bestScore or score < bestScore then best, bestScore = c, score end
                end
            end
        end
    end
    return best
end

-- Tells the game where `way` goes from `button` (nil: the game decides).
local function Set(button, way, to)
    button.padSet = button.padSet or {}
    if button.padSet[way] == to then return end
    local ok = pcall(SmartNavigation_AddJumpNavigationOverride, button, SMART_NAV_INPUT_DIRECTION[way], to)
    if ok then button.padSet[way] = to end
end
Pad.Set = Set

function Pad.Clear(button)
    if not (type(button) == "table" and button.padSet and Pad.Allowed()) then return end
    for _, way in ipairs(WAYS) do Set(button, way, nil) end
end

----------------------------------------------------------------------------
-- The add-on's own window
----------------------------------------------------------------------------

local function Ignored(frame)
    if frame.padSkip then return true end
    if type(SmartNavigation_IsFrameIgnored) == "function" then
        local ok, yes = pcall(SmartNavigation_IsFrameIgnored, frame)
        if ok and yes then return true end
    end
    return false
end

local function Focusable(frame)
    local ok, yes = pcall(function()
        if frame:IsObjectType("Button") or frame:IsObjectType("EditBox") then return true end
        return frame:GetScript("OnMouseUp") ~= nil or frame:GetScript("OnMouseDown") ~= nil
    end)
    return ok and yes
end

local function Inside(box, x, y) return x > box.l and x < box.r and y > box.b and y < box.t end

-- Everything the cursor can stop on, as boxes. Each knows which part of the
-- window it is in (the top bar, the page, the bottom bar) and the cover
-- (a panel shown over the rest) it is in, if any.
function Pad.Collect(root)
    local found, covers = {}, {}
    local function Walk(frame, part, clip, cover)
        if not frame:IsVisible() or Ignored(frame) then return end
        if frame.padCover then
            local box = Pad.Box(frame)
            if box then covers[#covers + 1] = box; cover = box end
        end
        if frame ~= root and Focusable(frame) then
            local box = Pad.Box(frame)
            if box and (not clip or Inside(clip, box.cx, box.cy)) then
                box.part, box.cover = part, cover
                found[#found + 1] = box
            end
        end
        local scrolls = frame.IsObjectType and frame:IsObjectType("ScrollFrame")
        if scrolls then clip = Pad.Box(frame) or clip end
        for _, child in ipairs({ frame:GetChildren() }) do
            Walk(child, part or (frame == root and child) or nil, clip, cover)
        end
    end
    Walk(root, nil, nil, nil)
    -- What a shown panel covers can't be reached.
    if #covers > 0 then
        local open = {}
        for _, box in ipairs(found) do
            local hidden = false
            if not box.cover then
                for _, cover in ipairs(covers) do if Inside(cover, box.cx, box.cy) then hidden = true end end
            end
            if not hidden then open[#open + 1] = box end
        end
        found = open
    end
    return found
end

-- The row before or after in the same list, also when scrolled out of sight.
local function NextRow(row, by)
    local rows = row.padList and row.padList.rows
    if not rows then return nil end
    local index = row.padIndex + by
    while rows[index] do
        local other = rows[index]
        if not other:IsShown() then return nil end
        if not other.padSkip then return other end
        index = index + by
    end
end

local last, cameBack
function Pad.Work(button, root)
    if not (button and root and Pad.Allowed()) then return end
    local boxes = Pad.Collect(root)
    local from
    for _, box in ipairs(boxes) do if box.frame == button then from = box end end
    from = from or Pad.Box(button)
    if not from then return end
    if not from.cover then
        -- On a cover, stay on it; elsewhere, keep off covers.
        local open = {}
        for _, box in ipairs(boxes) do if not box.cover then open[#open + 1] = box end end
        boxes = open
    else
        local mine = {}
        for _, box in ipairs(boxes) do if box.cover and box.cover.frame == from.cover.frame then mine[#mine + 1] = box end end
        boxes = mine
    end
    for _, way in ipairs(WAYS) do
        local to
        local pin = button.padPins and button.padPins[way]
        if pin and pin:IsVisible() then to = pin end
        if not to and cameBack and cameBack.button == button and cameBack.way == way and cameBack.to:IsVisible() then to = cameBack.to end
        if not to and button.padList and (way == "UP" or way == "DOWN") then to = NextRow(button, way == "UP" and -1 or 1) end
        if not to then
            local best = Pad.Best(from, boxes, way)
            to = best and best.frame
        end
        Set(button, way, to)
    end
end

-- The cursor has come to `button` (the game says so).
function Pad.Arrived(button, root)
    if last and last ~= button and last.padSet then
        for _, way in ipairs(WAYS) do
            if last.padSet[way] == button then cameBack = { button = button, way = BACK[way], to = last } end
        end
    end
    if cameBack and cameBack.button ~= button then cameBack = nil end
    last = button
    if button.padList and button.padList.Reveal then pcall(button.padList.Reveal, button.padList, button) end
    Pad.Work(button, root)
end

-- Follows the game's cursor on `root` (the add-on's window).
function Pad.Follow(root)
    root.SmartNavigationOnSelect = function(_, button)
        if ns.Try then ns.Try("pad", Pad.Arrived, button, root) else pcall(Pad.Arrived, button, root) end
    end
    -- Things move under the cursor (a list fills in, a panel opens): look again now and then.
    -- Only with the controller in use; on the same button, once a second
    -- (a new button is worked out as the cursor arrives on it).
    local since, sameFor, lastButton = 0, 0, nil
    local watch = CreateFrame("Frame", nil, root)
    watch:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.25 then return end
        sameFor = sameFor + since
        since = 0
        if not (SmartNavigation and SmartNavigation.GetCurrentButton and Pad.Allowed()) then return end
        if Pad.PadUI and not Pad.PadUI() then return end
        local ok, button = pcall(SmartNavigation.GetCurrentButton, SmartNavigation)
        if not (ok and button and button.IsVisible and button:IsVisible()) then return end
        if button == lastButton and sameFor < 1 then return end
        lastButton, sameFor = button, 0
        local up = button
        while up and up ~= root do up = up:GetParent() end
        if up == root then pcall(Pad.Work, button, root) end
    end)
end

-- The same, for a fixed grid of boxes (the bags): worked out once, all at
-- once, so it holds in a fight too.
function Pad.Grid(boxes)
    if not Pad.Allowed() then return end
    for _, from in ipairs(boxes) do
        for _, way in ipairs(WAYS) do
            local best = Pad.Best(from, boxes, way, true)
            Set(from.frame, way, best and best.frame or nil)
        end
    end
end

----------------------------------------------------------------------------
-- Any other window of the add-on: the controller's cursor goes into it
-- while it is open (A presses, B closes, the D-pad moves as above).
----------------------------------------------------------------------------

local function PadUI()
    if not (InputUtil and InputUtil.IsGamepadUIEnabled) then return false end
    local ok, yes = pcall(InputUtil.IsGamepadUIEnabled)
    return ok and yes and true or false
end
Pad.PadUI = PadUI

local function Manager() return type(GamepadMode) == "table" and GamepadMode.FrameControlsManager or nil end

local windows, late = {}, nil
function Pad.Window(window)
    if not window or windows[window] then return end
    windows[window] = { on = false }
    local state = windows[window]
    local function Attach()
        if state.on or not window:IsShown() or Fighting() or not PadUI() then return end
        local manager = Manager()
        if not (manager and manager.FrameShown and manager.FrameHidden) then return end
        state.on = pcall(manager.FrameShown, manager, window)
    end
    local function Detach()
        if not state.on then return end
        if Fighting() then state.stale = true; return end   -- let go once the fight is over
        local manager = Manager()
        if manager then pcall(manager.FrameHidden, manager, window) end
        state.on, state.stale = false, false
    end
    state.attach, state.detach = Attach, Detach
    window.SmartNavigationCloseHandler = function() window:Hide(); return true end
    window:HookScript("OnShow", function()
        if C_Timer and C_Timer.After then C_Timer.After(0, function() pcall(Attach) end) else pcall(Attach) end
    end)
    window:HookScript("OnHide", function() pcall(Detach) end)
    Pad.Follow(window)
    -- What is on the window changes (rows fill in, tabs switch): let the
    -- game's cursor see it again now and then.
    local since = 0
    local look = CreateFrame("Frame", nil, window)
    look:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 1 then return end
        since = 0
        if state.on and not Fighting() and SmartNavigation and SmartNavigation.RefreshButtonGroups then
            pcall(SmartNavigation.RefreshButtonGroups, SmartNavigation, window)
        end
    end)
    if not late then
        late = CreateFrame("Frame")
        pcall(late.RegisterEvent, late, "PLAYER_REGEN_ENABLED")
        pcall(late.RegisterEvent, late, "GAME_PAD_ACTIVE_CHANGED")
        late:SetScript("OnEvent", function(_, event, active)
            if event == "GAME_PAD_ACTIVE_CHANGED" then
                -- The keyboard or mouse took over: the game forgot the
                -- windows. Back on the controller, hand them over again.
                for _, info in pairs(windows) do info.on = false end
                if not (active and C_Timer and C_Timer.After) then return end
                C_Timer.After(0.3, function()
                    for frame, info in pairs(windows) do
                        if frame:IsShown() then pcall(info.attach) end
                    end
                end)
                return
            end
            for frame, info in pairs(windows) do
                if info.stale and not frame:IsShown() then pcall(info.detach)
                elseif frame:IsShown() then pcall(info.attach) end
            end
        end)
    end
    if window:IsShown() then pcall(Attach) end
end

local _, ns = ...

-- The MailMate window: stands in for the game's mail window. This file is
-- the window itself: its frame, tabs, the list and button pieces the views
-- are built from, its two sizes, the controller, and swapping with the
-- game's window. The views are HouseInbox, HouseSend, HouseQuick, HouseAlts.
--
-- The game's window has to stay open underneath: closing it ends the visit.
-- So it is drawn invisibly small instead. Nothing of it is hooked, called or
-- typed into (that marks it as touched by an addon, and its controller steps
-- are then blocked: seen in Forever). Mail goes straight through the game's
-- own mail functions.
--
-- Controller: Forever's own navigation moves around any window registered
-- with its FrameControlsManager. The D-pad moves, A presses, B goes back, LT
-- and RT go between this window and the bags, all the game's doing; the
-- window adds LB and RB for its tabs.

local H = {}
ns.H = H

H.WIDTH = 920
local COMPACT = { name = "compact", row = 30, button = 26, height = 560, scale = 0.9 }
-- Auto with a controller: as big on screen as the game's own windows.
local NORMAL = { name = "normal", row = 40, button = 34, height = 610, scale = 0.92 }
local ROOMY = { name = "roomy", row = 42, button = 36, height = 610, scale = 1.15 }
H.HEAD, H.FOOT, H.PAD = 42, 30, 10
H.M = COMPACT

local TABS = {
    { key = "inbox", label = "Inbox" }, { key = "send", label = "Send" },
    { key = "quick", label = "Quick send" }, { key = "alts", label = "Your characters" },
}
local ARM_TIME = 4
local BAR = 22               -- a list's scroll bar: wide enough for a thumb
local TINY = 0.001

local frame, footer, hintText, moneyText, sizeButton, backButton
local views, layouts, buttons, tabButtons = {}, {}, {}, {}
local useGame = false        -- this visit, the game's window was asked for
local padSeen = false        -- a controller was used this session
local concealed, savedScale = false, nil

local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end
H.Call = Call

----------------------------------------------------------------------------
-- The pieces
----------------------------------------------------------------------------

-- A button. style: "go" (green, the main thing to do), "tab", or plain.
function H.Button(parent, text, width, onClick, style)
    local button = CreateFrame("Button", nil, parent)
    button.baseWidth = width
    button:SetSize(width, H.M.button)
    button.fill = ns.Fill(button, 0.16, 0.12, 0.08, 1)
    if style == "go" then button.fill:SetColorTexture(0.12, 0.32, 0.14, 1) end
    ns.Outline(button, 0.5)
    -- Strong enough to follow with a controller (the game lights the
    -- button it is on).
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.82, 0.3, 0.28)
    button.label = button:CreateFontString(nil, "OVERLAY", style == "go" and "GameFontNormalLarge" or "GameFontHighlight")
    button.label:SetPoint("CENTER")
    button:SetScript("OnClick", function() ns.Try("press " .. text, onClick, button) end)
    function button:SetLabel(value)
        self.label:SetText(value)
        local needed = ns.TextWidth(self.label)
        local glyph = self.glyph and self.glyph:IsShown() and 32 or 0
        if needed and not self.fixed then self:SetWidth(math.max(self.baseWidth, math.ceil(needed + 20 + glyph))) end
    end
    function button:Allow(yes)
        self.allowed = yes and true or false
        self:SetEnabled(self.allowed)
        self:SetAlpha(yes and 1 or 0.4)
    end
    button:SetLabel(text)
    button.allowed = true
    buttons[#buttons + 1] = button
    return button
end

-- The controller's Y button, drawn on `button` left of its words: the game's
-- own picture of it when it has one, else a yellow Y in a round badge. Y
-- presses the green button showing it: of those on screen, the one with the
-- lowest rank (1 = the main thing to do there). Shown only with a controller.
local goButtons = {}
function H.PadGlyph(button, rank)
    local glyph = CreateFrame("Frame", nil, button)
    glyph:SetSize(26, 26)
    glyph:SetPoint("LEFT", 10, 0)
    local art = glyph:CreateTexture(nil, "ARTWORK")
    art:SetAllPoints()
    local atlas
    local util = InputIconTextureSetUtility
    if type(util) == "table" and type(util.GetNormalActiveInputIconButtonTexture) == "function" then
        for _, key in ipairs({ GAMEPAD_FACE_TOP or false, "PAD4" }) do
            if key and not atlas then
                local ok, found = pcall(util.GetNormalActiveInputIconButtonTexture, key)
                if ok and type(found) == "string" and found ~= "" then atlas = found end
            end
        end
    end
    local known = atlas and C_Texture and C_Texture.GetAtlasInfo and Call(C_Texture.GetAtlasInfo, atlas)
    if known and pcall(art.SetAtlas, art, atlas) then
        H.glyphFrom = "game: " .. atlas
    else
        art:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
        art:SetVertexColor(0.98, 0.78, 0.12, 1)
        local ring = glyph:CreateTexture(nil, "BACKGROUND")
        ring:SetPoint("TOPLEFT", -2, 2)
        ring:SetPoint("BOTTOMRIGHT", 2, -2)
        ring:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
        ring:SetVertexColor(0.05, 0.05, 0.05, 0.9)
        local letter = glyph:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        letter:SetPoint("CENTER", 0, 0)
        letter:SetText("Y")
        letter:SetTextColor(0.12, 0.09, 0.02)
        H.glyphFrom = "drawn"
    end
    glyph:Hide()
    glyph.art, glyph.atlas = art, known and atlas or nil
    button.glyph, button.yRank = glyph, rank or 1
    goButtons[#goButtons + 1] = button
end

-- The green button Y would press now: on screen, lowest rank.
function H.GoTarget()
    local best
    for _, button in ipairs(goButtons) do
        if button:IsVisible() and button.allowed ~= false and (not best or button.yRank < best.yRank) then best = button end
    end
    return best
end

-- The Y picture on that button only; its words move over to make room.
function H.MarkGo()
    local target = H.PadUI() and H.GoTarget()
    for _, button in ipairs(goButtons) do
        local on = button == target
        -- The picture follows the controller in use.
        if on and button.glyph.atlas then
            local atlas = ns.PadHints.Atlas("Y")
            if atlas and atlas ~= button.glyph.atlas and pcall(button.glyph.art.SetAtlas, button.glyph.art, atlas) then button.glyph.atlas = atlas end
        end
        if button.glyphOn ~= on then
            button.glyphOn = on
            button.glyph:SetShown(on)
            button.label:ClearAllPoints()
            button.label:SetPoint("CENTER", on and 15 or 0, 0)
            button:SetLabel(button.label:GetText() or "")
        end
    end
end

function H.Text(parent, font, justify)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    label:SetJustifyH(justify or "LEFT")
    return label
end

function H.Box(parent, width, numeric, letters)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, H.M.button)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlight")
    box:SetTextInsets(8, 8, 0, 0)
    if numeric then box:SetNumeric(true); box:SetJustifyH("RIGHT") end
    if letters then box:SetMaxLetters(letters) end
    ns.Fill(box, 0.02, 0.02, 0.03, 1)
    ns.Outline(box, 0.5)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    if numeric then
        -- Typing over: a tap selects what's there.
        box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        box:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
    end
    buttons[#buttons + 1] = box
    return box
end

-- A panel with a slightly lighter body.
function H.Panel(parent)
    local panel = CreateFrame("Frame", nil, parent)
    ns.Fill(panel, 0.09, 0.08, 0.08, 0.9)
    ns.Outline(panel, 0.25)
    return panel
end

-- A list. columns = { { key, title, width, justify } } right of the name,
-- last one rightmost. fill(row, item) sets row.icon / row.name / row[key];
-- click(item, row), tip(item, row). Mouse wheel, a finger or the mouse
-- dragging the rows, and the game's controller navigation all scroll it.
function H.List(parent, options)
    local list = { items = {}, rows = {}, shown = 0 }
    local head = options.columns and not options.noHead and 24 or 0
    local box = H.Panel(parent)
    list.frame = box
    local scroll = CreateFrame("ScrollFrame", nil, box)
    scroll:SetPoint("TOPLEFT", 1, -1 - head)
    scroll:SetPoint("BOTTOMRIGHT", -BAR, 1)
    scroll:EnableMouseWheel(true)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(10, 10)
    scroll:SetScrollChild(content)
    list.scroll, list.content = scroll, content

    list.heads = {}
    local x = -10
    for index = #(options.columns or {}), 1, -1 do
        local column = options.columns[index]
        column.x = x
        if head > 0 then
            local title = H.Text(box, "GameFontNormalSmall", column.justify or "RIGHT")
            title:SetPoint("TOPRIGHT", x - BAR, -7)
            title:SetWidth(column.width)
            title:SetWordWrap(false)
            title:SetText(column.title or "")
            list.heads[column.key] = title
        end
        x = x - column.width - 8
    end
    list.nameRight = x
    if head > 0 and options.nameTitle then
        local title = H.Text(box, "GameFontNormalSmall")
        title:SetPoint("TOPLEFT", 8, -7)
        title:SetText(options.nameTitle)
    end

    -- The scroll bar: grab its handle and slide, or press above or below it.
    local bar = CreateFrame("Frame", nil, box)
    bar:SetPoint("TOPRIGHT", -1, -1 - head)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetWidth(BAR - 3)
    bar:EnableMouse(true)
    bar:EnableMouseWheel(true)
    ns.Fill(bar, 0, 0, 0, 0.35)
    -- Nothing for the controller to stop on.
    if SmartNavigation_MarkFrameIgnored then pcall(SmartNavigation_MarkFrameIgnored, bar) end
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(BAR - 7)
    list.bar = bar
    local held, over = nil, false   -- held: how far down the handle it was grabbed
    local function Tint()
        thumb:SetColorTexture(0.85, 0.63, 0.40, held and 1 or (over and 0.85 or 0.6))
    end
    Tint()
    list.empty = H.Text(box, "GameFontHighlight", "CENTER")
    list.empty:SetPoint("TOPLEFT", 24, -44)
    list.empty:SetPoint("TOPRIGHT", -24, -44)
    list.empty:SetTextColor(0.7, 0.7, 0.7)

    local function Range()
        return math.max(0, (tonumber(list.total) or 0) - (tonumber(scroll:GetHeight()) or 0))
    end
    local function PlaceThumb()
        local range, view = Range(), tonumber(scroll:GetHeight()) or 1
        bar:SetShown(range > 0)
        if range > 0 then
            local size = math.max(44, view * view / (view + range))
            local at = (tonumber(list.at) or 0) / range * (view - size)
            thumb:SetHeight(size)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOP", bar, "TOP", 0, -at)
            list.thumbSize, list.thumbAt = size, at
        end
    end
    -- The controller's cursor came to `row`: scroll it into sight, with a
    -- row to spare above and below.
    function list:Reveal(row)
        local height, view = tonumber(row:GetHeight()) or 0, tonumber(scroll:GetHeight()) or 0
        if height <= 0 or view <= 0 then return end
        local top, at = (row.padIndex - 1) * height, tonumber(self.at) or 0
        if top - height < at then self:ScrollTo(top - height)
        elseif top + 2 * height > at + view then self:ScrollTo(top + 2 * height - view) end
    end
    function list:ScrollTo(offset)
        self.at = math.max(0, math.min(Range(), offset or 0))
        scroll:SetVerticalScroll(self.at)
        PlaceThumb()
    end
    scroll:SetScript("OnMouseWheel", function(_, delta)
        list:ScrollTo((list.at or 0) - delta * H.M.row * 2)
    end)
    -- The game's controller navigation scrolls by itself: keep up with it.
    scroll:SetScript("OnVerticalScroll", function(_, offset)
        if type(offset) == "number" then list.at = offset; PlaceThumb() end
    end)
    scroll:SetScript("OnSizeChanged", function() list:Refresh() end)

    bar:SetScript("OnMouseWheel", function(_, delta) list:ScrollTo((list.at or 0) - delta * H.M.row * 2) end)
    -- How far down the bar the pointer is.
    local function Pointer()
        local _, y = GetCursorPosition()
        local top = tonumber(bar:GetTop())
        return top and top - y / (bar:GetEffectiveScale() or 1)
    end
    local function SlideTo(at)
        local room = (tonumber(scroll:GetHeight()) or 1) - (list.thumbSize or 44)
        if room > 0 then list:ScrollTo(at / room * Range()) end
    end
    local function Let() held = nil; bar:SetScript("OnUpdate", nil); Tint() end
    bar:SetScript("OnMouseDown", function(_, button)
        local at = button == "LeftButton" and Range() > 0 and Pointer()
        if not at then return end
        local from, size = list.thumbAt or 0, list.thumbSize or 44
        if at >= from and at <= from + size then
            held = at - from
        else
            -- Off the handle: bring its middle here and hold it there.
            held = size / 2
            SlideTo(at - held)
        end
        Tint()
        bar:SetScript("OnUpdate", function()
            if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then Let(); return end
            local now = Pointer()
            if now and held then SlideTo(now - held) end
        end)
    end)
    bar:SetScript("OnMouseUp", Let)
    bar:SetScript("OnHide", Let)
    bar:SetScript("OnEnter", function() over = true; Tint() end)
    bar:SetScript("OnLeave", function() over = false; Tint() end)

    local dragFrom, dragAt
    local drag = CreateFrame("Frame", nil, box)
    drag:Hide()
    drag:SetScript("OnUpdate", function(self)
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then self:Hide(); return end
        local _, y = GetCursorPosition()
        local scale = scroll:GetEffectiveScale() or 1
        list:ScrollTo(dragAt + (y - dragFrom) / scale)
    end)
    local function StartDrag()
        local _, y = GetCursorPosition()
        dragFrom, dragAt = y, list.at or 0
        drag:Show()
    end
    local function StopDrag() drag:Hide() end

    local function MakeRow(index)
        local row = CreateFrame("Button", nil, content)
        row.stripe = ns.Fill(row, 1, 1, 1, index % 2 == 0 and 0.035 or 0)
        row.chosen = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.chosen:SetAllPoints()
        row.chosen:SetColorTexture(0.85, 0.63, 0.40, 0.25)
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 0.82, 0.3, 0.20)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetPoint("LEFT", 5, 0)
        row.name = H.Text(row, "GameFontHighlight")
        row.name:SetWordWrap(false)
        row.name:SetPoint("LEFT", options.icon and 10 or 8, 0)
        row.name:SetPoint("RIGHT", row, "RIGHT", list.nameRight, 0)
        for _, column in ipairs(options.columns or {}) do
            local text = H.Text(row, column.font or "GameFontHighlight", column.justify or "RIGHT")
            text:SetPoint("RIGHT", column.x, 0)
            text:SetWidth(column.width)
            text:SetWordWrap(false)
            row[column.key] = text
        end
        row:RegisterForDrag("LeftButton")
        row:SetScript("OnDragStart", StartDrag)
        row:SetScript("OnDragStop", StopDrag)
        row:SetScript("OnClick", function(self)
            if self.more then list.shown = list.shown + 60; list:Refresh(); H.PadRefresh()
            elseif self.item and not self.item.head and options.click then ns.Try("row", options.click, self.item, self) end
        end)
        row:SetScript("OnEnter", function(self)
            list.tipRow = nil
            if self.item and not self.item.head and options.tip then
                list.tipRow = self
                ns.Try("tip", options.tip, self.item, self)
            end
        end)
        row:SetScript("OnLeave", function() list.tipRow = nil; GameTooltip:Hide() end)
        -- For the controller: which list and where in it.
        row.padList, row.padIndex = list, index
        list.rows[index] = row
        return row
    end

    function list:Refresh()
        local height, width = H.M.row, math.max(10, (tonumber(scroll:GetWidth()) or 10))
        local count = math.min(#self.items, math.max(60, self.shown))
        local more = #self.items > count
        local rows = count + (more and 1 or 0)
        for index = 1, math.max(rows, #self.rows) do
            local row = self.rows[index]
            if index <= rows then
                row = row or MakeRow(index)
                row:SetSize(width, height)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 0, -(index - 1) * height)
                row.icon:SetSize(height - 8, height - 8)
                row.more = index > count
                row.item = not row.more and self.items[index] or nil
                -- A heading among the items: { head = "its words" }.
                local head = row.item and row.item.head
                row:SetEnabled(not head)
                -- The game's controller cursor would stop on a heading too.
                if (row.padSkip or false) ~= (head ~= nil) then
                    row.padSkip = head ~= nil
                    local mark = _G[head and "SmartNavigation_MarkFrameIgnored" or "SmartNavigation_ClearIgnoreStatus"]
                    if mark then pcall(mark, row) end
                end
                row.icon:SetShown((options.icon and not row.more and not head) and true or false)
                row.name:ClearAllPoints()
                row.name:SetPoint("LEFT", (options.icon and not head) and height or 8, 0)
                row.name:SetPoint("RIGHT", row, "RIGHT", self.nameRight, 0)
                for _, column in ipairs(options.columns or {}) do row[column.key]:SetText("") end
                if row.more then
                    row.name:SetText(("Show more (%d)"):format(#self.items - count))
                    row.name:SetTextColor(1, 0.82, 0.3)
                    row.chosen:Hide()
                elseif head then
                    row.name:SetText(head)
                    row.name:SetTextColor(1, 0.82, 0.3)
                    row.chosen:Hide()
                else
                    row.name:SetTextColor(1, 1, 1)
                    row.icon:SetDesaturated(false)
                    options.fill(row, row.item)
                    row.chosen:SetShown((options.chosen and options.chosen(row.item)) and true or false)
                end
                row:Show()
            elseif row then
                row:Hide()
                row.item = nil
            end
        end
        self.total = rows * height
        content:SetSize(width, math.max(1, self.total))
        -- The tooltip up for a row says what the row holds now, or goes when
        -- the row does (its stack was sent, another tab took its place).
        local tipRow = self.tipRow
        if tipRow then
            if not tipRow:IsVisible() then
                self.tipRow = nil
            elseif tipRow.item and not tipRow.item.head then
                ns.Try("tip", options.tip, tipRow.item, tipRow)
            else
                self.tipRow = nil
                GameTooltip:Hide()
            end
        end
        self:ScrollTo(self.at)
    end
    function list:SetItems(items, message, keep)
        self.items = items
        if not keep then self.at, self.shown = 0, 0 end
        self.empty:SetText(message or "")
        self.empty:SetShown(#items == 0)
        self:Refresh()
    end
    layouts[#layouts + 1] = function() list:Refresh() end
    return list
end

-- Two presses: the first says what a second will do, for a few seconds.
-- Returns true when this is the second press on the same thing.
local armed
function H.Armed(button, thing)
    return armed and armed.button == button and armed.thing == thing and GetTime() - armed.at <= ARM_TIME or false
end
function H.Arm(button, thing, label, refresh)
    if H.Armed(button, thing) then armed = nil; return true end
    armed = { button = button, thing = thing, at = GetTime() }
    local mine = armed
    button:SetLabel(label)
    if C_Timer and C_Timer.After then
        C_Timer.After(ARM_TIME + 0.1, function() if armed == mine then armed = nil; ns.Try("refresh", refresh) end end)
    end
    return false
end
function H.Disarm() armed = nil end

local QUALITY = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 } }
function H.QualityColor(quality)
    local color = type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[quality]
    if type(color) == "table" and color.r then return color.r, color.g, color.b end
    color = QUALITY[quality] or QUALITY[1]
    return color[1], color[2], color[3]
end

-- Beside the window, or over `at` where there is no room.
function H.Tip(owner, fill, at)
    -- With a controller and no room beside the window: on its strip.
    if ns.PadHints.Told(owner, fill) then GameTooltip:Hide(); return end
    -- With a controller: beside the window, by the row, or not until X.
    local placed = ns.PadHints.Own(owner)
    if placed == false then return end
    -- Beside the window where there is room (it would cover what it is
    -- about), with the top level with what it is for.
    local right = frame and tonumber(frame:GetRight())
    local scale = frame and (tonumber(frame:GetEffectiveScale()) or 1) / (tonumber(UIParent:GetEffectiveScale()) or 1) or 1
    local top, ownTop = frame and tonumber(frame:GetTop()), tonumber(owner:GetTop())
    if placed then   -- in its place already
    elseif right and top and ownTop and (tonumber(UIParent:GetWidth()) or 0) - right * scale > 300 then
        GameTooltip:SetOwner(owner, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("TOPLEFT", frame, "TOPRIGHT", 6, (ownTop - top) * scale)
    elseif at then
        GameTooltip:SetOwner(owner, "ANCHOR_NONE")
        GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("TOPLEFT", at, "TOPLEFT", 4, -4)
    else
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    end
    pcall(fill, GameTooltip)
    GameTooltip:Show()
    ns.PadHints.Settle()
end

-- The line at the bottom: what just happened, or what went wrong.
function H.Say(text, bad)
    if not footer then return end
    footer:SetText(text or "")
    footer:SetTextColor(bad and 1 or 0.55, bad and 0.4 or 0.9, bad and 0.35 or 0.55)
end

----------------------------------------------------------------------------
-- The controller
----------------------------------------------------------------------------

function H.PadUI()
    return InputUtil and InputUtil.IsGamepadUIEnabled and Call(InputUtil.IsGamepadUIEnabled) and true or false
end

local function Manager()
    return type(GamepadMode) == "table" and GamepadMode.FrameControlsManager or nil
end

local padOwner = CreateFrame("Frame")
local registered = false
H.padLog = "not tried"

local function PadKeys(on)
    if not (SetOverrideBindingClick and ClearOverrideBindings) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    ClearOverrideBindings(padOwner)
    if on then
        SetOverrideBindingClick(padOwner, true, "PADLSHOULDER", "MailMateHousePrev")
        SetOverrideBindingClick(padOwner, true, "PADRSHOULDER", "MailMateHouseNext")
    end
end

-- The game's cursor only looks 45 degrees either side of the way pressed, so
-- from a corner the list beside and below is out of sight and Down does
-- nothing. These buttons look almost all the way round, and the nearest wins.
function H.PadWide(...)
    if not (SmartNavigation_SetDirectionBufferThreshold and type(SMART_NAV_INPUT_DIRECTION) == "table") then return end
    for i = 1, select("#", ...) do
        pcall(SmartNavigation_SetDirectionBufferThreshold, select(i, ...), SMART_NAV_INPUT_DIRECTION.DOWN, 86)
    end
end

-- Sends one direction from one button straight to another.
function H.PadJump(from, way, to)
    if not (from and to) then return end
    from.padPins = from.padPins or {}
    from.padPins[way] = to
end

-- Hands the controller from the game's (invisible) window to this one.
function H.PadAttach()
    if not (frame and frame:IsShown()) or (InCombatLockdown and InCombatLockdown()) then return end
    PadKeys(true)
    if not H.PadUI() then H.padLog = "keyboard and mouse"; return end
    local manager = Manager()
    if not (manager and manager.FrameShown and manager.FrameHidden) then H.padLog = "no manager"; return end
    local ok, err = pcall(function()
        if MailFrame then manager:FrameHidden(MailFrame) end
        manager:FrameShown(frame)
    end)
    registered = ok
    H.padLog = ok and "registered" or ("failed: " .. tostring(err))
    for _, key in ipairs(TABS) do H.PadWide(tabButtons[key.key]) end
    H.PadWide(H.sizeButton, H.gameButton, H.closeButton)
    -- The tab was opened before there was a cursor to place.
    local view = views[H.tab]
    H.PadRefresh(view and view.target and view.target())
    if manager.FocusFrame and manager.focusedFrame ~= frame and not ok then H.padLog = H.padLog .. "; not focused" end
end

function H.PadDetach()
    PadKeys(false)
    local manager = Manager()
    if registered and manager and not (InCombatLockdown and InCombatLockdown()) then
        pcall(manager.FrameHidden, manager, frame)
    end
    registered = false
    -- The game's yellow pointer could stay up after the window went, holding
    -- the stick and D-pad until the screen was tapped (seen 4 Dec 2026).
    if C_Timer and C_Timer.After then C_Timer.After(0.2, function() H.PointerLeftOver() end) end
end

-- After the window has gone: if the game still counts it as open (closed in
-- a fight, when the game allows no changes to the controller), it is let go;
-- and with no game window left open, a pointer still up is put away with the
-- game's own HideCursor.
function H.PointerLeftOver()
    if (InCombatLockdown and InCombatLockdown()) or (frame and frame:IsShown()) then return false end
    local manager, nav = Manager(), SmartNavigation
    if manager and frame and manager.FrameHidden and type(manager.shownFrames) == "table" then
        for _, held in ipairs(manager.shownFrames) do
            if held == frame then pcall(manager.FrameHidden, manager, frame); break end
        end
    end
    if not (manager and manager.GetShownFrameCount and type(nav) == "table" and nav.HideCursor and nav.IsShown and nav.GetAlpha) then return false end
    local ok, count = pcall(manager.GetShownFrameCount, manager)
    if not ok or count ~= 0 then return false end
    local okShown, shown = pcall(nav.IsShown, nav)
    local okAlpha, alpha = pcall(nav.GetAlpha, nav)
    if not (okShown and shown and okAlpha and type(alpha) == "number" and alpha > 0.5) then return false end
    pcall(nav.HideCursor, nav)
    return true
end

-- After what's on the window changes: let the game's navigation look again,
-- and start it on `target` when given.
function H.PadRefresh(target)
    if not registered or not SmartNavigation or (InCombatLockdown and InCombatLockdown()) then return end
    if not (C_Timer and C_Timer.After) then return end
    C_Timer.After(0, function()
        if not (registered and frame:IsShown()) then return end
        pcall(SmartNavigation.RefreshButtonGroups, SmartNavigation, frame)
        if target and SmartNavigation.SetTargetButtonForFrame and target:IsVisible() then
            pcall(SmartNavigation.SetTargetButtonForFrame, SmartNavigation, frame, target)
        end
    end)
end

----------------------------------------------------------------------------
-- The window
----------------------------------------------------------------------------

local function Roomy()
    local size = ns.db.houseSize
    if size == "roomy" then return ROOMY elseif size == "compact" then return COMPACT end
    return (padSeen or H.PadUI()) and NORMAL or COMPACT
end

local SIZE_LABEL = { auto = "Size: auto", compact = "Size: small", roomy = "Size: large" }

function H.Layout()
    if not frame then return end
    local M = Roomy()
    H.M = M
    local function Size(height)
        frame:SetSize(H.WIDTH, height)
        local scale = M.scale
        local ok, w, h = pcall(function() return UIParent:GetWidth(), UIParent:GetHeight() end)
        if ok and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
            scale = math.min(scale, w * 0.96 / H.WIDTH, h * 0.94 / height)
        end
        pcall(frame.SetScale, frame, scale)
    end
    Size(M.height)
    -- No room beside it for tooltips: taller, with a strip that says what
    -- the cursor is on. The pages keep their height.
    H.stripHeight = ns.PadHints.StripHeight(frame)
    -- And a tip for a new player, one at a time, over that.
    H.stripHeight = H.stripHeight + ns.PadHints.TipHeight(frame, H.FOOT + 4 + H.stripHeight)
    if H.stripHeight > 0 then Size(M.height + H.stripHeight) end
    for _, view in pairs(views) do
        if view.frame then view.frame:SetPoint("BOTTOMRIGHT", -H.PAD, H.FOOT + 4 + H.stripHeight) end
    end
    for _, button in ipairs(buttons) do button:SetHeight(button.tall and M.button + 10 or M.button) end
    H.MarkGo()
    for _, layout in ipairs(layouts) do ns.Try("layout", layout, M) end
    if sizeButton then sizeButton:SetLabel(SIZE_LABEL[ns.db.houseSize] or SIZE_LABEL.auto) end
    H.ShowHint()
end
-- What the buttons do right now, with the pictures of the controller in use.
function H.ShowHint()
    if not (hintText and frame) then return end
    local line = ns.PadHints.Line(frame, { front = "{LB}{RB} Tabs", go = H.GoTarget(), close = "Back",
        back = ns.db.hideBags == false and "{LT}{RT} Bags" or nil })
    local text = line and ns.PadHints.Fill(line, 24) or ""
    if hintText.words ~= text then hintText.words = text; hintText:SetText(text) end
end
function H.OnLayout(fn) layouts[#layouts + 1] = fn end
function H.IsRoomy() return H.M ~= COMPACT end

local function Place()
    frame:ClearAllPoints()
    local saved = ns.db.housePoint
    if type(saved) == "table" and saved[1] then
        frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    elseif H.PadUI() then
        -- Up out of the way of the controller's action buttons.
        frame:SetPoint("TOP", -60, -16)
    else
        frame:SetPoint("CENTER", -60, 10)
    end
end

local function RefreshMoney()
    if moneyText and GetMoney then moneyText:SetText(ns.MoneyText(Call(GetMoney) or 0)) end
end

-- Tips for a page, first to last (PadHints.lua says what a tip is).
local tipPages = {}
function H.AddTips(key, list) tipPages[key] = list end
H.tipPages = tipPages

function H.AddView(key, build)
    views[key] = { build = build }
end

function H.View(key)
    return views[key]
end

function H.Current() return frame and frame:IsShown() and H.tab or nil end

function H.ShowTab(key)
    if not views[key] then key = "inbox" end
    if H.tab and H.tab ~= key then H.Say("") end
    local leaving = H.tab and H.tab ~= key and views[H.tab]
    if leaving and leaving.leave then ns.Try("leave", leaving.leave) end
    H.tab = key
    ns.db.houseTab = key
    H.Disarm()
    for _, tab in ipairs(TABS) do
        local view, on = views[tab.key], tab.key == key
        if on and not view.frame then
            view.frame = CreateFrame("Frame", nil, frame)
            view.frame:SetPoint("TOPLEFT", H.PAD, -H.HEAD - H.PAD)
            view.frame:SetPoint("BOTTOMRIGHT", -H.PAD, H.FOOT + 4 + (H.stripHeight or 0))
            ns.Try("build " .. key, view.build, view, view.frame)
            H.Layout()
        end
        if view.frame then view.frame:SetShown(on) end
        tabButtons[tab.key].fill:SetColorTexture(on and 0.42 or 0.14, on and 0.30 or 0.11, on and 0.14 or 0.08, 1)
        tabButtons[tab.key].label:SetTextColor(on and 1 or 0.75, on and 0.95 or 0.75, on and 0.8 or 0.75)
    end
    if views[key].show then ns.Try("show " .. key, views[key].show) end
    ns.PadHints.TickTip(frame)
    H.PadRefresh(views[key].target and views[key].target())
end

local function StepTab(by)
    for index, tab in ipairs(TABS) do
        if tab.key == H.tab then
            H.ShowTab(TABS[(index - 1 + by) % #TABS + 1].key)
            return
        end
    end
end
H.StepTab = StepTab

-- B, or Back: out of what is open, else away from the mailbox. Returns true
-- (the game's navigation asks whether this was dealt with).
function H.Back()
    local view = views[H.tab]
    if view and view.back then
        local ok, dealt = ns.Try("back", view.back)
        if ok and dealt then return true end
    end
    H.Close()
    return true
end

-- Ends the visit to the mailbox; the game then closes its own window.
function H.Close()
    if frame then frame:Hide() end
    if CloseMail then pcall(CloseMail) end
end

-- Panels that dock beside the game's window and would land on this one. Put
-- away the moment they show, before they are ever drawn.
local watched = {}
function H.HideOthers()
    for _, name in ipairs({ "AltGlanceMailPanel", "JunkMateMailHelp" }) do
        local other = _G[name]
        if type(other) == "table" and other.IsShown then
            if not watched[other] and other.HookScript then
                watched[other] = true
                pcall(other.HookScript, other, "OnShow", function(self) if frame and frame:IsShown() then self:Hide() end end)
            end
            if other:IsShown() then other:Hide() end
        end
    end
end

local function Create()
    frame = CreateFrame("Frame", "MailMateHouse", UIParent)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:Hide()
    ns.Fill(frame, 0.05, 0.05, 0.06, 1)
    ns.Outline(frame, 0.6)
    frame.SmartNavigationCloseHandler = function() return H.Back() end
    if H.Pad then H.Pad.Follow(frame) end

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(H.HEAD)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() frame:StartMoving() end)
    header:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local point, _, relativePoint, x, y = frame:GetPoint()
        if point then ns.db.housePoint = { point, relativePoint, x, y } end
    end)
    ns.Fill(header, 0.16, 0.12, 0.08, 1)

    local last
    for _, tab in ipairs(TABS) do
        local button = H.Button(header, tab.label, 88, function() H.ShowTab(tab.key) end, "tab")
        if last then button:SetPoint("LEFT", last, "RIGHT", 6, 0) else button:SetPoint("LEFT", 8, 0) end
        tabButtons[tab.key] = button
        last = button
    end
    local close = H.Button(header, "X", 36, function() H.Close() end)
    close:SetPoint("RIGHT", -6, 0)
    close:SetScript("OnEnter", function(self) H.Tip(self, function(tip) tip:SetText("Leave the mailbox") end) end)
    close:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local game = H.Button(header, "Game's window", 100, function() H.UseGame(true) end)
    game:SetPoint("RIGHT", close, "LEFT", -6, 0)
    game:SetScript("OnEnter", function(self) H.Tip(self, function(tip)
        tip:SetText("The game's own mail window")
        tip:AddLine("For this visit. A button at the top of the screen brings MailMate's back.", 0.8, 0.8, 0.8, true)
    end) end)
    game:SetScript("OnLeave", function() GameTooltip:Hide() end)
    sizeButton = H.Button(header, "Size: auto", 90, function()
        ns.db.houseSize = ({ auto = "roomy", roomy = "compact", compact = "auto" })[ns.db.houseSize or "auto"]
        H.Layout()
        H.PadRefresh()
    end)
    sizeButton:SetPoint("RIGHT", game, "LEFT", -6, 0)
    H.gameButton, H.closeButton = game, close
    H.sizeButton = sizeButton
    -- This page's tips again, or no more of them: nothing to type.
    local tipsButton = H.Button(header, "Tips", 44, function()
        local up = ns.PadHints.ToggleTips(frame)
        H.Say(up and "" or "Tips off. Press Tips to see a page's tips again.")
    end)
    tipsButton:SetPoint("RIGHT", sizeButton, "LEFT", -6, 0)
    tipsButton:SetScript("OnEnter", function(self) H.Tip(self, function(tip)
        tip:SetText("Tips for this page")
        tip:AddLine("Short ones, one at a time. Press it while one shows to stop them.", 0.8, 0.8, 0.8, true)
    end) end)
    tipsButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    H.tipsButton = tipsButton
    sizeButton:SetScript("OnEnter", function(self) H.Tip(self, function(tip)
        tip:SetText("How big rows and buttons are")
        tip:AddLine("Auto is large with a controller and small with a keyboard and mouse. Pick large for a touchscreen.", 0.8, 0.8, 0.8, true)
    end) end)
    sizeButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local foot = CreateFrame("Frame", nil, frame)
    foot:SetPoint("BOTTOMLEFT", 1, 1)
    foot:SetPoint("BOTTOMRIGHT", -1, 1)
    foot:SetHeight(H.FOOT)
    ns.Fill(foot, 0.10, 0.08, 0.06, 1)
    moneyText = H.Text(foot, "GameFontHighlight", "RIGHT")
    moneyText:SetPoint("RIGHT", -12, 0)
    hintText = H.Text(foot, "GameFontHighlightSmall", "RIGHT")
    hintText:SetPoint("RIGHT", moneyText, "LEFT", -18, 0)
    footer = H.Text(foot, "GameFontHighlight")
    footer:SetPoint("LEFT", 12, 0)
    footer:SetPoint("RIGHT", hintText, "LEFT", -12, 0)
    footer:SetWordWrap(false)
    ns.PadHints.Strip(frame, H.FOOT + 4, function() H.Layout() end)
    ns.PadHints.Tips(frame, {
        store = function() return ns.db.firstTips end, page = function() return H.tab end, pages = tipPages,
        button = H.Button, relayout = function() H.Layout() end,
        refresh = function()
            -- The cursor was on "Got it", which is gone: back to the page.
            local at = ns.PadHints.Current(frame)
            local view = H.tab and views[H.tab]
            local lost = at and not at:IsVisible()
            H.PadRefresh(lost and view and view.target and view.target() or nil)
        end,
    })
    ns.PadHints.Watch(frame, H.ShowHint)

    -- LB and RB press these; they are never on screen.
    for name, by in pairs({ MailMateHousePrev = -1, MailMateHouseNext = 1 }) do
        local button = CreateFrame("Button", name, UIParent)
        button:EnableMouse(false)
        button:RegisterForClicks("AnyDown")
        button:SetScript("OnClick", function() if frame:IsShown() then StepTab(by) end end)
    end

    -- B closes the window (or steps back) even when the game has let go of
    -- it: once the mouse or keyboard is used, the game stops passing B on.
    -- B is only borrowed then, so the game's own B (and its pop-ups') still
    -- works the rest of the time.
    local backOwner, backBound = CreateFrame("Frame"), false
    local function BindBack(want)
        if want == backBound or not (SetOverrideBindingClick and ClearOverrideBindings) then return end
        if InCombatLockdown and InCombatLockdown() then return end
        backBound = want
        ClearOverrideBindings(backOwner)
        if want then SetOverrideBindingClick(backOwner, true, "PAD2", "MailMateHouseBack") end
    end
    local back = CreateFrame("Button", "MailMateHouseBack", UIParent)
    back:EnableMouse(false)
    back:RegisterForClicks("AnyDown")
    back:SetScript("OnClick", function()
        if not frame:IsShown() then return end
        H.Back()
        -- Still open (it stepped back): hand the window to the controller again.
        if frame:IsShown() and not (InCombatLockdown and InCombatLockdown()) then
            local manager = Manager()
            if manager and manager.FrameHidden then pcall(manager.FrameHidden, manager, frame) end
            ns.Try("PadAttach", H.PadAttach)
        end
    end)
    local watch = CreateFrame("Frame", nil, frame)
    watch:SetScript("OnUpdate", function()
        local manager = Manager()
        BindBack(not (manager and manager.isUIFocused))
    end)
    watch:SetScript("OnHide", function() BindBack(false) end)
    -- A fight: B goes back to its usual job at once.
    pcall(watch.RegisterEvent, watch, "PLAYER_REGEN_DISABLED")
    watch:SetScript("OnEvent", function()
        if ClearOverrideBindings then pcall(ClearOverrideBindings, backOwner) end
        backBound = false
    end)
    -- Y presses the green button with the Y on it, wherever the cursor is.
    local press = CreateFrame("Button", "MailMateHouseGo", UIParent)
    press:EnableMouse(false)
    press:RegisterForClicks("AnyDown")
    press:SetScript("OnClick", function()
        local go = frame:IsShown() and H.GoTarget()
        if not (go and go.allowed) then return end
        -- One press, even if two routes carried it here.
        local now = GetTime and GetTime() or 0
        if press.at and now - press.at < 0.25 then return end
        press.at = now
        go:Click()
    end)
    -- While the window has the controller's cursor, the game binds Y to its
    -- own controller menus. Y is bound back to the invisible button whenever
    -- the game has taken it (checked twice a second, and as the window gains
    -- the cursor); the game's own tables are never touched.
    local yOwner, ySince = CreateFrame("Frame"), 1
    local function BindY()
        if not (SetOverrideBindingClick and ClearOverrideBindings) then return end
        if InCombatLockdown and InCombatLockdown() then return end
        local ok, action = pcall(GetBindingAction, "PAD4", true)
        if ok and action == "CLICK MailMateHouseGo:LeftButton" then return end
        ClearOverrideBindings(yOwner)
        SetOverrideBindingClick(yOwner, true, "PAD4", "MailMateHouseGo")
    end
    local yWatch = CreateFrame("Frame", nil, frame)
    yWatch:SetScript("OnUpdate", function(_, elapsed)
        ySince = ySince + (elapsed or 0)
        if ySince < 0.5 then return end
        ySince = 0
        BindY()
        H.MarkGo()
    end)
    yWatch:SetScript("OnHide", function()
        if ClearOverrideBindings and not (InCombatLockdown and InCombatLockdown()) then ClearOverrideBindings(yOwner) end
    end)
    -- A fight: Y goes back to its usual job at once.
    pcall(yWatch.RegisterEvent, yWatch, "PLAYER_REGEN_DISABLED")
    yWatch:SetScript("OnEvent", function() if ClearOverrideBindings then pcall(ClearOverrideBindings, yOwner) end end)
    frame.FocusGamepad = function()
        if C_Timer and C_Timer.After then C_Timer.After(0, function() if frame:IsShown() then BindY() end end) end
    end

    local since = 0
    frame:SetScript("OnUpdate", function(_, elapsed)
        -- The game's window may open a moment after ours.
        H.Conceal()
        H.HideOthers()
        H.HideBags()
        since = since + elapsed
        if since < 0.4 then return end
        since = 0
        local view = views[H.tab]
        if view and view.tick then ns.Try("tick " .. H.tab, view.tick) end
    end)
    frame:SetScript("OnHide", function()
        GameTooltip:Hide()
        H.PadDetach()
        for _, view in pairs(views) do if view.hide then ns.Try("hide", view.hide) end end
    end)

    backButton = H.Button(UIParent, "MailMate's window", 170, function() H.UseGame(false) end)
    backButton:SetPoint("TOP", 0, -12)
    backButton:SetFrameStrata("DIALOG")
    backButton:Hide()
    Place()
    H.Layout()
end

function H.Frame() return frame end
function H.TabButton(key) return tabButtons[key] end

----------------------------------------------------------------------------
-- Standing in for the game's window
----------------------------------------------------------------------------

-- The game opens the bags with its window. Closed one by one: CloseAllBags
-- would leave the game's note of what opened them written by an addon, and
-- using things from the bags could then be refused. Only as the window opens:
-- the bags can still be opened by hand.
local bagsUntil = 0
function H.HideBags()
    if not (frame and frame:IsShown() and ns.db.hideBags ~= false) or (InCombatLockdown and InCombatLockdown()) then return end
    if GetTime() > bagsUntil or not (CloseBackpack and CloseBag and IsAnyBagOpen) or not IsAnyBagOpen() then return end
    bagsUntil = 0
    pcall(CloseBackpack)
    for bag = 1, tonumber(NUM_TOTAL_BAG_FRAMES) or 5 do pcall(CloseBag, bag) end
end

-- Whether this window should be the one showing.
function H.Wanted()
    return ns.Active() and not useGame
end

-- Draws the game's window too small and faint to see or touch. Done before it
-- opens (at login), so it is never seen for a moment first.
function H.Conceal()
    local game = MailFrame
    if not (game and game.SetScale) then return end
    local scale = game:GetScale()
    if concealed and type(scale) == "number" and scale < 0.01 then return end
    if type(scale) == "number" and scale >= 0.01 then savedScale = scale end
    concealed = true
    game:SetScale(TINY)
    game:SetAlpha(0)
    if frame and frame:IsShown() and C_Timer and C_Timer.After then C_Timer.After(0, function() ns.Try("PadAttach", H.PadAttach) end) end
end

function H.Reveal()
    local game = MailFrame
    if not (game and concealed) then return end
    concealed = false
    game:SetScale(savedScale or 1)
    game:SetAlpha(1)
end

function H.Open(tab)
    if not frame then Create() end
    backButton:Hide()
    bagsUntil = GetTime() + 1
    frame:Show()
    H.HideOthers()
    H.Conceal()
    RefreshMoney()
    H.Layout()
    H.Say("")
    H.ShowTab(tab or "inbox")
    if C_Timer and C_Timer.After then C_Timer.After(0, function() ns.Try("PadAttach", H.PadAttach) end) end
end

-- Swaps to the game's window and back, for this visit.
function H.UseGame(yes)
    useGame = yes and true or false
    if not ns.mailOpen then return end
    if useGame then
        if frame then frame:Hide() end
        H.Reveal()
        local manager = Manager()
        if H.PadUI() and manager and MailFrame and not (InCombatLockdown and InCombatLockdown()) then
            pcall(manager.FrameShown, manager, MailFrame)
        end
        if backButton then backButton:Show() end
    else
        H.Open()
    end
end

function H.Info()
    local manager = Manager()
    return ("window %s, %s, size %s; controller UI %s, seen %s, %s, focus on it %s; game's window %s at scale %s"):format(
        ns.db.enabled and "on" or "off", frame and frame:IsShown() and "open" or "closed", H.M.name,
        H.PadUI() and "yes" or "no", padSeen and "yes" or "no", H.padLog,
        manager and frame and manager.focusedFrame == frame and "yes" or "no",
        concealed and "hidden" or "not hidden", MailFrame and tostring(MailFrame:GetScale()) or "none")
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "MAIL_SHOW", "MAIL_CLOSED", "PLAYER_MONEY", "GAME_PAD_ACTIVE_CHANGED",
        "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, arg, arg2)
    if not ns.db then return end
    if event == "PLAYER_LOGIN" or event == "ADDON_LOADED" then
        if H.Wanted() and not concealed then H.Conceal() end
    elseif event == "MAIL_SHOW" then
        ns.mailOpen, useGame = true, false
        if H.Wanted() then ns.Try("OpenHouse", H.Open) else H.Reveal() end
    elseif event == "MAIL_CLOSED" then
        ns.mailOpen = false
        if frame then frame:Hide() end
        if backButton then backButton:Hide() end
    elseif event == "PLAYER_MONEY" then
        RefreshMoney()
    elseif event == "GAME_PAD_ACTIVE_CHANGED" then
        if arg and not padSeen then
            padSeen = true
            if frame and frame:IsShown() then H.Layout() end
        end
        -- Back on the controller after the keyboard or mouse: the game forgot
        -- this window then, so hand it over again (or B and the cursor stop).
        if arg and C_Timer and C_Timer.After then
            C_Timer.After(0.3, function() if frame and frame:IsShown() then ns.Try("PadAttach", H.PadAttach) end end)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ClearOverrideBindings then pcall(ClearOverrideBindings, padOwner) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if frame and frame:IsShown() then H.PadAttach() else ns.Try("pointer", H.PointerLeftOver) end
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        -- Kept for a bug report: which call the game refused.
        if arg == "MailMate" then
            ns.db.blocked = type(ns.db.blocked) == "table" and ns.db.blocked or {}
            table.insert(ns.db.blocked, { date and date("%Y-%m-%d %H:%M") or "?", event, tostring(arg2), H.tab })
            while #ns.db.blocked > 20 do table.remove(ns.db.blocked, 1) end
            if frame and frame:IsShown() then H.Say("The game didn't allow that.", true) end
        end
    elseif frame and frame:IsShown() then
        H.Layout()
    end
end)

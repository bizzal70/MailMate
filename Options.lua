local addonName, ns = ...

-- Settings, in the game's own Options > AddOns > MailMate: three rows,
-- drawn from plain colours. Everything here can also be set with
-- /mailmate.

local ACCENT_R, ACCENT_G, ACCENT_B = 0.85, 0.63, 0.40
local rows = {}
local category

local function Fill(frame, r, g, b, a)
    local texture = frame:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a)
    return texture
end

-- A row: a tick box (isTicked given) or a button that cycles a choice.
local function Row(parent, y, getText, isTicked, onClick)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(420, 26)
    row:SetPoint("TOPLEFT", 16, y)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.07)
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local mark
    if isTicked then
        local box = CreateFrame("Frame", nil, row)
        box:SetSize(14, 14)
        box:SetPoint("LEFT", 2, 0)
        Fill(box, 0, 0, 0, 0.5)
        mark = box:CreateTexture(nil, "ARTWORK")
        mark:SetPoint("TOPLEFT", 3, -3)
        mark:SetPoint("BOTTOMRIGHT", -3, 3)
        mark:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)
        label:SetPoint("LEFT", box, "RIGHT", 8, 0)
    else
        Fill(row, 1, 1, 1, 0.06)
        label:SetPoint("LEFT", 8, 0)
    end
    function row.Refresh()
        label:SetText(getText())
        if mark then mark:SetShown(isTicked() and true or false) end
    end
    row:SetScript("OnClick", function()
        onClick()
        for _, r in ipairs(rows) do r.Refresh() end
    end)
    rows[#rows + 1] = row
    return row
end

local panel = CreateFrame("Frame")
local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("MailMate")
local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
text:SetWidth(520)
text:SetJustifyH("LEFT")
text:SetText("Opens a clean mail window in place of the game's: take everything, send to your own characters in a press, and see what waits in their mail. It never pays for C.O.D. mail or sends money without asking twice.")
local note = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
note:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -8)
note:SetWidth(520)
note:SetJustifyH("LEFT")

-- One switch (1.1.0 merged "MailMate on" and "own mail window", which did
-- the same); it applies at once if the mailbox is open.
Row(panel, -110, function() return "MailMate's own mail window, in place of the game's" end,
    function() return ns.db.enabled end,
    function() ns.SetOn(not ns.db.enabled, true) end)
-- The bank alt row looks like a button, so it acts as one (1.2.0; before,
-- it did nothing): each click picks the next of your characters here, then
-- "none", then round again. No mailbox needed.
Row(panel, -140, function()
    local bank = ns.BankAlt()
    if #ns.Characters() == 0 then return "Bank alt here: none (log in to your other characters once)" end
    return "Bank alt here: " .. (bank and bank.fullName or "none") .. " (press to change)"
end, nil, function() ns.NextBankAlt() end)
Row(panel, -170, function() return "Close the bags when that window opens (its Send tabs list what is in them)" end,
    function() return ns.db.hideBags ~= false end,
    function() ns.db.hideBags = ns.db.hideBags == false end)

panel:SetScript("OnShow", function()
    if not ns.db then return end
    local other = ns.OtherMailAddon()
    note:SetText(other and (other .. " is installed, so MailMate is staying out of its way.") or "")
    for _, row in ipairs(rows) do row.Refresh() end
end)

function ns.OptionRows() return rows end

function ns.OpenOptions()
    if category and Settings and Settings.OpenToCategory then
        local id = category.GetID and category:GetID() or category.ID
        if pcall(Settings.OpenToCategory, id) then return end
    end
    -- No settings window to open: say the settings in chat instead.
    ns.Print((ns.db.enabled and "On" or "Off") .. ". Type /mailmate help for the commands.")
end

if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    pcall(function()
        category = Settings.RegisterCanvasLayoutCategory(panel, "MailMate")
        Settings.RegisterAddOnCategory(category)
    end)
end

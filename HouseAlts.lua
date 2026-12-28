local _, ns = ...

-- The Your characters tab: what waits in each one's mail (as it was last
-- seen, plus what was sent since), and the mails sent from here. Also where
-- the engine's news (Mail.lua) reaches the tabs.

local H = ns.H
H.AddView("alts", nil)
local view = H.View("alts")

local COIN, LETTER = 133784, 133460
local left, right, head, writeButton, removeButton
local removing, removeAt     -- a first press on Remove: whose, and when
local chosenKey = "sent"     -- a character's key, or "sent"

local function Rows()
    local rows = {}
    for _, entry in ipairs(ns.Characters()) do
        local mail, parts, kinds = entry.mail, {}, 0
        for _ in pairs(mail and mail.items or {}) do kinds = kinds + 1 end
        if kinds > 0 then parts[#parts + 1] = ns.Plural(kinds, "kind") .. " of item" end
        if mail and (mail.money or 0) > 0 then parts[#parts + 1] = ns.MoneyText(mail.money) end
        rows[#rows + 1] = { key = entry.key, name = entry.fullName, classFile = entry.classFile, mail = mail, seen = mail and mail.seen,
            holds = #parts > 0 and table.concat(parts, ", ") or (mail and mail.seen and "|cff777777empty|r" or "|cff777777not seen yet|r"),
            soon = mail and mail.soonest and (mail.soonest - time()) / 86400 }
    end
    return rows
end

local function SentRows(sent)
    local list = {}
    for _, letter in ipairs(sent) do
        list[#list + 1] = { head = ("%s, %s"):format(letter.to, ns.Ago(letter.at)) }
        for _, item in ipairs(letter.items or {}) do
            local name, icon, quality = ns.ItemFacts(item.id)
            list[#list + 1] = { id = item.id, name = name, icon = icon, quality = quality, count = item.count }
        end
        if (letter.money or 0) > 0 then list[#list + 1] = { name = ns.MoneyText(letter.money), icon = COIN } end
        if (letter.cod or 0) > 0 then list[#list + 1] = { name = "They pay " .. ns.MoneyText(letter.cod), icon = COIN } end
        if #(letter.items or {}) == 0 and (letter.money or 0) == 0 then list[#list + 1] = { name = letter.subject or "A letter", icon = LETTER } end
    end
    return list
end

local function MailRows(mail)
    local list = {}
    for id, count in pairs(mail and mail.items or {}) do
        local name, icon, quality = ns.ItemFacts(id)
        list[#list + 1] = { id = id, name = name, icon = icon, quality = quality, count = count }
    end
    table.sort(list, function(a, b) if a.name ~= b.name then return a.name < b.name end return (a.id or 0) < (b.id or 0) end)
    if mail and (mail.money or 0) > 0 then table.insert(list, 1, { name = ns.MoneyText(mail.money), icon = COIN }) end
    return list
end

function H.RefreshAlts()
    if not left then return end
    local rows, sent = Rows(), ns.SentList()
    local all = { { key = "sent", name = "Mail you sent", holds = #sent > 0 and ns.Plural(#sent, "mail") or "|cff777777none yet|r" },
        { head = #rows > 0 and "Waiting in their mail" or "Log in to your others once to see them here" } }
    local chosen = all[1]
    for _, row in ipairs(rows) do
        all[#all + 1] = row
        if row.key == chosenKey then chosen = row end
    end
    chosenKey = chosen.key
    left:SetItems(all, "", true)
    writeButton:Allow(chosen.key ~= "sent")
    removeButton:Allow(chosen.key ~= "sent")
    if removing and (removing ~= chosen.key or GetTime() - removeAt >= 6) then removing = nil end
    removeButton:SetLabel(removing and "Sure? Remove" or "Remove")
    if chosen.key == "sent" then
        head:SetText("On this realm and faction, newest first")
        right:SetItems(SentRows(sent), "No mail sent yet with MailMate on.", true)
        return
    end
    local soon = chosen.soon
    head:SetText((chosen.seen and ("Mailbox seen " .. ns.Ago(chosen.seen)) or "Mailbox not seen yet")
        .. (soon and (soon > 0 and (", first runs out in " .. ns.Left(soon)) or ", |cffff6060something has run out|r") or ""))
    right:SetItems(MailRows(chosen.mail), "Nothing known to be waiting.", true)
end

-- A character, or the mails you sent.
local function AboutRow(tip, thing)
    if thing.key ~= "sent" then ns.AboutCharacter(tip, thing.key, thing.name) return end
    local sent = ns.SentList()
    tip:SetText("Mail you sent")
    tip:AddLine("The mails sent from here with MailMate, newest first.", 0.8, 0.8, 0.8, true)
    if sent[1] then tip:AddLine(("Last one: to %s, %s"):format(sent[1].to, ns.Ago(sent[1].at)), 1, 1, 1) end
end

-- On the page's buttons: whom they are about.
local function AboutChosen(tip)
    for _, entry in ipairs(ns.Characters()) do
        if entry.key == chosenKey then ns.AboutCharacter(tip, entry.key, entry.fullName) return true end
    end
end

function view.build(_, parent)
    left = H.List(parent, {
        noHead = true,
        columns = { { key = "holds", width = 200 } },
        fill = function(row, thing)
            row.name:SetText(thing.name)
            local color = thing.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[thing.classFile]
            if color then row.name:SetTextColor(color.r, color.g, color.b) end
            row.holds:SetText((thing.soon and thing.soon < 3 and "|cffff6060(soon)|r " or "") .. thing.holds)
        end,
        chosen = function(thing) return thing.key == chosenKey end,
        click = function(thing)
            chosenKey = thing.key
            right:ScrollTo(0)
            H.RefreshAlts()
        end,
        tip = function(thing, row) H.Tip(row, function(tip) AboutRow(tip, thing) end) end,
    })
    head = H.Text(parent, "GameFontHighlight")
    right = H.List(parent, {
        icon = true, noHead = true,
        columns = { { key = "count", width = 60 } },
        fill = function(row, thing)
            row.icon:SetTexture(thing.icon)
            row.name:SetText(thing.name)
            row.name:SetTextColor(H.QualityColor(thing.quality or 1))
            row.count:SetText(thing.count and thing.count > 1 and ("x" .. thing.count) or "")
        end,
        tip = function(thing, row) if thing.id then H.Tip(row, function(tip) tip:SetItemByID(thing.id) end) end end,
    })
    writeButton = H.Button(parent, "Write to them", 130, function()
        for _, entry in ipairs(ns.Characters()) do
            if entry.key == chosenKey then
                H.ShowTab("send")
                H.SetTo(entry.fullName)
                return
            end
        end
    end, "go")
    H.PadGlyph(writeButton, 1)
    writeButton:HookScript("OnEnter", function(self) if chosenKey ~= "sent" then H.Tip(self, AboutChosen) end end)
    writeButton:HookScript("OnLeave", function() GameTooltip:Hide() end)
    writeButton:SetPoint("BOTTOMRIGHT", 0, 0)
    -- For a character you deleted: the game doesn't tell addons.
    removeButton = H.Button(parent, "Remove", 110, function()
        local key = chosenKey
        if removing ~= key or GetTime() - removeAt >= 6 then
            removing, removeAt = key, GetTime()
            H.Say("Deleted this character? Press again to take them off your lists. Nothing in the game changes.")
            C_Timer.After(6.1, H.RefreshAlts)
        else
            removing = nil
            local name = ns.Forget(key)
            chosenKey = "sent"
            if name then H.Say(("Removed %s. Log in to them once to bring them back."):format(name)) end
            H.QuickDirty()
        end
        H.RefreshAlts()
    end)
    removeButton:HookScript("OnEnter", function(self)
        if chosenKey == "sent" then return end
        H.Tip(self, function(tip)
            tip:SetText("Take them off your lists")
            tip:AddLine("For a character you deleted. Nothing in the game changes, and logging in to them brings them back.", 0.8, 0.8, 0.8, true)
        end)
    end)
    removeButton:HookScript("OnLeave", function() GameTooltip:Hide() end)
    removeButton:SetPoint("RIGHT", writeButton, "LEFT", -8, 0)
    H.OnLayout(function(M)
        local width = 430
        left.frame:ClearAllPoints()
        left.frame:SetPoint("TOPLEFT", 0, 0)
        left.frame:SetPoint("BOTTOMLEFT", 0, 0)
        left.frame:SetWidth(width)
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", width + 14, -6)
        head:SetPoint("TOPRIGHT", -4, -6)
        right.frame:ClearAllPoints()
        right.frame:SetPoint("TOPLEFT", width + 8, -28)
        right.frame:SetPoint("BOTTOMRIGHT", 0, M.button + 8)
    end)
end
-- For a new player (PadHints.lua).
H.AddTips("alts", {
    { id = "alts-pick", text = "Choose a character to see what is waiting in their mail.", at = function() return left.frame end },
    { id = "alts-write", text = "{Y} starts a mail to them.",
        mouse = "This starts a mail to them.", at = function() return writeButton end, when = function() return writeButton.allowed end },
})

function view.show() H.RefreshAlts() end

-- Somebody was deleted, or is back (ns.CheckAccount).
function H.CharactersChanged()
    H.SendDirty()
    H.QuickDirty()
    if H.Current() == "alts" then H.RefreshAlts() end
end
function view.target() return left.rows[1] end

----------------------------------------------------------------------------
-- The engine's news
----------------------------------------------------------------------------

function ns.MailChanged(what, about)
    local tab = H.Current()
    if what == "inbox" then
        ns.inboxRead = true
        H.InboxDirty()
    elseif what == "bags" then
        H.SendDirty()
        H.QuickDirty()
    elseif not tab then
        return
    elseif what == "taking" then
        H.Say(about.items + about.mails > 0 and ("Taking... %s so far."):format(ns.Plural(about.items + about.mails, "thing")) or "Taking...")
    elseif what == "taken" then
        H.Say(ns.TakenText(about), about.why == "full" or about.why == "asked")
        if tab == "inbox" then
            H.RefreshInbox()
            H.PadRefresh(H.InboxTarget())
        end
    elseif what == "sent" then
        H.SendDone(about)
    elseif what == "failed" then
        H.SendFailed(about)
    elseif what == "asked" then
        H.Say("The game is asking you to be sure: answer it to go on.")
        H.SendDirty()
    elseif what == "running" then
        H.Say(("Sending... %d of %d."):format(about.stacks, #about.items))
        H.QuickDirty()
    elseif what == "ran" then
        H.QuickDone(about)
    end
end

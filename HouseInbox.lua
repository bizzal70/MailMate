local _, ns = ...

-- The Inbox tab: every mail on the left, the chosen one on the right.

local H = ns.H
local Call = H.Call
H.AddView("inbox", nil)
local view = H.View("inbox")

local list, panel, summary, takeAll, takeGold
local title, who, when, bodyScroll, body, facts, things, takeOne, reply, remove
local mails, total = {}, 0
local chosen                  -- the header of the mail being looked at
local dirty = false

local function Holds(mail)
    local parts = {}
    if mail.cod > 0 then parts[#parts + 1] = "|cffff9040pay " .. ns.MoneyText(mail.cod) .. "|r" end
    if mail.money > 0 then parts[#parts + 1] = ns.MoneyText(mail.money) end
    if mail.items > 0 then parts[#parts + 1] = ns.Plural(mail.items, "item") end
    return table.concat(parts, "  ")
end

local function LeftText(mail)
    local text = ns.Left(mail.days)
    if mail.days < 3 and (mail.items > 0 or mail.money > 0) then return "|cffff6060" .. text .. "|r" end
    return text
end

local function Summarise()
    local money, sales, items, cod, soonest = 0, 0, 0, 0, nil
    for _, mail in ipairs(mails) do
        money, items = money + mail.money, items + (mail.cod == 0 and mail.items or 0)
        if mail.what == "sale" then sales = sales + 1 end
        if mail.cod > 0 then cod = cod + 1 end
        if (mail.items > 0 or mail.money > 0) and (not soonest or mail.days < soonest) then soonest = mail.days end
    end
    local parts = { total > #mails and ("%d of %d mails"):format(#mails, total) or ns.Plural(#mails, "mail") }
    if money > 0 then parts[#parts + 1] = ns.MoneyText(money) .. (sales > 0 and (" (%s)"):format(ns.Plural(sales, "sale")) or "") end
    if items > 0 then parts[#parts + 1] = ns.Plural(items, "item") end
    if cod > 0 then parts[#parts + 1] = ("%d to pay for"):format(cod) end
    if soonest and soonest < 3 then parts[#parts + 1] = "|cffff6060one runs out in " .. ns.Left(soonest) .. "|r" end
    summary:SetText(table.concat(parts, "    "))
    local taking = ns.Taking()
    takeAll:SetLabel(taking and "Stop" or "Take everything")
    takeAll:Allow(taking or money > 0 or items > 0)
    takeGold:Allow(not taking and money > 0)
end

-- The chosen mail again, after the list moved.
local function FindChosen()
    if not chosen then return end
    local near
    for _, mail in ipairs(mails) do
        if mail.key == chosen.key and (not near or math.abs(mail.index - chosen.index) < math.abs(near.index - chosen.index)) then near = mail end
    end
    chosen = near
end

-- What the auction house says of a sale or a purchase.
local function InvoiceText(mail)
    if mail.what == "sale" and mail.bid then
        return ("Sold for %s\nDeposit back %s\nAuction house's cut -%s\nYou get %s"):format(ns.MoneyText(mail.bid), ns.MoneyText(mail.deposit or 0),
            ns.MoneyText(mail.cut or 0), ns.MoneyText(mail.bid + (mail.deposit or 0) - (mail.cut or 0)))
    elseif mail.what == "pending" and mail.bid then
        return ("Sold for %s. The money comes in a later mail."):format(ns.MoneyText(mail.bid))
    elseif mail.what == "bought" and mail.bid then
        return "You paid " .. ns.MoneyText(mail.bid)
    end
end

local function RemoveLabel(armed)
    if not chosen.canDelete then return armed and "Sure? Send back" or "Send back" end
    if not armed then return "Delete" end
    return (chosen.items > 0 or chosen.money > 0) and "Sure? Loses what's in it" or "Sure? Delete"
end

function H.RefreshInbox()
    if not list then return end
    dirty = false
    mails, total = ns.Inbox()
    FindChosen()
    list:SetItems(mails, ns.inboxRead and "No mail." or "Asking for your mail...", true)
    Summarise()
    panel.body:SetShown(chosen ~= nil)
    panel.hint:SetShown(chosen == nil)
    if not chosen then return end
    title:SetText(chosen.title)
    who:SetText("From " .. chosen.sender .. (chosen.returned and " (sent back to you)" or ""))
    when:SetText((chosen.canDelete and "Deleted in " or "Goes back in ") .. LeftText(chosen))
    local text = Call(GetInboxText, chosen.index)
    body:SetText(InvoiceText(chosen) or (type(text) == "string" and ns.Usable(text) and text) or "")
    body:SetWidth(math.max(10, (tonumber(bodyScroll:GetWidth()) or 300) - 8))
    local attached = ns.Attachments(chosen.index)
    local rows = {}
    if chosen.money > 0 then
        rows[1] = { gold = chosen.money, name = ns.MoneyText(chosen.money), icon = Call(C_CurrencyInfo and C_CurrencyInfo.GetCoinIcon, chosen.money) or 133784 }
    end
    for _, item in ipairs(attached) do rows[#rows + 1] = item end
    things:SetItems(rows, "Nothing to take.", true)
    facts:SetText(chosen.cod > 0 and ("Taking it pays " .. ns.MoneyText(chosen.cod)) or "")
    local have = tonumber(Call(GetMoney)) or 0
    if chosen.cod > 0 then
        takeOne:SetLabel(H.Armed(takeOne, chosen.key) and ("Sure? Pay " .. ns.MoneyText(chosen.cod)) or ("Pay " .. ns.MoneyText(chosen.cod)))
        takeOne:Allow(#attached > 0 and have >= chosen.cod and not ns.Taking())
    else
        takeOne:SetLabel("Take all of it")
        takeOne:Allow(#rows > 0 and not ns.Taking())
    end
    reply:Allow(chosen.canReply and not chosen.what)
    remove:SetLabel(RemoveLabel(H.Armed(remove, chosen.key)))
    remove:Allow(not ns.Taking())
end

function H.ChooseMail(mail)
    chosen = mail
    H.Disarm()
    bodyScroll:SetVerticalScroll(0)
    H.RefreshInbox()
    H.PadRefresh(takeOne.allowed and takeOne or (reply.allowed and reply or remove))
end

-- One thing from the chosen mail; paying for C.O.D. takes two presses.
function H.TakeThing(thing)
    if not chosen or ns.Taking() then return end
    if thing.gold then
        pcall(TakeInboxMoney, chosen.index)
        H.Say("Taking " .. ns.MoneyText(thing.gold) .. ".")
        return
    end
    if chosen.cod > 0 then
        if (tonumber(Call(GetMoney)) or 0) < chosen.cod then H.Say("You don't have " .. ns.MoneyText(chosen.cod) .. " to pay for it.", true); return end
        if not H.Arm(takeOne, chosen.key, "Sure? Pay " .. ns.MoneyText(chosen.cod), H.RefreshInbox) then
            H.Say("Press again to pay " .. ns.MoneyText(chosen.cod) .. " for it.")
            return
        end
    end
    pcall(TakeInboxItem, chosen.index, thing.slot)
    H.Say("Taking " .. thing.name .. ".")
end

local function TakeThis()
    if not chosen then return end
    if chosen.cod > 0 then
        local attached = ns.Attachments(chosen.index)
        if attached[1] then H.TakeThing(attached[1]) end
    elseif AutoLootMailItem then
        pcall(AutoLootMailItem, chosen.index)
        H.Say("Taking what's in it.")
    end
end

local function Remove()
    if not chosen then return end
    if not H.Arm(remove, chosen.key, RemoveLabel(true), H.RefreshInbox) then return end
    if chosen.canDelete then
        pcall(DeleteInboxItem, chosen.index)
        H.Say("Deleted.")
    else
        pcall(ReturnInboxItem, chosen.index)
        H.Say("Sent back.")
    end
    chosen = nil
    H.RefreshInbox()
    H.PadRefresh(list.rows[1])
end

function view.build(_, parent)
    summary = H.Text(parent, "GameFontHighlight")
    summary:SetPoint("LEFT", parent, "TOPLEFT", 4, -14)
    takeAll = H.Button(parent, "Take everything", 150, function() ns.TakeAll(); H.RefreshInbox() end, "go")
    takeAll:SetPoint("TOPRIGHT", 0, 0)
    takeGold = H.Button(parent, "Take the gold", 120, function() ns.TakeAll(true); H.RefreshInbox() end)
    takeGold:SetPoint("RIGHT", takeAll, "LEFT", -6, 0)
    summary:SetPoint("RIGHT", takeGold, "LEFT", -10, 0)
    summary:SetWordWrap(false)
    H.PadWide(takeAll, takeGold)
    list = H.List(parent, {
        icon = true, nameTitle = "Mail",
        columns = {
            { key = "who", title = "From", width = 115, justify = "LEFT" },
            { key = "holds", title = "In it", width = 120 },
            { key = "left", title = "Left", width = 60 },
        },
        fill = function(row, mail)
            row.icon:SetTexture(mail.icon)
            row.icon:SetDesaturated(mail.read and mail.items == 0 and mail.money == 0)
            row.name:SetText(mail.title)
            local dim = mail.read and 0.65 or 1
            row.name:SetTextColor(dim, dim, dim)
            row.who:SetText(mail.sender)
            row.holds:SetText(Holds(mail))
            row.left:SetText(LeftText(mail))
        end,
        chosen = function(mail) return chosen ~= nil and mail.index == chosen.index end,
        click = function(mail) H.ChooseMail(mail) end,
        tip = function(mail, row) H.Tip(row, function(tip)
            tip:SetText(mail.title)
            tip:AddLine("From " .. mail.sender, 0.8, 0.8, 0.8)
            for _, item in ipairs(ns.Attachments(mail.index)) do tip:AddLine(item.count > 1 and (item.name .. " x" .. item.count) or item.name, 1, 1, 1) end
            if mail.money > 0 then tip:AddLine(ns.MoneyText(mail.money), 1, 1, 1) end
            if mail.cod > 0 then tip:AddLine("Costs " .. ns.MoneyText(mail.cod) .. " to take", 1, 0.6, 0.25) end
        end) end,
    })
    panel = H.Panel(parent)
    panel.hint = H.Text(panel, "GameFontHighlight", "CENTER")
    panel.hint:SetPoint("TOPLEFT", 20, -60)
    panel.hint:SetPoint("TOPRIGHT", -20, -60)
    panel.hint:SetText("Choose a mail to read it.\n\nTake everything leaves C.O.D. mail, so it never pays for you.")
    panel.hint:SetTextColor(0.7, 0.7, 0.7)
    panel.body = CreateFrame("Frame", nil, panel)
    panel.body:SetAllPoints()
    title = H.Text(panel.body, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 12, -12)
    title:SetPoint("TOPRIGHT", -12, -12)
    title:SetWordWrap(false)
    who = H.Text(panel.body, "GameFontHighlight")
    who:SetPoint("TOPLEFT", 12, -36)
    who:SetPoint("TOPRIGHT", -12, -36)
    who:SetWordWrap(false)
    when = H.Text(panel.body, "GameFontHighlightSmall")
    when:SetPoint("TOPLEFT", 12, -56)
    bodyScroll = CreateFrame("ScrollFrame", nil, panel.body)
    local inside = CreateFrame("Frame", nil, bodyScroll)
    inside.private = true      -- letters aren't for the test notes
    inside:SetSize(10, 10)
    bodyScroll:SetScrollChild(inside)
    body = H.Text(inside, "GameFontHighlight")
    body:SetPoint("TOPLEFT", 0, 0)
    body:SetTextColor(0.9, 0.88, 0.8)
    bodyScroll:EnableMouseWheel(true)
    bodyScroll:SetScript("OnMouseWheel", function(self, delta)
        local most = math.max(0, (tonumber(body:GetStringHeight()) or 0) - (tonumber(self:GetHeight()) or 0))
        self:SetVerticalScroll(math.max(0, math.min(most, (tonumber(self:GetVerticalScroll()) or 0) - delta * 30)))
    end)
    things = H.List(panel.body, {
        icon = true, noHead = true,
        columns = { { key = "count", width = 50 } },
        fill = function(row, thing)
            row.icon:SetTexture(thing.icon)
            row.name:SetText(thing.name)
            if thing.gold then row.name:SetTextColor(1, 1, 1) else row.name:SetTextColor(H.QualityColor(thing.quality)) end
            row.count:SetText(thing.count and thing.count > 1 and ("x" .. thing.count) or "")
        end,
        click = function(thing) H.TakeThing(thing) end,
        tip = function(thing, row)
            if thing.gold or not chosen then return end
            H.Tip(row, function(tip) tip:SetInboxItem(chosen.index, thing.slot) end)
        end,
    })
    facts = H.Text(panel.body, "GameFontHighlightSmall")
    facts:SetTextColor(1, 0.6, 0.25)
    takeOne = H.Button(panel.body, "Take all of it", 130, TakeThis, "go")
    reply = H.Button(panel.body, "Reply", 70, function() if chosen then H.ReplyTo(chosen) end end)
    remove = H.Button(panel.body, "Delete", 90, Remove)
    takeOne:SetPoint("BOTTOMLEFT", 10, 10)
    remove:SetPoint("BOTTOMRIGHT", -10, 10)
    H.OnLayout(function(M)
        local right = H.IsRoomy() and 350 or 330
        local top = M.button + 8
        list.frame:ClearAllPoints()
        list.frame:SetPoint("TOPLEFT", 0, -top)
        list.frame:SetPoint("BOTTOMRIGHT", -right - 8, 0)
        panel:ClearAllPoints()
        panel:SetPoint("TOPRIGHT", 0, -top)
        panel:SetPoint("BOTTOMRIGHT", 0, 0)
        panel:SetWidth(right)
        local bottom = M.button * 2 + 24
        reply:ClearAllPoints()
        reply:SetPoint("BOTTOMLEFT", takeOne, "TOPLEFT", 0, 6)
        facts:ClearAllPoints()
        facts:SetPoint("LEFT", reply, "RIGHT", 10, 0)
        facts:SetPoint("RIGHT", panel.body, "RIGHT", -10, 0)
        things.frame:ClearAllPoints()
        things.frame:SetPoint("BOTTOMLEFT", 10, bottom)
        things.frame:SetPoint("BOTTOMRIGHT", -10, bottom)
        things.frame:SetHeight(M.row * 5 + 4)
        bodyScroll:ClearAllPoints()
        bodyScroll:SetPoint("TOPLEFT", 12, -78)
        bodyScroll:SetPoint("BOTTOMRIGHT", things.frame, "TOPRIGHT", -2, 8)
    end)
end

function view.show()
    chosen = nil
    H.RefreshInbox()
    H.PadJump(list.rows[1], "UP", takeAll)
end
function view.target()
    if takeAll and takeAll.allowed then return takeAll end
    return list and list.rows[1]
end
function view.back()
    if chosen then
        chosen = nil
        H.Disarm()
        H.RefreshInbox()
        H.PadRefresh(list.rows[1])
        return true
    end
end
function view.tick() if dirty then H.RefreshInbox(); H.PadRefresh() end end
function view.hide() H.Disarm(); if ns.Taking() then ns.StopTaking("stopped") end end
function H.InboxDirty() dirty = true end

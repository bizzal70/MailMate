local _, ns = ...

-- The Send tab: your bags (or the people you know) on the left, the mail
-- being written on the right. These are MailMate's own boxes; nothing is
-- typed into the game's.

local H = ns.H
local Call = H.Call
H.AddView("send", nil)
local view = H.View("send")

local MAX_COD = 10000 * 10000
local left, head, peopleButton, panel
local toBox, toNote, subjectBox, bodyBox, bodyFrame, slots, goldBox, silverBox, copperBox, payButton, sums, warning, sendButton, clearButton
local people = false         -- the left list shows people, not bags
local cod = false
local reply                  -- the number of the mail being replied to
local autoSubject = ""       -- the subject MailMate filled in itself
local problem                -- why the last Send didn't go
local dirty = false

local function Trim(text) return ((text or ""):match("^%s*(.-)%s*$")) end
local function To() return Trim(toBox:GetText()) end

local function Amount()
    return (tonumber(goldBox:GetText()) or 0) * 10000 + (tonumber(silverBox:GetText()) or 0) * 100 + (tonumber(copperBox:GetText()) or 0)
end

function H.SetTo(name)
    toBox:SetText(name or "")
    problem = nil
    H.RefreshSend()
end

-- Everyone worth offering: your characters, who you wrote to, friends.
function ns.People()
    local list, seen = {}, {}
    local bank = ns.BankAlt()
    local function Add(heading, names)
        local headed = false
        for _, entry in ipairs(names) do
            if not seen[entry.name:lower()] then
                if not headed then headed = true; list[#list + 1] = { head = heading } end
                seen[entry.name:lower()] = true
                list[#list + 1] = entry
            end
        end
    end
    local own, recent, friends = {}, {}, {}
    -- Nobody can mail themselves (sent to from another of your characters).
    local me = ns.MyFullName and ns.MyFullName()
    if type(me) == "string" then seen[me:lower()] = true end
    for _, entry in ipairs(ns.Characters()) do
        own[#own + 1] = { key = entry.key, name = entry.fullName, classFile = entry.classFile,
            note = bank and bank.key == entry.key and "bank alt" or (entry.level and ("level " .. entry.level) or "") }
    end
    for _, name in ipairs(type(ns.db.recent) == "table" and ns.db.recent[ns.Side()] or {}) do
        if not ns.GoneNamed(name) then recent[#recent + 1] = { name = name, note = "" } end
    end
    for index = 1, C_FriendList and tonumber(Call(C_FriendList.GetNumFriends)) or 0 do
        local info = Call(C_FriendList.GetFriendInfoByIndex, index)
        local name = type(info) == "table" and info.name
        if ns.Usable(name) and type(name) == "string" then friends[#friends + 1] = { name = name, note = info.connected and "online" or "" } end
    end
    Add("Your characters", own)
    Add("Sent to before", recent)
    Add("Friends", friends)
    return list
end

local function RefreshLeft()
    peopleButton:SetLabel(people and "Show bags" or "Choose who")
    if people then
        head:SetText("Who to send to")
        left:SetItems(ns.People(), ns.NobodyReason(), true)
    else
        head:SetText("Press to put on the mail")
        left:SetItems(ns.BagItems(), "Nothing in your bags can be mailed.", true)
    end
end

local function ShowPeople(yes)
    people = yes
    left:ScrollTo(0)
    RefreshLeft()
    -- All there once somebody is chosen: on to Send.
    H.PadRefresh(not people and sendButton.allowed and sendButton or left.rows[people and 2 or 1])
end

-- What stops this from going, or nil.
local function Wrong(items)
    local sending = ns.Sending()
    if sending then return sending.asked and "Answer the game's question." or "Sending..." end
    local amount, have = Amount(), tonumber(Call(GetMoney)) or 0
    if To() == "" then return "Who is it for?" end
    if cod and amount == 0 then return "How much should they pay?" end
    if cod and amount > MAX_COD then return "C.O.D. can't be over 10,000 gold." end
    if not cod and amount > 0 and ns.Postage() + amount > have then return "You don't have that much money." end
    if ns.Postage() > have then return "You can't pay the postage." end
    if #items == 0 and amount == 0 and Trim(bodyBox:GetText()) == "" and Trim(subjectBox:GetText()) == "" then
        return "Put something on it, or write something."
    end
end

-- What a first press on Send warns of, or nil.
local function Careful(items)
    local amount = Amount()
    if cod then return "Sure? They pay " .. ns.MoneyText(amount) end
    if amount > 0 then return "Sure? Send " .. ns.MoneyText(amount) end
    local name = To()
    if #items > 0 and not ns.CharacterNamed(name) and not ns.SentBefore(name) then return "First mail to them. Sure?" end
end
local function Signature(items) return To():lower() .. "|" .. Amount() .. "|" .. tostring(cod) .. "|" .. #items end

function H.RefreshSend()
    if not panel then return end
    dirty = false
    local items = ns.OnMail()
    for index, button in ipairs(slots) do
        local item
        for _, each in ipairs(items) do if each.slot == index then item = each end end
        button.item = item
        button.icon:SetShown(item ~= nil)
        if item then button.icon:SetTexture(item.icon) end
        button.count:SetText(item and item.count > 1 and tostring(item.count) or "")
        button:Allow(item ~= nil)
    end
    if #items == 0 then cod = false end
    -- A subject from what's on it, unless one was written.
    local wanted = ""
    if items[1] then
        wanted = items[1].name .. (items[1].count > 1 and (" (" .. items[1].count .. ")") or "") .. (#items > 1 and " and more" or "")
    elseif Amount() > 0 then
        wanted = "Money"
    end
    if Trim(subjectBox:GetText()) == autoSubject and wanted ~= autoSubject then
        autoSubject = wanted
        subjectBox:SetText(wanted)
    end
    payButton:SetLabel(cod and "They pay this (C.O.D.)" or "You send this")
    local canCod = not (C_Mail and C_Mail.IsCODEnabled) or Call(C_Mail.IsCODEnabled)
    payButton:Allow(#items > 0 and canCod)
    local name = To()
    local mine = name ~= "" and ns.CharacterNamed(name)
    -- One of your own shows in the class's color, as in the lists.
    local color = mine and mine.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[mine.classFile]
    if color then toBox:SetTextColor(color.r, color.g, color.b) else toBox:SetTextColor(1, 1, 1) end
    local bank = ns.BankAlt()
    toNote:SetText(name == "" and "" or mine and (bank and bank.key == mine.key and "|cff50d050your bank alt|r" or "|cff50d050your character|r")
        or (ns.SentBefore(name) and "|cffbbbbbbsent to before|r" or "|cffffb040not one of yours|r"))
    sums:SetText(("%d of %d on the mail    Postage %s"):format(#items, ns.SEND_SLOTS, ns.MoneyText(ns.Postage())))
    local wrong, careful = Wrong(items), Careful(items)
    warning:SetText(problem or wrong or "")
    sendButton:SetLabel(ns.Sending() and "Sending..." or (careful and H.Armed(sendButton, Signature(items)) and careful or "Send"))
    sendButton:Allow(not wrong)
    clearButton:Allow(not ns.Sending())
    RefreshLeft()
end

local function Empty()
    cod, reply, autoSubject, problem = false, nil, "", nil
    for _, box in ipairs({ subjectBox, bodyBox, goldBox, silverBox, copperBox }) do box:SetText("") end
    H.Disarm()
end

function H.ClearSend()
    ns.ClearMail()
    Empty()
    H.RefreshSend()
end

function H.PressSend()
    local items = ns.OnMail()
    problem = nil
    if Wrong(items) then H.RefreshSend(); return end
    local careful = Careful(items)
    if careful and not H.Arm(sendButton, Signature(items), careful, H.RefreshSend) then return end
    local subject, amount = Trim(subjectBox:GetText()), Amount()
    local ok, why = ns.SendNow({ to = To(), subject = subject ~= "" and subject or "Mail", body = bodyBox:GetText() or "",
        money = not cod and amount or 0, cod = cod and amount or 0, reply = reply })
    if not ok then problem = why end
    H.RefreshSend()
end

-- It went: say so, and an empty mail to the same person.
function H.SendDone(letter)
    if not panel then return end
    Empty()
    H.Say(letter and ("Sent to " .. letter.to .. ".") or "Sent.")
    H.RefreshSend()
end
function H.SendFailed(why)
    if not panel then return end
    problem = why or "The game refused that mail. Check the name. Nothing was sent."
    H.Say(problem, true)
    H.RefreshSend()
end

function H.ReplyTo(mail)
    H.ShowTab("send")
    toBox:SetText(mail.sender)
    local prefix, subject = MAIL_REPLY_PREFIX or "Re:", mail.subject
    if subject:sub(1, #prefix) ~= prefix then subject = prefix .. " " .. subject end
    subjectBox:SetText(subject)
    reply = mail.index
    H.RefreshSend()
    H.PadRefresh(bodyFrame)
end

function H.PickForMail(thing)
    if people then
        H.SetTo(thing.name)
        ShowPeople(false)
        return
    end
    if thing.locked then
        -- Already on it: off again.
        for _, item in ipairs(ns.OnMail()) do
            if item.id == thing.id and item.count == thing.count then ns.TakeOff(item.slot); return end
        end
        return
    end
    local ok, why = ns.PutOn(thing.bag, thing.slot)
    if not ok then H.Say(why == "full" and "The mail is full: twelve things at most." or "The game won't mail that.", true) end
    H.RefreshSend()
end

function view.build(_, parent)
    head = H.Text(parent, "GameFontHighlight")
    head:SetPoint("LEFT", parent, "TOPLEFT", 4, -14)
    peopleButton = H.Button(parent, "Choose who", 110, function() ShowPeople(not people) end)
    left = H.List(parent, {
        icon = true, noHead = true,
        columns = { { key = "count", width = 64 } },
        fill = function(row, thing)
            row.icon:SetShown(not people)
            row.name:ClearAllPoints()
            row.name:SetPoint("LEFT", people and 8 or H.M.row, 0)
            row.name:SetPoint("RIGHT", row, "RIGHT", left.nameRight, 0)
            row.name:SetText(thing.name)
            if people then
                local color = thing.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[thing.classFile]
                if color then row.name:SetTextColor(color.r, color.g, color.b) end
                row.count:SetText(thing.note)
            else
                row.icon:SetTexture(thing.icon)
                row.icon:SetDesaturated(thing.locked)
                row.name:SetTextColor(H.QualityColor(thing.quality))
                row.count:SetText(thing.locked and "|cff50d050on it|r" or (thing.count > 1 and ("x" .. thing.count) or ""))
            end
        end,
        chosen = function(thing) return (people and thing.name == To()) or (not people and thing.locked) end,
        click = function(thing) H.PickForMail(thing) end,
        tip = function(thing, row)
            if not people then
                H.Tip(row, function(tip) tip:SetBagItem(thing.bag, thing.slot) end, bodyFrame)
            elseif thing.key then
                H.Tip(row, function(tip) ns.AboutCharacter(tip, thing.key, thing.name) end, bodyFrame)
            end
        end,
    })

    panel = H.Panel(parent)
    local toLabel = H.Text(panel, "GameFontNormal")
    toLabel:SetText("To")
    toBox = H.Box(panel, 240, false, 48)
    toBox:HookScript("OnTextChanged", function(_, byHand) if byHand then problem = nil; H.Disarm(); H.RefreshSend() end end)
    toNote = H.Text(panel, "GameFontHighlightSmall")
    local subjectLabel = H.Text(panel, "GameFontNormal")
    subjectLabel:SetText("Subject")
    subjectBox = H.Box(panel, 360, false, 64)
    subjectBox:HookScript("OnTextChanged", function(_, byHand) if byHand then H.RefreshSend() end end)

    -- The letter: a button the controller can reach, over a box that wraps.
    bodyFrame = CreateFrame("Button", nil, panel)
    ns.Fill(bodyFrame, 0.02, 0.02, 0.03, 1)
    ns.Outline(bodyFrame, 0.5)
    local scroll = CreateFrame("ScrollFrame", nil, bodyFrame)
    scroll:SetPoint("TOPLEFT", 8, -6)
    scroll:SetPoint("BOTTOMRIGHT", -8, 6)
    bodyBox = CreateFrame("EditBox", nil, scroll)
    bodyBox:SetMultiLine(true)
    bodyBox:SetAutoFocus(false)
    bodyBox:SetMaxLetters(500)
    bodyBox:SetFontObject("GameFontHighlight")
    bodyBox:SetWidth(400)
    scroll:SetScrollChild(bodyBox)
    if SmartNavigation_MarkFrameIgnored then pcall(SmartNavigation_MarkFrameIgnored, bodyBox) end
    local hint = H.Text(bodyFrame, "GameFontDisable")
    hint:SetPoint("TOPLEFT", 10, -8)
    hint:SetText("Write a letter (if you like)")
    local focused = false
    local function Hint() hint:SetShown(not focused and (bodyBox:GetText() or "") == "") end
    bodyBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    bodyBox:SetScript("OnEditFocusGained", function() focused = true; Hint() end)
    bodyBox:SetScript("OnEditFocusLost", function() focused = false; Hint() end)
    bodyBox:SetScript("OnTextChanged", function(_, byHand) Hint(); if byHand then H.RefreshSend() end end)
    bodyBox:SetScript("OnCursorChanged", function(_, _, y, _, height)
        local tall, at = tonumber(scroll:GetHeight()) or 1, tonumber(scroll:GetVerticalScroll()) or 0
        local top, line = -(tonumber(y) or 0), tonumber(height) or 14
        if top < at then scroll:SetVerticalScroll(top)
        elseif top + line > at + tall then scroll:SetVerticalScroll(top + line - tall) end
    end)
    bodyFrame:SetScript("OnClick", function() bodyBox:SetFocus() end)

    slots = {}
    for index = 1, ns.SEND_SLOTS do
        local button = H.Button(panel, "", 36, function(self) if self.item then ns.TakeOff(self.item.slot) end end)
        button.fixed = true
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetPoint("TOPLEFT", 2, -2)
        button.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        button.count:SetPoint("BOTTOMRIGHT", -3, 3)
        button:SetScript("OnEnter", function(self)
            if self.item then
                H.Tip(self, function(tip) tip:SetSendMailItem(self.item.slot); tip:AddLine("Press to take it off", 0.8, 0.8, 0.8) end)
            end
        end)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        slots[index] = button
    end
    payButton = H.Button(panel, "You send this", 180, function() cod = not cod; H.Disarm(); H.RefreshSend() end)
    goldBox, silverBox, copperBox = H.Box(panel, 80, true, 6), H.Box(panel, 46, true, 2), H.Box(panel, 46, true, 2)
    local coins = {}
    for index, box in ipairs({ goldBox, silverBox, copperBox }) do
        box:HookScript("OnTextChanged", function(_, byHand) if byHand then problem = nil; H.Disarm(); H.RefreshSend() end end)
        coins[index] = H.Text(panel, "GameFontHighlight")
        coins[index]:SetText(({ "g", "s", "c" })[index])
    end
    sums = H.Text(panel, "GameFontHighlightSmall")
    warning = H.Text(panel, "GameFontHighlight")
    warning:SetTextColor(1, 0.75, 0.3)
    sendButton = H.Button(panel, "Send", 170, function() H.PressSend() end, "go")
    H.PadGlyph(sendButton, 1)
    sendButton.tall = true
    clearButton = H.Button(panel, "Start again", 100, function() H.ClearSend() end)
    sendButton:SetPoint("BOTTOMRIGHT", -12, 12)
    clearButton:SetPoint("BOTTOMLEFT", 12, 12)
    H.PadWide(peopleButton, toBox, subjectBox, bodyFrame, payButton)

    H.OnLayout(function(M)
        local width = H.IsRoomy() and 330 or 320
        local top = M.button + 8
        peopleButton:ClearAllPoints()
        peopleButton:SetPoint("TOPRIGHT", parent, "TOPLEFT", width, 0)
        left.frame:ClearAllPoints()
        left.frame:SetPoint("TOPLEFT", 0, -top)
        left.frame:SetPoint("BOTTOMLEFT", 0, 0)
        left.frame:SetWidth(width)
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", width + 8, 0)
        panel:SetPoint("BOTTOMRIGHT", 0, 0)
        local inner = H.WIDTH - H.PAD * 2 - width - 8 - 24
        local y, gap = -12, M.button + 8
        toLabel:ClearAllPoints()
        toLabel:SetPoint("LEFT", panel, "TOPLEFT", 12, y - M.button / 2)
        toBox:ClearAllPoints()
        toBox:SetPoint("TOPLEFT", 74, y)
        toNote:ClearAllPoints()
        toNote:SetPoint("LEFT", toBox, "RIGHT", 10, 0)
        y = y - gap
        subjectLabel:ClearAllPoints()
        subjectLabel:SetPoint("LEFT", panel, "TOPLEFT", 12, y - M.button / 2)
        subjectBox:ClearAllPoints()
        subjectBox:SetPoint("TOPLEFT", 74, y)
        subjectBox:SetWidth(inner - 62)
        y = y - gap
        -- The rest from the bottom up.
        local bottom = 12 + M.button + 10 + 10
        warning:ClearAllPoints()
        warning:SetPoint("BOTTOMLEFT", 12, bottom)
        warning:SetPoint("BOTTOMRIGHT", -12, bottom)
        bottom = bottom + 24
        payButton:ClearAllPoints()
        payButton:SetPoint("BOTTOMLEFT", 12, bottom)
        local before = payButton
        for index, box in ipairs({ goldBox, silverBox, copperBox }) do
            box:ClearAllPoints()
            box:SetPoint("LEFT", before, "RIGHT", index == 1 and 14 or 10, 0)
            coins[index]:ClearAllPoints()
            coins[index]:SetPoint("LEFT", box, "RIGHT", 4, 0)
            before = coins[index]
        end
        bottom = bottom + M.button + 10
        sums:ClearAllPoints()
        sums:SetPoint("BOTTOMLEFT", 12, bottom)
        bottom = bottom + 18
        local size = math.min(44, math.floor((inner - 5 * 11) / 12))
        for index, button in ipairs(slots) do
            button:ClearAllPoints()
            button:SetSize(size, size)
            button:SetPoint("BOTTOMLEFT", 12 + (index - 1) * (size + 5), bottom)
        end
        bottom = bottom + size + 10
        bodyFrame:ClearAllPoints()
        bodyFrame:SetPoint("TOPLEFT", 12, y)
        bodyFrame:SetPoint("BOTTOMRIGHT", -12, bottom)
        bodyBox:SetWidth(inner - 20)
    end)
end

-- For a new player (PadHints.lua).
H.AddTips("send", {
    { id = "send-who", text = "Start here: choose which character or friend gets it.", at = function() return peopleButton end },
    { id = "send-items", text = "Then choose things from your bags to put them in the mail.", at = function() return left.frame end },
    { id = "send-go", text = "{Y} sends it. It asks again if there is gold in it or the name is new.",
        mouse = "Send asks again if there is gold in it or the name is new.", at = function() return sendButton end },
})

function view.show()
    ns.Writing(true)
    people = false
    -- The bank alt, ready to go.
    if To() == "" then
        local bank = ns.BankAlt()
        if bank then toBox:SetText(bank.fullName) end
    end
    H.RefreshSend()
end
function view.target() return To() ~= "" and left.rows[1] or peopleButton end
function view.leave() if not ns.Running() then ns.Writing(false) end; H.Disarm() end
function view.hide() ns.Writing(false); H.Disarm() end
function view.back()
    if people then ShowPeople(false); return true end
end
function view.tick()
    ns.CheckWait()
    if dirty then H.RefreshSend(); H.PadRefresh() end
end
function H.SendDirty() dirty = true end

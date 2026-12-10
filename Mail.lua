local _, ns = ...

-- Reading, taking and sending mail, with the game's own functions. No
-- windows here: HouseInbox, HouseSend and HouseQuick show it.

local Usable = ns.Usable
local SEND_SLOTS = ATTACHMENTS_MAX_SEND or 12
local TAKE_SLOTS = ATTACHMENTS_MAX_RECEIVE or 16
ns.SEND_SLOTS, ns.TAKE_SLOTS = SEND_SLOTS, TAKE_SLOTS

local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end
local function Number(value) return Usable(value) and tonumber(value) or 0 end
local function Changed(...) if ns.MailChanged then ns.Try("MailChanged", ns.MailChanged, ...) end end

----------------------------------------------------------------------------
-- What's in the mailbox
----------------------------------------------------------------------------

-- The auction house's subjects ("Auction expired: %s") as patterns.
local SUBJECTS = {}
for name, what in pairs({ AUCTION_EXPIRED_MAIL_SUBJECT = "expired", AUCTION_REMOVED_MAIL_SUBJECT = "cancelled",
        AUCTION_OUTBID_MAIL_SUBJECT = "outbid", AUCTION_SOLD_MAIL_SUBJECT = "sale", AUCTION_WON_MAIL_SUBJECT = "bought" }) do
    local text = _G[name]
    if type(text) == "string" and text:find("%%s") then
        SUBJECTS[#SUBJECTS + 1] = { what = what, pattern = "^" .. text:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("%%s", "(.+)") .. "$" }
    end
end
local WORDS = { expired = "Didn't sell", cancelled = "Cancelled", outbid = "Outbid", sale = "Sold", bought = "Bought", pending = "Sold, money on its way" }

function ns.Header(index)
    if not GetInboxHeaderInfo then return nil end
    local ok, package, stationery, sender, subject, money, cod, days, items, read, returned, textMade, canReply, gm = pcall(GetInboxHeaderInfo, index)
    if not ok then return nil end
    local header = { index = index, icon = package or stationery, money = Number(money), cod = Number(cod), days = Number(days),
        items = Number(items), read = read and true or false, returned = returned and true or false, canReply = canReply and true or false,
        gm = gm and true or false, sender = Usable(sender) and type(sender) == "string" and sender or "Unknown",
        subject = Usable(subject) and type(subject) == "string" and subject or "" }
    if gm then header.icon = stationery end
    header.canDelete = Call(InboxItemCanDelete, index) and true or false
    local kind, item, _, bid, _, deposit, cut, _, _, _, count = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
    if GetInboxInvoiceInfo then
        local okInvoice
        okInvoice, kind, item, _, bid, _, deposit, cut, _, _, _, count = pcall(GetInboxInvoiceInfo, index)
        if not okInvoice then kind = nil end
    end
    if type(kind) == "string" then
        header.what = kind == "seller" and "sale" or kind == "seller_temp_invoice" and "pending" or kind == "buyer" and "bought" or nil
        header.item, header.bid, header.deposit, header.cut, header.count = item, Number(bid), Number(deposit), Number(cut), Number(count)
    end
    if not header.what then
        for _, subjectKind in ipairs(SUBJECTS) do
            local found = header.subject:match(subjectKind.pattern)
            if found then header.what, header.item = subjectKind.what, found; break end
        end
    end
    if header.what and type(header.item) == "string" then
        header.title = WORDS[header.what] .. ": " .. header.item .. ((header.count or 0) > 1 and (" x" .. header.count) or "")
    else
        header.title = header.subject ~= "" and header.subject or "(no subject)"
    end
    -- The same mail again after the list moves.
    header.key = header.sender .. "|" .. header.subject .. "|" .. header.cod .. "|" .. (header.what or "")
    return header
end

function ns.Inbox()
    local list, count, total = {}, Call(GetInboxNumItems)
    if GetInboxNumItems then
        local ok, a, b = pcall(GetInboxNumItems)
        count, total = ok and Number(a) or 0, ok and Number(b) or 0
    end
    for index = 1, count or 0 do list[#list + 1] = ns.Header(index) end
    return list, math.max(total or 0, count or 0)
end

-- What is attached to a mail.
function ns.Attachments(index)
    local list = {}
    for slot = 1, TAKE_SLOTS do
        if Call(HasInboxItem, index, slot) then
            local ok, name, id, icon, count, quality = pcall(GetInboxItem, index, slot)
            list[#list + 1] = { slot = slot, name = ok and Usable(name) and name or "?", id = ok and id or nil, icon = ok and icon or nil,
                count = ok and Number(count) or 1, quality = ok and quality or nil }
        end
    end
    return list
end

----------------------------------------------------------------------------
-- Taking everything
----------------------------------------------------------------------------

local DELAY = 0.15
local ANSWER = 1.5           -- how long the game gets to hand something over
local SETTLE = 0.6           -- and to clear away a mail that is empty now
local job
local ticker = CreateFrame("Frame")
ticker:Hide()

local function FreeSlots()
    return C_Container and C_Container.CalculateTotalNumberOfFreeBagSlots and Number(Call(C_Container.CalculateTotalNumberOfFreeBagSlots)) or 1
end

function ns.Taking() return job ~= nil end

local function Finish(why)
    if not job then return end
    local done = job
    job = nil
    ticker:Hide()
    if C_Mail and C_Mail.SetOpeningAll then pcall(C_Mail.SetOpeningAll, false) end
    done.why = why
    done.earned = math.max(done.gold, Number(Call(GetMoney)) - done.money)
    -- The mailbox only ever shows so many at once.
    local _, total = ns.Inbox()
    done.left = total
    if C_Mail and C_Mail.CanCheckInbox and CheckInbox then
        local ok, can = pcall(C_Mail.CanCheckInbox)
        local shown = Call(GetInboxNumItems)
        if ok and can and total > Number(shown) then pcall(CheckInbox) end
    end
    Changed("taken", done)
end
ns.StopTaking = Finish

-- One mail's money, C.O.D., item count and whether Blizzard sent it,
-- without building a table (ns.Header makes one, with strings, per mail).
-- Nil when the game wouldn't say, as ns.Header gives nil then.
local function Raw(index)
    if not GetInboxHeaderInfo then return nil end
    local ok, _, _, _, _, money, cod, _, items, _, _, _, _, gm = pcall(GetInboxHeaderInfo, index)
    if not ok then return nil end
    return Number(money), Number(cod), Number(items), gm and true or false
end

-- What is in the mailbox altogether.
local function Totals()
    local count, money, items = Number(Call(GetInboxNumItems)), 0, 0
    for index = 1, count do
        local m, _, n = Raw(index)
        if m then money, items = money + m, items + n end
    end
    return count, money, items
end
ns.MailTotals = Totals

-- One look at the mailbox per step (1.2.0; before, each step read every
-- mail three times over and made a table for each, about 1,000 a second
-- with a full inbox). Gives the totals and the next thing to take: what to
-- do, the mail, the slot and the item. Each step looks afresh, so the
-- inbox changing between steps is always seen; within a step nothing can
-- change it. Only the mail it picks is read in full.
local function Scan()
    job.cod, job.gmLeft, job.full = 0, 0, false
    local free = FreeSlots()
    local count, money, items = Number(Call(GetInboxNumItems)), 0, 0
    local what, header, slot, id
    for index = 1, count do
        local m, cod, n, gm = Raw(index)
        if m then
            money, items = money + m, items + n
            if cod > 0 then job.cod = job.cod + 1
            elseif gm then job.gmLeft = job.gmLeft + 1
            elseif not what then
                -- The money's "already refused" mark needs the mail's key.
                local full = m > 0 and ns.Header(index)
                if full and not job.bad["money" .. full.key] then
                    what, header = "money", full
                elseif n > 0 and not job.goldOnly then
                    for at = TAKE_SLOTS, 1, -1 do
                        if Call(HasInboxItem, index, at) then
                            local _, itemID = Call(GetInboxItem, index, at)
                            if not job.bad[itemID or 0] then
                                if free > 0 then
                                    full = full or ns.Header(index)
                                    if full then what, header, slot, id = "item", full, at, itemID end
                                    break
                                end
                                job.full = true
                            end
                        end
                    end
                end
            end
        end
    end
    return count, money, items, what, header, slot, id
end

-- Whether what was asked for last is done with. The mails move up when an
-- emptied one goes, so nothing more is asked for until it has: the next
-- request would be for the wrong mail. Given this step's totals.
local function Settled(count, money, items)
    local ask = job.ask
    if not ask then return true end
    local now = GetTime()
    if not ask.came then
        local came = money < ask.money or items < ask.items
        if not came then
            -- No answer: ask again (Step counts how often).
            if now - ask.at < ANSWER then return false end
            job.ask = nil
            return true
        end
        ask.came = now
        if ask.what == "money" then job.mails, job.gold = job.mails + 1, job.gold + ask.worth
        else job.items = job.items + 1 end
        Changed("taking", job)
    end
    if ask.empties and count >= ask.count and now - ask.came < SETTLE then return false end
    job.ask = nil
    return true
end

local function Step()
    if not job then return end
    if C_Mail and C_Mail.IsCommandPending and Call(C_Mail.IsCommandPending) then return end
    local count, money, items, what, header, slot, id = Scan()
    if not Settled(count, money, items) then return end
    if not what then Finish(job.full and "full" or "done"); return end
    -- The same request over and over means the game isn't taking it.
    local same = what .. header.index .. ":" .. tostring(slot) .. ":" .. header.key .. count .. ":" .. header.money .. ":" .. header.items
    job.tries = same == job.last and (job.tries or 0) + 1 or 0
    job.last = same
    if job.tries >= 3 then
        job.bad[what == "money" and ("money" .. header.key) or (id or 0)] = true
        job.tries = 0
        job.refused = (job.refused or 0) + 1
        return
    end
    job.ask = { what = what, worth = header.money, at = GetTime(), count = count, money = money, items = items,
        empties = what == "money" and header.items == 0 or what == "item" and header.items == 1 and header.money == 0 }
    if what == "money" then pcall(TakeInboxMoney, header.index) else pcall(TakeInboxItem, header.index, slot) end
end

ticker:SetScript("OnUpdate", function(self, elapsed)
    self.wait = (self.wait or 0) - elapsed
    if self.wait > 0 then return end
    self.wait = DELAY
    ns.Try("take", Step)
end)

-- Takes everything (or only the gold). C.O.D. mail and mail from Blizzard
-- is left, as the game's own Open All leaves it.
function ns.TakeAll(goldOnly)
    if job then Finish("stopped"); return end
    job = { goldOnly = goldOnly, items = 0, mails = 0, gold = 0, money = Number(Call(GetMoney)), bad = {}, cod = 0, gmLeft = 0 }
    if C_Mail and C_Mail.SetOpeningAll then pcall(C_Mail.SetOpeningAll, true) end
    ticker.wait = 0
    ticker:Show()
    Changed("taking", job)
end

-- What was taken, in words.
function ns.TakenText(done)
    local parts = {}
    if done.earned > 0 then parts[#parts + 1] = ns.MoneyText(done.earned) end
    if done.items > 0 then parts[#parts + 1] = ns.Plural(done.items, "stack") end
    local text = #parts > 0 and ("Took " .. table.concat(parts, " and ") .. ".") or "Nothing to take."
    if done.why == "full" then text = text .. " Your bags are full."
    elseif done.why == "stopped" then text = text .. " Stopped."
    elseif done.why == "asked" then text = text .. " The game is asking you about the next one." end
    if (done.refused or 0) > 0 then text = text .. (" The game wouldn't give %d."):format(done.refused) end
    if done.cod > 0 and not done.goldOnly then text = text .. (" Left: %s to pay for."):format(ns.Plural(done.cod, "C.O.D. mail")) end
    return text
end

----------------------------------------------------------------------------
-- What's on the mail being written
----------------------------------------------------------------------------

function ns.OnMail()
    local list = {}
    if not GetSendMailItem then return list end
    for slot = 1, SEND_SLOTS do
        local ok, name, id, icon, count, quality = pcall(GetSendMailItem, slot)
        if ok and Usable(name) and name then
            list[#list + 1] = { slot = slot, name = name, id = id, icon = icon, count = Number(count), quality = quality }
        end
    end
    return list
end

local function EmptySlot()
    for slot = 1, SEND_SLOTS do
        local ok, name = pcall(GetSendMailItem, slot)
        if ok and not name then return slot end
    end
end

-- Puts a stack from the bags on the mail. True when the game took it.
function ns.PutOn(bag, slot)
    local at = EmptySlot()
    if not at then return false, "full" end
    if ClearCursor then ClearCursor() end
    C_Container.PickupContainerItem(bag, slot)
    ClickSendMailItemButton(at)
    if CursorHasItem and CursorHasItem() then
        ClearCursor()
        return false, "refused"
    end
    return true
end

function ns.TakeOff(at)
    pcall(ClickSendMailItemButton, at, true)
end

function ns.ClearMail()
    if ClearSendMail then pcall(ClearSendMail) end
end

function ns.Postage() return Number(Call(GetSendMailPrice)) end

-- Right-clicking in the bags puts things on the mail while this is on.
function ns.Writing(on)
    if SetSendMailShowing then pcall(SetSendMailShowing, on and true or false) end
end

----------------------------------------------------------------------------
-- Sending
----------------------------------------------------------------------------

local pending                -- the mail on its way: { to, subject, items, money, cod }
local out                    -- sending state: { at, asked } while the game hasn't answered
local run                    -- Quick send, over several mails

function ns.Sending() return out end
function ns.Running() return run end

-- Sends what is on the mail now. letter = { to, subject, body, money, cod,
-- reply }. False and why when it didn't go. Only ever from a press, or the
-- next mail of a Quick send that was pressed.
function ns.SendNow(letter)
    if out then return false, "Still waiting for the last one." end
    if ns.Postage() + (letter.money or 0) > Number(Call(GetMoney)) then
        return false, "Not enough money: it takes " .. ns.MoneyText(ns.Postage() + (letter.money or 0)) .. "."
    end
    pcall(SetSendMailCOD, 0)
    pcall(SetSendMailMoney, 0)
    if (letter.money or 0) > 0 then
        if not pcall(SetSendMailMoney, letter.money) then return false, "The game wouldn't put that money on the mail." end
    elseif (letter.cod or 0) > 0 then
        if not pcall(SetSendMailCOD, letter.cod) then return false, "The game wouldn't set the C.O.D." end
    end
    out = { at = GetTime(), to = letter.to }
    local ok = pcall(SendMail, letter.to, letter.subject, letter.body or "", letter.reply)
    if not ok then
        out = nil
        return false, "The game didn't take that. Nothing was sent."
    end
    return true
end

local function EndRun(why, bad)
    local was = run
    run = nil
    if was then was.why, was.bad = why, bad; Changed("ran", was) end
end

local function RunStep()
    if not run then return end
    if not ns.mailOpen then EndRun("The mailbox was closed.", true); return end
    if not ns.CharacterNamed(run.to) then EndRun("That is not a character of yours on this realm and faction.", true); return end
    if #ns.OnMail() > 0 then
        EndRun("There are things on the mail on the Send tab: send them or clear it first.", true)
        return
    end
    local on = 0
    while run.at <= #run.items and on < SEND_SLOTS do
        local item = run.items[run.at]
        run.at = run.at + 1
        local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
        if type(info) == "table" and info.itemID == item.id and not info.isLocked then
            if ns.PutOn(item.bag, item.slot) then on = on + 1 else run.refused = run.refused + 1 end
        else
            run.gone = run.gone + 1
        end
    end
    if on == 0 then EndRun(run.stacks == 0 and "The game wouldn't put them on a mail." or nil, run.stacks == 0); return end
    run.pending = on
    local ok, why = ns.SendNow({ to = run.to, subject = run.subject, body = "" })
    if not ok then
        ns.ClearMail()
        EndRun(why, true)
        return
    end
    Changed("running", run)
end

-- Mails a list of stacks to one of your characters, twelve to a mail, the
-- next as each one goes. Call from a press.
function ns.Run(to, subject, items)
    if run or out then return false end
    run = { to = to, subject = subject, items = items, at = 1, mails = 0, stacks = 0, refused = 0, gone = 0 }
    ns.Writing(true)
    RunStep()
    return run ~= nil
end
function ns.StopRun() if run then EndRun("Stopped.") end end

if hooksecurefunc and type(SendMail) == "function" then
    -- Also what the game's own window sends.
    hooksecurefunc("SendMail", function(to, subject)
        local items = {}
        for _, item in ipairs(ns.OnMail()) do items[#items + 1] = { id = item.id, count = item.count, name = item.name } end
        if type(to) ~= "string" then return end
        pending = { to = to, subject = subject, items = items, money = Number(Call(GetSendMailMoney)), cod = Number(Call(GetSendMailCOD)) }
    end)
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "MAIL_SEND_SUCCESS", "MAIL_FAILED", "MAIL_SUCCESS", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "MAIL_SEND_INFO_UPDATE",
        "BAG_UPDATE_DELAYED", "SECURE_TRANSFER_CONFIRM_SEND_MAIL", "SECURE_TRANSFER_CONFIRM_TAKE_MAIL_MONEY", "SECURE_TRANSFER_CANCEL" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, arg)
    if not ns.db then return end
    if event == "MAIL_SEND_SUCCESS" then
        local went = pending
        pending, out = nil, nil
        if went then ns.Try("NoteSent", ns.NoteSent, went) end
        if run then
            run.mails, run.stacks, run.pending = run.mails + 1, run.stacks + (run.pending or 0), nil
            if run.at <= #run.items then
                Changed("running", run)
                C_Timer.After(0.6, function() ns.Try("RunStep", RunStep) end)
            else
                EndRun()
            end
        else
            Changed("sent", went)
        end
    elseif event == "MAIL_FAILED" then
        if job and type(arg) == "number" then job.bad[arg] = true; job.refused = (job.refused or 0) + 1 end
        if out then
            pending, out = nil, nil
            if run then
                ns.ClearMail()
                EndRun("The game refused a mail.", true)
            else
                Changed("failed")
            end
        end
    elseif event == "SECURE_TRANSFER_CONFIRM_SEND_MAIL" then
        if out then out.asked = true end
        Changed("asked")
    elseif event == "SECURE_TRANSFER_CANCEL" then
        -- The question is gone: a moment for the mail to go, else it didn't.
        if out and out.asked then out.asked, out.closed, out.at = nil, true, GetTime() - 7 end
    elseif event == "SECURE_TRANSFER_CONFIRM_TAKE_MAIL_MONEY" then
        if job then Finish("asked") end
    elseif event == "MAIL_CLOSED" then
        pending, out = nil, nil
        if job then Finish("closed") end
        if run then EndRun("The mailbox was closed.", true) end
    elseif event == "MAIL_INBOX_UPDATE" then
        Changed("inbox")
    elseif event == "MAIL_SEND_INFO_UPDATE" or event == "BAG_UPDATE_DELAYED" then
        Changed("bags")
    end
end)

-- No word from the game: let the person press again, but say so.
function ns.CheckWait()
    if out and not out.asked and GetTime() - out.at > 10 then
        local why = out.closed and "Not sent." or "No answer from the game. Check your bags before sending again."
        pending, out = nil, nil
        if run then EndRun(why, true) else Changed("failed", why) end
    end
end

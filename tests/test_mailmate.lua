-- MailMate's own logic against the fake API in wow_stub.lua.

local clock = 1800000000
time = function() return clock end
PLAYER_GUID = "Player-1-0001"
GetRealmName = function() return "Forever" end
GetUnitName = function() return "Mine Wolf" end
UnitClass = function() return "Hunter", "HUNTER" end
UNITS.player = { name = "Mine" }
local calls = {}
local function Note(name, result) _G[name] = function(...) calls[#calls + 1] = { name, ... }; return result end end
local function Last(name) for i = #calls, 1, -1 do if calls[i][1] == name then return calls[i] end end end
local function Count(name) local n = 0; for _, call in ipairs(calls) do if call[1] == name then n = n + 1 end end return n end
for _, name in ipairs({ "CloseMail", "CheckInbox", "DeleteInboxItem", "ReturnInboxItem", "AutoLootMailItem", "SetSendMailShowing",
    "ClearCursor", "Screenshot", "ReloadUI" }) do Note(name) end

-- The mailbox.
local MAIL = {}
local money = 100000
GetMoney = function() return money end
GetInboxNumItems = function() return #MAIL, #MAIL end
GetInboxHeaderInfo = function(i)
    local m = MAIL[i]
    local n = 0
    for _ in pairs(m.items or {}) do n = n + 1 end
    return nil, 1, m.from, m.subject, m.money or 0, m.cod or 0, m.days or 20, n > 0 and n or nil, m.read, false, false, m.reply, m.gm
end
GetInboxText = function(i) return MAIL[i].text end
GetInboxInvoiceInfo = function(i) if MAIL[i].sale then return "seller", MAIL[i].sale, nil, 1000, 1000, 50, 60, 0, 0, 0, 5 end end
InboxItemCanDelete = function(i) return not MAIL[i].reply end
HasInboxItem = function(i, s) return MAIL[i] and MAIL[i].items and MAIL[i].items[s] ~= nil end
GetInboxItem = function(i, s) local it = MAIL[i] and MAIL[i].items and MAIL[i].items[s]; if it then return it[2], it[1], 99, it[3], 1 end end
local function Tidy() for i = #MAIL, 1, -1 do local m = MAIL[i]; if (m.money or 0) == 0 and not next(m.items or {}) and not m.text then table.remove(MAIL, i) end end end
TakeInboxMoney = function(i) calls[#calls + 1] = { "TakeInboxMoney", i }; money = money + MAIL[i].money; MAIL[i].money = 0; Tidy() end
TakeInboxItem = function(i, s) calls[#calls + 1] = { "TakeInboxItem", i, s }; MAIL[i].items[s] = nil; Tidy() end
local free = 10
C_Mail = { IsCommandPending = function() return false end, SetOpeningAll = function() end, CanCheckInbox = function() return true, 0 end, IsCODEnabled = function() return true end }

-- The bags and the mail being written.
local CLASS = { [2589] = { 7, 5 }, [2770] = { 7, 7 }, [774] = { 7, 11 }, [50] = { 0, 0 } }
local NAMES = { [2589] = "Linen Cloth", [2770] = "Copper Ore", [774] = "Malachite", [50] = "Bread" }
local bag, onMail, cursor = {}, {}, nil
local function Fill()
    bag, onMail, cursor = {}, {}, nil
    for i = 1, 14 do bag[i] = { itemID = 2589, stackCount = 20, quality = 1, hyperlink = "|h[Linen Cloth]|h" } end
    bag[15] = { itemID = 2770, stackCount = 5, quality = 1, hyperlink = "|h[Copper Ore]|h" }
    bag[16] = { itemID = 50, stackCount = 1, quality = 1, hyperlink = "|h[Bread]|h" }
    bag[17] = { itemID = 774, stackCount = 1, quality = 1, isBound = true, hyperlink = "|h[Malachite]|h" }
end
Fill()
C_Container = { GetContainerNumSlots = function(b) return b == 0 and 20 or 0 end,
    GetContainerItemInfo = function(b, s) return b == 0 and bag[s] or nil end,
    PickupContainerItem = function(_, s) cursor = s end,
    CalculateTotalNumberOfFreeBagSlots = function() return free end }
C_Item = { GetItemInfoInstant = function(id) return id, "", "", "", 1, CLASS[id][1], CLASS[id][2] end, GetItemInfo = function(id) return NAMES[id], "", 1 end }
GetSendMailItem = function(s) local i = onMail[s] and bag[onMail[s]]; if i then return NAMES[i.itemID], i.itemID, 99, i.stackCount, 1 end end
ClickSendMailItemButton = function(s, off)
    if off then if onMail[s] then bag[onMail[s]].isLocked = nil; onMail[s] = nil end
    elseif cursor then bag[cursor].isLocked = true; onMail[s] = cursor; cursor = nil end
end
CursorHasItem = function() return cursor ~= nil end
ClearSendMail = function() for s, at in pairs(onMail) do bag[at].isLocked = nil end; onMail = {} end
GetSendMailPrice = function() return 30 end
local sendMoney, sendCod = 0, 0
SetSendMailMoney = function(n) sendMoney = n end
SetSendMailCOD = function(n) sendCod = n end
GetSendMailMoney = function() return sendMoney end
GetSendMailCOD = function() return sendCod end
Note("SendMail")
local function Went()
    for _, at in pairs(onMail) do bag[at] = nil end
    onMail = {}
    Fire("MAIL_SEND_SUCCESS")
end

-- Somebody else's, and yours on another realm or faction, must never show.
AltGlanceDB = { chars = {
    ["Player-1-0002"] = { fullName = "Bank Wolf", faction = "Alliance", classFile = "MAGE", mailItems = { [2770] = 3 }, mailSeen = clock - 100 },
    ["Player-1-0003"] = { fullName = "Horde Alt", faction = "Horde" },
    ["Player-2-0004"] = { fullName = "Other Realm", faction = "Alliance" },
    ["Player-1-0005"] = { fullName = "Crafter Wolf", faction = "Alliance" },
    ["Player-1-0006"] = { name = "Noname", faction = "Alliance" },
}, bankAlt = { ["X|Alliance"] = "Player-1-0002" }, mailKinds = { ore = false } }

MailFrame = CreateFrame("Frame")
local ns = LoadAddon(ADDON_DIR, "MailMate")
local function check(cond, what) if not cond then error("CHECK FAILED: " .. what, 2) end; io.write("pass  ", what, "\n") end
local function RunAfters() local list = AFTERS; AFTERS = {}; for _, fn in ipairs(list) do fn() end end
local H = ns.H
local function Frame(test)
    for _, f in ipairs(Frames()) do if f.__shown and test(f) then return f end end
end
local function Words(f) local label = rawget(f, "label"); return label and type(label.__text) == "string" and label.__text or "" end
local function ByLabel(start) return Frame(function(f) return Words(f):sub(1, #start) == start and f.__scripts.OnClick end) or error("no button starting " .. start, 2) end
local function Button(words) return Frame(function(f) return Words(f) == words and f.__scripts.OnClick end) or error("no button says " .. words, 2) end
local function Click(button) assert(button.allowed ~= false, "pressed a grayed-out button: " .. Words(button)); button.__scripts.OnClick(button) end
local function Row(words, nth)
    for _, f in ipairs(Frames()) do
        if rawget(f, "item") and rawget(f, "name") and f.name.__text and f.name.__text:find(words, 1, true) and f.__shown then
            nth = (nth or 1) - 1
            if nth <= 0 then return f end
        end
    end
    error("no row says " .. words, 2)
end
local function Said(words) return Frame(function(f) return rawget(f, "__text") and f.__text:find(words, 1, true) end) ~= nil end
local function SendButton() return Frame(function(f) return rawget(f, "tall") and Words(f) == "Send" end) or error("no Send", 2) end
local function Quick(words) return Frame(function(f) return rawget(f, "item") and rawget(f.item, "item") and f.name.__text:sub(1, #words) == words end) end
local function Pump(n) for _, f in ipairs(Frames()) do if f.__scripts.OnUpdate and rawget(f, "wait") then for _ = 1, n or 30 do NOW = NOW + 0.2; f.__scripts.OnUpdate(f, 1) end end end end

Fire("ADDON_LOADED", "MailMate")
Fire("PLAYER_LOGIN")
check(#ns.Characters() == 2, "only characters on this realm and faction, with a full name")
check(ns.BankAlt().fullName == "Bank Wolf", "AltGlance's bank alt until one is chosen here")

MAIL = {
    { from = "Auction House", subject = "Auction successful: Linen Cloth", money = 990, sale = "Linen Cloth" },
    { from = "Stranger Sam", subject = "Buy this", cod = 5000, items = { { 774, "Malachite", 1 } }, reply = true },
    { from = "Bank Wolf", subject = "Stuff", items = { { 2589, "Linen Cloth", 20 }, { 2770, "Copper Ore", 3 } }, days = 2, reply = true },
    { from = "Blizzard", subject = "From us", gm = true, items = { { 50, "Bread", 1 } } },
    { from = "Friend Fay", subject = "Hello", text = "Secret words", reply = true },
}
Fire("MAIL_SHOW")
Fire("MAIL_INBOX_UPDATE")
RunAfters()
do
    local realRead, reads = ns.ReadMailbox, 0
    ns.ReadMailbox = function(...) reads = reads + 1; return realRead(...) end
    for _ = 1, 4 do Fire("MAIL_INBOX_UPDATE") end
    RunAfters()
    check(reads == 1, "four mailbox changes in a row are read once: " .. reads)
    Fire("MAIL_INBOX_UPDATE")
    Fire("MAIL_CLOSED")
    check(reads == 2, "a change just before the mailbox closes is still read")
    RunAfters()
    check(reads == 2, "and not read again after it closed")
    ns.ReadMailbox = realRead
    Fire("MAIL_SHOW")
    RunAfters()
end
check(MailMateHouse and MailMateHouse:IsShown() and H.Current() == "inbox", "the mailbox opens MailMate's window on the inbox")
H.RefreshInbox()
check(Row("Sold: Linen Cloth x5"), "a sale says what sold")
check(Said("one runs out in 2 days"), "what runs out soon is said")
Click(Row("Sold: Linen Cloth"))
check(Said("You get " .. ns.MoneyText(990)), "and how the money adds up")
Click(Row("Buy this"))
Click(ByLabel("Pay "))
check(Count("TakeInboxItem") == 0, "C.O.D. never pays on one press")
Click(ByLabel("Sure? Pay"))
check(Count("TakeInboxItem") == 1, "but does on the second")
check(H.Back() and MailMateHouse:IsShown(), "back closes the mail, not the mailbox")
table.insert(MAIL, 2, { from = "Stranger Sam", subject = "Buy this", cod = 5000, items = { { 774, "Malachite", 1 } }, reply = true })
H.RefreshInbox()
local before = money
Click(Button("Take everything"))
Pump()
check(not ns.Taking() and money == before + 990, "take everything takes the gold")
check(#MAIL == 3 and MAIL[1].cod == 5000 and MAIL[2].gm, "and the things, but pays for nothing and leaves Blizzard's")
check(Said("1 C.O.D. mail to pay for"), "and says what it left")
check(Count("TakeInboxMoney") == 1, "each thing asked for once")
check(Said("Took " .. ns.MoneyText(990) .. " and 2 stacks."), "and it counts what came")
-- As in the game: the thing goes first, the emptied mail a moment later.
do
    local takeMoney, takeItem, box, num = TakeInboxMoney, TakeInboxItem, MAIL, GetInboxNumItems
    local wrong, gone = 0, nil
    MAIL = { { from = "A", subject = "one", money = 5 }, { from = "A", subject = "two", money = 6 }, { from = "B", subject = "three", items = { { 50, "Bread", 1 } } } }
    TakeInboxMoney = function(i)
        if gone then wrong = wrong + 1 end
        money, MAIL[i].money, gone = money + MAIL[i].money, 0, { MAIL[i], NOW + 0.3 }
    end
    TakeInboxItem = function(i, s)
        if gone then wrong = wrong + 1 end
        MAIL[i].items[s], gone = nil, { MAIL[i], NOW + 0.3 }
    end
    local clockWas = GetTime
    NOW = clockWas()
    GetTime = function() return NOW end
    GetInboxNumItems = function()
        if gone and NOW >= gone[2] then
            for i = #MAIL, 1, -1 do if MAIL[i] == gone[1] then table.remove(MAIL, i) end end
            gone = nil
        end
        return #MAIL, #MAIL
    end
    H.RefreshInbox()
    ns.TakeAll()
    for _ = 1, 60 do NOW = NOW + 0.1; Pump(1) end
    check(not ns.Taking() and #MAIL == 0 and wrong == 0, "nothing is asked for while an emptied mail is still there")
    check(Said("Took " .. ns.MoneyText(11) .. " and 1 stack."), "and the sum is right")
    TakeInboxMoney, TakeInboxItem, MAIL, GetInboxNumItems, GetTime = takeMoney, takeItem, box, num, clockWas
    money = money - 11
    H.RefreshInbox()
end
-- Full bags, and a game that won't give.
MAIL[#MAIL + 1] = { from = "X Y", subject = "a", items = { { 2589, "Linen Cloth", 1 } } }
MAIL[#MAIL + 1] = { from = "X Y", subject = "b", money = 7 }
free = 0
H.RefreshInbox()
Click(Button("Take everything"))
Pump()
check(Said("bags are full") and money == before + 997, "with full bags the gold is still taken")
free = 5
local give = TakeInboxItem
TakeInboxItem = function() end
H.RefreshInbox()
Click(Button("Take everything"))
Pump(60)
check(not ns.Taking() and Said("wouldn't give"), "and it doesn't ask for ever")
TakeInboxItem = give
Click(Row("Hello"))
Click(Button("Send back"))
check(Count("ReturnInboxItem") == 0, "sending back takes two presses")
Click(Button("Sure? Send back"))
check(Last("ReturnInboxItem"), "and then goes")

-- Send.
H.ShowTab("send")
check(Last("SetSendMailShowing")[2] == true, "right-clicking the bags puts things on the mail")
check(Said("your bank alt"), "the bank alt's name is there")
Click(Row("Linen Cloth"))
H.RefreshSend()
check(#ns.OnMail() == 1 and Said("1 of 12 on the mail"), "a press puts it on the mail")
Click(SendButton())
check(Last("SendMail")[2] == "Bank Wolf" and Last("SendMail")[3] == "Linen Cloth (20)", "to your own in one press, with a subject")
local sends = Count("SendMail")
H.PressSend()
check(Count("SendMail") == sends, "pressing again before the answer sends nothing more")
Went()
check(Said("Sent to Bank Wolf"), "and it says when it went")
check(#ns.SentList() == 1 and ns.SentList()[1].items[1].count == 20, "the sent list has it")
H.SetTo("Stranger Sam")
Click(Row("Bread"))
H.RefreshSend()
Click(SendButton())
check(Count("SendMail") == sends, "the first mail to someone new asks")
Click(ByLabel("First mail"))
check(Count("SendMail") == sends + 1, "then goes")
Fire("MAIL_FAILED")
check(Said("refused that mail") and #ns.OnMail() == 1, "a refused mail says so and keeps what's on it")
H.ClearSend()
check(#ns.OnMail() == 0, "start again takes it all off")
-- The name in the To box: its class color for your own, white otherwise.
do
    local had = RAID_CLASS_COLORS
    RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
    H.SetTo("Bank Wolf")
    local box = Frame(function(f) return f.__scripts.OnEscapePressed and f.__scripts.OnTextChanged and rawget(f, "__text") == "Bank Wolf" end)
    local r, g, b
    box.SetTextColor = function(_, ...) r, g, b = ... end
    H.RefreshSend()
    check(r == 0.25 and g == 0.78 and b == 0.92, "To: your own character in the class's color")
    H.SetTo("bank wolf")
    check(r == 0.25, "also when typed in small letters")
    H.SetTo("Stranger Sam")
    check(r == 1 and g == 1 and b == 1, "To: someone else stays white")
    H.SetTo("Bank Wolf"); H.SetTo("")
    check(r == 1, "and an empty box goes back to white")
    RAID_CLASS_COLORS = nil
    H.SetTo("Bank Wolf")
    check(r == 1, "no class colors to be had: white, no error")
    RAID_CLASS_COLORS = had
    H.SetTo("")
end
-- Gold.
H.SetTo("Bank Wolf")
local ok, why = ns.SendNow({ to = "Bank Wolf", subject = "Money", money = 10 ^ 9 })
check(not ok and why:find("Not enough money"), "never more gold than there is")
check(sendMoney == 0, "and none is put on")
ok = ns.SendNow({ to = "Bank Wolf", subject = "Money", money = 5000 })
check(ok and sendMoney == 5000 and sendCod == 0, "gold goes on the mail")
Fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL")
NOW = NOW + 60
ns.CheckWait()
check(ns.Sending(), "the game's question can take its time")
Fire("SECURE_TRANSFER_CANCEL")
NOW = NOW + 5
ns.CheckWait()
check(not ns.Sending(), "said no: free to send again")
sendMoney = 0

-- Quick send.
Fill()
H.ShowTab("quick")
check(Said("Send 15 stacks in 2 mails"), "ore, herbs, leather and cloth, twelve to a mail")
check(ns.QuickTarget().fullName == "Bank Wolf", "to the bank alt")
C_QuestLog = { GetNumQuestLogEntries = function() return 1 end, GetInfo = function() return { questID = 1 } end,
    GetQuestObjectives = function() return { { type = "item", text = "0/5 Copper Ore", numRequired = 5 } } end }
JunkMate_OwnUse = function() return nil end
H.RefreshQuick()
check(Said("Send 14 stacks") and Said("a quest asks for 5"), "what a quest wants is kept")
do
    CLASS[80], NAMES[80] = { 2, 7 }, "Sword"
    bag[18] = { itemID = 80, stackCount = 1, quality = 2, hyperlink = "|h[Sword]|h" }
    local on = ns.KindsOn()
    on.disenchant = true
    local with = #ns.Materials()
    SecondOpinion_PlanMatch = function(link) return link:find("Sword", 1, true) and { "Meets your plan" } or nil end
    H.RefreshQuick()
    check(#ns.Materials() == with - 1 and Said("your plan wants it worn"), "gear your plan wants worn is kept")
    SecondOpinion_PlanMatch, bag[18], on.disenchant = nil, nil, false
    H.RefreshQuick()
end
Click(Quick("Linen Cloth"))
check(Said("Send 13 stacks"), "a press leaves one out")
Click(Quick("Linen Cloth"))
sends = Count("SendMail")
Click(ByLabel("Send 14 stacks"))
check(Count("SendMail") == sends + 1 and #ns.OnMail() == 12, "the first twelve go")
Went()
RunAfters()
check(Count("SendMail") == sends + 2 and #ns.OnMail() == 2, "then the rest by itself")
Went()
RunAfters()
check(not ns.Running() and Said("Sent 14 stacks in 2 mails to Bank Wolf"), "and it says so")
Fill()
AltGlanceDB.plan = { to = "Player-1-0005", items = { { name = "Bar", profession = "Mining", count = 2, reagents = { { id = 2770, n = 2 } } } } }
JunkMate_MailForAlts = function() return { { fullName = "Crafter Wolf", profession = "Tailoring", items = { { bag = 0, slot = 1, itemID = 2589 } } },
    { fullName = "Other Realm", profession = "Tailoring", items = { { bag = 0, slot = 1, itemID = 2589 } } } } end
H.ShowTab("quick")
check(Said("What goes to Crafter Wolf") and Said("Send 1 stack"), "a crafting plan's materials come first")
check(#ns.Offers() == 2, "JunkMate's offers for your own here, never another realm's")
-- 1.6.0: gear AuctionMate says was bought for one of them.
do
    local crafter
    for _, entry in ipairs(ns.Characters()) do if entry.fullName == "Crafter Wolf" then crafter = entry.key end end
    CLASS[81], NAMES[81] = { 2, 7 }, "Axe"
    bag[18] = { itemID = 81, stackCount = 1, quality = 2, hyperlink = "|h[Axe of the Bear]|h" }
    bag[19] = { itemID = 81, stackCount = 1, quality = 2, hyperlink = "|h[Axe of the Owl]|h" }
    local gifts = { { to = crafter, id = 81, name = "Axe of the Owl" }, { to = "Player-9-0001", id = 81, name = "Axe of the Bear" } }
    AuctionMate_ForMail = function() return gifts end
    H.ShowTab("send"); H.ShowTab("quick")
    local offer = ns.Offers()[1]
    check(offer.key == "gift " .. crafter and #offer.items == 1 and offer.items[1].slot == 19, "gifts: the very one bought, for the one it was bought for, before a crafting plan")
    check(Said("What goes to Crafter Wolf") and Said("Axe of the Owl") and Said("gear you bought"), "gifts: ready on Quick send")
    bag[19].isBound = true
    check(ns.Offers()[1].key ~= "gift " .. crafter, "gifts: not once it's bound")
    AuctionMate_ForMail = function() error("broken") end
    check(ns.Offers()[1].key == "plan", "gifts: trouble in AuctionMate changes nothing here")
    AuctionMate_ForMail, bag[18], bag[19] = nil, nil, nil
    H.ShowTab("send"); H.ShowTab("quick")
end
-- 1.6.1: what you keep, and what another character needs.
do
    local plan, needs = AltGlanceDB.plan, JunkMate_MailForAlts
    AltGlanceDB.plan = nil
    H.ShowTab("send"); H.ShowTab("quick")
    check(Said("What goes to Crafter Wolf") and Said("Linen Cloth") and Said("Send 1 stack"), "opens on what one of your characters needs")
    check(Said("Crafter") and Said("Tailoring"), "with a name short enough to leave room for the profession")
    local view = H.View("quick")
    check(view.back() == true and Said("What goes") and not Said("What goes to"), "B: by kind")
    local bank = ns.BankAlt()
    local all = #ns.Materials()
    check(Said(("Send %d stacks"):format(all)), "your bank alt is sent everything")
    ns.SetBankAlt(nil)
    ns.SetQuickTarget(bank.key)
    H.RefreshQuick()
    check(Said(("Send %d stacks"):format(all - 1)) and Said("for Crafter"), "anyone else isn't sent what another one needs, and it says for whom")
    Click(Quick("Linen Cloth"))
    check(Said(("Send %d stacks"):format(all)), "a press sends it anyway")
    Click(Quick("Linen Cloth"))
    check(Said(("Send %d stacks"):format(all - 1)), "and another leaves it out again")
    JunkMate_IsKept = function(id) return id == 2589 end
    H.RefreshQuick()
    check(Said("you keep it") and #ns.Materials() < all, "what you keep in JunkMate stays, and says why")
    for _, item in ipairs((ns.Materials())) do check(item.id ~= 2589, "no kept thing is among them") end
    check(#ns.Offers() == 0, "nor offered to the one who needs it")
    H.ShowTab("send"); H.ShowTab("quick")
    check(Said("What goes") and not Said("What goes to"), "nobody needs anything: by kind")
    JunkMate_IsKept = function() error("different") end
    check(not ns.Kept(2589), "JunkMate misbehaving is no trouble")
    JunkMate_IsKept = nil
    -- The one shown is sent: the next one comes up.
    JunkMate_MailForAlts = function() return { { fullName = "Crafter Wolf", profession = "Tailoring", items = { { bag = 0, slot = 1, itemID = 2589 } } },
        { fullName = "Bank Wolf", profession = "Mining", items = { { bag = 0, slot = 2, itemID = bag[2].itemID } } } } end
    H.ShowTab("send"); H.ShowTab("quick")
    check(Said("What goes to Crafter Wolf"), "two of them: the first")
    local gone = bag[1]; bag[1] = nil
    H.RefreshQuick()
    check(Said("What goes to Bank Wolf"), "once it's sent, the next")
    -- The last one is sent: a press too many sends nothing.
    JunkMate_MailForAlts = nil
    H.RefreshQuick()
    local mails = Count("SendMail")
    check(Said("All sent. Press a line to send it too.") and not Said("What goes to"), "after the last one, the rest waits")
    H.PressQuick()
    check(Count("SendMail") == mails and not ns.Running(), "and another press sends nothing")
    H.RefreshQuick()
    check(Said("All sent."), "also once the bags are looked at again")
    local line = Quick(NAMES[bag[2].itemID])
    Click(line)
    check(Said("Send 1 stack"), "a line you press can go")
    H.ShowTab("send"); H.ShowTab("quick")
    check(not Said("All sent.") and Said("Press a line to leave it out this time."), "opened again: as usual")
    bag[1] = gone
    AltGlanceDB.plan, JunkMate_MailForAlts = plan, needs
    ns.SetBankAlt(bank.key)
    H.ShowTab("send"); H.ShowTab("quick")
end
Click(ByLabel("Send 1 stack"))
Fire("MAIL_FAILED")
check(not ns.Running() and #ns.OnMail() == 0 and Said("refused"), "a refused mail ends it with an empty mail")
Click(Button("Make bank alt"))
check(ns.BankAlt().fullName == "Crafter Wolf", "make bank alt")

-- Your characters.
H.ShowTab("alts")
check(Row("Mail you sent") and Row("Bank Wolf"), "your characters and what you sent")
Click(Row("Bank Wolf"))
check(Said("Copper Ore"), "what AltGlance knows waits for them shows")
Click(Button("Write to them"))
check(H.Current() == "send", "write to them opens Send")
H.StepTab(1)
check(H.Current() == "quick", "RB goes to the next tab")

H.UseGame(true)
check(not MailMateHouse:IsShown() and Button("MailMate's window"), "the game's window is one press away")
H.UseGame(false)
check(MailMateHouse:IsShown(), "and so is the way back")
check(H.GoTarget() and H.GoTarget().glyph, "a green button carries the controller's Y")
check(H.glyphFrom ~= nil, "and the Y is drawn one way or the other: " .. tostring(H.glyphFrom))
-- Y while the game's controller menus hold it: bound back to the green button.
do
    local bound = {}
    SetOverrideBindingClick = function(owner, _, key, name) bound[owner] = bound[owner] or {}; bound[owner][key] = name end
    ClearOverrideBindings = function(owner) bound[owner] = nil end
    GetBindingAction = function() return "CLICK SomeoneElse:LeftButton" end
    for _, f in ipairs(Frames()) do
        local s = f.__scripts
        if s.OnUpdate and s.OnEvent and s.OnHide and f ~= MailMateHouse then s.OnUpdate(f, 1) end
    end
    local y
    for _, keys in pairs(bound) do y = y or keys.PAD4 end
    check(y == "MailMateHouseGo" and _G.MailMateHouseGo, "when the game takes Y, it is bound back to the green button")
    check(rawget(MailMateHouse, "FocusGamepad") and rawget(MailMateHouse, "UnfocusGamepad") == nil, "and nothing of the game's own controller tables is touched")
    SetOverrideBindingClick, ClearOverrideBindings, GetBindingAction = nil, nil, nil
end
Click(Button("X"))
check(Last("CloseMail"), "X leaves the mailbox")
Fire("MAIL_CLOSED")
check(not MailMateHouse:IsShown(), "and the window goes")
check(MailMateDB.chars["Player-1-0001"].mail.seen == clock, "this character's mailbox is noted")

check(MailMateDB.debugLog == nil, "no test notes are kept")
local noted = ns.ErrorText()
check(noted:find(": 0 errors", 1, true), "nothing went wrong on the way: " .. noted)

-- Closed in a fight, the game still holds the window (it allows no changes to
-- the controller then): let go once the fight is over, and the game's yellow
-- pointer left up with nothing open is put away.
do
    local H = ns.H
    local window = H.Frame()
    if window then window:Hide() end
    local let, put = nil, false
    GamepadMode = { FrameControlsManager = { shownFrames = { window }, GetShownFrameCount = function() return 0 end,
        FrameHidden = function(_, f) let = f end } }
    SmartNavigation = { IsShown = function() return true end, GetAlpha = function() return 1 end, HideCursor = function() put = true end }
    Fire("PLAYER_REGEN_ENABLED")
    check(window == nil or let == window, "closed in a fight: the game is told once the fight is over")
    check(put, "the game's pointer left up with nothing open is put away")
    GamepadMode.FrameControlsManager.GetShownFrameCount = function() return 1 end
    put = false
    check(not H.PointerLeftOver() and not put, "while a game window is open the pointer is left alone")
    GamepadMode, SmartNavigation = nil, nil
end

-- 1.1.0: one on/off switch, the same from the options and the slash
-- commands, applied at once while the mailbox is open.
do
    local old = { enabled = true, house = false }
    ns.MigrateSettings(old)
    check(old.enabled == false and old.house == nil, "an old 'own window' switch left off keeps MailMate off")
    old = { enabled = true, house = true }
    ns.MigrateSettings(old)
    check(old.enabled == true and old.house == nil, "and an old pair left on stays on")
    old = { enabled = false }
    ns.MigrateSettings(old)
    check(old.enabled == false, "off stays off")

    ns.db.enabled = true
    Fire("MAIL_CLOSED")
    Fire("MAIL_SHOW")
    RunAfters()
    check(MailMateHouse:IsShown(), "on: MailMate's window at the mailbox")
    local switch = ns.OptionRows()[1]
    switch.__scripts.OnClick(switch)
    check(ns.db.enabled == false and not MailMateHouse:IsShown(), "unticking the option shows the game's window at once")
    switch.__scripts.OnClick(switch)
    check(ns.db.enabled == true and MailMateHouse:IsShown(), "ticking it brings MailMate's back at once")
    SlashCmdList.MAILMATE("off")
    check(ns.db.enabled == false and not MailMateHouse:IsShown(), "/mailmate off: the same switch")
    SlashCmdList.MAILMATE("window")
    check(ns.db.enabled == true and MailMateHouse:IsShown(), "/mailmate window flips the same switch")
    SlashCmdList.MAILMATE("on")
    check(ns.db.enabled == true and MailMateHouse:IsShown(), "/mailmate on leaves it on")
    Fire("MAIL_CLOSED")

    local from = #PRINTED + 1
    SlashCmdList.MAILMATE("help")
    local errorsLines = 0
    for i = from, #PRINTED do if tostring(PRINTED[i]):find("/mailmate errors", 1, true) then errorsLines = errorsLines + 1 end end
    check(errorsLines == 1, "the help lists /mailmate errors once: " .. errorsLines)

    -- Another mail addon: said once a session at the mailbox.
    local realLoaded = C_AddOns.IsAddOnLoaded
    C_AddOns.IsAddOnLoaded = function(name) return name == "Postal" end
    from = #PRINTED + 1
    Fire("MAIL_SHOW")
    Fire("MAIL_CLOSED")
    Fire("MAIL_SHOW")
    Fire("MAIL_CLOSED")
    local told = 0
    for i = from, #PRINTED do if tostring(PRINTED[i]):find("Postal is installed", 1, true) then told = told + 1 end end
    check(told == 1, "with Postal installed, it says once why its window doesn't open: " .. told)
    C_AddOns.IsAddOnLoaded = realLoaded
end

-- The bank alt option row does what it looks like it does (1.2.0).
do
    local row = ns.OptionRows()[2]
    check(ns.BankAlt().fullName == "Crafter Wolf", "the bank alt before")
    row.__scripts.OnClick(row)
    check(ns.BankAlt() == nil, "a click after the last of your characters: none")
    row.__scripts.OnClick(row)
    check(ns.BankAlt().fullName == "Bank Wolf", "then the first again")
    row.__scripts.OnClick(row)
    check(ns.BankAlt().fullName == "Crafter Wolf", "then the next by name")
    check(Said("Bank alt here: Crafter Wolf (press to change)"), "and the row says who, and that it can be pressed")
end

-- Take all looks at the mailbox once per step, not three times (1.2.0).
do
    local realHeader, reads, steps = GetInboxHeaderInfo, 0, 0
    MAIL = {}
    for i = 1, 20 do MAIL[i] = { from = "Z" .. i, subject = "gold " .. i, money = 10 } end
    local before = money
    Fire("MAIL_SHOW")
    RunAfters()
    GetInboxHeaderInfo = function(i) reads = reads + 1; return realHeader(i) end
    ns.TakeAll()
    local most = 0
    for _ = 1, 200 do
        if not ns.Taking() then break end
        local was = reads
        NOW = NOW + 0.2
        for _, f in ipairs(Frames()) do
            if f.__scripts.OnUpdate and rawget(f, "wait") then f.__scripts.OnUpdate(f, 1) end
        end
        steps = steps + 1
        most = math.max(most, reads - was)
    end
    GetInboxHeaderInfo = realHeader
    check(not ns.Taking() and #MAIL == 0 and money == before + 200, "all twenty gold mails are taken")
    -- Every mail read once, plus the one picked read in full (once more).
    check(most <= 21 + 1, "each step reads the 20 mails about once, not three times: " .. most)
    Fire("MAIL_CLOSED")
end

-- ns.Print takes anything (a number, nil), in the suite's chat colour.
do
    local ok = pcall(ns.Print, nil)
    check(ok and PRINTED[#PRINTED] == "|cffd9a066MailMate|r: nil", "ns.Print(nil) prints instead of erroring")
    ok = pcall(ns.Print, 5)
    check(ok and PRINTED[#PRINTED] == "|cffd9a066MailMate|r: 5", "ns.Print(5) prints the number")
end

-- 1.2.2: a crafting plan sends what's short, with as little extra as whole
-- stacks allow (50 boar meat went for a plan needing 1).
do
    local function Stacks(...) local list = {}; for slot, count in ipairs({ ... }) do list[slot] = { bag = 0, slot = slot, count = count } end return list end
    local function Counts(list) local out = {}; for i, item in ipairs(list) do out[i] = item.count end return table.concat(out, ",") end
    check(Counts(ns.StacksFor(Stacks(18, 19, 13), 1)) == "13", "one needed: the smallest stack, not all three")
    check(Counts(ns.StacksFor(Stacks(20, 3, 5, 1), 8)) == "5,3", "exactly 8 from 5 and 3")
    check(Counts(ns.StacksFor(Stacks(20, 15), 22)) == "20,15", "more than one stack when it takes more")
    check(Counts(ns.StacksFor(Stacks(2), 9)) == "2", "fewer than needed: all there is")
    check(Counts(ns.StacksFor(Stacks(5, 5), 0)) == "", "nothing short: nothing goes")
    -- The character being played isn't someone to send to.
    local me, side = ns.MyFullName(), ns.Side()
    local saved = ns.db.recent
    ns.db.recent = { [side] = { me, "Old Friend" } }
    local names = {}
    for _, entry in ipairs(ns.People()) do if entry.name then names[entry.name] = true end end
    check(not names[me] and names["Old Friend"], "Choose who leaves out the character being played: " .. tostring(me))
    ns.db.recent = saved
    -- A row's tooltip follows what the row holds.
    local tips, hides, parent = {}, 0, CreateFrame("Frame", nil, UIParent)
    local realHide = GameTooltip.Hide
    GameTooltip.Hide = function() hides = hides + 1 end
    local list = ns.H.List(parent, { fill = function() end, tip = function(item) tips[#tips + 1] = item.name end })
    list:SetItems({ { name = "Tigerseye" }, { name = "Dry Pork Ribs" } })
    local row = list.rows[1]
    row.__scripts.OnEnter(row)
    list:SetItems({ { name = "Dry Pork Ribs" } }, nil, true)
    check(tips[#tips] == "Dry Pork Ribs", "the stack was sent: the tooltip shows what's in the row now")
    list:SetItems({ { head = "Nothing" } }, nil, true)
    check(hides > 0 and list.tipRow == nil, "and goes when the row holds nothing")
    GameTooltip.Hide = realHide
end

-- Deleted characters: removed in another addon, or with Remove.
do
    local me = PLAYER_GUID
    local server = me:match("^Player%-(%d+)%-")
    local old, twin = "Player-" .. server .. "-0AAA", "Player-" .. server .. "-0BBB"
    local faction = ns.MyFaction()
    local function Listed(name) for _, e in ipairs(ns.Characters()) do if e.fullName == name then return e end end end
    ns.db.chars[old] = { fullName = "Gone Wolf", faction = faction, classFile = "WARRIOR", mail = { seen = 100, items = {} } }
    check(Listed("Gone Wolf"), "a character you have is listed")
    local savedForgotten = AltGlanceDB.forgotten
    AltGlanceDB.forgotten = { [old] = 200 }
    check(not Listed("Gone Wolf"), "removed in AltGlance: gone here too")
    ns.db.chars[old].seen = 300
    check(Listed("Gone Wolf"), "played again since: back")
    ns.db.chars[old].seen = nil
    AltGlanceDB.forgotten = savedForgotten
    JunkMateDB = { forgotten = { [old] = 200 } }
    check(not Listed("Gone Wolf"), "removed in JunkMate: gone here too")
    JunkMateDB = nil

    local side, saved = ns.Side(), ns.db.recent
    ns.db.recent = { [side] = { "Gone Wolf", "Old Friend" } }
    local function Offered(name) for _, e in ipairs(ns.People()) do if e.name == name then return true end end end
    check(Offered("Gone Wolf"), "offered while you have them")
    H.Open() H.ShowTab("alts")
    Click(Row("Gone Wolf"))
    Click(Button("Remove"))
    check(Listed("Gone Wolf") and Button("Sure? Remove"), "one press on Remove only asks")
    Click(Button("Sure? Remove"))
    check(not Listed("Gone Wolf"), "the second takes them off")
    check(not Offered("Gone Wolf") and Offered("Old Friend"), "and out of Choose who, sent to before included")
    check(ns.CharacterNamed("Gone Wolf") == nil, "and Quick send")
    ns.db.chars[twin] = { fullName = "Gone Wolf", faction = faction, classFile = "MAGE", seen = clock }
    check(Offered("Gone Wolf"), "a new character with the same name is offered")
    ns.db.chars[old], ns.db.chars[twin], ns.db.recent, ns.db.forgotten = nil, nil, saved, nil
end

-- Deleted characters go by themselves: the game's own names for the account.
do
    local server, faction = PLAYER_GUID:match("^Player%-(%d+)%-"), ns.MyFaction()
    local savedChars, savedGlance, savedRecent = ns.db.chars, AltGlanceDB, ns.db.recent
    local kept, gone = "Player-" .. server .. "-0CCC", "Player-" .. server .. "-0DDD"
    ns.db.chars = { [PLAYER_GUID] = savedChars[PLAYER_GUID], [kept] = { fullName = "Kept Wolf", faction = faction, seen = 100 } }
    AltGlanceDB = { chars = { [gone] = { fullName = "Gone Wolf", faction = faction, seen = 100 } } }
    ns.db.recent = { [ns.Side()] = { "Gone Wolf" } }
    local function Offered(name) for _, e in ipairs(ns.People()) do if e.name == name then return true end end return false end
    local function Twice() ns.CheckAccount(); NOW = NOW + 10; return ns.CheckAccount() end
    check(not Twice() and Offered("Gone Wolf"), "a client that can't say who is on the account: nobody goes")
    Enum.AutoCompleteEntryFlag = { AccountCharacter = 128 }
    local account = {}
    C_AutoComplete = {
        IsRecognizedName = function(name, include) return include == 128 and account[name] == true end,
        GetAutoCompleteResults = function() return {} end,
    }
    check(not Twice() and Offered("Gone Wolf") and Offered("Kept Wolf"), "the game knows none of them: not believed")
    account["Kept Wolf"] = true
    check(Twice() == true and not Offered("Gone Wolf") and Offered("Kept Wolf"), "a deleted character leaves Choose who by itself, sent to before included")
    check(#ns.Characters() == 1, "and the other lists")
    account["Gone Wolf"] = true
    check(ns.CheckAccount() == true and Offered("Gone Wolf"), "known to the game again: back")
    ns.db.chars["Player-" .. server .. "-0EEE"] = { fullName = "Kept Wolf", faction = faction, seen = 900 }
    check(#ns.Characters() == 2 and ns.CharacterNamed("Kept Wolf").key:find("0EEE", 1, true), "made again under the same name: listed once, the new one")
    C_AutoComplete, Enum.AutoCompleteEntryFlag = nil, nil
    ns.db.chars, AltGlanceDB, ns.db.recent, ns.db.absent = savedChars, savedGlance, savedRecent, nil
end

-- Tips for a new player: one at a time, over the strip, each once.
do
    local hints, frame = ns.PadHints, H.Frame()
    local tips, kept, pad = frame.padTips, ns.db.firstTips, hints.PadUI
    check(type(kept) == "table" and kept.on == true, "tips: they start by themselves for someone new")
    local shown, realSize, height, tab = frame.IsVisible, frame.SetSize, nil, H.tab
    local current, bare = hints.Current, nil
    frame.IsVisible = function() return true end
    frame.SetSize = function(_, _, h) height = h end
    hints.PadUI = function() return false end
    ns.db.firstTips = { on = false, seen = {} }
    H.Layout(); bare = height
    check(not tips.band.__shown and H.stripHeight == 0, "tips: nobody who had the addon before sees one unasked")

    -- Every page has some, short enough, and what they point at is real.
    for _, key in ipairs({ "inbox", "send", "quick", "alts" }) do
        local list = H.tipPages[key]
        check(type(list) == "table" and #list > 0 and #list <= 3, "tips: the " .. key .. " page has a few")
        local seen = {}
        for _, tip in ipairs(list or {}) do
            check(not seen[tip.id] and tip.id:find(key, 1, true) == 1, "tips: " .. tip.id .. " has a name of its own")
            seen[tip.id] = true
            check(#tip.text <= 130 and (not tip.text:find("{", 1, true) or tip.mouse or tip.padOnly) and not (tip.mouse or ""):find("{", 1, true),
                "tips: " .. tip.id .. " is short, and says it without a controller too")
            local ok, at = pcall(tip.at)
            check(ok and type(at) == "table" and at.SetPoint ~= nil, "tips: " .. tip.id .. " points at something")
            check(not tip.when or pcall(tip.when), "tips: " .. tip.id .. " can say if it's time")
        end
    end

    -- One at a time, on the page that is open.
    local page = "send"
    H.tab = page
    local list, whens = H.tipPages[page], {}
    for index, tip in ipairs(list) do whens[index] = tip.when; tip.when = nil end
    local count = 0
    for _, tip in ipairs(list) do if not tip.padOnly then count = count + 1 end end
    H.tipsButton.__scripts.OnClick(H.tipsButton)
    check(tips.now == list[1] and tips.band.__shown and height > bare, "tips: the Tips button brings the page's, and the window grows for it")
    check(tips.band.text.__text:find("Tip 1 of " .. count, 1, true) and not tips.band.text.__text:find("{", 1, true), "tips: it says which of how many")
    local steps = 0
    while tips.now and steps < 9 do
        local was = tips.now
        tips.band.got.__scripts.OnClick(tips.band.got)
        steps = steps + 1
        check(tips.now ~= was and ns.db.firstTips.seen[was.id], "tips: Got it, and it doesn't come back")
    end
    check(steps == count and not tips.band.__shown and not tips.mark.__shown and height == bare, "tips: after the last the window is as it was")

    -- With a controller X is Got it, unless the cursor is elsewhere.
    hints.PadUI = function() return true end
    hints.Current = function() return frame, true end
    ns.db.firstTips = { on = true, seen = {} }
    H.Layout()
    check(tips.now == list[1] and hints.DetailsWord(frame) == "Got it", "tips: with a controller X says Got it")
    hints.Details()
    check(ns.db.firstTips.seen[list[1].id] and tips.now ~= list[1], "tips: and X does it")
    ns.db.firstTips = { on = true, seen = {} }
    H.Layout()
    hints.Current = function() return UIParent, false end
    check(hints.DetailsWord(frame) ~= "Got it", "tips: X is left alone with the cursor in another window")
    hints.Current = function() return frame, true end
    -- Not in a fight.
    local fight = InCombatLockdown
    InCombatLockdown = function() return true end
    local was, before = tips.now, height
    ns.db.firstTips.seen[list[1].id] = true
    hints.TickTip(frame)
    check(tips.now == was and height == before and hints.DetailsWord(frame) ~= "Got it", "tips: nothing changes in a fight")
    InCombatLockdown = fight
    ns.db.firstTips.seen = {}
    H.Layout()
    -- The button again, with one up: no more of them.
    H.tipsButton.__scripts.OnClick(H.tipsButton)
    check(ns.db.firstTips.on == false and not tips.now and not tips.band.__shown, "tips: the button stops them")
    -- What it's about isn't on screen yet: it waits.
    ns.db.firstTips = { on = true, seen = {} }
    local ready = false
    list[1].when = function() return ready end
    H.Layout()
    check(not tips.now, "tips: one waits until what it's about is there")
    ready = true
    hints.TickTip(frame)
    check(tips.now == list[1], "tips: and then it comes")

    for index, tip in ipairs(list) do tip.when = whens[index] end
    ns.db.firstTips, tips.again = { on = false, seen = {} }, nil
    hints.PadUI, hints.Current, frame.IsVisible, frame.SetSize, H.tab = pad, current, shown, realSize, tab
    H.Layout()
end

-- The strip along the bottom of the real window: the controller in use and
-- no room beside it. The window grows, the pages keep their height.
do
    local hints, frame = ns.PadHints, H.Frame()
    local pad, realHeight, heights, bottoms = hints.PadUI, frame.SetSize, {}, {}
    local width, shown = UIParent.GetWidth, frame.IsVisible
    UIParent.GetWidth = function() return 1000 end
    hints.PadUI = function() return true end
    frame.IsVisible = function() return true end
    frame.GetRect = function() return 40, 0, 900, 600 end
    frame.SetSize = function(_, _, h) heights[#heights + 1] = h end
    H.Layout()
    check(#heights == 2 and heights[2] > heights[1] and H.stripHeight == heights[2] - heights[1], "strip: the window grows by just the strip")
    check(frame.padStrip.on and frame.padStrip.__shown, "strip: and it shows")
    local row = CreateFrame("Button", nil, frame)
    row.GetParent = function() return frame end
    row.IsVisible = function() return true end
    local owners, realOwner = 0, GameTooltip.SetOwner
    GameTooltip.SetOwner = function() owners = owners + 1 end
    H.Tip(row, function(tip) tip:SetText("Name"); tip:AddLine("What it does.") end)
    check(owners == 0 and (frame.padStrip.columns[1].__text or ""):find("What it does.", 1, true), "strip: a tooltip of this window is written there, not opened")
    hints.PadUI, heights = function() return false end, {}
    H.Layout()
    check(#heights == 1 and H.stripHeight == 0 and not frame.padStrip.__shown, "strip: without the controller the window is as it was")
    hints.PadUI, UIParent.GetWidth, frame.IsVisible, frame.SetSize, frame.GetRect, GameTooltip.SetOwner = pad, width, shown, realHeight, nil, realOwner
end

-- What is known of a character, for the strip and the tooltips.
do
    local savedGlance, savedChars, lines = AltGlanceDB, ns.db.chars, {}
    local tip = { SetText = function(_, t) lines = { t } end, AddLine = function(_, t) lines[#lines + 1] = t end }
    ns.db.chars = { k = { fullName = "Test Wolf", level = 9 } }
    AltGlanceDB = { chars = { k = { class = "Mage", classFile = "MAGE", level = 22, xp = 50, xpMax = 200, money = 12345, zone = "Stormwind City",
        seen = time() - 7200, bagFree = 8, bagTotal = 40, professions = { { name = "Tailoring", level = 122, max = 150 }, { name = "Fishing", level = 4 } } } } }
    ns.AboutCharacter(tip, "k", "Test Wolf")
    local all = table.concat(lines, "/")
    check(lines[1] == "Test Wolf" and all:find("Level 22 Mage, 25% of the way to 23", 1, true) and all:find("Last in Stormwind City, 2 h ago", 1, true)
        and all:find("Bags: 8 of 40 free", 1, true) and all:find("Tailoring 122 / 150", 1, true) and all:find("Fishing 4", 1, true) and all:find("Has ", 1, true),
        "about a character: level, gold, where, bags and professions")
    AltGlanceDB = nil
    ns.AboutCharacter(tip, "k", "Test Wolf")
    check(lines[2] == "Level 9" and lines[3]:find("AltGlance", 1, true), "about a character: without AltGlance, what is known, and where the rest comes from")
    AltGlanceDB, ns.db.chars = savedGlance, savedChars
end

do
    -- The Your characters tab: the cursor on a character, and on Write to them.
    local real, about = H.Tip, {}
    H.Tip = function(_, fill) fill({ SetText = function(_, text) about[#about + 1] = text end, AddLine = function() end }) end
    H.ShowTab("alts")
    local list
    for _, row in ipairs(H.View("alts").target() and { H.View("alts").target() } or {}) do row.__scripts.OnEnter(row); list = row end
    check(list and about[1] == "Mail you sent", "your characters: every row says something, the first one too")
    H.Tip = real
end

-- An empty inbox: the controller's cursor starts on Quick send, not on X.
do
    MAIL = {}
    ns.H.Open("inbox")
    ns.H.RefreshInbox()
    check(ns.H.InboxTarget() == ns.H.TabButton("quick") and ns.H.InboxTarget() ~= ns.H.closeButton, "cursor: no mail, it starts on Quick send, not on X")
    -- A letter with nothing in it, a moment later: onto it.
    ns.H.ShowTab("inbox")
    local refresh, to = ns.H.PadRefresh, nil
    ns.H.PadRefresh = function(target) to = target end
    MAIL = { { from = "Friend", subject = "Hello", text = "Hi" } }
    ns.H.InboxDirty(); ns.H.View("inbox").tick()
    check(to and to == ns.H.InboxTarget() and to ~= ns.H.TabButton("quick"), "cursor: a letter arrives, it goes to it")
    ns.H.PadRefresh = refresh
end

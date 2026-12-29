local _, ns = ...

-- The Quick send tab: materials to one of your characters in one press.
-- Left: what to send, as kinds to turn on and off, or an offer (a crafting
-- plan's materials, what another character's profession needs). Right: just
-- what will go, and what is kept and why.

local H = ns.H
H.AddView("quick", nil)
local view = H.View("quick")

local left, right, toText, prev, nextButton, bankButton, head, note, sendButton
local offerKey               -- the offer chosen, or nil: materials by kind
local skip = {}              -- "bag:slot:id" -> left out this time (true), or sent anyway (false)
local allSent = false        -- the last of your characters' lists has just gone: the rest waits to be picked
local dirty = false
local shown                  -- what Send would do now: { to, subject, items }

local function Mark(item) return item.bag .. ":" .. item.slot .. ":" .. item.id end

-- "Anna" for Anna Wolf, unless another of your characters is an Anna too.
local function Short(entry)
    local first = entry.fullName:match("^%S+") or entry.fullName
    for _, other in ipairs(ns.Characters()) do
        if other.key ~= entry.key and other.fullName:match("^%S+") == first then return entry.fullName end
    end
    return first
end

-- What another character needs, while sending by kind: Mark -> their name.
-- Your bank alt is sent everything.
local function ForOthers(offers, target)
    local others, bank = {}, ns.BankAlt()
    if not target or (bank and bank.key == target.key) then return others end
    for _, offer in ipairs(offers) do
        for _, item in ipairs(offer.to.key ~= target.key and offer.items or {}) do others[Mark(item)] = Short(offer.to) end
    end
    for _, offer in ipairs(offers) do   -- the chosen one needs it too
        for _, item in ipairs(offer.to.key == target.key and offer.items or {}) do others[Mark(item)] = nil end
    end
    return others
end

local function Work()
    local materials, kept, counts, unread = ns.Materials()
    local offers = ns.Offers()
    local offer
    for _, each in ipairs(offers) do if each.key == offerKey then offer = each end end
    -- The one shown is sent: on to the next.
    if offerKey and not offer then
        offer = offers[1]
        allSent = offer == nil
    end
    offerKey = offer and offer.key or nil
    local target
    if offer then target = offer.to else target = ns.QuickTarget() end
    local items, all = {}, offer and offer.items or materials
    local others = offer and {} or ForOthers(offers, target)
    local bank = ns.BankAlt()
    local waits = allSent and not offer and not (target and bank and bank.key == target.key)
    local out = {}
    for _, item in ipairs(all) do
        local mark = Mark(item)
        if skip[mark] == nil then out[mark] = waits or others[mark] ~= nil else out[mark] = skip[mark] end
        if not out[mark] then items[#items + 1] = item end
    end
    return { to = target, subject = offer and offer.subject or "Materials", items = items, all = all, kept = offer and {} or kept,
        out = out, waits = waits, others = others, counts = counts, unread = offer and {} or unread, offers = offers, offer = offer }
end

function H.RefreshQuick()
    if not left then return end
    dirty = false
    -- While it sends, the lists stay as they were: what's on a mail is no
    -- longer in the bags to list.
    local run = ns.Running()
    if run and shown then
        sendButton:SetLabel(("Sending %d of %d. Stop"):format(run.stacks, #run.items))
        sendButton:Allow(true)
        return
    end
    local work = Work()
    shown = work
    local on, anyOn = ns.KindsOn(), false
    local rows = {}
    if #work.offers > 0 then
        rows[#rows + 1] = { head = "For your characters" }
        for _, offer in ipairs(work.offers) do
            rows[#rows + 1] = { offer = offer, name = offer.label == offer.to.fullName and Short(offer.to) or offer.label,
                note = offer.note, count = #offer.items }
        end
    end
    rows[#rows + 1] = { head = "Materials, by kind" }
    for _, kind in ipairs(ns.KINDS) do
        if on[kind.key] then anyOn = true end
        rows[#rows + 1] = { kind = kind, name = kind.label, on = on[kind.key], count = work.counts[kind.key] or 0 }
    end
    left:SetItems(rows, "", true)

    local to, many = work.to, #ns.Characters()
    toText:SetText(to and to.fullName or "Nobody to send to yet")
    local color = to and to.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[to.classFile]
    if color then toText:SetTextColor(color.r, color.g, color.b)
    elseif to then toText:SetTextColor(1, 1, 1)
    else toText:SetTextColor(0.6, 0.6, 0.6) end
    prev:Allow(many > 1 and not work.offer)
    nextButton:Allow(many > 1 and not work.offer)
    local bank = ns.BankAlt()
    local isBank = to and bank and bank.key == to.key
    bankButton:SetLabel(isBank and "Your bank alt" or "Make bank alt")
    bankButton.label:SetTextColor(isBank and 0.4 or 1, 0.95, isBank and 0.4 or 1)
    bankButton:Allow(to ~= nil)

    local preview = {}
    for _, item in ipairs(work.all) do preview[#preview + 1] = { item = item, name = item.name, skipped = work.out[Mark(item)], other = work.others[Mark(item)] } end
    if #work.kept > 0 then
        preview[#preview + 1] = { head = "Kept in your bags" }
        for _, each in ipairs(work.kept) do preview[#preview + 1] = { item = each.item, name = each.item.name, kept = each.why } end
    end
    right:SetItems(preview, not to and ns.NobodyReason() or (anyOn and "None of those kinds are in your bags." or "Turn on a kind of material on the left."), true)
    head:SetText(work.offer and ("What goes to %s"):format(work.offer.to.fullName) or "What goes")
    note:SetText(#work.unread > 0 and "A quest goal couldn't be read, so nothing is kept for it." or (#work.all > 0 and (work.waits and "All sent. Press a line to send it too." or "Press a line to leave it out this time.") or ""))

    local count = #work.items
    local batches = math.ceil(count / ns.SEND_SLOTS)
    sendButton:SetLabel(count > 0 and ("Send %s%s"):format(ns.Plural(count, "stack"), batches > 1 and (" in %d mails"):format(batches) or "") or "Send")
    sendButton:Allow(count > 0 and to ~= nil and not ns.Sending())
end

function H.PressQuick()
    if ns.Running() then ns.StopRun(); return end
    if not (shown and shown.to and #shown.items > 0) then return end
    ns.Run(shown.to.fullName, shown.subject, shown.items)
    H.RefreshQuick()
end

-- A Quick send ended: what went, and what didn't.
function H.QuickDone(run)
    if H.Current() ~= "send" then ns.Writing(false) end
    skip = {}
    local parts = {}
    if run.stacks > 0 then parts[1] = ("Sent %s in %s to %s."):format(ns.Plural(run.stacks, "stack"), ns.Plural(run.mails, "mail"), run.to) end
    if run.refused > 0 then parts[#parts + 1] = ("The game wouldn't mail %d."):format(run.refused) end
    if run.why then parts[#parts + 1] = run.why end
    H.Say(#parts > 0 and table.concat(parts, " ") or "Nothing was sent.", run.bad)
    H.RefreshQuick()
end

local function StepTo(by)
    local _, list, index = ns.QuickTarget()
    if #list == 0 then return end
    allSent = false
    ns.SetQuickTarget(list[((index or 1) - 1 + by) % #list + 1].key)
    H.RefreshQuick()
end

local function PickLeft(thing)
    if ns.Running() then return end
    skip, allSent = {}, false
    if thing.offer then
        offerKey = offerKey ~= thing.offer.key and thing.offer.key or nil
    elseif offerKey then
        -- A kind while an offer shows: back to the kinds first.
        offerKey = nil
    else
        local on = ns.KindsOn()
        on[thing.kind.key] = not on[thing.kind.key]
    end
    H.RefreshQuick()
end

function view.build(_, parent)
    left = H.List(parent, {
        noHead = true,
        columns = { { key = "count", width = 40 }, { key = "state", width = 40 } },
        fill = function(row, thing)
            if thing.offer then
                row.name:SetText(thing.name .. "  |cffbbbbbb" .. thing.note .. "|r")
                row.count:SetText(tostring(thing.count))
            else
                row.name:SetText(thing.name)
                row.count:SetText(thing.count > 0 and tostring(thing.count) or "")
                row.state:SetText(thing.on and "|cff50d050on|r" or "|cff777777off|r")
                if not thing.on then row.name:SetTextColor(0.65, 0.65, 0.65) end
            end
        end,
        chosen = function(thing) return thing.offer ~= nil and thing.offer.key == offerKey end,
        click = PickLeft,
        tip = function(thing, row)
            if not thing.offer then return end
            H.Tip(row, function(tip)
                local goes = {}
                for _, item in ipairs(thing.offer.items) do goes[#goes + 1] = item.name .. (item.count > 1 and (" x" .. item.count) or "") end
                ns.AboutCharacter(tip, thing.offer.to.key, thing.offer.to.fullName)
                if goes[1] then tip:AddLine("To send: " .. table.concat(goes, ", "), 0.5, 1, 0.5, true) end
            end)
        end,
    })
    local panel = H.Panel(parent)
    local toLabel = H.Text(panel, "GameFontNormal")
    toLabel:SetText("To")
    prev = H.Button(panel, "<", 34, function() StepTo(-1) end)
    nextButton = H.Button(panel, ">", 34, function() StepTo(1) end)
    toText = H.Text(panel, "GameFontNormalLarge", "CENTER")
    toText:SetWordWrap(false)
    bankButton = H.Button(panel, "Make bank alt", 120, function()
        local to = shown and shown.to
        if not to then return end
        local bank = ns.BankAlt()
        local was = bank and bank.key == to.key
        ns.SetBankAlt(not was and to.key or nil)
        H.Say(was and (to.fullName .. " is no longer your bank alt.") or (to.fullName .. " is your bank alt: Send starts with their name."))
        H.RefreshQuick()
    end)
    head = H.Text(panel, "GameFontNormal")
    note = H.Text(panel, "GameFontHighlightSmall")
    note:SetTextColor(0.7, 0.7, 0.7)
    right = H.List(panel, {
        icon = true, noHead = true,
        columns = { { key = "state", width = 190 } },
        fill = function(row, thing)
            row.icon:SetTexture(thing.item.icon)
            row.icon:SetDesaturated((thing.skipped or thing.kept) and true or false)
            row.name:SetText(thing.name .. (thing.item.count > 1 and (" x" .. thing.item.count) or ""))
            if thing.skipped or thing.kept then row.name:SetTextColor(0.55, 0.55, 0.55) else row.name:SetTextColor(H.QualityColor(thing.item.quality)) end
            row.state:SetText(thing.kept and ("|cffbbbbbb" .. thing.kept .. "|r") or (thing.skipped and (thing.other and "|cffbbbbbbfor " .. thing.other .. "|r" or "|cffffb040left out|r") or ""))
        end,
        click = function(thing)
            if thing.kept or ns.Running() then return end
            local mark = Mark(thing.item)
            skip[mark] = not thing.skipped
            H.RefreshQuick()
        end,
        tip = function(thing, row) H.Tip(row, function(tip) tip:SetBagItem(thing.item.bag, thing.item.slot) end) end,
    })
    sendButton = H.Button(panel, "Send", 220, function() H.PressQuick() end, "go")
    H.PadGlyph(sendButton, 1)
    sendButton.tall = true
    sendButton:SetPoint("BOTTOMRIGHT", -12, 12)
    H.PadWide(prev, nextButton, bankButton)
    H.OnLayout(function(M)
        local width = H.IsRoomy() and 350 or 330
        left.frame:ClearAllPoints()
        left.frame:SetPoint("TOPLEFT", 0, 0)
        left.frame:SetPoint("BOTTOMLEFT", 0, 0)
        left.frame:SetWidth(width)
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", width + 8, 0)
        panel:SetPoint("BOTTOMRIGHT", 0, 0)
        toLabel:ClearAllPoints()
        toLabel:SetPoint("LEFT", panel, "TOPLEFT", 12, -12 - M.button / 2)
        prev:ClearAllPoints()
        prev:SetPoint("TOPLEFT", 40, -12)
        toText:ClearAllPoints()
        toText:SetPoint("LEFT", prev, "RIGHT", 6, 0)
        toText:SetWidth(230)
        nextButton:ClearAllPoints()
        nextButton:SetPoint("LEFT", toText, "RIGHT", 6, 0)
        bankButton:ClearAllPoints()
        bankButton:SetPoint("TOPRIGHT", -12, -12)
        local y = -12 - M.button - 12
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", 12, y)
        right.frame:ClearAllPoints()
        right.frame:SetPoint("TOPLEFT", 12, y - 22)
        right.frame:SetPoint("BOTTOMRIGHT", -12, 12 + M.button + 10 + 10)
        note:ClearAllPoints()
        note:SetPoint("LEFT", panel, "BOTTOMLEFT", 12, 12 + (M.button + 10) / 2)
        note:SetPoint("RIGHT", sendButton, "LEFT", -10, 0)
    end)
end

-- For a new player (PadHints.lua).
H.AddTips("quick", {
    { id = "quick-who", text = "Things your other characters can use, sorted for you. Choose what to send here.", at = function() return left.frame end },
    { id = "quick-go", text = "{Y} sends everything in the list on the right. Choose something there to keep it.",
        mouse = "This sends everything in the list above it. Choose something there to keep it.", at = function() return sendButton end },
})

function view.show()
    skip, allSent = {}, false
    -- Gear bought for one of them comes first, then what a crafting plan wants,
    -- then what each one's professions need; by kind when there's none.
    local first = ns.Offers()[1]
    offerKey = first and first.key or nil
    H.RefreshQuick()
end
function view.target() return sendButton.allowed and sendButton or left.rows[2] end
function view.hide() H.Disarm() end
function view.back()
    if offerKey then offerKey = nil; skip = {}; H.RefreshQuick(); return true end
end
function view.tick()
    ns.CheckWait()
    if dirty then H.RefreshQuick(); H.PadRefresh() end
end
function H.QuickDirty() dirty = true end

local _, ns = ...

-- What Quick send offers, worked out from the bags: materials by kind (as
-- AltGlance's Send materials does), what a crafting plan of AltGlance's
-- wants, and what JunkMate says your other characters' professions need.
-- Kept back: what a quest in your log asks for, and what your own
-- professions use. Soulbound things can't be mailed.

local Usable = ns.Usable

local SUB = (Enum and Enum.ItemTradeGoodsSubclass) or {}
local CLASS = (Enum and Enum.ItemClass) or {}
local TRADE_GOODS = CLASS.Tradegoods or 7
local WEAPON, ARMOR, GEM, RECIPE, QUEST = CLASS.Weapon or 2, CLASS.Armor or 4, CLASS.Gem or 3, CLASS.Recipe or 9, CLASS.Questitem or 12
local JEWELCRAFTING = SUB.Jewelcrafting or 4

-- Gems and pearls by item ID: Forever files them under "Other" trade goods.
local GEM_IDS = {}
for _, id in ipairs({ 774, 818, 1210, 1206, 1705, 1529, 3864, 7909, 7910, 12799, 12361, 12364, 12800,
        11754, 5498, 5500, 7971, 13926, 12363 }) do
    GEM_IDS[id] = true
end
-- What fishing brings up besides "Raw ..." fish.
local FISH_NAMES = {}
for _, name in ipairs({ "Oily Blackmouth", "Firefin Snapper", "Stonescale Eel", "Deviate Fish",
        "Darkclaw Lobster", "Winter Squid", "Lightning Eel", "Large Raw Mightfish", "Spinefin Halibut",
        "Feltail", "Bloodfin Catfish", "Small Barnacled Clam", "Thick-shelled Clam", "Big-mouth Clam",
        "Soft-shelled Clam", "Clam Meat", "Tangy Clam Meat", "Zesty Clam Meat", "Golden Pearl",
        "Black Pearl", "Iridescent Pearl", "Small Lustrous Pearl" }) do
    FISH_NAMES[name] = true
end
local OWN_SUBCLASS = {
    [SUB.MetalAndStone or 7] = true, [SUB.Herb or 9] = true, [SUB.Leather or 6] = true, [SUB.Cloth or 5] = true,
}
local function Goods(subclass)
    return function(classID, subclassID) return classID == TRADE_GOODS and subclassID == subclass end
end

ns.KINDS = {
    { key = "ore", label = "Ore and stone", match = Goods(SUB.MetalAndStone or 7) },
    { key = "herb", label = "Herbs", match = Goods(SUB.Herb or 9) },
    { key = "leather", label = "Leather", match = Goods(SUB.Leather or 6) },
    { key = "cloth", label = "Cloth", match = Goods(SUB.Cloth or 5) },
    { key = "gems", label = "Gems", match = function(classID, subclassID, _, id)
        return GEM_IDS[id] or classID == GEM or (classID == TRADE_GOODS and subclassID == JEWELCRAFTING)
    end },
    { key = "recipes", label = "Recipes and patterns", match = function(classID) return classID == RECIPE end },
    { key = "fish", label = "Fishing catch", match = function(classID, _, _, _, name)
        if type(name) ~= "string" then return false end
        return FISH_NAMES[name] or (name:sub(1, 4) == "Raw " and (classID == TRADE_GOODS or classID == 0))
    end },
    { key = "other", label = "Other trade goods", match = function(classID, subclassID, _, id, name)
        if classID ~= TRADE_GOODS or OWN_SUBCLASS[subclassID] or GEM_IDS[id] or subclassID == JEWELCRAFTING then return false end
        return not (type(name) == "string" and (FISH_NAMES[name] or name:sub(1, 4) == "Raw "))
    end },
    { key = "disenchant", label = "Gear to disenchant", match = function(classID, _, quality)
        return (classID == WEAPON or classID == ARMOR) and Usable(quality) and quality >= 2 and quality <= 4
    end },
}

function ns.KindsOn()
    if type(ns.db.kinds) ~= "table" then
        ns.db.kinds = { ore = true, herb = true, leather = true, cloth = true }
        -- AltGlance's choice, if any is on there.
        local theirs = type(AltGlanceDB) == "table" and type(AltGlanceDB.mailKinds) == "table" and AltGlanceDB.mailKinds or {}
        for _, kind in ipairs(ns.KINDS) do
            if theirs[kind.key] then
                for _, each in ipairs(ns.KINDS) do ns.db.kinds[each.key] = theirs[each.key] and true or false end
                break
            end
        end
    end
    return ns.db.kinds
end

----------------------------------------------------------------------------
-- The bags
----------------------------------------------------------------------------

local function Bags()
    local bags = { 0, 1, 2, 3, 4 }
    local index = Enum and Enum.BagIndex
    if index and type(index.ReagentBag) == "number" then bags[#bags + 1] = index.ReagentBag end
    return bags
end

-- Every stack that can be mailed: { bag, slot, id, count, name, icon,
-- quality, classID, subclassID, locked }.
function ns.BagItems()
    local list = {}
    if not C_Container then return list end
    for _, bag in ipairs(Bags()) do
        local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
        for slot = 1, ok and tonumber(slots) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = type(info) == "table" and info.itemID
            if Usable(id) and id and not info.isBound then
                local okClass, _, _, _, _, _, classID, subclassID = pcall(C_Item.GetItemInfoInstant, id)
                if okClass and classID ~= QUEST then
                    local link = info.hyperlink
                    list[#list + 1] = { bag = bag, slot = slot, id = id, count = info.stackCount or 1, icon = info.iconFileID,
                        quality = info.quality, classID = classID, subclassID = subclassID, locked = info.isLocked and true or false,
                        link = link, name = (type(link) == "string" and Usable(link) and link:match("%[(.-)%]")) or ns.ItemFacts(id) }
                end
            end
        end
    end
    return list
end

----------------------------------------------------------------------------
-- Kept back
----------------------------------------------------------------------------

local NBSP = string.char(194, 160)
local function Trim(text)
    local before
    repeat
        before = text
        text = text:match("^[ \t\r\n]*(.-)[ \t\r\n]*$")
        if text:sub(1, 2) == NBSP then text = text:sub(3) end
        if text:sub(-2) == NBSP then text = text:sub(1, -3) end
    until text == before
    return text
end

-- "4/6 Linen Cloth" or "Linen Cloth: 4/6": the name and how many.
local function Objective(text, required)
    if type(text) ~= "string" then return end
    local name, _, need = text:match("^(.-):%s*(%d+)%s*/%s*(%d+)%s*$")
    if not name then _, need, name = text:match("^%s*(%d+)%s*/%s*(%d+)%s+(.-)%s*$") end
    if name then name = Trim(name) end
    if not name or name == "" then return end
    return name, tonumber(required) or tonumber(need)
end

-- What the quests in your log ask you to collect: name -> how many, and the
-- goals whose words could not be read.
function ns.QuestNeeds()
    local needs, unread = {}, {}
    local log = C_QuestLog
    if not (log and log.GetNumQuestLogEntries and log.GetInfo and log.GetQuestObjectives) then return needs, unread end
    local ok, entries = pcall(log.GetNumQuestLogEntries)
    for index = 1, ok and tonumber(entries) or 0 do
        local okInfo, info = pcall(log.GetInfo, index)
        if okInfo and type(info) == "table" and not info.isHeader and info.questID then
            local okGoals, goals = pcall(log.GetQuestObjectives, info.questID)
            for _, goal in ipairs(okGoals and type(goals) == "table" and goals or {}) do
                if goal.type == "item" then
                    local name, count = Objective(goal.text, goal.numRequired)
                    if name and count and count > 0 then needs[name] = (needs[name] or 0) + count
                    elseif type(goal.text) == "string" and goal.text ~= "" then unread[#unread + 1] = goal.text end
                end
            end
        end
    end
    return needs, unread
end

-- Which of this character's own professions uses an item: JunkMate's answer,
-- else the recipes AltGlance has recorded.
function ns.OwnUse(id)
    if type(JunkMate_OwnUse) == "function" then
        local ok, profession = pcall(JunkMate_OwnUse, id)
        if ok then return type(profession) == "string" and profession or nil end
    end
    local books = type(AltGlanceDB) == "table" and type(AltGlanceDB.recipes) == "table" and AltGlanceDB.recipes[ns.MyKey() or ""]
    for profession, entry in pairs(type(books) == "table" and books or {}) do
        for _, recipe in ipairs(type(entry) == "table" and type(entry.list) == "table" and entry.list or {}) do
            for _, reagent in ipairs(type(recipe.reagents) == "table" and recipe.reagents or {}) do
                if reagent.id == id then return profession end
            end
        end
    end
end

----------------------------------------------------------------------------
-- Offers: ways to send, each { key, label, note, to (an entry of
-- ns.Characters, or nil: the chosen one), subject, items }
----------------------------------------------------------------------------

-- Gear your SecondOpinion plan wants you to wear: not for the bank, the mail
-- or the disenchanter.
function ns.PlanWants(item)
    if (item.classID ~= WEAPON and item.classID ~= ARMOR) or type(item.link) ~= "string" then return false end
    if type(SecondOpinion_PlanMatch) ~= "function" then return false end
    local ok, lines = pcall(SecondOpinion_PlanMatch, item.link)
    return ok and lines ~= nil
end

-- On JunkMate's keep list (0.56.0+, the padlock): never offered to send. You
-- can still put it on a mail yourself on the Send tab.
function ns.Kept(id)
    if type(JunkMate_IsKept) ~= "function" then return false end
    local ok, kept = pcall(JunkMate_IsKept, id)
    return ok and kept == true
end

-- Materials by kind. The items to send, what was kept ({ name, count, why }),
-- and how many stacks there are of each kind, on or off.
function ns.Materials()
    local on = ns.KindsOn()
    local list, kept, counts = {}, {}, {}
    local okNeeds, needs, unread = ns.Try("QuestNeeds", ns.QuestNeeds)
    if not okNeeds then needs, unread = {}, {} end
    local held = {}
    for _, item in ipairs(ns.BagItems()) do
        if not item.locked then
            for _, kind in ipairs(ns.KINDS) do
                if kind.match(item.classID, item.subclassID, item.quality, item.id, item.name) then
                    counts[kind.key] = (counts[kind.key] or 0) + 1
                    if on[kind.key] then
                        local okUse, use = ns.Try("OwnUse", ns.OwnUse, item.id)
                        if ns.Kept(item.id) then
                            kept[#kept + 1] = { item = item, why = "you keep it" }
                        elseif ns.PlanWants(item) then
                            kept[#kept + 1] = { item = item, why = "your plan wants it worn" }
                        elseif needs[item.name] and (held[item.name] or 0) < needs[item.name] then
                            held[item.name] = (held[item.name] or 0) + item.count
                            kept[#kept + 1] = { item = item, why = ("a quest asks for %d"):format(needs[item.name]) }
                        elseif okUse and use then
                            kept[#kept + 1] = { item = item, why = "for your " .. use }
                        else
                            list[#list + 1] = item
                        end
                    end
                    break
                end
            end
        end
    end
    return list, kept, counts, unread
end

-- AltGlance's crafting plan: { [itemID] = how many }, and the crafter's key.
function ns.PlanNeeds()
    local db = type(AltGlanceDB) == "table" and AltGlanceDB
    local plan = db and type(db.plan) == "table" and db.plan
    if not (plan and plan.to and type(plan.items) == "table" and #plan.items > 0) then return end
    local needs = {}
    for _, item in ipairs(plan.items) do
        local reagents = item.reagents
        local books = type(db.recipes) == "table" and db.recipes[plan.to]
        local book = type(books) == "table" and books[item.profession]
        for _, recipe in ipairs(type(book) == "table" and type(book.list) == "table" and book.list or {}) do
            if recipe.name == item.name then reagents = recipe.reagents end
        end
        for _, reagent in ipairs(type(reagents) == "table" and reagents or {}) do
            if reagent.id and reagent.n then needs[reagent.id] = (needs[reagent.id] or 0) + reagent.n * (item.count or 1) end
        end
    end
    return needs, plan.to
end

local function Holds(key, id)
    local record = type(AltGlanceDB) == "table" and type(AltGlanceDB.chars) == "table" and AltGlanceDB.chars[key]
    if type(record) ~= "table" then return 0 end
    return (record.bagItems and record.bagItems[id] or 0) + (record.bankItems and record.bankItems[id] or 0)
        + (record.mailItems and record.mailItems[id] or 0)
end

-- Which stacks to send so that at least `short` go, with as little extra as
-- whole stacks allow: the biggest that still fit, then the smallest one that
-- covers the rest. (Splitting a stack would need a free bag slot and a wait
-- for the game, with the wrong amount sent if it answered late.)
function ns.StacksFor(stacks, short)
    local sorted, chosen = {}, {}
    for _, item in ipairs(stacks) do sorted[#sorted + 1] = item end
    table.sort(sorted, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    local left = {}
    for _, item in ipairs(sorted) do
        if short > 0 and item.count <= short then
            chosen[#chosen + 1], short = item, short - item.count
        else
            left[#left + 1] = item
        end
    end
    -- Everything left over is bigger than what is still short.
    if short > 0 and #left > 0 then chosen[#chosen + 1] = left[#left] end
    return chosen
end

-- Gear bought for your other characters: AuctionMate keeps whom each piece is
-- for ({ to = key, id, name }). The ones in your bags, by character.
local function Gifts(offers)
    if type(AuctionMate_ForMail) ~= "function" then return end
    local ok, gifts = pcall(AuctionMate_ForMail)
    if not ok or type(gifts) ~= "table" or #gifts == 0 then return end
    local people, byKey, used = {}, {}, {}
    for _, entry in ipairs(ns.Characters()) do people[entry.key] = entry end
    local bags = ns.BagItems()
    for _, gift in ipairs(gifts) do
        local to = people[gift.to]
        for _, item in ipairs(to and bags or {}) do
            local mark = item.bag .. ":" .. item.slot
            if not used[mark] and not item.locked and not ns.Kept(item.id) and item.id == gift.id and (not gift.name or item.name == gift.name) then
                used[mark] = true
                local offer = byKey[to.key]
                if not offer then
                    offer = { key = "gift " .. to.key, label = to.fullName, note = "gear you bought", to = to, subject = "Gear for you", items = {} }
                    byKey[to.key] = offer
                    offers[#offers + 1] = offer
                end
                offer.items[#offer.items + 1] = item
                break
            end
        end
    end
end

function ns.Offers()
    local offers = {}
    ns.Try("Gifts", Gifts, offers)
    local needs, crafter = ns.PlanNeeds()
    if needs then
        local to
        for _, entry in ipairs(ns.Characters()) do if entry.key == crafter then to = entry end end
        if to then
            local items, stacks, order = {}, {}, {}
            for _, item in ipairs(ns.BagItems()) do
                if not item.locked and needs[item.id] and not ns.Kept(item.id) then
                    if not stacks[item.id] then stacks[item.id] = {}; order[#order + 1] = item.id end
                    table.insert(stacks[item.id], item)
                end
            end
            for _, id in ipairs(order) do
                for _, item in ipairs(ns.StacksFor(stacks[id], needs[id] - Holds(crafter, id))) do items[#items + 1] = item end
            end
            if #items > 0 then
                offers[#offers + 1] = { key = "plan", label = "Your crafting plan", note = "for " .. to.fullName, to = to, subject = "Planned materials", items = items }
            end
        end
    end
    -- JunkMate's "for your alts".
    if type(JunkMate_MailForAlts) == "function" then
        local ok, list = pcall(JunkMate_MailForAlts)
        for _, need in ipairs(ok and type(list) == "table" and list or {}) do
            local to = ns.CharacterNamed(need.fullName)
            local items = {}
            local wanted = {}
            for _, item in ipairs(need.items or {}) do wanted[item.bag .. ":" .. item.slot] = item.itemID end
            for _, item in ipairs(ns.BagItems()) do
                if not item.locked and not ns.Kept(item.id) and wanted[item.bag .. ":" .. item.slot] == item.id then items[#items + 1] = item end
            end
            if to and #items > 0 then
                offers[#offers + 1] = { key = "alt " .. to.key .. tostring(need.profession), label = to.fullName, note = tostring(need.profession),
                    to = to, subject = tostring(need.profession) .. " materials", items = items }
            end
        end
    end
    return offers
end

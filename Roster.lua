local _, ns = ...

-- Which of your characters still exist (the same file in AltGlance and
-- MailMate). The game sends no word when a character is deleted, but it does
-- know the names on your account: they are what its own Send Mail box offers
-- as you type (C_AutoComplete, the AccountCharacter flag).
--
-- One "no" is not trusted: the names may not have arrived yet, or this client
-- may not give them. A character only counts as gone when the game knows at
-- least as many of the others as it doesn't, and said no twice, five seconds
-- or more apart.

local TWICE = 5
local firstNo = {}   -- character key -> when the game first didn't know them

-- Whether a full name is on this account: true, false, or nil (can't tell).
function ns.OnAccount(full)
    local flag = type(Enum) == "table" and type(Enum.AutoCompleteEntryFlag) == "table" and Enum.AutoCompleteEntryFlag.AccountCharacter
    if type(C_AutoComplete) ~= "table" or type(flag) ~= "number" or type(full) ~= "string" or full == "" then return nil end
    local answered = false
    if C_AutoComplete.IsRecognizedName then
        local ok, known = pcall(C_AutoComplete.IsRecognizedName, full, flag, 0)
        if ok and ns.Usable(known) and type(known) == "boolean" then
            if known then return true end
            answered = true
        end
    end
    if C_AutoComplete.GetAutoCompleteResults then
        local ok, list = pcall(C_AutoComplete.GetAutoCompleteResults, full, 20, #full, true, flag, 0)
        if ok and ns.Usable(list) and type(list) == "table" then
            answered = true
            for _, result in ipairs(list) do
                local name = type(result) == "table" and result.name
                -- A realm may follow the name, after a hyphen.
                if ns.Usable(name) and type(name) == "string" and name:gsub("%-.*$", ""):lower() == full:lower() then return true end
            end
        end
    end
    if answered then return false end
    return nil
end

-- people = { { key, fullName }, ... }, all on this realm and faction and not
-- the character being played. Returns the ones that are gone, how many the
-- game knows, and how many it doesn't.
function ns.GoneFromAccount(people)
    local known, unknown, gone = 0, {}, {}
    for _, one in ipairs(people) do
        local on = ns.OnAccount(one.fullName)
        if on then
            known = known + 1
            firstNo[one.key] = nil
        elseif on == false then
            unknown[#unknown + 1] = one
        end
    end
    if known == 0 or #unknown > known then return gone, known, #unknown end
    for _, one in ipairs(unknown) do
        local first = firstNo[one.key]
        if not first then
            firstNo[one.key] = GetTime()
        elseif GetTime() - first >= TWICE then
            gone[#gone + 1] = one
        end
    end
    return gone, known, #unknown
end

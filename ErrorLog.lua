local addonName, ns = ...

-- The error log: the same file in each of the author's addons. When this
-- addon hits a Lua error, it's kept (in this addon's saved data, the last
-- 25, the same error counted rather than repeated) and chat says so once a
-- session. "/<addon> errors" lists them; "/<addon> errors copy" opens them
-- ready to copy into a bug report (a CurseForge comment or a GitHub issue);
-- "/<addon> errors clear" empties the log. The game's own error handling
-- carries on as before: this only takes a note.

local MAX = 25
local SAVED = addonName .. "DB"
local SLASH = addonName:upper()
-- The addon's own slash command ("/fdr", "/junkmate").
local function Cmd()
    -- The first, or a shorter one that starts the same ("/alts" for "/altglance").
    local first = _G["SLASH_" .. SLASH .. "1"]
    if type(first) ~= "string" then return "/" .. addonName:lower() end
    local best = first
    for index = 2, 9 do
        local command = _G["SLASH_" .. SLASH .. index]
        if type(command) == "string" and #command < #best and command:lower():sub(1, 4) == first:lower():sub(1, 4) then best = command end
    end
    return best:lower()
end

local held = {}              -- errors from before the saved data is loaded
local told = false           -- chat has said so this session

local function Version()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, version = pcall(get or function() end, addonName, "Version")
    return ok and type(version) == "string" and version or "?"
end

local function Log()
    local saved = _G[SAVED]
    if type(saved) ~= "table" then return nil end
    saved.errorLog = type(saved.errorLog) == "table" and saved.errorLog or {}
    for _, entry in ipairs(held) do table.insert(saved.errorLog, entry) end
    held = {}
    while #saved.errorLog > MAX do table.remove(saved.errorLog, 1) end
    return saved.errorLog
end

-- "Interface/AddOns/JunkMate/Tidy.lua:12: ..." -> "JunkMate/Tidy.lua:12: ...".
local function Short(text)
    text = tostring(text or "")
    text = text:gsub("[^\n]-[Aa]dd[Oo]ns[/\\]", "")
    return text
end

-- The stack lines that are this addon's own.
local function OwnStack(stack)
    local lines = {}
    for line in tostring(stack or ""):gmatch("[^\n]+") do
        if line:find(addonName .. "[/\\]") then
            lines[#lines + 1] = Short(line):gsub("^%s+", "")
            if #lines >= 8 then break end
        end
    end
    return table.concat(lines, "\n")
end

-- Notes an error: where (a word or two, optional) and the message.
function ns.LogError(where, message, stack)
    message = Short(message):sub(1, 400)
    local log = Log() or held
    for _, entry in ipairs(log) do
        if entry.message == message then
            entry.count = (entry.count or 1) + 1
            entry.last = time()
            return entry
        end
    end
    local entry = { message = message, where = where, stack = OwnStack(stack):sub(1, 800), count = 1,
        first = time(), last = time(), version = Version() }
    table.insert(log, entry)
    while #log > MAX do table.remove(log, 1) end
    if not told then
        told = true
        local text = ("|cffff6060An error happened|r and was noted. Type %s errors to see it, or %s errors copy for a bug report."):format(Cmd(), Cmd())
        if ns.Print then pcall(ns.Print, text) else pcall(print, addonName .. ": " .. text) end
    end
    return entry
end

-- Whether an error is this addon's: its own files in the message or stack.
local function Ours(message, stack)
    local pattern = "[Aa]dd[Oo]ns[/\\]" .. addonName .. "[/\\]"
    return tostring(message or ""):find(pattern) ~= nil or tostring(stack or ""):find(pattern) ~= nil
end

if seterrorhandler and geterrorhandler then
    local previous = geterrorhandler()
    -- Every addon's errors pass through here, so keep it cheap: the stack
    -- is only read when the message itself doesn't name this addon, and
    -- not again for the same error repeating within a second (one broken
    -- addon can fail every frame).
    local lastMessage, lastAt = nil, 0
    seterrorhandler(function(message, ...)
        if Ours(message) then
            pcall(ns.LogError, nil, message, debugstack and debugstack(2) or "")
        else
            local now = GetTime and GetTime() or 0
            if message ~= lastMessage or now - lastAt > 1 then
                lastMessage, lastAt = message, now
                local stack = debugstack and debugstack(2) or ""
                if Ours(nil, stack) then pcall(ns.LogError, nil, message, stack) end
            end
        end
        if previous then return previous(message, ...) end
    end)
end

-- Runs fn(...) and notes it if it fails, under `where`: true and its
-- results, or false and the error (like pcall).
function ns.Try(where, fn, ...)
    -- Nothing to run (an optional part this addon doesn't have): no note.
    if type(fn) ~= "function" and not (type(fn) == "table" and getmetatable(fn)) then return pcall(fn, ...) end
    -- Every value back, nils in between included (a table and unpack
    -- stop at the first nil, so a function returning 1, nil, 3 lost the 3).
    local function Pass(ok, ...)
        if not ok then pcall(ns.LogError, where, (...), debugstack and debugstack(3) or "") end
        return ok, ...
    end
    return Pass(pcall(fn, ...))
end

-- Every error as plain text, for a bug report.
function ns.ErrorText()
    local log = Log() or held
    local build = ""
    if GetBuildInfo then
        local ok, versionText, buildNumber = pcall(GetBuildInfo)
        if ok and versionText then build = (" (game %s, build %s)"):format(tostring(versionText), tostring(buildNumber)) end
    end
    local lines = { ("%s %s%s: %d error%s"):format(addonName, Version(), build, #log, #log == 1 and "" or "s") }
    for index = #log, 1, -1 do
        local entry = log[index]
        lines[#lines + 1] = ""
        lines[#lines + 1] = ("[%s] %s%s%s"):format(date and date("%Y-%m-%d %H:%M", entry.last or entry.first or 0) or "",
            (entry.count or 1) > 1 and ("x" .. entry.count .. " ") or "", entry.where and ("(" .. entry.where .. ") ") or "",
            entry.message or "?")
        if entry.version and entry.version ~= Version() then lines[#lines + 1] = "  in version " .. entry.version end
        if entry.stack and entry.stack ~= "" then
            for line in entry.stack:gmatch("[^\n]+") do lines[#lines + 1] = "  " .. line end
        end
    end
    return table.concat(lines, "\n")
end

-- A window with the text selected, to copy (Ctrl+C) into a bug report.
local copyWindow
function ns.ShowErrorCopy()
    if not copyWindow then
        copyWindow = CreateFrame("Frame", addonName .. "ErrorCopy", UIParent)
        copyWindow:SetSize(560, 360)
        copyWindow:SetPoint("CENTER")
        copyWindow:SetFrameStrata("DIALOG")
        copyWindow:SetClampedToScreen(true)
        copyWindow:EnableMouse(true)
        copyWindow:SetMovable(true)
        copyWindow:RegisterForDrag("LeftButton")
        copyWindow:SetScript("OnDragStart", copyWindow.StartMoving)
        copyWindow:SetScript("OnDragStop", copyWindow.StopMovingOrSizing)
        local back = copyWindow:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0.05, 0.05, 0.06, 0.96)
        local title = copyWindow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 12, -10)
        title:SetText(addonName .. ": errors for a bug report")
        local how = copyWindow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        how:SetPoint("TOPLEFT", 12, -28)
        how:SetWidth(536)
        how:SetJustifyH("LEFT")
        how:SetText("Press Ctrl+C to copy, then paste it into a comment on the addon's CurseForge page or a GitHub issue. Read it first: it can name items or characters.")
        local scroll = CreateFrame("ScrollFrame", addonName .. "ErrorCopyScroll", copyWindow, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 12, -60)
        scroll:SetPoint("BOTTOMRIGHT", -32, 12)
        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
        box:SetWidth(500)
        box:SetScript("OnEscapePressed", function() copyWindow:Hide() end)
        scroll:SetScrollChild(box)
        copyWindow.box = box
        local close = CreateFrame("Button", nil, copyWindow, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 0, 0)
        if UISpecialFrames then table.insert(UISpecialFrames, addonName .. "ErrorCopy") end
        if ns.CloseWithPadB then pcall(ns.CloseWithPadB, copyWindow, addonName .. "ErrorCopy") end
    end
    copyWindow.box:SetText(ns.ErrorText())
    copyWindow:Show()
    copyWindow.box:SetFocus()
    copyWindow.box:HighlightText()
end

-- "/<addon> errors", "errors copy", "errors clear".
function ns.ErrorCommand(rest)
    rest = (rest or ""):lower()
    local log = Log() or held
    local print = ns.Print or print
    if rest:find("clear", 1, true) then
        for index = #log, 1, -1 do table.remove(log, index) end
        print("The error log is empty.")
    elseif rest:find("copy", 1, true) then
        ns.ShowErrorCopy()
    elseif #log == 0 then
        print("No errors noted. If something goes wrong, they're kept here for a bug report.")
    else
        print(("%d error%s noted (newest first):"):format(#log, #log == 1 and "" or "s"))
        for index = #log, math.max(1, #log - 4), -1 do
            local entry = log[index]
            print(("%s%s"):format((entry.count or 1) > 1 and ("x" .. entry.count .. " ") or "", entry.message or "?"))
        end
        print(("Type %s errors copy to copy them for a bug report, or %s errors clear to empty the log."):format(Cmd(), Cmd()))
    end
end

-- The command joins the addon's own slash command, once everything's loaded.
local hook = CreateFrame("Frame")
hook:RegisterEvent("PLAYER_LOGIN")
hook:SetScript("OnEvent", function()
    pcall(Log)
    local original = SlashCmdList and SlashCmdList[SLASH]
    if type(original) ~= "function" then return end
    SlashCmdList[SLASH] = function(message, ...)
        local word, rest = (message or ""):match("^%s*(%S*)%s*(.-)%s*$")
        word = (word or ""):lower()
        if word == "errors" or word == "error" then return ns.ErrorCommand(rest) end
        if word ~= "help" and word ~= "?" then return original(message, ...) end
        -- The help: the errors line goes just above the line about bug
        -- reports (or at the end when there isn't one).
        local line = ("%s errors - Lua errors this addon noted, to copy into a bug report"):format(Cmd())
        local realPrint, placed = ns.Print, false
        if realPrint then
            ns.Print = function(text, ...)
                -- The addon's own help may list errors already: once is enough.
                if not placed and type(text) == "string" and text:find(Cmd() .. " errors", 1, true) then placed = true end
                if not placed and type(text) == "string" and (text:lower():find("bug report", 1, true)
                        or (type(ns.ISSUES) == "string" and text:find(ns.ISSUES, 1, true))) then
                    placed = true
                    realPrint(line)
                end
                return realPrint(text, ...)
            end
        end
        local results = { pcall(original, message, ...) }
        ns.Print = realPrint
        if not placed then pcall(realPrint or print, line) end
        if not results[1] then error(results[2], 0) end
        return (table.unpack or unpack)(results, 2)
    end
end)

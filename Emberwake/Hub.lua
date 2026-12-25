-- Emberwake under Options > AddOns, and the General page's "About" rows.
-- Every setting lives in Emberwake's own settings window (Settings\Options.lua); the game's options only get a
-- short page with a button that opens it, so people who look there find it too.
local ADDON, EW = ...
local NAME = "Emberwake"
local O = EW.Options

local function call(fn, ...) if type(fn) == "function" then return pcall(fn, ...) end end
local function slash(key, msg) local list = rawget(_G, "SlashCmdList") return call(list and list[key], msg or "") end

local COMMANDS = {
    { "/emberwake", "Settings (also a left-click on the minimap button)" },
    { "/emberwake hidden", "The quests you hid" },
    { "/emberwake why <questID>", "Why a quest has no marker" },
    { "/emberwake report", "Status and errors, for a bug report" },
    { "/chains", "Quest chains (also a right-click on the minimap button)" },
    { "/playtime", "Play time report" },
    { "/idle", "Idle time, in chat" },
    { "/egs", "The Graphics page" },
    { "/fdrops", "Drop rates, in chat" },
    { "/gamering", "Minimap ring on or off" },
}

if O then
    O.Add("general", "About Emberwake", { kind = "note", id = "about", font = "GameFontHighlight",
        text = function()
            return NAME .. " " .. tostring(rawget(_G, "Emberwake_VERSION") or "") .. " for WoW Forever: quest markers, "
                .. "a quest list by region, quest chains, graphics and sound switches, drop rates and a play time report."
        end })
    O.Add("general", "About Emberwake", { kind = "buttons", id = "openParts", buttons = {
        { "Quest chains", function() slash("EMBERWAKECHAINS", "") end, "Opens the quest chain window (/chains)." },
        { "Play time report", function() slash("EMBERWAKEPLAYTIME", "") end, "Opens the play time report (/playtime)." },
    } })
    O.Add("general", "Commands", { kind = "table", id = "commands", lines = COMMANDS })
end

-- the page under Options > AddOns
local panel = CreateFrame("Frame")
panel.name = NAME
local made
panel:SetScript("OnShow", function()
    if made then return end
    made = true
    local head = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    head:SetPoint("TOPLEFT", 16, -16)
    head:SetText(NAME .. " " .. tostring(rawget(_G, "Emberwake_VERSION") or ""))
    local about = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    about:SetPoint("TOPLEFT", 16, -42)
    about:SetWidth(560)
    about:SetJustifyH("LEFT")
    about:SetText("All of Emberwake's settings are in its own settings window, one tab per subject.")
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(220, 26)
    b:SetPoint("TOPLEFT", 16, -66)
    b:SetText("Open Emberwake settings")
    b:SetScript("OnClick", function() if O then O.Open() end end)
    for i, line in ipairs(COMMANDS) do
        for col, words in ipairs(line) do
            local fs = panel:CreateFontString(nil, "ARTWORK", col == 1 and "GameFontNormal" or "GameFontHighlight")
            fs:SetPoint("TOPLEFT", col == 1 and 16 or 206, -112 - (i - 1) * 19)
            fs:SetText(words)
        end
    end
end)

if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    local ok, c = pcall(Settings.RegisterCanvasLayoutCategory, panel, NAME)
    if ok and c then pcall(Settings.RegisterAddOnCategory, c) end
elseif InterfaceOptions_AddCategory then
    pcall(InterfaceOptions_AddCategory, panel)
end

-- (kept for older key bindings and macros)
function Emberwake_OpenOptions() if O then O.Open() end end

-- Emberwake page under Options > AddOns: one place that opens every part of Emberwake
-- (quest settings, graphics switches, play time report, drop rates, minimap ring) and lists the commands.
-- It only calls what the parts themselves offer; it keeps no saved data of its own.
local ADDON = ...
local NAME = "Emberwake"

local function call(fn, ...) if type(fn) == "function" then return pcall(fn, ...) end end
local function inCombat() return InCombatLockdown and InCombatLockdown() end
local function say(msg) print("|cffff9933" .. NAME .. "|r: " .. msg) end

-- close the options window first, so the window that opens is not hidden behind it
local function closeOptions()
    if inCombat() then return end
    if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() then
        if not call(HideUIPanel, SettingsPanel) then call(SettingsPanel.Hide, SettingsPanel) end
    end
end
local function slash(key, msg) local list = rawget(_G, "SlashCmdList") return call(list and list[key], msg or "") end

local panel = CreateFrame("Frame")
panel.name = NAME
local made, ringBox, ringText

local function Button(parent, text, x, y, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 170, 22)
    b:SetPoint("TOPLEFT", x, y)
    b:SetText(text)
    b:SetScript("OnClick", function() if not call(onClick) then say("that part of Emberwake is not loaded.") end end)
    return b
end

local function Text(parent, font, text, x, y, width)
    local fs = parent:CreateFontString(nil, "ARTWORK", font)
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetJustifyH("LEFT")
    if width then fs:SetWidth(width) end
    fs:SetText(text)
    return fs
end

local function ringState()
    local db = rawget(_G, "MinimapGameRingDB")
    return type(db) == "table" and db or nil
end

local function refresh()
    local db = ringState()
    if ringBox then ringBox:SetChecked(db ~= nil and db.enabled ~= false) end
    if ringText then
        local st = db and type(db.state) == "string" and db.state or "not known yet"
        ringText:SetText("Now: " .. st)
    end
end

local function build()
    if made then return end
    made = true
    local y = -16
    Text(panel, "GameFontNormalLarge", NAME .. " " .. tostring(rawget(_G, "Emberwake_VERSION") or ""), 16, y)
    y = y - 24
    Text(panel, "GameFontHighlightSmall", "Everything Emberwake does, in one place. Each button opens that part's own window.", 16, y, 560)
    y = y - 30

    local function section(head, about, cmds)
        Text(panel, "GameFontNormal", head, 16, y)
        Text(panel, "GameFontHighlightSmall", about, 16, y - 18, 560)
        if cmds then Text(panel, "GameFontDisableSmall", cmds, 16, y - 34, 560) end
        y = y - (cmds and 52 or 38)
    end

    section("Quests", "Quest markers on the map and minimap, and the quest list by region.",
        "/emberwake (settings), /emberwake hidden, /emberwake why <questID>, /emberwake report")
    Button(panel, "Quest settings", 16, y, 170, function() closeOptions() QuestReady_Toggle() end)
    Button(panel, "Hidden quests", 196, y, 170, function() closeOptions() slash("QUESTREADY", "hidden") end)
    y = y - 38

    section("Graphics", "On/off switches for extra graphics settings, and settings against flicker.", "/egs")
    Button(panel, "Graphics switches", 16, y, 170, function() ExtraGraphicSettings_Open() end)
    y = y - 38

    section("Play time", "Where your play time goes and what makes things take longer.",
        "/playtime, /idle, /playtime chat, /playtime idle <seconds>, /playtime wander <seconds>, /playtime reset confirm")
    Button(panel, "Play time report", 16, y, 170, function() closeOptions() slash("EMBERWAKEPLAYTIME", "") end)
    y = y - 38

    section("Drop rates", "Measured drop rates of quest items, shown in the mob's tooltip.",
        "/fdrops, /fdrops tooltip, /fdrops target")
    Button(panel, "Status in chat", 16, y, 170, function() slash("FOREVERDROPS", "") end)
    y = y - 38

    section("Minimap ring", "The game's own round edge around the minimap, for when OpenMap - MiniMap has its Border set to None.", "/gamering")
    ringBox = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    ringBox:SetPoint("TOPLEFT", 12, y + 2)
    local lbl = ringBox.Text or ringBox.text
    if type(lbl) ~= "table" then lbl = ringBox:CreateFontString(nil, "ARTWORK", "GameFontHighlight") lbl:SetPoint("LEFT", ringBox, "RIGHT", 2, 0) end
    lbl:SetText("Show the minimap ring")
    ringBox:SetScript("OnClick", function()
        if not slash("MINIMAPGAMERING") then say("the minimap ring part is not loaded.") end
        refresh()
    end)
    ringText = Text(panel, "GameFontDisableSmall", "", 16, y - 26, 560)
    refresh()
end

panel:SetScript("OnShow", function() call(build) call(refresh) end)

local category
if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    local ok, c = pcall(Settings.RegisterCanvasLayoutCategory, panel, NAME)
    if ok and c then category = c; pcall(Settings.RegisterAddOnCategory, c) end
    Emberwake_SettingsCategory = category   -- the graphics page hangs under this one
elseif InterfaceOptions_AddCategory then
    pcall(InterfaceOptions_AddCategory, panel)
end

-- for others (e.g. a /emberwake options command): open this page
function Emberwake_OpenOptions()
    if inCombat() then say("the options window can't be opened in combat. Try again afterwards.") return end
    if category and Settings and Settings.OpenToCategory then
        local id = (type(category) == "table" and category.GetID and category:GetID()) or category
        if pcall(Settings.OpenToCategory, id) then return end
    end
    if InterfaceOptionsFrame_OpenToCategory then pcall(InterfaceOptionsFrame_OpenToCategory, panel) end
end

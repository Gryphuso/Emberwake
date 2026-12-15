-- (ExtraGraphicSettings: part of Emberwake. Skipped if the old stand-alone ExtraGraphicSettings addon is loaded too.)
do local f = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  if type(f) == "function" then local ok, a = pcall(f, "ExtraGraphicSettings") if ok and a then return end end end
-- ExtraGraphicSettings
-- On/off switches for console tweaks (the "/console name value" kind), so you don't have to
-- type them, and a few settings that help against flicker.
--   On  = the tweak's value is set, and set again at every login.
--   Off = the value from before you switched it on is put back (or the game's default when
--         that isn't known, for instance because you typed the command yourself earlier).
-- A tick always shows what the game really has at this moment, not what was asked for.
local ADDON = ...
local NAME = "Emberwake"   -- name shown in chat and in Options > AddOns
local PREFIX = "|cff33ccff" .. NAME .. "|r: "
local function Print(msg) print(PREFIX .. msg) end

---------------------------------------------------------------------------
-- The tweaks: { console name, value, label, what it does }
---------------------------------------------------------------------------
local GROUPS = {
    { "Ground and distance", {
        { "groundEffectDensity", "256", "Denser grass and ground clutter", "More grass, flowers and pebbles on the ground." },
        { "groundEffectDist", "500", "Grass visible further away", "How far from you ground clutter is drawn." },
        { "groundEffectFade", "370", "Grass fades out later", "Where ground clutter starts to fade." },
        { "terrainLodDoFDistance", "1000", "Terrain detail further away", nil },
        { "LODObjectFadeScale", "200", "Objects fade in further away", "Trees, rocks and props appear at a greater distance." },
        { "horizonStart", "4000", "Horizon haze starts further away", nil },
    } },
    { "Shadows, light and water", {
        { "shadowTextureSize", "4096", "Sharper shadows", "Shadow resolution 4096 instead of 2048 or lower." },
        { "shadowSoft", "1", "Soft shadow edges", nil },
        { "shadowNumCascades", "4", "Shadows at more distances", "Four shadow steps between near and far." },
        { "secondaryLighting", "2", "Extra light sources", nil },
        { "reflectionMode", "3", "Full water reflections", nil },
    } },
    { "Effects", {
        { "weatherDensity", "3", "Dense rain and snow", nil },
        { "particleDensity", "100", "Full spell and effect particles", nil },
        { "particleDetail", "3", "Detailed particles", nil },
        { "graphicsParticleDensity", "5", "Particle density: highest", nil },
        { "physicsLevel", "2", "Full physics", "Cloth and loose parts move for everything, not only for you." },
    } },
    { "Picture", {
        { "ResampleAlwaysSharpen", "1", "Always sharpen the image", "The game's sharpening filter, on at any render scale. Crisper picture; its strength is under 'Against flicker'." },
        { "renderScale", "1", "Render scale 100%", "Draws the game at your screen's own resolution." },
        { "brightness", "48", "Brightness 48", nil },
        { "contrast", "52", "Contrast 52", nil },
        { "gamma", "1.3", "Gamma 1.3", nil },
    } },
    { "Sound", {
        { "Sound_NumChannels", "128", "128 sound channels", "More sounds at the same time." },
        { "Sound_OutputBuffer", "128", "Sound output buffer 128", nil },
    } },
}

-- Sharpening makes every shimmer on fine detail (grass, leaves, fences) stand out, and a
-- frame rate that jumps around makes a G-Sync/FreeSync screen pulse. These calm that down.
local FLICKER = {
    { "vsync", "1", "Vertical sync", "Ties the frame rate to your screen. Stops tearing and frame-rate jumps." },
    { "useMaxFPS", "1", "Limit the frame rate", "A steady frame rate just below your screen's refresh rate stops a G-Sync/FreeSync screen from pulsing." },
    { "ffxAntiAliasingMode", "4", "Smooth edges (anti-aliasing, CMAA 2)", "Takes the crawling 'staircase' edges away that sharpening makes more visible. Costs almost no speed." },
    { "MSAAAlphaTest", "1", "Smooth grass and leaves too", "Lets multisample anti-aliasing (if you have it on in the game's graphics options) also work on grass, leaves and fences, where most shimmer comes from." },
}
local SLIDERS = {
    { "ResampleSharpness", "Sharpening strength", 0, 1, 0.05, function(v) return ("%.2f"):format(v) end,
        "Lower = less flicker and shimmer, higher = crisper. 0.10 to 0.20 is usually calm; the effect only shows with 'Always sharpen the image' on." },
    { "maxFPS", "Frames per second at most", 30, 360, 1, function(v) return tostring(math.floor(v + 0.5)) end,
        "Used when 'Limit the frame rate' is on. Take your screen's refresh rate minus 3 (144 Hz: 141)." },
}

---------------------------------------------------------------------------
-- Console variables
---------------------------------------------------------------------------
local function get(name)
    local ok, v
    if C_CVar and C_CVar.GetCVar then ok, v = pcall(C_CVar.GetCVar, name) else ok, v = pcall(GetCVar, name) end
    if ok and v ~= nil then return tostring(v) end
end
local function default(name)
    local ok, v
    if C_CVar and C_CVar.GetCVarDefault then ok, v = pcall(C_CVar.GetCVarDefault, name)
    elseif GetCVarDefault then ok, v = pcall(GetCVarDefault, name) end
    if ok and v ~= nil then return tostring(v) end
end
local function write(name, value)
    if get(name) == nil then return false end
    local ok
    if C_CVar and C_CVar.SetCVar then ok = pcall(C_CVar.SetCVar, name, tostring(value))
    else ok = pcall(SetCVar, name, tostring(value)) end
    return ok
end
local function same(a, b)
    if a == nil or b == nil then return false end
    local x, y = tonumber(a), tonumber(b)
    if x and y then return math.abs(x - y) < 0.0001 end
    return tostring(a):lower() == tostring(b):lower()
end

local db
local ALL = {}       -- every on/off tweak, in order
for _, g in ipairs(GROUPS) do for _, t in ipairs(g[2]) do ALL[#ALL + 1] = t end end
for _, t in ipairs(FLICKER) do ALL[#ALL + 1] = t end

local function isOn(t) return same(get(t[1]), t[2]) end

local soundDirty = false
local function switch(t, on, quiet)
    local name, value = t[1], t[2]
    local now = get(name)
    if now == nil then return false end
    if on then
        if not same(now, value) then db.orig[name] = now end
        write(name, value)
        db.on[name] = true
    else
        local back = db.orig[name]
        if back == nil or same(back, value) then back = default(name) end
        db.on[name] = nil
        if back == nil or same(back, value) then
            if not quiet then Print(("%s: the game's own value is the same (%s), so there is nothing to switch off."):format(t[3], value)) end
            return false
        end
        write(name, back)
        db.orig[name] = nil
    end
    if name:find("^Sound_") then soundDirty = true end
    return true
end

local function restartSound()
    if soundDirty and type(Sound_GameSystem_RestartSoundSystem) == "function" then
        pcall(Sound_GameSystem_RestartSoundSystem)
    end
    soundDirty = false
end

local function applySaved()
    for _, t in ipairs(ALL) do
        if db.on[t[1]] and not isOn(t) then
            local now = get(t[1])
            if now ~= nil then
                if db.orig[t[1]] == nil then db.orig[t[1]] = now end
                write(t[1], t[2])
            end
        end
    end
    for _, s in ipairs(SLIDERS) do
        local v = db.values[s[1]]
        if v ~= nil and not same(get(s[1]), v) then write(s[1], v) end
    end
end

---------------------------------------------------------------------------
-- The page in the game's options (Options > AddOns)
---------------------------------------------------------------------------
local panel, category, win   -- win: own window when part of Emberwake
local widgets = {}

local function refresh()
    for _, w in ipairs(widgets) do w:Refresh() end
end

local function tip(frame, title, text, cvarLine)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title, 1, 1, 1)
        if text then GameTooltip:AddLine(text, nil, nil, nil, true) end
        if cvarLine then GameTooltip:AddLine(cvarLine, 0.6, 0.6, 0.6) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function makeCheck(parent, t, x, y)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", x, y)
    local txt = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    txt:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    txt:SetText(t[3])
    cb:SetHitRectInsets(0, -230, 0, 0)
    cb.tweak = t
    tip(cb, t[3], t[4], ("/console %s %s"):format(t[1], t[2]))
    cb:SetScript("OnClick", function(self)
        switch(t, self:GetChecked() and true or false)
        restartSound()
        refresh()
    end)
    cb.Refresh = function(self)
        if get(t[1]) == nil then
            self:SetChecked(false)
            self:Disable()
            txt:SetText(t[3] .. " |cff888888(not in this game version)|r")
        else
            self:SetChecked(isOn(t))
        end
    end
    widgets[#widgets + 1] = cb
    return cb
end

local function makeSlider(parent, s, x, y, width)
    local name, label, minV, maxV, step, fmt, text = s[1], s[2], s[3], s[4], s[5], s[6], s[7]
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOPLEFT", x + 4, y)
    title:SetText(label)
    local value = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    value:SetPoint("TOPLEFT", x + width - 50, y)
    value:SetWidth(50)
    value:SetJustifyH("RIGHT")
    local sl = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    sl:SetOrientation("HORIZONTAL")
    sl:SetPoint("TOPLEFT", x + 4, y - 17)
    sl:SetSize(width - 4, 17)
    sl:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    sl:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    sl:SetMinMaxValues(minV, maxV)
    sl:SetValueStep(step)
    if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
    sl:EnableMouseWheel(true)
    sl:SetScript("OnMouseWheel", function(self, d) self:SetValue(self:GetValue() + d * step) end)
    tip(sl, label, text, "/console " .. name)
    local updating = false
    sl:SetScript("OnValueChanged", function(_, v)
        v = math.max(minV, math.min(maxV, math.floor(v / step + 0.5) * step))
        value:SetText(fmt(v))
        if updating then return end
        if write(name, v) then db.values[name] = v end
    end)
    sl.Refresh = function(self)
        local now = tonumber(get(name))
        if not now then
            self:Disable()
            title:SetText(label .. " |cff888888(not in this game version)|r")
            return
        end
        now = math.max(minV, math.min(maxV, now))
        updating = true
        self:SetValue(now)
        updating = false
        value:SetText(fmt(now))
    end
    widgets[#widgets + 1] = sl
    return sl
end

local function button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function build()
    panel = CreateFrame("Frame", "ExtraGraphicSettingsPanel", UIParent)
    panel.name = NAME
    panel:Hide()
    -- (older versions of the options window ask a page for these)
    panel.OnCommit, panel.OnDefault, panel.OnRefresh = function() end, function() end, function() end

    local head = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    head:SetPoint("TOPLEFT", 16, -14)
    head:SetText(NAME .. ": extra graphics settings")
    local sub = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 16, -36)
    sub:SetPoint("RIGHT", -24, 0)
    sub:SetJustifyH("LEFT")
    sub:SetText("Ticked = the tweak is on, and is set again at every login. Unticked = back to what it was before. Hover a line to see the console command behind it.")

    local allOn = button(panel, "All tweaks on", 120, function()
        for _, g in ipairs(GROUPS) do for _, t in ipairs(g[2]) do switch(t, true, true) end end
        restartSound(); refresh()
    end)
    allOn:SetPoint("TOPLEFT", 16, -66)
    local allOff = button(panel, "All tweaks off", 120, function()
        for _, g in ipairs(GROUPS) do for _, t in ipairs(g[2]) do switch(t, false, true) end end
        restartSound(); refresh()
    end)
    allOff:SetPoint("LEFT", allOn, "RIGHT", 8, 0)

    local sf = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 10, -96)
    sf:SetPoint("BOTTOMRIGHT", -30, 10)
    local c = CreateFrame("Frame", nil, sf)
    c:SetSize(600, 10)
    sf:SetScrollChild(c)

    local y = -2
    local function header(text)
        y = y - 6
        local h = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        h:SetPoint("TOPLEFT", 6, y)
        h:SetText(text)
        y = y - 20
    end
    -- Console commands this game version doesn't have are left out (typing them does nothing
    -- either): only what can really be switched gets a line.
    local function existing(list)
        local out = {}
        for _, t in ipairs(list) do if get(t[1]) ~= nil then out[#out + 1] = t end end
        return out
    end
    -- two columns of tick boxes
    local function checks(list)
        for i, t in ipairs(list) do
            local col = (i - 1) % 2
            makeCheck(c, t, 6 + col * 290, y)
            if col == 1 or i == #list then y = y - 26 end
        end
    end

    header("Against flicker")
    local note = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", 10, y)
    note:SetWidth(570)
    note:SetJustifyH("LEFT")
    note:SetText("Sharpening makes shimmer on grass, leaves and fine edges stand out, and a jumpy frame rate makes some screens pulse. Try from the top: lower the strength, steady the frame rate, then smooth the edges.")
    y = y - 34
    local col = 0
    for _, sl in ipairs(SLIDERS) do
        if get(sl[1]) ~= nil then
            makeSlider(c, sl, 6 + col * 290, y, 270)
            col = col + 1
        end
    end
    if col > 0 then y = y - 44 end
    checks(existing(FLICKER))

    for _, g in ipairs(GROUPS) do
        local list = existing(g[2])
        if #list > 0 then
            header(g[1])
            checks(list)
        end
    end
    c:SetHeight(-y + 10)
    panel:SetScript("OnShow", refresh)

    -- inside Emberwake: no entry of its own under Options > AddOns (the Emberwake page has a
    -- button for it); the page opens in its own window instead
    if rawget(_G, "Emberwake_SettingsCategory") then
        local ok, w = pcall(CreateFrame, "Frame", "EmberwakeGraphicsWindow", UIParent, "BasicFrameTemplateWithInset")
        if ok and w then
            w:SetSize(660, 600)
            w:SetPoint("CENTER")
            w:SetFrameStrata("DIALOG")
            w:SetMovable(true); w:EnableMouse(true); w:RegisterForDrag("LeftButton")
            w:SetScript("OnDragStart", w.StartMoving)
            w:SetScript("OnDragStop", w.StopMovingOrSizing)
            local title = w.TitleText or w.title
            if type(title) == "table" and title.SetText then title:SetText(NAME .. ": extra graphics settings") end
            if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "EmberwakeGraphicsWindow") end   -- Escape closes it
            panel:SetParent(w)
            panel:ClearAllPoints()
            panel:SetPoint("TOPLEFT", 4, -22)
            panel:SetPoint("BOTTOMRIGHT", -4, 4)
            panel:Show()
            w:Hide()
            win = w
            return
        end
    end
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, NAME)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

function ExtraGraphicSettings_Open()
    if not panel then return end
    if InCombatLockdown and InCombatLockdown() then
        Print("the options window can't be opened in combat. Try again afterwards.")
        return
    end
    if win then
        if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() then
            if not pcall(HideUIPanel, SettingsPanel) then pcall(SettingsPanel.Hide, SettingsPanel) end
        end
        if win:IsShown() then win:Hide() else win:Show() end
        return
    end
    if category and Settings and Settings.OpenToCategory then
        local id = (type(category) == "table" and category.GetID and category:GetID()) or category
        if pcall(Settings.OpenToCategory, id) then return end
    end
    if InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
        return
    end
    Print("open Game Menu > Options > AddOns > " .. NAME .. ".")
end

---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        ExtraGraphicSettingsDB = type(ExtraGraphicSettingsDB) == "table" and ExtraGraphicSettingsDB or {}
        db = ExtraGraphicSettingsDB
        db.on = type(db.on) == "table" and db.on or {}
        db.orig = type(db.orig) == "table" and db.orig or {}
        db.values = type(db.values) == "table" and db.values or {}
        local ok, err = pcall(build)
        if not ok then Print("could not build its options page: " .. tostring(err)) end
    elseif event == "PLAYER_LOGIN" and db then
        if not db.adopted then
            -- first time: whatever is already set (typed in by hand earlier) counts as switched
            -- on, so it is kept from now on
            db.adopted = true
            for _, t in ipairs(ALL) do if isOn(t) then db.on[t[1]] = true end end
        end
        applySaved()
    end
end)

SLASH_EXTRAGRAPHICSETTINGS1 = "/egs"
SLASH_EXTRAGRAPHICSETTINGS2 = "/extragraphics"
SlashCmdList.EXTRAGRAPHICSETTINGS = function() ExtraGraphicSettings_Open() end

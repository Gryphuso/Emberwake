-- QuestReady: the other addons' quest markers
--   * Questie: its "available quest" icons are switched off once (its objective and turn-in icons stay)
--   * Forever Quest Pins: its start markers are switched off (/fqp off)
--   * Completao: the bouncing pin it puts on the world map is made small and still (always); its Focused
--     Quest window is hidden
-- What was changed is remembered, and put back when the option is unticked or with
-- "Restore other addons" in the settings.

local ADDON, ns = ...

---------------------------------------------------------------------------
-- Questie
---------------------------------------------------------------------------
-- Sets Questie up to work alongside QuestReady, at the moment it is called (the button in the
-- settings, and once on first use). Nothing is enforced afterwards: Questie's settings stay the
-- player's to change, until the button is pressed again.
--   * Questie's "available quest" icons off (also the ones for quests from item drops):
--     QuestReady draws those.
--   * With QuestReady's tracker option on: Questie's own tracker off, because it hides the
--     game's tracker. Questie reloads the UI for that, so it is asked first.
-- Returns a list of what was changed.
function ns.SetupQuestie(quiet)
    if not (Questie and Questie.db and Questie.db.profile) then
        if not quiet then ns.Print("Questie isn't loaded.") end
        return {}
    end
    local p, saved, changed = Questie.db.profile, ns.db.restore, {}
    if p.enableAvailable or p.enableAvailableItems then
        if saved.questieAvailable == nil then
            saved.questieAvailable = p.enableAvailable and true or false
            saved.questieItems = p.enableAvailableItems and true or false
        end
        p.enableAvailable, p.enableAvailableItems = false, false
        if ns.QQuest then pcall(ns.QQuest.ToggleAvailableQuests, false) end
        changed[#changed + 1] = "Questie's available-quest icons are off (Emberwake shows those)"
    end
    ns.db.questieSetupDone = true
    local trackerPending = ns.db.trackerMode and p.trackerEnabled ~= false
    if not quiet then
        if #changed == 0 and not trackerPending then
            ns.Print("Questie is already set up for Emberwake.")
        end
        for _, line in ipairs(changed) do ns.Print(line .. ".") end
    end
    if trackerPending and ns.AskQuestieTrackerOff then ns.AskQuestieTrackerOff() end
    return changed
end

function ns.QuestieTrackerOn()
    return Questie and Questie.db and Questie.db.profile and Questie.db.profile.trackerEnabled ~= false or false
end

-- Switches Questie's own tracker off. Questie needs a UI reload for that.
function ns.QuestieTrackerOff()
    if not (Questie and Questie.db and Questie.db.profile) then return end
    if ns.db.restore.questieTracker == nil then ns.db.restore.questieTracker = true end
    Questie.db.profile.trackerEnabled = false
    if Questie.db.char then
        Questie.db.char.TrackedQuests = {}
        Questie.db.char.AutoUntrackedQuests = {}
    end
    ReloadUI()
end

function ns.RestoreQuestie()
    if not (Questie and Questie.db and Questie.db.profile) then return false end
    local p, saved = Questie.db.profile, ns.db.restore
    if saved.questieAvailable ~= nil then
        p.enableAvailable, p.enableAvailableItems = saved.questieAvailable, saved.questieItems
        saved.questieAvailable, saved.questieItems = nil, nil
        if ns.QQuest then pcall(ns.QQuest.ToggleAvailableQuests, p.enableAvailable) end
    end
    local needsReload = false
    if saved.questieTracker then
        saved.questieTracker = nil
        p.trackerEnabled = true
        needsReload = true
    end
    return needsReload
end

---------------------------------------------------------------------------
-- Forever Quest Pins
---------------------------------------------------------------------------
local function fqp(arg)
    local fn = SlashCmdList and SlashCmdList.FOREVERQUESTPINS
    if not fn then return false end
    -- keep its "Pins disabled." chat line quiet
    local old = getprinthandler and getprinthandler()
    if old and setprinthandler then setprinthandler(function() end) end
    local ok = pcall(fn, arg)
    if old and setprinthandler then setprinthandler(old) end
    return ok
end

function ns.ApplyFQP(fromUser)
    if ns.db.hideFQP then
        if fqp("off") then ns.db.restore.fqp = true end
    elseif fromUser and ns.db.restore.fqp then
        fqp("on")
        ns.db.restore.fqp = nil
    end
end

---------------------------------------------------------------------------
-- Completao's map pin
---------------------------------------------------------------------------
-- Completao keeps the pin private, so it is recognised: by its texture (the addon's own icon)
-- or by its build: a 1x1 holder in the DIALOG strata with one 44x44 child that has two textures
-- and a bounce animation.
local checked = setmetatable({}, { __mode = "k" })
local hidden  = setmetatable({}, { __mode = "k" })
local foundBy

local function hasCompletaoTexture(frame)
    for _, r in ipairs({ frame:GetRegions() }) do
        if r.GetTexture then
            local t = r:GetTexture()
            if type(t) == "string" and t:lower():find("completao", 1, true) then return true end
            local p = r.GetTextureFilePath and r:GetTextureFilePath()
            if type(p) == "string" and p:lower():find("completao", 1, true) then return true end
        end
    end
    return false
end

local function looksLikeCompletaoPin(f, kid)
    if f:GetFrameStrata() ~= "DIALOG" then return false end
    local w, h = f:GetSize()
    if math.abs(w - 1) > 0.01 or math.abs(h - 1) > 0.01 then return false end
    local kw, kh = kid:GetSize()
    if math.abs(kw - 44) > 0.5 or math.abs(kh - 44) > 0.5 then return false end
    if select("#", kid:GetRegions()) ~= 2 then return false end
    return kid.GetAnimationGroups and select("#", kid:GetAnimationGroups()) >= 1 or false
end

local function isCompletaoPin(f)
    if checked[f] ~= nil then return checked[f] end
    if f.questReady or f.questReadyGlow then checked[f] = false return false end
    local kids = { f:GetChildren() }
    if #kids == 0 then return false end      -- not built yet: look again later
    local res = false
    if #kids == 1 then
        if hasCompletaoTexture(kids[1]) then res = true; foundBy = "texture"
        elseif looksLikeCompletaoPin(f, kids[1]) then res = true; foundBy = "shape" end
    end
    checked[f] = res
    return res
end

local function canvas()
    if not WorldMapFrame then return nil end
    return (WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas())
        or (WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child)
end

-- Sven (2.89): Completao's pin is kept (it shows where a step you click in Completao's chain is), but small
-- and still: about half its size and without the bounce. Only its look is changed, never its place or data.
local SMALL, BIG, ICON_SMALL, ICON_BIG = 24, 44, 12, 22
local function iconOf(kid)
    for _, r in ipairs({ kid:GetRegions() }) do
        if r.GetDrawLayer and r:GetDrawLayer() == "OVERLAY" then return r end
    end
end

local function setLook(f, small)
    local kid = select(1, f:GetChildren())
    if not kid then return end
    local size = small and SMALL or BIG
    kid:SetSize(size, size)
    local icon = iconOf(kid)
    if icon then
        local isz = small and ICON_SMALL or ICON_BIG
        icon:SetSize(isz, isz)
        icon:ClearAllPoints()
        icon:SetPoint("CENTER", kid, "TOP", 0, -math.floor(size * 18 / 44 + 0.5))
    end
    if kid.GetAnimationGroups then
        for _, ag in ipairs({ kid:GetAnimationGroups() }) do
            if small then ag:Stop() elseif not ag:IsPlaying() then ag:Play() end
        end
    end
end

local function scan()
    if not (ns.db and ns.db.hideCompletaoPin) then return end
    local cv = canvas()
    if not cv then return end
    for _, f in ipairs({ cv:GetChildren() }) do
        if not hidden[f] and isCompletaoPin(f) then
            hidden[f] = true
            setLook(f, true)
            local kid = select(1, f:GetChildren())
            if kid and kid.GetAnimationGroups then
                for _, ag in ipairs({ kid:GetAnimationGroups() }) do
                    hooksecurefunc(ag, "Play", function(self)
                        if ns.db.hideCompletaoPin then self:Stop() end
                    end)
                end
            end
        end
    end
end

function ns.CompletaoPinInfo()
    if not ns.IsLoaded("Completao") then return "Completao not loaded" end
    local n = 0
    for _ in pairs(hidden) do n = n + 1 end
    if n == 0 then return "not seen yet (it is created the first time Completao marks a spot)" end
    return ("small and still, recognised by its %s"):format(foundBy or "?")
end

-- Emberwake's own quest chains run (2.90; only when Completao isn't loaded)
function ns.ChainsActive()
    local api = rawget(_G, "EmberwakeChainsAPI")
    return type(api) == "table"
end

-- Completao's pin, or the quest chains' own small pin (2.90), is on the world map now
function ns.CompletaoPinShown()
    local api = rawget(_G, "EmberwakeChainsAPI")
    if type(api) == "table" and type(api.PinShown) == "function" then
        local ok, shown = pcall(api.PinShown)
        if ok and shown then return true end
    end
    for f in pairs(hidden) do
        if f:IsShown() and (f:GetAlpha() or 0) > 0 then return true end
    end
    return false
end

function ns.ApplyCompletaoPin()
    if ns.db.hideCompletaoPin then
        scan()
    else
        for f in pairs(hidden) do setLook(f, false) end
    end
end

function ns.HookCompletaoPin()
    if not ns.IsLoaded("Completao") then return end
    -- Sven (2.88/2.89): Completao's pin is always made small and still (no option). Its waypoint and arrow
    -- stay. Only "Restore other addons" gives it its own look back, until the next /reload.
    ns.db.hideCompletaoPin = true
    local ticker
    local protectedScan = ns.Protect("completaoPin", scan)
    WorldMapFrame:HookScript("OnShow", function()
        protectedScan()
        if ticker then ticker:Cancel() end
        ticker = C_Timer.NewTicker(0.3, protectedScan)
    end)
    WorldMapFrame:HookScript("OnHide", function()
        if ticker then ticker:Cancel(); ticker = nil end
    end)
end

---------------------------------------------------------------------------
-- Completao's "Focused Quest" window
---------------------------------------------------------------------------
-- The small window with the focused quest's next step. Only the window is hidden: Completao
-- keeps focusing quests and setting the waypoint, which is what marks the spot on the map.
local focusHooked = false
function ns.ApplyCompletaoFocus()
    -- the window of the quest chains that run: Emberwake's own (2.90) or Completao's
    local frame = (ns.ChainsActive() and rawget(_G, "EmberwakeChainsFocusFrame")) or rawget(_G, "CompletaoFocusFrame")
    if type(frame) ~= "table" or not frame.Hide then return false end
    if focusHooked ~= frame then
        focusHooked = frame
        hooksecurefunc(frame, "Show", function(self)
            if ns.db.hideCompletaoFocus then self:Hide() end
        end)
    end
    if ns.db.hideCompletaoFocus then
        frame:Hide()
    elseif ns.completaoFocusHidden then
        frame:Show()     -- Completao hides it again itself if there is nothing to show
    end
    ns.completaoFocusHidden = ns.db.hideCompletaoFocus and true or false
    return true
end

function ns.HookCompletaoFocus()
    if not (ns.IsLoaded("Completao") or ns.ChainsActive()) then return end
    -- the window is only made when Completao first needs it: look for it until it exists
    local ticker
    ticker = C_Timer.NewTicker(1, ns.Protect("completaoFocus", function()
        if ns.ApplyCompletaoFocus() and ticker then ticker:Cancel() end
    end))
end

---------------------------------------------------------------------------
function ns.ApplyIntegrationsOnLogin()
    -- first use: set Questie up once; after that only the button does
    if not ns.db.questieSetupDone then
        local changed = ns.SetupQuestie(true)
        if #changed > 0 then
            ns.Print("switched Questie's available-quest icons off, because Emberwake shows those. /emberwake restore puts them back.")
        end
    end
    ns.After(3, "fqp", function() ns.ApplyFQP(false) end)
    ns.HookCompletaoFocus()
end

-- Puts every other addon back the way it was (before removing QuestReady, for instance)
function ns.RestoreOtherAddons()
    local db = ns.db
    db.hideFQP, db.hideCompletaoPin, db.hideCompletaoFocus, db.glowTarget = false, false, false, false
    ns.ApplyCompletaoFocus()
    local trackerWasOn = db.trackerMode
    if trackerWasOn then
        db.trackerMode = false
        if ns.TrackerApplyMode then ns.TrackerApplyMode() end
    end
    local needsReload = ns.RestoreQuestie()
    ns.ApplyFQP(true)
    ns.ApplyCompletaoPin()
    ns.ApplyGlowSetting()
    ns.Print("Questie, Forever Quest Pins, Completao and TomTom show their own markers again.")
    if needsReload then ns.Print("Questie's own tracker is switched back on: type /reload for it to appear.") end
end

-- Minimap Game Ring
-- Draws the game's own round minimap ring (Blizzard's atlas from the player's own game files) around
-- the minimap while OpenMap - MiniMap is used with its Border set to "None". It does not change,
-- call into or copy anything of OpenMap - MiniMap: it only reads that addon's saved Border and Shape
-- choice to know when a ring is wanted, and places its own texture on its own frame centred on the
-- game's Minimap frame.
local ADDON, EW = ...
if EW and EW.OldAddonLoaded and EW.OldAddonLoaded("MinimapGameRing") then return end
local ns = {}
ns.VERSION = "1.2"

ns.ART = 1.278                                 -- the ring art is 1.278 map widths square (room round the ring)
ns.ATLAS = "UI-HUD-Minimap-Frame"              -- the game's ring, north fixed
ns.ATLAS_ROTATING = "UI-HUD-Minimap-Frame-Circle" -- the game's ring when "Rotate Minimap" is on
ns.OMM = "OpenMap_MiniMap"

local function Num(v)
    if issecretvalue and issecretvalue(v) then return nil end
    if type(v) == "number" and v == v and v > 0 and v < 10000 then return v end
    return nil
end

local function Loaded(name)
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if type(f) ~= "function" then return false end
    local ok, a, b = pcall(f, name)
    if not ok then return false end
    return a and true or (b and true) or false
end

local function Str(v)
    if issecretvalue and issecretvalue(v) then return nil end
    if type(v) == "string" then return v end
    return nil
end

-- the settings OpenMap - MiniMap uses for this character: a character can have its own
-- ("char" -> "Name-Realm" with "own" set), otherwise the shared ones ("profile")
local function Profile()
    local db = rawget(_G, "OpenMapMiniMapDB")
    if type(db) ~= "table" then return nil end
    if type(db.char) == "table" then
        local okN, name = pcall(UnitName, "player")
        local okR, realm = pcall(GetRealmName)
        name, realm = okN and Str(name), okR and Str(realm)
        local char = name and realm and db.char[name .. "-" .. realm]
        if type(char) == "table" and char.own and type(char.profile) == "table" then return char.profile end
    end
    if type(db.profile) == "table" then return db.profile end
    return nil
end

-- why no ring is drawn, or nil when it should be
function ns.Why()
    if not ns.db or ns.db.enabled == false then return "off (/gamering)" end
    if not Loaded(ns.OMM) then return "OpenMap - MiniMap not loaded (the game shows its own ring)" end
    local p = Profile()
    if not p then return "OpenMap - MiniMap settings not found" end
    if p.enabled == false then return "OpenMap - MiniMap is switched off" end
    if p.shape ~= nil and p.shape ~= "round" then return "minimap is not round" end
    if p.border ~= "none" then return "OpenMap - MiniMap Border is not None" end
    if type(Minimap) ~= "table" then return "no minimap" end
    return nil
end

local function Rotating()
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    if type(get) ~= "function" then return false end
    local ok, v = pcall(get, "rotateMinimap")
    return ok and (v == "1" or v == 1 or v == true)
end

-- The ring hangs on the minimap's holder, not on the Minimap itself: OpenMap - MiniMap fades the
-- Minimap (and every frame on it) with its terrain detail, which would fade the ring away too.
local function Holder()
    local ok, p = pcall(Minimap.GetParent, Minimap)
    if ok and type(p) == "table" and p.GetObjectType then return p end
    return UIParent
end

local function Build()
    if ns.frame then return ns.frame end
    local f = CreateFrame("Frame", "MinimapGameRingFrame", Holder())
    f:SetPoint("CENTER", Minimap, "CENTER", 0, 0)
    if f.SetIgnoreParentAlpha then pcall(f.SetIgnoreParentAlpha, f, true) end
    f:EnableMouse(false)
    local t = f:CreateTexture(nil, "OVERLAY")
    t:SetAllPoints(f)
    f.tex = t
    ns.frame = f
    return f
end

function ns.Update()
    local why = ns.Why()
    if ns.db then ns.db.state = why or "ring shown" end -- kept in the saved file, to see what happened
    if why then
        if ns.frame then ns.frame:Hide() end
        return false
    end
    local w = Num(Minimap:GetWidth())
    if not w then
        if ns.db then ns.db.state = "minimap width unknown" end
        return false
    end
    local f = Build()
    local atlas = Rotating() and ns.ATLAS_ROTATING or ns.ATLAS
    if f.atlas ~= atlas then
        local ok = pcall(f.tex.SetAtlas, f.tex, atlas)
        if not ok then
            f:Hide()
            if ns.db then ns.db.state = "ring art not found: " .. atlas end
            return false
        end
        f.atlas = atlas
    end
    local size = w * ns.ART
    if f.size ~= size then f:SetSize(size, size); f.size = size end
    -- just over the minimap and what OpenMap - MiniMap puts round it (its edge sits at +2)
    local okS, strata = pcall(Minimap.GetFrameStrata, Minimap)
    if okS and type(strata) == "string" and f.strata ~= strata then pcall(f.SetFrameStrata, f, strata); f.strata = strata end
    local lvl = (Num(Minimap:GetFrameLevel()) or 1) + 3
    if f.level ~= lvl then pcall(f.SetFrameLevel, f, lvl); f.level = lvl end
    local okV, vis = pcall(Minimap.IsVisible, Minimap)
    if okV and vis == false then
        f:Hide()
        if ns.db then ns.db.state = "minimap hidden" end
        return false
    end
    f:Show()
    return true
end

local function Hint()
    if not ns.db or ns.db.hinted or ns.db.enabled == false then return end
    if not Loaded(ns.OMM) then return end
    local p = Profile()
    if p and (p.shape == nil or p.shape == "round") and p.border ~= "none" then
        ns.db.hinted = true
        print("|cffff9933Emberwake|r: to see the game's own minimap ring, set Border to None in OpenMap - MiniMap (/omm). Type /gamering to switch the ring off.")
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON then return end
        if type(MinimapGameRingDB) ~= "table" then MinimapGameRingDB = {} end
        ns.db = MinimapGameRingDB
        return
    end
    -- PLAYER_LOGIN
    if not ns.db then
        if type(MinimapGameRingDB) ~= "table" then MinimapGameRingDB = {} end
        ns.db = MinimapGameRingDB
    end
    if type(Minimap) == "table" and Minimap.HookScript then
        pcall(Minimap.HookScript, Minimap, "OnSizeChanged", function() ns.Update() end)
        pcall(Minimap.HookScript, Minimap, "OnShow", function() ns.Update() end)
        pcall(Minimap.HookScript, Minimap, "OnHide", function() if ns.frame then ns.frame:Hide() end end)
    end
    pcall(ns.Update)
    -- Border, shape and "Rotate Minimap" can change in their own menus: look again every second
    if C_Timer and C_Timer.NewTicker then
        ns.ticker = C_Timer.NewTicker(1, function() pcall(ns.Update) end)
    end
    if C_Timer and C_Timer.After then C_Timer.After(5, function() pcall(Hint) end) end
end)

-- its row on the Map & markers page of Emberwake's settings
if EW and EW.Options then
    EW.Options.Add("map", "Minimap", { kind = "check", id = "ring.enabled", label = "The game's round minimap ring",
        tip = "The game's own round edge around the minimap, for when OpenMap - MiniMap has its Border set to None.",
        get = function() return ns.db ~= nil and ns.db.enabled ~= false end,
        set = function(on) if ns.db then ns.db.enabled = on and true or false; pcall(ns.Update) end end })
    EW.Options.Add("map", "Minimap", { kind = "note", id = "ring.state", indent = true, color = { 0.6, 0.6, 0.6 },
        text = function()
            if not ns.db or ns.db.enabled == false then return "Ring: off." end
            local why = ns.Why()
            return why and ("No ring now: " .. why .. ".") or "Ring shown."
        end })
end

SLASH_MINIMAPGAMERING1 = "/gamering"
SlashCmdList.MINIMAPGAMERING = function()
    if not ns.db then return end
    ns.db.enabled = (ns.db.enabled == false)
    pcall(ns.Update)
    local why = ns.Why()
    print("|cffff9933Emberwake|r: minimap ring: " .. (ns.db.enabled and "on" or "off")
        .. (ns.db.enabled and (why and (" - no ring now: " .. why) or " - ring shown") or ""))
end

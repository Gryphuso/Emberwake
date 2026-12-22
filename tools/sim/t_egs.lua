dofile(SIM .. "/mock.lua")
FAILS = 0
local function check(c, m) if not c then FAILS = FAILS + 1; print("  FAIL: " .. m) end end
RESET()
CVARS = { groundEffectDensity = "256", groundEffectDist = "320", lodObjectFadeScale_ = nil, shadowTextureSize = "2048", shadowSoft = "1",
    ResampleAlwaysSharpen = "1", ResampleSharpness = "0.1", renderScale = "1", useMaxFPS = "0", maxFPS = "141", vsync = "1",
    Sound_NumChannels = "64", gamma = "1", weatherDensity = "3" }
local DEF = { groundEffectDensity = "64", groundEffectDist = "200", shadowTextureSize = "1024", shadowSoft = "0", ResampleAlwaysSharpen = "0",
    renderScale = "1", useMaxFPS = "0", vsync = "0", Sound_NumChannels = "64", gamma = "1", weatherDensity = "1" }
C_CVar.GetCVarDefault = function(n) return DEF[n] end
local REG, OPENED = {}, nil
Settings = { RegisterCanvasLayoutCategory = function(p, n) return { GetID = function() return n end, panel = p } end,
    RegisterAddOnCategory = function(c) REG[#REG + 1] = c end, OpenToCategory = function(id) OPENED = id end }
Sound_GameSystem_RestartSoundSystem = function() SOUND_RESTARTS = (SOUND_RESTARTS or 0) + 1 end
-- (1.5.37) the switches are rows in Emberwake's settings window: load that first, with the same namespace
local EW
local function load()
    EW = {}
    assert(loadfile(ROOT .. "/Settings/Options.lua"))("Emberwake", EW)
    assert(loadfile(ROOT .. "/ExtraGraphicSettings/ExtraGraphicSettings.lua"))("Emberwake", EW)
end
-- a row's control (checkbox or slider), with its page open
local function ctrl(id)
    for _, p in ipairs(EW.Options.PAGES) do for _, sc in ipairs(p.sections) do for _, d in ipairs(sc.defs) do
        if d.id == id then EW.Options.Open(d.page) local r = EW.Options.Find(id) return r and r.control, r end
    end end end
end
load()
FIRE("ADDON_LOADED", "Emberwake"); FIRE("PLAYER_LOGIN")
local db = ExtraGraphicSettingsDB
check(#REG == 0 and rawget(_G, "ExtraGraphicSettingsPanel") == nil, "no page of its own any more: rows in Emberwake's settings")
check(CVAR_WRITES == 0, "login changes nothing the first time")
check(db.on.groundEffectDensity and db.on.ResampleAlwaysSharpen and db.on.shadowSoft and not db.on.groundEffectDist and not db.on.shadowTextureSize, "what was typed in by hand counts as on")
SlashCmdList.EXTRAGRAPHICSETTINGS("")
check(EW.Options.IsShown() and EW.Options.Current() == "graphics", "/egs opens the Graphics page of Emberwake's settings")
local by, sliders, n = {}, {}, 0
for _, pid in ipairs({ "graphics", "sound" }) do
    EW.Options.Open(pid)
    for _, p in ipairs(EW.Options.PAGES) do if p.id == pid then
        for _, it in ipairs(p.items) do
            local d = it.def
            if d and it.frame:IsShown() and d.id and d.id:find("^egs%.") then
                if d.kind == "check" and d.id ~= "egs.fishLoud" then by[d.id:sub(5)] = it.frame.control; n = n + 1 end
                if d.kind == "slider" and d.id ~= "egs.fishVolume" then sliders[#sliders + 1] = it.frame.control end
            end
        end
    end end
end
check(n == 11 and #sliders == 2, "only what this game has gets a line: " .. n .. " " .. #sliders)
check(by.groundEffectDensity:GetChecked() and not by.groundEffectDist:GetChecked(), "ticks show what the game has")
check(by.physicsLevel == nil and by.MSAAAlphaTest == nil, "a command the game doesn't have gets no line")
check(by.Sound_NumChannels ~= nil and by.vsync ~= nil, "sound tweaks on the Sound page, flicker ones on the Graphics page")
local function click(name, on) local b = by[name]; b:SetChecked(on); b._scripts.OnClick(b) end
EW.Options.Open("graphics")
click("groundEffectDist", true)
check(CVARS.groundEffectDist == "500" and db.orig.groundEffectDist == "320" and db.on.groundEffectDist, "on: value set, old one remembered")
click("groundEffectDist", false)
check(CVARS.groundEffectDist == "320" and not db.on.groundEffectDist, "off: old value back")
click("groundEffectDensity", false)
check(CVARS.groundEffectDensity == "64", "off without a remembered value: the game's default")
click("groundEffectDensity", true); click("groundEffectDensity", false)
check(CVARS.groundEffectDensity == "64", "on and off again: back to where it was")
click("renderScale", false)
check(CVARS.renderScale == "1" and by.renderScale:GetChecked(), "default equals the tweak: stays ticked")
click("Sound_NumChannels", true)
check(CVARS.Sound_NumChannels == "128" and SOUND_RESTARTS == 1, "sound tweak restarts the sound system")
sliders[1]:SetValue(0.2)
check(math.abs(tonumber(CVARS.ResampleSharpness) - 0.2) < 1e-6 and math.abs(db.values.ResampleSharpness - 0.2) < 1e-6, "strength slider")
click("useMaxFPS", true)
check(CVARS.useMaxFPS == "1", "frame-rate limit on")
click("shadowTextureSize", true)
-- next login: the game lost two of them
CVARS.shadowTextureSize = "2048"; CVARS.ResampleSharpness = "0"; CVARS.groundEffectDist = "320"
FIRE("PLAYER_LOGIN")
check(CVARS.shadowTextureSize == "4096" and tonumber(CVARS.ResampleSharpness) == 0.2, "put back at login")
check(CVARS.groundEffectDist == "320", "what is off is left alone")
click("shadowTextureSize", false)
check(CVARS.shadowTextureSize == "2048", "and off still gives the original back")
-- all on / all off
for _, f in ipairs(FRAMES) do if f._kind == "Button" and f._text == "All tweaks on" then
    f._scripts.OnClick(f)
    check(CVARS.groundEffectDist ~= "500" and f._text ~= "All tweaks on", "(1.5.52) the first click on \"All tweaks on\" only asks")
    ADVANCE(8)
    check(f._text == "All tweaks on", "no second click: the button is itself again")
    f._scripts.OnClick(f); check(CVARS.groundEffectDist ~= "500", "and asks again")
    f._scripts.OnClick(f)
    check(f._text == "All tweaks on", "the second click does it")
end end
check(CVARS.groundEffectDist == "500" and CVARS.gamma == "1.3" and CVARS.vsync == "1", "all on")
for _, f in ipairs(FRAMES) do if f._kind == "Button" and f._text == "All tweaks off" then f._scripts.OnClick(f) end end
check(CVARS.groundEffectDist == "320" and CVARS.gamma == "1" and CVARS.ResampleAlwaysSharpen == "0" and CVARS.useMaxFPS == "1", "all off: tweaks back, flicker settings untouched")
check(#ERRORS_THROWN == 0, "no errors")
-- (1.5.52) the sliders can be let go
do
    print("== (1.5.52) sharpening strength and frame rate can be left to the game again")
    local r = EW.Options.Find("egs.release")
    EW.Options.Open("graphics")
    check(r and r:IsShown(), "with a slider moved, the button to let go is there")
    db.values, db.orig.maxFPS, db.orig.ResampleSharpness = {}, nil, nil
    CVARS.maxFPS, CVARS.ResampleSharpness = "100", "0.3"
    local s1 = ctrl("egs.maxFPS")
    s1:SetValue(141)
    check(CVARS.maxFPS == "141" and db.values.maxFPS == 141 and db.orig.maxFPS == "100", "slider: value kept, the old one remembered")
    s1:SetValue(150)
    check(db.orig.maxFPS == "100", "moved again: still the first one")
    CVARS.maxFPS = "60"; FIRE("PLAYER_LOGIN")
    check(CVARS.maxFPS == "150", "set again at login")
    r.buttons[1]._scripts.OnClick(r.buttons[1])
    check(CVARS.maxFPS == "100" and db.values.maxFPS == nil and not r:IsShown(), "let go: the old value is back and the button is gone")
    CVARS.maxFPS = "60"; FIRE("PLAYER_LOGIN")
    check(CVARS.maxFPS == "60", "and login leaves it alone")
    -- changed in the game's own options while playing
    s1:SetValue(141); CVARS.maxFPS = "200"
    FIRE("PLAYER_LOGOUT"); FIRE("PLAYER_LOGIN")
    check(CVARS.maxFPS == "200" and db.values.maxFPS == nil, "changed in the game's options: that one stays")
    -- a value from before 1.5.52 (nothing remembered) stays as it is
    db.values.maxFPS = 200; EW.Options.Open("graphics")
    r.buttons[1]._scripts.OnClick(r.buttons[1])
    check(CVARS.maxFPS == "200" and db.values.maxFPS == nil, "nothing remembered: the value stays, only not set any more")
    check(#ERRORS_THROWN == 0, "no errors")
end
-- (Emberwake 1.5.26) world map tint: a multiply layer over the map's art, off by default
do
    local function section(name) print("== " .. name) end
    section("world map tint like the minimap (Emberwake 1.5.26)")
    RESET()
    ExtraGraphicSettingsDB = nil
    local MENU_TOGGLES, CALLBACKS, MENU_REFRESHES = {}, {}, 0
    local STITCHED = true
    OpenMapAPI = { IsStitched = function() return STITCHED end, ArtTopLevel = function() return 2080 end,
        RegisterMenuToggle = function(owner, spec) MENU_TOGGLES[#MENU_TOGGLES + 1] = { owner = owner, spec = spec } end,
        RefreshMenuToggles = function() MENU_REFRESHES = MENU_REFRESHES + 1 end,
        RegisterCallback = function(owner, event, fn) CALLBACKS[event] = fn end }
    local MAPTYPE = { [1453] = 3, [1581] = 4 }   -- a zone, a dungeon
    WorldMapFrame._mapID = 1453
    function WorldMapFrame:GetMapID() return self._mapID end
    C_Map = C_Map or {}
    local oldInfo = C_Map.GetMapInfo
    C_Map.GetMapInfo = function(id) return { mapID = id, mapType = MAPTYPE[id] or 3 } end
    Settings = { RegisterCanvasLayoutCategory = function(p, n) return { GetID = function() return n end, panel = p } end,
        RegisterAddOnCategory = function() end, OpenToCategory = function() end }
    load()
    FIRE("ADDON_LOADED", "Emberwake"); FIRE("PLAYER_LOGIN")
    local db = ExtraGraphicSettingsDB
    local T = EmberwakeMapTint
    check(type(T) == "table" and not db.mapTint, "tint is off by default")
    WorldMapFrame:Show()
    check(not T.State().shown, "off: the map opens untinted")
    WorldMapFrame:Hide()
    check(#MENU_TOGGLES == 1 and MENU_TOGGLES[1].owner == "Emberwake" and MENU_TOGGLES[1].spec.tab == "look"
        and MENU_TOGGLES[1].spec.get() == false, "a switch in OpenMap's menu (Look tab), unticked")
    check(CALLBACKS.OpenMap_StitchedChanged ~= nil, "follows OpenMap switching between its map and the game's")
    local cb, sl = ctrl("egs.mapTint"), ctrl("egs.mapTintPct")
    check(cb and sl and not cb:GetChecked() and sl:GetValue() == 70, "page: unticked box and a strength slider at 70%")
    cb:SetChecked(true); cb._scripts.OnClick(cb)
    check(db.mapTint == true and MENU_REFRESHES >= 1 and MENU_TOGGLES[1].spec.get() == true, "ticked: saved, OpenMap's switch follows")
    check(not T.State().shown, "map closed: nothing drawn")
    WorldMapFrame:Show()
    local st = T.State()
    check(st.shown and st.kind == "openmap" and st.level == 2076, "map open on OpenMap: layer just over its art (2076, art top 2080), under its names and icons")
    check(math.abs(st.r - 1) < 1e-9 and math.abs(st.g - 0.72) < 1e-9 and math.abs(st.b - 0.72) < 1e-9, "70%: red kept, some green and blue taken out")
    sl:SetValue(30)
    st = T.State()
    check(db.mapTintPct == 30 and math.abs(st.g - 0.88) < 1e-9, "strength 30%: subtler at once")
    sl:SetValue(3)
    check(db.mapTintPct == 10, "strength never below 10%")
    sl:SetValue(30)
    -- OpenMap hands over to the game's own map
    STITCHED = false
    WorldMapFrame.GetPinFrameLevelsManager = function() return { GetValidFrameLevel = function(_, k) return k == "PIN_FRAME_LEVEL_MAP_EXPLORATION" and 500 or 600 end } end
    CALLBACKS.OpenMap_StitchedChanged(false)
    st = T.State()
    check(st.shown and st.kind == "game" and st.level == 501, "the game's own map: over its art, under the pins")
    -- a dungeon's map stays as it is
    WorldMapFrame._mapID = 1581
    WorldMapFrame.OnMapChanged(WorldMapFrame)
    check(not T.State().shown, "a dungeon's map is not tinted")
    WorldMapFrame._mapID = 1453
    WorldMapFrame.OnMapChanged(WorldMapFrame)
    check(T.State().shown, "back on a zone: tinted again")
    WorldMapFrame:Hide()
    check(not T.State().shown, "map closed: layer hidden")
    -- switched off from OpenMap's menu
    WorldMapFrame:Show()
    MENU_TOGGLES[1].spec.set(false)
    check(not db.mapTint and not T.State().shown and not cb:GetChecked(), "off from OpenMap's menu: gone, page box unticked")
    MENU_TOGGLES[1].spec.set(true)
    WorldMapFrame:Hide()
    -- next login keeps it
    local saved = ExtraGraphicSettingsDB
    RESET()
    ExtraGraphicSettingsDB = saved
    WorldMapFrame._mapID = 1453
    function WorldMapFrame:GetMapID() return self._mapID end
    STITCHED = true
    load()
    FIRE("ADDON_LOADED", "Emberwake"); FIRE("PLAYER_LOGIN")
    WorldMapFrame:Show()
    st = EmberwakeMapTint.State()
    check(st.shown and math.abs(st.g - 0.88) < 1e-9, "after a reload: still on, still 30%")
    -- without OpenMap, without a map frame: nothing breaks
    RESET()
    OpenMapAPI = nil
    ExtraGraphicSettingsDB = { mapTint = true }
    WorldMapFrame = nil
    load()
    FIRE("ADDON_LOADED", "Emberwake"); FIRE("PLAYER_LOGIN")
    check(not EmberwakeMapTint.State().shown, "no world map frame at all: no layer, no error")
    C_Map.GetMapInfo = oldInfo
    check(#ERRORS_THROWN == 0, "no errors (tint)")
end
do
    print("== clear bite splash while fishing (Emberwake 1.5.27, 1.5.28: only effects louder, 1.5.29: volume slider, 1.5.30: back at once)")
    local function base() return { Sound_EnableAllSound = "1", Sound_EnableSFX = "1", Sound_MasterVolume = "0.5", Sound_SFXVolume = "0.4",
        Sound_MusicVolume = "0.6", Sound_AmbienceVolume = "0.5", Sound_DialogVolume = "1", Sound_EnableSoundWhenGameIsInBackground = "0", gamma = "1" } end
    RESET()
    OpenMapAPI = nil
    CVARS = base()
    C_Spell = { GetSpellName = function(id) if id == 7620 or id == 999001 then return "Fishing" end if id == 133 then return "Fireball" end end }
    ExtraGraphicSettingsDB = nil
    load()
    FIRE("ADDON_LOADED", "Emberwake"); FIRE("PLAYER_LOGIN")
    local db, F = ExtraGraphicSettingsDB, EmberwakeFishing
    local orig = base()
    local function asBefore() for k, v in pairs(orig) do if CVARS[k] ~= v then return false, k end end return true end
    local function n(k) return tonumber(CVARS[k]) end
    local function near(a, b) return a and math.abs(a - b) < 1e-3 end   -- (volumes are written with 4 decimals)
    check(asBefore() and CVAR_WRITES == 0, "login touches no sound setting")
    check(F.IsFishing(7620) and F.IsFishing(131474) and F.IsFishing(999001) and not F.IsFishing(133) and not F.IsFishing(nil), "fishing is recognised by its spell (id or name), nothing else")
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g1", 133)
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "party1", "g2", 7620)
    check(asBefore() and not F.State().active, "other channels (and other players fishing) change nothing")
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g3", 7620)
    check(n("Sound_MasterVolume") == 1 and n("Sound_SFXVolume") == 1 and CVARS.Sound_EnableSoundWhenGameIsInBackground == "1",
        "fishing: master and effects full (effects 0.2 -> 1 overall: five times louder), sound in the background")
    -- music, ambience, voices: master x channel the same as before
    check(near(n("Sound_MasterVolume") * n("Sound_MusicVolume"), 0.5 * 0.6) and near(n("Sound_AmbienceVolume"), 0.25)
        and near(n("Sound_DialogVolume"), 0.5), "music, ambience and voices sound exactly as loud as before")
    check(db.fishSaved and db.fishSaved.Sound_SFXVolume == "0.4" and db.fishSaved.Sound_EnableSFX == nil, "old values kept (only what was changed)")
    FIRE("UNIT_SPELLCAST_CHANNEL_STOP", "player", "g3", 7620)
    check(asBefore() and not F.State().active and db.fishSaved == nil, "the moment the cast ends (1.5.30): own volumes back, no delay")
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g4", 7620)
    check(near(n("Sound_MusicVolume"), 0.3) and n("Sound_SFXVolume") == 1, "next cast: loud again, music still as before")
    ADVANCE(12)
    check(n("Sound_SFXVolume") == 1, "still fishing after 12 s: still loud")
    FIRE("UNIT_SPELLCAST_CHANNEL_STOP", "player", "g4", 7620)
    check(asBefore() and not F.State().active and db.fishSaved == nil, "cast ended: own volumes back at once")
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g5", 7620)
    CVARS.Sound_MusicVolume = "0.2"
    FIRE("UNIT_SPELLCAST_CHANNEL_STOP", "player", "g5", 7620)
    ADVANCE(11)
    check(CVARS.Sound_MusicVolume == "0.2" and CVARS.Sound_SFXVolume == "0.4" and CVARS.Sound_MasterVolume == "0.5", "a volume changed by hand meanwhile is kept, the rest goes back")
    CVARS.Sound_MusicVolume = "0.6"
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g6", 7620)
    ADVANCE(50)
    check(asBefore() and not F.State().active, "a missed end of a cast: back to normal anyway")
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g7", 7620)
    FIRE("PLAYER_LOGOUT")
    check(asBefore() and db.fishSaved == nil, "logout or /reload while fishing: own volumes saved, not the fishing ones")
    -- master volume at 0 (all sound off on purpose): master and music left alone
    CVARS.Sound_MasterVolume = "0"
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g7b", 7620)
    check(CVARS.Sound_MasterVolume == "0" and CVARS.Sound_MusicVolume == "0.6", "master at 0: left at 0, music untouched")
    FIRE("PLAYER_LOGOUT")
    CVARS.Sound_MasterVolume = "0.5"
    -- crash while fishing: put right at the next login
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g8", 7620)
    local crashed = {}
    for k, v in pairs(CVARS) do crashed[k] = v end
    local saved = ExtraGraphicSettingsDB
    RESET()
    CVARS = crashed
    ExtraGraphicSettingsDB = saved
    load()
    FIRE("ADDON_LOADED", "Emberwake"); FIRE("PLAYER_LOGIN")
    db, F = ExtraGraphicSettingsDB, EmberwakeFishing
    check(asBefore() and db.fishSaved == nil, "after a crash while fishing: own volumes back at the next login")
    local cb = ctrl("egs.fishLoud")
    check(cb and cb:GetChecked(), "page: 'Clear bite splash while fishing', ticked by default")
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g9", 7620)
    check(CVARS.Sound_SFXVolume == "1", "on: loud")
    cb:SetChecked(false); cb._scripts.OnClick(cb)
    check(db.fishLoud == false and asBefore(), "switched off while fishing: own volumes back at once")
    FIRE("UNIT_SPELLCAST_CHANNEL_STOP", "player", "g9", 7620)
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g10", 7620)
    check(asBefore(), "off: fishing changes nothing")
    cb:SetChecked(true); cb._scripts.OnClick(cb)
    check(db.fishLoud == nil and CVARS.Sound_SFXVolume == "1", "switched on while fishing: loud at once")
    FIRE("UNIT_SPELLCAST_CHANNEL_STOP", "player", "g10", 7620)
    ADVANCE(11)
    check(asBefore(), "and back afterwards")
    -- the volume slider
    local sl = ctrl("egs.fishVolume")
    check(sl and sl:GetValue() == 100, "page: 'Effects volume while fishing' slider at 100%")
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g11", 7620)
    sl:SetValue(60)
    check(db.fishVolume == 60 and near(n("Sound_MasterVolume"), 0.6) and near(n("Sound_SFXVolume"), 1)
        and near(n("Sound_MusicVolume") * n("Sound_MasterVolume"), 0.3) and near(n("Sound_DialogVolume") * n("Sound_MasterVolume"), 0.5),
        "60% while fishing: effects at 60% overall at once, music and voices still as before")
    sl:SetValue(30)
    check(CVARS.Sound_MasterVolume == "0.5" and near(n("Sound_SFXVolume"), 0.6) and CVARS.Sound_MusicVolume == "0.6",
        "30% (below the master): only the effects volume changes, master and music stay as they are")
    sl:SetValue(2)
    check(db.fishVolume == 5, "never below 5%")
    sl:SetValue(80)
    FIRE("UNIT_SPELLCAST_CHANNEL_STOP", "player", "g11", 7620)
    ADVANCE(11)
    check(asBefore(), "after fishing: own volumes back, also after moving the slider")
    FIRE("UNIT_SPELLCAST_CHANNEL_START", "player", "g12", 7620)
    check(near(n("Sound_MasterVolume") * n("Sound_SFXVolume"), 0.8), "the next cast uses the chosen 80%")
    FIRE("PLAYER_LOGOUT")
    check(asBefore(), "and back at logout")
    C_Spell = nil
    GetSpellInfo = function(id) if id == 7620 then return "Fishing" end end
    issecretvalue = function(v) return v == 424242 end
    check(F.IsFishing(7620) and not F.IsFishing(424242), "older spell lookup works; a secret spell id is ignored")
    issecretvalue = nil; GetSpellInfo = nil
    check(#ERRORS_THROWN == 0, "no errors (fishing)")
end
local names = {}
for k in pairs(UNKNOWN_METHODS or {}) do names[#names + 1] = k end
table.sort(names); print("WIDGET METHODS CALLED: " .. table.concat(names, " "))
print("FAILS", FAILS)

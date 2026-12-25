---------------------------------------------------------------------------
-- Emberwake: the dungeon map when OpenMap's own is switched off
--
-- WoW Forever has no dungeon maps of its own; with OpenMap's "Dungeon maps inside dungeons" off, the one
-- you see is Leatrix Maps' ("Show dungeon maps"). That one shows only while the world map is on the map the
-- game opens for where you are, and OpenMap reopens the map on the view you left it at: another map, so you
-- got the world. This puts the game's map back underneath, as the map opens and as OpenMap's dungeon map is
-- switched off, and leaves it alone after that. The map is asked for with C_Map.OpenWorldMap, so the game
-- changes it itself; that isn't allowed in combat, so then it waits until the fight is over.
---------------------------------------------------------------------------
local ADDON, ns = ...

local waiting            -- the map was opened in a fight
local ownOn              -- OpenMap's dungeon map was on when last looked at
local hookedView

local function Usable(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v))
end

local function InDungeon()
    local ok, inside, kind = pcall(IsInInstance)
    return ok and Usable(inside) and Usable(kind) and inside and (kind == "party" or kind == "raid") or false
end

-- true when OpenMap shows its own map inside dungeons
local function OpenMapDungeonsOn()
    local db = rawget(_G, "OpenMapDB")
    local world = type(db) == "table" and db.worldmap
    return type(world) ~= "table" or (world.dungeonMaps ~= false and world.dungeonInside ~= false)
end

local function LeatrixDungeonsOn()
    local db = rawget(_G, "LeaMapsDB")
    return ns.IsLoaded("Leatrix_Maps") and type(db) == "table" and db.ShowDungeonMaps == "On"
end

-- A quest's details are up for the map that is showing: that map was asked for
local function QuestMapShown(mapID)
    local details = QuestMapFrame and QuestMapFrame.DetailsFrame
    return details and details.IsShown and details:IsShown() and details.questMapID == mapID
end

-- Puts the map of where you are under Leatrix Maps' dungeon map; returns true when it had to
function ns.ShowDungeonMapHere()
    waiting = nil
    if not (WorldMapFrame and WorldMapFrame:IsShown() and InDungeon()) then return false end
    if OpenMapDungeonsOn() or not LeatrixDungeonsOn() then return false end
    local view = rawget(_G, "OpenMapDungeonView")
    if view and view:IsShown() then return false end       -- (another dungeon's entrance clicked)
    if not (C_Map and C_Map.OpenWorldMap and MapUtil and MapUtil.GetDisplayableMapForPlayer) then return false end
    local ok, here = pcall(MapUtil.GetDisplayableMapForPlayer)
    local shown = WorldMapFrame:GetMapID()
    if not ok or not Usable(here) or not Usable(shown) or here == shown or QuestMapShown(shown) then return false end
    if InCombatLockdown() then waiting = true return false end
    C_Map.OpenWorldMap(here)
    return true
end

-- OpenMap's dungeon map closes: by its button "The game's map" (or its option), not by "Back to the world map"
local function ViewHidden()
    local wasOn = ownOn
    ownOn = OpenMapDungeonsOn()
    if wasOn and not ownOn then ns.After(0, "dungeonMap", ns.ShowDungeonMapHere) end
end

local function HookView()
    local view = rawget(_G, "OpenMapDungeonView")
    if hookedView or not view then return end
    hookedView = true
    view:HookScript("OnHide", ns.Protect("dungeonMap", ViewHidden))
end

local function Look()
    HookView()                                             -- (OpenMap makes it the first time it is needed)
    ownOn = OpenMapDungeonsOn()
    ns.ShowDungeonMapHere()
end

local function MapOpened()
    waiting = nil
    if not InDungeon() then return end
    -- (OpenMap puts its view up in the first moments: once after its opening, once after its map followed the view)
    ns.After(0.15, "dungeonMap", Look)
    ns.After(0.6, "dungeonMap", Look)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", ns.Protect("dungeonMap", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if waiting then ns.ShowDungeonMapHere() end
    elseif ns.IsLoaded("OpenMap") and WorldMapFrame then
        WorldMapFrame:HookScript("OnShow", ns.Protect("dungeonMap", MapOpened))
    end
end))

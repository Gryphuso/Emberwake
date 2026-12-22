-- QuestReady: bosses on OpenMap's dungeon maps
-- OpenMap draws a dungeon's map in the world map window, with a pin for each boss it knows the place of. For
-- many dungeons (all of WoW Forever's own, Scarlet Monastery, the Stockade...) its data has no places, so those maps
-- show no bosses. The missing places are here.
--
-- OpenMap has no way to hand it data, but it shows the places in its settings (OpenMapDB.worldmap.bossPlaced, made
-- for its own "/openmap bosses") over the ones it ships. Emberwake adds to that table only while you play:
--   * a boss that already has a place there (set by you) is left alone
--   * what was added is taken out again as you log out, so nothing of it stays in OpenMap's saved settings
-- Only bosses OpenMap v0.8.19.2 ships no place for are listed, since these would be shown over its own.
--
-- Where the places come from:
--   * Classic dungeons: ForeverDungeonMap by kiszeldaniel (GPL-3.0), from CMaNGOS classic-db spawns, same map art
--   * WoW Forever's own dungeons: ForeverDungeonMap's places, moved onto the drawn maps OpenMap shows (by Santiago
--     Reyes) by matching the entrance and the named spots. These are approximate: the right area, not the exact step.
-- A boss whose sources disagree about where it is has been left out.

local ADDON, ns = ...

-- [instance map ID] = { [boss, as OpenMap names it] = { floor, x, y } }   (x, y: 0..1 across and down the picture)
ns.DUNGEON_BOSSES = {
    [33] = { -- Shadowfang Keep
        ["Rethilgore"] = { 1, 0.661, 0.711 }, ["Odo the Blindwatcher"] = { 7, 0.551, 0.771 },
        ["Wolf Master Nandos"] = { 6, 0.590, 0.533 }, ["Archmage Arugal"] = { 6, 0.639, 0.200 },
    },
    [34] = { -- Stormwind Stockade
        ["Targorr the Dread"] = { 1, 0.424, 0.464 }, ["Kam Deepfury"] = { 1, 0.692, 0.309 }, ["Hamhock"] = { 1, 0.782, 0.457 },
        ["Dextren Ward"] = { 1, 0.146, 0.214 }, ["Bazil Thredd"] = { 1, 0.857, 0.510 },
    },
    [36] = { ["Miner Johnson"] = { 1, 0.527, 0.505 } }, -- Deadmines
    [109] = { -- Sunken Temple
        ["Atal'alarion"] = { 1, 0.501, 0.477 }, ["Hazzas"] = { 1, 0.448, 0.851 }, ["Morphaz"] = { 1, 0.461, 0.845 },
        ["Weaver"] = { 1, 0.489, 0.439 }, ["Dreamscythe"] = { 1, 0.519, 0.422 },
    },
    [129] = { ["Plaguemaw the Rotting"] = { 1, 0.469, 0.223 }, ["Ragglesnout"] = { 1, 0.529, 0.672 } }, -- Razorfen Downs
    [189] = { -- Scarlet Monastery: Graveyard, Library, Armory, Cathedral
        ["Interrogator Vishas"] = { 1, 0.715, 0.589 }, ["Bloodmage Thalnos"] = { 1, 0.244, 0.508 },
        ["Houndmaster Loksey"] = { 2, 0.308, 0.878 }, ["Arcanist Doan"] = { 2, 0.832, 0.745 },
        ["Herod"] = { 3, 0.786, 0.108 },
        ["High Inquisitor Fairbanks"] = { 4, 0.554, 0.261 }, ["High Inquisitor Whitemane"] = { 4, 0.490, 0.169 },
        ["Scarlet Commander Mograine"] = { 4, 0.491, 0.272 },
    },
    [209] = { ["Nekrum Gutchewer"] = { 1, 0.296, 0.174 }, ["Shadowpriest Sezz'ziz"] = { 1, 0.306, 0.182 } }, -- Zul'Farrak
    [229] = { -- Blackrock Spire
        ["Warchief Rend Blackhand"] = { 6, 0.512, 0.243 }, ["The Beast"] = { 6, 0.637, 0.367 },
        ["General Drakkisath"] = { 6, 0.334, 0.453 }, ["Lord Valthalak"] = { 6, 0.618, 0.471 },
    },
    [230] = { ["The Vault"] = { 2, 0.617, 0.693 }, ["Princess Moira Bronzebeard"] = { 2, 0.931, 0.115 } }, -- Blackrock Depths
    [289] = { -- Scholomance
        ["Kirtonos"] = { 2, 0.495, 0.096 },
        ["Instructor Malicia"] = { 3, 0.728, 0.809 }, ["Doctor Theolen Krastinov"] = { 3, 0.956, 0.459 },
        ["Lorekeeper Polkelt"] = { 3, 0.720, 0.120 }, ["Darkmaster Gandling"] = { 3, 0.736, 0.464 },
        ["Ras Frostwhisperer"] = { 4, 0.406, 0.884 }, ["The Ravenian"] = { 4, 0.675, 0.521 },
        ["Lord Alexei Barov"] = { 4, 0.844, 0.308 }, ["Lady Illucia Barov"] = { 4, 0.670, 0.061 },
    },
    [329] = { -- Stratholme
        ["Malor the Zealous"] = { 1, 0.299, 0.408 }, ["Cannon Master Willey"] = { 1, 0.043, 0.510 },
        ["Archivist Galford"] = { 1, 0.272, 0.750 }, ["Crimson Hammersmith"] = { 1, 0.130, 0.506 },
        ["Ezra Grimm"] = { 1, 0.535, 0.685 }, ["Skul"] = { 1, 0.815, 0.438 },
        ["Baron Rivendare"] = { 2, 0.387, 0.201 }, ["Black Guard Swordsmith"] = { 2, 0.740, 0.520 },
        ["Stonespine"] = { 2, 0.649, 0.489 },
    },
    [389] = { -- Ragefire Chasm
        ["Oggleflint"] = { 1, 0.561, 0.380 }, ["Taragaman the Hungerer"] = { 1, 0.410, 0.577 },
        ["Jergosh the Invoker"] = { 1, 0.330, 0.845 }, ["Bazzalan"] = { 1, 0.415, 0.862 },
    },
    [429] = { -- Dire Maul
        ["Pusillin"] = { 6, 0.318, 0.560 }, ["Lord Hel'nurath"] = { 4, 0.349, 0.577 }, ["Tsu'zee"] = { 3, 0.322, 0.143 },
    },
    -- WoW Forever's own (approximate, see above)
    [2959] = { -- City of Dalaran: the city, the Underbelly
        ["Arcane Anomaly"] = { 1, 0.523, 0.840 }, ["Unstable Sentinel"] = { 1, 0.603, 0.350 },
        ["Fel Ancient"] = { 1, 0.525, 0.520 }, ["Shade of the Archmage"] = { 1, 0.530, 0.200 },
        ["Mana Devourer"] = { 1, 0.415, 0.710 },
        ["Atrexis the Grave Knight"] = { 2, 0.543, 0.510 }, ["Lyn the Ignored"] = { 2, 0.680, 0.160 },
    },
    [2970] = { -- The Drowned City
        ["Zul'Alai"] = { 1, 0.692, 0.547 }, ["Var'Taka"] = { 1, 0.494, 0.710 }, ["Captain Dreadrise"] = { 1, 0.560, 0.347 },
        ["Deathless Guardians"] = { 1, 0.330, 0.540 }, ["Primeval Elemental"] = { 1, 0.560, 0.830 },
        ["Min'loth the Serpent"] = { 1, 0.175, 0.538 },
    },
    [2998] = { -- Excavation Site: Wetlands
        ["Saltspine"] = { 1, 0.494, 0.369 }, ["Shadetooth"] = { 1, 0.394, 0.470 },
        ["Highland Horror"] = { 1, 0.080, 0.380 }, ["Relic Guardian"] = { 1, 0.336, 0.670 },
    },
    [2999] = { ["Witherfang"] = { 1, 0.673, 0.388 }, ["The Baron"] = { 1, 0.587, 0.690 } }, -- Ruins of Lordaeron
    [3001] = { -- The Shaper's Terrace
        ["Titanosaur"] = { 1, 0.185, 0.440 }, ["Cinder"] = { 1, 0.165, 0.670 }, ["Snowtalon"] = { 1, 0.130, 0.205 },
        ["Vitrix"] = { 1, 0.520, 0.340 }, ["Ravasaur Hunters"] = { 1, 0.640, 0.415 }, ["Venomridge"] = { 1, 0.420, 0.650 },
        ["Bolt"] = { 1, 0.447, 0.680 }, ["Thunderhoof"] = { 1, 0.640, 0.740 }, ["Direhorn Matriarch"] = { 1, 0.840, 0.640 },
        ["Nanaya"] = { 1, 0.736, 0.600 }, ["King Op"] = { 1, 0.910, 0.810 }, -- (at the mouth of the cave he is in)
    },
    [3039] = { -- Krol'dok Stronghold
        ["Slavecrusher Grox"] = { 1, 0.270, 0.710 }, ["Twilight Commander Zarmok"] = { 1, 0.385, 0.680 },
        ["Nar'gurk"] = { 1, 0.365, 0.545 }, ["Bossman Toof"] = { 1, 0.608, 0.460 },
        ["Handler Ashka"] = { 1, 0.632, 0.505 }, ["Overseer Mugg"] = { 1, 0.677, 0.230 },
    },
    [3065] = { -- The Hall of Thanes
        ["Faldrim Anvilmar"] = { 1, 0.510, 0.650 }, ["Plunder"] = { 1, 0.510, 0.490 },
        ["Magmatus"] = { 1, 0.680, 0.475 }, ["Durgen Dirgehammer"] = { 1, 0.510, 0.170 },
    },
}

local added = {}      -- [the place table put in OpenMap's settings] = { instance, boss }

local function Placed(make)
    local db = rawget(_G, "OpenMapDB")
    local world = type(db) == "table" and db.worldmap
    if type(world) ~= "table" then return nil end
    if world.bossPlaced == nil and make then world.bossPlaced = {} end
    return type(world.bossPlaced) == "table" and world.bossPlaced or nil
end

-- Puts the missing places in; returns how many
function ns.AddDungeonBosses()
    local placed = ns.IsLoaded("OpenMap") and Placed(true)
    if not placed then return 0 end
    local n = 0
    for inst, bosses in pairs(ns.DUNGEON_BOSSES) do
        local mine = placed[inst]
        if mine == nil then mine = {} placed[inst] = mine end
        if type(mine) == "table" then
            for name, p in pairs(bosses) do
                if mine[name] == nil then
                    local spot = { p[1], p[2], p[3] }
                    mine[name], added[spot], n = spot, { inst, name }, n + 1
                end
            end
        end
    end
    return n
end

-- Takes them out again; a place you set or moved yourself is another table, and stays
function ns.RemoveDungeonBosses()
    local placed = Placed()
    for spot, at in pairs(added) do
        local mine = placed and placed[at[1]]
        if type(mine) == "table" and mine[at[2]] == spot then
            mine[at[2]] = nil
            if next(mine) == nil then placed[at[1]] = nil end
        end
    end
    added = {}
end

-- OpenMap's tooltip says "Placed by you" for every place in that table: say whose these are
local function FixTip(tip)
    local owner = tip.GetOwner and tip:GetOwner()
    if type(owner) ~= "table" or not owner.mine or type(owner.name) ~= "string" then return end
    local placed = Placed()
    if not placed then return end
    for spot, at in pairs(added) do
        if at[2] == owner.name and placed[at[1]] and placed[at[1]][at[2]] == spot then
            local line = rawget(_G, "GameTooltipTextLeft2")
            if line and line.SetText then line:SetText("Place added by Emberwake") end
            return
        end
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then
        pcall(ns.RemoveDungeonBosses)
    elseif ns.IsLoaded("OpenMap") then
        -- (a moment later: OpenMap has read its settings by then)
        ns.After(1, "dungeonBosses", ns.AddDungeonBosses)
        hooksecurefunc(GameTooltip, "Show", function(tip) pcall(FixTip, tip) end)
    end
end)

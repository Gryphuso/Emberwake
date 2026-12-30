local _, EW = ...
local ns = EW.Chains
if not ns or ns.waiting then return end -- (the Completao addon runs: see Chains\Switch.lua)

-- Hand fixes over the generated data of Forever (Data/Forever/Generated/*); the ones shared with the other clients are
-- in Data/Classic/Overrides.lua. No generator overwrites this file. Examples:
--   ns.PatchQuest(92401, { requires = { 92422 } })   -- add/change a requirement
--   ns.PatchQuest(12345, { faction = false })         -- false removes the field

-- Some of Forever's new seasonal quests ("Sign Me Up!", "A Sealed Crate", "Shipping Label", "An Unfortunate End") are
-- holiday quests too, with the same problem as the classic ones (Data/Classic/Overrides.lua).
for _, id in ipairs({ 91899, 91900, 91904, 91905, 95816, 95819, 98247, 98248, 98372 }) do
    ns.PatchQuest(id, { holiday = true })
end

-- (1.5.39) Quests of one faction that the generated data left without it, so they showed for the other faction too:
-- Questie's race mask carries that faction's flag (or only its races), or every NPC that starts and ends the quest is
-- friendly to that faction alone (read from Questie's Forever database, QuestieDB_Forever.toc).
local ONE_FACTION = {
    Horde = {
         27, 28, 30, 31, 363, 748, 754, 756, 758, 759, 760, 854, 1049, 1471, 1473, 1501, 1504, 1858, 1859, 1881, 1882,
         1884, 1885, 1886, 1898, 1899, 1943, 1944, 1945, 1946, 1959, 1960, 1961, 1962, 1963, 1978, 1998, 1999, 2383, 3065,
         3082, 3083, 3084, 3085, 3086, 3087, 3088, 3089, 3090, 3091, 3092, 3093, 3094, 3095, 3096, 3097, 3098, 3099, 5642,
         5643, 5644, 5646, 5648, 5649, 5650, 5651, 5652, 5654, 5655, 5656, 5657, 5658, 5660, 5661, 5662, 5663, 5679, 5680,
         5691, 5692, 5693, 5704, 5705, 5706, 5707, 5708, 5709, 5843, 5844, 5847, 5922, 5926, 5927, 5928, 5930, 5932, 6002,
         6061, 6062, 6065, 6066, 6067, 6068, 6069, 6070, 6081, 6082, 6083, 6087, 6088, 6089, 6126, 6127, 6128, 6129, 6130,
         6321, 6322, 6323, 6324, 6361, 6362, 6363, 6364, 6365, 6384, 6385, 6386, 76156, 76160, 76240, 79365, 86784, 90902,
         91208, 91209, 91282, 91285, 91294, 91316, 91317, 91858, 91861, 92101, 92102, 92646, 92700, 94427, 94434, 94435,
         94436, 94438, 94441, 94971, 95034, 95036, 95140, 95663, 95682, 95803, 95805, 96383, 96896, 96982, 96989, 96994,
         96997, 97022, 97183, 97194, 97200, 97203, 97204, 97446, 98340, 98342, 98362, 98389, 98405, 98545, 98575, 98576,
         98601, 98739, 99101, 99144, 99156, 99201, 99202, 99204, 99208, 99211, 99215, 99217, 99218,
    },
    Alliance = {
         26, 29, 272, 397, 1442, 1641, 1642, 1643, 1644, 1645, 1646, 1647, 1648, 1649, 1650, 1651, 1652, 1653, 1654, 1655,
         1661, 1700, 1703, 1704, 1778, 1779, 1780, 1781, 1783, 1784, 1785, 1786, 1787, 1788, 1789, 1790, 1793, 1794, 1806,
         1860, 1861, 1879, 1880, 1919, 1920, 1921, 1938, 1939, 1940, 1941, 1942, 2997, 2998, 2999, 3000, 3100, 3101, 3102,
         3103, 3104, 3105, 3106, 3107, 3108, 3109, 3110, 3112, 3113, 3114, 3115, 3116, 3117, 3118, 3119, 3120, 3681, 4485,
         4486, 5061, 5621, 5622, 5623, 5624, 5625, 5626, 5627, 5628, 5629, 5630, 5631, 5632, 5633, 5634, 5635, 5636, 5637,
         5638, 5639, 5640, 5641, 5645, 5647, 5669, 5670, 5671, 5672, 5673, 5674, 5675, 5676, 5677, 5678, 5686, 5687, 5805,
         5841, 5842, 5921, 5923, 5924, 5925, 5929, 5931, 6001, 6063, 6064, 6071, 6072, 6073, 6074, 6075, 6076, 6084, 6085,
         6086, 6101, 6102, 6103, 6121, 6122, 6123, 6124, 6125, 6181, 6261, 6281, 6285, 6341, 6342, 6343, 6344, 6387, 6388,
         6391, 6392, 6721, 6722, 7637, 7638, 7639, 7640, 7641, 7642, 7643, 7644, 7645, 7646, 7647, 7648, 7666, 8414, 8415,
         8416, 8418, 78090, 78091, 78092, 78093, 79362, 79363, 79940, 79946, 79963, 82662, 84147, 84377, 92094, 92457,
         92479, 93510, 93551, 94373, 94449, 94468, 94503, 94505, 94773, 94774, 94775, 94776, 94777, 94778, 94779, 94817,
         94818, 94819, 94820, 94821, 94822, 94823, 94824, 94825, 94826, 95511, 95737, 95771, 95772, 95818, 96243, 97017,
         97018, 97045, 97046, 97074, 97170, 97171, 97188, 97977, 98065, 98166, 98393, 98394, 98396, 98397, 98574, 98581,
         98731, 98815, 99050, 99073, 99205, 99206, 99207, 99209, 99210, 99212, 99213, 99214,
    },
}
for faction, ids in pairs(ONE_FACTION) do
    for _, id in ipairs(ids) do ns.PatchQuest(id, { faction = faction }) end
end

-- "Important Heirlooms" (Hall of Thanes) is listed as Alliance only, but the Horde takes it too.
ns.PatchQuest(96403, { faction = false })

-- (1.5.50) not "Aeonas's Secret Refuge" requiring "Aeonas the Vindicated" (1.5.45): a paladin takes it without.

-- "The New Plague" (Ruins of Lordaeron) is not given until the whole "A Recipe For Death" chain (Silverpine Forest) is
-- done: its last part is the requirement.
ns.PatchQuest(95216, { requires = { 451 } })

-- (1.5.40) The quests of five new dungeons (Krol'dok Stronghold, The Drowned City, Alcaz Prison, Blackmaw Hold,
-- Shaper's Terrace) were only listed under their zone, so the dungeon showed no quests. (1.5.44: not Dalaran's: Questie files every quest
-- of the town of Dalaran under the same zone id, also the ones given and done outside the instance.) Listed
-- under the dungeon too (Questie's Forever database puts them in the instance's zone), as copies marked as done inside it.
local INSTANCE_QUESTS = {
    alc = { 95262, 95263, 95309, 95483, 96332, 96334, 96337, 96376, 96377, 96379, 96381, 96772 },
    bmh = { 92065, 92066, 92069, 92070, 92343, 92344, 96246, 97173, 97198, 97327 },
    dc = { 95775, 95776, 95787, 95788, 95789, 95791, 96774, 97130 },
    kds = { 94968, 94972, 94973, 94974, 94975, 94980, 94981, 94982, 94983, 94984, 94997, 94998, 96771 },
    sht = { 95790, 95924, 95925, 95926, 95928, 97049 },
}
for entryId, ids in pairs(INSTANCE_QUESTS) do
    local list = {}
    for _, id in ipairs(ids) do
        local def = ns.FindQuestDef(id)
        if def then
            local q = {}
            for k, v in pairs(def) do q[k] = v end
            q.entryId, q.dungeon = nil, entryId
            list[#list + 1] = q
        end
    end
    ns.AddQuests(entryId, list)
end

-- (1.5.41) A check of every quest in Questie's Forever database against this data (tools/chains/audit_questie.mjs).
-- The quests the generated data doesn't have at all (newer than it), from that database: name, levels, requirement,
-- faction, giver and objective; placed in the zone or instance Questie files them in, else the giver's zone.
do
    ns.AddQuests("alc", {
        { id = 95454, name = "The Honor of the Kor'kron", level = 53, minLevel = 48, requires = { 95309 }, faction = "Horde", dungeon = "alc", giver = "Commander Folkar", start = { npc = "Commander Folkar", area = 16620 }, objective = "Look for King Varian Wrynn in Alcaz Prison." },
        { id = 96335, name = "The Man in the Iron Chains", level = 53, minLevel = 48, dungeon = "alc", giver = "Mason Connery", start = { npc = "Mason Connery", area = 16620 }, finish = { npc = "Mason Connery", area = 16620 }, objective = "Recover the Alcaz Shackle Key from The Questioner in Alcaz Prison." },
        { id = 96369, name = "Bad News for Folkar", level = 53, minLevel = 48, requires = { 95454 }, faction = "Horde", dungeon = "alc", finish = { npc = "Commander Folkar", area = 16620 }, objective = "Report back to Commander Folkar." },
    })
    ns.AddQuests("bmh", {
        { id = 92067, name = "Feeding Time!", level = 55, minLevel = 45, dungeon = "bmh", giver = "Flesh-Eating Lasher", start = { npc = "Flesh-Eating Lasher", area = 16554 }, finish = { npc = "Flesh-Eating Lasher", area = 16554 } },
    })
    ns.AddQuests("dm", {
        { id = 98685, name = "Libram of Binding", level = 60, minLevel = 54, dungeon = "dm", giver = "Lorekeeper Lydros", start = { npc = "Lorekeeper Lydros" }, finish = { npc = "Lorekeeper Lydros" }, objective = "Bring a Libram of Binding, 1 Pristine Black Diamond, 2 Large Brilliant Shards, and 1 Arcane Crystal to Lorekeeper Lydros in Dire Maul to receive an Arcanum of Binding." },
    })
    ns.AddQuests("hs", {
        { id = 93314, name = "The Gods of the Summit", level = 60, dungeon = "hs", objective = "Fully explore the Verdant Labyrinth, the Undergrove, and the Southern Peaks areas of Hyjal Summit." },
    })
    ns.AddQuests("z12", {
        { id = 99366, name = "An Epic Ride", level = 60, minLevel = 60, faction = "Alliance", giver = "Gregor MacVince", start = { npc = "Gregor MacVince", area = 15, x = 65.2, y = 51.5 }, finish = { npc = "Gregor MacVince", area = 15, x = 65.2, y = 51.5 }, objective = "Inspect the armored riding horses to choose your epic mount." },
        { id = 99367, name = "An Epic Ride", level = 60, minLevel = 60, faction = "Alliance", giver = "Merideth Carlson", start = { npc = "Merideth Carlson", area = 267, x = 52.2, y = 55.5 }, finish = { npc = "Merideth Carlson", area = 267, x = 52.2, y = 55.5 }, objective = "Inspect the armored riding horses to choose your epic mount." },
    })
    ns.AddQuests("z1537", {
        { id = 84185, name = "Anthion's Parting Words", level = 60, minLevel = 58, requires = { 9015 }, faction = "Alliance", giver = "Anthion Harmon", start = { npc = "Anthion Harmon", area = 139, x = 26.1, y = 11.3 }, finish = { npc = "Deliana", area = 1537, x = 43.6, y = 52.7 }, objective = "Return to Deliana in Ironforge with a set of Dreadmist Sandals, Dreadmist Leggings and Dreadmist Mantle." },
        { id = 84197, name = "Saving the Best for Last", level = 60, minLevel = 58, requires = { 8997 }, faction = "Alliance", giver = "Deliana", start = { npc = "Deliana", area = 1537, x = 43.6, y = 52.7 }, finish = { npc = "Deliana", area = 1537, x = 43.6, y = 52.7 }, objective = "Give Deliana your Magister's Crown and Magister's Robes." },
        { id = 84198, name = "Saving the Best for Last", level = 60, minLevel = 58, requires = { 8997 }, faction = "Alliance", giver = "Deliana", start = { npc = "Deliana", area = 1537, x = 43.6, y = 52.7 }, finish = { npc = "Deliana", area = 1537, x = 43.6, y = 52.7 }, objective = "Give Deliana your Lightforge Helm and Lightforge Breastplate." },
        { id = 84199, name = "Saving the Best for Last", level = 60, minLevel = 58, requires = { 8997 }, faction = "Alliance", giver = "Deliana", start = { npc = "Deliana", area = 1537, x = 43.6, y = 52.7 }, finish = { npc = "Deliana", area = 1537, x = 43.6, y = 52.7 }, objective = "Give Deliana your Devout Crown and Devout Robe." },
        { id = 84201, name = "Saving the Best for Last", level = 60, minLevel = 58, requires = { 8997 }, faction = "Alliance", giver = "Deliana", start = { npc = "Deliana", area = 1537, x = 43.6, y = 52.7 }, finish = { npc = "Deliana", area = 1537, x = 43.6, y = 52.7 }, objective = "Give Deliana your Dreadmist Mask and Dreadmist Robe." },
        { id = 97449, name = "Anthion's Parting Words", level = 60, minLevel = 58, requires = { 9015 }, faction = "Alliance", giver = "Anthion Harmon", start = { npc = "Anthion Harmon", area = 139, x = 26.1, y = 11.3 }, finish = { npc = "Deliana", area = 1537, x = 43.6, y = 52.7 }, objective = "Return to Deliana in Ironforge with a set of Boots of Elements, Kilt of Elements and Pauldrons of Elements." },
        { id = 97450, name = "Saving the Best for Last", level = 60, minLevel = 58, requires = { 8997 }, faction = "Alliance", giver = "Deliana", start = { npc = "Deliana", area = 1537, x = 43.6, y = 52.7 }, finish = { npc = "Deliana", area = 1537, x = 43.6, y = 52.7 }, objective = "Give Deliana your Coif of Elements and Vest of Elements." },
    })
    ns.AddQuests("z16", {
        { id = 86747, name = "Legashi Horns", level = 53, minLevel = 47, requires = { 86746 }, finish = { npc = "Ekkal", area = 16, x = 42, y = 38.9 } },
    })
    ns.AddQuests("z1637", {
        { id = 84204, name = "Saving the Best for Last", level = 60, minLevel = 58, requires = { 8998 }, faction = "Horde", giver = "Mokvar", start = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, finish = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, objective = "Give Mokvar your Beaststalker's Cap and Beaststalker's Tunic." },
        { id = 84205, name = "Saving the Best for Last", level = 60, minLevel = 58, requires = { 8998 }, faction = "Horde", giver = "Mokvar", start = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, finish = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, objective = "Give Mokvar your Magister's Crown and Magister's Robes." },
        { id = 84206, name = "Saving the Best for Last", level = 60, minLevel = 58, requires = { 8998 }, faction = "Horde", giver = "Mokvar", start = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, finish = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, objective = "Give Mokvar your Devout Crown and Devout Robe." },
        { id = 84207, name = "Saving the Best for Last", level = 60, minLevel = 58, requires = { 8998 }, faction = "Horde", giver = "Mokvar", start = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, finish = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, objective = "Give Mokvar your Shadowcraft Cap and Shadowcraft Tunic." },
        { id = 84209, name = "Saving the Best for Last", level = 60, minLevel = 58, requires = { 8998 }, faction = "Horde", giver = "Mokvar", start = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, finish = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, objective = "Give Mokvar your Dreadmist Mask and Dreadmist Robe." },
        { id = 95820, name = "Karolek", level = 60, minLevel = 1, requires = { 95819 }, faction = "Horde", giver = "Jornah", start = { npc = "Jornah", area = 17, x = 49.9, y = 29.4 }, finish = { npc = "Karolek", area = 1637, x = 62.8, y = 44.2 }, objective = "Meet Karolek at the Kodohide Leatherworkers shop in Orgrimmar." },
        { id = 95821, name = "A Quick Craft", level = 60, minLevel = 1, requires = { 95820 }, faction = "Horde", giver = "Karolek", start = { npc = "Karolek", area = 1637, x = 62.8, y = 44.2 }, finish = { npc = "Karolek", area = 1637, x = 62.8, y = 44.2 }, objective = "Bring the requested materials to Karolek in the Kodohide Leatherworkers shop in Orgrimmar." },
        { id = 97413, name = "Anthion's Parting Words", level = 60, minLevel = 58, requires = { 9015 }, faction = "Horde", giver = "Anthion Harmon", start = { npc = "Anthion Harmon", area = 139, x = 26.1, y = 11.3 }, finish = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, objective = "Return to Mokvar in Orgrimmar with a set of Lightforge Boots, Lightforge Legplates and Lightforge Spaulders." },
        { id = 97414, name = "Saving the Best for Last", level = 60, minLevel = 58, requires = { 8998 }, faction = "Horde", giver = "Mokvar", start = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, finish = { npc = "Mokvar", area = 1637, x = 35, y = 38.3 }, objective = "Give Mokvar your Lightforge Helm and Lightforge Breastplate." },
    })
    ns.AddQuests("z16606", {
        { id = 96917, name = "Field of Honor: Week 6", level = 60, minLevel = 60, requires = { 96916 }, giver = "Wizzik Dustfizz", start = { npc = "Wizzik Dustfizz", area = 440, x = 51.9, y = 27.2 }, finish = { npc = "Wizzik Dustfizz", area = 440, x = 51.9, y = 27.2 }, objective = "Complete 3 Darkspear Islands battles." },
        { id = 98916, name = "Take Full Control", level = 60, minLevel = 50, faction = "Horde", giver = "Nizook Boof", start = { npc = "Nizook Boof", area = 17, x = 65, y = 34.9 }, finish = { npc = "Nizook Boof", area = 17, x = 65, y = 34.9 }, objective = "Win in Darkspear Islands while holding all four bases at the same time, then return to Nizook Boof at The Merchant Coast." },
        { id = 98917, name = "Darkspear Island Domination", level = 60, minLevel = 50, faction = "Alliance", giver = "Brelinda McFarry", start = { npc = "Brelinda McFarry", area = 17, x = 63.3, y = 58.8 }, finish = { npc = "Brelinda McFarry", area = 17, x = 63.3, y = 58.8 }, objective = "Win in Darkspear Islands while holding all four bases at the same time, then return to Brelinda McFarry at Northwatch Hold." },
        { id = 98918, name = "Conquering the Isles", level = 60, minLevel = 50, faction = "Alliance", giver = "Brelinda McFarry", start = { npc = "Brelinda McFarry", area = 17, x = 63.3, y = 58.8 }, finish = { npc = "Brelinda McFarry", area = 17, x = 63.3, y = 58.8 }, objective = "Win in Darkspear Islands while holding at least three bases at the same time, then return to Brelinda McFarry at Northwatch Hold." },
        { id = 98919, name = "Conquering the Island", level = 60, minLevel = 50, faction = "Horde", giver = "Nizook Boof", start = { npc = "Nizook Boof", area = 17, x = 65, y = 34.9 }, finish = { npc = "Nizook Boof", area = 17, x = 65, y = 34.9 }, objective = "Win in Darkspear Islands while holding at least three bases at the same time, then return to Nizook Boof at The Merchant Coast." },
    })
    ns.AddQuests("z17", {
        { id = 100361, name = "You're Hired!", level = 60, minLevel = 1, requires = { 98248 }, faction = "Horde", giver = "Dokimi", start = { npc = "Dokimi", area = 17, x = 50.1, y = 29.4 }, finish = { npc = "Dokimi", area = 17, x = 50.1, y = 29.4 }, objective = "Complete 3 shipments by delivering stocked crates to Dokimi at the Durotar Supply and Logistics trade hub near the Crossroads in the Barrens." },
    })
    ns.AddQuests("z357", {
        { id = 97270, name = "Brawl at the Maul", level = 60, minLevel = 55, finish = { npc = "Griniblix the Spectator" }, objective = "Speak with Griniblix the Spectator above the Maul in Dire Maul." },
        { id = 97271, name = "Maul or Nothing!", level = 60, minLevel = 55 },
        { id = 99233, name = "Brawl at the Maul", level = 60, minLevel = 55, finish = { npc = "Griniblix the Spectator" }, objective = "Speak with Griniblix the Spectator above the Maul in Dire Maul." },
        { id = 99234, name = "Brawl at the Maul", level = 60, minLevel = 55, objective = "Speak with Griniblix the Spectator above the Maul in Dire Maul." },
    })
    ns.AddQuests("z361", {
        { id = 93925, name = "Beads for Brerufa", level = 57, minLevel = 54, requires = { 93952 }, giver = "Brerufa", start = { npc = "Brerufa", area = 616, x = 20.6, y = 71.7 }, finish = { npc = "Brerufa", area = 616, x = 20.6, y = 71.7 } },
    })
    ns.AddQuests("z44", {
        { id = 100360, name = "You're Hired!", level = 60, minLevel = 1, requires = { 98247 }, faction = "Alliance", giver = "Marcy Baker", start = { npc = "Marcy Baker", area = 44, x = 9.7, y = 70.9 }, finish = { npc = "Marcy Baker", area = 44, x = 9.7, y = 70.9 }, objective = "Complete 3 shipments by delivering stocked crates to Marcy Baker at Three Corners in Redridge Mountains." },
        { id = 100362, name = "Special Deliveries", level = 60, minLevel = 1, requires = { 100360 }, faction = "Alliance", giver = "Marcy Baker", start = { npc = "Marcy Baker", area = 44, x = 9.7, y = 70.9 }, finish = { npc = "Marcy Baker", area = 44, x = 9.7, y = 70.9 }, objective = "Fulfill 3 Craftsman's Writs for customers across the world, then return to Marcy Baker at Three Corners in Redridge Mountains." },
        { id = 100363, name = "Special Deliveries", level = 60, minLevel = 1, requires = { 100361 }, faction = "Horde", giver = "Dokimi", start = { npc = "Dokimi", area = 17, x = 50.1, y = 29.4 }, finish = { npc = "Dokimi", area = 17, x = 50.1, y = 29.4 }, objective = "Fulfill 3 Craftsman's Writs for customers across the world, then return to Dokimi at the Durotar Supply and Logistics trade hub near the Crossroads in the Barrens." },
    })
    ns.AddQuests("z440", {
        { id = 96916, name = "Field of Honor: Week 5", level = 60, minLevel = 60, requires = { 96915 }, giver = "Wizzik Dustfizz", start = { npc = "Wizzik Dustfizz", area = 440, x = 51.9, y = 27.2 }, finish = { npc = "Wizzik Dustfizz", area = 440, x = 51.9, y = 27.2 }, objective = "Kill 25 players of the enemy faction in Arathi Basin." },
    })
    ns.AddQuests("z47", {
        { id = 82068, name = "Fight the Nightmare Incursions", level = 52, minLevel = 47, giver = "Field Captain Korlian", start = { npc = "Field Captain Korlian", area = 47, x = 61.4, y = 34.4 }, finish = { npc = "Field Captain Korlian", area = 47, x = 61.4, y = 34.4 }, objective = "Complete a Nightmare Incursion mission in Feralas or Hinterlands and then report to Field Captain Korlian or Field Captain Arunnel." },
    })
    ns.AddQuests("z490", {
        { id = 94400, name = "Silithid Intrusion", level = 60, minLevel = 58, faction = "Horde", giver = "Mor'vek", start = { npc = "Mor'vek", area = 490, x = 71.6, y = 73.9 }, finish = { npc = "Mor'vek", area = 490, x = 71.6, y = 73.9 }, objective = "Mor'vek wants you to slay 5 Gorishi Wasps and 5 Gorishi Tunnelers." },
        { id = 94401, name = "Stomping Giants", level = 60, minLevel = 58, faction = "Horde", giver = "Mor'vek", start = { npc = "Mor'vek", area = 490, x = 71.6, y = 73.9 }, finish = { npc = "Mor'vek", area = 490, x = 71.6, y = 73.9 }, objective = "Mor'vek wants you to kill 8 Stegodons in Terror Run." },
    })
    ns.AddQuests("z51", {
        { id = 93162, name = "Head of the Obliterator", level = 40, minLevel = 40 },
    })
    ns.AddQuests("z616", {
        { id = 96351, name = "Skill Issue", level = 60, objective = "Attain 300 Skill in either Blacksmithing, Leatherworking, or Tailoring, then speak with Aisarra Nightmeadow atop Mount Hyjal." },
        { id = 96601, name = "CLUCK! CLUCK!", level = 54, minLevel = 54, giver = "Wild Chicken", start = { npc = "Wild Chicken", area = 616, x = 14.4, y = 47.1 }, finish = { npc = "Wild Chicken", area = 616, x = 14.4, y = 47.1 }, objective = "Find something special and return to your befriended chicken. When you find it, /cheer at it before trying to give it what you have found." },
        { id = 98969, name = "The Eyes of the Spire", level = 60, objective = "Travel to Blackrock Spire and collect the Eye of Blackhand and Eye of Drakkisath for Loren Ravenlock." },
        { id = 98970, name = "The Eyes of the Spire", level = 60, faction = "Horde", giver = "Loren Ravenlock", start = { npc = "Loren Ravenlock", area = 616, x = 68.5, y = 47.8 }, objective = "Travel to Blackrock Spire and collect the Eye of Blackhand and Eye of Drakkisath for Loren Ravenlock." },
        { id = 98974, name = "The Eyes of the Spire", level = 60, faction = "Horde", giver = "Loren Ravenlock", start = { npc = "Loren Ravenlock", area = 616, x = 68.5, y = 47.8 }, finish = { npc = "Loren Ravenlock", area = 616, x = 68.5, y = 47.8 }, objective = "Travel to Blackrock Spire and collect the Eye of Blackhand and Eye of Drakkisath for Loren Ravenlock." },
    })
    ns.AddQuests("z618", {
        { id = 96265, name = "Secret of the Barrow Deeps", level = 60, faction = "Horde", objective = "Take the Corrupted Gemstone to Thera Duskwhisper in Winterspring." },
        { id = 96266, name = "Secret of the Barrow Deeps", level = 60, faction = "Horde", objective = "Bring 2 Arcanite Bars, a Greater Eternal Essence, and an Intricate Filigree for Thera Duskwhisper in Winterspring." },
        { id = 97235, name = "A Ring of Gems", level = 60, giver = "Nelanna Keeneye", start = { npc = "Nelanna Keeneye", area = 618, x = 53, y = 40.3 }, finish = { npc = "Nelanna Keeneye", area = 618, x = 53, y = 40.3 }, objective = "Acquire 8 Enchanted Thorium Bars for Nelanna Keeneye in Winterspring." },
    })
end

-- (1.5.48) New raid quests that the 1.5.41 check left out because Questie files them under no zone. Read from Questie's
-- Forever database (installed copy of 19 Dec 2026); the raid guides list no further raid quests.
-- Hyjal Summit: the druid quests that lead to its end boss, the Wild King (Alliance races in the data). Questie gives no
-- giver and no requirement; "The Wild King Must Die" continues "The Darkness Below" ("continue your search").
-- Barrow Deeps: the Unsullied Owl Statuette drops from mobs Questie has no names or places for (raid mobs); it is handed
-- in to Thera Duskwhisper (Winterspring) for reputation with The Watchers, the Barrow Deeps faction.
do
    ns.AddQuests("hs", {
        { id = 99600, name = "The Darkness Below", level = 60, minLevel = 60, faction = "Alliance", classes = 1024, dungeon = "hs", objective = "Descend into the depths below Hyjal and continue your search for the Wild King." },
        { id = 99602, name = "The Wild King Must Die", level = 60, minLevel = 60, requires = { 99600 }, faction = "Alliance", classes = 1024, dungeon = "hs", objective = "Kill the Wild King." },
    })
    ns.AddQuests("bd", {
        { id = 97267, name = "Unsullied Owl Statuette", level = 60, minLevel = 60, dungeon = "bd", giver = "Unsullied Owl Statuette", start = { npc = "Unsullied Owl Statuette" }, finish = { npc = "Thera Duskwhisper", area = 618, x = 52.9, y = 40.4 }, objective = "Bring the Unsullied Owl Statuette to someone interested (Thera Duskwhisper in Winterspring, for The Watchers)." },
    })
end

-- Quests listed only under another zone than the one Questie files them in are listed there too (copies, as above);
-- the two new raids get the quests that lead into them ("Secret of the Barrow Deeps": its gemstone drops inside).
local ALSO_IN = {
    z1519 = { 99435 },
    z16 = { 87346 },
    z16591 = { 95312, 95327, 95383, 95472 },
    z16651 = { 93016, 93601 },
    z357 = { 97378 },
    z4 = { 93684 },
    z493 = { 92612 },
    z616 = { 93269, 93773 },
    bd = { 96265, 96266 },
    c_DRUID = { 99600, 99602 },
}
for entryId, ids in pairs(ALSO_IN) do
    local list = {}
    for _, id in ipairs(ids) do
        local def = ns.FindQuestDef(id)
        if def then
            local q = {}
            for k, v in pairs(def) do q[k] = v end
            q.entryId = nil
            list[#list + 1] = q
        end
    end
    ns.AddQuests(entryId, list)
end

-- (1.5.56) Objectives done inside a dungeon that the generated data left out, because their source is a chest, a vendor
-- or a mob Questie has no coordinates for. The areas are the dungeons' own (Questie's Forever database).
-- "Materials of Significance": the game's log says "Grave dust of one betrayed..." (Zaetar's grave, Maraudon), "An elixir
-- of fire..." (sold by Plugger Spazzring, Blackrock Depths) and "A symbol of faith..." (Brave Stonetorch, Hillsbrad);
-- the steps stay in the game's order, since their names differ from its texts.
do
    local core = ns.FindQuestDef(81790)
    core = core and core.steps and core.steps[1]
    if core then
        ns.PatchQuest(81790, { steps = { core,
            { name = "Shimmering Grave Dust", area = 2100 },
            { name = "Triple-Brewed Molten Lager", area = 1584 },
            { name = "Symbol of Faith", area = 267, x = 67.5, y = 14.8 },
        } })
    end
    ns.PatchQuest(78132, { steps = { { name = "Dragonslayer's Helm", area = 209 } } })
    ns.PatchQuest(78676, { steps = { { name = "Eye of Bhossca", area = 796 } } })
    ns.PatchQuest(80411, { steps = { { name = "Talisman of Kazdor", area = 1176 } } })
    ns.PatchQuest(95697, { steps = { { name = "Thicket Raptor Meat", area = 16732, mobs = { "Shadetooth", "Thicket Lurker", "Thicket Hunter", "Thicket Stalker" } } } })
    ns.PatchQuest(98815, { steps = { { name = "Thicket Raptor Hide", area = 16732, mobs = { "Shadetooth", "Thicket Lurker", "Thicket Hunter", "Thicket Matriarch" } } } })
    ns.PatchQuest(96393, { steps = { { name = "Durgen Dirgehammer's Head", area = 16919, mobs = { "Durgen Dirgehammer" } } } })
    ns.PatchQuest(96403, { steps = { { name = "Dwarven Heirloom", area = 16919 } } })
end

-- (1.5.58) 98338 "REUSE ME" is a leftover of the game's makers, not a quest that "Eyes on the Sky" could cost you.
ns.PatchQuest(79364, { exclusiveTo = false })
-- Quests for the Skyborne only (Questie's race flags 2^32 and 2^33 alone): the other races can't take them, so they
-- are no choice for those (QuestState.lua, sharesTakers).
for _, id in ipairs({ 94013, 96136, 96996, 97205, 97243, 98341, 98404, 98738 }) do ns.PatchQuest(id, { skyborne = true }) end
ns.PatchQuest(99326, { races = 1 }) -- "Your First Horse" in Hillsbrad: humans, as its versions elsewhere

-- (1.5.65) Where dungeon quests are done, for the ones whose own data doesn't tell or tells it wrong (ns.QuestPlace in
-- QuestState.lua explains the kinds). Looked up per quest in Questie's Forever database: where the mobs, objects and
-- items of its objectives are, and where it starts and ends. Shadowshard Fragments (7068, 7070): the game files it under
-- Maraudon, but the Shadowshard elementals stand in the caves before the portal, none inside.
ns.QUEST_PLACE = {}
local QUEST_PLACES = {
    near = {
        mara = { 7068, 7070 },
        ulda = { 704, 709, 721, 722, 1360, 2342 },
        vc = { 167, 168 },
        wc = { 959 },
        gnom = { 2922 },
        brd = { 3906, 4262 }, -- Overmaster Pyron, in Blackrock Mountain
        bfd = { 6563 },
        rfd = { 6521, 6626, 93604 },
    },
    both = {
        ulda = { 17, 2202, 2283, 2418 },
        vc = { 214 },
        wc = { 962, 1486, 1491 },
        sm = { 1113 },
        bfd = { 1275, 1442 },
        st = { 1475 },
        gnom = { 2926 },
        bmh = { 92070 },
    },
    inside = {
        zf = { 2936 },
        lbrs = { 4866 },
        brd = { 82062 },
        dm = { 5526, 5528 },
        strat = { 9257, 9269, 9270, 9271 },
        sm = { 79946, 79963 },
        scho = { 7666 },
        kds = { 94968, 94972, 94975, 94982, 94983, 94984 },
        alc = { 95262, 95309, 96332, 96334, 96381, 96772 },
        sht = { 95790, 95924, 95925, 95926, 95928, 97049 },
        bmh = { 92343, 99187 },
    },
    part = {
        dm = { 7643, 97182 },
        brd = { 4083, 4201 }, -- the items come from the open world
        lbrs = { 4743 },
    },
    from = {
        ulda = { 2198, 2279, 2280, 2318 },
        gnom = { 2947, 2949 },
        brd = { 4004, 4242, 4361, 4363 },
        lbrs = { 4983, 5002, 5047, 5089, 5160, 8996 },
        strat = { 5262, 8946 },
        scho = { 5582 },
        rfc = { 5724 },
        bfd = { 6922 },
        wc = { 6981 },
        sm = { 1051 },
        mara = { 7066 },
        zg = { 8183, 8227 },
        st = { 8733 },
        aq20 = { 8791 },
        aq40 = { 8802 },
        naxx = { 9120, 9233 },
        alc = { 95263, 95483, 96337 },
        exw = { 95809 },
        rol = { 92415, 95189, 95204, 97288 },
    },
    ending = { dm = { 7649, 7650, 7651, 8948, 84555 } },
    outside = {
        brd = { 4121 },
        kds = { 94973, 94974, 94980, 94981, 94997, 94998 },
        exw = { 95663, 95737, 98823 },
        zg = { 8041, 8042, 8043, 8044, 8045, 8046, 8047, 8048, 8049, 8050, 8051, 8052, 8101, 8102, 8103, 8104, 8106, 8107,
            8108, 8109, 8110, 8111, 8112, 8113, 8116, 8117, 8118, 8119, 8141, 8142, 8143, 8144, 8145, 8146, 8147, 8148, 8181 },
    },
    -- the dungeon in their steps is only one of many places for a crafted or common item: nothing is said
    none = { [""] = { 1192, 2848, 2855, 8780, 8787 } },
    world = { [""] = { 1653, 2769, 4148, 5103, 5721, 6187, 7634, 8315, 8316, 8351, 8352, 8364, 8376, 8377, 8378, 8379, 8380,
        8381, 8382, 8585, 8868, 9250 } },
}
for kind, byEntry in pairs(QUEST_PLACES) do
    for entryId, ids in pairs(byEntry) do
        for _, id in ipairs(ids) do ns.QUEST_PLACE[id] = { kind, entryId } end
    end
end
-- The newer copies of the dungeon set quests have no steps in the data: theirs are those of the same quest with a lower id.
for id, from in pairs({ [84185] = 8958, [84197] = 9001, [84198] = 9002, [84199] = 9003, [84201] = 9005, [84204] = 9008,
    [84205] = 9001, [84206] = 9003, [84207] = 9004, [84209] = 9005, [97413] = 8954, [97414] = 9002, [97449] = 8957,
    [97450] = 9011 }) do
    local def, source = ns.FindQuestDef(id), ns.FindQuestDef(from)
    if def and not def.steps and source and source.steps then ns.PatchQuest(id, { steps = source.steps }) end
end

-- (1.5.59) Event quests: when each event runs and which quests belong to it (ns.QuestEventClosed, QuestState.lua). The
-- dates are those in the calendar data of WoW Forever's own client (build 1.60.1.71619, as listed on foreverdb.net),
-- realm time; Winter Veil's start and the days of its presents are Questie's. `dates` has the runs the client knows for
-- an event whose days differ every year: add the next ones here. Children's Week has no date in the client yet.
-- Not here, as the client has no dates for them and nothing says whether they are on: the Ahn'Qiraj war effort, the
-- Scourge Invasion and the arenas. Nor the Darkmoon decks and fortunes, which start from an item at any time.
ns.EVENTS = {
    lunar = { name = "Lunar Festival", dates = { { 2027020210, 2027021610 } } },
    love = { name = "Love is in the Air", yearly = { 21106, 21606 } },
    childrens = { name = "Children's Week" },
    midsummer = { name = "Midsummer Fire Festival", yearly = { 62104, 70504 } },
    harvest = { name = "Harvest Festival", dates = { { 2027091110, 2027091810 } } },
    hallow = { name = "Hallow's End", yearly = { 101804, 110204 } },
    winter = { name = "Feast of Winter Veil", yearly = { 121510, 10206 } },
    presents = { name = "Feast of Winter Veil", yearly = { 122500, 10206 } }, -- under the tree from the 25th
    newyear = { name = "New Year", yearly = { 123100, 10200 } },
    darkmoon = { name = "Darkmoon Faire", faire = true },
}
ns.EVENT_OF = {}
do
    local function add(event, ids)
        for _, id in ipairs(ids) do ns.EVENT_OF[id] = event end
    end
    for _, id in ipairs({ "lunar", "midsummer", "darkmoon" }) do
        for _, q in ipairs(ns.entries[id] and ns.entries[id].quests or {}) do
            if id ~= "darkmoon" or q.start then ns.EVENT_OF[q.id] = id end
        end
    end
    add("darkmoon", { 7905, 7926 })
    add("love", { 8897, 8898, 8899, 8900, 8901, 8902, 8903, 8904, 8979, 8980, 8981, 8982, 8983, 8984, 8993, 9024, 9025, 9026, 9027, 9028, 9029 })
    add("childrens", { 171, 172, 558, 910, 911, 915, 925, 1468, 1479, 1558, 1687, 1800, 4822, 5502 })
    add("harvest", { 8149, 8150 })
    add("hallow", { 1657, 1658, 8311, 8312, 8322, 8353, 8354, 8355, 8356, 8357, 8358, 8359, 8360, 8373, 8409 })
    add("winter", { 6961, 6962, 6963, 6964, 6983, 6984, 7021, 7022, 7023, 7024, 7025, 7042, 7043, 7045, 7061, 7062, 7063, 8746, 8762, 8763, 8799,
        79482, 79483, 79492, 79495, 99145 })
    add("presents", { 8744, 8767, 8768, 8769, 8788, 8803, 8827, 8828, 79637 })
    add("newyear", { 8860, 8861 })
end

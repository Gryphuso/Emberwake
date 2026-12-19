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

-- "The New Plague" (Ruins of Lordaeron) is not given until the whole "A Recipe For Death" chain (Silverpine Forest) is
-- done: its last part is the requirement.
ns.PatchQuest(95216, { requires = { 451 } })

-- (1.5.40) The quests of five new dungeons (Krol'dok Stronghold, The Drowned City, Alcaz Prison, Blackmaw Hold,
-- Shaper's Terrace) and a few of Dalaran's were only listed under their zone, so the dungeon showed no quests. Listed
-- under the dungeon too (Questie's Forever database puts them in the instance's zone), as copies marked as done inside it.
local INSTANCE_QUESTS = {
    alc = { 95262, 95263, 95309, 95483, 96332, 96334, 96337, 96376, 96377, 96379, 96381, 96772 },
    bmh = { 92065, 92066, 92069, 92070, 92343, 92344, 96246, 97173, 97198, 97327 },
    dal = { 96603, 96609, 96812 },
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

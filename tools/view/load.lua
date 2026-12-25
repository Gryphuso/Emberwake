-- Loads the whole addon for tools/view/view.py, on the client functions the quest chains need too (tools/chains/t_chains.lua
-- has the same stand-ins). SAVED: a saved variables file to use (for a realistic quest list), else a made-up character.
local function none() end
COMPLETED_Q = {}
if SAVED then dofile(SAVED) end
ATLASES = { QuestNormal = true, QuestTurnin = true, Options_HorizontalDivider = true, ["UI-HUD-ActionBar-IconFrame"] = true, ["common-icon-zoomin"] = true, ["common-icon-zoomout"] = true,
    ["common-icon-redx"] = true, ["QuestLog-icon-setting"] = true }
C_QuestLog.IsQuestFlaggedCompleted = function(id) return COMPLETED_Q[id] or false end
C_QuestLog.GetAllCompletedQuestIDs = function() local t = {} for id in pairs(COMPLETED_Q) do t[#t + 1] = id end return t end
C_QuestLog.GetQuestTagInfo = none
C_QuestLog.GetTitleForQuestID = function(id) return QUESTS[id] and QUESTS[id][1] end
C_QuestLog.RequestLoadQuestByID = none
C_QuestLog.ReadyForTurnIn = function(id) return QCOMPLETE and QCOMPLETE[id] or false end
C_QuestLog.GetSelectedQuest = function() return 0 end
C_QuestLog.IsQuestFlaggedCompletedOnAccount = function() return false end
function GetQuestsCompleted() local t = {} for id in pairs(COMPLETED_Q) do t[id] = true end return t end
function C_Map.GetAreaInfo(a) return "Area " .. tostring(a) end
function C_Map.GetWorldPosFromMapPos() return 0, { x = 0, y = 0, GetXY = function() return 0, 0 end } end
C_Map.GetUserWaypoint, C_Map.SetUserWaypoint = none, none
function C_Map.CanSetUserWaypointOnMap() return true end
function UnitPosition() return 0, 0, 0, 0 end
function UnitExists() return false end
function UnitIsDeadOrGhost() return false end
function UnitSex() return 2 end
function UnitXP() return 100 end
function UnitXPMax() return 1000 end
function GetMoney() return 0 end
function GetCursorPosition() return 0, 0 end
function GetUnitSpeed() return 0 end
function GetScreenWidth() return ROOT_W end
function GetScreenHeight() return ROOT_H end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
function IsMouseButtonDown() return false end
function BreakUpLargeNumbers(n) local s = tostring(n) return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")) end
function GetCoinTextureString(n) return math.floor(n / 10000) .. "g" end
GetProfessions, GetSkillLineInfo, GetFactionInfoByID, GetBindingKey, GameTooltip_Hide, PlaySound = none, none, none, none, function() GameTooltip:Hide() end, none
function GetNumSkillLines() return 0 end
function GetNumFactions() return 0 end
function GetItemQualityColor() return 1, 1, 1, "ffffffff" end
function GetQuestDifficultyColor(l) local d = l - UnitLevel("player")
    if d >= 5 then return { r = 1, g = .1, b = .1 } elseif d >= 3 then return { r = 1, g = .5, b = .25 } elseif d >= -2 then return { r = 1, g = .82, b = 0 } elseif d >= -9 then return { r = .25, g = .75, b = .25 } end
    return { r = .5, g = .5, b = .5 } end
function IsInGroup() return false end
function IsInRaid() return false end
function GetNumGroupMembers() return 0 end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a or 1 } end
function Mixin(t, ...) for _, m in ipairs({ ... }) do for k, v in pairs(m) do t[k] = v end end return t end
function tinsert(t, ...) table.insert(t, ...) end
function tremove(t, i) return table.remove(t, i) end
format, strlower, strfind, strsub, strupper, gsub, max, min, floor, abs = string.format, string.lower, string.find, string.sub, string.upper, string.gsub, math.max, math.min, math.floor, math.abs
LOCALIZED_CLASS_NAMES_MALE = { MAGE = "Mage", WARRIOR = "Warrior" }
CLOSE, STANDARD_TEXT_FONT = "Close", "Fonts\\FRIZQT__.TTF"
Enum.UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4, Micro = 5, Orphan = 6 }
REP_OK = true
LOADED = { Questie = true }
EW = {}
local files = {}
for line in io.lines(ROOT .. "/Emberwake.toc") do
    line = line:gsub("\r", "")
    local v = line:match("^## Version: *([%d%.]+)")
    if line:match("%.lua$") then files[#files + 1] = (line:gsub("\\", "/")) end
end
function TRY(what, fn, ...) local ok, err = xpcall(fn, function(e) return tostring(e) .. "\n" .. debug.traceback() end, ...) if not ok then print("ERROR in " .. what .. ": " .. err) end return ok end
-- a character for the pictures: level 45 mage, quests in every state
PLAYER.level = LEVEL or 45
MAPS = nil
function SETLOG(list) QUESTLOG, WATCHES, QCOMPLETE, QOBJECTIVES = {}, {}, {}, {}
    for _, q in ipairs(list) do
        if type(q) == "string" then QUESTLOG[#QUESTLOG + 1] = { header = q } else
            local row = QUESTS[q[1]]
            QUESTLOG[#QUESTLOG + 1] = { id = q[1], level = row and row[5] or 40, title = row and row[1] or ("Quest " .. q[1]) }
            ACTIVE[q[1]] = { }
            if not q.untracked then WATCHES[#WATCHES + 1] = q[1] end
            QCOMPLETE[q[1]] = q.done or false
            QOBJECTIVES[q[1]] = q.obj or {}
        end
    end
end
if SETUP then SETUP() end
for _, f in ipairs(files) do TRY(f, assert(loadfile(ROOT .. "/" .. f)), "Emberwake", EW) end
TRY("ADDON_LOADED", FIRE, "ADDON_LOADED", "Emberwake")
TRY("PLAYER_LOGIN", FIRE, "PLAYER_LOGIN")
TRY("PLAYER_ENTERING_WORLD", FIRE, "PLAYER_ENTERING_WORLD")
TRY("8 s", ADVANCE, 8)

-- QuestReady: is a grey (low-level) quest's reward still useful to you?
--   * a bag (soul bags only for warlocks)
--   * an item your class can use with a higher item level than what you wear in that slot,
--     or the slot is empty
-- Reward lists: Rewards.lua (item IDs per quest, from Completao's data).

local ADDON, ns = ...

local GetInfo        = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local RequestLoad    = C_Item and C_Item.RequestLoadItemDataByID

local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}

local cache = {}          -- itemId -> "bag" | "upgrade" | false   (kept until your gear changes)
local scans, scanFails = 0, 0

function ns.ResetHandy()
    cache = {}
end

function ns.HandyInfo()
    local n = 0
    for _ in pairs(cache) do n = n + 1 end
    return ("%d items judged, %d tooltip scans, %d scan failures"):format(n, scans, scanFails)
end

-- A hidden tooltip: red text on an item means your character can't use it (armor or weapon type,
-- class, ...). "Requires level" is ignored: rewards of grey quests are below your level anyway.
local scan
local function canUse(itemId)
    if not scan then
        scan = CreateFrame("GameTooltip", "QuestReadyScanTip", nil, "GameTooltipTemplate")
    end
    scans = scans + 1
    scan:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
    scan:ClearLines()
    local ok
    if scan.SetItemByID then
        ok = pcall(scan.SetItemByID, scan, itemId)
    else
        ok = pcall(scan.SetHyperlink, scan, "item:" .. itemId)
    end
    if not ok or scan:NumLines() == 0 then
        scanFails = scanFails + 1
        return true     -- can't tell: the item level comparison decides
    end
    local levelWord = (LEVEL or "Level"):lower()
    for i = 2, scan:NumLines() do
        for _, side in ipairs({ "Left", "Right" }) do
            local fs = _G["QuestReadyScanTipText" .. side .. i]
            local text = fs and fs:IsShown() and fs:GetText()
            if type(text) == "string" and text ~= "" then
                local r, g, b = fs:GetTextColor()
                if r and r > 0.9 and g < 0.2 and b < 0.2 and not text:lower():find(levelWord, 1, true) then
                    return false
                end
            end
        end
    end
    return true
end

local function itemLevel(itemOrLink)
    if GetDetailedItemLevelInfo then
        local l = ns.safe(GetDetailedItemLevelInfo, itemOrLink)
        if l then return l end
    end
    local _, _, _, l = GetInfo(itemOrLink)
    return l
end

-- nil = item data not loaded yet (asked the game for it; a refresh follows when it arrives)
local function judge(itemId)
    local _, _, _, equipLoc, _, classID, subclassID = GetInfoInstant(itemId)
    if not classID then return false end
    if classID == 1 then -- container
        if subclassID == 0 then return "bag" end
        if subclassID == 1 and select(2, UnitClass("player")) == "WARLOCK" then return "bag" end
        return false
    end
    local slots = equipLoc and SLOTS[equipLoc]
    if not slots then return false end
    local name, _, _, ilvl = GetInfo(itemId)
    if not name then
        if RequestLoad then pcall(RequestLoad, itemId) end
        ns.waitingForItems = true
        return nil
    end
    ilvl = itemLevel(itemId) or ilvl or 0
    local better = false
    for _, slot in ipairs(slots) do
        local skip = false
        if slot == 17 then
            -- off-hand items don't help while you wield a two-hander
            local mh = GetInventoryItemLink("player", 16)
            local mhLoc = mh and select(4, GetInfoInstant(mh))
            if mhLoc == "INVTYPE_2HWEAPON" then skip = true end
        end
        if not skip then
            local link = GetInventoryItemLink("player", slot)
            if not link or ilvl > (itemLevel(link) or 0) then better = true end
        end
    end
    if not better then return false end
    return canUse(itemId) and "upgrade" or false
end

-- Returns { kind = "bag"|"upgrade", item = itemId } when a reward of this quest is still useful.
function ns.HandyReward(questId)
    local items = ns.REWARD_ITEMS and ns.REWARD_ITEMS[questId]
    if not items then return nil end
    for _, itemId in ipairs(items) do
        local v = cache[itemId]
        if v == nil then
            local ok, res = pcall(judge, itemId)
            if not ok then v = false else v = res end
            if v ~= nil then cache[itemId] = v end
        end
        if v then return { kind = v, item = itemId } end
    end
end

-- Item data arrives later for items you've never seen: look again then
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "GET_ITEM_INFO_RECEIVED")
ev:SetScript("OnEvent", ns.Protect("handy", function()
    if ns.waitingForItems then
        ns.waitingForItems = false
        if ns.ready and ns.db.hideTrivial then ns.ScheduleRefresh(3) end
    end
end))

-- QuestReady: quest info on the quest giver itself
-- Mousing over an NPC in the world shows the same quest lines as its map marker, in short.

local ADDON, ns = ...

local function keyFor(guid)
    if not guid or (issecretvalue and issecretvalue(guid)) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    id = tonumber(id)
    if id and (kind == "Creature" or kind == "Vehicle") then return "m" .. id end
end

-- (1.5.47) Mob id -> the drop markers (quest-starting items, see getDropStarter in Core.lua) it counts for; built
-- once the markers are, again when their number changes.
local dropIndex, dropCount = {}, -1
local function dropStartersOf(npcId)
    local n = 0
    for _, st in pairs(ns.starters) do if st and st.kind == "drop" then n = n + 1 end end
    if n ~= dropCount then
        dropCount, dropIndex = n, {}
        for _, st in pairs(ns.starters) do
            if st and st.kind == "drop" and ns.I then
                for _, mob in ipairs(ns.I(st.id, "npcDrops") or {}) do
                    local l = dropIndex[mob]
                    if not l then l = {}; dropIndex[mob] = l end
                    l[#l + 1] = st
                end
            end
        end
    end
    return dropIndex[npcId]
end
-- The items this mob drops that lead to a quest with a drop marker right now: { item = name, quest = id }
local function dropLines(npcId)
    local out = {}
    if not npcId then return out end
    for _, st in ipairs(dropStartersOf(npcId) or {}) do
        for _, e in ipairs(ns.ShownQuests(st, ns.ctx)) do
            if e.r.state == "drop" and not e.r.hidden then out[#out + 1] = { item = st.name, quest = e.id } end
        end
    end
    return out
end

local function addUnit(tooltip)
    if tooltip ~= GameTooltip then return end
    if not (ns.ready and ns.ctx and ns.db and ns.db.npcTooltip and ns.db.enabled) then return end
    if IsInInstance and IsInInstance() then return end   -- tooltip data is restricted in instances
    local unit
    if tooltip.GetUnit then
        local ok, _, u = pcall(tooltip.GetUnit, tooltip)
        if ok then unit = u end
    end
    if issecretvalue and unit and issecretvalue(unit) then unit = nil end
    local ok, guid = pcall(UnitGUID, unit or "mouseover")
    local key = ok and keyFor(guid)
    local s = key and ns.starters[key]
    local list = s and ns.ShownQuests(s, ns.ctx) or {}
    -- (1.5.47) a mob that drops an item leading to a quest you can take: the same "drop" its map marker has
    local drops = key and dropLines(tonumber(key:sub(2))) or {}
    if #list == 0 and #drops == 0 then return end
    tooltip:AddLine(" ")
    for i, e in ipairs(list) do
        if i > 3 then
            tooltip:AddLine(("+%d more quests"):format(#list - 3), 0.6, 0.6, 0.6)
            break
        end
        ns.AddQuestLines(tooltip, ns.ctx, e.id, e.r, true)
    end
    for _, d in ipairs(drops) do
        tooltip:AddLine(("Drops %s: %s%s"):format(d.item, ns.QuestLevelText and ns.QuestLevelText(d.quest) or "",
            ns.QuestName(d.quest)), 1, 0.82, 0.25, true)
    end
    tooltip:Show()
end

function ns.HookNPCTooltip()
    local handler = ns.Protect("npcTooltip", addUnit)
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
        and Enum.TooltipDataType.Unit then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip) handler(tooltip) end)
    elseif GameTooltip and GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetUnit") then
        GameTooltip:HookScript("OnTooltipSetUnit", handler)
    end
end

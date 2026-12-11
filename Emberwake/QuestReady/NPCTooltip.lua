-- QuestReady: quest info on the quest giver itself
-- Mousing over an NPC in the world shows the same quest lines as its map marker, in short.

local ADDON, ns = ...

local function keyFor(guid)
    if not guid or (issecretvalue and issecretvalue(guid)) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    id = tonumber(id)
    if id and (kind == "Creature" or kind == "Vehicle") then return "m" .. id end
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
    if not s then return end
    local list = ns.ShownQuests(s, ns.ctx)
    if #list == 0 then return end
    tooltip:AddLine(" ")
    for i, e in ipairs(list) do
        if i > 3 then
            tooltip:AddLine(("+%d more quests"):format(#list - 3), 0.6, 0.6, 0.6)
            break
        end
        ns.AddQuestLines(tooltip, ns.ctx, e.id, e.r, true)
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

dofile(SIM .. "/lib.lua")
local ns = boot({ level = 10 })
local byNpc, n = {}, 0
for qid, r in pairs(ns.ctx.cache) do
    if r and r.state == "handinMissing" then
        local s = ns.questStarters[qid][1]
        byNpc[s.key] = byNpc[s.key] or { name = s.name, quests = {} }
        table.insert(byNpc[s.key].quests, ("[%d] %s (req %d)"):format(r.qLevel, ns.QuestName(qid), r.reqLevel))
    end
end
for key, e in pairs(byNpc) do
    n = n + 1
    table.sort(e.quests)
    print(key, e.name, #e.quests, e.quests[1], e.quests[2] or "", e.quests[3] or "")
end
print("quest givers:", n)

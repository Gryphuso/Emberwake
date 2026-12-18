dofile(SIM .. "/lib.lua")
local combos = {
    { race = "Human", class = "MAGE", faction = "Alliance" }, { race = "NightElf", class = "DRUID", faction = "Alliance" },
    { race = "Dwarf", class = "PALADIN", faction = "Alliance" }, { race = "Gnome", class = "WARLOCK", faction = "Alliance" },
    { race = "Orc", class = "SHAMAN", faction = "Horde" }, { race = "Scourge", class = "PRIEST", faction = "Horde" },
    { race = "Tauren", class = "HUNTER", faction = "Horde" }, { race = "Troll", class = "ROGUE", faction = "Horde" },
}
local levels = { 1, 6, 10, 15, 25, 40, 60 }
local worst = 0
for _, combo in ipairs(combos) do
    for _, level in ipairs(levels) do
        combo.level = level
        combo.profs = (level >= 15) and { [333] = 60, [185] = 50, [129] = 50 } or {}
        local ns = boot(combo)
        local c, ctx = counts(ns), ns.ctx
        worst = math.max(worst, ns.lastRefreshMs or 0)
        local bad = { reason = 0, far = 0, questlocked = 0, drop = 0, why = 0, whyShown = 0, starter = 0 }
        for qid, r in pairs(ctx.cache) do
            if r then
                if r.state == "locked" then
                    if #r.reasons == 0 then bad.reason = bad.reason + 1 end
                    if r.reqLevel > level + ns.db.lockedLevelRange then bad.far = bad.far + 1 end
                    for _, re in ipairs(r.reasons) do if re.quests then bad.questlocked = bad.questlocked + 1 end end
                end
                if r.state == "drop" and r.qLevel > 0 and r.qLevel < level - 3 then
                    local why = ns.WhyRelevantWhenGrey(qid, ns.Q(qid, "requiredSkill"))
                    if why ~= "class" and why ~= "profession" then bad.drop = bad.drop + 1 end
                end
                if ns.WhyHidden(qid) ~= nil then bad.whyShown = bad.whyShown + 1; if bad.whyShown < 3 then print("   shown but why says:", qid, r.state, ns.WhyHidden(qid)) end end
            end
        end
        -- every quest in the database: either it has a marker, or /qready why can say why not
        for qid in pairs(QUESTS) do
            if not ctx.cache[qid] or ctx.cache[qid] == false then
                local why = ns.WhyHidden(qid)
                if type(why) ~= "string" then bad.why = bad.why + 1; if bad.why < 4 then print("   no reason for", qid, ns.QuestName(qid)) end end
            end
        end
        -- every quest giver with a state has at least one shown quest, and appears in a cluster of each of its maps
        local maps = 0
        for m in pairs(ns.mapIndex) do
            maps = maps + 1
            local inCluster = {}
            for _, cl in ipairs(ns.ClustersFor(m, 1.3, 1.9)) do for _, s in ipairs(cl.starters) do inCluster[s] = true end end
            for _, s in ipairs(ns.mapIndex[m]) do
                if s.state and not inCluster[s] then bad.starter = bad.starter + 1 end
                if s.state and #ns.ShownQuests(s, ctx) == 0 then bad.starter = bad.starter + 1 end
            end
        end
        local sum = 0
        for _, v in pairs(bad) do sum = sum + v end
        print(("%-8s %-7s L%-2d  avail=%-4d handin=%-2d drop=%-3d locked=%-3d handinMissing=%-3d %s"):format(
            combo.race, combo.class, level, c.available, c.handin, c.drop, c.locked, c.handinMissing, sum == 0 and "ok" or "BAD"))
        if sum > 0 then FAILS = FAILS + 1; for k, v in pairs(bad) do if v > 0 then print("   ", k, v) end end end
        noErrors(combo.race .. level)
    end
end
print(("slowest refresh: %.0f ms of work (spread over frames)"):format(worst))
print("FAILS", FAILS)

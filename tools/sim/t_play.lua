dofile(SIM .. "/lib.lua")
for _, who in ipairs({ { race = "Human", class = "MAGE", faction = "Alliance" } }) do
    who.level = 1
    local ns = boot(who)
    local done, perLevel = 0, {}
    for level = 1, 60 do
        PLAYER.level = level
        FIRE("PLAYER_LEVEL_UP", level); ADVANCE(4)
        local n = 0
        for round = 1, 12 do
            local took = 0
            for qid, r in pairs(ns.ctx.cache) do
                if r and r.state == "available" and not COMPLETE[qid] then
                    COMPLETE[qid] = true; took = took + 1
                    FIRE("QUEST_TURNED_IN", qid)
                end
            end
            if took == 0 then break end
            n = n + took
            ADVANCE(4)
        end
        perLevel[level] = n; done = done + n
        -- nothing completed may still have a marker
        for qid in pairs(COMPLETE) do
            if ns.ctx.cache[qid] then check(false, "completed quest still marked: " .. qid) break end
        end
    end
    local c = counts(ns)
    -- what is still locked behind a quest at 60 with everything done?
    ns.db.showQuestLocked = true; ns.SettingChanged("showQuestLocked"); ADVANCE(4)
    local stuck, why = 0, {}
    for qid, r in pairs(ns.ctx.cache) do
        if r and r.state == "locked" then for _, re in ipairs(r.reasons) do if re.quests then
            stuck = stuck + 1
            local nq, st = ns.NextStep(ns.ctx, r)
            local p = re.quests[1]
            local pr = ns.Evaluate(ns.ctx, p, true)
            local key
            if nq then key = "next: " .. tostring(ns.ctx.cache[nq] and ns.ctx.cache[nq].state) .. " / " .. tostring(ns.WhyHidden(nq))
            elseif pr and pr.state == "available" then key = "requirement available: " .. tostring(ns.WhyHidden(p))
            else key = "requirement " .. tostring(pr and pr.state) .. " / " .. tostring(ns.WhyHidden(p)) end
            key = key:sub(1, 110)
            why[key] = (why[key] or 0) + 1
            break end end end
    end
    for k, v in pairs(why) do print("     ", v, k) end
    print(("%s %s: played 1-60, %d quests completed through the markers; at 60: available=%d locked=%d handinMissing=%d drop=%d; chains still waiting on a quest: %d")
        :format(who.race, who.class, done, c.available, c.locked, c.handinMissing, c.drop, stuck))
    print("   per 10 levels:", perLevel[1] + perLevel[2], perLevel[10], perLevel[20], perLevel[30], perLevel[40], perLevel[50], perLevel[60])
    noErrors("playthrough " .. who.race)
end
print("FAILS", FAILS)

local O = EW.Options
for _, p in ipairs(O.PAGES) do TRY(p.id, function() O.Open(p.id); ADVANCE(.2); SHOT("set_" .. p.id, O.Frame()) end) end
print("templates", (function() local s = "" for k in pairs(TEMPLATES_USED) do s = s .. k .. " " end return s end)())
print("fonts?", next(UNKNOWN_FONTS))
for _, e in ipairs(QuestReadyDB and QuestReadyDB.errors or {}) do print("LOGGED", e.where, tostring(e.err or e.msg or e[1]):sub(1, 300)) for k, v in pairs(e) do print(k, tostring(v):sub(1, 200)) end end

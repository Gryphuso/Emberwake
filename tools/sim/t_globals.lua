local reads, writes = {}, {}
setmetatable(_G, { __index = function(_, k) reads[k] = true end, __newindex = function(t, k, v) writes[k] = true; rawset(t, k, v) end })
dofile(SIM .. "/t_features.lua")
setmetatable(_G, nil)
local r, w = {}, {}
for k in pairs(reads) do r[#r + 1] = tostring(k) end
for k in pairs(writes) do w[#w + 1] = tostring(k) end
table.sort(r); table.sort(w)
print("GLOBAL READS OF MISSING NAMES: " .. table.concat(r, " "))
print("GLOBAL WRITES: " .. table.concat(w, " "))

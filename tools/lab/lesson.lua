-- lua tools/lab/main.lua lesson <id> <nodes> [spare mirrors]
-- Can spare Mirrors be used to get around what a level teaches? Goes through the solutions and
-- counts: pieces used, those without one of the level's other pieces, and those in which a
-- Prism splits off fewer than two colors that are needed.
local Levels = require "game.level_book"
local S = require "sim"
local toSim = require("check").toSim

return function(a)
    local level = Levels.get(a[2])
    local b, bag = toSim(level)
    bag.M = (bag.M or 0) + tonumber(a[4] or level.spare and 0 or 2)
    local want = {}
    for t, n in pairs(bag) do want[t] = n end
    local _, list, complete, nodes = S.search(b, bag, tonumber(a[3]), 1e6)
    local byCount, without, weak, shown = {}, 0, 0, {}
    for _, s in ipairs(list) do
        byCount[s.n] = (byCount[s.n] or 0) + 1
        local has, prisms = {}, {}
        for cell, piece in s.s:gmatch("(%d+)(%S+)") do
            cell = tonumber(cell)
            for t, opts in pairs(S.OPT) do for _, o in ipairs(opts) do
                if o.s == piece then
                    local copy = {}
                    for k, v in pairs(o) do copy[k] = v end
                    copy.t = copy.t or t
                    b.c[cell], has[t] = copy, (has[t] or 0) + 1
                    if t == "P" then prisms[#prisms + 1] = copy end
                end
            end end
        end
        local missing = false
        for t, n in pairs(want) do if t ~= "M" and (has[t] or 0) < n then missing = true end end
        local bad = false
        for _, p in ipairs(prisms) do
            local used = 0
            for cut = 1, 3 do p.cut = cut; if not S.won(b, S.trace(b)) then used = used + 1 end end
            p.cut = nil
            bad = bad or used < 2
        end
        if missing then without = without + 1 end
        if bad then weak = weak + 1 end
        if (missing or bad) and #shown < 3 then shown[#shown + 1] = s.s end
        for cell in s.s:gmatch("(%d+)%S+") do b.c[tonumber(cell)] = nil end
    end
    local counts = {}
    for n = 0, 12 do if byCount[n] then counts[#counts + 1] = n .. " pieces: " .. byCount[n] end end
    print(("%-10s %d solutions%s, %d nodes; %s; missing a piece: %d, Prism wasted: %d  %s"):format(level.id, #list,
        complete and "" or " (search cut off)", nodes, table.concat(counts, ", "), without, weak, table.concat(shown, " ; ")))
end
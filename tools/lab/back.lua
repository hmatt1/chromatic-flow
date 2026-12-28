-- Every answer of a level that doesn't change over time, found from the rings backwards; answers.lua uses it.
--
--   lua tools/lab/main.lua back <id> [nodes]      how many there are, and is that all?
--
-- A ring that isn't content needs another piece on one of the squares light could come to it from. So only
-- those are tried, and a square that has been tried stays empty after that: every board comes up once. That
-- is much less than sim.lua goes through. Like there, the glass of a Boost is only followed to where it
-- stands still, so what is found is "perhaps" an answer: the game itself has to run it.
local Levels = require "game.level_book"
local Solver, Objects = require "game.solver", require "game.objects"

local EMPTY, LAMP, MIRROR, ORB, PRISM, BOOST, STEEL, RING = 0, 1, 2, 3, 4, 5, 6, 7
local KIND = { SOURCE = LAMP, MIRROR = MIRROR, ORB = ORB, PRISM = PRISM, BOOSTER = BOOST, WALL = STEEL }
local FACE = { N = 0, E = 1, S = 2, W = 3 }
local SLASH, BACK = { [0] = 3, 2, 1, 0 }, { [0] = 1, 0, 3, 2 }        -- by the side light comes in: where it goes out
local FADE = math.exp(-Solver.DECAY)
local Rules = Objects.Rules
local floor, min, sqrt = math.floor, math.min, math.sqrt

local function has(mask, f) return floor(mask / 2 ^ f) % 2 == 1 end

-- What a Light gives, by number: first those a player can choose
local COLORS, NUMBER = {}, {}
for c in ("RGBYMCWOV"):gmatch(".") do NUMBER[c] = #COLORS + (COLORS[0] and 1 or 0); COLORS[NUMBER[c]] = Objects.LIGHTS[c] end

-- All ways a kind of piece can be set: { kind, a, b, name as in levels.lua }
local OPTIONS = {}
do
    local names, ways = { [0] = "N", "E", "S", "W" }, { [0] = "^", ">", "v", "<" }
    local function add(kind, a, b, name) OPTIONS[kind] = OPTIONS[kind] or {}; table.insert(OPTIONS[kind], { kind, a, b, name }) end
    for c = 0, 2 do for d = 0, 3 do add(LAMP, c, d, ("RGB"):sub(c + 1, c + 1) .. ways[d]) end end      -- the player's own
    add(MIRROR, 0, 0, "/"); add(MIRROR, 1, 0, "\\")
    for mask = 0, 14 do                        -- with all four it does the same as with none
        local name = "@"
        for f = 0, 3 do if has(mask, f) then name = name .. names[f] end end
        add(ORB, mask, 0, name)
    end
    for i = 0, 3 do
        add(PRISM, i, 0, "%" .. names[i])
        for _, f in ipairs({ (i + 1) % 4, (i + 3) % 4 }) do add(BOOST, i, f, "+" .. names[i] .. names[f]) end
    end
    add(STEEL, 0, 0, "#")
end
local function option(p)                       -- a piece of the game as one of these
    local c, kind = p.config, KIND[p.type]
    if kind == LAMP then return { LAMP, NUMBER[c.color], FACE[c.dir], c.color } end        -- of any color
    for _, o in ipairs(OPTIONS[kind]) do
        if Levels.same(p, Levels.pieces("1,1 " .. o[4])[1]) then return o end
    end
    error("what is a " .. p.type .. "?")
end

local function smooth(x) if x >= 1 then return 1 end return x * x * (3 - 2 * x) end
local function gain(own, p, q) local x = own - (p + q) / 2; if x >= 0 then return 1 + 2 * smooth(x) end return 1 - smooth(-2 * x) end

local Back = {}

-- Calls found(text) for every answer, written as Levels.pieces reads it. Returns whether that is all of them, and
-- how many boards were tried. With a limit on those it is a sample: what is tried first is mixed.
function Back.search(level, nodes, found)
    local l = Levels.read(level)
    local w, h = l.w, l.h
    local size = w * h
    local kind, A, B, frozen, name = {}, {}, {}, {}, {}
    for c = 0, size - 1 do kind[c], A[c], B[c], frozen[c] = EMPTY, 0, 0, false end
    local function put(c, o) kind[c], A[c], B[c], name[c] = o[1], o[2], o[3], o[4] end
    for _, p in pairs(l.fixed) do put((p.y - 1) * w + p.x - 1, option(p)) end
    local rings = {}
    for i, r in ipairs(l.rings) do
        local c, t = (r.y - 1) * w + r.x - 1, r.target
        kind[c] = RING
        rings[i] = { c = c, d = FACE[r.entryDir], t.r, t.g, t.b, size = sqrt(t.r ^ 2 + t.g ^ 2 + t.b ^ 2), min = r.min or 0.1, match = r.match or 0.96 }
    end
    local bag, most = { 0, 0, 0, 0, 0, 0 }, 0
    for type, n in pairs(l.give) do bag[KIND[type]] = n; most = most + n end
    local nextTo = {}                          -- by square * 4 + way
    for c = 0, size - 1 do
        local x, y = c % w, floor(c / w)
        nextTo[c * 4] = y > 0 and c - w or -1; nextTo[c * 4 + 1] = x < w - 1 and c + 1 or -1
        nextTo[c * 4 + 2] = y < h - 1 and c + w or -1; nextTo[c * 4 + 3] = x > 0 and c - 1 or -1
    end

    -- Light, one color after the other: by square * 4 + way
    local R, G, L, gr, gg, gl, steps = {}, {}, {}, {}, {}, {}, 0
    local function go(c, d, r, g, b)
        while true do
            c = nextTo[c * 4 + d]
            if c < 0 then return end
            r, g, b = r * FADE, g * FADE, b * FADE
            if r + g + b < 0.004 then return end
            local at, k = c * 4 + d, kind[c]
            R[at], G[at], L[at] = R[at] + r, G[at] + g, L[at] + b
            if k ~= EMPTY then
                steps = steps + 1
                if steps > 500 then return end
                local f, a = (d + 2) % 4, A[c]
                if k == MIRROR then d = a == 0 and SLASH[f] or BACK[f]
                elseif k == ORB then
                    if has(a, f) then return end
                    local n = 0
                    for e = 0, 3 do if has(a, e) then n = n + 1 end end
                    for e = 0, 3 do if has(a, e) then go(c, e, r / n, g / n, b / n) end end
                    return
                elseif k == PRISM then
                    if f ~= a then return end
                    if r > 0 then go(c, (f + 1) % 4, r, 0, 0) end
                    if g > 0 then go(c, d, 0, g, 0) end
                    if b > 0 then go(c, (f + 3) % 4, 0, 0, b) end
                    return
                elseif k == BOOST then
                    if f ~= a then return end
                    r, g, b = r * gr[c], g * gg[c], b * gl[c]
                    local more = Objects.limit(r + g + b)
                    r, g, b = r * more, g * more, b * more
                else return end
            end
        end
    end
    local lamps, boosts = {}, {}
    local function light()
        for at = 0, size * 4 - 1 do R[at], G[at], L[at] = 0, 0, 0 end
        steps = 0
        for i = 1, #lamps do
            local c = lamps[i]
            local v = COLORS[A[c]]
            go(c, B[c], v[1] * Solver.LAMP, v[2] * Solver.LAMP, v[3] * Solver.LAMP)
        end
    end
    -- Is a ring content? 0 no, 1 nearly, 2 yes
    local function ok(ring)
        local at = ring.c * 4 + ring.d
        local r, g, b = R[at], G[at], L[at]
        local all = r + g + b
        if all < ring.min * 0.9 then return 0 end
        local fit = (r * ring[1] + g * ring[2] + b * ring[3]) / (sqrt(r * r + g * g + b * b) * ring.size)
        if fit < ring.match - 0.008 then return 0 end
        return all >= ring.min * 1.05 and fit >= ring.match + 0.0015 and 2 or 1
    end
    local function rate()
        local least = 2
        for i = 1, #rings do least = min(least, ok(rings[i])); if least == 0 then return 0 end end
        return least
    end
    local glass = {}
    local function won()
        for i = #lamps, 1, -1 do lamps[i] = nil end
        for i = #boosts, 1, -1 do boosts[i] = nil end
        for c = 0, size - 1 do
            if kind[c] == LAMP then lamps[#lamps + 1] = c
            elseif kind[c] == BOOST then boosts[#boosts + 1] = c; gr[c], gg[c], gl[c] = 1, 1, 1 end
        end
        light()
        if #boosts == 0 then return rate() end
        for i = 1, #boosts * 3 do glass[i] = 0 end
        local best, still = 0, false
        for round = 0, 39 do
            local change = 0
            for i = 1, #boosts do
                local c, n = boosts[i], i * 3 - 2
                local side, beam = c * 4 + (B[c] + 2) % 4, c * 4 + (A[c] + 2) % 4
                local k = Rules.FILL / (Rules.WASH * (R[beam] + G[beam] + L[beam]) + Rules.LEAK)
                local r, g, b = R[side] * k, G[side] * k, L[side] * k
                local sum, step = math.max(1, r + g + b), round < 8 and 1 or 0.5
                r, g, b = (r / sum - glass[n]) * step, (g / sum - glass[n + 1]) * step, (b / sum - glass[n + 2]) * step
                change = change + math.abs(r) + math.abs(g) + math.abs(b)
                r, g, b = glass[n] + r, glass[n + 1] + g, glass[n + 2] + b
                glass[n], glass[n + 1], glass[n + 2] = r, g, b
                gr[c], gg[c], gl[c] = gain(r, g, b), gain(g, r, b), gain(b, r, g)
            end
            if change < 0.004 then still = true; break end
            light()
            if round > 1 and rate() > 0 then best = 1 end
        end
        return still and rate() or math.max(best, min(rate(), 1))
    end

    -- Free squares light could come to this ring from, as a list
    local seen, stack = {}, {}
    local function cone(ring)
        for at = 0, size * 4 - 1 do seen[at] = false end
        local out, is, n = {}, {}, 1
        stack[1] = ring.c * 4 + ring.d
        seen[stack[1]] = true
        while n > 0 do
            local s = stack[n]; n = n - 1
            local d = s % 4
            local q = nextTo[s - d + (d + 2) % 4]
            if q >= 0 then
                local k, a = kind[q], A[q]
                local function push(way) local at = q * 4 + way; if not seen[at] then seen[at] = true; n = n + 1; stack[n] = at end end
                if k == EMPTY then
                    if not is[q] and not frozen[q] then is[q] = true; out[#out + 1] = q end
                    push(d)
                elseif k == MIRROR then push(((a == 0 and SLASH[d] or BACK[d]) + 2) % 4)
                elseif k == ORB then if has(a, d) then for f = 0, 3 do if not has(a, f) then push((f + 2) % 4) end end end
                elseif k == PRISM then if d ~= a then push((a + 2) % 4) end
                elseif k == BOOST then if d == (a + 2) % 4 then push((a + 2) % 4); push((B[q] + 2) % 4) end end
            end
        end
        return out
    end
    -- The fewest pieces that could bring a color to a ring, if that isn't more than cap
    local need = {}
    local function near(ring, color, cap)
        for at = 0, size * 4 - 1 do need[at] = 99 end
        local levels, turns = { [0] = { ring.c * 4 + ring.d } }, bag[MIRROR] + bag[ORB] + bag[PRISM] > 0
        need[levels[0][1]] = 0
        for k = 0, cap do
            local list, i = levels[k] or {}, 1
            while i <= #list do
                local s = list[i]; i = i + 1
                if need[s] >= k then
                    local d = s % 4
                    local q = nextTo[s - d + (d + 2) % 4]
                    if q >= 0 then
                        local what, a = kind[q], A[q]
                        local function push(way, cost)
                            local at = q * 4 + way
                            if need[at] > cost then
                                need[at] = cost
                                if cost <= cap then if cost == k then list[#list + 1] = at else levels[cost] = levels[cost] or {}; table.insert(levels[cost], at) end end
                            end
                        end
                        if what == LAMP then if B[q] == d and COLORS[a][color + 1] > 0 then return true end
                        elseif what == EMPTY then
                            push(d, k)
                            if not frozen[q] then
                                if bag[LAMP] > 0 and k < cap then return true end
                                if turns then push((d + 1) % 4, k + 1); push((d + 3) % 4, k + 1) end
                            end
                        elseif what == MIRROR then push(((a == 0 and SLASH[d] or BACK[d]) + 2) % 4, k)
                        elseif what == ORB then if has(a, d) then for f = 0, 3 do if not has(a, f) then push((f + 2) % 4, k) end end end
                        elseif what == PRISM then
                            if d == (color == 0 and (a + 1) % 4 or color == 1 and (a + 2) % 4 or (a + 3) % 4) then push((a + 2) % 4, k) end
                        elseif what == BOOST then if d == (a + 2) % 4 then push((a + 2) % 4, k) end end
                    end
                end
            end
            levels[k] = list
        end
        return false
    end

    local placed, tried, stop = {}, 0, false
    local function write()
        for i = 1, #placed do                         -- does it do without one of them?
            local c = placed[i]
            local k = kind[c]
            kind[c] = EMPTY
            local more = won() == 2
            kind[c] = k
            if more then return end
        end
        local out = {}
        for i, c in ipairs(placed) do out[i] = ("%d,%d %s"):format(c % w + 1, floor(c / w) + 1, name[c]) end
        table.sort(out)
        found(table.concat(out, "  "))
    end
    local tasks, split = {}, most > 2 and 2 or 99
    local function visit(left, collect)
        if collect and #placed == split then
            local task = { left = left, frozen = {}, placed = {} }
            for c = 0, size - 1 do if frozen[c] then task.frozen[#task.frozen + 1] = c end end
            for i, c in ipairs(placed) do task.placed[i] = { c, { kind[c], A[c], B[c], name[c] } } end
            tasks[#tasks + 1] = task
            return
        end
        tried = tried + 1
        if nodes and tried > nodes then stop = true; return end
        local state, open, sure = won(), {}, false
        for i, ring in ipairs(rings) do
            local s = ok(ring)
            if s < 2 then open[#open + 1] = { ring, s == 0 }; sure = sure or s == 0 end
        end
        if state > 0 and #placed > 0 then write(); if state == 2 then return end end
        if left == 0 then return end
        local best
        if #open == 0 then
            best = {}
            for c = 0, size - 1 do if kind[c] == EMPTY and not frozen[c] then best[#best + 1] = c end end
        else
            for _, o in ipairs(open) do
                for color = 0, 2 do if o[1][color + 1] > 0 and not near(o[1], color, left) then return end end
            end
            local dark, count = 0, {}
            for _, o in ipairs(open) do if o[2] or not sure then
                local list = cone(o[1])
                if #list == 0 and o[2] then return end
                if #list > 0 and (not best or #list < #best) then best = list end
                if o[2] then dark = dark + 1; for _, c in ipairs(list) do count[c] = (count[c] or 0) + 1 end end
            end end
            best = best or {}
            if left == 1 and sure then                -- the last one has to do for all of them
                local all = {}
                for c, n in pairs(count) do if n == dark then all[#all + 1] = c end end
                best = all
            end
        end
        table.sort(best)
        local put_ = {}
        for _, c in ipairs(best) do
            for type = 1, 6 do if bag[type] > 0 then
                bag[type] = bag[type] - 1
                placed[#placed + 1] = c
                for _, o in ipairs(OPTIONS[type]) do put(c, o); visit(left - 1, collect); if stop then break end end
                placed[#placed] = nil
                kind[c] = EMPTY
                bag[type] = bag[type] + 1
            end end
            frozen[c] = true; put_[#put_ + 1] = c
            if stop then break end
        end
        for _, c in ipairs(put_) do frozen[c] = false end
    end
    visit(most, true)
    local seed = 88172
    for i = #tasks, 2, -1 do                          -- mixed, in the same way every time
        seed = (seed * 16807) % 2147483647
        local k = seed % i + 1
        tasks[i], tasks[k] = tasks[k], tasks[i]
    end
    for _, task in ipairs(tasks) do
        if stop then break end
        for _, c in ipairs(task.frozen) do frozen[c] = true end
        for i, p in ipairs(task.placed) do put(p[1], p[2]); placed[i] = p[1]; bag[p[2][1]] = bag[p[2][1]] - 1 end
        visit(task.left, false)
        for i, p in ipairs(task.placed) do kind[p[1]] = EMPTY; placed[i] = nil; bag[p[2][1]] = bag[p[2][1]] + 1 end
        for _, c in ipairs(task.frozen) do frozen[c] = false end
    end
    return not stop, tried
end

return setmetatable(Back, { __call = function(_, a)
    local n, started = 0, os.clock()
    local all, tried = Back.search(assert(Levels.get(a[2]), "which level?"), tonumber(a[3]), function() n = n + 1 end)
    print(("%-10s %d answers%s, %d boards, %.0f s"):format(a[2], n, all and "" or " (search cut off)", tried, os.clock() - started))
end })

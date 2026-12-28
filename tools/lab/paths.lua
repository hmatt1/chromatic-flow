-- lua tools/lab/main.lua paths <id> [extra mirrors] [show]
-- For levels with nothing but Mirrors: every solution there is, never cut off, and how many of
-- them use what the chapter is about. Follows one beam after the other and decides about a
-- square only when light gets there, so it is quick where sim.lua has to give up.
--
--   both sides   a Mirror is lit on both sides          two paths   ... by two different beams
--   cross        two beams go through the same empty square
--   ideas        as in spare.lua: the same Mirrors in other squares are one idea
--   shapes       the ways the beams turn, one after the other, and which corners they share
local Levels = require "game.level_book"
local Objects = require "game.objects"
local Solver, Goals = require "game.solver", require "game.goals"

local DX, DY = { N = 0, E = 1, S = 0, W = -1 }, { N = -1, E = 0, S = 1, W = 0 }
local TURN = {}                                   -- by way of travel
for name, orient in pairs({ ["/"] = "NW", ["\\"] = "NE" }) do
    TURN[name] = {}
    for from, to in pairs(Objects.MIRROR_REDIRECT[orient]) do TURN[name][Objects.Dir.opposite(from)] = to end
end
-- How far a beam gets before a ring no longer sees it
local REACH = math.floor(math.log(Solver.LAMP / Goals.FAINT) / Solver.DECAY)

-- What color a ring wants, as the letter of a Light
local function letter(target)
    local all = target.r + target.g + target.b
    for c, v in pairs(Objects.LIGHTS) do
        if math.abs(v[1] - target.r / all) + math.abs(v[2] - target.g / all) + math.abs(v[3] - target.b / all) < 0.01 then return c end
    end
end

local P = {}

local function read(level)
    local l, b = Levels.read(level), { fixed = {}, rings = {}, sources = {} }
    b.w, b.h, b.give = l.w, l.h, l.give.MIRROR or 0
    for _, p in pairs(l.fixed) do
        local at = (p.y - 1) * l.w + p.x
        if p.type == "SOURCE" then b.fixed[at] = "#"; b.sources[#b.sources + 1] = { x = p.x, y = p.y, d = p.config.dir, c = p.config.color }
        elseif p.type == "WALL" then b.fixed[at] = "#"
        else assert(p.type == "MIRROR", "only for levels with nothing but Mirrors"); b.fixed[at] = p.config.orient == "NW" and "/" or "\\" end
    end
    for _, r in ipairs(l.rings) do
        local at = (r.y - 1) * l.w + r.x
        b.rings[at] = { x = r.x, y = r.y, d = r.entryDir, c = letter(r.target) }
        b.fixed[at] = "*"
    end
    -- Every beam goes to one ring. If two have the same color, either may go to either
    local n = 0
    for _ in pairs(b.rings) do n = n + 1 end
    assert(n == #b.sources, "a ring for every Light")
    table.sort(b.sources, function(p, q) if p.c ~= q.c then return p.c < q.c end return p.y * 100 + p.x < q.y * 100 + q.x end)
    return b
end

local function takes(b, s, at, d) return b.rings[at].c == s.c and b.rings[at].d == d end

-- Follows the beams with these mirrors. Returns nil if a ring stays dark, or what they did
local function follow(b, mirrors)
    local seen, straight, out = {}, {}, { shape = {}, length = 0 }
    for n, s in ipairs(b.sources) do
        local x, y, d, steps, shape = s.x, s.y, s.d, 0, { s.c, s.d }
        while true do
            x, y, steps = x + DX[d], y + DY[d], steps + 1
            if x < 1 or y < 1 or x > b.w or y > b.h or steps > REACH then return end
            local at = (y - 1) * b.w + x
            local what = b.fixed[at] or mirrors[at]
            if what == "*" then
                if not takes(b, s, at, d) then return end      -- a second beam can't come in: the way back is the same for both
                break
            elseif what == "#" then return
            elseif what then
                -- The two ways into the same side of a mirror are N and E or W, so name the side
                local to = TURN[what][d]
                local side = what == "/" and ((d == "S" or d == "E") and 1 or 2) or ((d == "S" or d == "W") and 1 or 2)
                seen[at] = seen[at] or {}
                local other = seen[at][3 - side]
                if other then
                    out.both = (out.both or 0) + 1
                    if other ~= n then out.two = (out.two or 0) + 1 end
                    shape[#shape + 1] = "="
                end
                seen[at][side] = n
                d = to
                shape[#shape + 1] = d
            else
                local flat = d == "E" or d == "W"
                straight[at] = straight[at] or {}
                if straight[at][not flat] then
                    out.cross = (out.cross or 0) + 1
                    if straight[at][not flat] ~= n then out.meet = (out.meet or 0) + 1 end
                end
                straight[at][flat] = n
            end
        end
        out.length = math.max(out.length, steps)
        out.shape[n] = table.concat(shape)
    end
    out.shape = table.concat(out.shape, " ")
    return out
end

-- Every solution with at most this many mirrors in which none can be left out
function P.solve(level, most)
    local b = read(level)
    most = most or b.give
    local put, list = {}, {}
    local mirrors, count = {}, 0
    local function done()
        local cells = {}
        for at, m in pairs(mirrors) do cells[#cells + 1] = at end
        for mask = 0, 2 ^ #cells - 2 do             -- does a part of it do?
            local part = {}
            for i, at in ipairs(cells) do if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then part[at] = mirrors[at] end end
            if follow(b, part) then return end
        end
        table.sort(cells)
        local s = follow(b, mirrors)
        local kinds, where = {}, {}
        for i, at in ipairs(cells) do
            kinds[i], where[i] = mirrors[at], ("%d,%d%s"):format((at - 1) % b.w + 1, math.floor((at - 1) / b.w) + 1, mirrors[at])
        end
        table.sort(kinds)
        s.n, s.idea, s.where = #cells, table.concat(kinds), table.concat(where, " ")
        list[#list + 1] = s
    end
    local beam
    local function go(n, x, y, d, steps)
        x, y, steps = x + DX[d], y + DY[d], steps + 1
        if x < 1 or y < 1 or x > b.w or y > b.h then return end
        local near = REACH + 1
        for _, ring in pairs(b.rings) do
            if ring.c == b.sources[n].c then near = math.min(near, steps + math.abs(x - ring.x) + math.abs(y - ring.y)) end
        end
        if near > REACH then return end
        local at = (y - 1) * b.w + x
        local what = b.fixed[at] or put[at]
        if what == "*" then
            if takes(b, b.sources[n], at, d) then beam(n + 1) end
        elseif what == "#" then return
        elseif what == "." then go(n, x, y, d, steps)
        elseif what then go(n, x, y, TURN[what][d], steps)
        else
            put[at] = "."; go(n, x, y, d, steps)
            if count < most then
                count = count + 1
                for _, m in ipairs({ "/", "\\" }) do
                    put[at], mirrors[at] = m, m
                    go(n, x, y, TURN[m][d], steps)
                end
                mirrors[at], count = nil, count - 1
            end
            put[at] = nil
        end
    end
    function beam(n)
        local s = b.sources[n]
        if s then go(n, s.x, s.y, s.d, 0) else done() end
    end
    beam(1)
    return list, b
end

-- Do these mirrors do it with no corner shared and nothing crossed? pieces: as machines.lua has them
function P.plain(level, pieces)
    local b, mirrors = read(level), {}
    for _, q in ipairs(pieces) do mirrors[(q.y - 1) * b.w + q.x] = q.p.s end
    local s = follow(b, mirrors)
    return s and not s.two and not s.meet or false
end

function P.report(level, most)
    local list = P.solve(level, most)
    local ideas, shapes, ni, ns, by, n = {}, {}, 0, 0, {}, { both = 0, two = 0, cross = 0, meet = 0, neither = 0 }
    for _, s in ipairs(list) do
        if not ideas[s.idea] then ideas[s.idea], ni = true, ni + 1 end
        if not shapes[s.shape] then shapes[s.shape], ns = true, ns + 1 end
        by[s.n] = (by[s.n] or 0) + 1
        for k in pairs(n) do if s[k] then n[k] = n[k] + 1 end end
        if not s.two and not s.meet then n.neither = n.neither + 1 end
    end
    for _, s in ipairs(list) do if (s.two or 0) > 1 then n.many = (n.many or 0) + 1 end end
    local counts = {}
    for k = 0, 20 do if by[k] then counts[#counts + 1] = k .. ":" .. by[k] end end
    return ("%d ideas, %d shapes, %d solutions (%s); both sides %d, by two paths %d, more than one %d; cross %d, two paths %d; neither %d"):format(
        ni, ns, #list, table.concat(counts, " "), n.both, n.two, n.many or 0, n.cross, n.meet, n.neither), list
end

return setmetatable(P, { __call = function(_, a)
    local level = assert(Levels.get(a[2]), "which level?")
    local line, list = P.report(level, Levels.read(level).give.MIRROR + tonumber(a[3] or 0))
    print(("%-10s %s"):format(level.id, line))
    if a[4] then
        table.sort(list, function(p, q) if p.n ~= q.n then return p.n < q.n end; return p.shape < q.shape end)
        for _, s in ipairs(list) do
            print(("  %d  %-34s %s%s%s  longest %d"):format(s.n, s.shape, s.where, s.two and "  SHARED " .. s.two or s.both and "  both sides" or "", s.meet and "  CROSS" or "", s.length))
        end
    end
end })

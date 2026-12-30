-- lua tools/lab/main.lua machines <id> [nodes=1000000] [secs=100] [spare=M2O1] [waste=0] [seed=0]
--                                     [show=3] [map=file.lua]
-- The search for levels that change over time: goes through the boards that can be built with the
-- pieces of a level, and lets the real Solver and Goals run those that could work.
--
-- It follows the light. Beams are taken one after the other, and for each there are two things to
-- decide: it stays as it is, or a piece goes on one of the squares it passes. Squares a beam has
-- passed stay empty from then on, so every board comes up exactly once, and only with pieces
-- that light reaches. A piece can also stand there with a side that takes no light, a point of an Orb: it stops this beam and
-- does its work with another one.
--   nodes  how many boards, finished or not, to look at. With a seed, a new random start is made after
--          every `each` (20000) of them: a sample, for levels too big to be searched
--   spare  pieces on top of what the level gives: M mirror, O orb, B boost, P prism, # block
--   boosts how many of the player's Boosts are needed for sure; the more, the faster the search
--   waste  how many beams of the player's pieces may go nowhere
--   walk=1 a sample for the biggest: starts from our solution, takes up to off=4 pieces off, puts others there,
--          and goes on from what works
--   from   "3,3 /  3,5 @NW; ..." boards of one's own to run, and to start from as well. nodes=0: only run them
--   part   "2/8": only the second of eight parts of the search, so that eight can run at once. All of them together are complete
--   map    a file that returns a function which gets the level and these options, and may change the level: to try maps
--
-- ideas: solutions that differ in more than the squares. machines: in what acts on what: which colors go
-- through the Boosts, which fill them, and what kinds of pieces there are. layouts: in where the Boosts are.
local Levels = require "game.level_book"
local Goals, Grid, Solver = require "game.goals", require "game.grid", require "game.solver"
local S = require "sim"

local M = {}
local Rules = require("game.objects").Rules
local STEP, LIMIT = Rules.STEP, 32 / Rules.SPEED
local LOOK = math.floor(1 / Rules.SPEED / STEP + 0.5)      -- steps from one look at the glass to the next
local ACROSS = { 3, 4, 1, 2 }
local LETTER = { MIRROR = "M", ORB = "O", BOOSTER = "B", PRISM = "P", WALL = "#", SOURCE = "L" }
local TYPE = {}; for t, l in pairs(LETTER) do TYPE[l] = t end
local FACE = { "N", "E", "S", "W" }

-- ── Running a board ──────────────────────────────────────────────────────────

-- Solved after how many seconds? nil if not. Gives up when the glass stands still, or when a
-- ring that should flash hasn't after a while.
function M.run(cells, l, limit)
    local machine = Solver.compile({ cells = cells, holes = l.rings, gridW = l.w, gridH = l.h })
    for _, r in ipairs(l.rings) do
        local b = Goals.beamAt(r, machine.beams)
        if not b or b.r * r.target.r + b.g * r.target.g + b.b * r.target.b <= 0 then return nil, "dark" end
    end
    local glasses, was = {}, {}
    for _, n in ipairs(machine.nodes) do if n.type == "BOOSTER" then glasses[#glasses + 1] = n.cell.glass end end
    local goals = Goals.new(l.rings)
    for i = 1, (limit or LIMIT) / STEP do
        machine:step(STEP)
        if goals:update(machine.beams, STEP, true, machine) then return i * STEP, machine end
        if i % LOOK == 0 then
            local change = 0
            for k, g in ipairs(glasses) do
                local w = was[k] or { 9, 9, 9 }
                change = change + math.abs(g.r - w[1]) + math.abs(g.g - w[2]) + math.abs(g.b - w[3])
                was[k] = { g.r, g.g, g.b }
            end
            if goals.held == 0 and change < 0.002 then return nil, "still" end
            if i == 14 * LOOK then for _, r in ipairs(l.rings) do
                if r.flashes and goals:count(r) == 0 then return nil, "slow" end
            end end
        end
    end
    return nil, "never"
end

-- ── Pieces ───────────────────────────────────────────────────────────────────

-- As numbers for the search, and as the game has them
local function piece(t, o)
    local p = { t = t, s = o.s, out = {} }
    if t == "M" then
        p.config = { orient = o.k == 1 and "NW" or "NE" }
        p.turn = o.k == 1 and { 4, 3, 2, 1 } or { 2, 1, 4, 3 }
    elseif t == "O" then
        local outputs = {}
        for i, f in ipairs(o.out) do outputs[i] = FACE[f] end
        p.config, p.outs, p.on = { outputs = outputs }, o.out, o.on
    elseif t == "B" then
        p.config = { passFace = FACE[o.pass], exitFace = FACE[o.exit], feedFace = FACE[o.feed] }
        p.pass, p.feed, p.exit = o.pass, o.feed, o.exit
    elseif t == "P" then
        p.config = { inputFace = FACE[o.into], outputR = FACE[o.r], outputG = FACE[o.g], outputB = FACE[o.b] }
        p.into, p.outs = o.into, { o.r, o.g, o.b }
    elseif t == "L" then
        p.config, p.dir = { color = o.c, dir = FACE[o.d] }, o.d
    else p.config = {} end
    return p
end
local OPTIONS = {}
for t, list in pairs(S.OPT) do OPTIONS[t] = {}; for i, o in ipairs(list) do OPTIONS[t][i] = piece(t, o) end end

local function same(a, b)
    return Levels.same({ type = TYPE[a.t], config = a.config }, b)
end
local function find(cell)            -- the option that is this piece of the game. A Light of a level can have any color
    if cell.type == "SOURCE" then return piece("L", S.light(cell.config.color, S.F[cell.config.dir])) end
    for _, o in ipairs(OPTIONS[LETTER[cell.type]]) do if same(o, cell) then return o end end
end
M.OPTIONS, M.find = OPTIONS, find
-- A Prism or a Boost whose way in stays dark only stops light, whichever way it is turned. For the search that is one piece, not all
-- its ways; how it is turned is found at the end. (An Orb that only stops light is the one without points.)
local PLUG = { B = { t = "B", plug = true, on = {}, outs = {} }, P = { t = "P", plug = true, on = {}, outs = {} } }

-- Does light that comes in by this side do anything?
local function takes(p, face)
    if p.t == "M" or p.plug then return true
    elseif p.t == "O" then return not p.on[face]
    elseif p.t == "B" then return face == p.pass or face == p.feed
    elseif p.t == "P" then return face == p.into end
    return p.t == "#"
end
local function emits(p, face)
    if p.plug then return false
    elseif p.t == "M" then return true
    elseif p.t == "O" then return p.on[face]
    elseif p.t == "B" then return face == p.exit
    elseif p.t == "P" then return face ~= p.into
    elseif p.t == "L" then return face == p.dir end
    return false
end

-- ── The search ───────────────────────────────────────────────────────────────

-- opt: nodes, secs, waste, seed, each, part. found(placed, time, machine) is called for every solution
function M.search(level, bag, opt, found)
    local l = Levels.read(level)
    local w, h = l.w, l.h
    local at, own, ring, passed = {}, {}, {}, {}       -- by square: piece, is it the player's?, way into the ring
    local lit, queue, n = {}, {}, 0                    -- faces with light on them; beams to decide
    local nodes, runs, stop, wasted = 0, 0, false, 0
    local part, parts = tostring(opt.part or "1/1"):match("^(%d+)/(%d+)$")
    part, parts = tonumber(part) % tonumber(parts), tonumber(parts)
    local depth, branch = 0, 0
    local left, started = 0, os.clock()
    local cells = {}
    for key, p in pairs(l.fixed) do
        at[(p.y - 1) * w + p.x] = find(p); cells[key] = { type = p.type, config = p.config }       -- the level's own stays as it is
    end
    local order = {}
    for _, q in ipairs(opt.keep or {}) do              -- pieces of the player's that are there already
        local c = (q.y - 1) * w + q.x
        at[c], own[c] = q.plug and PLUG[q.p.t] or q.p, true
        order[#order + 1] = c
    end
    for _, r in ipairs(l.rings) do ring[(r.y - 1) * w + r.x] = ({ N = 1, E = 2, S = 3, W = 4 })[r.entryDir] end
    for c = 1, w * h do passed[c] = 0 end
    local bagList = {}
    for t, k in pairs(bag) do if t ~= "L" then bagList[#bagList + 1] = t; left = left + k end end
    table.sort(bagList)
    local DELTA = { -w, 1, w, -1 }
    local function nextTo(c, d)
        if d == 2 and c % w == 0 or d == 4 and (c - 1) % w == 0 then return nil end
        c = c + DELTA[d]
        return c >= 1 and c <= w * h and c or nil
    end
    local function push(c, d) n = n + 1; queue[n] = c * 4 + d - 1 end

    -- Light comes into a piece by a side
    local function arrive(c, face)
        local p, key = at[c], c * 4 + face - 1
        if lit[key] then return end
        lit[key] = true
        if p.plug then return
        elseif p.t == "M" then push(c, p.turn[face])
        elseif p.t == "O" and not p.on[face] then
            for f = 1, 4 do if f ~= face and lit[c * 4 + f - 1] and not p.on[f] then return end end
            for _, f in ipairs(p.outs) do push(c, f) end
        elseif p.t == "B" and face == p.pass then push(c, p.exit)
        elseif p.t == "P" and face == p.into then for _, f in ipairs(p.outs) do push(c, f) end end
    end
    local function leave(c, face, before)              -- undoes that
        lit[c * 4 + face - 1] = nil; n = before
    end

    -- Could light still get to this side of this square?
    local function open(c, face)
        local d = face
        while true do
            c = nextTo(c, d)
            if not c or ring[c] then return false end
            local p = at[c]
            if p then return emits(p, ACROSS[d]) end
            if passed[c] == 0 and left > 0 then return true end
        end
    end
    -- Has this beam somewhere useful to go, now or with one more piece?
    local function useful(c, d)
        while true do
            c = nextTo(c, d)
            if not c then return false end
            if ring[c] then return ring[c] == d end
            if at[c] then return takes(at[c], ACROSS[d]) end
            if passed[c] == 0 and left > 0 then return true end
        end
    end
    -- Is there light at a side of this piece that takes some (yes), or at one that only stops it (no)? Could there still be?
    local function has(c, p, yes, can)
        for f = 1, 4 do if takes(p, f) == yes and (lit[c * 4 + f - 1] or can and open(c, f)) then return true end end
        return false
    end
    -- A Boost needs its beam, and something at the neck, or it is clear glass: then it has to stop another beam to be of use
    local function boostHas(c, p, can)
        local function light(f) return lit[c * 4 + f - 1] or can and open(c, f) end
        return light(p.pass) and (light(p.feed) or has(c, p, false, can))
    end
    local mirrors = 0
    for _, p in pairs(at) do if p.t ~= "L" and p.t ~= "#" then mirrors = mirrors + 3 end end
    -- Sides that still have to get light, and are there enough beams for them? An Orb or a Prism makes
    -- three out of one, a Boost takes two and gives one. q: the first beam that isn't decided
    local function hopeless(q)
        local spare = n - q + 1 + 2 * ((bag.O or 0) + (bag.P or 0)) + (bag.M or 0) + mirrors
        for i = 1, #order do if at[order[i]].t == "M" then spare = spare + 1 end end
        for c, d in pairs(ring) do if not lit[c * 4] then
            spare = spare - 1
            if not open(c, ACROSS[d]) then return true end
        end end
        local boosts = 0
        for i = 1, #order do
            local c = order[i]
            local p = at[c]
            if p.t == "B" then
                boosts = boosts + 1
                if not p.plug then
                    if not boostHas(c, p, true) then return true end                 -- one in, one out
                    if not lit[c * 4 + p.feed - 1] and not has(c, p, false) then spare = spare - 1 end
                end
            elseif (p.t == "O" or p.t == "P") and not p.plug and not has(c, p, true) then
                if not has(c, p, true, true) then return true end
                spare = spare + 2                    -- it stands there, but what it makes of its light is still to come
            end
        end
        spare = spare - math.max(0, opt.boosts - boosts)
        if spare < 0 then return true end
        if wasted < opt.waste then return false end
        for i = q, n do
            local c = math.floor(queue[i] / 4)
            if own[c] and at[c].t ~= "P" and not useful(c, queue[i] % 4 + 1) then return true end
        end
    end

    local turned = {}
    local function leaf()
        for c in pairs(ring) do if not lit[c * 4] then return end end
        for i = 1, #order do
            local c = order[i]
            local p = at[c]
            if p.plug then
                turned[i] = nil
                for _, o in ipairs(OPTIONS[p.t]) do
                    if not lit[c * 4 + (o.pass or o.into) - 1] then turned[i] = o; break end
                end
                if not turned[i] then return end
            elseif p.t == "B" and not boostHas(c, p) or (p.t == "O" or p.t == "P") and not has(c, p, true) then return
            else turned[i] = p end
        end
        for i = 1, #order do
            local c = order[i]
            cells[(c - 1) % w + 1 .. "," .. math.floor((c - 1) / w) + 1] = { type = TYPE[at[c].t], config = turned[i].config }
        end
        for key, cell in pairs(cells) do
            local g = l.fixed[key] and l.fixed[key].glass
            cell.glass = g and { r = g.r, g = g.g, b = g.b } or nil
        end
        runs = runs + 1
        local list = {}
        for i = 1, #order do
            local c = order[i]
            list[i] = { x = (c - 1) % w + 1, y = math.floor((c - 1) / w) + 1, p = turned[i], plug = at[c].plug }
        end
        if opt.built then opt.built(list) end
        local t = (opt.run or M.run)(cells, l)              -- run: another way to try a board
        if t then found(list, t) end
        for i = 1, #order do
            local c = order[i]
            cells[(c - 1) % w + 1 .. "," .. math.floor((c - 1) / w) + 1] = nil
        end
    end

    local budget
    local look
    local function decide(q)
        if stop or budget and nodes > budget then return end
        if parts > 1 and depth == 5 then
            branch = branch + 1
            if branch % parts ~= part then return end
        end
        nodes, depth = nodes + 1, depth + 1
        look(q)
        depth = depth - 1
    end
    function look(q)
        if nodes >= opt.nodes or nodes % 1024 == 0 and os.clock() - started > opt.secs then stop = true; return end
        if hopeless(q) then return end
        if q > n then return leaf() end
        local from, d = math.floor(queue[q] / 4), queue[q] % 4 + 1
        local face, mine = ACROSS[d], own[from] and at[from].t ~= "P"
        local path, c, before = {}, from, n
        while true do
            c = nextTo(c, d)
            if not c or at[c] or ring[c] then break end
            path[#path + 1] = c
        end
        local function stay()
            for i = 1, #path do passed[path[i]] = passed[path[i]] + 1 end
            local bad = mine and (not c or ring[c] and ring[c] ~= d or at[c] and not takes(at[c], face)) and 1 or 0
            wasted = wasted + bad
            if wasted <= opt.waste then
                if c and ring[c] then
                    local had = lit[c * 4]
                    lit[c * 4] = had or ring[c] == d or nil
                    decide(q + 1)
                    lit[c * 4] = had
                elseif c and at[c] and not lit[c * 4 + face - 1] then
                    arrive(c, face); decide(q + 1); leave(c, face, before)
                else decide(q + 1) end
            end
            wasted = wasted - bad
            for i = 1, #path do passed[path[i]] = passed[path[i]] - 1 end
        end
        local function put(i, t, o)
            local s = path[i]
            local bad = mine and not takes(o, face) and 1 or 0
            if wasted + bad > opt.waste then return end
            wasted = wasted + bad
            for k = 1, i - 1 do passed[path[k]] = passed[path[k]] + 1 end
            at[s], own[s], bag[t], left = o, true, bag[t] - 1, left - 1
            order[#order + 1] = s
            arrive(s, face); decide(q + 1); leave(s, face, before)
            order[#order] = nil
            at[s], own[s], bag[t], left = nil, nil, bag[t] + 1, left + 1
            wasted = wasted - bad
            for k = 1, i - 1 do passed[path[k]] = passed[path[k]] - 1 end
        end
        local todo = { false }
        for i = 1, #path do
            if passed[path[i]] == 0 then
                for _, t in ipairs(bagList) do
                    if bag[t] > 0 then
                        for _, o in ipairs(OPTIONS[t]) do todo[#todo + 1] = { i, t, o } end
                        if PLUG[t] then todo[#todo + 1] = { i, t, PLUG[t] } end
                    end
                end
            end
        end
        if opt.seed > 0 then
            for i = #todo, 2, -1 do local k = math.random(i); todo[i], todo[k] = todo[k], todo[i] end
        end
        for i = 1, #todo do
            if todo[i] then put(todo[i][1], todo[i][2], todo[i][3]) else stay() end
        end
    end

    local function go()
        n = 0
        local lamps = {}
        for c, p in pairs(at) do if p.t == "L" then lamps[#lamps + 1] = c end end
        table.sort(lamps)
        for _, c in ipairs(lamps) do push(c, at[c].dir) end
        decide(1)
    end
    -- Lights that can be placed: on every square from which one shines straight at something
    local function lampsFrom(first)
        if (bag.L or 0) == 0 or opt.seed > 0 and math.random() < 0.2 then return go() end
        for i = first, w * h * 12 do
            if stop or budget and nodes > budget then return end
            if opt.seed > 0 then i = math.random(w * h * 12) end
            local s, o = math.floor((i - 1) / 12) + 1, OPTIONS.L[(i - 1) % 12 + 1]
            if not at[s] and not ring[s] then
                local c = s
                repeat c = nextTo(c, o.dir) until not c or at[c] or ring[c]
                if c and at[c] and at[c].t ~= "L" and takes(at[c], ACROSS[o.dir]) then
                    at[s], own[s] = o, true; order[#order + 1] = s; bag.L = bag.L - 1
                    lampsFrom(opt.seed > 0 and 1 or math.floor((i - 1) / 12) * 12 + 13)
                    at[s], own[s] = nil, nil; order[#order] = nil; bag.L = bag.L + 1
                    if opt.keep then return end
                end
            end
        end
    end

    if opt.seed > 0 then
        if not opt.keep then math.randomseed(opt.seed) end
        repeat budget = nodes + opt.each; lampsFrom(1) until stop or opt.keep
    else lampsFrom(1) end
    return { nodes = nodes, runs = runs, complete = not stop and opt.seed == 0 and parts == 1, stopped = stop, secs = os.clock() - started }
end

-- For levels too big for that: starts from our solution, takes some pieces off, looks for ways to
-- put pieces there again, and goes on from one of those. opt.off: how many at most; opt.each:
-- boards to look at per try; opt.tries: how many of those, instead of opt.secs. found says whether the solution is new and good
function M.walk(level, bag, opt, found)
    math.randomseed(math.max(1, opt.seed))
    local started, total, runs = os.clock(), 0, 0
    -- By machine, so that rare ones get their turn: those that work, and those that are only built.
    -- From one of these it is often a single step to another way around
    local function shelf() return { groups = {}, names = {} } end
    local works, built = shelf(), shelf()
    local function file(on, list)
        local name = M.machine(level, list)
        if not on.groups[name] then on.groups[name] = {}; on.names[#on.names + 1] = name end
        local group = on.groups[name]
        group[#group < 300 and #group + 1 or math.random(300)] = list
    end
    for _, list in ipairs(opt.from) do
        found(list, 0)
        file(works, list); file(built, list)
    end
    local tries = 0
    while opt.tries and tries < opt.tries or not opt.tries and os.clock() - started < opt.secs do
        tries = tries + 1
        local on = math.random() < 0.5 and works or built
        local group = on.groups[on.names[math.random(#on.names)]]
        local from = group[math.random(#group)]
        local pool, keep, rest = {}, {}, {}
        for t, k in pairs(bag) do rest[t] = k end
        for i, q in ipairs(from) do pool[i] = q end
        for i = #pool, 2, -1 do local k = math.random(i); pool[i], pool[k] = pool[k], pool[i] end
        for i = math.random(2, math.min(#from, opt.off)) + 1, #pool do
            keep[#keep + 1] = pool[i]
            rest[pool[i].p.t] = rest[pool[i].p.t] - 1
        end
        local info = M.search(level, rest, { nodes = 1e12, secs = opt.tries and 1e9 or 5, waste = opt.waste, seed = 1, each = opt.each,
            boosts = opt.boosts, keep = keep, built = function(list) file(built, list) end }, function(list, t)
            if found(list, t) then file(works, list) end
        end)
        total, runs = total + info.nodes, runs + info.runs
    end
    return { nodes = total, runs = runs, complete = false, secs = os.clock() - started }
end

-- ── What a solution is like ──────────────────────────────────────────────────

local function write(list)
    local out = {}
    for i, q in ipairs(list) do out[i] = q.x .. "," .. q.y .. " " .. q.p.s end
    table.sort(out)
    return table.concat(out, "  ")
end
M.write = write
-- And back: "3,3 /  3,5 @NW"
local function read(s)
    local list = {}
    for x, y, name in s:gmatch("(%d+),(%d+) (%S+)") do
        for _, options in pairs(OPTIONS) do for _, o in ipairs(options) do
            if o.s == name then list[#list + 1] = { x = tonumber(x), y = tonumber(y), p = o } end
        end end
    end
    return list
end
M.read = read

local function toCells(level, list, without)
    local cells = {}
    for key, p in pairs(Levels.read(level).fixed) do cells[key] = { type = p.type, config = p.config } end
    for i, q in ipairs(list) do if i ~= without then
        cells[q.x .. "," .. q.y] = { type = TYPE[q.p.t], config = q.p.config }
    end end
    return cells
end
M.toCells = toCells

function M.idea(list)
    local parts = {}
    for i, q in ipairs(list) do parts[i] = q.p.s end
    table.sort(parts)
    return table.concat(parts, " ")
end

-- Only where the Boosts stand, and which way
function M.layout(list)
    local boosts = {}
    for _, q in ipairs(list) do if q.p.t == "B" then boosts[#boosts + 1] = q end end
    return write(boosts)
end

-- Which colors come to a side, before the glass does anything
local function colors(i, face)
    local s, at = "", (({ N = 1, E = 2, S = 3, W = 4 })[face] - 1) * 3
    for k = 1, 3 do if i[at + k] > 0.02 then s = s .. ("RGB"):sub(k, k) end end
    return s
end
function M.machine(level, list)
    local l = Levels.read(level)
    local m = Solver.compile({ cells = toCells(level, list), holes = l.rings, gridW = l.w, gridH = l.h })
    local parts, count = {}, {}
    for _, node in ipairs(m.nodes) do
        if node.type == "BOOSTER" then
            local c = node.cell.config
            parts[#parts + 1] = colors(node.i, c.feedFace) .. ">" .. colors(node.i, c.passFace)
        elseif node.type == "ORB" or node.type == "PRISM" then count[node.type] = (count[node.type] or 0) + 1 end
    end
    table.sort(parts)
    return table.concat(parts, " ") .. (" orbs %d prisms %d"):format(count.ORB or 0, count.PRISM or 0)
end

-- Is every piece needed? And does every Prism split off two colors that are?
function M.needed(level, list)
    local l = Levels.read(level)
    for i, q in ipairs(list) do
        if q.p.t ~= "L" and M.run(toCells(level, list, i), l) then return false end
    end
    return true
end
function M.weak(level, list)
    local l = Levels.read(level)
    for i, q in ipairs(list) do if q.p.t == "P" then
        local used = 0
        for _, side in ipairs({ "outputR", "outputG", "outputB" }) do
            local cells, copy = toCells(level, list), {}
            for k, v in pairs(q.p.config) do copy[k] = v end
            copy[side] = copy.inputFace
            cells[q.x .. "," .. q.y].config = copy
            if not M.run(cells, l) then used = used + 1 end
        end
        if used < 2 then return true end
    end end
    return false
end

function M.bag(level, spare)
    local bag = {}
    for t, k in pairs(Levels.read(level).give) do bag[LETTER[t]] = k end
    for t, k in (spare or ""):gmatch("([MOBP#L])(%d+)") do bag[t] = (bag[t] or 0) + tonumber(k) end
    return bag
end

return setmetatable(M, { __call = function(_, a)
    local opt = { nodes = 1000000, secs = 100, waste = 0, seed = 0, each = 20000, show = 3, boosts = 0, off = 4 }
    for i = 3, #a do
        local k, v = a[i]:match("^(%w+)=(.*)$")
        opt[k] = tonumber(v) or v
    end
    local level = Levels.get(a[2])
    if opt.map then
        local copy = {}
        for k, v in pairs(level) do copy[k] = v end
        level = assert(loadfile(opt.map))()(copy, opt) or copy
    end
    local ours = {}
    for i, p in ipairs(Levels.read(level).solution) do ours[i] = { x = p.x, y = p.y, p = find(p) } end
    local starts = { ours }
    for s in (opt.from or ""):gmatch("[^;]+") do starts[#starts + 1] = read(s) end
    opt.from = {}
    for i, list in ipairs(starts) do
        local t, why = M.run(toCells(level, list), Levels.read(level))
        print(("%s %s  %s"):format(i == 1 and "ours: " or "yours:", t and ("%.1fs"):format(t) or "NOT SOLVED, " .. why, write(list)))
        if t then opt.from[#opt.from + 1] = list end
    end
    if opt.nodes == 0 then return end
    local all, seen, idle = {}, {}, 0
    local info = (opt.walk and M.walk or M.search)(level, M.bag(level, opt.spare), opt, function(list, t)
        local s = write(list)
        if seen[s] then return false end
        seen[s] = true
        local good = M.needed(level, list)
        if good then all[#all + 1] = { list = list, t = t, s = s } else idle = idle + 1 end
        return good
    end)
    local ideas, machines, sizes, n, i, k, weak = {}, {}, {}, 0, 0, 0, 0
    local layouts, at = {}, 0
    for _, s in ipairs(all) do
        n = n + 1
        local idea, machine = M.idea(s.list), M.machine(level, s.list)
        if not ideas[idea] then ideas[idea] = true; i = i + 1 end
        if not machines[machine] then machines[machine] = { n = 0 }; k = k + 1 end
        local layout = M.layout(s.list)
        if not layouts[layout] then layouts[layout] = true; at = at + 1 end
        local g = machines[machine]
        g.n = g.n + 1
        sizes[#s.list] = (sizes[#s.list] or 0) + 1
        local bad = M.weak(level, s.list)
        if bad then weak = weak + 1 end
        if #g < opt.show then g[#g + 1] = ("%s%.1fs  %s"):format(bad and "PRISM WASTED " or "", s.t, s.s) end
    end
    local counts = {}
    for p = 0, 20 do if sizes[p] then counts[#counts + 1] = p .. " pieces: " .. sizes[p] end end
    print(("%-10s %d machines, %d layouts, %d ideas, %d solutions%s (%d with pieces that do nothing); %s; Prism wasted: %d; %d nodes, %d run, %.0f s")
        :format(level.id, k, at, i, n, info.complete and "" or " (search cut off)", idle, table.concat(counts, ", "), weak,
            info.nodes, info.runs, info.secs))
    local names = {}
    for name in pairs(machines) do names[#names + 1] = name end
    table.sort(names, function(x, y) return machines[x].n > machines[y].n end)
    for _, name in ipairs(names) do
        print(("  %5d  %s"):format(machines[name].n, name))
        for _, s in ipairs(machines[name]) do print("           " .. s) end
    end
end })

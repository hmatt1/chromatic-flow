-- luajit tools/lab/main.lua lift <id> [squares=0] [secs=3000] [show=12] [waste=2] [part=1/8] [only=around|answers] [map=file.lua]
-- For levels with a Block that is put there and taken off again (-# in the map). Two searches, with so many squares more on every side:
--   around    boards that win without that: all that can be built with the pieces and the Block, and nothing is taken off. There
--             should be none. "stays": a Block is part of it
--   answers   boards that can be built without the Block, and that win once it has been on its square and is off again, and need every
--             piece. left: how many of them also win while a Block stays somewhere. There should be none either
-- waste, part, map: see machines.lua. With parts, each says what it has found, and it is complete if all of them are
local Levels = require "game.level_book"
local Goals, Solver = require "game.goals", require "game.solver"
local Rules = require("game.objects").Rules
local STEP, SPEED = Rules.STEP, Rules.SPEED

-- Seconds: until it is sure that nothing comes of a board (one of 49 took 4 s), for the glass to turn over (of what was in it a tenth is
-- left by then), and for the answer
local Lift = { WAIT = 32 / SPEED, THERE = 3 / SPEED, AFTER = 25 / SPEED }
local LOOK, STILL = math.floor(1 / SPEED / STEP + 0.5), 2e-4         -- steps from one look at the glass to the next, and less than this is no change

-- Runs cells for some time, or until the glass stands still. block: an empty square with a Block on it meanwhile. Returns when it was
-- solved, or nil
function Lift.play(l, cells, secs, block)
    assert(not block or not cells[block], "there is something on that square")
    if block then cells[block] = { type = "WALL", config = {} } end
    local machine = Solver.compile({ cells = cells, holes = l.rings, gridW = l.w, gridH = l.h, room = l.room })
    local goals, won = Goals.new(l.rings), nil
    goals:reset()
    local glasses, was = {}, {}
    for _, n in ipairs(machine.nodes) do if n.type == "BOOSTER" then glasses[#glasses + 1] = n.cell.glass end end
    for i = 1, secs / STEP do
        machine:step(STEP)
        if goals:update(machine.beams, STEP, true, machine) then won = i * STEP; break end
        if i % LOOK == 0 then
            local change = 0
            for k, g in ipairs(glasses) do
                local o = was[k] or { 9, 9, 9 }
                change = change + math.abs(g.r - o[1]) + math.abs(g.g - o[2]) + math.abs(g.b - o[3])
                was[k] = { g.r, g.g, g.b }
            end
            if change < STILL and goals.held == 0 then break end
        end
    end
    if block then cells[block] = nil end
    return won
end

-- The glass as the level has it; what is in the player's own is given, or it is clear
function Lift.fresh(l, cells, glass)
    for key, c in pairs(cells) do if c.type == "BOOSTER" then
        local g = l.fixed[key] and (l.fixed[key].glass or {}) or glass or {}
        c.glass = { r = g.r or 0, g = g.g or 0, b = g.b or 0 }
    end end
end

-- Can this board win at all? Glass only makes the colors stronger or weaker that are in a beam, so what a ring wants has to come to it
-- when all glass is clear. Saves most of the time
local function dark(l, cells)
    for _, c in pairs(cells) do if c.type == "BOOSTER" then c.glass = nil end end
    local beams = Solver.compile({ cells = cells, holes = l.rings, gridW = l.w, gridH = l.h, room = l.room }).beams
    for _, r in ipairs(l.rings) do
        local b = Goals.beamAt(r, beams)
        for _, t in ipairs(r.order or { r.target }) do
            if not b or b.r * t.r + b.g * t.g + b.b * t.b <= 0 then return true end
        end
    end
    return false
end

-- When does it win as it is, with nothing ever taken off again? nil if it doesn't
function Lift.early(l, cells, glass)
    if dark(l, cells) then return nil end
    Lift.fresh(l, cells, glass)
    return Lift.play(l, cells, Lift.WAIT)
end

-- Puts the Block there and takes it off again. Returns when it is solved after that; "early" or "there" if it was before, and "taken" if
-- there is no room for it
function Lift.run(l, cells, glass)
    local square = l.lift.x .. "," .. l.lift.y
    if Lift.early(l, cells, glass) then return nil, "early" end
    if cells[square] then return nil, "taken" end
    if dark(l, cells) then return nil end
    Lift.fresh(l, cells, glass)
    Lift.play(l, cells, Lift.WAIT)
    if Lift.play(l, cells, Lift.THERE, square) then return nil, "there" end
    return Lift.play(l, cells, Lift.AFTER)
end

return setmetatable(Lift, { __call = function(_, a)
    local M, Room = require "machines", require "room"
    local r, opt = tonumber(a[3]) or 0, { secs = 3000, show = 12, waste = 2 }
    for i = 3, #a do local k, v = a[i]:match("^(%w+)=(.*)$"); if k then opt[k] = tonumber(v) or v end end
    local own = assert(Levels.get(a[2]), "which level?")
    local level = own
    if opt.map then
        level = {}
        for k, v in pairs(own) do level[k] = v end
        level = assert(loadfile(opt.map))()(level, opt) or level
    end
    if r > 0 then level = Room.around(level, r) end
    local l = Levels.read(level)
    assert(l.lift, "no Block in this level is taken off again")
    local function look(bag, run, found)
        return M.search(level, bag, { nodes = 1e12, secs = opt.secs, waste = opt.waste, seed = 0, each = 1, boosts = 0, part = opt.part, run = run }, found)
    end
    local name = ("%2d %-10s %d  "):format(Levels.number(own), own.id, r)
    local function whole(info) return info.complete and "" or info.stopped and " (search cut off)" or " (part " .. opt.part .. ")" end

    if opt.only ~= "answers" then
        local early, stays, seen = 0, 0, {}
        local info = look(M.bag(level), function(cells) return Lift.early(l, cells) end, function(pieces, t)
            local text = M.write(pieces)
            if seen[text] then return end
            seen[text] = true
            local block = text:find("#", 1, true)
            if block then stays = stays + 1 else early = early + 1 end
            if (block and stays or early) <= opt.show then print(("  AROUND %.1f s  %s"):format(t, text)) end
        end)
        print(("%s%-3s around: %d, stays %d%s  %d boards, %d run, %.0f s"):format(name, early + stays > 0 and "BAD" or "ok", early, stays, whole(info), info.nodes, info.runs, info.secs))
    end
    if opt.only == "around" then return end

    local bag = M.bag(level); bag["#"] = nil
    local left, list, seen, slowest = 0, {}, {}, 0
    local info = look(bag, function(cells) return (Lift.run(l, cells)) end, function(pieces, t)
        local text = M.write(pieces)
        if seen[text] then return end
        seen[text] = true
        for i = 1, #pieces do if Lift.run(l, M.toCells(level, pieces, i)) then return end end
        list[#list + 1], slowest = { text = text, t = t, n = #pieces }, math.max(slowest, t)
        local cells = M.toCells(level, pieces)
        for y = 1, l.h do for x = 1, l.w do
            local key, free = x .. "," .. y, true
            for _, ring in ipairs(l.rings) do free = free and not (ring.x == x and ring.y == y) end
            if free and not cells[key] then
                Lift.fresh(l, cells); Lift.play(l, cells, Lift.WAIT)
                if Lift.play(l, cells, Lift.AFTER, key) then left = left + 1; if left <= 3 then print("  LEFT at " .. key .. ": " .. text) end end
            end
        end end
    end)
    table.sort(list, function(p, q) if p.n ~= q.n then return p.n < q.n end return p.text < q.text end)
    print(("%s%-3s %d answers%s, slowest %.1f s, left %d  %d boards, %d run, %.0f s"):format(name,
        left > 0 and "BAD" or #list == 0 and "???" or "ok", #list, whole(info), slowest, left, info.nodes, info.runs, info.secs))
    for i = 1, math.min(#list, opt.show) do print(("  %.1f s  %s"):format(list[i].t, list[i].text)) end
end })

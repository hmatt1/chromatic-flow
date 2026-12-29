-- luajit tools/lab/main.lua lift <id> [squares=0] [secs=3000] [show=12]
-- For levels with a Block that is put there and taken off again (-# in the map). Goes through all boards that can be built with the
-- other pieces, with so many squares more on every side, and runs each of them: as it is; with the Block on its square for a
-- while; and then without it. Prints how many
--   answers   win after the Block is off again, and need every piece
--   early     win before it was ever there
--   left      win while a Block stays somewhere
-- The last two are ways around what the level is about, so there should be none.
local Levels = require "game.level_book"
local Goals, Solver = require "game.goals", require "game.solver"
local Rules = require("game.objects").Rules
local STEP, SPEED = Rules.STEP, Rules.SPEED

-- Seconds: until all is at rest, for the glass to turn over (of what was in it a tenth is left by then), and for the answer
local Lift = { WAIT = 7.5 / SPEED, THERE = 3 / SPEED, AFTER = 25 / SPEED }

-- Runs cells for some time. block: a square with a Block on it meanwhile. Returns when it was solved, or nil
function Lift.play(l, cells, secs, block)
    if block then cells[block] = { type = "WALL", config = {} } end
    local machine = Solver.compile({ cells = cells, holes = l.rings, gridW = l.w, gridH = l.h, room = l.room })
    local goals, won = Goals.new(l.rings), nil
    goals:reset()
    for i = 1, secs / STEP do
        machine:step(STEP)
        if goals:update(machine.beams, STEP, true, machine) then won = i * STEP; break end
    end
    if block then cells[block] = nil end
    return won
end

-- The glass as the level has it; what is in the player's own is given, or it is clear. The search runs the level's own pieces
-- themselves, so what they had to begin with is kept the first time
local first = setmetatable({}, { __mode = "k" })
function Lift.fresh(l, cells, glass)
    if not first[l] then
        first[l] = {}
        for key, p in pairs(l.fixed) do if p.glass then first[l][key] = { r = p.glass.r, g = p.glass.g, b = p.glass.b } end end
    end
    for key, c in pairs(cells) do if c.type == "BOOSTER" then
        local g = l.fixed[key] and (first[l][key] or {}) or glass or {}
        c.glass = { r = g.r or 0, g = g.g or 0, b = g.b or 0 }
    end end
end

-- Puts the Block there and takes it off again. Returns when it is solved after that; "early" or "there" if it was before
function Lift.run(l, cells, glass)
    Lift.fresh(l, cells, glass)
    if Lift.play(l, cells, Lift.WAIT) then return nil, "early" end
    if Lift.play(l, cells, Lift.THERE, l.lift.x .. "," .. l.lift.y) then return nil, "there" end
    return Lift.play(l, cells, Lift.AFTER)
end

return setmetatable(Lift, { __call = function(_, a)
    local M, Room = require "machines", require "room"
    local r, opt = tonumber(a[3]) or 0, { secs = 3000, show = 12 }
    for i = 3, #a do local k, v = a[i]:match("^(%w+)=(.*)$"); if k then opt[k] = tonumber(v) or v end end
    local level = assert(Levels.get(a[2]), "which level?")
    if r > 0 then level = Room.around(level, r) end
    local l = Levels.read(level)
    assert(l.lift, "no Block in this level is taken off again")
    local bag = M.bag(level); bag["#"] = nil
    local early, left, list, seen, slowest = 0, 0, {}, {}, 0
    local info = M.search(level, bag, { nodes = 1e12, secs = opt.secs, waste = 2, seed = 0, each = 1, boosts = 0, run = function(cells)
        local t, why = Lift.run(l, cells)
        return why and -1 or t
    end }, function(pieces, t)
        local text = M.write(pieces)
        if seen[text] then return end
        seen[text] = true
        if t < 0 then early = early + 1; if early <= 3 then print("  EARLY " .. text) end return end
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
    print(("%2d %-10s %d  %-3s %d answers%s, slowest %.1f s, early %d, left %d  %d boards, %.0f s"):format(Levels.number(Levels.get(a[2])), a[2], r,
        early + left > 0 and "BAD" or #list == 0 and "???" or "ok", #list, info.complete and "" or " (search cut off)", slowest, early, left, info.nodes, info.secs))
    for i = 1, math.min(#list, opt.show) do print(("  %.1f s  %s"):format(list[i].t, list[i].text)) end
end })

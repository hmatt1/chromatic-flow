-- What a Boost does to the beam that goes through it, and what the player has just brought about in one.
--
-- Light changes at once and glass takes time, so between the last touch and the full glass there is a moment that
-- belongs to the player: it is seen in the glass, heard and felt while it grows, and when it is there the new
-- strength runs along the beam. Only Boosts whose bolt got more or less light from the change itself count. What a
-- machine goes on doing after that is its own business, and quiet.

local Objects = require "game.objects"
local Rules, Dir = Objects.Rules, Objects.Dir

local Power = {}

-- How much light joins the beam, as a share of what comes in, and how much of it is held back: 0 to 2, and 0 to 1.
-- White on red is both. r, g, b: the beam that comes in
function Power.work(glass, r, g, b)
    local I = r + g + b
    if I <= 0 then return 0, 0 end
    local kr, kg, kb = Objects.boostGains(glass)
    local more = r * math.max(0, kr - 1) + g * math.max(0, kg - 1) + b * math.max(0, kb - 1)
    local less = r * math.max(0, 1 - kr) + g * math.max(0, 1 - kg) + b * math.max(0, 1 - kb)
    return more / I, less / I
end

-- What of it is held back, color by color: what lies at the way in, and never the color of the whole beam
function Power.heldBack(glass, r, g, b)
    local kr, kg, kb = Objects.boostGains(glass)
    return r * math.max(0, 1 - kr), g * math.max(0, 1 - kg), b * math.max(0, 1 - kb)
end

local function much(g) return g.r + g.g + g.b end
local function workOf(node, glass)
    local i, at = node.i, node.pass * 3
    return Power.work(glass, i[at - 2], i[at - 1], i[at])
end

-- How the glass will be if nothing else changes, and how long that takes
local LONGEST, STILL = 90, 0.0015                 -- steps; and less than this in one of them is no change
local after = { r = 0, g = 0, b = 0 }
local function foresee(node)
    local g, i, side, pass = node.cell.glass, node.i, node.feed * 3, node.pass * 3
    after.r, after.g, after.b = g.r, g.g, g.b
    local beam, n = i[pass - 2] + i[pass - 1] + i[pass], 0
    for k = 1, LONGEST do
        local r, gr, b = after.r, after.g, after.b
        Rules.fillGlass(after, i[side - 2], i[side - 1], i[side], beam, Rules.STEP)
        if math.abs(after.r - r) + math.abs(after.g - gr) + math.abs(after.b - b) < STILL then break end
        n = k
    end
    return after, n * Rules.STEP
end

-- Which of the things that can happen it is: the beam gets stronger, it is held back, the glass only fills, or it
-- runs out. what: the number to follow meanwhile, from and to
local LEAST = 0.10
local function kindOf(node)
    local now, more, less = much(node.cell.glass), workOf(node, node.cell.glass)
    local glass, long = foresee(node)
    local then_, more1, less1 = much(glass), workOf(node, glass)
    if more1 - more > LEAST and more1 >= less1 then return "strong", more, more1, long end
    if less1 - less > LEAST then return "held", less, less1, long end
    if then_ - now > LEAST then return "full", now, then_, long end
    if now - then_ > LEAST then return "empty", now, then_, long end
end

local function follow(e)
    local more, less = workOf(e.node, e.node.cell.glass)
    return e.kind == "strong" and more or e.kind == "held" and less or much(e.node.cell.glass)
end

-- The way of the new strength: from where it leaves the Boost, around mirrors, up to a ring, a piece or the edge.
-- A list of straight stretches, in squares: { x, y, dx, dy, n }
local function wayFrom(node, grid)
    local d, x, y = ({ "N", "E", "S", "W" })[node.exit], node.x, node.y
    local way, long = {}, 0
    for _ = 1, 40 do
        local dx, dy = Dir.toVector(d)
        local s, on = { x = x, y = y, dx = dx, dy = dy, n = 0 }, false
        while true do
            x, y = x + dx, y + dy
            if not grid:isInBounds(x, y) then break end
            s.n = s.n + 1
            if grid:getHole(x, y) then break end
            local cell = grid:get(x, y)
            if cell then
                on = cell.type == "MIRROR" and Objects.MIRROR_REDIRECT[cell.config.orient][Dir.opposite(d)]
                break
            end
        end
        way[#way + 1], long = s, long + s.n
        if not on or long > 40 then break end
        d = on
    end
    way.long, way.key = long, node.x .. "," .. node.y .. "," .. ({ "N", "E", "S", "W" })[node.exit]
    return way
end

-- The player has changed the board, and the light is there already. old and new: the machine before, if there was one, and after.
-- Returns what is going on now, or nil: a list of { node, kind, from, to, long, p = how far it is, 0 to 1 }, and lead,
-- the one that is heard and felt
local CHANGED = 0.02
function Power.begin(old, new, time)
    local was, out = {}, nil
    for _, node in ipairs(old and old.nodes or {}) do if node.type == "BOOSTER" then was[node.cell.glass] = node end end
    for _, node in ipairs(new.nodes) do
        if node.type == "BOOSTER" then
            local before, at = was[node.cell.glass], node.feed * 3
            local at0, change = before and before.feed * 3, 0
            for k = 0, 2 do change = change + math.abs(node.i[at - k] - (before and before.i[at0 - k] or 0)) end
            if change > CHANGED then
                local kind, from, to, long = kindOf(node)
                if kind then
                    out = out or { t = time }
                    local e = { node = node, kind = kind, from = from, to = to, long = long, p = 0 }
                    out[#out + 1] = e
                    if not out.lead or math.abs(to - from) > math.abs(out.lead.to - out.lead.from) then out.lead = e end
                end
            end
        end
    end
    return out
end

-- After the glass has changed: how far everything is. An entry whose glass is there gets over, the time of it, and
-- if the beam is stronger now the way that runs along
local THERE, LATE = 0.96, 0.15
function Power.follow(powers, grid, time)
    for _, e in ipairs(powers) do
        if not e.over then
            e.p = math.max(e.p, math.min(1, (follow(e) - e.from) / (e.to - e.from)))
            if e.p >= THERE then
                e.over, e.p = time, 1
                if e.kind == "strong" then e.way = wayFrom(e.node, grid) end
            elseif time - powers.t > e.long + LATE then e.over, e.kind = time, "none" end       -- something else came between
        end
    end
end

return Power

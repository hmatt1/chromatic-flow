-- What happens when a level is solved: the board plays itself. Light runs once more from every Light through
-- all the player has built, and whatever it passes answers. This is the score of that, one list for the eye,
-- the ear and the hand. No drawing here, see finale_view.lua.
--
-- Every way is a whole number of squares long and light goes at one speed, so where the pieces stand is the
-- rhythm, and the colors are the melody. Another answer to the same level is another piece of music.
--
-- Where beams come together the light waits for the last of them: that is when the mix is there. In a machine
-- that goes round in a circle somebody has to begin, and that is whoever has waited longest; from there it
-- goes round once. A ring keeps its light until the last one has its own. Then all of them let go
-- together, and all are at the way on in the same moment. They go in, and it is dark and silent for a breath, before it
-- opens and everything is home.

local Solver = require "game.solver"

local Finale = {}

Finale.MOST = 24                          -- events at most: more than that is a rattle
local SHORTEST, LONGEST = 0.66, 1.80      -- seconds from the first light until all rings have theirs
local BASE, PER_SQUARE, PER_MOMENT = 0.30, 0.030, 0.060      -- in between: the longer the way, and the more there is on it
Finale.BREATH, Finale.FALL = 0.09, 0.54   -- all rings have their light: a breath, and then how long until it is home,
Finale.FLIGHT = 0.35                      -- of which it is on its way for this long
local FAINT = 0.012                       -- as everywhere, less can't be seen
local SAME = 1e-6                         -- of a square: the same moment

local FACE = { "N", "E", "S", "W" }
local DX, DY = { 0, 1, 0, -1 }, { -1, 0, 1, 0 }

local function sum(b) return b.r + b.g + b.b end
local function rounded(v) return math.floor(v * 100 + 0.5) / 100 end
-- Only its hue, and a little rounded: glass that is full is never quite the same twice
local function hue(r, g, b)
    local m = math.max(r, g, b)
    if m <= 0 then return { 1, 1, 1 } end
    return { rounded(r / m), rounded(g / m), rounded(b / m) }
end

-- In a machine that flashes, or that remembers, some beams are dark right now. They belong to it all the
-- same, so its light is taken as it would be with clear glass, where nothing holds anything back. It is also the
-- same in every moment that way
local function machineOf(grid, goals, machine)
    local turns = false
    for _, ring in ipairs(grid:getHoles()) do turns = turns or ring.flashes or ring.order end
    if not turns then return machine or Solver.compile(grid:toLayout()) end
    local layout, cells = grid:toLayout(), {}
    for key, cell in pairs(grid.cells) do cells[key] = { type = cell.type, config = cell.config } end
    layout.cells = cells
    return Solver.compile(layout)
end

-- All rays that carry light, always in the same order: where each starts, and how far it goes
local function raysOf(machine, holes)
    local rays, most = {}, 0
    for _, node in ipairs(machine.nodes) do
        for _, ray in ipairs(node.rays) do
            local b = ray.beams[1]
            if sum(b) > FAINT then
                most = math.max(most, sum(b))
                local face, n = ray.at / 3 + 1, #ray.beams
                local r = { node = node, face = face, dx = DX[face], dy = DY[face], x = node.x, y = node.y, d = FACE[face],
                    cells = n, target = ray.target, into = ray.into and ray.into / 3 + 1, color = hue(b.r, b.g, b.b), power = sum(b) }
                -- To the middle of the piece or the ring it ends in, or to the edge of the board
                r.hole = not ray.target and holes[(node.x + r.dx * (n - 1)) .. "," .. (node.y + r.dy * (n - 1))] or nil
                r.length = ray.target and n or r.hole and n - 1 or n - 0.5
                -- Where colors take turns, clear glass has all of them at once, and that is a mix the ring never gets: it
                -- has the one it was solved with
                local h = r.hole
                if h and h.order and h.flashes and h.entryDir == r.d then local t = h.order[#h.order]; r.color = hue(t.r, t.g, t.b) end
                rays[#rays + 1] = r
            end
        end
    end
    table.sort(rays, function(a, b)
        if a.y ~= b.y then return a.y < b.y elseif a.x ~= b.x then return a.x < b.x end
        return a.face < b.face
    end)
    for _, r in ipairs(rays) do
        r.strength, r.seen = r.power / most, r.length
        -- Two that run into each other head-on stop where they are equally bright, as on the board
        for _, o in ipairs(r.target and rays or {}) do
            if o.node == r.target and o.target == r.node and o.face == r.into then
                r.seen = math.max(0.5, math.min(r.length - 0.5, r.length / 2 + math.log(r.power / o.power) / (2 * Solver.DECAY)))
            end
        end
    end
    return rays
end

-- Does this piece do something with light that comes in on this side?
local function takes(node, face)
    if node.type == "ORB" then
        for _, f in ipairs(node.ins) do if f == face then return true end end
        return false
    elseif node.type == "PRISM" then return face == node.into
    elseif node.type == "BOOSTER" then return face == node.pass or face == node.feed end
    return node.type == "MIRROR" or node.type == "WALL"
end

-- Sends the light off and follows it. Every ray gets start, in squares. Returns all answers of the pieces,
-- { at, kind, x, y, node, color, strength, ways, outs, from }; from: the way the light was going
local function follow(rays)
    local out, needs, waiting, coming, answers = {}, {}, {}, {}, {}
    for _, r in ipairs(rays) do
        out[r.node] = out[r.node] or {}
        table.insert(out[r.node], r)
        if r.target and takes(r.target, r.into) then needs[r.target] = (needs[r.target] or 0) + 1 end
    end

    local function answer(kind, node, at, sent, last)
        local r, g, b, strength = 0, 0, 0, 0
        for _, ray in ipairs(sent) do
            r, g, b = r + ray.color[1] * ray.power, g + ray.color[2] * ray.power, b + ray.color[3] * ray.power
            strength = math.max(strength, ray.strength)
        end
        if #sent == 0 then             -- it stays in there: what has come in
            local w = waiting[node] or { r = last.color[1], g = last.color[2], b = last.color[3], strength = last.strength }
            r, g, b, strength = w.r, w.g, w.b, w.strength
        end
        answers[#answers + 1] = { at = at, kind = kind, x = node.x, y = node.y, node = node, color = hue(r, g, b),
            strength = strength, ways = math.max(1, math.min(3, #sent)), outs = sent, from = last and last.d }
    end
    local function send(ray, at)
        if ray.start then return end
        ray.start = at
        coming[#coming + 1] = ray
    end
    local function fire(node, at, last)
        local w = waiting[node]
        if w then w.done = true end
        local sent = out[node] or {}
        -- An Orb without points keeps its light, and shows it. A Boost that lets nothing out says nothing
        if #sent > 0 or node.type == "ORB" then answer(node.type == "ORB" and (w.n > 1 and "mix" or "orb") or node.type == "PRISM" and "prism" or "boost", node, at, sent, last) end
        for _, ray in ipairs(sent) do send(ray, at) end
    end

    for _, r in ipairs(rays) do
        if r.node.type == "SOURCE" then
            answer("light", r.node, 0, { r }, nil)
            send(r, 0)
        end
    end
    while true do
        local first, i                              -- whatever arrives next
        for k, ray in ipairs(coming) do
            local at = ray.start + ray.length
            if not first or at < first - SAME then first, i = at, k end
        end
        if i then
            local ray = table.remove(coming, i)
            local node = ray.target
            if node and takes(node, ray.into) then
                if node.type == "MIRROR" then
                    local sent = {}
                    for _, on in ipairs(out[node] or {}) do if on.face == node.turn[ray.into] then sent[1] = on end end
                    if sent[1] and not sent[1].start then answer("mirror", node, first, sent, ray); send(sent[1], first) end
                elseif node.type == "WALL" then answer("block", node, first, {}, ray)
                else
                    local w = waiting[node] or { n = 0, first = first, r = 0, g = 0, b = 0, strength = 0 }
                    waiting[node] = w
                    if not w.done then
                        local much = ray.power * math.exp(-Solver.DECAY * ray.length)
                        w.r, w.g, w.b = w.r + ray.color[1] * much, w.g + ray.color[2] * much, w.b + ray.color[3] * much
                        w.strength = math.max(w.strength, ray.strength)
                        w.n, w.last, w.ray = w.n + 1, first, ray
                        w.beam = w.beam or node.type ~= "BOOSTER" or ray.into == node.pass
                        if w.n >= needs[node] then fire(node, first, ray) end
                    end
                end
            end
        else                                        -- all wait for each other: a circle
            local best, w
            for _, r in ipairs(rays) do             -- in the order of the board
                local one = waiting[r.node]
                if one and not one.done and one.beam and (not w or one.first < w.first - SAME) then best, w = r.node, one end
            end
            if not best then break end
            fire(best, w.last, w.ray)
        end
    end
    return answers
end

-- Where two beams cross without touching, when the second one comes by
local function crossings(rays, answers)
    local seen, order = {}, {}
    for _, r in ipairs(rays) do
        for k = 1, r.start and r.cells - (r.hole and 2 or 1) or 0 do
            local key = (r.x + r.dx * k) .. "," .. (r.y + r.dy * k)
            local s = seen[key]
            if not s then
                s = { x = r.x + r.dx * k, y = r.y + r.dy * k }
                seen[key], order[#order + 1] = s, s
            end
            local way = r.dx ~= 0 and "across" or "down"
            if not s[way] or r.start + k < s[way].at then s[way] = { at = r.start + k, ray = r } end
        end
    end
    for _, s in ipairs(order) do
        if s.across and s.down then
            local a, b = s.across.ray, s.down.ray
            answers[#answers + 1] = { at = math.max(s.across.at, s.down.at), kind = "cross", x = s.x, y = s.y, ways = 2, outs = {},
                color = hue(a.color[1] + b.color[1], a.color[2] + b.color[2], a.color[3] + b.color[3]), strength = math.min(a.strength, b.strength) }
        end
    end
end

-- What goes first if there is too much of it, and what comes first in the same moment
local RANK = { cross = 1, block = 2, light = 3, orb = 4, mirror = 5, boost = 6, prism = 7, mix = 8, ring = 9, home = 10 }

local function before(a, b)
    if math.abs(a.t - b.t) > SAME then return a.t < b.t end
    if a.kind ~= b.kind then return RANK[a.kind] < RANK[b.kind] end
    if a.y ~= b.y then return a.y < b.y end
    return a.x < b.x
end

local function sameColor(a, b) return math.abs(a[1] - b[1]) + math.abs(a[2] - b[2]) + math.abs(a[3] - b[3]) < 0.15 end

-- The list that sounds and taps are made from. Two of a kind and a color in one moment are one
local function eventsOf(answers, home)
    local events = {}
    for _, a in ipairs(answers) do
        local with
        for _, e in ipairs(events) do
            if e.kind == a.kind and math.abs(e.t - a.t) < 0.004 and sameColor(e.color, a.color) and (a.kind ~= "ring") then with = e end
        end
        if with then with.ways, with.strength = math.min(3, with.ways + a.ways), math.max(with.strength, rounded(a.strength))
        else events[#events + 1] = { t = a.t, kind = a.kind, x = a.x, y = a.y, color = a.color, strength = rounded(a.strength), ways = a.ways } end
    end
    while #events >= Finale.MOST do
        local least = 1
        for i, e in ipairs(events) do
            local l = events[least]
            if RANK[e.kind] < RANK[l.kind] or e.kind == l.kind and e.strength < l.strength then least = i end
        end
        table.remove(events, least)
    end
    events[#events + 1] = home
    local count = {}
    for _, e in ipairs(events) do
        count[e.kind] = (count[e.kind] or 0) + 1
        e.index = count[e.kind]
    end
    for _, e in ipairs(events) do e.count = count[e.kind] end
    return events
end

-- grid, goals: the board that was just solved. home: { x, y }, the middle of the way on, in points. machine: the
-- board as the solver knows it, if there is one already. Returns
--   events, length   what plan and sounds go by: see there. The last one is home, at length
--   rays             the ways of the light: x, y, dx, dy, d, length in squares and how much of it is seen, start in
--                    seconds, color, power and strength
--   answers          every piece on its own, by time: t, kind, x, y, node, color, strength, outs (rays), from
--   rings            { hole, x, y, t, color, d }, by time
--   square           seconds for a square. leave: when the rings let go. arrive: when their light goes in. colors: what
--                    comes home
function Finale.compose(grid, goals, home, machine)
    machine = machineOf(grid, goals, machine)
    local holes = {}
    for _, h in ipairs(grid:getHoles()) do holes[h.x .. "," .. h.y] = h end
    local rays = raysOf(machine, holes)
    local answers = follow(rays)
    crossings(rays, answers)

    local arrived, last = {}, 0
    for _, r in ipairs(rays) do
        if r.hole and r.start and r.d == r.hole.entryDir then
            arrived[r.hole], last = r, math.max(last, r.start + r.length)
        end
    end
    -- A machine goes round to its end, even if its ring is at the beginning. And how much there is to hear
    local moments = {}
    for _, a in ipairs(answers) do
        if a.kind ~= "cross" and a.kind ~= "block" then last = math.max(last, a.at) end
        moments[rounded(a.at)] = true
    end
    last = math.max(last, 1)
    local many = 0
    for at in pairs(moments) do if at <= last + 0.01 then many = many + 1 end end
    for _, h in ipairs(grid:getHoles()) do          -- one that no light reaches in a single round comes with the last
        local r, t = arrived[h], h.order and h.order[#h.order] or h.target
        answers[#answers + 1] = { at = r and r.start + r.length or last, kind = "ring", x = h.x, y = h.y, hole = h, ways = 1, outs = {},
            color = r and not h.order and sum(machine.beams[h.x .. "," .. h.y .. "," .. h.entryDir]) > FAINT and r.color or hue(t.r, t.g, t.b),
            strength = r and r.strength or 0.5, from = h.entryDir }
    end

    local run = math.max(SHORTEST, math.min(LONGEST, BASE + PER_SQUARE * last + PER_MOMENT * many))
    local square, kept, rings, colors = run / last, {}, {}, {}
    local leave = run + Finale.BREATH
    for _, a in ipairs(answers) do
        a.t = a.at * square
        if a.t < leave then kept[#kept + 1] = a end        -- light that runs on and on into nowhere isn't waited for
    end
    table.sort(kept, before)
    local r, g, b = 0, 0, 0
    for _, a in ipairs(kept) do
        if a.kind == "ring" then
            rings[#rings + 1] = { hole = a.hole, x = a.x, y = a.y, t = a.t, color = a.color, d = a.from }
            if not a.hole.order then colors[#colors + 1] = a.color end
            for _, t in ipairs(a.hole.order or {}) do colors[#colors + 1] = hue(t.r, t.g, t.b) end          -- all it had
            r, g, b = r + a.color[1], g + a.color[2], b + a.color[3]
        end
    end
    local shown = {}
    for _, ray in ipairs(rays) do
        if ray.start then
            ray.start = ray.start * square
            shown[#shown + 1] = ray
        end
    end
    local length = leave + Finale.FALL
    local events = eventsOf(kept, { t = length, kind = "home", x = home and home.x or 0, y = home and home.y or 0,
        color = hue(r, g, b), strength = 1, ways = math.min(3, #rings) })
    return { events = events, length = length, rays = shown, answers = kept, rings = rings, square = square, leave = leave,
        arrive = leave + Finale.FLIGHT, colors = colors }
end

return Finale

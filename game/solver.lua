-- Works out where the light goes, and how the glass of the boosters changes over time.
--
-- Light is instant: for a given board and given glass there is one answer, found again
-- every step. Glass takes time, and is the only thing that remembers. It is kept in each
-- booster's cell as cell.glass, how full it is of each colour, 1 in all being full.
--
-- The board is compiled into pieces and the rays between them once per edit. After that
-- a step only does arithmetic and makes no garbage, so it can run many times a second.

local Objects = require "game.objects"
local Dir = Objects.Dir

local Solver = {}

Solver.DECAY   = 0.15       -- fading per cell: exp(-0.15), about 14%
Solver.EPSILON = 0.01       -- light fainter than this is gone
Solver.LAMP    = 1.5        -- brightness of a Light

local SETTLED   = 1e-4      -- changes smaller than this don't matter
local MAX_SWEEP = 400       -- for a new board
local FEW_SWEEP = 24        -- between steps, starting from the last answer

local FACES = { "N", "E", "S", "W" }
local INDEX = { N = 1, E = 2, S = 3, W = 4 }
local ACROSS = { 3, 4, 1, 2 }

local function intensity(b)
    return (b and ((b.r or 0) + (b.g or 0) + (b.b or 0))) or 0
end
Solver.intensity = intensity

-- Faces light can leave a piece by
local function exits(cell)
    local c = cell.config or {}
    if cell.type == "SOURCE" then return { c.dir }
    elseif cell.type == "MIRROR" then return FACES
    elseif cell.type == "ORB" then return c.outputs or {}
    elseif cell.type == "PRISM" then return { c.outputR, c.outputG, c.outputB }
    elseif cell.type == "BOOSTER" then return { c.exitFace } end
    return {}
end

-- A piece as the solver sees it. i and o hold the light at its faces, three numbers each.
local function newNode(cell, x, y)
    local c = cell.config or {}
    local node = { cell = cell, type = cell.type, x = x, y = y, rays = {}, i = {}, o = {} }
    for n = 1, 12 do node.i[n], node.o[n] = 0, 0 end
    if cell.type == "SOURCE" then
        node.color, node.outs = c.color, { INDEX[c.dir] }
    elseif cell.type == "MIRROR" then
        node.turn = {}
        for from, to in pairs(Objects.MIRROR_REDIRECT[c.orient] or {}) do node.turn[INDEX[from]] = INDEX[to] end
    elseif cell.type == "ORB" then
        node.ins, node.outs = {}, {}
        for _, f in ipairs(Objects.orbInputs(c)) do node.ins[#node.ins + 1] = INDEX[f] end
        for _, f in ipairs(c.outputs or {}) do node.outs[#node.outs + 1] = INDEX[f] end
    elseif cell.type == "PRISM" then
        node.into = INDEX[c.inputFace]
        node.outs = { INDEX[c.outputR], INDEX[c.outputG], INDEX[c.outputB] }
    elseif cell.type == "BOOSTER" then
        node.pass, node.feed, node.exit = INDEX[c.passFace], INDEX[c.feedFace], INDEX[c.exitFace]
        cell.glass = cell.glass or { r = 0, g = 0, b = 0 }
    end
    return node
end

local Machine = {}
Machine.__index = Machine

-- Does light that comes in at a face go on into this ray of the piece?
local function goesOn(node, face, ray)
    if node.type == "MIRROR" then return node.turn[face] == ray.at / 3 + 1
    elseif node.type == "BOOSTER" then return face == node.pass
    elseif node.type == "PRISM" then return face == node.into
    elseif node.type == "ORB" then
        for _, out in ipairs(node.outs) do if out == face then return false end end
        return true
    end
    return false
end

-- Gives every beam along: how many cells its light has come from its Light, around mirrors and
-- through pieces. Drawing needs it, to let the waves run on without a jump. Each Light starts
-- somewhere else, or all of them would be in step: across and down so many cells later that no
-- two within 8 cells look alike, and neighbors don't seem to follow each other. It depends only on
-- where a Light stands, whatever is changed elsewhere. Where light from several comes together, the
-- shortest way counts. Dark beams have it too: a machine that blinks doesn't move the waves.
local ACROSS_LATER, DOWN_LATER = 3.375, 15.25
local function measure(nodes)
    local starts, d, last = {}, 0, 0        -- by distance: a ray that starts there, how much later its Light is, the next ray, ...
    local function start(ray, distance, later)
        local list = starts[distance] or {}
        starts[distance], last = list, math.max(last, distance)
        list[#list + 1], list[#list + 2] = ray, later
    end
    for _, node in ipairs(nodes) do
        if node.type == "SOURCE" then start(node.rays[1], 0, node.x * ACROSS_LATER + node.y * DOWN_LATER) end
    end
    while d <= last do
        local list = starts[d] or {}
        for n = 1, #list, 2 do
            local ray, later = list[n], list[n + 1]
            if not ray.distance or ray.distance == d and later < ray.later then
                ray.distance, ray.later = d, later
                for k, beam in ipairs(ray.beams) do beam.along = d + k - 1 + later end
                for _, on in ipairs(ray.target and ray.target.rays or {}) do
                    if goesOn(ray.target, ray.into / 3 + 1, on) then start(on, d + #ray.beams, later) end
                end
            end
        end
        d = d + 1
    end
end

-- layout: { cells, holes, gridW, gridH, room }, as in grid.lua. Cells hold { type, config, glass }.
-- lamp: brightness of its Lights
function Solver.compile(layout, lamp)
    local self = setmetatable({ nodes = {}, rays = {}, beams = {}, lamp = lamp or Solver.LAMP }, Machine)
    local room = layout.room or 0
    local minX, minY, maxX, maxY = 1 - room, 1 - room, layout.gridW + room, layout.gridH + room
    local holes, byKey = {}, {}
    for _, h in ipairs(layout.holes or {}) do holes[h.x .. "," .. h.y] = h end

    for key, cell in pairs(layout.cells) do
        local x, y = key:match("^(-?%d+),(-?%d+)$")
        byKey[key] = newNode(cell, tonumber(x), tonumber(y))
    end

    for _, node in pairs(byKey) do
        for _, face in ipairs(exits(node.cell)) do
            local f = INDEX[face]
            local dx, dy = Dir.toVector(face)
            local ray = { node = node, at = (f - 1) * 3, beams = {}, fade = {} }
            local x, y, n = node.x, node.y, 0
            while true do
                ray.beams[n + 1] = { r = 0, g = 0, b = 0 }
                ray.fade[n + 1] = math.exp(-Solver.DECAY * n)
                self.beams[x .. "," .. y .. "," .. face] = ray.beams[n + 1]
                if n > 0 and holes[x .. "," .. y] then break end
                x, y, n = x + dx, y + dy, n + 1
                if x < minX or x > maxX or y < minY or y > maxY then break end
                local target = byKey[x .. "," .. y]
                if target then
                    ray.target, ray.into = target, (ACROSS[f] - 1) * 3
                    ray.factor = math.exp(-Solver.DECAY * n)
                    break
                end
            end
            node.rays[#node.rays + 1] = ray
            self.rays[#self.rays + 1] = ray
        end
    end

    -- Pieces in the order light reaches them, so one sweep does everything but loops
    local seen, order = {}, {}
    local function visit(node)
        if seen[node] then return end
        seen[node] = true
        for _, ray in ipairs(node.rays) do if ray.target then visit(ray.target) end end
        order[#order + 1] = node
    end
    for _, node in pairs(byKey) do if node.type == "SOURCE" then visit(node) end end
    for _, node in pairs(byKey) do visit(node) end
    for n = #order, 1, -1 do self.nodes[#self.nodes + 1] = order[n] end
    measure(self.nodes)

    self.holes = layout.holes or {}
    self:light(MAX_SWEEP)
    return self
end

-- What a piece sends out, given what is coming in
local function work(node, lamp)
    local i, o, kind = node.i, node.o, node.type
    if kind == "ORB" then
        local r, g, b, ins, outs = 0, 0, 0, node.ins, node.outs
        for n = 1, #ins do
            local at = ins[n] * 3
            r, g, b = r + i[at - 2], g + i[at - 1], b + i[at]
        end
        local share = 1 / math.max(1, #outs)
        for n = 1, #outs do
            local at = outs[n] * 3
            o[at - 2], o[at - 1], o[at] = r * share, g * share, b * share
        end
    elseif kind == "BOOSTER" then
        local from, to = node.pass * 3, node.exit * 3
        local r, g, b = i[from - 2] * node.r, i[from - 1] * node.g, i[from] * node.b
        local k = Objects.limit(r + g + b)
        o[to - 2], o[to - 1], o[to] = r * k, g * k, b * k
    elseif kind == "MIRROR" then
        for f = 1, 4 do
            local from, to = f * 3, (node.turn[f] or f) * 3
            if node.turn[f] then o[to - 2], o[to - 1], o[to] = i[from - 2], i[from - 1], i[from] end
        end
    elseif kind == "PRISM" then
        local from = node.into * 3
        for c = 1, 3 do o[node.outs[c] * 3 - 3 + c] = i[from - 3 + c] end
    elseif kind == "SOURCE" then
        local at = node.outs[1] * 3 - 3
        o[at + 1] = node.color == "R" and lamp or 0
        o[at + 2] = node.color == "G" and lamp or 0
        o[at + 3] = node.color == "B" and lamp or 0
    end
end

-- What one piece does with the light arriving at its faces: { face -> beam } both ways
function Solver.through(kind, config, inputs, glass)
    local node = newNode({ type = kind, config = config, glass = glass }, 0, 0)
    for face, beam in pairs(inputs or {}) do
        local at = INDEX[face] * 3
        node.i[at - 2], node.i[at - 1], node.i[at] = beam.r or 0, beam.g or 0, beam.b or 0
    end
    if kind == "BOOSTER" then node.r, node.g, node.b = Objects.boostGains(node.cell.glass) end
    work(node, Solver.LAMP)
    local out = {}
    for _, face in ipairs(FACES) do
        local at = INDEX[face] * 3
        local beam = { r = node.o[at - 2], g = node.o[at - 1], b = node.o[at] }
        if intensity(beam) > 0 then out[face] = beam end
    end
    return out
end

-- Finds the light for the glass as it is now. Returns whether it settled.
function Machine:light(sweeps)
    local nodes, eps = self.nodes, Solver.EPSILON
    self.changes = false                 -- does it have glass, so that its light can change by itself?
    for n = 1, #nodes do
        local node = nodes[n]
        if node.type == "BOOSTER" then
            self.changes = true
            node.r, node.g, node.b = Objects.boostGains(node.cell.glass)
        end
    end
    local settled = false
    for _ = 1, sweeps or FEW_SWEEP do
        local change = 0
        for n = 1, #nodes do
            local node = nodes[n]
            work(node, self.lamp)
            local o, rays = node.o, node.rays
            for k = 1, #rays do
                local ray = rays[k]
                local target = ray.target
                if target then
                    local at, into, i, f = ray.at, ray.into, target.i, ray.factor
                    local r, g, b = o[at + 1] * f, o[at + 2] * f, o[at + 3] * f
                    if r + g + b < eps then r, g, b = 0, 0, 0 end
                    local d = math.abs(r - i[into + 1]) + math.abs(g - i[into + 2]) + math.abs(b - i[into + 3])
                    if d > change then change = d end
                    i[into + 1], i[into + 2], i[into + 3] = r, g, b
                end
            end
        end
        if change < SETTLED then
            settled = true
            break
        end
    end
    self:shine()
    self.settled = settled
    return settled
end

-- The beams as the rest of the game sees them, one per cell and direction
function Machine:shine()
    local eps = Solver.EPSILON
    for n = 1, #self.rays do
        local ray = self.rays[n]
        local o, at, beams, fade = ray.node.o, ray.at, ray.beams, ray.fade
        local r, g, b = o[at + 1], o[at + 2], o[at + 3]
        for k = 1, #beams do
            local beam, f = beams[k], fade[k]
            if (r + g + b) * f < eps then f = 0 end
            beam.r, beam.g, beam.b = r * f, g * f, b * f
        end
    end
end

-- Looking ahead. Between two changes by the player a machine can only go one way, so it can find out what
-- will come of a board: remember() keeps how it is now, and swap() trades that for how it is by then. In
-- between, step() is time that only passes for the one that looks ahead. Everything is changed in
-- place, so whoever swaps has to swap back before anybody else looks.
function Machine:remember()
    self.other = self.other or {}
    local other, k = self.other, 0
    for n = 1, #self.nodes do
        local node = self.nodes[n]
        for f = 1, 12 do other[k + f], other[k + 12 + f] = node.i[f], node.o[f] end
        k = k + 24
        local glass = node.type == "BOOSTER" and node.cell.glass
        if glass then other[k + 1], other[k + 2], other[k + 3], k = glass.r, glass.g, glass.b, k + 3 end
    end
end

function Machine:swap()
    local other, k = self.other, 0
    for n = 1, #self.nodes do
        local node = self.nodes[n]
        local i, o = node.i, node.o
        for f = 1, 12 do
            i[f], other[k + f] = other[k + f], i[f]
            o[f], other[k + 12 + f] = other[k + 12 + f], o[f]
        end
        k = k + 24
        local glass = node.type == "BOOSTER" and node.cell.glass
        if glass then
            glass.r, other[k + 1] = other[k + 1], glass.r
            glass.g, other[k + 2] = other[k + 2], glass.g
            glass.b, other[k + 3] = other[k + 3], glass.b
            k = k + 3
        end
    end
    self:shine()
end

-- Lets the glass change for dt seconds, then finds the light again
function Machine:step(dt)
    local nodes = self.nodes
    for n = 1, #nodes do
        local node = nodes[n]
        if node.type == "BOOSTER" then
            local i, side, beam = node.i, node.feed * 3, node.pass * 3
            Objects.fillGlass(node.cell.glass, i[side - 2], i[side - 1], i[side],
                i[beam - 2] + i[beam - 1] + i[beam], dt)
        end
    end
    return self:light()
end

-- The light arriving at each target ring, by ring
function Machine:delivered()
    local out = {}
    for _, h in ipairs(self.holes) do
        local beam = self.beams[h.x .. "," .. h.y .. "," .. h.entryDir]
        if intensity(beam) > 0 then out[h] = beam end
    end
    return out
end

-- The light on a board whose glass doesn't change: beams, light at the targets, settled
function Solver.solve(layout, lamp)
    local machine = Solver.compile(layout, lamp)
    return machine.beams, machine:delivered(), machine.settled
end

return Solver

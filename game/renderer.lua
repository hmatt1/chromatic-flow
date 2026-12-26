-- Draws Chromatic Flow from a view table supplied by the scene. The scene owns
-- state and input; nothing here changes the game. Board drawing is in this file,
-- piece glyphs in pieces.lua, and the HUD, dock and panels in ui.lua.

local Style     = require "game.style"
local Pieces    = require "game.pieces"
local Particles = require "game.particles"
local Goals     = require "game.goals"
local UI        = require "game.ui"
local Home      = require "game.home"
local Grip      = require "game.grip"
local Layout    = require "game.layout"
local W         = require "game.widgets"

local Renderer = {}

local FLOW_SPEED    = 1.6    -- cells per second
local FACES         = { "N", "E", "S", "W" }

local lastGrid = nil
local litHoles = {}         -- since when each target has been lit, or false
local litAt = setmetatable({}, { __mode = "k" })     -- when each target last lit up
local HALO_TIME = 0.35
local hitAt = {}            -- when each beam that ends at a source got there
local celebrated = nil     -- the win that has had its sparks
-- Sparks off a ring as it accepts light, a few more for a moment, and when the level is solved
local ACCEPT = { from = 0.36, slow = 1.2, fast = 2.2, short = 0.28, long = 0.45, small = 0.035, big = 0.060, alpha = 0.85 }
local SOLVED = { from = 0.38, slow = 2.0, fast = 2.4, short = 0.45, long = 0.55, small = 0.055, big = 0.055, alpha = 0.90, even = true }
local ACCEPTS, SOLVES, AFTER_RATE, AFTER_TIME = 8, 12, 2, 0.8

-- ── Helpers ──────────────────────────────────────────────────────────────────

local parsed = {}
local function parseKey(key)
    local p = parsed[key]
    if not p then
        local x, y, d = key:match("^(-?%d+),(-?%d+),?([NESW]?)$")
        if not x then return nil end
        p = { x = tonumber(x), y = tonumber(y), d = d }
        if d ~= "" then
            local dx, dy = Style.dir(d)
            p.cell = p.x .. "," .. p.y
            p.ahead = (p.x + dx) .. "," .. (p.y + dy)
            p.behind = (p.x - dx) .. "," .. (p.y - dy)
            p.against = p.cell .. "," .. Style.opposite(d)
            p.aheadAgainst = p.ahead .. "," .. Style.opposite(d)
            p.next, p.previous = p.ahead .. "," .. d, p.behind .. "," .. d
        else
            -- Where light arriving at each face of this cell comes from
            p.from, p.out = {}, {}
            for _, f in ipairs(FACES) do
                local dx, dy = Style.dir(f)
                p.out[f] = p.x .. "," .. p.y .. "," .. f
                p.from[f] = (p.x + dx) .. "," .. (p.y + dy) .. "," .. Style.opposite(f)
            end
        end
        parsed[key] = p
    end
    return p
end

local function intensity(b)
    return b and ((b.r or 0) + (b.g or 0) + (b.b or 0)) or 0
end

local function center(cam, gx, gy)
    return cam.x + (gx - 0.5) * cam.cs, cam.y + (gy - 0.5) * cam.cs
end

-- The beam arriving at a face of the piece in cell p. A target next door absorbs
-- its light, though the solver still lists that beam in the target's cell.
local function arriving(p, f, view)
    local beam = view.beams[p.from[f]]
    if intensity(beam) <= 0.012 then return nil end
    local dx, dy = Style.dir(f)
    if view.grid:getHole(p.x + dx, p.y + dy) then return nil end
    return beam
end

-- Viewfinder corners. They frame a cell without boxing in the piece's own outline.
local function corners(cx, cy, half, len, width)
    love.graphics.setLineWidth(width)
    for _, l in ipairs(W.corners(cx, cy, half, len)) do love.graphics.line(l) end
end

-- How strong everything is that is only there to feel good: 0 is none of it, 1 all
local function effects(view)
    local prefs = view.prefs
    if prefs and prefs.calm then return 0 end
    return prefs and prefs.effects or 1
end

-- ── Board ────────────────────────────────────────────────────────────────────

function Renderer.drawBoard(view)
    local cam, cs = view.cam, view.cam.cs
    local w, h = view.grid.gridW * cs, view.grid.gridH * cs
    Style.color(Style.board)
    love.graphics.rectangle("fill", cam.x, cam.y, w, h, cs * 0.25, cs * 0.25)

    Style.color(Style.grid)
    love.graphics.setLineWidth(1)
    for x = 1, view.grid.gridW - 1 do
        love.graphics.line(cam.x + x * cs, cam.y, cam.x + x * cs, cam.y + h)
    end
    for y = 1, view.grid.gridH - 1 do
        love.graphics.line(cam.x, cam.y + y * cs, cam.x + w, cam.y + y * cs)
    end
end

-- ── Beams ────────────────────────────────────────────────────────────────────

-- A glow around every piece that sends out light. It goes under the beams: over them it
-- would lighten the part outside a piece but not the part inside, and show where they meet.
local function drawGlowsAround(view)
    local cam, cs = view.cam, view.cam.cs
    for key, cell in pairs(view.grid.cells) do
        if cell.type ~= "MIRROR" and cell.type ~= "WALL" then
            local p, strongest, most = parseKey(key), nil, 0.012
            for _, f in ipairs(FACES) do
                local b = view.beams[p.out[f]]
                local I = intensity(b)
                if I > most then strongest, most = b, I end
            end
            if strongest then
                local cx, cy = center(cam, p.x, p.y)
                Style.glowDot(cx, cy, cs * 0.85, Style.light(strongest.r, strongest.g, strongest.b),
                    (0.16 + 0.10 * math.min(3, most)) * Style.beamAlpha(most))
            end
        end
    end
end

-- Beams that meet head-on twist around each other, so both stay in the middle and can be
-- followed from end to end. How bright the other one is in the middle of this cell, or 0.
local ONE_CELL = math.exp(-0.15)          -- how much light is left after a cell
local function against(p, view)
    if view.grid:getHole(p.x, p.y) then return 0 end
    -- Light leaving a piece meets what comes from the next cell, unless that ends in a ring there
    local leaving = view.grid.cells[p.cell]
    local ahead = leaving and parseKey(p.ahead)
    if ahead and view.grid:getHole(ahead.x, ahead.y) then return 0 end
    local I = intensity(view.beams[leaving and p.aheadAgainst or p.against])
    if I <= 0.012 then return 0 end
    return leaving and I * ONE_CELL or I
end

-- Cells for one full turn of two beams around each other, about: from piece to piece there is
-- always a whole number of turns, so at both ends each beam is on its right, and at a mirror
-- the outer one stays the outer one. false: straight lanes, side by side.
Renderer.TWIST = 3
local boards = 0                          -- drawn so far
-- How far around the other one a beam is in the middle of this cell, and how much further with
-- every cell. It only depends on the two pieces the beams run between. Worked out once for
-- each stretch on a board, for all of its cells.
local function twist(p, view)
    if not Renderer.TWIST then return nil end
    if p.drawn == boards then return p.turn, p.rate end
    local cells, grid = view.grid.cells, view.grid
    local first = p
    while not cells[first.cell] and grid:isInBounds(first.x, first.y) do first = parseKey(first.previous) end
    local last, n = parseKey(first.next), 1
    while not cells[last.cell] and grid:isInBounds(last.x, last.y) do last, n = parseKey(last.next), n + 1 end
    -- Light meets at a mirror's middle, but at the edge of any other piece
    local a, b = cells[first.cell], cells[last.cell]
    local from = a and a.type == "MIRROR" and 0 or 0.5
    local length = n - from - (b and b.type == "MIRROR" and 0 or 0.5)
    local turns = math.floor(length / Renderer.TWIST + 0.5)
    local rate = turns > 0 and turns * 2 * math.pi / length or 0
    local q = first
    for i = 0, n - 1 do
        q.drawn, q.turn, q.rate = boards, (i - from) * rate % (2 * math.pi), rate
        q = parseKey(q.next)
    end
    return p.turn, p.rate
end

function Renderer.drawBeams(view)
    local beams, grid, cam = view.beams, view.grid, view.cam
    if not beams then return end
    local cs = cam.cs
    -- With reduced motion the pulses stand still
    local calm = view.prefs and view.prefs.calm
    local shapes = view.prefs and view.prefs.shapes
    local flow = calm and 0.5 or (view.time or 0) * FLOW_SPEED
    local phase = flow % 1

    local cells = grid.cells
    boards = boards + 1
    -- Glows, then beams, then any shapes: each pass keeps to one kind of drawing,
    -- which LÖVE can send to the GPU in a few batches.
    for pass = 1, shapes and 3 or 2 do
        love.graphics.setBlendMode(pass == 1 and "add" or "alpha")
        if pass == 1 then drawGlowsAround(view) end
        if pass == 2 then Style.beginBeams(flow, calm) end
        for key, beam in pairs(beams) do
            local I = intensity(beam)
            local p = I > 0.012 and parseKey(key)
            if p then
                local dx, dy = Style.dir(p.d)
                -- The segment runs from t0 to t1 along the direction of travel,
                -- with 0 at the cell centre.
                local t0, t1 = -0.5, 0.5
                if cells[p.cell] then t0 = 0 end
                if grid:getHole(p.x, p.y) then t1 = -0.36
                elseif cells[p.ahead] then
                    -- Light runs right up to a mirror, so you see it bounce
                    t1 = cells[p.ahead].type == "MIRROR" and 1 or 0.62
                end

                local cx, cy = center(cam, p.x, p.y)
                local c = Style.light(beam.r or 0, beam.g or 0, beam.b or 0)
                -- Faint beams look faint, so fading over distance is visible
                local a = Style.beamAlpha(I)
                local s = math.min(I, 3)

                if pass == 1 then
                    -- Next to a piece the glow fades towards its middle, where a round one
                    -- takes over
                    local gw, ga = cs * (0.75 + 0.35 * s), 0.30 * a
                    local g0, g1 = t0, math.min(t1, 0.5)
                    if t0 == 0 then
                        g0 = 0.5
                        Style.glowLine(cx, cy, cx + dx * 0.5 * cs, cy + dy * 0.5 * cs, gw, c, ga, "in")
                        Style.glowDot(cx, cy, cs * (0.6 + 0.2 * s), c, 0.22 * a)
                    end
                    if cells[p.ahead] and t1 > 0 then
                        Style.glowLine(cx + dx * 0.5 * cs, cy + dy * 0.5 * cs, cx + dx * cs, cy + dy * cs, gw, c, ga, "out")
                        Style.glowDot(cx + dx * cs, cy + dy * cs, cs * (0.6 + 0.2 * s), c, 0.22 * a)
                    end
                    if g1 > g0 then Style.glowLine(cx + dx * g0 * cs, cy + dy * g0 * cs, cx + dx * g1 * cs, cy + dy * g1 * cs, gw, c, ga) end
                elseif pass == 2 then
                    -- Swells travelling along the beam show which way the light goes;
                    -- with shapes on, those do it instead
                    -- Two beams part under the glass one comes from, and meet again at a mirror
                    local from, to = nil, nil
                    if t0 == 0 then from = cells[p.cell].type == "MIRROR" and 0 or 0.30 end
                    if t1 == 1 then to = 1
                    elseif t1 == 0.62 and intensity(beams[p.aheadAgainst]) > 0.012 then
                        t1 = 0.80               -- the point light comes out of is narrow, so go in deeper
                    end
                    local other, turn, rate = against(p, view), nil, nil
                    if other > 0 and not shapes then turn, rate = twist(p, view) end
                    Style.beam(cx, cy, dx, dy, t0, t1, cs, I, c,
                        not shapes and Style.flowAt(flow, p.x, p.y) or nil, 0, other, from, to, turn, rate)
                else
                    -- One shape per cell, taking turns between the colours in the
                    -- beam. The count is carried along so a shape keeps its form
                    -- as it crosses from cell to cell.
                    -- They keep clear of pieces and targets, so they can't be taken
                    -- for the arrows there.
                    local u, size = phase - 0.5, math.max(3, math.min(5, cs * 0.11))
                    local clear = (size + 5) / cs
                    local room = 1
                    if cells[p.cell] and cells[p.ahead] then u = 0.5         -- between two pieces side by side
                    elseif cells[p.cell] or grid:getHole(p.x, p.y) then room = 0 end
                    if cells[p.behind] then room = math.min(room, (u + 0.5 - clear) * 8) end
                    if u < 0.5 and (cells[p.ahead] or grid:getHole(p.x + dx, p.y + dy)) then room = math.min(room, (0.5 - clear - u) * 8) end
                    if room > 0 then
                        local r, g, b = beam.r or 0, beam.g or 0, beam.b or 0
                        local top = math.max(r, g, b) * 0.15
                        local s1 = r > top and "R" or nil
                        local s2 = g > top and "G" or nil
                        local s3 = b > top and "B" or nil
                        if not s1 then s1, s2, s3 = s2, s3, nil end
                        if not s1 then s1, s2, s3 = s2, s3, nil end
                        if not s2 then s2, s3 = s3, nil end
                        local count = s3 and 3 or s2 and 2 or 1
                        -- Of two colors, the one there is clearly more of comes twice as often
                        local a1, a2 = beam[s1:lower()], s2 and beam[s2:lower()] or 0
                        local more = count == 2 and (a1 > 1.5 * a2 and s1 or a2 > 1.5 * a1 and s2) or nil
                        local turn = (p.x * dx + p.y * dy - math.floor(flow)) % (more and 3 or count)
                        local ch = turn == 0 and s1 or turn == 1 and s2 or more or s3
                        -- With shapes beams keep to straight lanes: each color stays on its side
                        local over = against(p, view) > 0 and Style.laneShift(I) or 0
                        local x, y = cx + (dx * u - dy * over) * cs, cy + (dy * u + dx * over) * cs
                        Style.color(Style.bg, 0.85 * room)
                        Style.symbol(ch, x, y, size + 1.3, "fill", dx, dy)
                        Style.color(Style.white, math.max(0.7, a) * room)
                        Style.symbol(ch, x, y, size, "fill", dx, dy)
                    end
                end
            end
        end
        if pass == 2 then Style.endBeams() end
    end
end

-- Dotted lines showing where a piece would send light from this cell
function Renderer.drawGuides(view, objType, config, gx, gy)
    local grid, cam, cs = view.grid, view.cam, view.cam.cs
    local _, outs = Pieces.ports(objType, config)
    local from = view.drag and view.drag.from
    local c = Style.glyph
    if objType == "SOURCE" then c = Style[config.color or "R"] end
    for _, face in ipairs(outs) do
        local dx, dy = Style.dir(face)
        local x, y, n = gx + dx, gy + dy, 0
        while grid:isInBounds(x, y) and not grid:getHole(x, y)
            and (not grid:get(x, y) or (from and from.x == x and from.y == y)) do
            local a = 0.55 * math.exp(-0.13 * n)
            if a < 0.05 then break end
            local cx, cy = center(cam, x, y)
            Style.color(c, a)
            for i = 0, 1 do
                local t = -0.25 + i * 0.5
                love.graphics.circle("fill", cx + dx * t * cs, cy + dy * t * cs, math.max(1, cs * 0.045))
            end
            x, y, n = x + dx, y + dy, n + 1
        end
    end
end

-- ── Targets ──────────────────────────────────────────────────────────────────

local GATE = { E = math.pi, S = -math.pi / 2, W = 0, N = math.pi / 2 }

local function arc(cx, cy, rad, from, to, width)
    love.graphics.setLineWidth(width)
    love.graphics.arc("line", "open", cx, cy, rad, from, to, 36)
end

function Renderer.drawHoles(view)
    local cam, cs = view.cam, view.cam.cs
    local calm = view.prefs and view.prefs.calm
    local shapes = view.prefs and view.prefs.shapes
    for _, hole in ipairs(view.grid:getHoles()) do
        local cx, cy = center(cam, hole.x, hole.y)
        local shake = not calm and view.anims and view.anims[hole.x .. "," .. hole.y]
        if shake then cx = cx + (shake.dx or 0) * cs end
        local t = hole.target
        local c = Style.light(t.r, t.g, t.b)
        local beam = Goals.beamAt(hole, view.beams)
        local state, from = Goals.state(hole, view.beams)
        local lit = state == "lit"
        -- What the light does here is in its own colour, which can be a little off the ring's
        local arrived = lit and Style.light(beam.r, beam.g, beam.b) or c
        local rad = cs * 0.38
        local time = calm and 0 or view.time or 0

        if lit then
            Style.glowSpot(cx, cy, cs * (0.95 + 0.06 * math.sin(time * 4)), arrived, 0.25 + 0.14 * math.min(3, intensity(beam)))
            local k = not calm and litAt[hole] and (time - litAt[hole]) / HALO_TIME or 1
            if k >= 0 and k < 1 then
                local out = 1 - (1 - k) ^ 2
                Style.color(arrived, 0.9 * (1 - k))
                love.graphics.setLineWidth(cs * 0.10 * (1 - 0.6 * k))
                love.graphics.circle("line", cx, cy, rad * (1 + 0.8 * out), 40)
            end
        end
        Style.color(Style.bg)
        love.graphics.circle("fill", cx, cy, rad)
        Style.color(arrived, lit and 0.34 or 0.10)
        love.graphics.circle("fill", cx, cy, rad)
        -- Light that will do runs on through the opening and ends in the middle
        local inside = (lit or state == "faint") and intensity(beam) or 0
        if inside > 0 then
            local dx, dy = Style.dir(hole.entryDir)
            local flow = not shapes and Style.flowAt((calm and 0.5 or time * FLOW_SPEED), hole.x, hole.y) or nil
            love.graphics.push()
            love.graphics.translate(cx, cy)
            Style.beamThrough(dx, dy, -0.38, 0.22, cs, inside * math.exp(0.15), Style.light(beam.r, beam.g, beam.b), 0, nil, flow)
            love.graphics.pop()
        end

        -- The ring is open where light must come in. One that wants flashes is cut into as
        -- many pieces, and each flash fills one. One that needs bright light is thick, and
        -- fills up as far as the light is bright enough.
        local start, span = GATE[hole.entryDir] + 0.46, math.pi * 2 - 0.92
        local thin, full = math.max(1.2, cs * 0.052), cs * 0.13
        local parts, done, times = hole.flashes or hole.order and #hole.order or 1, lit and 1 or 0, nil
        if parts > 1 then
            done, times = view.goals and view.goals:count(hole) or 0, view.goals and view.goals.times[hole]
        elseif state == "faint" then done = intensity(beam) / Goals.need(hole) end
        local gap = parts > 1 and 0.20 or 0
        local each = (span - gap * (parts - 1)) / parts
        for i = 0, parts - 1 do
            local a, c = start + i * (each + gap), c
            if hole.order then c = Style.light(hole.order[i + 1].r, hole.order[i + 1].g, hole.order[i + 1].b) end
            if hole.min then
                Style.color(c, 0.32)
                arc(cx, cy, rad, a, a + each, full)
            end
            Style.color(c, 0.9)
            arc(cx, cy, hole.min and rad + full / 2 or rad, a, a + each, thin)
            local fill = math.min(1, math.max(0, done - i))
            if fill > 0 then
                -- A flash that has to be followed by others soon fades as its time runs out
                local age = times and times[i + 1] and view.goals.clock - times[i + 1]
                local running = hole.within and age and done < parts
                Style.color(c, running and math.max(0.25, 1 - 0.75 * age / hole.within) or 1)
                arc(cx, cy, rad, a, a + each * fill, full)
                if age and age < 0.20 and not calm then
                    Style.color(c, 0.8 * (1 - age / 0.20))
                    arc(cx, cy, rad + full * (0.5 + age * 4), a, a + each, full * 0.5)
                end
            end
        end
        -- A flash that isn't bright enough to count shows how far it gets
        if hole.flashes and hole.min and state == "faint" then
            Style.color(c, 0.9)
            arc(cx, cy, rad * 0.70, start, start + span * math.min(1, intensity(beam) / hole.min), math.max(1.5, cs * 0.045))
        end
        if view.look and view.look.ring == hole then
            Style.color(Style.white, 0.85)
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("line", cx, cy, rad + full * 0.5 + 4, 40)
        end

        if shapes then
            -- Recipe: one shape per colour of light this target needs
            local need = {}
            for _ = 1, t.r do need[#need + 1] = "R" end        -- two for orange, which is mostly red
            for _ = 1, t.g do need[#need + 1] = "G" end
            for _ = 1, t.b do need[#need + 1] = "B" end
            local dotR = cs * (#need > 1 and 0.112 or 0.165)
            -- How many of the shapes are there, going by the color that is furthest ahead: with
            -- too little of one, its shape stays empty, even though there is some
            local scale = 0
            for _, ch in ipairs({ "r", "g", "b" }) do
                if beam and t[ch] > 0 then scale = math.max(scale, beam[ch] / t[ch]) end
            end
            local seen = { R = 0, G = 0, B = 0 }
            for i, ch in ipairs(need) do
                local ox = (i - (#need + 1) / 2) * cs * 0.27
                seen[ch] = seen[ch] + 1
                local got = scale > 0.02 and beam[ch:lower()] / scale > seen[ch] - 0.45
                if got then
                    Style.color(Style[ch])
                    Style.symbol(ch, cx + ox, cy, dotR, "fill")
                else
                    Style.color(Style[ch])
                    love.graphics.setLineWidth(math.max(1, cs * 0.05))
                    Style.symbol(ch, cx + ox, cy, dotR, "line")
                end
            end
        elseif lit then
            -- Filled with light, like the inside of a Light
            Style.glowSpot(cx, cy, rad * 0.95, arrived, 1)
            Style.glowSpot(cx, cy, rad * 0.50, Style.hot(arrived), 0.8)
        end

        -- Light that arrives but can't score stops at a small cross
        if state == "wrong_side" or state == "wrong_color" then
            local fx, fy = Style.dir(from)
            local k, x, y = math.max(3, cs * 0.10), cx - fx * (rad + cs * 0.10), cy - fy * (rad + cs * 0.10)
            Style.color(Style.bg)
            love.graphics.circle("fill", x, y, k * 1.75)
            Style.color(Style.warn)
            love.graphics.setLineWidth(math.max(1.5, cs * 0.05))
            love.graphics.line(x - k * 0.8, y - k * 0.8, x + k * 0.8, y + k * 0.8)
            love.graphics.line(x - k * 0.8, y + k * 0.8, x + k * 0.8, y - k * 0.8)
        end

        -- Arrow on the side the light must come in from, pointing inwards. It goes as light
        -- starts to flow in, because then the light itself shows the way.
        local dx, dy = Style.dir(hole.entryDir)
        local tip = rad - cs * 0.02 + math.max(0, math.sin(time * 3.2)) * cs * 0.05
        local arrow = 1 - math.min(1, inside / Goals.FAINT)
        if state ~= "wrong_color" and arrow > 0 then
            Style.color(c, arrow)
            Style.arrow(cx - dx * tip, cy - dy * tip, dx, dy, cs * 0.19, cs * 0.16)
        end
    end
end

-- ── Levels ───────────────────────────────────────────────────────────────────

-- Pieces that belong to the level stand on a slab: they are part of the board and stay put
function Renderer.drawFixed(view)
    local fixed = view.level and view.level.fixed
    if not fixed then return end
    local cam, cs = view.cam, view.cam.cs
    for _, p in pairs(fixed) do
        local x, y = cam.x + (p.x - 1) * cs, cam.y + (p.y - 1) * cs
        local inset = cs * 0.035
        Style.color(Style.slab)
        local size, r = cs - inset * 2, cs * 0.16
        love.graphics.rectangle("fill", x + inset, y + inset, size, size, r, r)
        Style.color(Style.silver, 0.20)
        love.graphics.setLineWidth(1)
        love.graphics.rectangle("line", x + inset, y + inset, size, size, r, r)
        Style.color(Style.white, 0.16)
        love.graphics.line(x + inset + r, y + inset, x + inset + size - r, y + inset)
    end
end

-- Dashes around a cell. Four solid corners mean "selected", so a hint looks different.
local function dashes(cx, cy, half, width)
    love.graphics.setLineWidth(width)
    local n, r = 3, half * 0.86
    for i = 0, n - 1 do
        local a = -r + 2 * r * (i + 0.18) / n
        local b = -r + 2 * r * (i + 0.82) / n
        love.graphics.line(cx + a, cy - half, cx + b, cy - half)
        love.graphics.line(cx + a, cy + half, cx + b, cy + half)
        love.graphics.line(cx - half, cy + a, cx - half, cy + b)
        love.graphics.line(cx + half, cy + a, cx + half, cy + b)
    end
end

-- Pieces of the solution that a hint has shown. On an empty cell the piece itself appears,
-- see-through. If something is there already, the tip below the board has the picture.
function Renderer.drawHints(view)
    local hints = view.level and view.level.shown
    if not hints or view.won then return end
    local cam, cs = view.cam, view.cam.cs
    local calm = view.prefs and view.prefs.calm
    local k = calm and 0.5 or 0.5 + 0.5 * math.sin((view.time or 0) * 3.5)
    for _, p in ipairs(hints) do
        if not p.done then
            local cx, cy = center(cam, p.x, p.y)
            Style.color(Style.white, 0.05 + 0.05 * k)
            love.graphics.rectangle("fill", cx - cs / 2, cy - cs / 2, cs, cs, cs * 0.12, cs * 0.12)
            Style.color(Style.white, 0.60 + 0.35 * k)
            dashes(cx, cy, cs * 0.5, math.max(1.5, cs * 0.04))
            if not view.grid:get(p.x, p.y) then
                Pieces.draw(p.type, p.config, cx, cy, cs, { alpha = 0.40 + 0.25 * k })
            end
        end
    end
end

-- ── Pieces ───────────────────────────────────────────────────────────────────

local pieceOpts = {}      -- reused for every piece drawn
local pieceLight = { into = {}, out = {}, hit = {}, flow = 0, time = 0, effects = 1 }
local pieceFlow = 0

-- The light in one piece, taken straight from the solver's beams. Returns a shared table.
local function lightIn(p, view)
    for _, f in ipairs(FACES) do
        local b = view.beams[p.out[f]]
        pieceLight.into[f] = arriving(p, f, view)
        pieceLight.out[f] = intensity(b) > 0.012 and b or nil
        pieceLight.hit[f] = hitAt[p.out[f]] and view.time - hitAt[p.out[f]]
    end
    -- With shapes on, beams are even, inside pieces too
    pieceLight.flow = not Pieces.shapes and Style.flowAt(pieceFlow, p.x, p.y) or nil
    return pieceLight
end

-- The cells around a block, in the order of the bits in Pieces' joins
local AROUND = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 }, { 1, -1 }, { 1, 1 }, { -1, 1 }, { -1, -1 } }
local blockHeat = { n = 0 }

local function isSteel(cell) return cell.type == "WALL" and cell.config.look ~= "glass" end

-- Is there a steel block at this cell that is sitting still, not lifted or bouncing?
local function restingBlock(key, view)
    local cell = view.grid.cells[key]
    if not cell or not isSteel(cell) then return false end
    local from = view.drag and view.drag.from
    local p = parseKey(key)
    if from and from.x == p.x and from.y == p.y then return false end
    local a = not (view.prefs and view.prefs.calm) and view.anims and view.anims[key]
    return not a or (math.abs(a.dx or 0) < 0.02 and math.abs(a.dy or 0) < 0.02 and math.abs((a.scale or 1) - 1) < 0.03)
end

local function heatFrom(p, x, y, view)
    for _, f in ipairs(FACES) do
        local beam = arriving(p, f, view)
        if beam then
            local dx, dy = Style.dir(f)
            blockHeat.n = blockHeat.n + 1
            local h = blockHeat[blockHeat.n]
            if not h then
                h = {}
                blockHeat[blockHeat.n] = h
            end
            h.x, h.y, h.beam = x + dx * 0.375, y + dy * 0.375, beam
        end
    end
end

-- Which blocks this one is joined to, and the light landing on any of them
local function joinsOf(key, p, view)
    local joins = 0
    blockHeat.n = 0
    if view.beams then heatFrom(p, 0, 0, view) end
    if not restingBlock(key, view) then return 0, blockHeat end
    if not p.around then
        p.around = {}
        for i, d in ipairs(AROUND) do p.around[i] = (p.x + d[1]) .. "," .. (p.y + d[2]) end
    end
    for i, d in ipairs(AROUND) do
        if restingBlock(p.around[i], view) then
            joins = joins + 2 ^ (i - 1)
            if view.beams then heatFrom(parseKey(p.around[i]), d[1], d[2], view) end
        end
    end
    return joins, blockHeat
end

-- part: for a steel block, "body" or "light"; nil for everything else
local function drawPiece(key, cell, view, pulse, part)
    local cam, cs = view.cam, view.cam.cs
    local calm = view.prefs and view.prefs.calm
    local time = view.time or 0
    local from = view.drag and view.drag.from
    local p = parseKey(key)
    local cx, cy = center(cam, p.x, p.y)
    local a = not calm and view.anims and view.anims[key] or nil
    if a then cx, cy = cx + (a.dx or 0) * cs, cy + (a.dy or 0) * cs end
    local scale = a and a.scale or 1
    local lifted = from and from.x == p.x and from.y == p.y
    local held = view.pressedCell and view.pressedCell.x == p.x and view.pressedCell.y == p.y
    if held and not lifted then scale = scale * 0.92 end

    local o = pieceOpts
    o.scale, o.alpha, o.glass = scale, lifted and 0.25 or 1, cell.glass
    o.angle, o.light = a and a.angle, nil
    if view.turn and view.turn.x == p.x and view.turn.y == p.y then o.angle = view.turn.angle end
    o.part, o.joins, o.heat = part, nil, nil
    if part then o.joins, o.heat = joinsOf(key, p, view) end
    if view.beams and not lifted then
        o.light = lightIn(p, view)
    end
    local selected = view.selected and view.selected.x == p.x and view.selected.y == p.y and not view.drag
    Pieces.draw(cell.type, cell.config, cx, cy, cs, o)

    if selected and part ~= "body" then
        W.marks(W.corners(cx, cy, cs * Layout.FRAME * scale, cs * 0.15), W.strokeWidth(cs))
    end
end

function Renderer.drawPieces(view)
    local calm = view.prefs and view.prefs.calm
    local time = view.time or 0
    local pulse = calm and 1 or 0.5 + 0.5 * math.sin(time * 5)
    pieceFlow = calm and 0.5 or time * FLOW_SPEED
    pieceLight.time = calm and 0.4 or time
    pieceLight.calm, pieceLight.effects = calm, view.prefs and view.prefs.effects or 1
    -- The steel of every block goes first, so the glow of light landing on a wall isn't
    -- cut off where the next block starts
    for key, cell in pairs(view.grid.cells) do
        if isSteel(cell) then drawPiece(key, cell, view, pulse, "body") end
    end
    for key, cell in pairs(view.grid.cells) do
        drawPiece(key, cell, view, pulse, isSteel(cell) and "light" or nil)
    end
end

-- Tapped, though it belongs to the level: a little lock shows that it stays as it is
local LOCK_TIME = 0.9
function Renderer.drawLock(view)
    local m = view.lockMark
    local t = m and (view.time or 0) - m.t
    if not m or t >= LOCK_TIME then return end
    local cam, cs = view.cam, view.cam.cs
    local a = math.min(1, (LOCK_TIME - t) / 0.25)
    local x, y, inset, r = cam.x + (m.x - 1) * cs, cam.y + (m.y - 1) * cs, cs * 0.035, cs * 0.16
    Style.color(Style.silver, 0.9 * a)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", x + inset, y + inset, cs - inset * 2, cs - inset * 2, r, r)
    local p = view.layout.play
    local bx = math.max(p.x + 14, math.min(p.x + p.w - 14, x + cs - 3))
    local by = math.max(p.y + 14, math.min(p.y + p.h - 14, y + 3))
    Style.color(Style.bg, a)
    love.graphics.circle("fill", bx, by, 12.5, 32)
    Style.color(Style.glyph, a)
    Style.icon("lock", bx, by, 18)
end

-- Outlines around cells: what a lesson from coach.lua or a note is about
local function outline(view, key, strength, grow)
    local p = parseKey(key)
    local cam, cs = view.cam, view.cam.cs
    local cx, cy = center(cam, p.x, p.y)
    local half = cs * (0.52 + 0.04 * grow)
    Style.color(Style.white, strength)
    love.graphics.setLineWidth(math.max(2, cs * 0.045))
    love.graphics.rectangle("line", cx - half, cy - half, half * 2, half * 2, cs * 0.24, cs * 0.24)
end

function Renderer.drawLesson(view)
    local k = view.pulse or 1
    if view.lesson and view.lesson.cells then
        for key in pairs(view.lesson.cells) do outline(view, key, 0.20 + 0.80 * k, k) end
    end
    local n = view.note
    if n and n.cells and (view.time or 0) - n.t < 4 then
        for key in pairs(n.cells) do outline(view, key, 0.85, 1) end
    end
end

-- A square takes hold of the piece that comes to it: its corners start a little too far out
-- and close in. How far out they are now, in points
local HOLD_TIME, HOLD_FROM, HOLD_MOST = 0.12, 0.06, 3
local function holdOff(view)
    local d = view.drag
    local t = d.valid and d.at and (view.time or 0) - d.at
    if not t or t >= HOLD_TIME then return 0 end
    return math.min(HOLD_MOST, HOLD_FROM * view.cam.cs) * (1 - t / HOLD_TIME) ^ 3 * effects(view)
end

function Renderer.drawDrag(view)
    local d = view.drag
    if not d then return end
    local cam, cs = view.cam, view.cam.cs
    if d.cell and not d.overTrash then
        local cx, cy = center(cam, d.cell.x, d.cell.y)
        local c = d.valid and Style.white or Style.danger
        Style.color(c, 0.14)
        love.graphics.rectangle("fill", cx - cs / 2, cy - cs / 2, cs, cs, cs * 0.24, cs * 0.24)
        Style.color(c, 0.9)
        corners(cx, cy, cs * 0.5 + holdOff(view), cs * 0.19, math.max(1.5, cs * 0.05))
        if d.valid then Pieces.draw(d.type, d.config, cx, cy, cs, { alpha = 0.45, glass = d.glass }) end
    end
end

local OVER_DOCK, OVER_DOCK_ALPHA = 0.8, 0.55       -- its size and strength over the dock
local function heldSize(view) return math.max(view.cam.cs * 1.12, 46) end

-- A piece that was let go over the dock is off the board at once; what the hand held shrinks away
local GONE_TIME = 0.12
local function drawGone(view)
    local g = view.gone
    local t = g and ((view.time or 0) - g.t) / GONE_TIME
    if not t or t >= 1 or effects(view) <= 0 then return end
    Pieces.draw(g.type, g.config, g.x, g.y, heldSize(view), {
        alpha = OVER_DOCK_ALPHA * effects(view), scale = OVER_DOCK * (1 - t * t), glass = g.glass,
    })
end

-- The piece in hand is drawn last, over everything, and never smaller than a
-- readable size however far out the board is zoomed.
function Renderer.drawHeld(view)
    local d = view.drag
    if not d then return drawGone(view) end
    local size = heldSize(view)
    Style.glowSpot(d.x, d.y, size * 0.95, Style.white, 0.16)
    Pieces.draw(d.type, d.config, d.x, d.y, size, {
        alpha = d.overTrash and OVER_DOCK_ALPHA or 1, scale = d.overTrash and OVER_DOCK or 1, glass = d.glass,
    })
end

-- ── Entry points ─────────────────────────────────────────────────────────────

-- A board in miniature, on a card
function UI.drawSmallBoard(demo, r)
    local cs = math.min(r.w / demo.grid.gridW, r.h / demo.grid.gridH)
    demo.beams, demo.anims = demo.machine.beams, demo.anims or {}
    demo.cam = demo.cam or {}
    demo.cam.cs = cs
    demo.cam.x, demo.cam.y = r.x + (r.w - cs * demo.grid.gridW) / 2, r.y + (r.h - cs * demo.grid.gridH) / 2
    local x, y, w, h = demo.cam.x, demo.cam.y, cs * demo.grid.gridW, cs * demo.grid.gridH
    if love.graphics.transformPoint then x, y = love.graphics.transformPoint(x, y) end
    love.graphics.setScissor(x, y, w, h)
    Renderer.drawBoard(demo)
    Renderer.drawBeams(demo)
    Renderer.drawHoles(demo)
    Renderer.drawPieces(demo)
    love.graphics.setScissor()
end

-- The game has just been opened, on a board
function Renderer.enter() Home.reset() end

-- Something else happens now, so the sparks of what was before are over
function Renderer.endEffects(view)
    if effects(view) > 0 then Particles.clear() end
end

function Renderer.update(view, dt)
    if view.grid ~= lastGrid then
        lastGrid = view.grid
        litHoles, hitAt = {}, {}
        Particles.clear()
        UI.reset()
    end
    UI.update(view, dt)
    Grip.update(view, dt)
    Home.update(view, dt)
    if view.screen or view.layout.turned then return end
    Particles.update(dt)
    -- Still tracked with reduced motion, so turning it off doesn't replay everything
    local sparks, k = not (view.prefs and view.prefs.calm), effects(view)

    for _, hole in ipairs(view.grid:getHoles()) do
        local lit = Goals.state(hole, view.beams) == "lit"
        local beam = lit and Goals.beamAt(hole, view.beams) or hole.target
        local c = Style.light(beam.r or 0, beam.g or 0, beam.b or 0)
        if lit and not litHoles[hole] then litAt[hole] = view.time end
        if lit and k > 0 then
            local since = not hole.flashes and litHoles[hole]     -- flashes show in the ring's parts, that is enough
            if since and view.time - since < AFTER_TIME then Particles.trickle(hole.x - 0.5, hole.y - 0.5, c, AFTER_RATE, dt, k)
            elseif not since and not hole.flashes then Particles.ring(hole.x - 0.5, hole.y - 0.5, c, ACCEPTS, ACCEPT, k) end
        elseif lit and sparks and not litHoles[hole] then
            Particles.burst(hole.x - 0.5, hole.y - 0.5, c, 14, 3)
        elseif lit and sparks then
            Particles.trickle(hole.x - 0.5, hole.y - 0.5, c, 5, dt)
        end
        litHoles[hole] = lit and (litHoles[hole] or view.time)
    end
    -- Light that lands on the outside of a source
    for key in pairs(hitAt) do
        local cell = view.grid.cells[parseKey(key).cell]
        if not cell or cell.type ~= "SOURCE" then hitAt[key] = nil end
    end
    for key, cell in pairs(view.grid.cells) do
        if cell.type == "SOURCE" then
            local p = parseKey(key)
            for _, f in ipairs(FACES) do
                hitAt[p.out[f]] = f ~= cell.config.dir and arriving(p, f, view) and (hitAt[p.out[f]] or view.time) or nil
            end
        end
    end
    -- Solved: every ring lights up once more, all together
    if view.won and view.won ~= celebrated then
        for _, hole in ipairs(view.grid:getHoles()) do
            litAt[hole] = view.time
            local t = hole.target
            if sparks and not view.won.quiet then
                local x, y, c = hole.x - 0.5, hole.y - 0.5, Style.light(t.r, t.g, t.b)
                if k > 0 then Particles.ring(x, y, c, SOLVES, SOLVED, k) else Particles.burst(x, y, c, 26, 4.5) end
            end
        end
    end
    celebrated = view.won

end

-- A mirror that was just turned catches the light: along the new way of the beam a little more
-- of its color opens up and is gone again. The beam itself is there at once and stays as it is.
local FLICK_OPEN, FLICK_GONE = 0.08, 0.24
local function drawFlick(view)
    local f, effects = view.flick, view.prefs and view.prefs.effects or 1
    local t = f and f.t and (view.time or 0) - f.t
    if not t or t >= FLICK_GONE or effects <= 0 then return end
    local cs = view.cam.cs
    local cx, cy = center(view.cam, f.x, f.y)
    local open = 1 - (1 - math.min(1, t / FLICK_OPEN)) ^ 3
    local left = t <= FLICK_OPEN and 1 or (1 - (t - FLICK_OPEN) / (FLICK_GONE - FLICK_OPEN)) ^ 2
    for d, exit in pairs(f.exits) do
        local dx, dy = Style.dir(d)
        local b, far = exit.beam, (0.18 + (exit.reach - 0.18) * open) * cs
        local color, width = Style.light(b.r, b.g, b.b), (0.46 + 0.64 * open) * cs
        local a = 0.75 * effects * left * Style.beamAlpha(intensity(b))
        Style.glowLine(cx, cy, cx + dx * far, cy + dy * far, width, color, a, "out")
        Style.glowLine(cx, cy, cx - dx * 0.25 * cs, cy - dy * 0.25 * cs, width, color, a, "out")     -- no hard edge
    end
end

-- The player has just made a new mix in an Orb, or taken one apart in a Prism: its color wells up
-- around the Orb, or each color where it leaves the Prism. Under the beams, so that everything
-- going in keeps its own color, and laid over the board, not added, so it can't bleach.
local MIX_OPEN, MIX_TIME, MIX_ALPHA = 0.08, 0.24, 0.85
local MIX_FROM, MIX_TO = 0.45, 1.20
local SPLIT_FROM, SPLIT_TO, SPLIT_AT = 0.25, 0.75, 0.34       -- the same at each point of a Prism
local function drawMixes(view)
    local mixes, k = view.mixes, effects(view)
    local t = mixes and (view.time or 0) - mixes.t
    if not t or t >= MIX_TIME or k <= 0 then return end
    local cs, open = view.cam.cs, 1 - (1 - math.min(1, t / MIX_OPEN)) ^ 3
    for key in pairs(mixes) do
        local cell, p = view.grid.cells[key], parseKey(key)
        if cell then
            local cx, cy = center(view.cam, p.x, p.y)
            local prism, done = cell.type == "PRISM", false
            for _, f in ipairs(FACES) do
                local b = view.beams[p.out[f]]
                local I = intensity(b)
                if I > 0.012 and not done then
                    local dx, dy = Style.dir(f)
                    local at = prism and SPLIT_AT * cs or 0
                    local size = prism and SPLIT_FROM + (SPLIT_TO - SPLIT_FROM) * open or MIX_FROM + (MIX_TO - MIX_FROM) * open
                    Style.glowDot(cx + dx * at, cy + dy * at, cs * size, Style.light(b.r, b.g, b.b),
                        MIX_ALPHA * (1 - t / MIX_TIME) ^ 2 * Style.beamAlpha(I) * k)
                    done = not prism            -- an Orb sends out the same light everywhere
                end
            end
        end
    end
end

local function drawPlay(view)
    local L = view.layout
    -- Scissors ignore every transform: the safe area main.lua leaves free, and the board
    -- growing out of its tile
    local px, py, qx, qy = L.play.x, L.play.y, L.play.x + L.play.w, L.play.y + L.play.h
    if love.graphics.transformPoint then
        px, py = love.graphics.transformPoint(px, py)
        qx, qy = love.graphics.transformPoint(qx, qy)
    end
    love.graphics.setScissor(px, py, math.max(0, qx - px), math.max(0, qy - py))

    Style.beginFrame()
    Renderer.drawBoard(view)
    Renderer.drawFixed(view)
    drawFlick(view)
    drawMixes(view)
    Renderer.drawBeams(view)
    local d = view.drag
    if d and d.cell and d.valid and not d.overTrash then
        Renderer.drawGuides(view, d.type, d.config, d.cell.x, d.cell.y)
    elseif not d and view.selected then
        local cell = view.grid:get(view.selected.x, view.selected.y)
        if cell then Renderer.drawGuides(view, cell.type, cell.config, view.selected.x, view.selected.y) end
    end
    Renderer.drawHoles(view)
    Renderer.drawPieces(view)
    if not (view.prefs and view.prefs.calm) then Particles.draw(view.cam) end
    Renderer.drawHints(view)
    Renderer.drawLesson(view)
    Renderer.drawLock(view)
    Grip.draw(view)
    Renderer.drawDrag(view)
    love.graphics.setScissor()

    UI.draw(view)
    Renderer.drawHeld(view)
end

local SHRINK = 0.06       -- the board steps back a little on the way to Home, towards its tile
function Renderer.draw(view)
    local L = view.layout
    Style.textScale = view.prefs and view.prefs.textScale or 1
    Pieces.shapes = view.prefs and view.prefs.shapes or false
    love.graphics.push("all")
    love.graphics.setLineStyle("smooth")
    love.graphics.setBlendMode("alpha")
    Style.color(Style.bg)
    local e = Style.BLEED
    love.graphics.rectangle("fill", -e, -e, L.sw + e * 2, L.sh + e * 2)

    local home, x, y = Home.amount(view)
    if home <= 0 then drawPlay(view)
    elseif home < 1 then
        love.graphics.push()
        if not (view.prefs and view.prefs.calm) then
            local s = 1 - SHRINK * home
            love.graphics.translate(x * (1 - s), y * (1 - s))
            love.graphics.scale(s)
        end
        drawPlay(view)
        love.graphics.pop()
    end
    if home > 0 then Home.draw(view, home) end
    UI.drawOverlay(view)
    love.graphics.pop()
end

return Renderer

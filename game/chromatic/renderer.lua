-- Draws Chromatic Flow from a view table supplied by the scene. The scene owns
-- state and input; nothing here changes the game. Board drawing is in this file,
-- piece glyphs in pieces.lua, and the HUD, dock and panels in ui.lua.

local Style     = require "game.chromatic.style"
local Pieces    = require "game.chromatic.pieces"
local Particles = require "game.chromatic.particles"
local Scoring   = require "game.chromatic.scoring"
local Status    = require "game.chromatic.status"
local UI        = require "game.chromatic.ui"

local Renderer = {}

local FLOW_SPEED    = 1.6    -- cells per second
local FACES         = { "N", "E", "S", "W" }

local lastGrid = nil
local litHoles = {}
local litAt = setmetatable({}, { __mode = "k" })     -- when each target last lit up
local HALO_TIME = 0.35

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
    love.graphics.line(cx - half, cy - half + len, cx - half, cy - half, cx - half + len, cy - half)
    love.graphics.line(cx + half - len, cy - half, cx + half, cy - half, cx + half, cy - half + len)
    love.graphics.line(cx + half, cy + half - len, cx + half, cy + half, cx + half - len, cy + half)
    love.graphics.line(cx - half + len, cy + half, cx - half, cy + half, cx - half, cy + half - len)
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
    -- Glows, then beams, then any shapes: each pass keeps to one kind of drawing,
    -- which LÖVE can send to the GPU in a few batches.
    for pass = 1, shapes and 3 or 2 do
        love.graphics.setBlendMode(pass == 1 and "add" or "alpha")
        if pass == 1 then drawGlowsAround(view) end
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
                    Style.beam(cx, cy, dx, dy, t0, t1, cs, cs * Style.beamWidth(I), c, a,
                        not shapes and Style.flowAt(flow, p.x, p.y) or nil)
                else
                    -- One shape per cell, taking turns between the colours in the
                    -- beam. The count is carried along so a shape keeps its form
                    -- as it crosses from cell to cell.
                    -- They keep clear of pieces and targets, so they can't be taken
                    -- for the arrows there.
                    local u, size = phase - 0.5, math.max(3, math.min(5, cs * 0.11))
                    local clear = (size + 5) / cs
                    local room = 1
                    if cells[p.cell] or grid:getHole(p.x, p.y) then room = 0 end
                    if cells[p.behind] then room = math.min(room, (u + 0.5 - clear) * 8) end
                    if cells[p.ahead] or grid:getHole(p.x + dx, p.y + dy) then room = math.min(room, (0.5 - clear - u) * 8) end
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
                        local turn = (p.x * dx + p.y * dy - math.floor(flow)) % count
                        local ch = turn == 0 and s1 or turn == 1 and s2 or s3
                        local x, y = cx + dx * u * cs, cy + dy * u * cs
                        Style.color(Style.bg, 0.85 * room)
                        Style.symbol(ch, x, y, size + 1.3, "fill", dx, dy)
                        Style.color(Style.white, math.max(0.7, a) * room)
                        Style.symbol(ch, x, y, size, "fill", dx, dy)
                    end
                end
            end
        end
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
        local beam = view.delivered and view.delivered[hole]
        local info = Scoring.matchInfo(beam, hole)
        local lit = info.rate > 0
        -- What the light does here is in its own colour, which can be a little off the ring's
        local arrived = lit and Style.light(beam.r or 0, beam.g or 0, beam.b or 0) or c
        local state, from = Status.target(hole, view.beams)
        local rad = cs * 0.38
        local time = calm and 0 or view.time or 0

        if lit then
            Style.glowSpot(cx, cy, cs * (0.95 + 0.06 * math.sin(time * 4)), arrived, 0.25 + 0.14 * info.strength)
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
        -- The ring is open where light must come in; scoring fills the rest of it
        local start, span = GATE[hole.entryDir] + 0.46, math.pi * 2 - 0.92
        Style.color(c, 0.9)
        love.graphics.setLineWidth(math.max(1.2, cs * 0.052))
        love.graphics.arc("line", "open", cx, cy, rad, start, start + span, 36)

        -- The ring fills with how fast this target is scoring; full is the maximum
        if lit then
            Style.color(c)
            love.graphics.setLineWidth(cs * 0.13)
            love.graphics.arc("line", "open", cx, cy, rad, start, start + span * math.min(1, info.rate / 3), 36)
        end

        if shapes then
            -- Recipe: one shape per colour of light this target needs
            local need = {}
            if t.r > 0 then need[#need + 1] = "R" end
            if t.g > 0 then need[#need + 1] = "G" end
            if t.b > 0 then need[#need + 1] = "B" end
            local dotR = cs * (#need > 1 and 0.112 or 0.165)
            for i, ch in ipairs(need) do
                local ox = (i - (#need + 1) / 2) * cs * 0.27
                local got = beam and beam[ch:lower()] > 0.02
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

        -- Arrow on the side the light must come in from, pointing inwards
        local dx, dy = Style.dir(hole.entryDir)
        local bob = lit and 0 or math.max(0, math.sin(time * 3.2)) * cs * 0.05
        local tip = rad - cs * 0.02 + bob
        if state ~= "wrong_color" then
            Style.color(c, lit and 0.55 or 1)
            Style.arrow(cx - dx * tip, cy - dy * tip, dx, dy, cs * 0.19, cs * 0.16)
        end
    end
end

-- ── Pieces ───────────────────────────────────────────────────────────────────

local pieceOpts = {}      -- reused for every piece drawn
local pieceLight = { into = {}, out = {}, flow = 0, time = 0 }
local pieceFlow = 0

-- The light in one piece, taken straight from the solver's beams. Returns a shared table.
local function lightIn(p, view)
    for _, f in ipairs(FACES) do
        local b = view.beams[p.out[f]]
        pieceLight.into[f] = arriving(p, f, view)
        pieceLight.out[f] = intensity(b) > 0.012 and b or nil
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
    o.part, o.joins, o.heat = part, nil, nil
    if part then o.joins, o.heat = joinsOf(key, p, view) end
    if view.beams and not lifted then
        o.light = lightIn(p, view)
    end
    local selected = view.selected and view.selected.x == p.x and view.selected.y == p.y and not view.drag
    Pieces.draw(cell.type, cell.config, cx, cy, cs, o)

    if selected and part ~= "body" then
        Style.color(Style.white, 0.95)
        corners(cx, cy, cs * (0.51 + 0.015 * pulse) * scale, cs * 0.19, math.max(1.8, cs * 0.052))
    end
end

function Renderer.drawPieces(view)
    Style.beginFrame()
    local calm = view.prefs and view.prefs.calm
    local time = view.time or 0
    local pulse = calm and 1 or 0.5 + 0.5 * math.sin(time * 5)
    pieceFlow = calm and 0.5 or time * FLOW_SPEED
    pieceLight.time = calm and 0.4 or time
    pieceLight.calm = calm
    -- The steel of every block goes first, so the glow of light landing on a wall isn't
    -- cut off where the next block starts
    for key, cell in pairs(view.grid.cells) do
        if isSteel(cell) then drawPiece(key, cell, view, pulse, "body") end
    end
    for key, cell in pairs(view.grid.cells) do
        drawPiece(key, cell, view, pulse, isSteel(cell) and "light" or nil)
    end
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
        corners(cx, cy, cs * 0.5, cs * 0.19, math.max(1.5, cs * 0.05))
        if d.valid then Pieces.draw(d.type, d.config, cx, cy, cs, { alpha = 0.45, glass = d.glass }) end
    end
end

-- The piece in hand is drawn last, over everything, and never smaller than a
-- readable size however far out the board is zoomed.
function Renderer.drawHeld(view)
    local d = view.drag
    if not d then return end
    local size = math.max(view.cam.cs * 1.12, 46)
    Style.glowSpot(d.x, d.y, size * 0.95, Style.white, 0.16)
    Pieces.draw(d.type, d.config, d.x, d.y, size, {
        alpha = d.overTrash and 0.55 or 1, scale = d.overTrash and 0.8 or 1, glass = d.glass,
    })
end

-- ── Entry points ─────────────────────────────────────────────────────────────

function Renderer.update(view, dt)
    if view.grid ~= lastGrid then
        lastGrid = view.grid
        litHoles = {}
        Particles.clear()
        UI.reset()
    end
    UI.update(view, dt)
    if view.paused or view.layout.turned then return end
    Particles.update(dt)
    -- Still tracked with reduced motion, so turning it off doesn't replay everything
    local sparks = not (view.prefs and view.prefs.calm)

    for _, hole in ipairs(view.grid:getHoles()) do
        local lit = Scoring.scoreRate(view.delivered and view.delivered[hole], hole) > 0
        local beam = lit and view.delivered[hole] or hole.target
        local c = Style.light(beam.r or 0, beam.g or 0, beam.b or 0)
        if lit and not litHoles[hole] then litAt[hole] = view.time end
        if lit and sparks and not litHoles[hole] then
            Particles.burst(hole.x - 0.5, hole.y - 0.5, c, 14, 3)
        elseif lit and sparks then
            Particles.trickle(hole.x - 0.5, hole.y - 0.5, c, 5, dt)
        end
        litHoles[hole] = lit
    end

end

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

    -- Scissors ignore the safe-area translate that main.lua applies
    local px, py = L.play.x, L.play.y
    if love.graphics.transformPoint then px, py = love.graphics.transformPoint(px, py) end
    love.graphics.setScissor(px, py, L.play.w, L.play.h)

    Renderer.drawBoard(view)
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
    Renderer.drawDrag(view)
    love.graphics.setScissor()

    UI.draw(view)
    Renderer.drawHeld(view)
    UI.drawOverlay(view)
    love.graphics.pop()
end

return Renderer

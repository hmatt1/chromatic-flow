-- How each Chromatic Flow piece is drawn and described. The board, the tray, the
-- dragged piece and the inspector all use this, so a piece looks the same everywhere.
--
-- Pieces are solid chunks of glass, and their outline says how they work: light goes in
-- at a flat side and comes out at an arrow. Nothing happens at a round side.
--
-- On the board, pieces carry the light that is really in them (opts.light): unlit
-- parts are grey, and lit ones take the colour of their beam. In the tray and the
-- inspector there is no light, so the whole piece is drawn in white.

local Style   = require "game.chromatic.style"
local Objects = require "game.chromatic.objects"
local Glass   = require "game.chromatic.glass"

local Pieces = {}

-- Follows the "Shapes on light" setting: lights and prisms then show their colours'
-- shapes too
Pieces.shapes = false

Pieces.INFO = {
    SOURCE   = { label = "Light",  name = "Light",    text = "Shines one color, one way" },
    MIRROR   = { label = "Mirror", name = "Mirror",   text = "Bounces light, on both sides" },
    SPLITTER = { label = "Split",  name = "Splitter", text = "Shares light between its arrows" },
    PRISM    = { label = "Prism",  name = "Prism",    text = "Separates red, green and blue" },
    COMBINER = { label = "Mix",    name = "Mixer",    text = "Blends up to three beams into one" },
    BOOSTER  = { label = "Boost",  name = "Booster",  text = "Light into + adds brightness" },
    WALL     = { label = "Block",  name = "Block",    text = "Stops light" },
}

local FACES = { "N", "E", "S", "W" }
local PRISM_OUT = { { "R", "outputR" }, { "G", "outputG" }, { "B", "outputB" } }
local NONE = {}

-- Where light enters and leaves: { inputs = {face,...}, outputs = {face,...} }
function Pieces.ports(objType, config)
    config = config or {}
    if objType == "SOURCE" then
        return {}, { config.dir or "E" }
    elseif objType == "MIRROR" then
        return FACES, FACES
    elseif objType == "SPLITTER" then
        return { Objects.splitterInput(config) }, config.outputs or {}
    elseif objType == "PRISM" then
        return { config.inputFace }, { config.outputR, config.outputG, config.outputB }
    elseif objType == "COMBINER" then
        return config.inputFaces or {}, { config.outputFace }
    elseif objType == "BOOSTER" then
        return { config.passFace, config.feedFace }, { config.exitFace }
    end
    return {}, {}
end

local function intensity(b) return b.r + b.g + b.b end
local function hue(b) return Style.light(b.r, b.g, b.b) end

local function disc(s)
    Style.color(Style.glass)
    love.graphics.circle("fill", 0, 0, s * 0.45, 32)
end

-- Colour for a part that carries `beam`; without one, asleep on the board and
-- white in the tray
local function ink(light, beam, a)
    if beam then Style.color(hue(beam), a) else Style.color(light and Style.asleep or Style.glyph, a) end
end

-- The beam as seen inside a piece, from t0 to t1 along (dx, dy) with 0 at the
-- centre. Matches the beam outside, swells included, so it reads as one.
local function run(dx, dy, t0, t1, s, beam, flow)
    local I = intensity(beam)
    Style.beam(0, 0, dx, dy, t0, t1, s, s * Style.beamWidth(I), hue(beam), Style.beamAlpha(I), flow)
end

-- Light coming in at a face, as far as `reach` from the centre
local function beamIn(face, s, reach, light)
    local beam = light and light.into[face]
    if beam then
        local dx, dy = Style.dir(face)
        run(-dx, -dy, -0.45, -reach, s, beam, light.flow)
    end
    return beam
end

local function beamOut(face, s, from, light)
    local beam = light and light.out[face]
    if beam then
        local dx, dy = Style.dir(face)
        run(dx, dy, from, 0.36, s, beam, light.flow)
    end
    return beam
end

-- Light leaves here. The dark edge keeps the arrow readable on a beam of its own
-- colour, and one side is in shade so it looks cut from the same glass.
local LEN, HALF = 0.185, 0.160
local function dart(face, s, light, c, a, k)
    local dx, dy = Style.dir(face)
    local tip, len, half = 0.485 * s, LEN * (k or 1) * s, HALF * (k or 1) * s
    Style.color(Style.bg, 0.55)
    Style.arrow(dx * (tip + s * 0.012), dy * (tip + s * 0.012), dx, dy, len + s * 0.042, half + s * 0.034)
    if c then Style.color(c, a) else ink(light, light and light.out[face]) end
    Style.arrow(dx * tip, dy * tip, dx, dy, len, half)
    -- The half facing away from the room's light
    local side = (dx - dy > 0) and 1 or -1
    local px, py = -dy * side * half, dx * side * half
    local bx, by = dx * (tip - len), dy * (tip - len)
    Style.color(Style.black, 0.20)
    love.graphics.polygon("fill", dx * tip, dy * tip, bx, by, bx + px, by + py)
end

-- A line inside the glass, where there is no beam to show the way
local function etch(face, s, t0, t1, light, a)
    local dx, dy = Style.dir(face)
    ink(light, nil, a)
    love.graphics.setLineWidth(s * 0.085)
    love.graphics.line(dx * s * t0, dy * s * t0, dx * s * t1, dy * s * t1)
end

-- ── Glass bodies ─────────────────────────────────────────────────────────────

-- Where a ray from a shape's centre leaves it, given how far off each of its edges is
-- in that direction. Going a little short near a corner rounds it off.
local function nearest(sum) return sum ^ (-1 / 14) end
local function edge(distance) return distance ^ -14 end

-- A round pebble, cut flat on every side that takes light. One shape per combination
-- of flat sides, made when it is first needed.
local ROUND, CUT, CUT_HALF = 0.375, 0.285, 0.215
local BIT = { N = 1, E = 2, S = 4, W = 8 }
local pebbles = {}
local function pebble(flat)
    local mask = 0
    for _, f in ipairs(flat) do mask = mask + BIT[f] end
    if pebbles[mask] then return pebbles[mask] end
    local pts = {}
    for i = 0, 95 do
        local a = i * math.pi / 48
        local x, y = math.cos(a), math.sin(a)
        local sum = edge(ROUND)
        for _, f in ipairs(flat) do
            local dx, dy = Style.dir(f)
            local c = x * dx + y * dy
            if c > 0.01 then sum = sum + edge(CUT / c) end
        end
        local r = nearest(sum)
        pts[#pts + 1] = x * r
        pts[#pts + 1] = y * r
    end
    pebbles[mask] = Glass.new(pts, 0, 0)
    return pebbles[mask]
end

-- Half a disc with its flat side towards `face`
local DOME, DOME_X = 0.43, 0.18         -- radius, and how far back the flat side sits
local DOME_HALF = 0.355                 -- half the length of the facet on it
local domes = {}
local function dome(face)
    if domes[face] then return domes[face] end
    local ix, iy = Style.dir(face)
    local pts, off = {}, DOME * 0.40    -- the centre to draw around, ahead of the flat side
    for i = 0, 95 do
        local a = i * math.pi / 48
        local x, y = math.cos(a), math.sin(a)           -- x runs the way the light goes
        local sum = edge(-x * off + math.sqrt(DOME * DOME - off * off * y * y))
        if x < -0.01 then sum = sum + edge(off / -x) end
        local r = nearest(sum)
        local along, across = off - DOME_X + x * r, y * r
        pts[#pts + 1] = -ix * along + iy * across
        pts[#pts + 1] = -iy * along - ix * across
    end
    domes[face] = Glass.new(pts, -ix * (off - DOME_X), -iy * (off - DOME_X))
    return domes[face]
end

local function body(shape, s, light, beam)
    if beam then
        Glass.drawBody(shape, s, hue(beam), 0.45 + 0.40 * math.min(1, intensity(beam)))
    else
        Glass.drawBody(shape, s, light and Style.crystal_off or Style.crystal)
    end
end

local function shine(shape, s, light, beam)
    Glass.drawShine(shape, s, beam and hue(beam), (light and not beam) and 0.55 or 0.95)
end

-- The flat side where light goes in: a polished facet along the edge. Once light comes
-- in, the facet soaks it up and the beam runs on through.
-- need: 0..1 while the piece is waiting for light on this side.
local function facet(face, s, at, half, light, need)
    local dx, dy = Style.dir(face)
    local px, py = -dy, dx
    local beam = light and light.into[face]
    if beam then Style.tint(hue(beam), 0.25, 0.55)
    elseif need and need > 0 then Style.color(Style.warn, 0.6 + 0.4 * need)
    else ink(light) end
    local o, i, h, g = at * s, (at - 0.07) * s, half * s, (half - 0.062) * s
    love.graphics.polygon("fill", dx * o - px * h, dy * o - py * h, dx * o + px * h, dy * o + py * h,
        dx * i + px * g, dy * i + py * g, dx * i - px * g, dy * i - py * g)
    if beam then Style.glowSpot(dx * i, dy * i, s * 0.24, hue(beam), 0.8) end
end

-- Light landing on something that doesn't let it through
local function splash(face, s, beam)
    local dx, dy = Style.dir(face)
    Style.glowSpot(dx * s * 0.34, dy * s * 0.34, s * 0.42, hue(beam), 0.55 + 0.35 * math.min(1, intensity(beam)))
end

local DRAW = {}
local ONE, TWO = {}, {}
local ANGLE = { E = 0, S = math.pi / 2, W = math.pi, N = -math.pi / 2 }

-- The outline around two circles on the line of travel: r1 at x1 behind, r2 at x2 ahead
local function hull(face, x1, r1, x2, r2)
    local dx, dy = Style.dir(face)
    local pts = {}
    local function add(x, y)
        pts[#pts + 1] = dx * x - dy * y
        pts[#pts + 1] = dy * x + dx * y
    end
    local turn = math.acos((r1 - r2) / (x2 - x1))       -- where the straight sides touch
    for i = 0, 48 do
        local a = turn + (2 * math.pi - 2 * turn) * i / 48
        add(x1 + math.cos(a) * r1, math.sin(a) * r1)
    end
    local ax, ay, bx, by = x1 + math.cos(turn) * r1, -math.sin(turn) * r1, x2 + math.cos(turn) * r2, -math.sin(turn) * r2
    for i = 1, 11 do add(ax + (bx - ax) * i / 12, ay + (by - ay) * i / 12) end
    for i = 0, 16 do
        local a = -turn + 2 * turn * i / 16
        add(x2 + math.cos(a) * r2, math.sin(a) * r2)
    end
    for i = 11, 1, -1 do add(ax + (bx - ax) * i / 12, -ay - (by - ay) * i / 12) end
    return Glass.new(pts, dx * x1, dy * x1)
end

-- A drop of coloured glass, glowing inside, that narrows to the one place its light
-- leaves. With shapes on, a triangle faces the same way, so nothing on it points
-- anywhere else.
local emitters = {}
function DRAW.SOURCE(config, s, o)
    local ch, face = config.color or "R", config.dir or "E"
    local dx, dy = Style.dir(face)
    local c = Style[ch]
    emitters[face] = emitters[face] or hull(face, -0.13, 0.30, 0.30, 0.09)
    beamOut(face, s, 0.20, o.light)
    Glass.drawBody(emitters[face], s, c, 0.75)
    Style.glowSpot(dx * s * 0.27, dy * s * 0.27, s * 0.26, Style.white, 0.5)
    if Pieces.shapes then
        Style.color(c)
        love.graphics.push()
        love.graphics.translate(-dx * s * 0.13, -dy * s * 0.13)
        love.graphics.rotate(ANGLE[face] + math.pi / 2)
        Style.symbol(ch, 0, 0, s * 0.155)
        love.graphics.pop()
    else
        -- Soft-edged, because a crisp circle would be the shape for blue
        Style.glowSpot(-dx * s * 0.13, -dy * s * 0.13, s * 0.34, c, 1)
        Style.glowSpot(-dx * s * 0.11, -dy * s * 0.11, s * 0.20, Style.white, 0.85)
    end
    Glass.drawShine(emitters[face], s, c, 0.95)
    dart(face, s, o.light, c)
end

-- Just a diagonal line that reflects on both sides. No disc, so the light can be
-- seen bouncing. Each side takes the colour of the beam that hits it.
function DRAW.MIRROR(config, s, o)
    local orient, light = config.orient or "NW", o.light
    local k = (orient == "NW" or orient == "SE") and 1 or -1      -- 1 is "/", -1 is "\\"
    local h = s * 0.36
    love.graphics.setLineWidth(s * 0.13)
    local lit = light and (light.out.N or light.out.E or light.out.S or light.out.W)
    Style.color(lit and Style.silver or light and Style.asleep or Style.glyph)
    love.graphics.line(-h, h * k, h, -h * k)
    love.graphics.circle("fill", -h, h * k, s * 0.065, 12)
    love.graphics.circle("fill", h, -h * k, s * 0.065, 12)
    if not light then return end
    for side = -1, 1, 2 do
        -- The north side of the line, then the south side; every beam that touches
        -- one of them leaves through that side's faces.
        local a = side < 0 and "N" or "S"
        local b = (k * side < 0) and "W" or "E"
        local beam = light.out[a] or light.out[b]
        if beam then
            local nx, ny = k * side * 0.045 * s, side * 0.045 * s
            Style.tint(hue(beam), 0.45)
            love.graphics.setLineWidth(s * 0.065)
            love.graphics.line(-h + nx, h * k + ny, h + nx, -h * k + ny)
            Style.glowSpot(nx, ny, s * 0.30, hue(beam), 0.75)
        end
    end
end

function DRAW.SPLITTER(config, s, o)
    local outs, light = config.outputs or NONE, o.light
    local face = Objects.splitterInput(config) or "W"
    local beam = light and light.into[face]
    ONE[1] = face
    local shape = pebble(ONE)
    body(shape, s, light, beam)
    facet(face, s, CUT, CUT_HALF, light)
    -- The way in is fainter, so the branches stand out
    if not beamIn(face, s, 0, light) then etch(face, s, 0.20, 0, light, 0.45) end
    for _, f in ipairs(outs) do
        if not beamOut(f, s, 0, light) then etch(f, s, 0, 0.32, light) end
    end
    ink(light, beam)
    love.graphics.circle("fill", 0, 0, s * 0.0425, 12)
    if beam then Style.glowSpot(0, 0, s * (0.20 + 0.02 * math.sin(light.time * 5)), Style.white, 0.8) end
    shine(shape, s, light, beam)
    for _, f in ipairs(outs) do dart(f, s, light) end
end

-- Half a disc of glass with its flat side to the light. In use, the beam opens into a
-- rainbow inside it: one soft fan per colour, adding up where they overlap. Colours
-- that aren't in the beam leave their part of the glass dark.
local SPREAD = 1.42
local fans
local function lobe(centre)
    return function(t)
        -- Dies away before it reaches the flat side
        local fade = 0.5 + 0.5 * math.cos(math.max(0, (math.abs(t) - 0.65) / 0.35) * math.pi)
        if t * centre > 0 and math.abs(t) > math.abs(centre) then return fade end
        local d = math.min(1, math.abs(t - centre) / 0.80)
        return (0.5 + 0.5 * math.cos(d * math.pi)) * fade
    end
end

function DRAW.PRISM(config, s, o)
    local face, light = config.inputFace or "W", o.light
    local ahead = Style.opposite(face)
    local beam = light and light.into[face]
    local shape = dome(face)
    local ix, iy = Style.dir(face)
    for _, out in ipairs(PRISM_OUT) do beamOut(config[out[2]], s, 0.2, light) end
    Glass.drawBody(shape, s, beam and Style.crystal_lit or light and Style.crystal_off or Style.crystal)
    facet(face, s, DOME_X, DOME_HALF, light)
    if beam then
        beamIn(face, s, DOME_X - 0.03, light)
        if not fans then
            fans = { Glass.fan(-DOME_X, DOME * 0.96, SPREAD, lobe(-0.56)), Glass.fan(-DOME_X, DOME * 0.96, SPREAD, lobe(0)),
                     Glass.fan(-DOME_X, DOME * 0.96, SPREAD, lobe(0.56)) }
        end
        love.graphics.setBlendMode("add")
        for i, out in ipairs(PRISM_OUT) do
            local f = config[out[2]]
            local got = light.out[f]
            local fan = fans[f == ahead and 2 or f == Style.left(ahead) and 1 or 3]
            if got and fan then
                Style.color(hue(got), (0.88 + 0.12 * math.sin(light.time * 2.6 - i * 2.1)) * math.min(1, 0.5 + intensity(got)))
                love.graphics.draw(fan, 0, 0, ANGLE[ahead], s, s)
            end
        end
        love.graphics.setBlendMode("alpha")
        Style.glowSpot(ix * DOME_X * s, iy * DOME_X * s, s * (0.17 + 0.02 * math.sin(light.time * 5)), Style.white, 0.9)
    end
    Glass.drawShine(shape, s, nil, beam and 0.80 or light and 0.55 or 0.95)
    for _, out in ipairs(PRISM_OUT) do
        local f = config[out[2]]
        local a = (light and not light.out[f]) and 0.45 or 1
        dart(f, s, light, Style[out[1]], a, 0.88)
        if Pieces.shapes then
            local dx, dy = Style.dir(f)
            local t = f == ahead and 0.155 or 0.225
            Style.color(Style.bg, 0.8)
            Style.symbol(out[1], dx * s * t, dy * s * t, s * 0.100)
            Style.color(Style.white, a)
            Style.symbol(out[1], dx * s * t, dy * s * t, s * 0.068)
        end
    end
end

-- A pool with an arrow out. In use, a spot of each colour coming in circles inside it,
-- and where the spots overlap you see the colour they make.
function DRAW.COMBINER(config, s, o)
    local ins, light, exit = config.inputFaces or NONE, o.light, config.outputFace or "E"
    local out = light and light.out[exit]
    local shape = pebble(ins)
    body(shape, s, light, out)
    for _, f in ipairs(ins) do
        facet(f, s, CUT, CUT_HALF, light)
        beamIn(f, s, 0.12, light)
    end
    if not beamOut(exit, s, 0, light) then etch(exit, s, 0, 0.32, light) end
    if out then
        Style.color(Style.glass)
        love.graphics.circle("fill", 0, 0, s * 0.185, 28)
        local n, k = 0, 0
        for _, f in ipairs(ins) do if light.into[f] then n = n + 1 end end
        love.graphics.setBlendMode("add")
        for _, f in ipairs(ins) do
            local beam = light.into[f]
            if beam then
                local a, r = light.time * 2.2 + k * 2 * math.pi / n, n > 1 and s * 0.062 or 0
                Style.color(hue(beam), 0.95)
                love.graphics.circle("fill", math.cos(a) * r, math.sin(a) * r, s * 0.105, 24)
                k = k + 1
            end
        end
        love.graphics.setBlendMode("alpha")
    else
        ink(light)
        love.graphics.circle("fill", 0, 0, s * 0.14, 24)
    end
    shine(shape, s, light, out)
    dart(exit, s, light)
end

-- A plus with an arrow out: light from the side is added to the beam. In use, rings
-- spread out from it, stronger the more light it gets.
function DRAW.BOOSTER(config, s, o)
    local need, light = o.need or NONE, o.light
    local pass, feedFace, exit = config.passFace or "W", config.feedFace or "N", config.exitFace or "E"
    local out, extra = light and light.out[exit], light and light.into[feedFace]
    local power = (out and extra) and math.min(1, o.feed or 0) or 0
    TWO[1], TWO[2] = pass, feedFace
    local shape = pebble(TWO)
    if power > 0 then
        for i = 0, 1 do
            local k = (light.time * 0.9 + i * 0.5) % 1
            Style.color(hue(out), 0.8 * power * (1 - k))
            love.graphics.setLineWidth(s * 0.045 * (1 - 0.6 * k))
            love.graphics.circle("line", 0, 0, s * (0.34 + 0.24 * k), 32)
        end
    end
    body(shape, s, light, out)
    facet(pass, s, CUT, CUT_HALF, light, need[pass])
    facet(feedFace, s, CUT, CUT_HALF, light, need[feedFace])
    beamIn(pass, s, 0, light)
    beamIn(feedFace, s, 0, light)
    beamOut(exit, s, 0, light)
    if power > 0 then Style.glowSpot(0, 0, s * 0.42, hue(out), 0.7 * power) end
    local g = s * (1 + 0.14 * power * (light and math.sin(light.time * 6) or 0))
    local a, b = g * 0.165, g * 0.052
    if out or extra then
        local e = g * 0.035
        Style.color(Style.bg, 0.7)
        love.graphics.rectangle("fill", -a - e, -b - e, (a + e) * 2, (b + e) * 2)
        love.graphics.rectangle("fill", -b - e, -a - e, (b + e) * 2, (a + e) * 2)
    end
    if extra then Style.tint(hue(extra), 0.55) else ink(light, out) end
    love.graphics.rectangle("fill", -a, -b, a * 2, b * 2)
    love.graphics.rectangle("fill", -b, -a, b * 2, a * 2)
    shine(shape, s, light, out)
    dart(exit, s, light)
end

function DRAW.WALL(_, s, o)
    local r, w, h = s * 0.04, s * 0.345, s * 0.195
    Style.color(Style.silver)
    for row = -1, 1, 2 do
        local y = row * s * 0.235 - h / 2
        love.graphics.rectangle("fill", -s * 0.37, y, w, h, r, r)
        love.graphics.rectangle("fill", s * 0.025, y, w, h, r, r)
    end
    Style.color(Style.backing)
    love.graphics.rectangle("fill", -s * 0.37, -h / 2, s * 0.15, h, r, r)
    love.graphics.rectangle("fill", -s * 0.17, -h / 2, s * 0.34, h, r, r)
    love.graphics.rectangle("fill", s * 0.22, -h / 2, s * 0.15, h, r, r)
    if o.light then
        for _, f in ipairs(FACES) do
            if o.light.into[f] then splash(f, s, o.light.into[f]) end
        end
    end
end

-- Expects alpha blending and smooth lines, which Renderer.draw sets once.
-- opts: alpha, scale, angle, need {face->0..1}, feed 0..1, broken,
--       light { into = {face->beam}, out = {face->beam}, flow, time }
function Pieces.draw(objType, config, cx, cy, size, opts)
    opts = opts or NONE
    config = config or NONE
    love.graphics.push()
    love.graphics.translate(cx, cy)
    if opts.scale and opts.scale ~= 1 then love.graphics.scale(opts.scale) end
    local previous = Style.fade(opts.alpha or 1)
    if opts.angle and opts.angle ~= 0 then love.graphics.rotate(opts.angle) end
    if opts.broken then
        disc(size)
        Style.fade(0.25)
    end
    if DRAW[objType] then DRAW[objType](config, size, opts) end
    Style.unfade(previous)
    love.graphics.pop()
end

return Pieces

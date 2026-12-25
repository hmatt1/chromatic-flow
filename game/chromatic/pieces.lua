-- How each Chromatic Flow piece is drawn and described. The board, the tray, the
-- dragged piece and the inspector all use this, so a piece looks the same everywhere.
--
-- Each piece is a small optical toy on a disc of smoked glass. Ports are the shared
-- vocabulary: light goes in at a plain line and comes out at an arrow, or from a
-- prism at the shape of its colour.
--
-- On the board, pieces carry the light that is really in them (opts.light): unlit
-- parts are grey, and lit ones take the colour of their beam. In the tray and the
-- inspector there is no light, so the whole piece is drawn in white.

local Style   = require "game.chromatic.style"
local Objects = require "game.chromatic.objects"

local Pieces = {}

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

-- Light leaves here
local function dart(face, s, light)
    local dx, dy = Style.dir(face)
    ink(light, light and light.out[face])
    Style.arrow(dx * s * 0.465, dy * s * 0.465, dx, dy, s * 0.19, s * 0.16)
end

-- Light goes in here: a plain line from the edge to `reach` from the centre, which
-- the beam itself takes over once there is one. need: 0..1 while the piece is waiting
-- for light on this side.
local function inlet(face, s, reach, need, light)
    if beamIn(face, s, reach, light) then return end
    local dx, dy = Style.dir(face)
    if need and need > 0 then
        Style.color(Style.warn, 0.6 + 0.4 * need)
    else
        Style.color(light and Style.asleep or Style.silver)
    end
    love.graphics.setLineWidth(s * 0.09)
    love.graphics.line(dx * s * 0.42, dy * s * 0.42, dx * s * reach, dy * s * reach)
end

-- Light landing on something that doesn't let it through
local function splash(face, s, beam)
    local dx, dy = Style.dir(face)
    Style.glowSpot(dx * s * 0.34, dy * s * 0.34, s * 0.42, hue(beam), 0.55 + 0.35 * math.min(1, intensity(beam)))
end

local DRAW = {}

-- A little sun: its colour shape in the middle, and one ray that is the beam
local RAYS = { 0.5, 0.866, -0.5, 0.866, -1, 0, -0.5, -0.866, 0.5, -0.866 }

function DRAW.SOURCE(config, s, o)
    disc(s)
    local ch, face = config.color or "R", config.dir or "E"
    local dx, dy = Style.dir(face)
    local x, y = -dx * s * 0.045, -dy * s * 0.045
    Style.color(Style[ch], o.light and 0.26 or 0.16)
    love.graphics.circle("fill", x, y, s * 0.30)
    beamOut(face, s, 0.20, o.light)
    Style.color(Style[ch])
    Style.symbol(ch, x, y, s * 0.175)
    love.graphics.setLineWidth(s * 0.072)
    for i = 1, #RAYS, 2 do
        local u, v = (dx * RAYS[i] - dy * RAYS[i + 1]) * s, (dy * RAYS[i] + dx * RAYS[i + 1]) * s
        love.graphics.line(x + u * 0.295, y + v * 0.295, x + u * 0.39, y + v * 0.39)
    end
    dart(face, s, o.light)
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
    disc(s)
    local outs, light, lit = config.outputs or NONE, o.light, nil
    local face = Objects.splitterInput(config)
    if face then inlet(face, s, 0, nil, light) end
    for _, f in ipairs(outs) do
        local beam = light and light.out[f]
        lit = lit or beam
        local dx, dy = Style.dir(f)
        ink(light, beam)
        love.graphics.setLineWidth(s * 0.09)
        love.graphics.line(0, 0, dx * s * 0.31, dy * s * 0.31)
        beamOut(f, s, 0, light)
        dart(f, s, light)
    end
    local h = s * 0.145
    ink(light, lit)
    love.graphics.polygon("fill", 0, -h, h, 0, 0, h, -h, 0)
    if lit then
        h = s * 0.07
        Style.color(Style.white, 0.9)
        love.graphics.polygon("fill", 0, -h, h, 0, 0, h, -h, 0)
    end
end

-- A glass triangle with its point towards the light, and the three colours it lets
-- out. In use, the beam breaks into its colours inside the glass; colours that
-- aren't in it stay dark.
function DRAW.PRISM(config, s, o)
    disc(s)
    local face, light = config.inputFace or "W", o.light
    local ix, iy = Style.dir(face)
    local px, py = -iy, ix
    local beam = light and light.into[face]
    local ax, ay = ix * s * 0.27, iy * s * 0.27
    local bx, by = (-ix * 0.145 + px * 0.235) * s, (-iy * 0.145 + py * 0.235) * s
    local cx, cy = (-ix * 0.145 - px * 0.235) * s, (-iy * 0.145 - py * 0.235) * s
    if beam then Style.tint(hue(beam), 0.1, 0.30) else Style.color(Style.tile_hi) end
    love.graphics.polygon("fill", ax, ay, bx, by, cx, cy)
    inlet(face, s, beam and 0 or 0.27, nil, light)
    for _, out in ipairs(PRISM_OUT) do beamOut(config[out[2]], s, 0, light) end
    if beam then
        Style.glowSpot(0, 0, s * (0.24 + 0.03 * math.sin(light.time * 5)), Style.white, 0.75)
        Style.tint(hue(beam), 0.8)
    else
        ink(light)
    end
    love.graphics.setLineWidth(s * 0.06)
    love.graphics.polygon("line", ax, ay, bx, by, cx, cy)
    for i, out in ipairs(PRISM_OUT) do
        local ch, f = out[1], config[out[2]]
        local dx, dy = Style.dir(f)
        local x, y, lit = dx * s * 0.35, dy * s * 0.35, light and light.out[f]
        local r = s * 0.105
        Style.color(Style.glass)
        love.graphics.circle("fill", x, y, r * 1.35)
        if lit then
            -- The colours twinkle one after the other
            local k = 0.5 + 0.5 * math.sin(light.time * 4 - i * 2.1)
            Style.glowSpot(x, y, s * (0.24 + 0.05 * k), Style[ch], 0.55 + 0.3 * k)
            r = r * (1 + 0.12 * k)
        end
        Style.color(Style[ch], (light and not lit) and 0.5 or 1)
        Style.symbol(ch, x, y, r)
    end
end

-- One round pool with an arrow out. In use, the colours coming in circle inside it
-- on the colour they make together.
function DRAW.COMBINER(config, s, o)
    disc(s)
    local ins, light, exit = config.inputFaces or NONE, o.light, config.outputFace or "E"
    local out = light and light.out[exit]
    local dx, dy = Style.dir(exit)
    for _, f in ipairs(ins) do inlet(f, s, 0.1, nil, light) end
    ink(light, out)
    love.graphics.setLineWidth(s * 0.09)
    love.graphics.line(0, 0, dx * s * 0.31, dy * s * 0.31)
    beamOut(exit, s, 0, light)
    dart(exit, s, light)
    ink(light, out)
    love.graphics.circle("fill", 0, 0, s * 0.205, 28)
    if not out then return end

    local n, k = 0, 0
    for _, f in ipairs(ins) do if light.into[f] then n = n + 1 end end
    for _, f in ipairs(ins) do
        local beam = light.into[f]
        if beam then
            local a = light.time * 2.6 + k * 2 * math.pi / n
            local x, y = math.cos(a) * s * 0.11, math.sin(a) * s * 0.11
            Style.color(hue(beam))
            love.graphics.circle("fill", x, y, s * 0.088, 16)
            k = k + 1
        end
    end
    Style.glowSpot(0, 0, s * (0.15 + 0.02 * math.sin(light.time * 5.2)), Style.white, 0.6)
end

-- One big arrow, with a plus on the side for the extra light. In use, sparks run from
-- the plus into the arrow and rings spread out, stronger the more light it gets.
function DRAW.BOOSTER(config, s, o)
    local need, light = o.need or NONE, o.light
    local pass, feedFace, exit = config.passFace or "W", config.feedFace or "N", config.exitFace or "E"
    local dx, dy = Style.dir(exit)
    local fx, fy = Style.dir(feedFace)
    local px, py = -dy, dx
    local out = light and light.out[exit]
    local extra = light and light.into[feedFace]
    local power = (out and extra) and math.min(1, o.feed or 0) or 0
    disc(s)
    if power > 0 then
        for i = 0, 1 do
            local k = (light.time * 0.9 + i * 0.5) % 1
            Style.color(hue(out), 0.75 * power * (1 - k))
            love.graphics.setLineWidth(s * 0.045 * (1 - 0.6 * k))
            love.graphics.circle("line", 0, 0, s * (0.16 + 0.36 * k), 32)
        end
    end
    inlet(pass, s, 0.18, need[pass], light)
    local g = s * (1 + 0.07 * power * (light and math.sin(light.time * 6) or 0))
    ink(light, out)
    love.graphics.setLineWidth(g * 0.17)
    love.graphics.line(-dx * g * 0.24, -dy * g * 0.24, dx * g * 0.14, dy * g * 0.14)
    love.graphics.polygon("fill", dx * g * 0.45, dy * g * 0.45,
        dx * g * 0.09 + px * g * 0.22, dy * g * 0.09 + py * g * 0.22,
        dx * g * 0.09 - px * g * 0.22, dy * g * 0.09 - py * g * 0.22)
    if power > 0 then
        Style.glowSpot(0, 0, s * 0.42, hue(out), 0.55 * power)
        for i = 0, 1 do
            local k = (light.time * 1.8 + i * 0.5) % 1
            Style.tint(hue(extra), 0.35, 1 - 0.6 * k)
            love.graphics.circle("fill", fx * s * (0.25 - 0.21 * k), fy * s * (0.25 - 0.21 * k), s * 0.058 * (1 - 0.4 * k), 10)
        end
    end
    local qx, qy, n = fx * s * 0.335, fy * s * 0.335, need[feedFace]
    if extra then
        beamIn(feedFace, s, 0.40, light)
        Style.color(Style.glass)
        love.graphics.circle("fill", qx, qy, s * 0.13, 20)
        Style.color(hue(extra))
    elseif n and n > 0 then
        Style.color(Style.warn, 0.6 + 0.4 * n)
    else
        Style.color(light and Style.asleep or Style.glyph)
    end
    local a, b = s * 0.10, s * 0.036
    love.graphics.rectangle("fill", qx - a, qy - b, a * 2, b * 2)
    love.graphics.rectangle("fill", qx - b, qy - a, b * 2, a * 2)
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

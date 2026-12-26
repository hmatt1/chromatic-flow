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
    ORB      = { label = "Orb",    name = "Orb",      text = "Mixes light at its flat sides, shares it between its points" },
    PRISM    = { label = "Prism",  name = "Prism",    text = "Separates red, green and blue" },
    BOOSTER  = { label = "Boost",  name = "Booster",  text = "Light on the bolt makes the beam brighter" },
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
    elseif objType == "ORB" then
        return Objects.orbInputs(config), config.outputs or {}
    elseif objType == "PRISM" then
        return { config.inputFace }, { config.outputR, config.outputG, config.outputB }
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
-- from: where it was as bright as `beam` says
local function run(dx, dy, t0, t1, s, beam, flow, from)
    local I = intensity(beam)
    Style.beam(0, 0, dx, dy, t0, t1, s, s * Style.beamWidth(I), hue(beam), Style.beamAlpha(I), flow, from)
end

-- Light coming in at a face, as far as `reach` from the centre
local function beamIn(face, s, reach, light)
    local beam = light and light.into[face]
    if beam then
        local dx, dy = Style.dir(face)
        run(-dx, -dy, -0.45, -reach, s, beam, light.flow, -1)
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

local ANGLE = { E = 0, S = math.pi / 2, W = math.pi, N = -math.pi / 2 }

-- Light leaves here: the glass itself is drawn out into a point, and this is the colour
-- in the end of it. Drawn inside the body, under its reflections.
local TIP, SLOPE = 0.510, math.rad(34)
local DROP_SLOPE = 0.525                    -- a light narrows more gently
local tips
-- kind: nil, "drop" for a light, or "prism", whose colours reach further in
local function tip(face, s, light, c, a, kind)
    tips = tips or { any = Glass.tip(TIP, math.tan(SLOPE)), drop = Glass.tip(TIP, DROP_SLOPE),
                     prism = Glass.tip(TIP, math.tan(SLOPE), 1.30) }
    local dx, dy = Style.dir(face)
    if c then Style.color(c, a) else ink(light, light and light.out[face]) end
    local t = tips[kind or "any"]
    if not t then
        Style.arrow(dx * s * 0.48, dy * s * 0.48, dx, dy, s * 0.2, s * 0.14)
        return
    end
    love.graphics.draw(t.colour, 0, 0, ANGLE[face], s, s)
    Style.color(Style.black, 0.24)
    love.graphics.draw(t.shade, 0, 0, ANGLE[face], s, (dx - dy > 0) and s or -s)
end

-- ── Glass bodies ─────────────────────────────────────────────────────────────

-- Where a ray from a shape's centre leaves it, given how far off each of its edges is
-- in that direction. Going a little short near a corner rounds it off.
local function nearest(sum) return sum ^ (-1 / 14) end
local function edge(distance) return distance ^ -14 end

-- A round body, drawn out into a point for each face in outs and then cut flat where
-- light goes in. cuts: how far from the centre each flat side is
local REACH = math.cos(math.pi / 2 - SLOPE)
local function build(round, cuts, outs)
    local pts, plain = {}, {}
    for i = 0, 119 do
        local a = i * math.pi / 60
        local x, y = math.cos(a), math.sin(a)
        local r = round
        for _, f in ipairs(outs) do
            local dx, dy = Style.dir(f)
            local c = x * dx + y * dy
            if c > REACH then
                local side = TIP * math.sin(SLOPE) / math.sin(math.acos(math.min(1, c)) + SLOPE)
                -- The longer of the two, with a soft joint between them
                r = (r ^ 20 + nearest(edge(side) + edge(TIP - 0.01)) ^ 20) ^ (1 / 20)
            end
        end
        local flat = 0
        for f, cut in pairs(cuts) do
            local dx, dy = Style.dir(f)
            local c = x * dx + y * dy
            if c > 0.01 then flat = flat + edge(cut / c) end
        end
        r = nearest(edge(r) + flat)
        local body = nearest(edge(round) + flat)
        plain[#plain + 1] = x * body
        plain[#plain + 1] = y * body
        pts[#pts + 1] = x * r
        pts[#pts + 1] = y * r
    end
    return Glass.new(pts, 0, 0, plain)
end

-- One shape per arrangement, made when it is first needed
local ROUND, CUT, CUT_HALF = 0.320, 0.272, 0.185
local BIT = { N = 1, E = 2, S = 4, W = 8 }
local orbs, tubes, domes = {}, {}, {}

local function orb(config)
    local mask = 0
    for _, f in ipairs(config.outputs or NONE) do mask = mask + BIT[f] end
    if not orbs[mask] then
        local cuts = {}
        for _, f in ipairs(Objects.orbInputs(config)) do cuts[f] = CUT end
        orbs[mask] = build(ROUND, cuts, config.outputs or NONE)
    end
    return orbs[mask]
end

local function tube(pass, feed, exit)
    local key = BIT[pass] * 16 + BIT[feed]
    tubes[key] = tubes[key] or build(ROUND, { [pass] = CUT, [feed] = CUT }, { exit })
    return tubes[key]
end

-- A prism is a round body cut in half, more or less, with a point for each colour
local DOME, DOME_X, DOME_HALF = 0.300, 0.165, 0.215
local function dome(face, outs)
    domes[face] = domes[face] or build(DOME, { [face] = DOME_X }, outs)
    return domes[face]
end
-- From the middle of the flat side to the round one, at an angle from straight ahead
local function across(a)
    return 0.97 * (DOME_X * math.cos(a) + math.sqrt(DOME * DOME - (DOME_X * math.sin(a)) ^ 2))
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
    local o, i, h, g = at * s, (at - 0.08) * s, half * s, (half - 0.062) * s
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
    emitters[face] = emitters[face] or hull(face, -0.13, 0.30, 0.44, 0.035)
    beamOut(face, s, 0.20, o.light)
    Glass.drawBody(emitters[face], s, c, 0.75)
    Style.glowSpot(dx * s * 0.27, dy * s * 0.27, s * 0.26, Style.white, 0.5)
    if Pieces.shapes then
        Style.color(c)
        Style.symbol(ch, -dx * s * 0.13, -dy * s * 0.13, s * 0.155, "fill", dx, dy)
    else
        -- Soft-edged, because a crisp circle would be the shape for blue
        Style.glowSpot(-dx * s * 0.13, -dy * s * 0.13, s * 0.34, c, 1)
        Style.glowSpot(-dx * s * 0.11, -dy * s * 0.11, s * 0.20, Style.white, 0.85)
    end
    tip(face, s, o.light, c, 1, "drop")
    Glass.drawShine(emitters[face], s, c, 0.95)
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

-- An orb adds up the light on its flat sides and shares it between its points. In use, a
-- spot of each colour coming in circles in the middle, bigger the stronger its beam is,
-- and where they overlap you see them mix.
function DRAW.ORB(config, s, o)
    local outs, ins, light, lit = config.outputs or NONE, Objects.orbInputs(config), o.light, nil
    local shape = orb(config)
    for _, f in ipairs(outs) do lit = lit or light and light.out[f] end
    body(shape, s, light, lit)
    for _, f in ipairs(ins) do
        facet(f, s, CUT, CUT_HALF, light)
        beamIn(f, s, 0.12, light)
    end
    for _, f in ipairs(outs) do
        beamOut(f, s, 0, light)
        tip(f, s, light)
    end
    if lit then
        Style.color(Style.glass)
        love.graphics.circle("fill", 0, 0, s * 0.175, 28)
        local n, k, top = 0, 0, 0
        for _, f in ipairs(ins) do
            local beam = light.into[f]
            if beam then n, top = n + 1, math.max(top, intensity(beam)) end
        end
        love.graphics.setBlendMode("add")
        for _, f in ipairs(ins) do
            local beam = light.into[f]
            if beam then
                local a, r = light.time * 2.2 + k * 2 * math.pi / n, n > 1 and s * 0.058 or 0
                Style.color(hue(beam), 0.95)
                local size = n > 1 and 0.105 * math.sqrt(math.max(0.15, intensity(beam) / top)) or 0.125
                love.graphics.circle("fill", math.cos(a) * r, math.sin(a) * r, s * size, 24)
                k = k + 1
            end
        end
        love.graphics.setBlendMode("alpha")
        if n == 1 then Style.glowSpot(0, 0, s * (0.17 + 0.02 * math.sin(light.time * 5)), Style.white, 0.8) end
    else
        -- Quiet, so the flat sides and points stand out
        Style.color(light and Style.backing or Style.silver, 0.85)
        love.graphics.circle("fill", 0, 0, s * 0.078, 20)
    end
    shine(shape, s, light, lit)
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
    local shape = domes[face]
    if not shape then
        local _, exits = Pieces.ports("PRISM", config)
        shape = dome(face, exits)
    end
    local ix, iy = Style.dir(face)
    for _, out in ipairs(PRISM_OUT) do beamOut(config[out[2]], s, 0.2, light) end
    Glass.drawBody(shape, s, beam and Style.crystal_lit or light and Style.crystal_off or Style.crystal)
    facet(face, s, DOME_X, DOME_HALF, light)
    if beam then
        beamIn(face, s, DOME_X - 0.03, light)
        if not fans then
            fans = { Glass.fan(-DOME_X, across, SPREAD, lobe(-0.56)), Glass.fan(-DOME_X, across, SPREAD, lobe(0)),
                     Glass.fan(-DOME_X, across, SPREAD, lobe(0.56)) }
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
    for _, out in ipairs(PRISM_OUT) do
        local f = config[out[2]]
        local a = (light and not light.out[f]) and 0.45 or 1
        tip(f, s, light, Style[out[1]], a, "prism")
        if Pieces.shapes then
            local dx, dy = Style.dir(f)
            local t = f == ahead and 0.135 or 0.205
            Style.color(Style.bg, 0.8)
            Style.symbol(out[1], dx * s * t, dy * s * t, s * 0.095, "fill", dx, dy)
            Style.color(Style.white, a)
            Style.symbol(out[1], dx * s * t, dy * s * t, s * 0.068, "fill", dx, dy)
        end
    end
    Glass.drawShine(shape, s, nil, beam and 0.80 or light and 0.55 or 0.95)
end

-- Where a booster's power goes in: a steel cap that hugs the shoulder of the glass, so
-- it can't be mistaken for the part the beam goes through. These are in the booster's
-- own directions: u runs along the beam, v towards the power.
local CAP_TOP, CAP_HALF, CAP_FOOT = 0.475, 0.245, 0.172
local function capFoot(u) return CAP_FOOT + 0.040 * (1 - (u / CAP_HALF) ^ 2) end
local cap
local function buildCap()
    if cap ~= nil then return end
    cap = false
    if not love.graphics.newMesh then return end
    local n, soft, vertices, map = 28, 0.012, {}, {}
    for i = -1, n + 1 do
        local t = math.max(0, math.min(1, i / n))
        local u = (t * 2 - 1) * CAP_HALF
        local out = (i < 0 and -soft) or (i > n and soft) or 0
        -- Brushed steel: a broad shine, a thinner one, and a dark far edge
        local k = 0.66 + 0.36 * math.exp(-((t - 0.30) / 0.16) ^ 2) + 0.17 * math.exp(-((t - 0.80) / 0.10) ^ 2)
            - 0.24 * math.exp(-((t - 1) / 0.10) ^ 2)
        local foot = capFoot(u)
        for row, v in ipairs({ foot - soft, foot, CAP_TOP - 0.020, CAP_TOP, CAP_TOP + soft }) do
            local rise = math.max(0, math.min(1, (v - CAP_FOOT) / (CAP_TOP - CAP_FOOT)))
            local x = u * (1 - 0.25 * rise ^ 0.7) + out
            local b = k * (row <= 2 and 0.80 or 1) * (row >= 4 and 1.35 or 1)
            local a = (out ~= 0 or row == 1 or row == 5) and 0 or 1
            vertices[#vertices + 1] = { x, v, 0, 0, math.min(1, 0.74 * b), math.min(1, 0.80 * b), math.min(1, 0.92 * b), a }
        end
    end
    for i = 0, n + 1 do
        for row = 1, 4 do
            local q = i * 5 + row
            for _, index in ipairs({ q, q + 1, q + 5, q + 1, q + 6, q + 5 }) do map[#map + 1] = index end
        end
    end
    cap = love.graphics.newMesh(vertices, "triangles", "static")
    cap:setVertexMap(map)
end

local function bolt(cx, cy, k)
    love.graphics.polygon("fill", cx + k * 0.036, cy - k * 0.108, cx - k * 0.078, cy + k * 0.022, cx + k * 0.020, cy + k * 0.022)
    love.graphics.polygon("fill", cx - k * 0.036, cy + k * 0.108, cx + k * 0.078, cy - k * 0.022, cx - k * 0.020, cy - k * 0.022)
end

-- need: as for facet
local function drawCap(face, exit, s, light, need)
    buildCap()
    local dx, dy = Style.dir(face)
    local ex, ey = Style.dir(exit)
    local side = (dx * -ey + dy * ex) > 0 and s or -s
    love.graphics.push()
    love.graphics.rotate(ANGLE[exit])
    love.graphics.scale(s, side)
    -- Its shadow on the glass
    Style.color(Style.black, 0.40)
    love.graphics.setLineWidth(0.035)
    love.graphics.line(-CAP_HALF, CAP_FOOT - 0.010, -0.12, capFoot(0.12) - 0.012, 0, capFoot(0) - 0.012,
        0.12, capFoot(0.12) - 0.012, CAP_HALF, CAP_FOOT - 0.010)
    if light then Style.color(Style.steel_off) else Style.color(Style.white) end
    if cap then
        love.graphics.draw(cap)
    else
        love.graphics.polygon("fill", -CAP_HALF, CAP_FOOT, CAP_HALF, CAP_FOOT, CAP_HALF * 0.75, CAP_TOP, -CAP_HALF * 0.75, CAP_TOP)
    end
    love.graphics.pop()

    -- The bolt stays upright whichever way the piece is turned
    local x, y = dx * s * 0.340, dy * s * 0.340
    local beam = light and light.into[face]
    if beam then
        Style.color(Style.bg)
        bolt(x, y, s * 1.42)
        Style.glowSpot(x, y, s * (0.27 + 0.03 * math.sin(light.time * 6)), hue(beam), 1)
        Style.tint(hue(beam), 0.22)
        bolt(x, y, s * 1.02)
        Style.tint(hue(beam), 0.80)
        bolt(x, y, s * 0.55)
    elseif need and need > 0 then
        Style.color(Style.bg)
        bolt(x, y, s * 1.42)
        Style.color(Style.warn, 0.6 + 0.4 * need)
        bolt(x, y, s)
    else
        -- Cut into the steel, so its lower edge catches the light
        Style.color(Style.white, light and 0.25 or 0.55)
        bolt(x, y + s * 0.012, s)
        Style.color(Style.bg)
        bolt(x, y, s)
    end
end

-- The beam goes straight through the glass, and light on the bolt makes it brighter. In
-- use, the beam opens up inside, a chevron grows as it runs along it, and rings spread
-- out, stronger with more power.
function DRAW.BOOSTER(config, s, o)
    local need, light = o.need or NONE, o.light
    local pass, feedFace, exit = config.passFace or "W", config.feedFace or "N", config.exitFace or "E"
    local dx, dy = Style.dir(exit)
    local out, extra = light and light.out[exit], light and light.into[feedFace]
    local power = (out and extra) and math.min(1, o.feed or 0) or 0
    local shape = tube(pass, feedFace, exit)
    if power > 0 then
        for i = 0, 1 do
            local k = (light.time * 0.9 + i * 0.5) % 1
            Style.color(hue(out), 0.8 * power * (1 - k))
            love.graphics.setLineWidth(s * 0.045 * (1 - 0.6 * k))
            love.graphics.circle("line", 0, 0, s * (0.34 + 0.24 * k), 32)
        end
    end
    body(shape, s, light, out)
    facet(pass, s, CUT, CUT_HALF * 0.80, light, need[pass])
    local arriving = beamIn(pass, s, 0.20, light)
    beamOut(exit, s, 0.20, light)
    if out and arriving then
        -- The beam opens up from the width it came in with to the one it leaves with
        local a = 0.5 * s * Style.beamWidth(intensity(arriving) * 0.86)
        local b, x = 0.5 * s * Style.beamWidth(intensity(out)), 0.20 * s
        Style.color(hue(out), Style.beamAlpha(intensity(out)))
        love.graphics.polygon("fill", -dx * x - dy * a, -dy * x + dx * a, dx * x - dy * b, dy * x + dx * b,
            dx * x + dy * b, dy * x - dx * b, -dx * x + dy * a, -dy * x - dx * a)
    end
    tip(exit, s, light)
    if power > 0 then Style.glowSpot(dx * s * 0.08, dy * s * 0.08, s * 0.36, hue(out), 0.6 * power) end

    local t, h, a = -0.045, 0.118, 1            -- where the chevron is, its half-height, how solid
    if power > 0 then
        local k = (light.time * 1.25) % 1
        t, h, a = -0.19 + 0.26 * k, 0.075 + 0.065 * k, math.sin(k * math.pi)
    elseif out then a = 0.45 end
    if out then Style.tint(hue(out), 0.85, a) else ink(light) end
    love.graphics.setLineWidth(s * 0.072)
    love.graphics.line((dx * t - dy * h) * s, (dy * t + dx * h) * s, dx * (t + 0.11) * s, dy * (t + 0.11) * s,
        (dx * t + dy * h) * s, (dy * t - dx * h) * s)
    shine(shape, s, light, out)
    drawCap(feedFace, exit, s, light, need[feedFace])
end

-- A steel brick: lit along the top, in shade along the bottom
local function brick(x, y, w, h, s, c)
    local r, e = s * 0.04, s * 0.036
    Style.color(c)
    love.graphics.rectangle("fill", x, y, w, h, r, r)
    Style.color(Style.white, 0.42)
    love.graphics.rectangle("fill", x + r * 0.6, y, w - r * 1.2, e, e / 2, e / 2)
    Style.color(Style.black, 0.26)
    love.graphics.rectangle("fill", x + r * 0.6, y + h - e * 1.3, w - r * 1.2, e * 1.3, e / 2, e / 2)
end

function DRAW.WALL(_, s, o)
    local w, h = s * 0.345, s * 0.195
    for row = -1, 1, 2 do
        local y = row * s * 0.235 - h / 2
        brick(-s * 0.37, y, w, h, s, Style.silver)
        brick(s * 0.025, y, w, h, s, Style.silver)
    end
    brick(-s * 0.37, -h / 2, s * 0.15, h, s, Style.backing)
    brick(-s * 0.17, -h / 2, s * 0.34, h, s, Style.backing)
    brick(s * 0.22, -h / 2, s * 0.15, h, s, Style.backing)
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

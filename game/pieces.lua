-- How each Chromatic Flow piece is drawn and described. The board, the tray, the
-- dragged piece and the grip all use this, so a piece looks the same everywhere.
--
-- Pieces are solid chunks of glass, and their outline says how they work: light goes in
-- at a flat side and comes out at a point. Nothing happens at a round side.
--
-- On the board, pieces carry the light that is really in them (opts.light): unlit
-- parts are grey, and lit ones take the colour of their beam. In the tray and the
-- grip there is no light, so the whole piece is drawn in white.

local Style   = require "game.style"
local Objects = require "game.objects"
local Glass   = require "game.glass"
local Shaders = require "game.shaders"
local Power   = require "game.power"

local Pieces = {}

-- Follows the "Shapes on light" setting: lights and prisms then show their colours'
-- shapes too
Pieces.shapes = false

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
        local ins = Objects.orbInputs(config)
        return ins, #ins > 0 and config.outputs or {}               -- with four points nothing gets in, so nothing leaves
    elseif objType == "PRISM" then
        return { config.inputFace }, { config.outputR, config.outputG, config.outputB }
    elseif objType == "BOOSTER" then
        return { config.passFace, config.feedFace }, { config.exitFace }
    end
    return {}, {}
end

local function intensity(b) return b.r + b.g + b.b end
local function hue(b) return Style.light(b.r, b.g, b.b) end

-- Colour for a part that carries `beam`; without one, asleep on the board and
-- white in the tray
local function ink(light, beam, a)
    if beam then Style.color(hue(beam), a) else Style.color(light and Style.asleep or Style.glyph, a) end
end

-- How large the piece is drawn, and how far it is turned off its place, while it gives or turns. The
-- light in it does neither: it stays with the beam outside, which it has to reach.
local scaled, turned = 1, 0
-- A piece can step back and the light in it doesn't, see opts.dim. Between shining() and Style.unfade everything is
-- as bright as if it hadn't
local bright, dimmed = 1, false
local function shining()
    local was = Style.faded()
    if dimmed then Style.unfade(bright) end
    return was
end
local function hold()
    if turned == 0 then return end
    love.graphics.push()
    love.graphics.rotate(-turned)
end
local function release() if turned ~= 0 then love.graphics.pop() end end

-- The beam as seen inside a piece, from t0 to t1 along (dx, dy) with 0 at the
-- centre. Matches the beam outside, swells included, so it reads as one.
-- from: where it was as bright as `beam` says
local function run(dx, dy, t0, t1, s, beam, flow, from)
    hold()
    local previous = shining()
    Style.beam(0, 0, dx, dy, t0, t1, s, intensity(beam), hue(beam), flow, from)
    Style.unfade(previous)
    release()
end

-- Where the beam outside stops and the one inside a piece carries on, from the centre: coming in, and going
-- out. They must not overlap, or see-through beams show a band there.
local MEET, LEAVE = 0.38, 0.36
Pieces.LEAVE = LEAVE

-- How far the swells of a beam have moved in this piece. from: -1 for light coming in, which is
-- counted from the cell before
local function moved(light, beam, from) return light.flow and Style.flowAt(light.flow, beam, from) end

-- Light coming in at a face, as far as `reach` from the centre
local function beamIn(face, s, reach, light)
    local beam = light and light.into[face]
    if beam then
        local dx, dy = Style.dir(face)
        run(-dx, -dy, -MEET / scaled, -reach, s, beam, moved(light, beam, -1), -1)
    end
    return beam
end

local function beamOut(face, s, from, light)
    local beam = light and light.out[face]
    if beam then
        local dx, dy = Style.dir(face)
        run(dx, dy, from, LEAVE / scaled, s, beam, moved(light, beam))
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
    local beam = light and light.out[face]
    if c then Style.color(c, a) else ink(light, beam, beam and 0.25 + 0.75 * Style.beamAlpha(intensity(beam))) end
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
local ROUND, CUT, CUT_HALF = 0.320, 0.268, 0.158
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
local DOME, DOME_X, DOME_HALF = 0.300, 0.163, 0.205
local function dome(face, outs)
    domes[face] = domes[face] or build(DOME, { [face] = DOME_X }, outs)
    return domes[face]
end
-- From the middle of the flat side to the round one, at an angle from straight ahead
local function across(a)
    return 1.0 * (DOME_X * math.cos(a) + math.sqrt(DOME * DOME - (DOME_X * math.sin(a)) ^ 2))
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

-- The flat side where light goes in: a bevel cut into the edge of the glass, which takes
-- the colour of the light coming through it.
local bevels = {}
local function facet(face, s, at, half, light)
    local dx, dy = Style.dir(face)
    local beam = light and light.into[face]
    if beam then Style.tint(hue(beam), 0.30, 0.55 + 0.35 * Style.beamAlpha(intensity(beam)))
    else ink(light, nil, light and 0.72 or 0.95) end
    local key = at * 1000 + half
    if bevels[key] == nil then bevels[key] = Glass.bevel(at, half) or false end
    if bevels[key] then
        love.graphics.draw(bevels[key], 0, 0, ANGLE[face], s, s)
    else
        local x, y, h = dx * at * s, dy * at * s, half * s
        love.graphics.polygon("fill", x + dy * h, y - dx * h, x - dy * h, y + dx * h, x - dx * s * 0.06 - dy * h, y - dy * s * 0.06 + dx * h,
            x - dx * s * 0.06 + dy * h, y - dy * s * 0.06 - dx * h)
    end
    if beam then Style.glowSpot(dx * (at - 0.05) * s, dy * (at - 0.05) * s, s * 0.15, hue(beam), 0.40 * Style.beamAlpha(intensity(beam))) end
end

-- Light landing on steel, which doesn't let it through: the spot it hits glows hottest
local function splash(face, s, beam)
    local dx, dy = Style.dir(face)
    local c, strength = hue(beam), 0.55 + 0.40 * math.min(1, intensity(beam))
    Style.glowSpot(dx * s * 0.31, dy * s * 0.31, s * 0.46, c, strength * 0.75)
    Style.core(dx * s * 0.375, dy * s * 0.375, s * 0.24, c, strength)
end

-- Light that lands where glass takes none in, on a round side or on a point: its color spreads along
-- the outside and is lost in the dark. It never just ends. A crescent along an outline, thickest
-- where the light lands, coming from (dx, dy).
local LOST_WIDE, LOST_LONG, LOST = 0.18, math.rad(165) * 0.30, 0.70
local function crescent(pts, dx, dy)
    if not love.graphics.newMesh then return false end
    local n, nearest, best = #pts / 2, 1, math.huge
    local function at(i)
        i = (i - 1) % n * 2
        return pts[i + 1], pts[i + 2]
    end
    for i = 1, n do
        local px, py = at(i)
        local off = math.abs(px * dy - py * dx)
        if px * dx + py * dy > 0 and off < best then nearest, best = i, off end
    end
    local vertices, map = {}, {}
    local function add(i, u)
        local px, py = at(i)
        local ax, ay = at(i - 1)
        local bx, by = at(i + 1)
        local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
        local nx, ny = (by - ay) / len, (ax - bx) / len           -- away from the glass
        local k = math.cos(u * math.pi / 2)
        for _, row in ipairs({ { -0.02, 1 }, { 0.012, 1 }, { 0.45 * LOST_WIDE * k, 0.55 }, { LOST_WIDE * k + 0.012, 0 } }) do
            vertices[#vertices + 1] = { px + nx * row[1], py + ny * row[1], 0, 0, 1, 1, 1, row[2] * k }
        end
        local v = #vertices
        if v > 4 then
            for q = v - 7, v - 5 do for _, m in ipairs({ q, q + 1, q + 4, q + 1, q + 5, q + 4 }) do map[#map + 1] = m end end
        end
    end
    -- From one end of it to the other
    local first, far = nearest, 0
    local function step(i)
        local ax, ay = at(i)
        local bx, by = at(i + 1)
        return math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
    end
    while far < LOST_LONG / 2 do first = first - 1; far = far + step(first) end
    local i, u = first, -far
    while u < LOST_LONG / 2 do
        add(i, math.max(-1, u / LOST_LONG * 2))
        u, i = u + step(i), i + 1
    end
    add(i, 1)
    local mesh = love.graphics.newMesh(vertices, "triangles", "static")
    mesh:setVertexMap(map)
    return mesh
end

-- On the outline of a shape, { pts }, around the origin. face: the side the light comes from.
-- Goes under the shape
function Pieces.lose(shape, face, s, beam)
    shape.lost = shape.lost or {}
    if shape.lost[face] == nil then shape.lost[face] = crescent(shape.pts, Style.dir(face)) end
    if not shape.lost[face] then return end
    Style.color(hue(beam), LOST * Style.beamAlpha(intensity(beam)))
    love.graphics.draw(shape.lost[face], 0, 0, 0, s, s)
end

local function lost(shape, face, s, light)
    local beam = light and light.into[face]
    if not beam then return end
    beamIn(face, s, 0.20, light)                    -- all the way to the glass, which is further in at a round side
    Pieces.lose(shape, face, s, beam)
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

local emitters = {}
local BACK, BALL, NOSE_AT, NOSE = -0.13, 0.30, 0.44, 0.035       -- see hull
local function emitter(face)
    emitters[face] = emitters[face] or hull(face, BACK, BALL, NOSE_AT, NOSE)
    return emitters[face]
end

-- With shapes on, glass full of color carries the shapes of what is in it, as its beam does: two of the one there is clearly
-- more of, or orange would pass for yellow. (dx, dy): where triangles point, up without it
local NEED = {}
local function stamp(x, y, s, c, dx, dy)
    local top, kinds, least = math.max(c.r, c.g, c.b), 0, math.huge
    for _, ch in ipairs({ "R", "G", "B" }) do
        local v = c[ch:lower()]
        if v > top * 0.3 then kinds, least = kinds + 1, math.min(least, v) end
    end
    local n = 0
    for _, ch in ipairs({ "R", "G", "B" }) do
        local v = c[ch:lower()]
        if v > top * 0.3 then
            for _ = 1, kinds == 2 and v > 1.5 * least and 2 or 1 do n = n + 1; NEED[n] = ch end
        end
    end
    local size = s * (n > 1 and 0.062 or 0.085)
    for i = 1, n do
        local at = x + (i - (n + 1) / 2) * s * 0.17
        Style.color(Style.bg, 0.75)
        Style.symbol(NEED[i], at, y, size * 1.35, "fill", dx, dy)
        Style.color(Style.white)
        Style.symbol(NEED[i], at, y, size, "fill", dx, dy)
    end
end

-- A drop of coloured glass, glowing inside, that narrows to the one place its light
-- leaves. With shapes on, a triangle faces the same way, so nothing on it points
-- anywhere else.
function DRAW.SOURCE(config, s, o)
    local ch, face = config.color or "R", config.dir or "E"
    local dx, dy = Style.dir(face)
    local c = Style[ch]
    emitter(face)
    for _, f in ipairs(FACES) do if f ~= face then lost(emitters[face], f, s, o.light) end end
    local beam = beamOut(face, s, dimmed and 0 or 0.20, o.light)
    Glass.drawBody(emitters[face], s, c, 0.75)
    Style.glowSpot(dx * s * 0.24, dy * s * 0.24, s * 0.26, c, 0.45)
    if Pieces.shapes and #ch == 1 and not ("RGB"):find(ch, 1, true) then
        local all = Objects.LIGHTS[ch]
        stamp(-dx * s * 0.10, -dy * s * 0.10, s, { r = all[1], g = all[2], b = all[3] }, dx, dy)
    elseif Pieces.shapes then
        Style.color(c)
        Style.symbol(ch, -dx * s * 0.13, -dy * s * 0.13, s * 0.155, "fill", dx, dy)
    else
        -- Soft-edged, because a crisp circle would be the shape for blue
        Style.glowSpot(-dx * s * 0.13, -dy * s * 0.13, s * 0.36, c, 0.85)
        Style.core(-dx * s * 0.12, -dy * s * 0.12, s * 0.21, c, 0.95)
    end
    -- Its light runs all the way from the middle to the point
    love.graphics.push()
    love.graphics.rotate(ANGLE[face])
    love.graphics.scale(1, 0.26)
    Style.glowDot(s * 0.10, 0, s * 0.42, c, 0.85)
    Style.glowDot(s * 0.14, 0, s * 0.34, c, 0.60)
    love.graphics.pop()
    tip(face, s, o.light, c, 1, "drop")
    Glass.drawShine(emitters[face], s, c, 0.95)
    if dimmed and beam then                         -- the less glass there is around it, the more one sees where the beam begins
        local previous = shining()
        Style.pool(0, 0, s * 0.20, hue(beam), math.min(1, 1.5 * (1 - o.dim)))
        Style.unfade(previous)
    end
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
            -- The lit side, brightest where the beam lands and fading towards the ends
            local nx, ny = k * side * 0.026 * s, side * 0.026 * s
            local ang, strong = math.atan2(-k, 1), Style.beamAlpha(intensity(beam))
            local previous = shining()
            Style.glowSpot(nx * 1.6, ny * 1.6, s * 0.34, hue(beam), 0.45 * strong)
            love.graphics.push()
            love.graphics.translate(nx, ny)
            love.graphics.rotate(ang)
            love.graphics.scale(1, 0.150)
            Style.core(0, 0, s * 0.62, hue(beam), strong)
            Style.core(0, 0, s * 0.46, hue(beam), strong)
            love.graphics.pop()
            Style.unfade(previous)
        end
    end
end

-- All the light that comes into a piece, as one; nil if there is none. Used again for the next piece
local ALL = {}
local function held(light, faces)
    ALL.r, ALL.g, ALL.b = 0, 0, 0
    for _, f in ipairs(faces) do
        local beam = light and light.into[f]
        if beam then ALL.r, ALL.g, ALL.b = ALL.r + beam.r, ALL.g + beam.g, ALL.b + beam.b end
    end
    return intensity(ALL) > 0 and ALL or nil
end

-- An orb adds up the light on its flat sides and shares it between its points. In use,
-- the beams melt into a pool in the middle, in the colour they make together and only as
-- bright as they are. Without a point nothing gets out of it, and the glass glows in what it holds.
function DRAW.ORB(config, s, o)
    local outs, ins, light, lit = config.outputs or NONE, Objects.orbInputs(config), o.light, nil
    local shape = orb(config)
    for _, f in ipairs(outs) do
        lit = lit or light and light.out[f]
        lost(shape, f, s, light)
    end
    local kept = #outs == 0
    if kept then
        lit = held(light, ins)
        if lit then Style.glowSpot(0, 0, s * 0.85, hue(lit), 0.45 * (1 - math.exp(-2 * intensity(lit)))) end      -- as a Block does
    end
    body(shape, s, light, lit)
    for _, f in ipairs(ins) do facet(f, s, CUT, CUT_HALF, light) end
    for _, f in ipairs(ins) do beamIn(f, s, 0, light) end
    for _, f in ipairs(outs) do
        beamOut(f, s, 0, light)
        tip(f, s, light)
    end
    if lit then
        local total, previous = intensity(lit) * math.max(1, #outs), shining()
        Style.pool(0, 0, s * 0.30, hue(lit), 1 - math.exp(-3.2 * total))
        Style.glowSpot(0, 0, s * 0.34, hue(lit), 0.28 * (1 - math.exp(-2 * total)))
        Style.unfade(previous)
    end
    shine(shape, s, light, lit)
    if kept and lit and Pieces.shapes then stamp(0, 0, s, lit) end          -- no beam that leaves could show them
end

-- Half a disc of glass with its flat side to the light. In use, the beam opens into a
-- rainbow inside it: one soft fan per colour, adding up where they overlap. Colours
-- that aren't in the beam leave their part of the glass dark.
local SPREAD = 1.42
local fans = {}
local function lobe(centre)
    return function(t)
        -- Dies away before it reaches the flat side
        local fade = 0.5 + 0.5 * math.cos(math.max(0, (math.abs(t) - 0.65) / 0.35) * math.pi)
        if t * centre > 0 and math.abs(t) > math.abs(centre) then return fade end
        local d = math.min(1, math.abs(t - centre) / 0.80)
        return (0.5 + 0.5 * math.cos(d * math.pi)) * fade
    end
end

-- i: 1 for the color to the left, 2 for the one straight ahead, 3 to the right
local function fan(i)
    if fans[i] == nil then fans[i] = Glass.fan(-DOME_X, across, SPREAD, lobe((i - 2) * 0.56)) or false end
    return fans[i]
end
Pieces.fan = fan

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
    for _, out in ipairs(PRISM_OUT) do
        lost(shape, config[out[2]], s, light)
        beamOut(config[out[2]], s, 0.2, light)
    end
    Glass.drawBody(shape, s, beam and Style.crystal_lit or light and Style.crystal_off or Style.crystal)
    facet(face, s, DOME_X, DOME_HALF, light)
    if beam then
        beamIn(face, s, DOME_X - 0.03, light)
        local previous = shining()
        love.graphics.setBlendMode("add")
        for _, out in ipairs(PRISM_OUT) do
            local f = config[out[2]]
            local got = light.out[f]
            local opens = got and fan(f == ahead and 2 or f == Style.left(ahead) and 1 or 3)
            if opens then
                Style.color(hue(got), 0.88 * math.min(1, 0.5 + intensity(got)))
                love.graphics.draw(opens, 0, 0, ANGLE[ahead], s, s)
            end
        end
        love.graphics.setBlendMode("alpha")
        Style.core(ix * (DOME_X - 0.03) * s, iy * (DOME_X - 0.03) * s, s * 0.17, hue(beam), 0.9 * Style.beamAlpha(intensity(beam)))
        Style.unfade(previous)
    end
    for _, out in ipairs(PRISM_OUT) do
        local f = config[out[2]]
        -- On the board a colour that isn't in the light is only hinted at, so you can still
        -- see which way it would go
        local got = light and light.out[f]
        local a = not light and 1 or got and 0.35 + 0.65 * Style.beamAlpha(intensity(got)) or 0.30
        if light and not got then tip(f, s, light, Style.asleep, 0.45, "prism") end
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
    shine(shape, s, light, beam)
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

function Pieces.bolt(cx, cy, k)
    love.graphics.polygon("fill", cx + k * 0.036, cy - k * 0.108, cx - k * 0.078, cy + k * 0.022, cx + k * 0.020, cy + k * 0.022)
    love.graphics.polygon("fill", cx - k * 0.036, cy + k * 0.108, cx + k * 0.078, cy - k * 0.022, cx - k * 0.020, cy - k * 0.022)
end

local function drawCap(face, exit, s, light)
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
    local beam = light and light.into[face]
    if beam then
        -- No shadow in the middle, where light goes through
        love.graphics.line(-CAP_HALF, CAP_FOOT - 0.010, -0.15, capFoot(0.15) - 0.012, -0.075, capFoot(0.075) - 0.012)
        love.graphics.line(CAP_HALF, CAP_FOOT - 0.010, 0.15, capFoot(0.15) - 0.012, 0.075, capFoot(0.075) - 0.012)
    else
        love.graphics.line(-CAP_HALF, CAP_FOOT - 0.010, -0.12, capFoot(0.12) - 0.012, 0, capFoot(0) - 0.012,
            0.12, capFoot(0.12) - 0.012, CAP_HALF, CAP_FOOT - 0.010)
    end
    if light then Style.color(Style.steel_off) else Style.color(Style.white) end
    if cap then
        love.graphics.draw(cap)
    else
        love.graphics.polygon("fill", -CAP_HALF, CAP_FOOT, CAP_HALF, CAP_FOOT, CAP_HALF * 0.75, CAP_TOP, -CAP_HALF * 0.75, CAP_TOP)
    end
    love.graphics.pop()
    -- The light goes on right through it, under the bolt, and into the glass
    if beam then
        Style.glowSpot(dx * s * 0.33, dy * s * 0.33, s * 0.30, hue(beam), 0.55 * Style.beamAlpha(intensity(beam)))
        run(-dx, -dy, -CAP_TOP, -0.17, s, beam, moved(light, beam, -1), -1)
    end

    -- The bolt stays upright whichever way the piece is turned
    local x, y = dx * s * 0.340, dy * s * 0.340
    if beam then
        Style.color(Style.bg)
        Pieces.bolt(x, y, s * 1.42)
        Style.glowSpot(x, y, s * 0.25, hue(beam), 0.25 + 0.40 * Style.beamAlpha(intensity(beam)))
        Style.color(hue(beam))
        Pieces.bolt(x, y, s * 1.02)
        Style.color(Style.hot(hue(beam)))
        Pieces.bolt(x, y, s * 0.55)
    else
        -- Cut into the steel, so its lower edge catches the light
        Style.color(Style.white, light and 0.25 or 0.55)
        Pieces.bolt(x, y + s * 0.012, s)
        Style.color(Style.bg)
        Pieces.bolt(x, y, s)
    end
end

-- Light on the bolt goes right through the cap, pours into the glass and spreads to the far side, and the beam washes it
-- back out again. What strengthens the beam can be followed with the eye: it comes down from the bolt, bends, and goes out
-- with it, and from there on the beam is wider. What holds it back stands in its way, and presses it flat.
-- glass: how full it is of each colour, 1 in all being full
local PROMISE = 0.42
local UP = { N = { 0, -1 }, E = { 1, 0 }, S = { 0, 1 }, W = { -1, 0 } }

function DRAW.BOOSTER(config, s, o)
    local light, glass = o.light, o.glass
    local pass, feedFace, exit = config.passFace or "W", config.feedFace or "N", config.exitFace or "E"
    local dx, dy = Style.dir(exit)
    local out, arriving = light and light.out[exit], light and light.into[pass]
    local full = glass and math.min(1, intensity(glass)) or 0
    local shape = tube(pass, feedFace, exit)
    lost(shape, exit, s, light)
    lost(shape, Style.opposite(feedFace), s, light)
    Glass.drawBody(shape, s, light and Style.crystal_off or Style.crystal)
    local join, held = 0, 0
    if full > 0.005 then
        if arriving then join, held = Power.work(glass, arriving.r, arriving.g, arriving.b) end
        Glass.drawFill(shape, s, hue(glass), full, UP[feedFace], UP[exit], math.min(1, join / 1.4), held, light and light.flow or 0)
    end
    if not light and full <= 0.005 then
        -- In the tray and in the hand it shows what it is made for: the glass is clearer where the light will go, in from the
        -- bolt, and on with a beam that is wider when it leaves
        local previous = Style.fade(PROMISE)
        Glass.drawFill(shape, s, Style.crystal, 1, UP[feedFace], UP[exit], 1, 0, 0)
        hold()
        Style.beamThrough(dx, dy, -CUT, 0.24, s, 0.45, Style.crystal, 3.2, Style.crystal, nil, 0)          -- the point begins there
        release()
        Style.unfade(previous)
    end
    facet(pass, s, CUT, CUT_HALF, light)
    if arriving then
        hold()
        local previous = shining()
        Style.beamThrough(dx, dy, -MEET / scaled, LEAVE / scaled, s, intensity(arriving), hue(arriving), out and intensity(out) or 0, out and hue(out), moved(light, arriving, -1), held)
        Style.unfade(previous)
        release()
    end
    if out then tip(exit, s, light) else tip(exit, s, light, light and Style.asleep or Style.glyph, 1 - 0.65 * full) end
    -- The glass reflects the beam, and the light it holds as far as that has spread
    Glass.drawShine(shape, s, arriving and hue(arriving), light and 0.60 or 0.95)
    if full > 0.005 then Glass.drawFillRim(shape, s, hue(glass), full, UP[feedFace]) end
    if Pieces.shapes and full > 0.3 then
        local bx, by = Style.dir(feedFace)
        stamp(-bx * s * 0.17, -by * s * 0.17, s, glass)
    end
    drawCap(feedFace, exit, s, light)
end

-- ── Blocks ───────────────────────────────────────────────────────────────────

-- What a tap makes of a block in the sandbox, and nowhere else: a steel plate. Plates side by side become one wall: the steel runs on, the groove
-- follows the outside of the whole shape, and only its outer corners have rivets.
--
-- joins says which of the eight cells around hold another block: 1 N, 2 E, 4 S, 8 W,
-- then the corners 16 NE, 32 SE, 64 SW, 128 NW.
local EDGE, GROOVE = 0.375, 0.275           -- how far out the steel and its groove are
local ROUNDING, BEND = 0.105, 0.05
local RIBBON = 0.075                        -- half as wide as the glow around a hot groove
local function has(joins, bit) return math.floor(joins / bit) % 2 == 1 end

local plates = {}
local function plate(joins)
    if plates[joins] then return plates[joins] end
    local pl = { grooves = {}, rivets = {}, bright = {}, shade = {}, seams = {} }
    local n, e, s, w = has(joins, 1), has(joins, 2), has(joins, 4), has(joins, 8)

    -- The steel, in upright strips. Its sheen repeats per cell, so it runs on unbroken.
    local vertices, map = {}, {}
    local function strip(x0, x1, top, bottom)
        for _, x in ipairs({ x0, x1 }) do
            local k = 0.80 + 0.13 * math.cos((x + 0.18) * 2 * math.pi) + 0.03 * math.cos(x * 38 * math.pi)
            for _, y in ipairs({ top(x), bottom(x) }) do
                vertices[#vertices + 1] = { x, y, 0, 0, 0.74 * k, 0.80 * k, 0.92 * k, 1 }
            end
        end
        local v = #vertices
        for _, i in ipairs({ v - 3, v - 2, v - 1, v - 2, v, v - 1 }) do map[#map + 1] = i end
    end
    -- How much a rounded corner takes off the edge at x
    local function bite(x)
        local open = (x < 0 and not w) or (x > 0 and not e)
        local d = EDGE - math.abs(x)
        if not open or d >= ROUNDING then return 0 end
        return ROUNDING - math.sqrt(math.max(0, ROUNDING ^ 2 - (ROUNDING - d) ^ 2))
    end
    local function top(x) return n and -0.5 or -EDGE + bite(x) end
    local function bottom(x) return s and 0.5 or EDGE - bite(x) end
    for i = 0, 29 do strip(-EDGE + EDGE * i / 15, -EDGE + EDGE * (i + 1) / 15, top, bottom) end
    if e then strip(EDGE, 0.5, function() return n and has(joins, 16) and -0.5 or -EDGE end, function() return s and has(joins, 32) and 0.5 or EDGE end) end
    if w then strip(-0.5, -EDGE, function() return n and has(joins, 128) and -0.5 or -EDGE end, function() return s and has(joins, 64) and 0.5 or EDGE end) end
    if love.graphics.newMesh then
        pl.mesh = love.graphics.newMesh(vertices, "triangles", "static")
        pl.mesh:setVertexMap(map)
    end

    -- Light catches upper edges and lower ones are in shade, all the way along a wall
    local function edges(list, y, joined, right, left)
        if not joined then
            list[#list + 1] = { w and -0.5 or -EDGE + ROUNDING * 0.8, y, e and 0.5 or EDGE - ROUNDING * 0.8, y }
        else
            if e and not has(joins, right) then list[#list + 1] = { EDGE, y, 0.5, y } end
            if w and not has(joins, left) then list[#list + 1] = { -0.5, y, -EDGE, y } end
        end
    end
    edges(pl.bright, -EDGE + 0.011, n, 16, 128)
    edges(pl.shade, EDGE - 0.017, s, 32, 64)
    if e then pl.seams[1] = { 0.5, n and has(joins, 16) and -0.5 or -EDGE, 0.5, s and has(joins, 32) and 0.5 or EDGE } end
    if s then pl.seams[#pl.seams + 1] = { w and has(joins, 64) and -0.5 or -EDGE, 0.5, e and has(joins, 32) and 0.5 or EDGE, 0.5 } end

    -- The groove: each side with the corner after it, going round clockwise. pl.ribbon is
    -- the same as a mesh wide enough for the glow around it, for the heat shader.
    local rv, rm = {}, {}
    for k = 0, 3 do
        local function turn(x, y)
            for _ = 1, k do x, y = -y, x end
            return x, y
        end
        local here, nxt, before = has(joins, 2 ^ k), has(joins, 2 ^ ((k + 1) % 4)), has(joins, 2 ^ ((k + 3) % 4))
        local pts = {}
        local function add(x, y)
            x, y = turn(x, y)
            pts[#pts + 1] = x
            pts[#pts + 1] = y
        end
        if not here then
            local from, to = before and -0.5 or -GROOVE + BEND, nxt and 0.5 or GROOVE - BEND
            for i = 0, 10 do add(from + (to - from) * i / 10, -GROOVE) end
            if not nxt then
                for i = 1, 4 do
                    local a = -math.pi / 2 + math.pi / 2 * i / 4
                    add(GROOVE - BEND + math.cos(a) * BEND, -GROOVE + BEND + math.sin(a) * BEND)
                end
                pl.rivets[#pl.rivets + 1] = { turn(GROOVE - 0.09, -GROOVE + 0.09) }
            end
        elseif nxt and not has(joins, 16 * 2 ^ k) then
            for i = 0, 4 do add(GROOVE, -0.5 + (0.5 - GROOVE) * i / 4) end
            for i = 1, 4 do add(GROOVE + (0.5 - GROOVE) * i / 4, -GROOVE) end
        end
        if #pts > 0 then pl.grooves[#pl.grooves + 1] = pts end
        local n = #pts / 2
        for i = 1, n do
            -- Square to the way the groove runs here, longer where it turns a sharp corner
            local p0, p1 = math.max(1, i - 1), math.min(n, i + 1)
            local ax, ay = pts[i * 2 - 1] - pts[p0 * 2 - 1], pts[i * 2] - pts[p0 * 2]
            local bx, by = pts[p1 * 2 - 1] - pts[i * 2 - 1], pts[p1 * 2] - pts[i * 2]
            local la, lb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
            if la == 0 then ax, ay, la = bx, by, lb end
            if lb == 0 then bx, by, lb = ax, ay, la end
            if i == n then              -- ends square, so that the next side fits on exactly
                if math.abs(ax) > math.abs(ay) then ax, ay = ax > 0 and 1 or -1, 0 else ax, ay = 0, ay > 0 and 1 or -1 end
                bx, by, la, lb = ax, ay, 1, 1
            end
            local nx, ny = -(ay / la + by / lb), ax / la + bx / lb
            local len = nx * nx + ny * ny
            nx, ny = nx * 2 / len * RIBBON, ny * 2 / len * RIBBON
            rv[#rv + 1] = { pts[i * 2 - 1] + nx, pts[i * 2] + ny, -1, 0, 1, 1, 1, 1 }
            rv[#rv + 1] = { pts[i * 2 - 1], pts[i * 2], 0, 0, 1, 1, 1, 1 }
            rv[#rv + 1] = { pts[i * 2 - 1] - nx, pts[i * 2] - ny, 1, 0, 1, 1, 1, 1 }
            if i > 1 then
                local q = #rv
                for _, m in ipairs({ q - 5, q - 4, q - 2, q - 4, q - 1, q - 2, q - 4, q - 3, q - 1, q - 3, q, q - 1 }) do rm[#rm + 1] = m end
            end
        end
    end
    if love.graphics.newMesh and #rv > 0 then
        pl.ribbon = love.graphics.newMesh(rv, "triangles", "static")
        pl.ribbon:setVertexMap(rm)
    end
    plates[joins] = pl
    return pl
end

local function strokes(list, c, a, width)
    Style.color(c, a)
    love.graphics.setLineWidth(width)
    for _, pts in ipairs(list) do love.graphics.line(pts) end
end

-- A block of frosted glass: it stops light, and glows in the colour of all the light hitting it,
-- brighter the more there is
-- scale: smaller than 1 while a finger is on it, and then its beams run on to the glass
local pane
local function block()
    if not pane then
        local pts = {}
        for i = 0, 95 do
            local a = i * math.pi / 48
            local x, y = math.cos(a), math.sin(a)
            local r = EDGE / (math.abs(x) ^ 7 + math.abs(y) ^ 7) ^ (1 / 7)
            pts[#pts + 1] = x * r
            pts[#pts + 1] = y * r
        end
        pane = Glass.new(pts, 0, 0)
    end
    return pane
end
local function drawPane(s, light, scale)
    block()
    local r, g, b = 0, 0, 0
    if light then
        for _, f in ipairs(FACES) do
            local beam = light.into[f]
            if beam then
                r, g, b = r + beam.r, g + beam.g, b + beam.b
                local dx, dy = Style.dir(f)
                if scale < 1 then run(-dx, -dy, -MEET / scale, -EDGE + 0.02, s, beam, light.flow, -1) end
            end
        end
    end
    local lit = 1 - math.exp(-2 * (r + g + b))       -- a faint flash should still show
    local c = Style.light(r, g, b)
    if lit > 0.01 then Style.glowSpot(0, 0, s * 0.85, c, 0.45 * lit) end
    Glass.drawBody(pane, s, light and Style.crystal_off or Style.crystal)
    if lit > 0.01 then
        local previous = Style.fade(lit)
        Glass.drawBody(pane, s, c, 1)
        Style.color(c, 0.55)
        love.graphics.rectangle("fill", -s * 0.29, -s * 0.29, s * 0.58, s * 0.58, s * 0.10, s * 0.10)
        Style.core(0, 0, s * 0.42, c, 0.75)
        Style.unfade(previous)
        Glass.drawShine(pane, s, c, 0.95)
        if Pieces.shapes and lit > 0.15 then stamp(0, 0, s * 1.3, { r = r, g = g, b = b }) end
    else
        Glass.drawShine(pane, s, nil, light and 0.55 or 0.95)
    end
end

-- What the heat shader is told, kept to be used again
local SPOTS, TINTS = {}, {}
for i = 1, 6 do SPOTS[i], TINTS[i] = { 0, 0, 0 }, { 0, 0, 0 } end

-- part: "body" or "light" to draw only that, so a wall's glow can go over all of it.
-- heat: where light lands on this block and the ones joined to it, { x, y, beam }
function DRAW.WALL(config, s, o)
    local light = o.light
    if config.look ~= "steel" then return drawPane(s, light, o.scale or 1) end
    local pl = plate(o.joins or 0)
    love.graphics.push()
    love.graphics.scale(s)
    if o.part ~= "light" then
        local dim = light ~= nil or o.part == "body"
        Style.color(dim and Style.steel_off or Style.white)
        if pl.mesh then
            love.graphics.draw(pl.mesh)
        else
            love.graphics.rectangle("fill", -EDGE, -EDGE, EDGE * 2, EDGE * 2, ROUNDING, ROUNDING)
        end
        strokes(pl.seams, Style.black, 0.28, 0.016)
        strokes(pl.bright, Style.white, dim and 0.35 or 0.75, 0.022)
        strokes(pl.shade, Style.black, 0.38, 0.034)
        strokes(pl.grooves, dim and Style.groove_off or Style.groove, 1, 0.034)
        for _, r in ipairs(pl.rivets) do
            Style.color(Style.black, 0.42)
            love.graphics.circle("fill", r[1] + 0.009, r[2] + 0.013, 0.054, 16)
            Style.color(dim and Style.backing or Style.silver)
            love.graphics.circle("fill", r[1], r[2], 0.047, 16)
            Style.color(Style.white, dim and 0.32 or 0.75)
            love.graphics.circle("fill", r[1] - 0.013, r[2] - 0.015, 0.016, 10)
        end
    end
    local heat = o.heat
    if o.part ~= "body" and light and heat and heat.n > 0 then
        -- The groove heats up, most where it is nearest to the light
        local shader = pl.ribbon and Shaders.get("heat")
        for i = 1, #SPOTS do
            local h, spot, tint = i <= heat.n and heat[i], SPOTS[i], TINTS[i]
            spot[3] = 0
            if h then
                local c = Style.hot(hue(h.beam))
                spot[1], spot[2], spot[3] = h.x, h.y, 0.30 + 0.70 * Style.beamAlpha(intensity(h.beam))
                tint[1], tint[2], tint[3] = c[1], c[2], c[3]
            end
        end
        if shader then
            local before = love.graphics.getShader()
            love.graphics.setShader(shader)
            shader:send("spots", unpack(SPOTS))
            shader:send("tints", unpack(TINTS))
            Style.color(Style.white)
            love.graphics.draw(pl.ribbon)
            love.graphics.setShader(before)
        else
            strokes(pl.grooves, TINTS[1], 0.6 * SPOTS[1][3], 0.040)
        end
    end
    love.graphics.pop()
    if o.part ~= "body" and light then
        for _, f in ipairs(FACES) do
            if light.into[f] then splash(f, s, light.into[f]) end
        end
    end
end

-- Expects alpha blending and smooth lines, which Renderer.draw sets once.
-- opts: alpha, scale, angle, glass { r, g, b } (see DRAW.BOOSTER),
--       light { into = {face->beam}, out = {face->beam}, flow = how far all swells have moved, or nil },
--       dim: how much there is to see of the piece itself, but not of the beams in it; joins, heat, part (see DRAW.WALL)
function Pieces.draw(objType, config, cx, cy, size, opts)
    opts = opts or NONE
    config = config or NONE
    love.graphics.push()
    love.graphics.translate(cx, cy)
    scaled, turned = opts.scale or 1, opts.angle or 0
    if scaled ~= 1 then love.graphics.scale(scaled) end
    local previous = Style.fade(opts.alpha or 1)
    bright, dimmed = Style.fade(opts.dim or 1), (opts.dim or 1) < 1
    if turned ~= 0 then love.graphics.rotate(turned) end
    if DRAW[objType] then DRAW[objType](config, size, opts) end
    Style.unfade(previous)
    love.graphics.pop()
end

-- The glass of a piece, see Glass.new; nil if it isn't made of any
function Pieces.shape(objType, config)
    if objType == "SOURCE" then return emitter(config.dir or "E")
    elseif objType == "ORB" then return orb(config)
    elseif objType == "PRISM" then return dome(config.inputFace or "W", select(2, Pieces.ports("PRISM", config)))
    elseif objType == "BOOSTER" then return tube(config.passFace, config.feedFace, config.exitFace)
    elseif objType == "WALL" then return block() end
end

-- A piece that light runs through once more, when a level is solved: all of its glass lights up in the color of
-- it, over what is there. k: how much, 0 to 1. The caller has set the blend mode to add
function Pieces.flare(objType, config, cx, cy, s, c, k)
    love.graphics.push()
    love.graphics.translate(cx, cy)
    if objType == "MIRROR" then
        -- Along its edge, which it has two of
        local way = (config.orient == "NW" or config.orient == "SE") and 1 or -1
        local h = s * 0.36
        Style.color(Style.hot(c), 0.9 * k)
        love.graphics.setLineWidth(s * 0.13)
        love.graphics.line(-h, h * way, h, -h * way)
        love.graphics.rotate(math.atan2(-way, 1))
        love.graphics.scale(1, 0.42)
        Style.glowDot(0, 0, s * 1.05, c, k)
    else
        local shape = Pieces.shape(objType, config)
        if shape and shape.body then
            Style.color(c, k)
            love.graphics.draw(shape.body, 0, 0, 0, s, s)
            love.graphics.draw(shape.glow, 0, 0, 0, s, s)
            Style.color(Style.hot(c), 0.8 * k)
            love.graphics.draw(shape.rim, 0, 0, 0, s, s)
        end
        Style.glowDot(0, 0, s * 0.62, c, 0.7 * k)
    end
    love.graphics.pop()
end

return Pieces
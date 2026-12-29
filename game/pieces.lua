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
-- Optical paths of beam_one in shaders.lua. Without shaders each is a straight strip.
-- LANDS: on the outside of a piece, where nothing narrows it. SINKS: as REST, but into a Block, which doesn't either
local AHEAD, LEFT, RIGHT, WELL, REST, POOL, SINKS, LANDS = 3, 4, 5, 6, 7, 9, 10, 900
-- rest: the color of the light that has come to rest where this one ends
local function run(dx, dy, t0, t1, s, beam, flow, from, lens, rest)
    hold()
    local fixed = scaled ~= 1 and (rest or lens == WELL)
    if fixed then
        love.graphics.push()
        love.graphics.scale(1 / scaled)
    elseif scaled ~= 1 then
        if from then t0 = t0 / scaled else t1 = t1 / scaled end
    end
    local previous = shining()
    Style.beam(0, 0, dx, dy, t0, t1, s, intensity(beam), hue(beam), flow, from, nil, nil, lens, rest, not from and 0 or nil, from and lens ~= LANDS and lens ~= SINKS and 0 or nil, scaled)
    Style.unfade(previous)
    if fixed then love.graphics.pop() end
    release()
end

-- Where the beam outside stops and the one inside a piece carries on, from the centre: coming in, and going
-- out. They must not overlap, or see-through beams show a band there.
local MEET, LEAVE = 0.38, 0.36
Pieces.LEAVE = LEAVE

-- How far the swells of a beam have moved in this piece. from: -1 for light coming in, which is
-- counted from the cell before
local function moved(light, beam, from) return light.flow and Style.flowAt(light.flow, beam, from) end

-- Light coming in at a face, as far as `reach` from the centre. flat: where the glass begins there, if it is further out than MEET, or gets
-- there as the piece bounces: its soft edge would be a dark line across the beam
local function beamIn(face, s, reach, light, lens, rest, flat)
    local beam = light and light.into[face]
    if beam then
        local dx, dy = Style.dir(face)
        run(-dx, -dy, -math.max(MEET, flat and (flat + 0.013) * scaled or 0), -reach, s, beam, moved(light, beam, -1), -1, lens, rest)
    end
    return beam
end

local function beamOut(face, s, from, light, lens)
    local beam = light and light.out[face]
    if beam then
        local dx, dy = Style.dir(face)
        run(dx, dy, from, LEAVE, s, beam, moved(light, beam), nil, lens)
    end
    return beam
end

local ANGLE = { E = 0, S = math.pi / 2, W = math.pi, N = -math.pi / 2 }

-- Light leaves here: the glass itself is drawn out into a point, and this is the colour
-- in the end of it. Drawn inside the body, under its reflections.
-- An Orb is larger, nearly as large as a Block, for one has to see in it how colors become one: its flat sides are at flat, and half of one of
-- them is half; on a side with a point the glass is at shoulder without it; round: where its corners are
local TIP, SLOPE = 0.510, math.rad(34)
local ORB = { flat = 0.360, half = 0.205, shoulder = 0.312, round = 0.425, tip = 0.490, slope = math.rad(43) }
local DROP_SLOPE = 0.525                    -- a light narrows more gently
local tips
-- kind: nil, "drop" for a light, "orb", or "prism", whose colours reach further in
local function tip(face, s, light, c, a, kind)
    tips = tips or { any = Glass.tip(TIP, math.tan(SLOPE)), orb = Glass.tip(ORB.tip, math.tan(ORB.slope), 0.95), drop = Glass.tip(TIP, DROP_SLOPE),
                     long = Glass.tip(TIP, math.tan(SLOPE), 1.30) }
    local dx, dy = Style.dir(face)
    local beam = light and light.out[face]
    if c then Style.color(c, a) else ink(light, beam, beam and 0.25 + 0.75 * Style.beamAlpha(intensity(beam))) end
    local t = tips[kind or "any"]
    if not t then
        Style.arrow(dx * s * 0.48, dy * s * 0.48, dx, dy, s * 0.2, s * 0.14)
        return
    end
    love.graphics.draw(t.colour, 0, 0, ANGLE[face], s, s)
    Style.color(Style.black, beam and 0.12 or 0.24)
    love.graphics.draw(t.shade, 0, 0, ANGLE[face], s, (dx - dy > 0) and s or -s)
end

-- ── Glass bodies ─────────────────────────────────────────────────────────────

-- Where a ray from a shape's centre leaves it, given how far off each of its edges is
-- in that direction. Going a little short near a corner rounds it off.
local function nearest(sum) return sum ^ (-1 / 14) end
local function edge(distance) return distance ^ -14 end

-- A round body, drawn out into a point for each face in outs and then cut flat where
-- light goes in. cuts: how far from the centre each flat side is
-- neck: a face where the glass goes on as a straight neck, up to NECK_TOP. own: points of its own, and how far out its body is there, see ORB
local POINT = { tip = TIP, slope = SLOPE }
local NECK_TOP, NECK_HALF = 0.440, 0.150
local function build(round, cuts, outs, neck, own)
    local pts, plain, point = {}, {}, own or POINT
    local tip, slope, soft = point.tip, point.slope, own and 13 or 20
    for i = 0, 119 do
        local a = i * math.pi / 60
        local x, y = math.cos(a), math.sin(a)
        local bare = edge(round)                      -- the body without its points
        for _, f in ipairs(own and outs or NONE) do
            local dx, dy = Style.dir(f)
            local c = x * dx + y * dy
            if c > 0.01 then bare = bare + edge(own.shoulder / c) end
        end
        local r = nearest(bare)
        for _, f in ipairs(outs) do
            local dx, dy = Style.dir(f)
            local c = x * dx + y * dy
            if c > math.sin(slope) then
                local side = tip * math.sin(slope) / math.sin(math.acos(math.min(1, c)) + slope)
                -- The longer of the two, with a soft joint between them
                r = (r ^ soft + nearest(edge(side) + edge(tip - 0.01)) ^ soft) ^ (1 / soft)
            end
        end
        local flat = 0
        for f, cut in pairs(cuts) do
            local dx, dy = Style.dir(f)
            local c = x * dx + y * dy
            if c > 0.01 then flat = flat + edge(cut / c) end
        end
        r = nearest(edge(r) + flat)
        if neck then
            local dx, dy = Style.dir(neck)
            local c = x * dx + y * dy
            if c > 0.3 then
                local up = nearest(edge(NECK_TOP / c) + edge(NECK_HALF / math.max(0.001, math.sqrt(math.max(0, 1 - c * c)))))
                r = (r ^ 24 + up ^ 24) ^ (1 / 24)
            end
        end
        local body = nearest(bare + flat)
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
local orbs, flasks, domes = {}, {}, {}

local function orb(config)
    local mask = 0
    for _, f in ipairs(config.outputs or NONE) do mask = mask + BIT[f] end
    if not orbs[mask] then
        local cuts = {}
        for _, f in ipairs(Objects.orbInputs(config)) do cuts[f] = ORB.flat end
        orbs[mask] = build(ORB.round, cuts, config.outputs or NONE, nil, ORB)
        orbs[mask].pointed = ORB.shoulder + 0.02
    end
    return orbs[mask]
end

local function flask(pass, feed, exit)
    local key = BIT[pass] * 16 + BIT[feed]
    flasks[key] = flasks[key] or build(ROUND, { [pass] = CUT }, { exit }, feed)
    return flasks[key]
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

-- What is held in a piece, and the side opposite the incoming light. Two
-- equally strong beams from opposite sides leave no one brightest edge.
local ALL = {}
local function held(light, faces)
    if not light then return end
    local x, y = 0, 0
    ALL.r, ALL.g, ALL.b = 0, 0, 0
    for _, f in ipairs(faces) do
        local b = light.into[f]
        if b then
            local dx, dy = Style.dir(f)
            local i = intensity(b)
            x, y = x - dx * i, y - dy * i
            ALL.r, ALL.g, ALL.b = ALL.r + b.r, ALL.g + b.g, ALL.b + b.b
        end
    end
    local total = intensity(ALL)
    if total > 0 then return ALL, x / total, y / total end
end

local function body(shape, s, light, beam, dx, dy)
    if beam then
        Glass.drawBody(shape, s, hue(beam), 0.45 + 0.40 * math.min(1, intensity(beam)), dx, dy)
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
-- c: another color, where only a part of it is seen there. rest, much: the color that rests in the glass and how full that is: it goes up to every edge
local function facet(face, s, at, half, light, c, rest, much)
    local dx, dy = Style.dir(face)
    local beam = light and light.into[face]
    if beam then Style.tint(c or hue(beam), 0.24, 0.45 + 0.35 * Style.beamAlpha(intensity(beam)))
    elseif rest and light then
        local a, k = Style.asleep, 0.85 * much
        Style.rgb(a[1] + (0.24 + 0.76 * rest[1] - a[1]) * k, a[2] + (0.24 + 0.76 * rest[2] - a[2]) * k, a[3] + (0.24 + 0.76 * rest[3] - a[3]) * k, 0.72)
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
end

-- Light landing on steel, which doesn't let it through: the spot it hits glows hottest
local function splash(face, s, beam)
    local dx, dy = Style.dir(face)
    local c, strength = hue(beam), 0.55 + 0.40 * math.min(1, intensity(beam))
    Style.glowSpot(dx * s * 0.31, dy * s * 0.31, s * 0.46, c, strength * 0.75)
    Style.core(dx * s * 0.375, dy * s * 0.375, s * 0.24, c, strength)
end

-- Light that is turned away: it lands where glass takes none in, on a round side or on a point, or the light that rests in a Boost doesn't
-- carry it along. It never just ends, and it is never a solid thing: brightest where it lands, coming from (dx, dy), it runs thin along the
-- outline of the glass to both sides and is gone.
-- How far it goes to each side, in cells; how far it stands off the glass, there and beside it; how strong it is. A shape can have its own,
-- as `turned`. At the mouth of a Boost it tells the player something. Around a Light it must never look as if that shone in this color
local TURNED_AWAY = { long = 0.80, wide = 0.23, thin = 0.16, much = 0.95 }
local ON_A_LIGHT = { long = 0.42, wide = 0.19, thin = 0.11, much = 0.75 }
local function crescent(pts, dx, dy, look)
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
    -- s: how far it has come from where the light lands; long: how far it goes on that side
    local function add(i, s, long)
        local px, py = at(i)
        local ax, ay = at(i - 1)
        local bx, by = at(i + 1)
        local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
        local nx, ny = (by - ay) / len, (ax - bx) / len           -- away from the glass
        local ends = math.max(0, math.min(1, (long - s) / 0.17))
        local k = (1 - math.min(1, s / look.long) ^ 1.8) ^ 1.6 * ends * ends * (3 - 2 * ends)
        local beside = math.min(1, math.abs(px * dy - py * dx) / 0.11)           -- the beam itself keeps its color up to the glass
        k = k * (0.30 + 0.70 * beside * beside * (3 - 2 * beside))
        local wide = (look.thin + (look.wide - look.thin) * math.exp(-(s / 0.17) ^ 2)) * (0.35 + 0.65 * k)
        for _, row in ipairs({ { -0.040, 0 }, { -0.010, 0.85 }, { 0.016, 1 }, { 0.016 + 0.30 * wide, 0.74 }, { 0.016 + 0.62 * wide, 0.30 }, { 0.016 + wide, 0 } }) do
            vertices[#vertices + 1] = { px + nx * row[1], py + ny * row[1], 0, 0, 1, 1, 1, row[2] * k }
        end
        local v = #vertices
        if v > 6 then
            for q = v - 11, v - 7 do for _, m in ipairs({ q, q + 1, q + 6, q + 1, q + 7, q + 6 }) do map[#map + 1] = m end end
        end
    end
    -- To both sides as far as it goes, but not into a corner, as at the neck of a Boost: it would lie over itself there
    local function reach(step)
        local i, long, corner, wx, wy = nearest, 0, 0, nil, nil
        while long < look.long do
            local ax, ay = at(i)
            local bx, by = at(i + step)
            local vx, vy = bx - ax, by - ay
            local turn = wx and step * math.atan2(wx * vy - wy * vx, wx * vx + wy * vy) or 0
            corner = corner - math.min(0, turn)
            if corner > 0.5 then break end
            i, long, wx, wy = i + step, long + math.sqrt(vx * vx + vy * vy), vx, vy
        end
        return i, long
    end
    local from, before = reach(-1)
    local to, after = reach(1)
    local u = -before
    for i = from, to do
        local ax, ay = at(i)
        local bx, by = at(i + 1)
        add(i, math.abs(u), u < 0 and before or after)
        u = u + math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
    end
    local mesh = love.graphics.newMesh(vertices, "triangles", "static")
    mesh:setVertexMap(map)
    return mesh
end

-- On the outline of a shape, { pts }, around the origin. face: the side the light comes from.
-- Goes under the shape
function Pieces.lose(shape, face, s, beam)
    local mesh = Pieces.outside(shape, face)
    if not mesh then return end
    Style.color(hue(beam), (shape.turned or TURNED_AWAY).much * Style.beamAlpha(intensity(beam)))
    love.graphics.draw(mesh, 0, 0, 0, s, s)
end
function Pieces.outside(shape, face)
    shape.lost = shape.lost or {}
    local dx, dy = Style.dir(face)
    if shape.lost[face] == nil then shape.lost[face] = crescent(shape.pts, dx, dy, shape.turned or TURNED_AWAY) end
    return shape.lost[face]
end

-- The same outside in six numbers, for the motes that run along it (energy.lua): how far from the middle light lands, how far it is flat to
-- the sides there, and for the left and the right side which way it goes on from there (0: straight aside, more: away from the light)
-- and how much it bends
function Pieces.along(shape, face)
    shape.along = shape.along or {}
    local out = shape.along[face]
    if out then return out end
    local pts, dx, dy = shape.pts, Style.dir(face)
    local n, start, best = #pts / 2, 1, math.huge
    local function at(i)
        i = (i - 1) % n * 2
        local x, y = pts[i + 1], pts[i + 2]
        return x * dx + y * dy, x * dy - y * dx           -- towards the light, and aside
    end
    for i = 1, n do
        local far, off = at(i)
        if far > 0 and math.abs(off) < best then start, best = i, math.abs(off) end
    end
    out = { (at(start)), 1 }
    local sides = {}
    for side = 1, 2 do                                      -- which way it goes, from point to point
        local step, list, s = side == 1 and 1 or -1, {}, 0
        local i, far, off = start, at(start)
        while s < 0.46 do
            local f, o = at(i + step)
            local len = math.sqrt((f - far) ^ 2 + (o - off) ^ 2)
            list[#list + 1] = { s + len / 2, math.atan2(far - f, math.abs(o) - math.abs(off)) }
            i, far, off, s = i + step, f, o, s + len
        end
        sides[side] = list
        local flat = 0
        for _, p in ipairs(list) do if math.abs(p[2]) < 0.06 then flat = p[1] else break end end
        out[2] = math.min(out[2], flat)
    end
    for side, list in ipairs(sides) do                      -- the line through the rest
        local count, sx, sy, sxx, sxy = 0, 0, 0, 0, 0
        for _, p in ipairs(list) do
            local x = p[1] - out[2]
            if x > 0.02 then count, sx, sy, sxx, sxy = count + 1, sx + x, sy + p[2], sxx + x * x, sxy + x * p[2] end
        end
        local bend = (count * sxy - sx * sy) / (count * sxx - sx * sx)
        out[side * 2 + 1], out[side * 2 + 2] = (sy - bend * sx) / count, bend
    end
    -- The left side is the one that side = (-y, x) of the way to the light points to
    local _, off = at(start + 3)
    if off < 0 then out[3], out[4], out[5], out[6] = out[5], out[6], out[3], out[4] end
    shape.along[face] = out
    return out
end

local function lost(shape, face, s, light)
    local beam = light and light.into[face]
    if not beam then return end
    beamIn(face, s, 0.20, light, LANDS)             -- all the way to the glass, which is further in at a round side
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
    if not emitters[face] then
        emitters[face] = hull(face, BACK, BALL, NOSE_AT, NOSE)
        emitters[face].turned = ON_A_LIGHT
    end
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

-- The same pool seen backwards: from the back of the bulb towards the beam. Also in the tray and without shaders.
local well
function Pieces.well()
    if well == nil then
        well = Glass.plume({ { -0.41, 0.08, 0 }, { -0.32, 0.20, 0.45 }, { -0.19, 0.26, 0.77 }, { -0.04, 0.24, 0.90 },
            { 0.12, 0.17, 0.94 }, { 0.24, 0.125, 1 }, { 0.36, 0.068, 1, 0.7 }, { 0.44, 0.025, 0.6 } }) or false
    end
    return well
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
    Glass.drawBody(emitters[face], s, c, 0.75, o.light and -dx, -dy)
    if Pieces.well() then
        local previous = shining()
        Style.tint(c, 0.11, Pieces.shapes and 0.26 or 0.95)
        love.graphics.draw(well, 0, 0, ANGLE[face], s, s)
        Style.unfade(previous)
    end
    beamOut(face, s, Style.meetingMoves() and -0.13 or 0.12, o.light, WELL)
    if Pieces.shapes and #ch == 1 and not ("RGB"):find(ch, 1, true) then
        local all = Objects.LIGHTS[ch]
        stamp(-dx * s * 0.10, -dy * s * 0.10, s, { r = all[1], g = all[2], b = all[3] }, dx, dy)
    elseif Pieces.shapes then
        Style.color(c)
        Style.symbol(ch, -dx * s * 0.13, -dy * s * 0.13, s * 0.155, "fill", dx, dy)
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

-- One color: it flows straight on or round one bend, and parts to several points, side by side
local outgoing = {}
local INDEX = { N = 1, E = 2, S = 3, W = 4 }
local function river(s, light, ins, outs)
    for i = 1, 4 do outgoing[i] = 0 end
    for _, f in ipairs(outs) do if light.out[f] then outgoing[INDEX[f]] = intensity(light.out[f]) end end
    local previous = shining()
    hold()
    for _, from in ipairs(ins) do
        local beam = light.into[from]
        for _, f in ipairs(outs) do
            local out = light.out[f]
            if beam and out then
                local dx, dy = Style.dir(f)
                local bend, start, split = Style.riverPath(INDEX[from], INDEX[f], outgoing)
                Style.river(dx, dy, -MEET / scaled, LEAVE / scaled, s, intensity(beam), hue(beam), intensity(out), hue(out),
                    moved(light, beam, -1), moved(light, out), bend, start, split)
            end
        end
    end
    release()
    Style.unfade(previous)
    if not Style.meetingMoves() then
        for _, f in ipairs(outs) do beamOut(f, s, 0.16, light) end
    end
end

-- Two or more colors: they lie over each other and are the new one there, see the mix shader. Drawn at once, however many there are.
-- Plainer, without that shader: each color opens at its side, and the new one begins in the middle, over them
local opens, born
local function combinePlainly(s, light, ins, outs)
    if opens == nil then
        opens = Glass.plume({ { -0.38, 0.11, 0.9 }, { -0.28, 0.19, 1 }, { -0.14, 0.28, 0.9 }, { 0, 0.31, 0.7 }, { 0.18, 0.28, 0 } }) or false
        born = Glass.plume({ { -0.22, 0.20, 0 }, { -0.08, 0.27, 0.85 }, { 0.08, 0.28, 1 }, { 0.22, 0.24, 1, 1.0 }, { 0.34, 0.155, 1, 0.2 } }) or false
    end
    local previous = shining()
    for _, f in ipairs(ins) do
        local beam = beamIn(f, s, opens and 0.30 or 0, light)
        if beam then
            ink(light, beam, 0.85 * Style.beamAlpha(intensity(beam)))
            if opens then love.graphics.draw(opens, 0, 0, ANGLE[Style.opposite(f)], s, s * Style.plume(intensity(beam)) / 0.13) end
        end
    end
    for _, f in ipairs(outs) do
        local beam = light.out[f]
        if beam then
            local I = intensity(beam)
            local wide = Style.beamWidth(I)
            ink(light, beam, Style.beamAlpha(I))
            -- About as wide at the point as the beam that leaves
            if born then love.graphics.draw(born, 0, 0, ANGLE[f], s, s * math.min(1, wide / 0.24, ((wide / 2 - Style.throat(wide / 2, 0, true)) / 0.155) ^ 0.5)) end
            beamOut(f, s, born and 0.34 or 0, light)          -- it goes on where that ends: one sees through a faint one, so never both
        end
    end
    Style.unfade(previous)
end
-- However large the piece is drawn, its light is as wide as the beams outside where it meets them, and reaches them; and never less far than its glass
local FLAT = {}
local function combine(s, light, ins, outs)
    local out, last, least, most = nil, nil, math.huge, 0
    for _, f in ipairs(ins) do
        local b = light.into[f]
        local top = b and math.max(b.r, b.g, b.b) or 0
        if top > 0 then least, most = math.min(least, top), math.max(most, top) end
    end
    local times = math.min(1 / least, 1000 / most)             -- the faintest is 1, or what a phone can tell from nothing would be too much for its color
    for i = 1, 4 do FLAT[i] = 1 / ORB.flat end
    for _, f in ipairs(outs) do FLAT[INDEX[f]] = 1 / ORB.shoulder; if light.out[f] then out, last = light.out[f], f end end
    local O = intensity(out) * math.exp(-0.15 * LEAVE)
    for _, f in ipairs(ins) do
        local beam = light.into[f]
        if beam then
            local ax, ay = Style.dir(f)
            local I = intensity(beam) * math.exp(-0.15 * (1 - MEET))
            local half = Style.edgeOf(I, moved(light, beam, -1), -MEET) / scaled
            for _, g in ipairs(outs) do
                local leaving = light.out[g]
                if leaving then
                    local bx, by = Style.dir(g)
                    Style.way(ax, ay, bx, by, half, Style.edgeOf(O, moved(light, leaving), LEAVE) / scaled, I, beam, g == last, times)
                end
            end
        end
    end
    local previous = shining()
    hold()
    Style.combine(math.max(MEET / scaled, ORB.flat + 0.008), s, hue(out), O, FLAT, light.flow, LEAVE / math.min(1, scaled))
    release()
    Style.unfade(previous)
end

-- Where light pours in now. Once it stops, no side is brighter than another.
local POURS, SOURCES = {}, { {}, {}, {}, {} }
local function pours(light, neck, through, block)
    local most = 0                       -- the brightest is 1, however strong or faint all of it is
    for _, face in ipairs(FACES) do
        local beam = light and not through and (not neck or face == neck) and light.into[face]
        if beam then most = math.max(most, intensity(beam)) end
    end
    for i, face in ipairs(FACES) do
        local beam = light and (not neck or face == neck) and light.into[face]
        POURS[i] = beam and Style.beamAlpha(intensity(beam)) or 0
        if not through then
            local src = SOURCES[i]
            if beam then
                src[1], src[2], src[3] = beam.r / most, beam.g / most, beam.b / most
                src[4] = Style.edgeOf(intensity(beam) * math.exp(-0.15 * (1 - MEET)), moved(light, beam, -1), -MEET, block) / scaled
            else src[1], src[2], src[3], src[4] = 0, 0, 0, 0 end
        end
    end
    return POURS, not through and SOURCES
end

-- Light that found no way out rests in the glass: { r, g, b }, 1 in all being full. The board remembers it for each piece and lets it
-- fade, see renderer.lua. Without a board it is as full as the light that comes in would make it
local RESTS = {}
local function resting(o, all)
    if o.rest or not all then return o.rest end
    local I = intensity(all)
    local k = math.min(1, I * Objects.Rules.FILL / Objects.Rules.FADE) / I
    RESTS.r, RESTS.g, RESTS.b = all.r * k, all.g * k, all.b * k
    return RESTS
end
-- The glass of a Block, or of a mixer without a way out, aglow with what rests in it. Returns that color, if there is any
local function glow(shape, s, light, rest, block)
    local full = rest and math.min(1, intensity(rest)) or 0
    local much = full * full * (3 - 2 * full)
    Glass.drawBody(shape, s, light and Style.crystal_off or Style.crystal)
    if full <= 0 then return nil, 0 end
    local previous = shining()
    Glass.drawFill(shape, s, hue(rest), full, nil, pours(light, nil, nil, block))
    Style.unfade(previous)
    return hue(rest), much
end
-- The shapes of it, as long as in a Boost
local function stampRest(s, o, all)
    local rest = all or o.rest and intensity(o.rest) > 0.3 and o.rest
    if rest and Pieces.shapes then stamp(0, 0, s, rest) end
end
local function glint(shape, s, light, c, much)
    Glass.drawShine(shape, s, c, (light and 0.55 or 0.95) + (light and 0.40 or 0) * much, much)
end

function DRAW.ORB(config, s, o)
    local outs, ins, light, lit = config.outputs or NONE, Objects.orbInputs(config), o.light, nil
    local shape = orb(config)
    for _, f in ipairs(outs) do
        lit = lit or light and light.out[f]
        lost(shape, f, s, light)
    end
    local all, dx, dy = held(light, ins)
    local c, much
    if lit then body(shape, s, light, lit, dx, dy) else c, much = glow(shape, s, light, resting(o, all)) end
    for _, f in ipairs(ins) do facet(f, s, ORB.flat, ORB.half, light, nil, c, much) end
    local colors = 0
    for _, f in ipairs(ins) do if light and light.into[f] then colors = colors + 1 end end
    if lit and colors > 1 then (Style.combines() and combine or combinePlainly)(s, light, ins, outs)
    elseif lit then river(s, light, ins, outs)
    elseif c then for _, f in ipairs(ins) do beamIn(f, s, -0.04 * scaled, light, POOL, c, ORB.flat) end end
    for _, f in ipairs(outs) do tip(f, s, light, nil, nil, "orb") end
    if lit then return shine(shape, s, light, lit) end
    glint(shape, s, light, c, much)
    stampRest(s * 1.25, o, all)                                          -- no beam that leaves could show them
end

-- Half a disc of glass with its flat side to the light. The beam parts at
-- the bevel. Each colour bends to its own point, over a fan of that colour
-- caught in the glass. No colour, no fan.
local SPREAD = 1.42
local fans = {}
local function lobe(centre)
    return function(t)
        -- Dies away before it reaches the flat side
        local fade = 0.5 + 0.5 * math.cos(math.max(0, (math.abs(t) - 0.65) / 0.35) * math.pi)
        if t * centre > 0 and math.abs(t) > math.abs(centre) then return fade end
        local d = math.min(1, math.abs(t - centre) / 0.55)
        return (0.5 + 0.5 * math.cos(d * math.pi)) * fade
    end
end

-- i: 1 for the color to the left, 2 for the one straight ahead, 3 to the right
local function fan(i)
    if fans[i] == nil then fans[i] = Glass.fan(-DOME_X, across, SPREAD, lobe((i - 2) * 0.68)) or false end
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
    for _, out in ipairs(PRISM_OUT) do
        lost(shape, config[out[2]], s, light)
    end
    Glass.drawBody(shape, s, beam and Style.crystal_lit or light and Style.crystal_off or Style.crystal)
    facet(face, s, DOME_X, DOME_HALF, light)
    if beam then
        -- Pour over the bevel into the fans, before the colors part towards their points.
        beamIn(face, s, 0.085, light, REST, hue(beam))
        local previous = shining()
        for _, out in ipairs(PRISM_OUT) do
            local f = config[out[2]]
            local got = light.out[f]
            local i = f == ahead and 2 or f == Style.left(ahead) and 1 or 3
            local opens = got and fan(i)
            if opens then
                Style.color(hue(got), 0.78 * math.min(1, 0.5 + intensity(got)))
                love.graphics.draw(opens, 0, 0, ANGLE[ahead], s, s)
            end
        end
        for _, out in ipairs(PRISM_OUT) do
            local f = config[out[2]]
            beamOut(f, s, f == ahead and -0.13 or 0, light, f == ahead and AHEAD or f == Style.left(ahead) and LEFT or RIGHT)
        end
        Style.unfade(previous)
    end
    for _, out in ipairs(PRISM_OUT) do
        local f = config[out[2]]
        -- On the board a colour that isn't in the light is only hinted at, so you can still
        -- see which way it would go
        local got = light and light.out[f]
        local a = not light and 1 or got and 0.35 + 0.65 * Style.beamAlpha(intensity(got)) or 0.30
        if light and not got then tip(f, s, light, Style.asleep, 0.45, "long") end
        tip(f, s, light, Style[out[1]], a, "long")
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

-- Light from the neck comes to rest in the whole belly, short of the point. Light from the flat side opens in it and gathers
-- again to leave. What the two have in common gets stronger; the rest is turned away at the mouth, in its own color.
-- glass: how full it is of each colour, 1 in all being full
local TURNED = {}

function DRAW.BOOSTER(config, s, o)
    local light, glass = o.light, o.glass
    local pass, feedFace, exit = config.passFace or "W", config.feedFace or "N", config.exitFace or "E"
    local dx, dy = Style.dir(exit)
    local out, arriving, feeding = light and light.out[exit], light and light.into[pass], light and light.into[feedFace]
    local full = glass and math.min(1, intensity(glass)) or 0
    local shape = flask(pass, feedFace, exit)
    lost(shape, exit, s, light)
    lost(shape, Style.opposite(feedFace), s, light)
    local held, stays, much = 0, nil, 0
    if full > 0.005 and arriving then
        held = select(2, Power.work(glass, arriving.r, arriving.g, arriving.b))
        if held > 0.02 then
            TURNED.r, TURNED.g, TURNED.b = Power.heldBack(glass, arriving.r, arriving.g, arriving.b)
            stays = hue(TURNED)
        end
    end
    Glass.drawBody(shape, s, light and Style.crystal_off or Style.crystal)
    local rest = full > 0.005 and hue(glass)
    if rest then
        local previous = shining()
        Glass.drawFill(shape, s, rest, full, exit, pours(light, feedFace, out))
        Style.unfade(previous)
    end
    much = full * full * (3 - 2 * full)
    facet(feedFace, s, NECK_TOP, NECK_HALF - 0.012, light, nil, rest, much)
    facet(pass, s, CUT, CUT_HALF, light, stays, rest, much)
    if feeding or arriving then
        hold()
        -- The beams keep their width even while the glass bounces.
        if scaled ~= 1 then love.graphics.push(); love.graphics.scale(1 / scaled) end
        local previous = shining()
        if feeding then
            local ux, uy = Style.dir(feedFace)
            Style.beam(0, 0, -ux, -uy, -math.max(MEET, NECK_TOP * scaled), -0.03, s, intensity(feeding), hue(feeding), moved(light, feeding, -1), -1, nil, nil, out and REST or POOL, rest or hue(feeding), nil, 0, scaled)
        end
        if arriving then
            Style.beamThrough(dx, dy, -MEET, LEAVE, s, intensity(arriving), hue(arriving), out and intensity(out) or 0, out and hue(out), moved(light, arriving, -1), held, scaled, out and moved(light, out))
        end
        Style.unfade(previous)
        if scaled ~= 1 then love.graphics.pop() end
        release()
        if stays then Pieces.lose(shape, pass, s, TURNED) end       -- over the glass: its edge shines with it
    end
    tip(exit, s, light, nil, nil, out and "long")
    if out then Glass.drawShine(shape, s, rest or hue(out), 0.85)
    else glint(shape, s, light, rest, much) end
    if Pieces.shapes and full > 0.3 then
        local bx, by = Style.dir(feedFace)
        stamp(-bx * s * 0.17, -by * s * 0.17, s, glass)
    end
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

-- A block of glass: light finds no way out of it and comes to rest, and all of it glows in the color of what lands on it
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
local function drawPane(s, o)
    block()
    local light = o.light
    local all = held(light, FACES)
    local c, much = glow(pane, s, light, resting(o, all), true)
    if c then for _, f in ipairs(FACES) do beamIn(f, s, -0.04 * scaled, light, SINKS, c, EDGE) end end
    glint(pane, s, light, c, much)
    stampRest(s * 1.3, o, all)
end

-- What the heat shader is told, kept to be used again
local SPOTS, TINTS = {}, {}
for i = 1, 6 do SPOTS[i], TINTS[i] = { 0, 0, 0 }, { 0, 0, 0 } end

-- part: "body" or "light" to draw only that, so a wall's glow can go over all of it.
-- heat: where light lands on this block and the ones joined to it, { x, y, beam }
function DRAW.WALL(config, s, o)
    local light = o.light
    if config.look ~= "steel" then return drawPane(s, o) end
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
-- opts: alpha, scale, angle, glass { r, g, b } (see DRAW.BOOSTER), rest { r, g, b } (see resting),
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
    elseif objType == "BOOSTER" then return flask(config.passFace, config.feedFace, config.exitFace)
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

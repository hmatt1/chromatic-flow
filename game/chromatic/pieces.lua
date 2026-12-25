-- How each Chromatic Flow piece is drawn and described. The board, the tray, the
-- dragged piece and the inspector all use this, so a piece looks the same everywhere.
--
-- Each piece is a small optical toy on a disc of smoked glass. Ports are the shared
-- vocabulary: a solid dart is where light leaves, an open arrow is where it goes in.
--
-- On the board, pieces carry the light that is really in them (opts.light): unlit
-- parts are grey, and lit ones take the colour of their beam. In the tray and the
-- inspector there is no light, so the whole piece is drawn in white.

local Style = require "game.chromatic.style"

local Pieces = {}

Pieces.INFO = {
    SOURCE   = { label = "Light",  name = "Light",    text = "Shines one color, one way" },
    MIRROR   = { label = "Mirror", name = "Mirror",   text = "Turns light around a corner" },
    SPLITTER = { label = "Split",  name = "Splitter", text = "Shares light between its arrows" },
    PRISM    = { label = "Prism",  name = "Prism",    text = "Separates red, green and blue" },
    COMBINER = { label = "Mix",    name = "Mixer",    text = "Blends two equal beams into one" },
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
        local o = config.orient or "NW"
        local faces = { o:sub(1, 1), o:sub(2, 2) }
        return faces, faces
    elseif objType == "SPLITTER" then
        local out, ins = config.outputs or {}, {}
        for _, f in ipairs(FACES) do
            local isOut = false
            for _, o in ipairs(out) do if o == f then isOut = true end end
            if not isOut then ins[#ins + 1] = f end
        end
        return ins, out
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
-- centre. Matches the beam outside, moving pulse included, so it reads as one.
local function run(dx, dy, t0, t1, s, beam, flow)
    local I = intensity(beam)
    local w, a = s * Style.beamWidth(I), Style.beamAlpha(I)
    Style.color(hue(beam), a)
    love.graphics.setLineWidth(w)
    love.graphics.line(dx * t0 * s, dy * t0 * s, dx * t1 * s, dy * t1 * s)
    local u0, u1 = math.max(t0, flow - 0.63), math.min(t1, flow - 0.37)
    if u1 > u0 then
        Style.color(Style.white, 0.6 * a)
        love.graphics.setLineWidth(w * 0.45)
        love.graphics.line(dx * u0 * s, dy * u0 * s, dx * u1 * s, dy * u1 * s)
    end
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

-- An open arrow with its tip at distance tip along (dx, dy)
local function vee(dx, dy, tip, depth, half, width)
    local x, y = dx * (tip - depth), dy * (tip - depth)
    love.graphics.setLineWidth(width)
    love.graphics.line(x - dy * half, y + dx * half, dx * tip, dy * tip, x + dy * half, y - dx * half)
end

-- Light goes in here. need: 0..1 while the piece is waiting for light on this side.
-- Lit, it is nearly white so it stands out on the coloured beam running through it.
local function inlet(face, s, need, light)
    local dx, dy = Style.dir(face)
    local beam = light and light.into[face]
    if need and need > 0 then
        Style.color(Style.warn, 0.6 + 0.4 * need)
        love.graphics.circle("fill", dx * s * 0.445, dy * s * 0.445, s * 0.05)
    elseif beam then
        Style.tint(hue(beam), 0.75)
    else
        Style.color(light and Style.asleep or Style.silver)
    end
    vee(-dx, -dy, -s * 0.305, s * 0.075, s * 0.145, s * 0.08)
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

-- A silver blade with a solid back. No disc: the reflecting corner stays open so
-- the light can be seen bouncing, which replaces the drawn path.
function DRAW.MIRROR(config, s, o)
    local orient, light = config.orient or "NW", o.light
    local fa, fb = orient:sub(1, 1), orient:sub(2, 2)
    local ax, ay = Style.dir(fa)
    local bx, by = Style.dir(fb)
    local nx, ny = ax + bx, ay + by           -- towards the reflecting corner
    local h, c = s * 0.37, s * 0.13
    local beam = light and (light.out[fa] or light.out[fb])
    Style.color(Style.tile)
    love.graphics.polygon("fill", nx * h, -ny * h, -nx * h, ny * h, -nx * h, -ny * h + ny * c, -nx * h + nx * c, -ny * h)
    Style.color(Style.backing)
    love.graphics.setLineWidth(math.max(1, s * 0.04))
    love.graphics.line(nx * h, -ny * h, -nx * h + nx * c, -ny * h, -nx * h, -ny * h + ny * c, -nx * h, ny * h)
    if light then
        local back = Style.opposite(fa)
        if light.into[back] then splash(back, s, light.into[back]) end
        back = Style.opposite(fb)
        if light.into[back] then splash(back, s, light.into[back]) end
    end
    if not beam then
        Style.color(light and Style.asleep or Style.silver, 0.9)
        love.graphics.setLineWidth(s * 0.06)
        love.graphics.line(ax * s * 0.40, ay * s * 0.40, 0, 0, bx * s * 0.40, by * s * 0.40)
        love.graphics.circle("fill", ax * s * 0.40, ay * s * 0.40, s * 0.055)
        love.graphics.circle("fill", bx * s * 0.40, by * s * 0.40, s * 0.055)
    end
    if beam then Style.tint(hue(beam), 0.55) else Style.color(light and Style.silver or Style.glyph) end
    love.graphics.setLineWidth(s * 0.12)
    love.graphics.line(nx * h, -ny * h, -nx * h, ny * h)
    if beam then
        Style.glowSpot(0, 0, s * 0.34, hue(beam), 0.8)
        Style.color(Style.white, 0.9)
        love.graphics.circle("fill", 0, 0, s * 0.07)
    end
end

function DRAW.SPLITTER(config, s, o)
    disc(s)
    local outs, light, lit = config.outputs or NONE, o.light, nil
    for _, f in ipairs(FACES) do
        if f ~= outs[1] and f ~= outs[2] and f ~= outs[3] and f ~= outs[4] then
            beamIn(f, s, 0, light)
            inlet(f, s, nil, light)
        end
    end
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

-- A glass triangle pointing at the incoming light; each colour leaves as its shape.
-- Colours that aren't in the light stay dark.
function DRAW.PRISM(config, s, o)
    disc(s)
    local face, light = config.inputFace or "W", o.light
    local ix, iy = Style.dir(face)
    local px, py = -iy, ix
    local beam = beamIn(face, s, 0.12, light)
    inlet(face, s, nil, light)
    for _, out in ipairs(PRISM_OUT) do beamOut(config[out[2]], s, 0, light) end
    local ax, ay = ix * s * 0.215, iy * s * 0.215
    local bx, by = (-ix * 0.10 + px * 0.165) * s, (-iy * 0.10 + py * 0.165) * s
    local cx, cy = (-ix * 0.10 - px * 0.165) * s, (-iy * 0.10 - py * 0.165) * s
    Style.color(Style.tile_hi)
    love.graphics.polygon("fill", ax, ay, bx, by, cx, cy)
    if beam then
        Style.color(hue(beam), 0.55)
        love.graphics.polygon("fill", ax, ay, bx, by, cx, cy)
        Style.tint(hue(beam), 0.8)
    else
        ink(light)
    end
    love.graphics.setLineWidth(s * 0.05)
    love.graphics.polygon("line", ax, ay, bx, by, cx, cy)
    for _, out in ipairs(PRISM_OUT) do
        local ch, f = out[1], config[out[2]]
        local dx, dy = Style.dir(f)
        local lit = light and light.out[f]
        Style.color(Style.glass)
        love.graphics.circle("fill", dx * s * 0.295, dy * s * 0.295, s * 0.125)
        Style.color(Style[ch], (light and not lit) and 0.5 or 1)
        Style.symbol(ch, dx * s * 0.295, dy * s * 0.295, s * 0.093)
        ink(light, lit)
        Style.arrow(dx * s * 0.485, dy * s * 0.485, dx, dy, s * 0.085, s * 0.12)
    end
end

-- Two pools of light. Each takes the colour coming in on its side, and where they
-- overlap is the colour going out.
function DRAW.COMBINER(config, s, o)
    disc(s)
    local need, ins, light = o.need or NONE, config.inputFaces or NONE, o.light
    local ax, ay = Style.dir(ins[1])
    local bx, by = Style.dir(ins[2])
    local out = light and light.out[config.outputFace or "E"]
    for _, f in ipairs(ins) do
        beamIn(f, s, 0.1, light)
        inlet(f, s, need[f], light)
    end
    beamOut(config.outputFace or "E", s, 0, light)
    local x, y = (ax - bx) * s * 0.066, (ay - by) * s * 0.066
    for i = 1, 2 do
        local beam = light and light.into[ins[i]]
        local k = i == 1 and 1 or -1
        if beam then Style.color(hue(beam)) else Style.color(Style.backing) end
        love.graphics.circle("fill", x * k, y * k, s * 0.175, 24)
    end
    if out then Style.tint(hue(out), 0.15) else ink(light) end
    local u, v, a, b = x * 0.62, y * 0.62, x * 0.86, y * 0.86
    love.graphics.polygon("fill", -y * 1.58, x * 1.58, u - b, v + a, x * 0.86, y * 0.86, u + b, v - a,
        y * 1.58, -x * 1.58, -u + b, -v - a, -x * 0.86, -y * 0.86, -u - b, -v + a)
    dart(config.outputFace or "E", s, light)
end

-- Arrows that grow along the main beam, with a pod on the side for the extra light
function DRAW.BOOSTER(config, s, o)
    local need, light = o.need or NONE, o.light
    local pass, feedFace, exit = config.passFace or "W", config.feedFace or "N", config.exitFace or "E"
    local dx, dy = Style.dir(exit)
    local fx, fy = Style.dir(feedFace)
    local qx, qy, n = fx * s * 0.335, fy * s * 0.335, need[feedFace]
    local out = light and light.out[exit]
    disc(s)
    beamIn(pass, s, 0.17, light)
    local extra = beamIn(feedFace, s, 0.33, light)   -- ends in the pod: it adds brightness, not colour
    inlet(pass, s, need[pass], light)
    -- The arrows fill in with the strength of the extra light
    local feed = o.feed or 1
    ink(light, out, 0.5 + 0.5 * math.min(1, feed * 2))
    vee(dx, dy, -s * 0.05, s * 0.12, s * 0.12, s * 0.09)
    ink(light, out, 0.5 + 0.5 * math.max(0, math.min(1, feed * 2 - 1)))
    vee(dx, dy, s * 0.155, s * 0.17, s * 0.18, s * 0.09)
    dart(exit, s, light)
    if n and n > 0 then Style.color(Style.warn, 0.6 + 0.4 * n)
    elseif extra then Style.color(hue(extra))
    else Style.color(light and Style.asleep or Style.silver) end
    love.graphics.circle("fill", qx, qy, s * 0.135, 20)
    Style.color(Style.bg)
    local a, b = s * 0.085, s * 0.028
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
--       light { into = {face->beam}, out = {face->beam}, flow = 0..1 }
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

-- The glass that Chromatic Flow's pieces are made of.
--
-- A shape is an outline plus three shaded layers built from it once: the body, the
-- light caught in its edges, and the reflections on top. The shading is stored in the
-- meshes' vertices, so it stays sharp at any zoom and costs one draw per layer.
--
-- The room's light always comes from the top left. Shapes are therefore built facing
-- the way they are drawn, not rotated, or the reflections would turn with the piece.

local Style   = require "game.style"
local Shaders = require "game.shaders"

local Glass = {}

-- How bright the middle of a body is, as a share of its tint
Glass.TONE = 0.27

local LX, LY = -0.55, -0.835        -- towards the light
local FEATHER = 0.016               -- soft outer edge, in cells; the game has no MSAA

local function clamp(v) return math.max(0, math.min(1, v)) end
local function ease(a, b, v)
    v = clamp((v - a) / (b - a))
    return v * v * (3 - 2 * v)
end

-- Rings of vertices from the outline inwards, joined into triangles. rings: list of
-- distances from the centre, 1 being the outline and "out" the feather outside it.
-- shade(k, l) gives brightness and alpha; l is 1 facing the light, -1 facing away.
local function ringMesh(pts, cx, cy, rings, shade, lens, exit)
    if not love.graphics.newMesh then return nil end
    local n, vertices, map = #pts / 2, {}, {}
    local dx, dy = Style.dir(exit)
    for _, k in ipairs(rings) do
        for i = 1, n do
            local x, y = pts[i * 2 - 1] - cx, pts[i * 2] - cy
            local len = math.sqrt(x * x + y * y)
            local nx, ny = x / len, y / len
            local v, a = shade(k, nx * LX + ny * LY)
            if k == "out" then x, y = x + nx * FEATHER, y + ny * FEATHER else x, y = x * k, y * k end
            if exit then a = a * (1 - ease(0.245, 0.340, x * dx + y * dy)) end
            -- On the body, distance and direction from the middle: the glass shader's lens.
            local r = lens and (k == "out" and 1 or k) or 0
            vertices[#vertices + 1] = { cx + x, cy + y, nx * r, ny * r, v, v, v, a }
        end
    end
    for r = 0, #rings - 2 do
        for i = 0, n - 1 do
            local a, b = r * n + i + 1, r * n + (i + 1) % n + 1
            local c, d = a + n, b + n
            local m = #map
            map[m + 1], map[m + 2], map[m + 3], map[m + 4], map[m + 5], map[m + 6] = a, b, c, b, d, c
        end
    end
    local mesh = love.graphics.newMesh(vertices, "triangles", "static")
    mesh:setVertexMap(map)
    return mesh
end

-- Dark in the middle and lighter towards the edge, where you look through more glass.
-- The edge away from the light is brightest: that is where glass gathers it.
local function bodyShade(k, l)
    if k == "out" then return 0.6, 0 end
    local edge = ease(0.55, 1, k)
    return Glass.TONE + 0.05 * k * l + edge * (0.12 + 0.26 * math.max(0, -l) + 0.10 * math.max(0, l)), 0.95
end

local function glowShade(k, l)
    if k == "out" then return 1, 0 end
    return 1, 0.10 + 0.22 * ease(0.3, 0.9, k) + (0.38 + 0.25 * math.max(0, -l)) * ease(0.80, 1, k)
end

-- A thin bright rim, strongest towards the light
local function rimShade(k, l)
    if k == "out" or k < 0.93 then return 1, 0 end
    return 1, 0.16 + 0.74 * ease(0.1, 1, l) + 0.34 * ease(0.4, 1, -l)
end

-- The window's reflection: a crisp crescent on the side facing the light
local function shineShade(k, l)
    local facing = ease(0.52, 0.80, l)
    if k == 0.86 or k == 0.58 then return 1, 0 end
    return 1, facing * (k == 0.84 and 0.50 or 0.10)
end

-- The layers of a shape, each made when it is first asked for: all at once would take longer than a picture may
Glass.LAYERS = { "body", "rim", "shine", "glow" }
local LAYERS = {
    body  = { { 0, 0.3, 0.55, 0.75, 0.88, 1, "out" }, bodyShade },
    glow  = { { 0, 0.3, 0.55, 0.75, 0.88, 1, "out" }, glowShade },
    rim   = { { 0.90, 0.95, 1, "out" }, rimShade },
    shine = { { 0.58, 0.60, 0.84, 0.86 }, shineShade },
}
local SHAPE = { __index = function(shape, name)
    local layer = LAYERS[name]
    if not layer then return nil end
    shape[name] = ringMesh(name == "shine" and shape.plain or shape.pts, shape.cx, shape.cy, layer[1], layer[2], name == "body") or false
    return shape[name]
end }

-- pts: an outline { x, y, ... } seen in full from (cx, cy), in cells. shinePts: the same
-- without its points, for the reflection
function Glass.new(pts, cx, cy, shinePts)
    return setmetatable({ pts = pts, plain = shinePts or pts, cx = cx, cy = cy }, SHAPE)
end

-- A pie slice in which the light fades towards both sides and the rim, for a prism's
-- rainbow. It points right from (x, 0); radius() says how far it reaches at an angle, and
-- at() how strong it is across, from -1 to 1.
function Glass.fan(x, radius, spread, at)
    if not love.graphics.newMesh then return nil end
    local vertices, map, steps = { { x, 0, 0, 0, 1, 1, 1, 0.8 * at(0) } }, {}, 36
    for i = 0, steps do
        local t = i / steps * 2 - 1
        local a = t * spread
        local r = radius(a)
        for _, ring in ipairs({ { 0.38, 0.28 }, { 0.84, 1 }, { 1.02, 0 } }) do
            vertices[#vertices + 1] = { x + math.cos(a) * r * ring[1], math.sin(a) * r * ring[1], 0, 0, 1, 1, 1, at(t) * ring[2] }
        end
        if i > 0 then
            local q, p = i * 3 + 2, i * 3 - 1           -- this ray's vertices and the one before
            for _, v in ipairs({ 1, p, q, p, p + 1, q, q, p + 1, q + 1, p + 1, p + 2, q + 1, q + 1, p + 2, q + 2 }) do map[#map + 1] = v end
        end
    end
    local mesh = love.graphics.newMesh(vertices, "triangles", "static")
    mesh:setVertexMap(map)
    return mesh
end

-- Light that opens softly in the glass, for a phone without shaders. Points right. rows: { x, half its width, how much there is of it, how soft its sides are, 1.5 unless given }
function Glass.plume(rows)
    if not love.graphics.newMesh then return nil end
    local vertices, map, n = {}, {}, 8
    for i, row in ipairs(rows) do
        for k = 0, n do
            local v = k / n * 2 - 1
            vertices[#vertices + 1] = { row[1], row[2] * v, 0, 0, 1, 1, 1, row[3] * (1 - v * v) ^ (row[4] or 1.5) }
            if i > 1 and k > 0 then
                local q = #vertices
                for _, m in ipairs({ q - n - 2, q - n - 1, q - 1, q - n - 1, q, q - 1 }) do map[#map + 1] = m end
            end
        end
    end
    local mesh = love.graphics.newMesh(vertices, "triangles", "static")
    mesh:setVertexMap(map)
    return mesh
end

-- A flat side, cut as a bevel: a thin bright lip on the outside, then glass that gets
-- clearer inwards. Points right, with its lip at x and half its length given.
function Glass.bevel(x, half)
    if not love.graphics.newMesh then return nil end
    local soft, vertices, map = 0.012, {}, {}
    local rows = { { 0.006, 0, 0 }, { 0, 1, 0 }, { -0.016, 1, 0.012 }, { -0.024, 0.74, 0.018 }, { -0.066, 0.44, 0.050 }, { -0.078, 0, 0.058 } }
    for _, row in ipairs(rows) do
        local h = half - row[3]
        for _, end_ in ipairs({ { -h - soft, 0 }, { -h, 1 }, { h, 1 }, { h + soft, 0 } }) do
            vertices[#vertices + 1] = { x + row[1], end_[1], 0, 0, 1, 1, 1, row[2] * end_[2] }
        end
    end
    for r = 0, #rows - 2 do
        for i = 1, 3 do
            local a = r * 4 + i
            for _, v in ipairs({ a, a + 1, a + 4, a + 1, a + 5, a + 4 }) do map[#map + 1] = v end
        end
    end
    local mesh = love.graphics.newMesh(vertices, "triangles", "static")
    mesh:setVertexMap(map)
    return mesh
end

-- The colour in the tip of a glass point, fading back into clear glass, and the shaded
-- side of its ridge. Points right, with its end near `tip`; slope is its half-width per
-- step back from there.
-- reach stretches the colour further back.
function Glass.tip(tip, slope, reach)
    if not love.graphics.newMesh then return nil end
    reach = reach or 1
    local rows = { { 0.045, 1 }, { 0.11 * reach, 1 }, { 0.17 * reach, 0.85 }, { 0.265 * reach, 0 } }
    local function build(from)
        local vertices = {}
        for _, row in ipairs(rows) do
            local x, half = tip - row[1], row[1] * slope - 0.020
            vertices[#vertices + 1] = { x, half * from, 0, 0, 1, 1, 1, row[2] }
            vertices[#vertices + 1] = { x, half, 0, 0, 1, 1, 1, row[2] }
        end
        return love.graphics.newMesh(vertices, "strip", "static")
    end
    return { colour = build(-1), shade = build(0) }
end

local function draw(mesh, s) if mesh then love.graphics.draw(mesh, 0, 0, 0, s, s) end end

-- The solid part. tint is the colour of the glass. lit, if there is light inside, is
-- how strongly its edges glow with it. (dx, dy) points to the far side that catches it.
local RAY = { 0, 0, 0 }
function Glass.drawBody(shape, s, tint, lit, dx, dy)
    Style.color(tint)
    local shader = dx and shape.body and Shaders.get("glass")
    if shader then
        local before = love.graphics.getShader()
        RAY[1], RAY[2], RAY[3] = dx, dy, lit
        shader:send("ray", RAY)
        shader:send("pointed", shape.pointed or 0.30)
        love.graphics.setShader(shader)
        draw(shape.body, s)
        love.graphics.setShader(before)
        return
    end
    if shape.body then
        draw(shape.body, s)
    else
        love.graphics.push()
        love.graphics.scale(s)
        love.graphics.polygon("fill", shape.pts)
        love.graphics.pop()
    end
    if lit then
        love.graphics.setBlendMode("add")
        Style.color(tint, lit)
        draw(shape.glow, s)
        love.graphics.setBlendMode("alpha")
    end
end

-- In the plain version the mesh has the color of a pool, full up to every edge and a little brighter towards the rim.
local function poolShade(k, l)
    local v, a = bodyShade(k, l)
    return 0.62 + 0.52 * v, a
end

-- In a flask the glow ends where the point begins. Bake that into the glass, so even without shaders the point stays clear.
function Glass.belly(shape, exit)
    if shape.belly == nil then shape.belly = ringMesh(shape.pts, 0, 0, LAYERS.body[1], poolShade, true, exit) or false end
    return shape.belly
end

-- Light that rests in the glass. full: how much, 0 to 1. It gets paler everywhere at once. pours is how much comes from each side.
local STILL = { 0, 0, 0, 0 }
local EMPTY = { STILL, STILL, STILL, STILL }
function Glass.drawFill(shape, s, tint, full, exit, pours, sources)
    local shader = Shaders.get("fill")
    local mesh = (exit or not shader) and Glass.belly(shape, exit) or shape.body
    shader = mesh and shader
    local previous = Style.fade(shader and 1 or full * full * (3 - 2 * full))
    if mesh then
        local before = shader and love.graphics.getShader()
        if shader then
            shader:send("pours", pours or STILL)
            local src = sources or EMPTY
            shader:send("sources", src[1], src[2], src[3], src[4])
            shader:send("level", full)
            love.graphics.setShader(shader)
        end
        Style.color(tint)
        draw(mesh, s)
        if shader then love.graphics.setShader(before) end
    else Glass.drawBody(shape, s, tint) end
    Style.unfade(previous)
end

-- The heart of a ring. One opening, turned towards the light. The arc and the parts it counts sit outside this, and are always
-- brighter: they are what is to be read. k: how large, 1 unless given, and then less bright still
local heart
local FROM_LEFT = { 0, 0, 0, 1 }
local RING, SOFT = { STILL, STILL, STILL, {} }, {}
function Glass.ringPool(x, y, s, dx, dy, tint, full, beam, flow, k)
    for i = 1, 3 do SOFT[i] = tint[i] * (k and 0.76 or 0.88) end
    k = k or 1
    if not heart then
        local pts = {}
        for i = 0, 47 do
            local a = i * math.pi / 24
            pts[2*i+1], pts[2*i+2] = 0.33 * math.cos(a), 0.33 * math.sin(a)
        end
        heart = Glass.new(pts, 0, 0)
    end
    love.graphics.push()
    love.graphics.translate(x, y)
    love.graphics.rotate(math.atan2(dy, dx))
    if beam then
        local src = RING[4]
        local I = beam.r + beam.g + beam.b                     -- as in pieces.lua: only its color counts
        src[1], src[2], src[3] = beam.r / I, beam.g / I, beam.b / I
        src[4] = Style.edgeOf(I * math.exp(0.15 * 0.38), flow, -0.38, true) / k
    end
    Glass.drawFill(heart, s * k, SOFT, full, nil, FROM_LEFT, beam and RING)
    love.graphics.pop()
end

-- The reflections, drawn over whatever is inside the glass. tint: the light in it, and
-- amount how much of its colour they take, 1 unless given
function Glass.drawShine(shape, s, tint, strength, amount)
    amount = tint and (amount or 1) or 0
    for pass = 1, 2 do
        local r, gr, b = 1, 1, 1
        if tint then
            local pale = pass == 1 and 0.35 or 0.50
            r  = 1 + (tint[1] + (1 - tint[1]) * pale - 1) * amount
            gr = 1 + (tint[2] + (1 - tint[2]) * pale - 1) * amount
            b  = 1 + (tint[3] + (1 - tint[3]) * pale - 1) * amount
        end
        Style.rgb(r, gr, b, pass == 1 and strength or strength * 0.75)
        draw(pass == 1 and shape.rim or shape.shine, s)
    end
end

return Glass

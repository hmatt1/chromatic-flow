-- The glass that Chromatic Flow's pieces are made of.
--
-- A shape is an outline plus three shaded layers built from it once: the body, the
-- light caught in its edges, and the reflections on top. The shading is stored in the
-- meshes' vertices, so it stays sharp at any zoom and costs one draw per layer.
--
-- The room's light always comes from the top left. Shapes are therefore built facing
-- the way they are drawn, not rotated, or the reflections would turn with the piece.

local Style = require "game.chromatic.style"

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
local function ringMesh(pts, cx, cy, rings, shade)
    if not love.graphics.newMesh then return nil end
    local n, vertices, map = #pts / 2, {}, {}
    for _, k in ipairs(rings) do
        for i = 1, n do
            local x, y = pts[i * 2 - 1] - cx, pts[i * 2] - cy
            local len = math.sqrt(x * x + y * y)
            local nx, ny = x / len, y / len
            local v, a = shade(k, nx * LX + ny * LY)
            if k == "out" then x, y = x + nx * FEATHER, y + ny * FEATHER else x, y = x * k, y * k end
            vertices[#vertices + 1] = { cx + x, cy + y, 0, 0, v, v, v, a }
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

-- pts: an outline { x, y, ... } seen in full from (cx, cy), in cells. shinePts: the same
-- without its points, for the reflection
function Glass.new(pts, cx, cy, shinePts)
    return {
        pts   = pts,
        body  = ringMesh(pts, cx, cy, { 0, 0.3, 0.55, 0.75, 0.88, 1, "out" }, bodyShade),
        glow  = ringMesh(pts, cx, cy, { 0, 0.3, 0.55, 0.75, 0.88, 1, "out" }, glowShade),
        rim   = ringMesh(pts, cx, cy, { 0.90, 0.95, 1, "out" }, rimShade),
        shine = ringMesh(shinePts or pts, cx, cy, { 0.58, 0.60, 0.84, 0.86 }, shineShade),
    }
end

-- A pie slice in which the light fades towards both sides, for a prism's rainbow.
-- It points right from (x, 0); radius() says how far it reaches at an angle, and at()
-- how strong it is across, from -1 to 1.
function Glass.fan(x, radius, spread, at)
    if not love.graphics.newMesh then return nil end
    local vertices, steps = { { x, 0, 0, 0, 1, 1, 1, 0.8 * at(0) } }, 36
    for i = 0, steps do
        local t = i / steps * 2 - 1
        local a = t * spread
        local r = radius(a)
        vertices[#vertices + 1] = { x + math.cos(a) * r, math.sin(a) * r, 0, 0, 1, 1, 1, at(t) }
    end
    return love.graphics.newMesh(vertices, "fan", "static")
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
-- how strongly its edges glow with it.
function Glass.drawBody(shape, s, tint, lit)
    Style.color(tint)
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

-- The reflections, drawn over whatever is inside the glass. tint: the light in it
function Glass.drawShine(shape, s, tint, strength)
    if tint then Style.tint(tint, 0.35, strength) else Style.color(Style.white, strength) end
    draw(shape.rim, s)
    if tint then Style.tint(tint, 0.50, strength * 0.75) else Style.color(Style.white, strength * 0.75) end
    draw(shape.shine, s)
end

return Glass

-- The curved arrow that turns a piece: one solid shape, from its flat tail to its tip, so
-- there is no line where the head begins. A dark edge around it keeps it clear of bright beams.
--
-- The shape is described as if the arrow were straight, by how wide it is along its length,
-- and then bent around the piece. Only the head stays straight. All sizes are in points.

local Style = require "game.style"

local TurnArrow = {}

local BACK, TIP = 0.40, 0.42            -- how far it reaches from its middle, in radians
TurnArrow.BACK, TurnArrow.TIP = BACK, TIP

local TAIL, NECK = 4, 5.5               -- width of the body where it starts and at the head
local HEAD_LONG, HEAD_WIDE = 15, 20
TurnArrow.WIDE, TurnArrow.HEAD = HEAD_WIDE, HEAD_LONG
local EDGE, EDGE_FADE = 1.5, 2          -- the dark edge: solid this far, then gone over this
local EDGE_ALPHA = 0.82

-- One side of the outline, tail to tip, as { how far along, half the width }. reach is how
-- far around it will be drawn: the points stop that much before the head, so that what is
-- around the body doesn't run into what is around the head.
local function profile(long, weight, reach)
    local tail, neck, wide = TAIL / 2 * weight, NECK / 2 * weight, HEAD_WIDE / 2 * weight
    local base = long - HEAD_LONG
    local p = { { 0, 0 }, { 0, tail - 0.7 }, { 0.2, tail - 0.2 }, { 0.7, tail } }
    local steps = 14
    for i = 1, steps do
        local t = i / steps
        p[#p + 1] = { 0.7 + (base - reach * 1.6 - 0.7) * t, tail + (neck - tail) * t }
    end
    p[#p + 1] = { base, neck }
    p.head = #p
    p[#p + 1] = { base, wide - 0.8 }
    p[#p + 1] = { base + 0.25, wide - 0.15 }
    p[#p + 1] = { base + 0.95, wide - 0.45 }
    p[#p + 1] = { long - 0.35, 0.35 }
    p[#p + 1] = { long, 0 }
    return p
end

-- The outline moved outwards by d
local function grown(p, d)
    local out, n = {}, #p
    for i, q in ipairs(p) do
        local nx, ny = 0, 0
        if i == 1 then nx = -1 elseif i == n then nx = 1
        else
            local a, b = p[i - 1], p[i + 1]
            local ax, ay, bx, by = q[1] - a[1], q[2] - a[2], b[1] - q[1], b[2] - q[2]
            local la, lb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
            ax, ay, bx, by = -ay / la, ax / la, -by / lb, bx / lb
            nx, ny = ax + bx, ay + by
            local k = math.max(0.5, 1 + ax * bx + ay * by)       -- so that both edges move by d
            nx, ny = nx / k, ny / k
        end
        out[i] = { q[1] + nx * d, math.max(0, q[2] + ny * d) }
    end
    return out
end

-- A mesh of the clockwise arrow around the origin, its middle at angle 0. rings: { how far
-- outside the outline, alpha } from the inside out; the area within the first one is filled.
local function build(r, weight, rings)
    if not love.graphics.newMesh then return nil end
    local p, v = profile((BACK + TIP) * r, weight, math.max(0.3, rings[#rings][1])), {}
    -- The head points the way the curve goes halfway along it
    local base = (BACK + TIP) * r - HEAD_LONG
    local a0 = base / r - BACK
    local a1 = a0 + HEAD_LONG / 2 / r
    local hx, hy, ux, uy = math.cos(a0) * r, math.sin(a0) * r, math.cos(a1), math.sin(a1)
    local function at(list, i, side, alpha)
        local q, x, y = list[i], nil, nil
        if i >= p.head then
            local s, h = q[1] - base, side * q[2]
            x, y = hx - uy * s + ux * h, hy + ux * s + uy * h
        else
            local a, rad = q[1] / r - BACK, r + side * q[2]
            x, y = math.cos(a) * rad, math.sin(a) * rad
        end
        return { x, y, 0, 0, 1, 1, 1, alpha }
    end
    local function quad(a, b, c, d)
        for _, k in ipairs({ a, b, c, c, b, d }) do v[#v + 1] = k end
    end
    local last, lastAlpha
    for _, ring in ipairs(rings) do
        local now, alpha = grown(p, ring[1]), ring[2]
        for i = 1, #p - 1 do
            if not last then
                quad(at(now, i, 1, alpha), at(now, i, -1, alpha), at(now, i + 1, 1, alpha), at(now, i + 1, -1, alpha))
            else
                for side = -1, 1, 2 do
                    quad(at(last, i, side, lastAlpha), at(now, i, side, alpha), at(last, i + 1, side, lastAlpha), at(now, i + 1, side, alpha))
                end
            end
        end
        last, lastAlpha = now, alpha
    end
    return love.graphics.newMesh(v, "triangles", "static")
end

-- Meshes are kept while the radius stays the same; it only changes while zooming
local kept, keptR = {}, nil
local function mesh(kind, r, weight, reach)
    if keptR ~= r then
        for _, m in pairs(kept) do if m and m.release then m:release() end end
        kept, keptR = {}, r
    end
    weight = math.floor(weight * 20 + 0.5) / 20
    local key = kind .. weight
    if kept[key] == nil then
        local pixel = 1 / (love.graphics.getDPIScale and love.graphics.getDPIScale() or 1)
        kept[key] = build(r, weight, kind == "fill" and { { -pixel / 2, 1 }, { pixel / 2, 0 } }
            or kind == "edge" and { { 0, 1 }, { EDGE, 1 }, { EDGE + EDGE_FADE * 0.5, 0.4 }, { EDGE + EDGE_FADE, 0 } }
            or { { 0, 1 }, { reach * 0.25, 0.6 }, { reach * 0.55, 0.22 }, { reach, 0 } }) or false
    end
    return kept[key] or nil
end

-- a: the angle of its middle. way: 1 clockwise, -1 the other way.
-- push: 0 to 1, how far it is pressed or held. glow: 0 to 1, a soft light around it.
-- r is where it is, base the radius it is made for: small moves don't need a new shape.
function TurnArrow.draw(cx, cy, r, base, a, way, push, glow, weight)
    weight = weight or 1 + 0.10 * push
    local x, y = cx + math.cos(a) * (r - base), cy + math.sin(a) * (r - base)
    -- The shape is made for steps of 4 points and stretched a little in between, so zooming
    -- doesn't need a new one every frame
    local made = math.floor(base / 4 + 0.5) * 4
    local k = base / made
    local function put(m, color, alpha)
        if not m then return end
        Style.color(color, alpha)
        love.graphics.draw(m, x, y, a, k, k * way)
    end
    if glow > 0.01 then put(mesh("glow", made, weight, 6), Style.white, glow * 1.6) end
    put(mesh("edge", made, weight), Style.bg, EDGE_ALPHA * math.max(0, 1 - glow * 5))      -- not both
    local lit = math.max(push, math.min(1, glow * 5))
    local g, w = Style.glyph, Style.white
    put(mesh("fill", made, weight), { g[1] + (w[1] - g[1]) * lit, g[2] + (w[2] - g[2]) * lit, g[3] + (w[3] - g[3]) * lit }, 1)
end

return TurnArrow
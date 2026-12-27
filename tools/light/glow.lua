-- The look "glow": light that goes on for five squares, and still every spot of the board has the color of one light, or is
-- dark. Used by light.lua, which gives it what it knows (see Glow.setup).
--
-- 1. Every stretch of beam and every piece full of light is one light in a list: from, to, color, how bright. How bright it
--    is follows what the machine does a little later (see EASE), so that a board that beats doesn't flash. That is done
--    for each light and not for the finished picture: halfway from a red picture to a blue one is a purple one.
-- 2. One compute pass: for every spot and each color, how near the light of that color is. All stretches of one color add
--    up as if they were one, wherever they are cut: the sum of 1/r^4 along them, turned back into a distance. Then the
--    nearest color wins, and how clearly it does says how much light there is: where two are as near, none. So a color only
--    ever changes in the dark. More light of one color makes it nearer, never brighter: a full board can't turn into fog.
-- 3. The map holds color and distance, not brightness. Both are smooth, so it can be small, and what is close to a
--    beam is still sharp: how bright a distance is, is worked out for every pixel (LIGHT).

local Style = require "game.style"

local Glow = { TEXELS = 8, HUES = 16, MOST = 192, THINGS = 128 }

-- Seconds until about two thirds of a change can be seen: light that comes, light that goes, and both for a moment after
-- the player has changed the board
local EASE = { come = 0.16, go = 0.34, hand = 0.045, moment = 0.15 }
local PAUSE = 1 / 45                    -- a machine that runs by itself gets no new map sooner than this: every second picture
local SHORT = 2.1                       -- on a small board without a ground everything is so much further away, and it ends sooner

-- How bright the board is at a distance, in code values of 255. This is only the light in the room: the shine right at a
-- beam and around a lit piece is drawn by the game as it is today, and comes on top
local LIGHT = [[
float room(float d) { float a = max(0.0, 1.0 - d * d / 27.0); return 96.0 * exp(-sqrt(d * d + 0.30) / 1.35) * a * a / 255.0; }
]]

Glow.CODE = {}
Glow.CODE.c_glow = [[
precision highp float;
#define HUES 16
]] .. LIGHT .. [[
layout(local_size_x = 8, local_size_y = 8) in;
layout(rgba16f) uniform writeonly highp image2D result;
layout(rgba16f) uniform writeonly highp image2D ways;
// Two for each light: from and to; how bright, which color, 1 for a round one that has only a middle, how much of it is
// there while it comes or goes
readonly buffer Lights { vec4 lights[]; };
readonly buffer Things { vec4 things[]; };      // middle, kind (1 glass, 2 a mirror, 3 a Block, 4 steel), 1 for "/" or -1
uniform vec4 hues[HUES];
uniform ivec4 counts;           // lights, things, colors, shadows
uniform float texels;

// How much light from s gets to p. Shadows are soft at the sides, and fill up again further behind
float past(vec2 p, vec2 s)
{
    vec2 ray = s - p;
    float len = max(length(ray), 0.001), left = 1.0;
    ray /= len;
    for (int i = 0; i < counts.y; i++)
    {
        vec4 thing = things[i];
        vec2 c = thing.xy - p;
        float along = dot(c, ray);
        if (along < -0.5 || along > len + 0.5) continue;
        float aside = abs(ray.x * c.y - ray.y * c.x);
        if (aside > 0.75) continue;
        float blocks, lost;
        if (thing.z > 1.5 && thing.z < 2.5)             // a mirror: does the ray cross its line?
        {
            vec2 n = vec2(0.7071 * thing.w, 0.7071);
            float a = dot(-c, n), b = dot(-c + ray * len, n);
            if (a * b >= 0.0) continue;
            along = len * a / (a - b);
            blocks = 1.0 - smoothstep(0.30, 0.55, length(-c + ray * along));
            lost = 0.80;
        }
        else
        {
            float r = thing.z < 1.5 ? 0.32 : 0.39, wide = 0.10 + 0.10 * max(0.0, along - r);
            blocks = (1.0 - smoothstep(r - wide, r + wide, aside)) * smoothstep(0.0, 0.14, along) * smoothstep(0.0, 0.14, len - along);
            along -= r;
            lost = thing.z > 3.5 ? 0.95 : thing.z > 2.5 ? 0.55 : 0.35;
        }
        left *= 1.0 - lost * blocks * (1.0 - smoothstep(1.2, 3.2, along));
    }
    return left;
}

void computemain()
{
    ivec2 at = ivec2(gl_GlobalInvocationID.xy);
    if (any(greaterThanEqual(at, imageSize(result)))) return;
    vec2 p = (vec2(at) + 0.5) / texels;
    float near[HUES], much[HUES], shine[HUES], by[HUES];      // how near; who wins; how bright; is a piece right here?
    vec2 to[HUES];
    for (int k = 0; k < HUES; k++) { near[k] = 0.0; much[k] = 0.0; shine[k] = 0.0; by[k] = 0.0; to[k] = vec2(0.0); }
    for (int i = 0; i < counts.x; i++)
    {
        vec4 ends = lights[2 * i], how = lights[2 * i + 1];
        vec2 dir = ends.zw - ends.xy, off = p - ends.xy, middle = 0.5 * (ends.xy + ends.zw);
        float own = 1.0, len = max(length(dir), 0.0001), e;
        dir /= len;
        if (how.z > 0.5)
        {
            float r = max(0.12, length(off) - 0.13);
            if (r > 6.0) continue;
            e = 1.5708 / (r * r * r);
            own = r / max(0.08, r - 0.17);            // right around it a piece full of light wins over the beams that lead into it
            own = min(own * own * own, 40.0);
            by[int(how.y)] = max(by[int(how.y)], min(1.0, how.x) * (1.0 - smoothstep(0.40, 0.95, length(off))));
        }
        else
        {
            float t = dot(off, dir), s2 = max(0.0, dot(off, off) - t * t) + 0.0025, s = sqrt(s2), t0 = -t, t1 = len - t;
            if (distance(p, middle) > 6.5) continue;
            e = t1 / (2.0 * s2 * (t1 * t1 + s2)) - t0 / (2.0 * s2 * (t0 * t0 + s2)) + (atan(t1, s) - atan(t0, s)) / (2.0 * s2 * s);
        }
        int k = int(how.y);
        e *= sqrt(how.x);
        // Shadows are of the middle of each stretch: the next one is a square further, so a whole beam makes soft ones
        // Faint light lights the board less than its share, or a faint beam would drown in what it gives itself
        float q = e * how.x * min(1.0, sqrt(how.x)) * (counts.w > 0 ? past(p, middle) : 1.0);
        near[k] += e; shine[k] += q; much[k] += q * own * how.w * how.w * how.w;       // one that goes gives up its place as well, or it would leave a dark line
        to[k] += q * (middle - p) / max(0.05, distance(p, middle));
    }
    // All of one color together, however it is split up (see send)
    int one = 0;
    float total[HUES];
    for (int k = 0; k < counts.z; k++)
    {
        total[k] = 0.0;
        for (int j = 0; j < counts.z; j++) total[k] += much[j] * (1.0 - smoothstep(0.10, 0.35, distance(hues[k].rgb, hues[j].rgb)));
        if (total[k] > total[one]) one = k;
    }
    float other = 0.0;                  // the strongest that is of another color, as far as it is another
    for (int k = 0; k < counts.z; k++) other = max(other, total[k] * smoothstep(0.10, 0.35, distance(hues[k].rgb, hues[one].rgb)));
    vec4 lit = vec4(0.0, 0.0, 0.0, 9.0), from = vec4(0.0, 0.0, 0.0, 1.0);
    if (total[one] > 0.000001)
    {
        // Dark only where two are the same, and no edge where that ends: a narrow floor and a long way out of it
        float c = (total[one] - other) / (total[one] + other), clear = 1.04 * c * c / (c * c + 0.04);
        // Bright and faint lights of this color: what gives most here counts most, not what is nearest. Or one that is just
        // going out would leave a hole in the light of the others
        float bright = 0.0, away = 0.0, weights = 0.0, close = 0.0;
        vec2 way = vec2(0.0);
        for (int k = 0; k < counts.z; k++)
        {
            if (near[k] <= 0.000001 || distance(hues[k].rgb, hues[one].rgb) > 0.3) continue;
            float d = min(9.0, pow(1.5708 / near[k], 1.0 / 3.0)), v = shine[k] / near[k], w = 20.0 * v * room(d) + 0.0001;
            w = w * w; w = w * w;
            bright += w * v; away += w * d; way += w * to[k] / max(0.000001, length(to[k])); weights += w;
            close = max(close, by[k]);
        }
        weights = max(weights, 1e-30);
        lit = vec4(hues[one].rgb * bright / weights * clear, away / weights);
        from.xy = way / max(1e-30, length(way));
        float gap = pow(1.5708 / max(other, 0.0001), 1.0 / 3.0) - pow(1.5708 / total[one], 1.0 / 3.0);
        from.z = max(gap * gap / (gap * gap + 0.25), 0.55 * close);         // but a piece full of light keeps what is right around it
    }
    imageStore(result, at, lit);
    imageStore(ways, at, from);
}
]]

Glow.CODE.glow_floor = [[
precision highp float;
uniform highp sampler2D lit;
uniform highp sampler2D ways;
uniform highp vec4 board;       // its size in squares, texels per square, pixels per square
uniform highp vec4 map;         // size of the map in texels, padding in squares, 1: a board with an edge
uniform highp vec4 how;         // strength, how much further away everything is, light on a line of the board
]] .. LIGHT .. [[
vec4 paint(vec2 uv, vec2 sc)
{
    float around = map.w > 0.5 ? 0.0 : map.z;
    vec2 cell = uv * (board.xy + 2.0 * around) - around;
    vec2 at = (cell + map.z) * board.z / map.xy;
    vec4 here = textureLod(lit, at, 0.0);
    float d = here.a * how.y, inside = 1.0;
    vec3 light = here.rgb * (how.x * room(d) * textureLod(ways, at, 0.0).z);
    if (map.w > 0.5)
    {
        vec2 q = abs(cell - 0.5 * board.xy) - 0.5 * board.xy + 0.25;
        inside = clamp(0.5 - (length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.25) * board.w, 0.0, 1.0);
        vec2 near = abs(fract(cell + 0.5) - 0.5) * board.w;
        light *= 1.0 + how.z * (1.0 - smoothstep(0.5, 1.5, min(near.x, near.y)));
    }
    // Half a step of noise where there is light, or such dark slopes show bands
    float noise = fract(52.9829189 * fract(dot(sc, vec2(0.06711056, 0.00583715))));
    float some = clamp(max(light.r, max(light.g, light.b)) * 255.0, 0.0, 1.0);
    return vec4(light * inside + (noise - 0.5) / 255.0 * inside * some, 1.0);
}]]

-- Light on an edge that faces it (way 1), and what of it comes back out of the glass on the far side (way -1)
Glow.CODE.glow_rim = [[
precision highp float;
varying highp vec4 tint;
#ifdef VERTEX
uniform highp sampler2D lit;
uniform highp sampler2D ways;
uniform highp vec4 map;         // its size in texels, padding, texels per square
uniform highp vec4 piece;       // middle in squares, way, how much
uniform highp vec4 how;
]] .. LIGHT .. [[
vec4 position(mat4 transform_projection, vec4 v)
{
    vec2 n = VertexTexCoord.xy;
    if (dot(n, n) < 0.01) n = v.xy / max(0.001, length(v.xy));
    vec2 at = (piece.xy + (piece.z > 0.0 ? v.xy + 0.10 * n : -0.46 * n) + map.z) * map.w / map.xy;
    vec4 here = textureLod(lit, at, 0.0);
    vec3 from = textureLod(ways, at, 0.0).xyz;
    float d = here.a * how.y, facing = max(0.0, dot(n, from.xy) * piece.z);
    vec3 light = here.rgb * (how.x * room(d) * from.z) * facing * facing * piece.w;
    tint = vec4(light / (1.0 + 1.2 * max(light.r, max(light.g, light.b))), smoothstep(0.0, 0.15, VertexColor.a));
    return transform_projection * v;
}
#endif
#ifdef PIXEL
vec4 paint(vec2 uv, vec2 sc) { return vec4(tint.rgb * tint.a, 1.0); }
#endif]]

-- ── The list of lights ───────────────────────────────────────────────────────

local H                                  -- what light.lua knows: shader, canvas, place, glowOf, sum, strengthOf, slashOf, square
function Glow.setup(helpers) H = helpers end

local KIND = { MIRROR = 2, WALL = 3 }
local WHITE = 0.80                       -- white is bright enough

function Glow.newMap(m, view, pad)
    m.T, m.glow, m.pad = Glow.TEXELS, true, pad
    m.w, m.h = (m.gridW + 2 * m.room + 2 * pad) * m.T, (m.gridH + 2 * m.room + 2 * pad) * m.T
    m.lit, m.ways = H.canvas(m.w, m.h, { computewrite = true }), H.canvas(m.w, m.h, { computewrite = true })
    m.lights, m.things = love.data.newByteData(Glow.MOST * 32), love.data.newByteData(Glow.THINGS * 16)
    m.lightBuffer = love.graphics.newBuffer("floatvec4", Glow.MOST * 2, { shaderstorage = true })
    m.thingBuffer = love.graphics.newBuffer("floatvec4", Glow.THINGS, { shaderstorage = true })
    m.bytes = 2 * m.w * m.h * 8 + Glow.MOST * 32 + Glow.THINGS * 16
    m.shown, m.palette, m.pass = {}, {}, 0
    for i = 1, Glow.HUES do m.palette[i] = { 0, 0, 0, 0 } end
end

local function far(a, b) return math.abs(a[1] - b[1]) + math.abs(a[2] - b[2]) + math.abs(a[3] - b[3]) end

-- This light is there now, and so bright. One that changes its color goes, and another one comes in its place
local function want(m, key, ax, ay, bx, by, color, bright, round)
    local s = m.shown[key]
    if s and far(s.color, color) > 0.25 then
        if s.now > 0.02 then m.shown[key .. "'"] = s; s.goal = 0 end
        s = nil
    end
    if not s then
        s = { now = m.fresh and bright or 0 }
        m.shown[key] = s
    end
    if math.min(color[1], color[2], color[3]) > 0.6 then bright = bright * WHITE end
    s.ax, s.ay, s.bx, s.by, s.color, s.goal, s.round, s.pass = ax, ay, bx, by, color, bright, round and 1 or 0, m.pass
    s.full = bright
    if m.fresh then s.now = bright end
end

-- How far along its way from the middle of a square a beam runs into one that comes towards it, if it does around here
local function meets(view, x, y, dx, dy)
    local best
    for i = 1, view.contacts and view.contacts.n or 0 do
        local e = view.contacts[i]
        local ex, ey = e.x - (x - 0.5), e.y - (y - 0.5)
        if math.abs(ex * dy) + math.abs(ey * dx) < 0.1 and math.abs(e.dx * dx + e.dy * dy) > 0.5 then
            local t = ex * dx + ey * dy
            if not best or math.abs(t) < math.abs(best) then best = t end
        end
    end
    return best
end

local function collect(m, view)
    local cells, beams, grid, off = view.grid.cells, view.beams, view.grid, m.pad + m.room
    m.pass = m.pass + 1
    for key, beam in pairs(beams) do
        local I = H.sum(beam)
        local x, y, d, dx, dy = H.place(key)
        if I > 0.012 and not grid:getHole(x, y) then       -- in its square a ring has light of its own, or none
            local here, on = cells[x .. "," .. y], cells[(x + dx) .. "," .. (y + dy)]
            local t0, t1 = here and (here.type == "MIRROR" and 0 or 0.30) or -0.5, 0.5
            if on then t1 = on.type == "MIRROR" and 1 or 0.68 elseif grid:getHole(x + dx, y + dy) then t1 = 0.60 end
            local against = not here and beams[x .. "," .. y .. "," .. Style.opposite(d)]
            local other = against and H.sum(against) or 0
            local stop = meets(view, x, y, dx, dy)
            if stop and (other > 0.012 or stop > t0 and stop < t1) then t1 = math.min(t1, stop)
            elseif other > I then t1 = t0 end
            if t1 - t0 > 0.02 then
                local cx, cy, k = x - 0.5 + off, y - 0.5 + off, H.strengthOf(I)
                want(m, key, cx + dx * t0, cy + dy * t0, cx + dx * t1, cy + dy * t1, Style.light(beam.r, beam.g, beam.b), math.min(1, k) * (1 + 0.2 * math.max(0, math.min(1, k - 1.12))))
            end
        end
    end
    local function round(key, x, y, color, bright) want(m, key, x + off, y + off, x + off, y + off, color, bright, true) end
    for key, cell in pairs(cells) do
        local x, y = H.place(key)
        if cell.type == "BOOSTER" then
            local g = cell.glass
            if g and H.sum(g) > 0.02 then
                local dx, dy = Style.dir(cell.config.feedFace)
                round(key, x - 0.5 + 0.12 * dx, y - 0.5 + 0.12 * dy, Style.light(g.r, g.g, g.b), 0.85 * math.min(1, H.sum(g)))
            end
        elseif cell.type ~= "PRISM" then                   -- each color of a Prism is only where it leaves
            local b, I = H.glowOf(view, x, y, cell)
            if b then
                local dx, dy = 0, 0
                if cell.type == "SOURCE" then dx, dy = Style.dir(cell.config.dir) end
                round(key, x - 0.5 - 0.13 * dx, y - 0.5 - 0.13 * dy, Style.light(b.r, b.g, b.b), Style.beamAlpha(I))
            end
        end
    end
    for _, hole in ipairs(grid:getHoles()) do
        local beam = H.Goals.state(hole, beams) == "lit" and H.Goals.beamAt(hole, beams)
        if beam then round("o" .. hole.x .. "," .. hole.y, hole.x - 0.5, hole.y - 0.5, Style.light(beam.r, beam.g, beam.b), Style.beamAlpha(H.sum(beam))) end
    end
    for _, s in pairs(m.shown) do if s.pass ~= m.pass then s.goal = 0 end end
end

-- Lets every light follow. Returns whether any of them is still on its way
local function follow(m, dt)
    local moving = false
    local come, go = EASE.come, EASE.go
    if m.hand > 0 then come, go = EASE.hand, EASE.hand end
    local kc, kg = 1 - math.exp(-dt / come), 1 - math.exp(-dt / go)
    for key, s in pairs(m.shown) do
        local left = s.goal - s.now
        if math.abs(left) < 0.004 then s.now = s.goal
        else s.now = s.now + left * (left > 0 and kc or kg); moving = true end
        if s.now <= 0 and s.goal <= 0 then m.shown[key] = nil end
    end
    m.hand = math.max(0, m.hand - dt)
    return moving
end

local function send(m, view)
    local n, hues = 0, 0
    for _, s in pairs(m.shown) do
        if s.now > 0.004 and n < Glow.MOST then
            -- Lights of one color that are about as bright share a place, see the shader
            local level = s.now > 0.55 and 3 or s.now > 0.25 and 2 or s.now > 0.1 and 1 or 0
            local best, near = nil, 0.12
            for i = 1, hues do
                local p = m.palette[i]
                local d = far(p, s.color)
                if p[4] == level and d < near or hues == Glow.HUES and not best then best, near = i, d end
            end
            if not best then
                hues = hues + 1; best = hues
                local p = m.palette[best]
                p[1], p[2], p[3], p[4] = s.color[1], s.color[2], s.color[3], level
            end
            m.lights:setFloat(n * 32, s.ax, s.ay, s.bx, s.by, s.now, best - 1, s.round, math.min(1, s.now / math.max(0.01, s.full)))
            n = n + 1
        end
    end
    local things, off = 0, m.pad + m.room - 0.5
    for key, cell in pairs(view.grid.cells) do
        if things < Glow.THINGS then
            local x, y = H.place(key)
            m.things:setFloat(things * 16, x + off, y + off, cell.type == "WALL" and cell.config.look == "steel" and 4 or KIND[cell.type] or 1, cell.type == "MIRROR" and H.slashOf(cell) or 0)
            things = things + 1
        end
    end
    m.lightBuffer:setArrayData(m.lights)
    m.thingBuffer:setArrayData(m.things)
    m.counts = { n, things, math.max(1, hues), 1 }
end

function Glow.spread(m, shadows)
    local s = H.shader("c_glow")
    s:send("Lights", m.lightBuffer); s:send("Things", m.thingBuffer)
    s:send("hues", unpack(m.palette))
    s:send("counts", { m.counts[1], m.counts[2], m.counts[3], shadows and 1 or 0 })
    s:send("texels", m.T)
    s:send("result", m.lit); s:send("ways", m.ways)
    love.graphics.dispatchThreadgroups(s, math.ceil(m.w / 8), math.ceil(m.h / 8), 1)
    m.made = true
end

-- Before every picture. changed: has the light of the board changed since the last one? Returns whether there is a new map
function Glow.prepare(m, view, changed, always, shadows)
    local time = view.time or 0
    local dt = m.time and math.max(0, math.min(0.1, time - m.time)) or 0
    m.fresh = not m.made
    if m.board ~= view.beams then m.board, m.hand = view.beams, EASE.moment end        -- the player has changed something
    m.late = m.late or changed
    if m.hand <= 0 and not always and not m.fresh and dt < PAUSE then return false end
    changed, m.late = m.late, false
    if changed or m.fresh then collect(m, view) end
    local moving = (changed or m.moving) and follow(m, dt)
    if m.fresh then m.moving = false; for _, s in pairs(m.shown) do s.now = s.goal end end
    local new = changed or m.moving or moving or always or m.fresh
    m.moving, m.time = moving, time
    if not new then return false end
    send(m, view)
    Glow.spread(m, shadows)
    return true
end

-- ── What it lights ───────────────────────────────────────────────────────────

function Glow.floor(m, view, strength, detail)
    local cam, g, s = view.cam, view.grid, H.shader("glow_floor")
    local w, h, ground = g.gridW + 2 * m.room, g.gridH + 2 * m.room, not m.short
    s:send("lit", m.lit); s:send("ways", m.ways)
    s:send("board", { w, h, m.T, cam.cs * love.graphics.getDPIScale() })
    s:send("map", { m.w, m.h, m.pad, ground and 1 or 0 })
    s:send("how", { strength, m.short and SHORT or 1, 0.28 * detail, 0 })
    love.graphics.setShader(s)
    love.graphics.setColor(1, 1, 1, 1)
    local a = ground and 0 or m.pad
    love.graphics.draw(H.square(), cam.x - (m.room + a) * cam.cs, cam.y - (m.room + a) * cam.cs, 0, (w + 2 * a) * cam.cs, (h + 2 * a) * cam.cs)
end

-- How much of the light around it an edge catches: glass, mirror, steel, slab, and what comes back out of glass
Glow.EDGES = { 4.6, 4.0, 4.0, 1.1, 1.4 }
function Glow.rim(m, strength)
    local s = H.shader("glow_rim")
    s:send("lit", m.lit); s:send("ways", m.ways)
    s:send("map", { m.w, m.h, m.pad + m.room, m.T })
    s:send("how", { strength, m.short and SHORT or 1, 0, 0 })
    return s
end

return Glow

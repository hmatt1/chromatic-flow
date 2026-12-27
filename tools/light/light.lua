-- The board as one lit place: a prototype, see main.lua. Nothing in game/ knows about it; Light.install() wraps the
-- drawing functions of the renderer.
--
-- 1. The board goes to the graphics card as a small table: seven numbers of four for every square (what stands there,
--    what light it gives off, and the light that runs through each of its four sides).
-- 2. From that a map of the light, in one pass: for every spot the strongest light near by, how much of it lands there
--    past everything that stands in its way, and which way it comes from. Light.look = "near", Astra's target, ends
--    after 1.4 squares; "room" is the same with light that goes on for three, never more than her limit of 16 of 255.
-- 3. The board and the edges of glass, steel, mirrors and slabs take their light from that map. Nothing else glows.
-- The map belongs to the board and not to the screen: TEXELS for each square, whatever the zoom. It is only made again
-- when the light has changed, and always before the first thing is drawn on the screen.
--
-- Light.look = "far" is another way to 2: radiance cascades, light that goes on for five squares. It adds colors up, as
-- light in a room does, and that is what is wrong with it here.
-- Light.look = "glow", in glow.lua, goes on as far and never shows a color that no light has.
-- Light.compute = false makes the map with fragment shaders instead, the very same lines of GLSL, to compare the time.
-- Light.board and Light.edges switch off what is lit.

local Style    = require "game.style"
local Pieces   = require "game.pieces"
local Renderer = require "game.renderer"
local Goals    = require "game.goals"
local Grip     = require "game.grip"
local found, Glow = pcall(require, "game.glow")
if not found then Glow = require "glow" end

local Light = { on = false, look = "near", compute = true, board = true, edges = true, shadows = true, strength = 1,
    always = false, TEXELS = 16, updates = 0 }

local METHODS = { today = {}, near = { "near", true }, near_f = { "near", false }, room = { "room", true }, room_f = { "room", false }, glow = { "glow", true }, far = { "far", true }, far_f = { "far", false } }
function Light.use(name)
    local m = METHODS[name]
    Light.on = m[1] ~= nil
    if Light.on then Light.look, Light.compute = m[1], m[2] end
end

local PAD, AROUND = 1, 3            -- squares around the board that are in the map; for glow, around one without a ground
-- How far light goes, how much it is there and how it falls off, on the board next to a beam, around lit glass, and on an
-- edge; and how far behind a thing its shadow starts to fill and is gone. Squares, and code values of 255
local LOOKS = {
    near = { ground = { 1.375, 26, 2.5 }, foot = { 1.4, 29.3, 2.31 }, edge = { 1.35, 1.475 }, shade = { 0.35, 0.65 } },
    room = { ground = { 3.0, 17, 1.7 }, foot = { 3.0, 17, 1.9 }, edge = { 2.6, 1.3 }, shade = { 0.9, 1.9 } },
}
local CASCADES  = 3
local NEAR      = 0.25              -- how far the first cascade looks, in squares; each one after it four times as far
local STEPS     = { 3, 6, 12 }
local REACH     = 5.25              -- nothing is lit from further away: the sum of all three
local THICK     = 16                -- alpha 1 in the scene swallows this much per square

-- ── Shaders ──────────────────────────────────────────────────────────────────

local GLSL4 = "#pragma language glsl4\n"             -- for the table, a storage buffer
local HEAD = "precision highp float;\n#define REACH " .. REACH .. "\n#define THICK " .. THICK .. ".0\n"

-- The table, and what every shader that reads it knows about it
local TABLE = [[
// Seven for each square. 0: what stands there (kind, 1 for "/" or -1, 1 if there is any light in this square).
// 1: the light it gives off by itself (color, how much). 2: where from, off its middle; how far from the middle the
// light on its sides starts to be seen. 3 to 6: light on its upper, right, lower and left side (color, brightness in the
// middle of the square: negative if it comes in there, for it fades on its way)
readonly buffer Squares { vec4 squares[]; };
uniform ivec3 grid;             // squares across and down, texels for each
]]

-- How much light there is at a distance, as in m/light.md: what the finished picture shows above the dark, of 255
local NEAR_KERNEL = [[
uniform float shadows;          // 0: as if nothing stood in the way
uniform vec3 ground_, foot_;    // see LOOKS
uniform vec2 edge_, shade_;
vec4 one, two;                  // the strongest light here and the strongest of another color: color, how much
vec3 oneAt, twoAt;              // where it comes from, and how far that is

float ground(float d)           // on the board, next to a beam
{
    d = max(d, 0.12);
    float b = max(0.0, 1.0 - d / 0.53);
    return (ground_.y * pow(max(0.0, 1.0 - d / ground_.x), ground_.z) + 100.0 * b * b * b) / 255.0;
}
float foot(float d)             // around a piece that has light of its own, from its middle
{
    return foot_.y * pow(max(0.0, 1.0 - d / foot_.x), foot_.z) / 255.0;
}

void offer(vec3 color, float much, vec3 at)
{
    if (much <= two.a) return;
    if (much > one.a)
    {
        if (distance(color, one.rgb) > 0.3) { two = one; twoAt = oneAt; }
        one = vec4(color, much); oneAt = at;
    }
    else if (distance(color, one.rgb) > 0.3) { two = vec4(color, much); twoAt = at; }
}

vec2 way(int q) { return q == 0 ? vec2(0.0, -1.0) : q == 1 ? vec2(1.0, 0.0) : q == 2 ? vec2(0.0, 1.0) : vec2(-1.0, 0.0); }

// How much of the light from s gets to p past what stands in between. Steel lets nearly nothing through, a mirror
// some, glass most of it; behind them it soon comes back from the sides
float past(vec2 p, vec2 s)
{
    vec2 ray = s - p;
    float len = max(length(ray), 0.001), left = 1.0;
    ray /= len;
    ivec2 low = max(ivec2(floor(min(p, s) - 0.45)), ivec2(0)), high = min(ivec2(floor(max(p, s) + 0.45)), grid.xy - 1);
    for (int y = low.y; y <= high.y; y++) for (int x = low.x; x <= high.x; x++)
    {
        vec4 head = squares[7 * (y * grid.x + x)];
        if (head.x < 0.5 || head.x > 4.5) continue;
        vec2 c = vec2(float(x), float(y)) + 0.5 - p;
        float along = dot(c, ray), aside = abs(ray.x * c.y - ray.y * c.x), blocks, lost;
        if (head.x > 1.5 && head.x < 2.5)               // a mirror: does the ray cross its line?
        {
            vec2 n = vec2(0.7071 * head.y, 0.7071);
            float a = dot(-c, n), b = dot(-c + ray * len, n);
            if (a * b >= 0.0) continue;
            along = len * a / (a - b);
            blocks = 1.0 - smoothstep(0.34, 0.50, length(-c + ray * along));
            blocks *= 1.0 - smoothstep(shade_.x, shade_.y, along);
            lost = 0.70;
        }
        else
        {
            float r = head.x < 1.5 ? 0.32 : 0.39;
            blocks = (1.0 - smoothstep(r - 0.08, r + 0.10, aside)) * smoothstep(0.0, 0.14, along) * smoothstep(0.0, 0.14, len - along);
            blocks *= 1.0 - smoothstep(shade_.x, shade_.y, along - r);
            lost = head.x > 3.5 ? 0.92 : 0.30;
        }
        left *= 1.0 - lost * blocks;
    }
    return left;
}

// p in squares from the corner of the table. lit: on the board, as it is added to the picture. edge: color and strength
// for an edge that is there. from: the way to where that comes from
void near(vec2 p, out vec4 lit, out vec4 edge, out vec4 from)
{
    one = two = vec4(0.0); oneAt = twoAt = vec3(0.0);
    ivec2 here = ivec2(floor(p));
    float most = max(ground_.x, foot_.x);
    int far = int(ceil(most));
    for (int y = max(0, here.y - far); y <= min(grid.y - 1, here.y + far); y++)
    for (int x = max(0, here.x - far); x <= min(grid.x - 1, here.x + far); x++)
    {
        vec2 c = vec2(float(x), float(y)) + 0.5, off = p - c;
        vec2 gap = max(abs(off) - 0.5, vec2(0.0));
        if (dot(gap, gap) > most * most) continue;
        int i = 7 * (y * grid.x + x);
        if (squares[i].z < 0.5) continue;
        vec4 own = squares[i + 1], where = squares[i + 2];
        if (own.a > 0.0)
        {
            vec2 at = c + where.xy;
            float d = distance(p, at);
            if (d < foot_.x) offer(own.rgb, own.a * foot(d), vec3(at, max(0.12, d - 0.15)));
        }
        for (int q = 0; q < 4; q++)
        {
            vec4 side = squares[i + 3 + q];
            if (side.a == 0.0) continue;
            vec2 d = way(q);
            float t = clamp(dot(off, d), where.z, 0.5), away = length(off - d * t);
            if (away >= ground_.x) continue;
            float bright = abs(side.a) * exp(side.a > 0.0 ? -0.0825 * t : 0.0825 * t);
            bright = min(1.0, bright) * (1.0 + 0.2 * clamp(bright - 1.12, 0.0, 1.0));
            if (min(side.r, min(side.g, side.b)) > 0.6) bright *= 0.75;         // white is bright enough
            offer(side.rgb, bright * ground(away), vec3(c + d * max(t, 0.10), away));
        }
    }
    float a = one.a, b = two.a;
    if (shadows > 0.5) { a *= past(p, oneAt.xy); b *= past(p, twoAt.xy); }
    if (b > a) { vec4 v = one; one = two; two = v; vec3 w = oneAt; oneAt = twoAt; twoAt = w; float k = a; a = b; b = k; }
    // Where two colors are about as strong there is little of either: they never make a third one, and never meet in a line
    float clear = a > 0.0 ? 0.3 + 0.7 * smoothstep(0.0, 0.7, (a - b) / a) : 0.0;
    lit = vec4(one.rgb * a * clear, 1.0);
    float d = oneAt.z, reach = max(0.0, (edge_.x - d) / (edge_.x - 0.55));
    float power = one.a > 0.0 ? min(1.0, one.a / max(0.0001, ground(d))) : 0.0;
    edge = vec4(one.rgb * power * (a / max(one.a, 0.0001)) * clear * min(1.385, pow(reach, edge_.y)), 1.0);
    vec2 to = oneAt.xy - p;
    from = vec4(to / max(0.001, length(to)), 0.0, 1.0);
}
]]

-- For the cascades: what one spot of the board gives off and swallows
local SCENE = [[
float box(vec2 p, float half_, float r)
{
    vec2 q = abs(p) - half_ + r;
    return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}
vec4 scene_(vec2 pixel)
{
    ivec2 at = ivec2(pixel), square = at / grid.z;
    vec4 color = vec4(0.0);
    if (square.x >= grid.x || square.y >= grid.y) return color;
    int i = 7 * (square.y * grid.x + square.x);
    float T = float(grid.z), most = 0.0;
    vec2 p = (vec2(at - square * grid.z) + 0.5) / T - 0.5;
    for (int q = 0; q < 4; q++)
    {
        vec4 side = squares[i + 3 + q];
        vec2 d = q == 0 ? vec2(0.0, -1.0) : q == 1 ? vec2(1.0, 0.0) : q == 2 ? vec2(0.0, 1.0) : vec2(-1.0, 0.0);
        float bright = min(1.0, abs(side.a)), wide = 0.08 + 0.06 * abs(side.a);
        float k = bright * clamp((0.5 * wide - abs(d.x * p.y - d.y * p.x)) * T + 0.5, 0.0, 1.0) * step(0.0, dot(p, d));
        if (k > most) { most = k; color.rgb = k * side.rgb; }                   // where two cross, the stronger one
    }
    vec4 head = squares[i], own = squares[i + 1];
    if (head.x > 0.5)
    {
        float d = head.x < 1.5 ? length(p) - 0.32                               // glass
            : head.x < 2.5 ? max(abs(p.x * 0.7071 * head.y + p.y * 0.7071) - 0.07, length(p) - 0.50)     // a mirror
            : head.x < 4.5 ? box(p, 0.375, 0.10)                                // a Block, or steel
            : abs(length(p) - 0.38) - 0.05;                                     // a ring
        float swallows = head.x < 1.5 ? 0.20 : head.x < 2.5 ? 0.60 : head.x < 3.5 ? 0.20 : head.x < 4.5 ? 1.0 : 0.14;
        color.a = swallows * clamp(0.5 - d * T, 0.0, 1.0);
        color.rgb = max(color.rgb, 0.75 * own.a * own.rgb * clamp((0.30 - length(p)) * T + 0.5, 0.0, 1.0));
    }
    return color;
}
]]

-- size: of the map in texels, and texels per square. level: number of the cascade, directions kept along one side of the
-- atlas, texels between its probes, is there one above it? range: from, to (squares), steps, mipmap of the scene
local KERNEL = [[
uniform highp sampler2D scene;
uniform highp sampler2D upper;
uniform highp vec4 size;
uniform highp vec4 level;
uniform highp vec4 range;

// What one texel of a cascade holds: the light that comes to one probe from one direction, the mean of four rays
vec4 cascade(vec2 pixel)
{
    vec2 tile = size.xy / level.z;
    vec2 which = floor(pixel / tile);
    vec2 at = (pixel - which * tile + 0.5) * level.z;
    float q = which.x + which.y * level.y;
    float rays = 4.0 * level.y * level.y;
    float ds = (range.y - range.x) / range.z;
    vec3 sum = vec3(0.0);
    for (int j = 0; j < 4; j++)
    {
        float r = 4.0 * q + float(j);
        float a = (r + 0.5) * 6.28318530718 / rays - 0.78539816340;
        vec2 dir = vec2(cos(a), sin(a));
        vec3 light = vec3(0.0);
        float through = 1.0;
        for (int s = 0; s < int(range.z); s++)
        {
            float d = range.x + (float(s) + 0.5) * ds;
            vec4 m = textureLod(scene, (at + dir * d * size.z) / size.xy, range.w);
            float k = 1.0 - d / REACH;
            light += through * m.rgb * (k * k * ds);
            through *= exp(-THICK * m.a * ds);
        }
        if (level.w > 0.5)
        {
            float side = 2.0 * level.y;
            vec2 there = tile * 0.5;
            vec2 spot = clamp(at / (2.0 * level.z), vec2(0.5), there - 0.5);
            vec2 kept = vec2(mod(r, side), floor(r / side));
            light += through * textureLod(upper, (kept * there + spot) / (2.0 * size.xy), 0.0).rgb;
        }
        sum += light;
    }
    return vec4(sum * 0.25, 1.0);
}

// What lands on the board from the four sides together, a little smoothed. As much as there is, but in the color of
// the side most of it comes from: two lights that land on the same spot don't mix there, or the board would show
// colors that nobody has made
vec4 together(vec2 pixel)
{
    vec3 sum = vec3(0.0);
    float all = 0.0, weights = 0.00001;
    for (int q = 0; q < 4; q++)
    {
        vec2 which = vec2(float(q - 2 * (q / 2)), float(q / 2));
        vec3 c = vec3(0.0);
        for (int i = 0; i < 4; i++)
        {
            vec2 off = vec2(float(i - 2 * (i / 2)), float(i / 2)) - 0.5;
            vec2 spot = clamp(pixel + 0.5 + off, vec2(0.5), size.xy - 0.5);
            c += 0.25 * textureLod(upper, (which * size.xy + spot) / (2.0 * size.xy), 0.0).rgb;
        }
        float most = max(c.r, max(c.g, c.b)), w = most * most;
        sum += c * w; weights += most * w; all += most;
    }
    return vec4(sum / weights * all * 0.25, 1.0);
}
]]

-- LÖVE has declared effect() before this code, in the precision a fragment shader starts with on OpenGL ES (Android). So
-- everything is worked out in paint(), and effect() only passes it on
local TAIL = "\n#ifdef PIXEL\n#ifdef GL_ES\nprecision mediump float;\n#endif\nvec4 effect(vec4 c, Image t, vec2 uv, vec2 sc) { return paint(VaryingTexCoord.xy, love_PixelCoord.xy); }\n#endif\n"
-- Fragment shaders cover a canvas with one square; texture coordinates run over it
local function fragment(what, before)
    return (before and GLSL4 or "") .. HEAD .. (before or KERNEL) .. "uniform highp vec2 target;\nvec4 paint(vec2 uv, vec2 sc) { return " .. what .. "(floor(uv * target)); }\n" .. TAIL
end
local GROUPS = "layout(local_size_x = 8, local_size_y = 8) in;\nlayout(rgba16f) uniform writeonly highp image2D result;\n"
local function compute(what, before)
    return HEAD .. (before or KERNEL) .. GROUPS
        .. "void computemain() { ivec2 p = ivec2(gl_GlobalInvocationID.xy); if (all(lessThan(p, imageSize(result)))) imageStore(result, p, " .. what .. "(vec2(p))); }\n"
end

local CODE = {
    c_near = HEAD .. TABLE .. NEAR_KERNEL .. GROUPS .. [[
layout(rgba16f) uniform writeonly highp image2D edges;
layout(rgba16f) uniform writeonly highp image2D ways;
void computemain()
{
    ivec2 p = ivec2(gl_GlobalInvocationID.xy);
    if (any(greaterThanEqual(p, imageSize(result)))) return;
    vec4 a, b, c;
    near((vec2(p) + 0.5) / float(grid.z), a, b, c);
    imageStore(result, p, a); imageStore(edges, p, b); imageStore(ways, p, c);
}]],
    -- With its own three outputs: LÖVE's eight and a storage buffer are too much for OpenGL here
    f_near = GLSL4 .. HEAD .. TABLE .. NEAR_KERNEL .. [[
uniform highp vec2 target;
#ifdef PIXEL
in highp vec4 VaryingTexCoord;
layout(location = 0) out vec4 lit_;
layout(location = 1) out vec4 edges_;
layout(location = 2) out vec4 ways_;
void pixelmain() { near((floor(VaryingTexCoord.xy * target) + 0.5) / float(grid.z), lit_, edges_, ways_); }
#endif]],
    c_scene    = compute("scene_", TABLE .. SCENE),
    f_scene    = fragment("scene_", TABLE .. SCENE),
    c_cascade  = compute("cascade"),
    c_together = compute("together"),
    f_cascade  = fragment("cascade"),
    f_together = fragment("together"),
    -- Light on the board. Added to what is there; lines cut into it catch more of it
    floor = [[
precision highp float;
uniform highp sampler2D lit;
uniform highp vec4 board;       // its size in squares, texels per square, pixels per square
uniform highp vec4 map;         // size of the map in texels, padding in squares, 1: with an edge, 0: fades away before it
uniform highp vec4 how;         // strength; light on a line of the board, of what is around it, and at most; 1: light that has been added up
vec4 paint(vec2 uv, vec2 sc)
{
    vec2 cell = uv * board.xy;
    vec3 light = textureLod(lit, (cell + map.z) * board.z / map.xy, 0.0).rgb * how.x;
    if (how.w > 0.5)
    {
        float most = max(light.r, max(light.g, light.b)) + 0.00001;
        light = most * pow(light / most, vec3(2.0)) / (1.0 + 0.9 * most);       // never white, never loud
    }
    vec2 off = abs(cell - 0.5 * board.xy) - 0.5 * board.xy;
    float inside;
    if (map.w > 0.5)
    {
        vec2 q = off + 0.25;
        inside = clamp(0.5 - (length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.25) * board.w, 0.0, 1.0);
        vec2 near = abs(fract(cell + 0.5) - 0.5) * board.w;
        float line = 1.0 - smoothstep(0.5, 1.5, min(near.x, near.y)), most = max(light.r, max(light.g, light.b));
        light *= 1.0 + line * min(how.y, how.z / max(most, 0.00001));
    }
    else inside = 1.0 - smoothstep(-0.4, 0.0, max(off.x, off.y));
    // Half a step of noise, or such dark slopes show bands
    float noise = fract(52.9829189 * fract(dot(sc, vec2(0.06711056, 0.00583715))));
    return vec4(light * inside + (noise - 0.5) / 255.0 * inside, 1.0);
}]] .. TAIL,
    -- Light on an edge that faces it (way 1), and what of it comes back out of the glass on the far side (way -1)
    rim = [[
precision highp float;
varying highp vec4 tint;
#ifdef VERTEX
uniform highp sampler2D edges;
uniform highp sampler2D ways;
uniform highp vec4 map;         // its size in texels, padding, texels per square
uniform highp vec4 piece;       // middle in squares, way, how much
vec4 position(mat4 transform_projection, vec4 v)
{
    vec2 n = VertexTexCoord.xy;
    if (dot(n, n) < 0.01) n = v.xy / max(0.001, length(v.xy));
    // The side that faces the light says what comes; the far side has only what is left of that
    vec2 at = (piece.xy + (piece.z > 0.0 ? v.xy + 0.08 * n : -0.42 * n) + map.z) * map.w / map.xy;
    vec2 from = textureLod(ways, at, 0.0).xy;
    float facing = max(0.0, dot(n, from) * piece.z);
    tint = vec4(textureLod(edges, at, 0.0).rgb * facing * facing * piece.w, smoothstep(0.0, 0.15, VertexColor.a));
    return transform_projection * v;
}
#endif
#ifdef PIXEL
vec4 paint(vec2 uv, vec2 sc) { return vec4(tint.rgb * tint.a, 1.0); }
#endif]] .. TAIL,
    -- The same for the cascades, which know the light from four sides
    rim_far = [[
precision highp float;
varying highp vec4 tint;
#ifdef VERTEX
uniform highp sampler2D dirs;
uniform highp vec4 map;
uniform highp vec4 piece;
vec4 position(mat4 transform_projection, vec4 v)
{
    vec2 n = VertexTexCoord.xy;
    if (dot(n, n) < 0.01) n = v.xy / max(0.001, length(v.xy));
    vec2 spot = clamp((piece.xy + v.xy + 0.14 * piece.z * n + map.z) * map.w, vec2(0.5), map.xy - 0.5);
    vec3 sum = vec3(0.0);
    float all = 0.0, weights = 0.00001;
    for (int q = 0; q < 4; q++)
    {
        vec2 d = q == 0 ? vec2(1.0, 0.0) : q == 1 ? vec2(0.0, 1.0) : q == 2 ? vec2(-1.0, 0.0) : vec2(0.0, -1.0);
        vec3 c = max(0.0, dot(n, d) * piece.z) * textureLod(dirs, (vec2(float(q - 2 * (q / 2)), float(q / 2)) * map.xy + spot) / (2.0 * map.xy), 0.0).rgb;
        float most = max(c.r, max(c.g, c.b)), w = most * most;
        sum += c * w; weights += most * w; all += most;
    }
    sum *= piece.w * all / weights;
    tint = vec4(sum / (1.0 + 0.6 * max(sum.r, max(sum.g, sum.b))), smoothstep(0.0, 0.15, VertexColor.a));
    return transform_projection * v;
}
#endif
#ifdef PIXEL
vec4 paint(vec2 uv, vec2 sc) { return vec4(tint.rgb * tint.a, 1.0); }
#endif]] .. TAIL,
}
for name, code in pairs(Glow.CODE) do CODE[name] = name:sub(1, 2) == "c_" and code or code .. TAIL end
function Light.code(name) return CODE[name] end

local shaders = {}
local function shader(name)
    if not shaders[name] then
        shaders[name] = (name:sub(1, 2) == "c_" and love.graphics.newComputeShader or love.graphics.newShader)(Light.code(name))
    end
    return shaders[name]
end
Light.shader = shader

-- ── The map of one board ─────────────────────────────────────────────────────

local maps = setmetatable({}, { __mode = "k" })
local square

local function canvas(w, h, extra)
    local o = { format = "rgba16f", dpiscale = 1 }
    for k, v in pairs(extra or {}) do o[k] = v end
    local c = love.graphics.newCanvas(w, h, o)
    c:setFilter("linear", "linear")
    c:setWrap("clamp", "clamp")
    return c
end

local ROW = 7
local function mapOf(view)
    local grid, T, kind = view.grid, Light.TEXELS, Light.look .. tostring(Light.compute)
    local m = maps[grid]
    if m and (m.T == T or m.glow) and m.kind == kind and m.gridW == grid.gridW and m.gridH == grid.gridH and m.room == grid.room then return m end
    local room, pad = grid.room or 0, PAD
    local w, h = (grid.gridW + 2 * room + 2 * pad) * T, (grid.gridH + 2 * room + 2 * pad) * T
    -- A small board with no ground under it: long light would show where it ends
    local short = view.w and not view.clip
    m = { T = T, kind = kind, short = short, far = Light.look == "far", gridW = grid.gridW, gridH = grid.gridH, room = room, pad = pad, w = w, h = h, bytes = 0 }
    if Light.look == "glow" then
        Glow.newMap(m, view, short and AROUND or PAD)
        maps[grid] = m
        return m
    end
    local write = Light.compute or nil
    local function new(cw, ch, mipmaps)
        m.bytes = m.bytes + cw * ch * 8 * (mipmaps and 4 / 3 or 1)
        return canvas(cw, ch, { computewrite = write, mipmaps = mipmaps })
    end
    local n = w / T * h / T * ROW
    m.data = love.data.newByteData(n * 16)
    m.zero = m.data:getString()
    m.buffer = love.graphics.newBuffer("floatvec4", n, { shaderstorage = true })
    m.bytes = m.bytes + n * 16
    m.lit = new(w, h)
    if m.far then
        m.scene = new(w, h, "manual")
        m.scene:setMipmapFilter("linear")
        m.ping, m.pong = new(2 * w, 2 * h), new(2 * w, 2 * h)
    else m.edges, m.ways = new(w, h), new(w, h) end
    maps[grid] = m
    return m
end
function Light.memory(view) local m = mapOf(view); return m.bytes, m.w, m.h end
function Light.forget(view) maps[view.grid] = nil end

local parsed = {}
local function place(key)
    local p = parsed[key]
    if not p then
        local x, y, d = key:match("^(-?%d+),(-?%d+),?(%u?)$")
        p = { tonumber(x), tonumber(y), d }
        if d ~= "" then p[4], p[5] = Style.dir(d) end
        parsed[key] = p
    end
    return p[1], p[2], p[3], p[4], p[5]
end

local FACES = { "N", "E", "S", "W" }
local SIDE, ACROSS = { N = 0, E = 1, S = 2, W = 3 }, { N = 2, E = 3, S = 0, W = 1 }
local function sum(b) return b and b.r + b.g + b.b or 0 end

-- The light that comes into a piece on a side
local function coming(view, x, y, f)
    local dx, dy = Style.dir(f)
    local b = view.beams[(x + dx) .. "," .. (y + dy) .. "," .. Style.opposite(f)]
    return sum(b) > 0.012 and not view.grid:getHole(x + dx, y + dy) and b or nil
end

-- What a piece gives off by itself: the light that leaves it, or that it keeps
local function glowOf(view, x, y, cell)
    if cell.type == "MIRROR" or cell.type == "WALL" and cell.config.look == "steel" then return end
    local best, most = nil, 0.012
    for _, f in ipairs(FACES) do
        local b = view.beams[x .. "," .. y .. "," .. f]
        if sum(b) > most then best, most = b, sum(b) end
    end
    if best then return best, most end
    if cell.type ~= "WALL" and (cell.type ~= "ORB" or #(cell.config.outputs or {}) > 0) then return end
    local all = { r = 0, g = 0, b = 0 }                 -- a Block, or an Orb without a point: all that comes in
    for _, f in ipairs(FACES) do
        local b = coming(view, x, y, f)
        if b then all.r, all.g, all.b = all.r + b.r, all.g + b.g, all.b + b.b end
    end
    if sum(all) > 0.012 then return all, sum(all) end
end

-- Is there light in it, wherever it comes from?
local function litAt(view, x, y, cell)
    if glowOf(view, x, y, cell) then return true end
    for _, f in ipairs(FACES) do if coming(view, x, y, f) then return true end end
    return false
end

local GLASS, MIRROR, BLOCK, STEEL, RING = 1, 2, 3, 4, 5
local function slashOf(cell) return (cell.config.orient == "NW" or cell.config.orient == "SE") and 1 or -1 end
-- As Style.beamAlpha, but not cut off at 1: it still fades on its way
local function strengthOf(I) return 1.12 * I ^ 0.55 end

-- 1. The table of the squares
local strongest = {}
local function writeTable(m, view)
    local data, across, down, off = m.data, m.w / m.T, m.h / m.T, m.pad + m.room
    local cells, grid = view.grid.cells, view.grid
    data:setString(m.zero)
    for k in pairs(strongest) do strongest[k] = nil end
    local function row(x, y)
        x, y = x + off - 1, y + off - 1
        if x >= 0 and y >= 0 and x < across and y < down then return ROW * (y * across + x) end
    end
    local function side(x, y, q, I, c, k)                 -- of two that run into each other the stronger one
        local at = row(x, y)
        if at and I > (strongest[at + q] or 0) then
            strongest[at + q] = I
            data:setFloat((at + 3 + q) * 16, c[1], c[2], c[3], k)
            data:setFloat(at * 16 + 8, 1)
        end
    end
    for key, beam in pairs(view.beams) do
        local I = sum(beam)
        if I > 0.012 then
            local x, y, d, dx, dy = place(key)
            if not grid:getHole(x, y) then                -- in its square a ring has light of its own, or none
                local c, k = Style.light(beam.r, beam.g, beam.b), strengthOf(I)
                if not cells[x .. "," .. y] then side(x, y, ACROSS[d], I, c, -k) end       -- where it comes in
                side(x, y, SIDE[d], I, c, k)
                if cells[(x + dx) .. "," .. (y + dy)] then side(x + dx, y + dy, ACROSS[d], I, c, -k * 0.92) end
            end
        end
    end
    local function own(at, c, much, x, y)
        data:setFloat((at + 1) * 16, c[1], c[2], c[3], much)
        data:setFloat((at + 2) * 16, x or 0, y or 0)
        data:setFloat(at * 16 + 8, 1)
    end
    for key, cell in pairs(cells) do
        local x, y = place(key)
        local at = row(x, y)
        if at then
            local kind = cell.type == "MIRROR" and MIRROR or cell.type == "WALL" and (cell.config.look == "steel" and STEEL or BLOCK) or GLASS
            data:setFloat(at * 16, kind, kind == MIRROR and slashOf(cell) or 0)
            data:setFloat((at + 2) * 16 + 8, kind == MIRROR and 0 or 0.28)
            if cell.type == "BOOSTER" then                -- the color it holds, where it holds it, as far as it is full
                local g = cell.glass
                if g and sum(g) > 0.02 then
                    local dx, dy = Style.dir(cell.config.feedFace)
                    own(at, Style.light(g.r, g.g, g.b), math.min(1, sum(g)), 0.12 * dx, 0.12 * dy)
                end
            elseif cell.type ~= "PRISM" then              -- each color of a Prism is only where it leaves
                local b, I = glowOf(view, x, y, cell)
                if b then
                    local dx, dy = 0, 0
                    if cell.type == "SOURCE" then dx, dy = Style.dir(cell.config.dir) end
                    own(at, Style.light(b.r, b.g, b.b), Style.beamAlpha(I), -0.13 * dx, -0.13 * dy)
                end
            end
        end
    end
    for _, hole in ipairs(grid:getHoles()) do             -- one that is lit is full of light, and shines
        local at = row(hole.x, hole.y)
        if at then
            data:setFloat(at * 16, RING)
            local beam = Goals.state(hole, view.beams) == "lit" and Goals.beamAt(hole, view.beams)
            if beam then own(at, Style.light(beam.r, beam.g, beam.b), Style.beamAlpha(sum(beam))) end
        end
    end
    m.buffer:setArrayData(data)
end

local original = {}
local function nothing() end

-- 2. From the table to the map
-- Runs a shader for every texel of a canvas, or of several of the same size
local function run(name, to, more, evenMore)
    local s, w, h = shader(name), to:getPixelDimensions()
    if Light.compute then
        s:send("result", to)
        if more then s:send("edges", more); s:send("ways", evenMore) end
        return love.graphics.dispatchThreadgroups(s, math.ceil(w / 8), math.ceil(h / 8), 1)
    end
    s:send("target", { w, h })
    if more then love.graphics.setCanvas(to, more, evenMore) else love.graphics.setCanvas(to) end
    love.graphics.discard()          -- or an iPhone fetches what was there from memory first
    love.graphics.setShader(s)
    love.graphics.draw(square, 0, 0, 0, w, h)
end

local function spreadLight(m)
    local prefix = Light.compute and "c_" or "f_"
    local first = shader(prefix .. (m.far and "scene" or "near"))
    first:send("Squares", m.buffer)
    first:send("grid", { m.w / m.T, m.h / m.T, m.T })
    if not m.far then
        first:send("shadows", Light.shadows and 1 or 0)
        for name, v in pairs(LOOKS[m.short and "near" or Light.look]) do first:send(name .. "_", v) end
        run(prefix .. "near", m.lit, m.edges, m.ways)
        m.made = true
        return
    end
    run(prefix .. "scene", m.scene)
    love.graphics.setShader(); love.graphics.setCanvas()
    m.scene:generateMipmaps()
    local s, from, size = shader(prefix .. "cascade"), m.pong, { m.w, m.h, m.T, 0 }
    for i = CASCADES - 1, 0, -1 do
        local to = from == m.ping and m.pong or m.ping
        local t0, t1 = NEAR * (4 ^ i - 1) / 3, NEAR * (4 ^ (i + 1) - 1) / 3
        s:send("scene", m.scene)
        s:send("upper", from)
        s:send("size", size)
        s:send("level", { i, 2 ^ (i + 1), 2 ^ i, i < CASCADES - 1 and 1 or 0 })
        s:send("range", { t0, t1, STEPS[i + 1], math.max(0, math.log((t1 - t0) / STEPS[i + 1] * m.T) / math.log(2)) })
        run(prefix .. "cascade", to)
        from = to
    end
    local last = shader(prefix .. "together")
    last:send("upper", from)
    last:send("size", size)
    run(prefix .. "together", m.lit)
    m.dirs, m.made = from, true
end

-- Has the light changed since last time? The solver makes new beams for a new board, and changes them in place while
-- glass fills
local function news(m, view)
    local n, k = 0, 1
    for _, b in pairs(view.beams) do
        n = n + b.r * k + b.g * (k + 0.37) + b.b * (k + 0.71)
        k = k % 97 + 1
    end
    if m.beams == view.beams and math.abs(n - (m.last or -1)) < 1e-4 then return false end
    m.beams, m.last = view.beams, n
    return true
end

local function plain(fn, ...)
    love.graphics.push("all")
    love.graphics.reset()
    love.graphics.setBlendState("add", "one", "zero")
    fn(...)
    love.graphics.pop()
end

local function squareMesh()
    square = square or love.graphics.newMesh({ { 0, 0, 0, 0 }, { 1, 0, 1, 0 }, { 0, 1, 0, 1 }, { 1, 1, 1, 1 } }, "strip", "static")
    return square
end
Glow.setup({ shader = shader, canvas = canvas, place = place, glowOf = glowOf, sum = sum, strengthOf = strengthOf, slashOf = slashOf, square = squareMesh, Goals = Goals })

-- what: only "table" or "spread", to measure one of them
function Light.make(view, what)
    squareMesh()
    local m = mapOf(view)
    if m.glow then
        if what == "spread" and m.made then Glow.spread(m, Light.shadows) else Glow.prepare(m, view, true, true, Light.shadows) end
        Light.updates = Light.updates + 1
        return m
    end
    if what ~= "spread" then writeTable(m, view) end
    if what ~= "table" then plain(spreadLight, m) end
    Light.updates = Light.updates + 1
    return m
end

-- Before anything is drawn on the screen, or an iPhone has to put the screen away and fetch it again
local function prepare(view)
    if not view or not view.beams or not view.grid then return end
    local m = mapOf(view)
    if m.glow then
        if Glow.prepare(m, view, news(m, view) or Light.always, Light.always, Light.shadows) then Light.updates = Light.updates + 1 end
    elseif news(m, view) or Light.always or not m.made then Light.make(view) end
end

Light.prepare = prepare

-- ── What takes its light from the map ────────────────────────────────────────

-- On a board that is seen from far away edges go first: from this size of a square, in points, to that
local function detail(view)
    local k = math.max(0, math.min(1, (view.cam.cs - 20) / 6))
    return k * k * (3 - 2 * k)
end

local function drawFloor(m, view)
    if m.glow then return Glow.floor(m, view, Light.strength, detail(view)) end
    local cam, g, pixels = view.cam, view.grid, love.graphics.getDPIScale()
    local w, h = g.gridW + 2 * m.room, g.gridH + 2 * m.room
    local s, k = shader("floor"), detail(view)
    s:send("lit", m.lit)
    s:send("board", { w, h, m.T, cam.cs * pixels })
    s:send("map", { m.w, m.h, m.pad, (view.clip or not view.w) and 1 or 0 })
    if m.far then s:send("how", { 4.4 * Light.strength, 0.9, 1, 1 })
    else s:send("how", { (0.5 + 0.5 * k) * Light.strength, 0.30 * k, 3 / 255, 0 }) end
    love.graphics.setShader(s)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(square, cam.x - m.room * cam.cs, cam.y - m.room * cam.cs, 0, w * cam.cs, h * cam.cs)
end

-- Edges of what isn't glass: { x, y, normal x, normal y }, made once
local frame, slab, bars
local function outlines()
    if frame then return end
    local function band(pts, width, closed)
        local v = {}
        for i = 1, #pts + (closed and 1 or 0) do
            local p = pts[(i - 1) % #pts + 1]
            for _, row in ipairs({ { -width, 0 }, { -width * 0.5, 1 }, { width * 0.5, 1 }, { width, 0 } }) do
                v[#v + 1] = { p[1] + p[3] * row[1], p[2] + p[4] * row[1], p[3], p[4], 1, 1, 1, row[2] }
            end
        end
        local map = {}
        for i = 0, #v / 4 - 2 do
            for r = 1, 3 do
                local q = i * 4 + r
                for _, k in ipairs({ q, q + 1, q + 4, q + 1, q + 5, q + 4 }) do map[#map + 1] = k end
            end
        end
        local mesh = love.graphics.newMesh(v, "triangles", "static")
        mesh:setVertexMap(map)
        return mesh
    end
    -- A square with round corners: half its side, how square it is
    local function box(half, n)
        local pts = {}
        for i = 0, 63 do
            local a = i * math.pi / 32
            local x, y = math.cos(a), math.sin(a)
            local r = half / (math.abs(x) ^ n + math.abs(y) ^ n) ^ (1 / n)
            local nx, ny = math.abs(x) ^ (n - 1) * (x < 0 and -1 or 1), math.abs(y) ^ (n - 1) * (y < 0 and -1 or 1)
            local len = math.sqrt(nx * nx + ny * ny)
            pts[i + 1] = { r * x, r * y, nx / len, ny / len }
        end
        return pts
    end
    frame, slab, bars = band(box(0.365, 9), 0.022, true), band(box(0.462, 10), 0.018, true), {}
    for _, k in ipairs({ 1, -1 }) do
        for side = -1, 1, 2 do
            local nx, ny, pts = k * side * 0.7071, side * 0.7071, {}
            for i = 0, 6 do
                local t = -0.34 + 0.68 * i / 6
                pts[#pts + 1] = { t + nx * 0.055, -t * k + ny * 0.055, nx, ny }
            end
            bars[k * 2 + side] = band(pts, 0.022)
        end
    end
end

-- The layers a piece of glass is made of, as the game draws them when it lights up: body, glow, rim
local caught = {}
local function layers(cell)
    local n, draw, dot = 0, love.graphics.draw, Style.glowDot
    love.graphics.draw = function(mesh) n = n + 1; caught[n] = mesh end
    Style.glowDot = nothing
    Pieces.flare(cell.type, cell.config, 0, 0, 1, Style.white, 1)
    love.graphics.draw, Style.glowDot = draw, dot
    if n == 3 then return caught[2], caught[3] end
end

local at4 = { 0, 0, 0, 0 }
local function edge(s, mesh, view, x, y, way, k)
    local cam = view.cam
    at4[1], at4[2], at4[3], at4[4] = x - 0.5, y - 0.5, way, k
    s:send("piece", at4)
    love.graphics.draw(mesh, cam.x + (x - 0.5) * cam.cs, cam.y + (y - 0.5) * cam.cs, 0, cam.cs, cam.cs)
end

-- Glass with light in it shows a color, and a ring asks for one: another color on their edge would be a lie. So only
-- what is neutral takes light. What steps back around a selected piece does so with its edges, see Grip.dim
local GLASS_EDGE, MIRROR_EDGE, STEEL_EDGE, SLAB_EDGE, BACK = 26 / 255, 27 / 255, 18 / 255, 12 / 255, 8 / 255
local function drawEdges(m, view)
    outlines()
    local s, k = m.glow and Glow.rim(m, Light.strength) or shader(m.far and "rim_far" or "rim"), detail(view) * Light.strength
    local GLASS_EDGE, MIRROR_EDGE, STEEL_EDGE, SLAB_EDGE, BACK = GLASS_EDGE, MIRROR_EDGE, STEEL_EDGE, SLAB_EDGE, BACK
    if m.glow then GLASS_EDGE, MIRROR_EDGE, STEEL_EDGE, SLAB_EDGE, BACK = unpack(Glow.EDGES); k = detail(view)
    elseif m.far then k = k * 72; s:send("dirs", m.dirs) else s:send("edges", m.edges); s:send("ways", m.ways) end
    if k <= 0 then return end
    if not m.glow then s:send("map", { m.w, m.h, m.pad + m.room, m.T }) end
    love.graphics.setShader(s)
    local fixed = view.fixed or view.level and view.level.fixed
    for _, p in pairs(fixed or {}) do edge(s, slab, view, p.x, p.y, 1, SLAB_EDGE * k * Grip.dim(view, p.x, p.y)) end
    for key, cell in pairs(view.grid.cells) do
        local x, y = place(key)
        if not litAt(view, x, y, cell) then
            local a = k * Grip.dim(view, x, y)
            if cell.type == "MIRROR" then
                local way = slashOf(cell)
                for side = -1, 1, 2 do edge(s, bars[way * 2 + side], view, x, y, 1, MIRROR_EDGE * a) end
            elseif cell.type == "WALL" and cell.config.look == "steel" then edge(s, frame, view, x, y, 1, STEEL_EDGE * a)
            else
                local _, rim = layers(cell)
                if rim then
                    edge(s, rim, view, x, y, 1, GLASS_EDGE * a)
                    edge(s, rim, view, x, y, -1, BACK * a)
                end
            end
        end
    end
end

-- Added to what is there
local function add(fn, ...)
    love.graphics.push("all")
    love.graphics.setBlendState("add", "one", "one")
    love.graphics.setColorMask(true, true, true, false)
    fn(...)
    love.graphics.pop()
end

-- Draws something of the game without the light it lays around things: that is in the map now
local function withoutHalos(fn, view, lines)
    local line, dot, spot, big = Style.glowLine, Style.glowDot, Style.glowSpot, 0.7 * view.cam.cs
    if lines then Style.glowLine, Style.glowDot = nothing, nothing end
    Style.glowSpot = function(x, y, r, ...) if r < big then return spot(x, y, r, ...) end end
    fn(view)
    Style.glowLine, Style.glowDot, Style.glowSpot = line, dot, spot
end

function Light.install()
    if original.draw then return end
    for _, name in ipairs({ "draw", "drawBeams", "drawHoles", "drawPieces" }) do original[name] = Renderer[name] end
    function Renderer.draw(view)
        if Light.on then
            if view.screen == "title" then prepare(view.door); prepare(view.other)
            elseif view.screen == "levels" then prepare(view.dial and view.dial.mini)
            elseif not view.screen then prepare(view) end
            if view.modal then prepare(view.modal.now); prepare(view.modal.after) end
        end
        original.draw(view)
    end
    local function on(view)
        local m = Light.on and maps[view.grid]
        return m and m.made and m or nil
    end
    function Renderer.drawBeams(view)
        local m = on(view)
        if not m then return original.drawBeams(view) end
        if Light.board then add(drawFloor, m, view) end
        if m.glow then return original.drawBeams(view) end          -- with its own shine, as today
        withoutHalos(original.drawBeams, view, true)
    end
    function Renderer.drawHoles(view)
        local m = on(view)
        if not m then return original.drawHoles(view) end
        if not m.glow then return withoutHalos(original.drawHoles, view) end
        -- A ring is drawn a little see-through. On a board with light on it, it would no longer have its own color: here it is
        -- drawn as solid as it looks on the dark
        local color, ground = Style.color, Style.board
        Style.color = function(c, a)
            if a and a >= 0.8 and a < 1 and Style.faded() == 1 then
                return love.graphics.setColor(ground[1] + (c[1] - ground[1]) * a, ground[2] + (c[2] - ground[2]) * a, ground[3] + (c[3] - ground[3]) * a, 1)
            end
            return color(c, a)
        end
        original.drawHoles(view)
        Style.color = color
    end
    function Renderer.drawPieces(view)
        local m = on(view)
        if not m then return original.drawPieces(view) end
        if m.glow then original.drawPieces(view) else withoutHalos(original.drawPieces, view) end
        if Light.edges then add(drawEdges, m, view) end
    end
end

Light.original = original
return Light

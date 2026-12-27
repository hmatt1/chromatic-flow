-- The shaders of Chromatic Flow. All of them are compiled as the game starts, or the first light on
-- a wall would make it stumble. If a phone can't, get() returns nil and that is drawn in a plainer
-- way instead.

local Shaders = {}

local CODE = {}

-- Light pouring into the glass of a booster from under its cap. Drawn on a glass mesh, in
-- cells. up points to the bolt the light comes from; level is how full it is, 0 to 1. The
-- light spreads in a round front from under the bolt. shimmer is the size of the slight
-- waves running out to it, 0 for none.
CODE.fill = [[
varying vec2 at;

#ifdef VERTEX
vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    at = vertex_position.xy;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec2 up;
uniform float level;
uniform float time;
uniform float shimmer;

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float along = dot(at, up);
    float across = dot(at, vec2(-up.y, up.x));
    float d = length(vec2(0.95 * across, max(0.0, 0.212 - along)));
    float front = 0.575 * level;
    float fill = 1.0 - smoothstep(front - 0.026, front + 0.026, d);
    // A little brighter just behind the front, until the glass is full. Squared by hand:
    // pow() of a negative number is undefined, and phones do take that literally.
    float z = (d - front + 0.03) / 0.04;
    float surface = exp(-z * z) * (1.0 - smoothstep(0.78, 1.0, level));
    float wave = 1.0 + shimmer * sin(4.0 * time - 22.0 * d);
    color.rgb *= 1.0 + 0.34 * surface + (wave - 1.0) * (1.0 - surface);
    color.a *= fill;
    return color;
}
#endif
]]

-- Heat in the groove of a steel wall. Texture coordinates run across the groove, -1 to 1.
-- Each spot is x, y and strength of light landing nearby, in cells; tints are their colours.
CODE.heat = [[
varying vec2 at;

#ifdef VERTEX
vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    at = vertex_position.xy;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec3 spots[6];
uniform vec3 tints[6];

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    vec3 sum = vec3(0.0);
    float heat = 0.0;
    for (int i = 0; i < 6; i++)
    {
        vec2 away = (at - spots[i].xy) / 0.62;
        float h = spots[i].z * exp(-dot(away, away));
        sum += tints[i] * h;
        heat += h;
    }
    float x = abs(texture_coords.x);
    float line = 1.0 - smoothstep(0.24, 0.40, x);
    float halo = 0.38 * (1.0 - x) * (1.0 - x);
    color.rgb *= sum / max(heat, 0.001);
    color.a *= min(1.0, heat) * max(line, halo);
    return color;
}
#endif
]]

-- A beam of light. Every stretch of beam is the same square, put in its place by the numbers that
-- Style's stretch() sends for it, so a whole board of beams is drawn in one go. Distances are in
-- cells, t along the beam and y across it, from the middle of the cell the stretch belongs to.
--
-- Swells move along the beam the way the light goes, like breath. Each one has a long wake that
-- rises to the crest, and a short nose in front, so its shape shows the direction even in a still
-- picture. It carries a glow along, in the colour of the beam, that trails behind it like a
-- comet's. No two in a row are alike: each has its own height, length, and space in front of it,
-- in an order the eye can't follow. After 16 of them, 48 cells or half a minute, it starts again.
--
-- They are counted along the way from the Light, which keeps them unbroken round corners and
-- through pieces: see Style.flowAt. Style.swellAt is the same for phones without this shader.
--
-- Two beams that run into each other head-on stop there, a hair apart. Each is pushed out to the
-- sides and a little back, like water from two hoses, and more so whenever a swell arrives. Each
-- rectangle draws only its own light, so the colours never lie over each other.
CODE.beam = [[
varying LOVE_HIGHP_OR_MEDIUMP vec4 path;
varying LOVE_HIGHP_OR_MEDIUMP vec4 strength;
varying LOVE_HIGHP_OR_MEDIUMP vec4 destination;
varying LOVE_HIGHP_OR_MEDIUMP vec2 shine;

#ifdef VERTEX
// Five for each stretch: the middle of its cell, and a cell's length the way it goes; t from and to, half
// its height, softness of the edge; brightness coming in and going out, how far the swells have moved
// (negative: none), where this beam runs into another one (1000: nowhere); colour coming in, where the
// glow may start; colour going out, where the glow ends
uniform vec4 stretches[5 * MANY];

vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    int i = 5 * love_InstanceID;
    vec4 place = stretches[i], size = stretches[i + 1], power = stretches[i + 2], from = stretches[i + 3], to = stretches[i + 4];
    path = vec4(mix(size.x, size.y, vertex_position.x), mix(-size.z, size.z, vertex_position.y), power.z, size.w);
    destination = vec4(to.rgb, power.w);
    shine = vec2(from.w, to.w);
    VaryingColor.rgb *= from.rgb;
    // As in Style.beamWidth and Style.beamAlpha. Powers are costly, so not for every pixel.
    vec2 I = max(power.xy, vec2(0.0));
    strength = vec4(0.07 * pow(I, vec2(0.60)), 1.12 * pow(I, vec2(0.55)));
    vertex_position.xy = place.xy + place.zw * path.x + vec2(-place.w, place.z) * path.y;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
// How much wider the beam is at t, and how much glow there is. Every swell has three cells to
// itself and is over before they end, so nothing jumps from one to the next.
vec2 swellAt(float t)
{
    LOVE_HIGHP_OR_MEDIUMP float s = mod(t - path.z, 48.0);
    float i = floor(s / 3.0);
    float later = fract((2.0 * i * i + 7.0 * i) / 16.0);        // where in its cells the crest is
    float size = fract((2.0 * i * i + 9.0 * i + 8.0) / 16.0);
    float x = s - 3.0 * i - (1.29 + 1.33 * later);              // from the crest, negative behind it
    float wake = clamp(1.0 + x / (1.12 + 1.17 * later), 0.0, 1.0);
    // Never below zero, not even by rounding: sqrt() of that is undefined
    float swell = max(0.0, wake * wake * (1.0 - smoothstep(0.0, 0.17 + 0.16 * size, x)));
    return vec2((0.37 + 0.48 * size) * swell, (0.88 + 0.67 * size) * sqrt(swell));
}

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float t = path.x;
    float k = smoothstep(-0.22, 0.22, t);           // from what comes in to what goes out
    vec2 fade = exp(vec2(-0.0900, -0.0825) * t);    // light fades by exp(-0.15 t); 0.60 and 0.55 of that
    float width = 0.08 + mix(strength.x, strength.y, k) * fade.x;
    vec2 solid = min(vec2(1.0), strength.zw * fade.y);
    float moving = step(0.0, path.z);               // 0 for an even beam
    vec2 swell = moving * swellAt(t);
    float radius = 0.5 * width * (1.0 + mix(0.60, 0.20, smoothstep(0.15, 0.30, width)) * swell.x);

    float y = abs(path.y);
    float edge = y - radius;
#if MANY > 1
    float before = 1.0;           // the glow ends softly where the other beam starts
    if (destination.w < 100.0)
    {
        float left = destination.w - t;                 // to where they meet
        before = clamp(left / 0.12, 0.0, 1.0);
        float push = 0.62 * moving * swellAt(destination.w).y;       // of the swell that gets there now
        float reach = min(0.56, (0.22 + 1.30 * width) * (1.0 + 0.30 * push));
        float face = 0.014 + 0.75 * y * y;              // bent back, away from the other one
        float spray = (0.07 + 0.42 * width) * max(0.0, 1.0 - y / reach)
                    * (1.0 + 0.25 * moving * sin(3.14159265 * (6.0 * y - 2.0 * path.z)));
        float out_there = max(abs(left - face - 0.5 * spray) - 0.5 * spray, y - reach);
        // One shape with the beam, without a corner between them
        float h = clamp(0.5 + 0.5 * (out_there - edge) / 0.08, 0.0, 1.0);
        edge = max(mix(out_there, edge, h) - 0.08 * h * (1.0 - h), face - left);
    }
#endif
    float inside = clamp(0.5 - edge / (2.0 * path.w), 0.0, 1.0) ;

#if MANY > 1
    // The glow that travels with a crest
    float closeness = clamp(1.0 - max(0.0, edge) / (0.14 + 0.9 * width), 0.0, 1.0);
    float glow = 0.46 * swell.y * closeness * closeness * closeness
               * smoothstep(shine.x, shine.x + 0.35, t) * (1.0 - smoothstep(shine.y - 0.14, shine.y, t)) * before;
    inside = max(inside, glow);
#endif
    return vec4(mix(color.rgb, destination.rgb, k), color.a * mix(solid.x, solid.y, k) * inside);
}
#endif
]]

-- As many stretches as the board's are drawn at a time, and the same for a single one inside a piece:
-- nothing runs into it there, and glass has a glow of its own
Shaders.MANY = 64
CODE.beam_one = "#define MANY 1\n" .. CODE.beam
CODE.beam = "#define MANY " .. Shaders.MANY .. "\n" .. CODE.beam

local compiled = {}
function Shaders.get(name)
    if compiled[name] == nil then
        local ok, shader = pcall(function() return love.graphics.newShader(CODE[name]) end)
        compiled[name] = ok and shader or false
        if not ok and love.graphics.newShader then print("[Chromatic Flow] no " .. name .. " shader: " .. tostring(shader)) end
    end
    return compiled[name] or nil
end

function Shaders.compile()
    for name in pairs(CODE) do Shaders.get(name) end
end

return Shaders

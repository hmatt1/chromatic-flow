-- The shaders of Chromatic Flow. All of them are compiled as the game starts, or the first light on
-- a wall would make it stumble. If a phone can't, get() returns nil and that is drawn in a plainer
-- way instead.

local Shaders = {}

local CODE = {}

-- The color of a full piece of glass, in place of its body and glow. Light
-- gathers on the far side of the hollow, just inside the dark turn of the rim.
CODE.glass = [[
varying float point;
#ifdef VERTEX
vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    point = smoothstep(0.30, 0.39, max(abs(vertex_position.x), abs(vertex_position.y)));
    VaryingColor = vec4(ConstantColor.rgb, ConstantColor.a * VertexColor.a);
    return transform_projection * vertex_position;
}
#endif
#ifdef PIXEL
uniform vec3 ray;             // direction of the light and how much of it there is
vec4 effect(vec4 color, Image tex, vec2 p, vec2 screen_coords)
{
    float r = length(p);
    float far = smoothstep(0.02, 0.78, dot(p, ray.xy));
    float arc = smoothstep(0.48, 0.89, r) * (1.0 - smoothstep(0.87, 0.96, r));
    float rim = smoothstep(0.94, 1.0, r);
    float light = arc * (0.25 + 0.66 * far) + 0.85 * rim;
    color.rgb *= 0.19 + ray.z * mix(light, 0.93, point);
    return color;
}
#endif
]]

-- The light a Boost holds, and what it does to the beam. Drawn on a glass mesh, in cells. up points to the bolt, along
-- the way the beam goes; level is how full it is, 0 to 1, and it fills in a round front from under the bolt.
-- work: how much of it joins the beam, 0 to 1, how much of the beam it holds back, how far that has run, and 1; or 0 for
-- the color as it is, only as far as the glass is full.
-- What joins runs down from the bolt, bends and goes out with the beam: the ways of water round a corner. All other
-- light in the glass is darker then, so that both can be seen. What holds back stands still, bright and full
CODE.fill = [[
varying vec2 at;
varying float edge;

#ifdef VERTEX
vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    at = vertex_position.xy;
    edge = smoothstep(0.27, 0.62, VertexColor.r);        // glass is lighter there, see bodyShade in glass.lua
    VaryingColor = vec4(ConstantColor.rgb, ConstantColor.a * VertexColor.a);
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec2 up;
uniform vec2 along;
uniform float level;
uniform LOVE_HIGHP_OR_MEDIUMP vec4 work;

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float v = dot(at, up), u = dot(at, along);
    float d = length(vec2(0.95 * u, max(0.0, 0.212 - v)));
    float front = 0.575 * level;
    float fill = 1.0 - smoothstep(front - 0.026, front + 0.026, d);
    if (work.w > 0.5)
    {
        float join = work.x, hold = work.y;
        vec2 q = vec2(u + 0.105, max(0.0, v + 0.005));
        float way = q.x * q.y / 0.046;                       // 0 to 1 across the stream: the same all along it
        float stream = smoothstep(-0.02, 0.22, way) * (1.0 - smoothstep(0.72, 1.12, way)) * step(0.0, q.x);
        float gone = 0.5 * (q.x * q.x - q.y * q.y);          // and how far along it
        float run = 0.5 + 0.5 * sin(44.0 * gone - work.z + 2.0 * way);
        vec2 plain = mix(mix(vec2(0.38, 0.52), vec2(0.12, 0.58), join), vec2(0.34, 0.64), hold);
        // Light that can't leave pools against the stopped beam and the far shoulder.
        float pressure = (1.0 - smoothstep(0.0, 0.14, abs(u - 0.015 + v*v))) * (1.0 - smoothstep(0.09, 0.25, abs(v)));
        float lit = max(plain.x + plain.y * edge + hold * pressure * 0.55, join * stream * (0.65 + 0.29 * run));
        if (work.w > 1.5) lit = max(0.24 + 0.46 * edge, stream * (0.52 + 0.34 * run));  // clear glass in the tray
        color.rgb *= lit;
    }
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

-- A beam of light. Every stretch of beam is the same strip, put in its place by the numbers that
-- Style's stretch() sends for it, so a whole board of beams is drawn in one go. Distances are in
-- cells, t along the beam and y across it, from the middle of the cell the stretch belongs to.
--
-- Light can come in waves; how much of them there is, see Style.flows: none where a beam is made of motes. The beam itself swells gently, the same on both sides. The light around it has
-- waves of its own on each side, out of step, so it winds from one side to the other; they are quicker
-- than the swells, run up on one, are highest on top of it, and leave it behind. So no wave keeps its
-- shape on its way. All of them rise slowly and fall off steeply in front: that shows the direction
-- even in a still picture. How steeply changes too, they lean and straighten up again.
--
-- They are counted along the way from the Light, which keeps them unbroken round corners and
-- through pieces: see Style.flowAt. Style.wavesAt is the same for whatever isn't drawn with this.
-- They are worked out for the corners of the strip only, 16 times along a cell, and not for every pixel.
--
-- Two beams that run into each other head-on stop there, a hair apart, pressed flat against each other.
-- Each opens like a trumpet, wider whenever a wave arrives. Each strip draws only its own light, so the
-- colours never lie over each other.
CODE.beam = [[
varying LOVE_HIGHP_OR_MEDIUMP vec3 path;
varying LOVE_HIGHP_OR_MEDIUMP vec4 strength;
varying LOVE_HIGHP_OR_MEDIUMP vec4 destination;
varying LOVE_HIGHP_OR_MEDIUMP vec4 wave;
varying LOVE_HIGHP_OR_MEDIUMP vec4 meeting;

#ifdef VERTEX
// Five for each stretch: the middle of its cell, and a cell's length the way it goes; t from and to, half
// its height, softness of the edge; brightness coming in and going out, how far the waves have moved
// (negative: none), where this beam runs into another one (1000: nowhere; in glass, the path or how
// much is held back instead); colour coming in, how far
// everything has moved; colour going out, where the light around it ends
uniform vec4 stretches[5 * MANY];

//WAVES<
// One wave after the other, each 1 long: it rises to its crest, and falls off in front, in this share of it
float crest(float p, float front)
{
    float q = fract(p), up = min(1.0, q / (1.0 - front));
    return up * up * (1.0 - smoothstep(1.0 - front, 1.0, q));
}

// How much wider the beam is at each edge, and how high the light around it stands there. s: where along
// the way, counted with the flow; clock: how far that has come. After 48 cells the waves are the same, but
// not at the same time
uniform vec2 flows;             // how much of the swells there is, and of the waves in the light around: see Style.flows
vec4 waves(float s, float clock)
{
    float slow = sin(0.1308996939 * (5.0 * s + 2.5 * clock));
    float swell = crest(0.2708333333 * s + 0.16 * slow, 0.24 + 0.10 * slow);
    float p = 0.4375 * (s - 0.25 * clock) + 0.12 * slow;
    vec2 side = vec2(crest(p, 0.30 - 0.10 * slow), crest(p + 0.46 + 0.10 * slow, 0.30 + 0.10 * slow));
    vec2 light = (0.55 + 0.60 * swell) * side + 0.22 * swell;
    light = mix(vec2(0.30), light, flows.y);
    return vec4((vec2(0.52 * swell - 0.195) + 0.22 * light) * flows.x, light);
}
//WAVES>

vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    int i = 5 * love_InstanceID;
    vec4 place = stretches[i], size = stretches[i + 1], power = stretches[i + 2], from = stretches[i + 3], to = stretches[i + 4];
    float moving = step(0.0, power.z);              // 0 for an even beam
    path = vec3(mix(size.x, size.y, vertex_position.x), mix(-size.z, size.z, vertex_position.y), size.w);
#if MANY == 1 && !defined(WORK)
    if (power.w == 1.0) path.x += 0.14 * vertex_position.x;  // room to wind past the middle
#endif
    destination = vec4(to.rgb, power.w);
    VaryingColor.rgb *= from.rgb;
    wave = moving * waves(path.x - power.z, from.w);
    // At a piece the light around a beam comes up out of the glass, and goes down into it
    wave.zw *= max(1.0 - step(0.0, size.x), smoothstep(0.0, 0.45, path.x)) * (1.0 - smoothstep(to.w - 0.40, to.w, path.x));
    meeting = moving * waves(power.w - power.z, from.w);
    // As in Style.beamWidth and Style.beamAlpha. A power is costly, so not for every pixel.
    vec2 I = max(power.xy, vec2(0.0));
    strength = vec4(0.095 * I, 1.12 * pow(I, vec2(0.55)));
    vertex_position.xy = place.xy + place.zw * path.x + vec2(-place.w, place.z) * path.y;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float t = path.x;
    float across = path.y;
#if MANY == 1 && !defined(WORK)
    float lens = destination.w;
    if (lens < 3.0)
    {
        // Unwind the Orb to find the strand. A turn through 2 atan(a), still
        // straight at the bevel, tight at the heart. Same curve in energy.lua.
        float r = length(path.xy);
        float a = lens == 1.0 ? 1.15 * (1.0 - smoothstep(0.028, 0.25, r))
                              : -0.12 * (1.0 - smoothstep(0.04, 0.32, r));
        vec2 turn = vec2(1.0 - a*a, 2.0 * a) / (1.0 + a*a);
        t = dot(path.xy, turn);
        across = dot(path.xy, vec2(-turn.y, turn.x)) / mix(0.42, 1.0, smoothstep(0.0, 0.24, r));
    }
    else if (lens == 4.0 || lens == 5.0)
    {
        // A quarter circle from the Prism's flat side, tangent to the exit.
        float side = lens == 4.0 ? -path.y : path.y;
        across = t < 0.13 ? length(vec2(t - 0.13, 0.13 - min(side, 0.13))) - 0.13 : -side;
        across = max(abs(across), side - 0.13);
    }
#endif
#ifdef WORK
    // What a Boost strengthens gets wider where the light from its bolt joins. What it holds back is pressed flat
    // against the color in the glass, as against another beam, and what is left of it goes on from there
    float hold = max(0.0, destination.w), left = -0.02 - 0.5 * path.y * path.y - t;
    float k = mix(smoothstep(-0.13, 0.13, t), 1.0 - smoothstep(-0.03, 0.0, left), hold);
#else
    float k = smoothstep(-0.22, 0.22, t);           // from what comes in to what goes out
#endif
    vec2 fade = exp(vec2(-0.1500, -0.0825) * t);    // light fades by exp(-0.15 t), and how solid it is by 0.55 of that
    float width = 0.065 + mix(strength.x, strength.y, k) * fade.x;
    vec2 solid = min(vec2(1.0), strength.zw * fade.y);
    float side = step(0.0, across);                 // each edge has waves of its own
    vec2 swell = mix(wave.xz, wave.yw, side);
    float radius = 0.5 * width * (1.0 + mix(0.72, 0.38, smoothstep(0.15, 0.32, width)) * swell.x);

    float y = abs(across);
#ifdef WORK
    // Leave a line of glass between the pressure front and the bolt.
    radius += hold * min(0.075 + 0.50 * width, max(0.0, 0.18 - radius)) * exp(-max(left, 0.0) / 0.038) * (1.0 - k);
#endif
    float edge = y - radius;
#if MANY > 1
    float before = 1.0;           // the glow ends softly where the other beam starts
    if (destination.w < 100.0)
    {
        float left = destination.w - t;                 // to where they meet
        before = clamp(left / 0.10, 0.0, 1.0);
        float push = mix(meeting.z, meeting.w, side);   // of the wave that gets there now
        float open = (0.12 + 0.90 * width) * (0.60 + 1.10 * push);
        float bell = open * exp(-max(left, 0.0) / 0.075);
        float face = 0.012 + 1.6 * y * y * y;           // flat in the middle, and a little back further out
        // As far from the edge as it looks, though the bell is so steep
        edge = max((edge - bell) / sqrt(1.0 + 178.0 * bell * bell), face - left);
    }
#endif
    float inside = clamp(0.5 - edge / (2.0 * path.z), 0.0, 1.0);

    color.rgb = mix(color.rgb, destination.rgb, k);
#if MANY > 1
    // The light around it: a soft slope, as high as the wave there
    float closeness = clamp(1.0 - max(0.0, edge) / (0.02 + (0.10 + 0.95 * width) * swell.y), 0.0, 1.0);
    float glow = 0.74 * closeness * closeness * min(1.0, 2.0 * swell.y) * before;
    inside = max(inside, glow);
#else
    // In glass light sinks below the surface. The outside of the strand
    // catches the light and the middle is clear enough to see the motes.
#ifdef WORK
    float depth = smoothstep(-0.28, -0.15, t) * (1.0 - smoothstep(0.18, 0.36, t)) * (1.0 - 0.78 * hold) * step(0.0, destination.w);
    inside = max(inside, 0.30 * depth * (1.0 - smoothstep(0.0, 0.052, edge)));
    color.rgb = mix(color.rgb, vec3(1.0), hold * 0.26 * (1.0 - smoothstep(0.0, 0.035, abs(left))));
#else
    float depth = lens < 8.0 ? 1.0 - smoothstep(0.18, 0.32, abs(t)) : 0.0;
    inside = max(inside, depth * 0.32 * (1.0 - smoothstep(0.0, 0.078, edge)));
    if (lens < 3.0) inside *= smoothstep(0.0, 0.085, lens == 1.0 ? -t : t);
    if (lens == 6.0) inside *= smoothstep(-0.13, 0.09, t);
    if (lens == 7.0)
    {
        float d = smoothstep(-0.38, -0.02, t);
        inside = mix(inside, 1.0 - smoothstep(0.0, 0.26, y), d) * (1.0 - d*d);
    }
#endif
    float edgeLight = smoothstep(0.34, 0.91, y / radius);
    inside *= 1.0 - depth * (0.34 - 0.32 * edgeLight);
    color.rgb = mix(color.rgb, vec3(1.0), depth * 0.31 * edgeLight);
#endif
    return vec4(color.rgb, color.a * mix(solid.x, solid.y, k) * inside);
}
#endif
]]

-- As many stretches as the board's are drawn at a time, and the same for a single one inside a piece:
-- nothing runs into it there, and glass has a glow of its own
Shaders.MANY = 64
CODE.beam_one = "#define MANY 1\n" .. CODE.beam
CODE.beam_boost = "#define WORK\n" .. CODE.beam_one           -- inside a Boost
CODE.beam = "#define MANY " .. Shaders.MANY .. "\n" .. CODE.beam

-- The waves alone, and how much of them there is to see in the thickness, for whoever follows them: see energy.lua
Shaders.WAVES = CODE.beam:match("//WAVES<(.-)//WAVES>")
Shaders.SWELL = assert(CODE.beam:match("float radius = 0%.5 %* width %* %(1%.0 %+ (.-) %* swell%.x%)"))

-- One that belongs to somebody else, see finale_view.lua. Compiled with all the others
function Shaders.add(name, code) CODE[name] = code end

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

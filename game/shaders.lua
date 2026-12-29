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

-- The light a Boost holds, and what it does to the beam. Drawn on a glass mesh, in cells. up points to the neck, along
-- the way the beam goes; level is how full it is, 0 to 1, and it soaks in from the neck in a round, soft front.
-- work: how much of it joins the beam, 0 to 1, how much of the beam it holds back, how far that has run, and 1; or 0 for
-- the color as it is, only as far as the glass is full.
-- What joins runs down from the neck, bends and goes out with the beam: the ways of water round a corner. The glass has its
-- color all through, also without a beam, and is lighter around one that goes through. Next to what it holds back it is dark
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
    float front = 0.66 * level;
    float fill = smoothstep(0.0, 0.06, level) * (1.0 - smoothstep(front - 0.10, front + 0.03, d));
    if (work.w > 0.5)
    {
        float join = work.x, hold = work.y;
        vec2 q = vec2(u + 0.105, max(0.0, v + 0.005));
        float way = q.x * q.y / 0.046;                       // 0 to 1 across the stream: the same all along it
        float stream = smoothstep(-0.02, 0.22, way) * (1.0 - smoothstep(0.72, 1.12, way)) * step(0.0, q.x);
        float gone = 0.5 * (q.x * q.x - q.y * q.y);          // and how far along it
        float run = 0.5 + 0.5 * sin(44.0 * gone - work.z + 2.0 * way);
        // One body of dye, shaded across the glass by the room. Only the
        // lower curve catches a bright band, even when the glass only remembers.
        float r = length(texture_coords);
        float down = at.y + 0.35 * at.x;
        float arc = smoothstep(0.48, 0.87, r) * (1.0 - smoothstep(0.86, 0.99, r));
        float low = smoothstep(-0.02, 0.25, down);
        float lit = 0.54 - 0.15 * smoothstep(-0.28, 0.18, down) + arc * 0.58 * low + 0.48 * smoothstep(0.93, 1.0, r);
        lit += 0.32 * (1.0 - smoothstep(0.0, 0.10, abs(d - front + 0.07))) * (1.0 - smoothstep(0.50, 0.66, front));
        // It lights up around a beam that goes through, and is dark where another one is pressed against it
        float beside = exp(-v * v / 0.022) * smoothstep(-0.30, 0.10, u);
        lit = max(lit + 0.21 * join * beside, join * stream * (0.58 + 0.24 * run));
        lit *= 1.0 - 0.68 * smoothstep(0.0, 0.42, hold) * exp(-max(0.0, u + 0.055 + 2.10 * v * v) / 0.035) * (1.0 - smoothstep(0.17, 0.24, abs(v)));
        if (work.w > 1.5) lit = 0.16 + 0.40 * edge + 0.62 * smoothstep(0.02, 0.36, v) * (1.0 - smoothstep(0.06, 0.17, abs(u)));  // clear glass in the tray: light comes down the neck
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
-- A beam is even: its width is its strength, and what flows in it are its motes, see energy.lua. Only where it has none (a small
-- board, a board seen from far away, a phone that can't) it swells gently: slow to rise, steep in front, so it shows which way
-- light goes. The swells are counted along the way from the Light, which keeps them unbroken round corners and through pieces: see
-- Style.flowAt. Style.swellAt is the same for whatever isn't drawn with this. They are worked out for the corners of the strip only.
--
-- Two beams that run into each other head-on stop there, a hair apart, pressed flat against each other.
-- Each opens like a trumpet. Each strip draws only its own light, so the
-- colours never lie over each other.
CODE.beam = [[
varying LOVE_HIGHP_OR_MEDIUMP vec3 path;
varying LOVE_HIGHP_OR_MEDIUMP vec4 strength;
varying LOVE_HIGHP_OR_MEDIUMP vec4 destination;
varying LOVE_HIGHP_OR_MEDIUMP vec3 wave;        // how much wider it is; how high the light beside it stands; does it move at all?

#if MANY == 1
//OPTICS<
// A wide beam fits inside glass, then regains its width at the edge.
float strand(float w, float t, float room)
{
    return w - 0.88 * max(0.0, w - room) * (1.0 - smoothstep(0.16, 0.35, abs(t)));
}
// In the frame of the exit. Each edge of a lane (or mote in it) has its
// own quarter ellipse tangent to both banks. Across is straight through.
vec2 river(float t, float bend, vec2 ends, vec2 banks, vec2 shares, vec2 radii)
{
    float enter = max(0.0, 1.0 - t / 0.25);
    float leave = max(0.0, (t - 0.625) / 0.375);
    if (bend == 0.0)
    {
        return vec2(mix(ends.x, ends.y, t), mix(banks.x, banks.y, smoothstep(0.20, 0.57, t)));
    }
    float a = clamp((t - 0.25) / 0.375, 0.0, 1.0) * 1.57079633;
    vec2 corner = vec2(0.125, 0.206);
    if (shares.y == 1.0) corner = shares.x == 1.0 ? vec2(min(0.20, radii.x + radii.y)) : corner.yx;
    if (shares.x < 1.0 && shares.y < 1.0) corner = vec2(0.115);
    corner.y *= bend;
    vec2 p = corner + (vec2(bend * banks.x, banks.y) - corner) * vec2(cos(a), sin(a));
    p.y -= enter * (bend * ends.x + corner.y);
    p.x += leave * (ends.y - corner.x);
    return p;
}
vec2 riverRadii(float t, vec2 radii)
{
    vec2 room = smoothstep(vec2(0.0), vec2(0.24), vec2(t, 1.0 - t));
    return mix(radii, min(radii, vec2(0.108, 0.158)), room);
}
//OPTICS>
//JOIN<
float joined(float t, vec2 shares)
{
    // Two adjacent inlets meet sooner, where their two bends touch.
    if (shares.y == 1.0) return smoothstep(0.28, 0.60, t);
    return smoothstep(shares.x < 1.0 ? 0.44 : 0.60, 0.94, t);
}
//JOIN>
#endif

#ifdef VERTEX
// Five for each stretch: the middle of its cell, and a cell's length the way it goes; t from and to, half
// its height, softness of the edge; brightness coming in and going out, how far the swells have moved
// (negative: none), where this beam runs into another one (1000: nowhere; in glass, the path or how
// much is held back instead); colour coming in, how far
// everything has moved; colour going out, where the light around it ends
uniform vec4 stretches[5 * MANY];

//WAVES<
// How much wider the beam is there, 1 being twice as wide. It rises slowly and falls off in front, one after the other. s: where
// along the way, counted with the flow; clock: how far that has come. After 48 cells it is the same, but not at the same time
uniform float swells;           // how much of them there is: see Style.swells
float swellAt(float s, float clock)
{
    float slow = sin(0.1308996939 * (5.0 * s + 2.5 * clock));
    float front = 0.24 + 0.10 * slow, q = fract(0.2708333333 * s + 0.16 * slow), up = min(1.0, q / (1.0 - front));
    return (0.52 * up * up * (1.0 - smoothstep(1.0 - front, 1.0, q)) - 0.129) * swells;
}
//WAVES>

vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    int i = 5 * love_InstanceID;
    vec4 place = stretches[i], size = stretches[i + 1], power = stretches[i + 2], from = stretches[i + 3], to = stretches[i + 4];
    float moving = step(0.0, power.z);              // 0 for an even beam
    path = vec3(mix(size.x, size.y, vertex_position.x), mix(-size.z, size.z, vertex_position.y), size.w);
    destination = vec4(to.rgb, power.w);
    VaryingColor.rgb *= from.rgb;
#if MANY == 1 && !defined(WORK)
    if (power.w < 3.0)
    {
        float t = vertex_position.x, side = 2.0 * vertex_position.y - 1.0;
        vec2 I = power.xy * exp(-0.15 * size.xy);
        vec2 width = 0.065 + 0.095 * I;
        vec2 swell = moving * vec2(swellAt(size.x - power.z, from.w), swellAt(size.y - to.w, from.w));
        vec2 radii = 0.5 * width * (1.0 + mix(vec2(0.72), vec2(0.38), smoothstep(0.15, 0.32, width)) * swell);
        radii = riverRadii(t, radii);
        vec2 halfWidth = radii * size.zw;
        vec2 banks = radii * place.xy + side * (halfWidth + 0.014);
        vec2 p = river(t, power.w - 1.0, size.xy, banks, size.zw, radii);
        float r = mix(halfWidth.x, halfWidth.y, smoothstep(0.25, 0.625, t));
        path = vec3(t, side * (r + 0.014), r);
        strength = vec4(min(vec2(1.0), 1.12 * pow(I, vec2(0.55))), size.zw);
        wave = vec3(0.0);
        vertex_position.xy = place.zw * p.x + vec2(-place.w, place.z) * p.y;
        return transform_projection * vertex_position;
    }
#endif
    wave = moving * vec3(swellAt(path.x - power.z, from.w), 0.30, 1.0);
    // At a piece the light around a beam comes up out of the glass, and goes down into it
    wave.y *= max(1.0 - step(0.0, size.x), smoothstep(0.0, 0.45, path.x)) * (1.0 - smoothstep(to.w - 0.40, to.w, path.x));
    // As in Style.beamWidth and Style.beamAlpha. A power is costly, so not for every pixel.
    vec2 I = max(power.xy, vec2(0.0));
    strength = vec4(0.095 * I, 1.12 * pow(I, vec2(0.55)));
    vertex_position.xy = place.xy + place.zw * path.x + vec2(-place.w, place.z) * path.y;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
#ifdef WORK
uniform vec3 held;             // the color of what a Boost holds back
#endif
vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float t = path.x;
    float across = path.y;
#if MANY == 1 && !defined(WORK)
    float lens = destination.w;
    if (lens < 3.0)
    {
        float join = joined(t, strength.zw);
        float soft = min(0.014, 0.6 * fwidth(across));
        float deep = smoothstep(0.13, 0.31, t) * (1.0 - smoothstep(0.71, 0.94, t));
        // Let neighbouring lanes touch through the soft edge in the glass.
        float overlap = 0.006 * max(deep, 1.0 - mix(strength.z, strength.w, t));
        float inside = 1.0 - smoothstep(-soft, soft, abs(across) - path.z - overlap);
        float edge = smoothstep(0.42, 0.98, abs(across) / path.z);
        color.rgb = mix(color.rgb, destination.rgb, join);
        color.rgb = mix(color.rgb, vec3(1.0), 0.19 * deep * edge);
        color.a *= mix(strength.x, strength.y, smoothstep(0.23, 0.74, t)) * inside * (1.0 - 0.21 * deep * (1.0 - edge));
        return color;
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
    // A Boost parts the beam as it crosses the bevel. Only its share goes
    // through the hollow, opening out again as the glass feeds it.
    float hold = max(0.0, destination.w), pressure = smoothstep(0.0, 0.26, hold);
    float part = smoothstep(-0.29, -0.242, t);
    float sorted = part * pressure;
    float k = smoothstep(-0.11, 0.19, t);
#else
    float k = smoothstep(-0.22, 0.22, t);           // from what comes in to what goes out
#endif
    vec2 fade = exp(vec2(-0.1500, -0.0825) * t);    // light fades by exp(-0.15 t), and how solid it is by 0.55 of that
    float width = 0.065 + mix(strength.x, strength.y, k) * fade.x;
    vec2 solid = min(vec2(1.0), strength.zw * fade.y);
    float radius = 0.5 * width * (1.0 + mix(0.72, 0.38, smoothstep(0.15, 0.32, width)) * wave.x);

    float y = abs(across);
#ifdef WORK
    float full = radius, goes = step(0.0011, strength.y);      // as much as is drawn of a beam outside
    radius *= mix(1.0, 1.0 - hold, sorted * (1.0 - k));
    radius = strand(radius, t, 0.17);
#elif MANY == 1
    if (lens == 8.0) radius += 0.11 * smoothstep(-0.33, -0.045, t);
#endif
    float edge = y - radius;
#if MANY > 1
    float before = 1.0;           // the glow ends softly where the other beam starts
    if (destination.w < 100.0)
    {
        float left = destination.w - t;                 // to where they meet
        before = clamp(left / 0.10, 0.0, 1.0);
        float open = (0.12 + 0.90 * width) * (0.60 + 0.33 * wave.z);
        float bell = open * exp(-max(left, 0.0) / 0.075);
        float face = 0.012 + 1.6 * y * y * y;           // flat in the middle, and a little back further out
        // As far from the edge as it looks, though the bell is so steep
        edge = max((edge - bell) / sqrt(1.0 + 178.0 * bell * bell), face - left);
    }
#endif
    float soft = path.z;
    float inside = clamp(0.5 - edge / (2.0 * soft), 0.0, 1.0);

#ifdef WORK
    // The rest fans out against the curve. Dense at the front, it tapers
    // back into the arriving beam, one sweep on each side of what goes on.
    float left = -0.055 - 2.10 * min(0.0625, y * y) - t;
    float fan = smoothstep(-0.335, -0.13, t);
    float spread = y - full - 0.24 * fan * fan;
    float tail = 1.0 - smoothstep(-path.z, path.z + 0.07 * fan, spread);
    float rest = mix(tail * (1.0 - 0.17 * fan), 1.0, smoothstep(-0.268, -0.166, t));
    float reach = max(0.225, full + 0.065);
    reach = mix(reach, 0.225, smoothstep(-0.36, -0.19, t));
    rest *= pressure * smoothstep(-path.z, path.z, left) * (1.0 - smoothstep(reach - 0.062, reach, y));
    rest *= mix(1.0, smoothstep(-0.006, 0.018, edge), sorted * goes);
    inside *= mix(1.0, goes, pressure);
    vec3 stays = mix(color.rgb, held, part);
    stays = mix(stays, vec3(1.0), sorted * 0.15 * (1.0 - smoothstep(0.0, 0.025, left)));
    color.rgb = mix(stays, mix(color.rgb, destination.rgb, max(k, sorted)), inside / max(0.001, max(inside, rest)));
    k *= step(rest, inside);
#else
    color.rgb = mix(color.rgb, destination.rgb, k);
#endif
#if MANY > 1
    // The light around it: a soft slope
    float closeness = clamp(1.0 - max(0.0, edge) / (0.02 + (0.10 + 0.95 * width) * wave.y), 0.0, 1.0);
    float glow = 0.74 * closeness * closeness * min(1.0, 2.0 * wave.y) * before;
    inside = max(inside, glow);
#else
    // In glass light sinks below the surface. The outside of the strand
    // catches the light and the middle is clear enough to see the motes.
#ifdef WORK
    float depth = smoothstep(-0.28, -0.15, t) * (1.0 - smoothstep(0.18, 0.36, t)) * (1.0 - hold) * step(0.0, destination.w);
    depth *= step(rest, inside);
    inside = max(inside, 0.30 * depth * (1.0 - smoothstep(0.0, 0.052, edge)));
    inside = max(inside, rest);
#else
    float depth = lens <= 8.0 ? 1.0 - smoothstep(0.18, 0.32, abs(t)) : 0.0;
    inside = max(inside, depth * 0.32 * (1.0 - smoothstep(0.0, 0.078, edge)));
    if (lens == 6.0) inside *= smoothstep(-0.13, 0.09, t);
    if (lens == 7.0)
    {
        float d = smoothstep(-0.38, -0.02, t);
        inside = mix(inside, 1.0 - smoothstep(0.0, 0.26, y), d) * (1.0 - d*d);
    }
    if (lens == 8.0)
    {
        // The neck opens into the belly. Its light spreads out and soaks
        // into the glass before it can cross the beam.
        inside *= 1.0 - smoothstep(-0.31, -0.06, t + 3.0 * y * y);
        depth = smoothstep(-0.44, -0.26, t);
    }
#endif
    float edgeLight = smoothstep(0.34, 0.91, y / max(0.001, radius));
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

-- The motes in energy.lua follow the same swells and bends as the light.
Shaders.WAVES = CODE.beam:match("//WAVES<(.-)//WAVES>")
Shaders.OPTICS = CODE.beam:match("//OPTICS<(.-)//OPTICS>")
Shaders.JOIN = CODE.beam:match("//JOIN<(.-)//JOIN>")
Shaders.SWELL = assert(CODE.beam:match("float radius = 0%.5 %* width %* %(1%.0 %+ (.-) %* wave%.x%)"))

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

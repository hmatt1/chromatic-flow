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
uniform float pointed;        // how far out its points begin
vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    point = smoothstep(pointed, pointed + 0.09, max(abs(vertex_position.x), abs(vertex_position.y)));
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

-- Light that rests: in the belly of a Boost, a Block, a mixer without a way out or the heart of a ring. Drawn on a glass mesh, in cells:
-- it fills the glass up to every edge, spreads from each way in and gathers against the wall across. No clock, no moving edge.
CODE.fill = [[
varying vec2 at;

#ifdef VERTEX
vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    at = vertex_position.xy;
    VaryingColor = vec4(ConstantColor.rgb, ConstantColor.a * VertexColor.a);
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec4 pours;             // N, E, S, W
uniform vec4 sources[4];        // the actual red, green and blue of each stream, 1 in all for the brightest, and its radius at the lip
uniform float level;
vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float r = length(texture_coords);
    float low = smoothstep(-0.10, 0.28, at.y + 0.35 * at.x);
    vec4 near = vec4(-at.y, at.x, at.y, -at.x);
    vec4 off = abs(near.yzwx);
    vec4 radii = vec4(sources[0].w, sources[1].w, sources[2].w, sources[3].w);
    if (dot(radii, vec4(1.0)) > 0.0)
    {
        // One fan from each lip, carried all the way to the other side. The beam shader hands it over here.
        vec4 t = clamp(0.5 - 1.32 * near, 0.0, 1.0);
        vec4 opened = smoothstep(vec4(0.0), vec4(0.60), t);
        vec4 w = radii + max(vec4(0.0), 0.30 - 0.60 * radii) * opened;
        vec4 soft = 0.026 + 0.22 * opened;
        vec4 fans = 1.0 - smoothstep(w - soft, w + soft, off);
        // Where streams lie over each other there is more light than in each. One alone is what it is.
        vec4 paths = fans * pours * (1.0 - 0.74 * t), dark = 1.0 - paths;
        float stream = 1.0 - dark.x * dark.y * dark.z * dark.w;
        float all = dot(paths, vec4(1.0)), both = 0.5 * max(0.0, all * all - dot(paths, paths));
        float inlet = smoothstep(0.61, 0.94, stream);

        // At the far wall the water turns and follows the outline, almost back to the shoulders. Several share the
        // walls, and are brightest in the middle, where they lie over each other.
        float sum_ = max(0.001, dot(pours, vec4(1.0))), alone = max(max(pours.x, pours.y), max(pours.z, pours.w)) / sum_;
        float bank = alone * dot(pours, pours * smoothstep(vec4(0.19), vec4(0.88), t)) / sum_ * smoothstep(0.05, 1.0, r) * (1.0 - inlet);
        // A full pool fills the glass up to every edge. What flows in and what piles up is light on top of it, never dark beside it.
        float deep = 0.66 + 0.08 * low + 0.22 * stream + 0.40 * both / (1.0 + both) + bank * (0.27 - 0.10 * stream);
        deep = min(1.0, deep * (1.0 - 0.10 * smoothstep(0.88, 1.0, r)));

        // Each has its own color at its mouth, a faint one a small one. Light is added up before it gets a color, just as in the mixer, and
        // from the middle on and along the bank it is what rests here: all of them together.
        vec4 much = vec4(dot(sources[0].rgb, vec3(1.0)), dot(sources[1].rgb, vec3(1.0)), dot(sources[2].rgb, vec3(1.0)), dot(sources[3].rgb, vec3(1.0)));
        vec4 far = 0.20 + 0.32 * sqrt(min(much, vec4(1.0)));
        vec4 own = fans * (1.0 - smoothstep(0.25 * far, far, t)) * step(vec4(0.001), radii);
        vec3 sum = sources[0].rgb * own.x + sources[1].rgb * own.y + sources[2].rgb * own.z + sources[3].rgb * own.w;
        vec3 hue = sum / max(max(sum.r, max(sum.g, sum.b)), 0.0001);
        hue = vec3(0.14 + 0.86 * hue.r, min(1.0, 0.14 + 0.78 * hue.g + 0.28 * hue.b * (1.0 - hue.g) + 0.08 * hue.r * hue.g * hue.b), 0.18 + 0.82 * hue.b);
        own = 1.0 - own;
        color.rgb = mix(hue, color.rgb, own.x * own.y * own.z * own.w) * deep;
        // White has no color to show how deep it is: it takes the tone of the glass where it is quieter.
        color.rgb += vec3(-0.24, -0.02, 0.20) * (1.0 - deep) * smoothstep(0.80, 0.95, min(color.r, min(color.g, color.b)) / deep);
        // Until it is full it rises from the way in and from the wall across
        color.a *= mix(smoothstep(0.0, 1.0, level), sqrt(level), max(stream, bank));
        return color;
    }
    // A flask carrying a beam keeps its quieter glow underneath. Without a beam the pool settles evenly, still up to every edge.
    vec4 fan = 1.0 - smoothstep(vec4(0.025), 0.25 + 0.17 * level - 0.28 * near, off);
    vec4 wall = smoothstep(vec4(0.06), vec4(0.34), -near);
    vec4 paths = fan * pours;
    vec2 clear = (1.0 - paths.xy) * (1.0 - paths.zw);
    float spread = 1.0 - clear.x * clear.y;
    float lit = 0.68 + 0.12 * spread + 0.06 * min(1.0, dot(paths, wall)) + 0.14 * low * smoothstep(0.50, 0.95, r);
    lit = min(1.0, lit);
    float white = smoothstep(0.80, 0.95, min(color.r, min(color.g, color.b)));
    color.rgb = color.rgb * lit + vec3(-0.24, -0.02, 0.20) * (1.0 - lit) * white;
    color.a *= mix(smoothstep(0.0, 1.0, level), sqrt(level), spread);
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

//THROAT<
// A beam wider than the opening of a piece flows into it, and out of it: how much less of it there is to each side. w: half as wide as
// it is, off: how far that is from the middle of the piece. In there it is as narrow as at the opening. out: 0 at a flat side, 1 at a
// point, which is narrower. long: how far it takes, from 0.38 on: half a square, or 0.24 if there is no more room up to the next piece
// or ring. Between two pieces side by side both are taken off, and what is left goes over from one to the other. Style.throat is the same
float throat(float w, float off, float out_, float long_)
{
    return mix(0.80, 0.85, out_) * max(0.0, w - mix(0.150, 0.115, out_)) * (1.0 - smoothstep(0.38, 0.38 + long_, off));
}
// How much of its trumpet a beam has there, where it runs into another one right in front of the point it comes out of: nothing at that. off: as above
float opened(float off) { return smoothstep(0.36, 0.46, off); }
//THROAT>
#if MANY == 1
//OPTICS<
// From the flat side of a Boost to the point. The beam gives up what cannot enter at the lip, opens in the glow, and gathers again.
float entered(float t) { return smoothstep(-0.305, -0.268, t); }
float gain(float t) { return smoothstep(-0.18, 0.17, t); }
float spread(float t) { return smoothstep(-0.26, -0.035, t) * (1.0 - smoothstep(0.065, 0.295, t)); }
float carried(float t, vec2 radii, float held)
{
    radii -= vec2(throat(radii.x, 0.0, 0.0, 0.5), throat(radii.y, 0.0, 1.0, 0.5));
    return mix(radii.x * (1.0 - held * entered(t)), radii.y, gain(t)) + 0.045 * spread(t);
}
// One color on its way to a point, in the frame of that. Each edge of a lane (or mote in it) has its
// own quarter ellipse tangent to both banks. Across is straight through. Several colors: see the mix shader
vec2 river(float t, float bend, vec2 ends, vec2 banks, vec2 shares, vec2 radii)
{
    float enter = max(0.0, 1.0 - t / 0.25);
    float leave = max(0.0, (t - 0.625) / 0.375);
    if (bend == 0.0)
    {
        return vec2(mix(ends.x, ends.y, t), mix(banks.x, banks.y, smoothstep(0.20, 0.57, t)));
    }
    float a = clamp((t - 0.25) / 0.375, 0.0, 1.0) * 1.57079633;
    vec2 corner = shares.x == 1.0 ? vec2(min(0.27, 1.5 * (radii.x + radii.y))) : vec2(0.250, 0.150);
    corner.y *= bend;
    vec2 p = corner + (vec2(bend * banks.x, banks.y) - corner) * vec2(cos(a), sin(a));
    p.y -= enter * (bend * ends.x + corner.y);
    p.x += leave * (ends.y - corner.x);
    return p;
}
vec2 riverRadii(float t, vec2 radii)
{
    vec2 room = smoothstep(vec2(0.0), vec2(0.24), vec2(t, 1.0 - t));
    radii -= vec2(throat(radii.x, 0.0, 0.0, 0.5), throat(radii.y, 0.0, 1.0, 0.5));
    return mix(radii, min(radii, vec2(0.108, 0.158)), room);
}
//OPTICS>
#endif

#ifdef VERTEX
// Five for each stretch: the middle of its cell, and a cell's length the way it goes; t from and to, half
// its height, softness of the edge; brightness coming in and going out, how far the swells have moved
// (negative: none), where this beam runs into another one (1000: nowhere; in glass, the path or how
// much is turned away instead, 900: into something that is no piece); colour coming in, how far
// everything has moved; colour going out, where the light around it ends. On the board, where that is the same color: how far behind the middle of
// its cell the piece is that it comes out of, how far ahead the one it goes into (9: none), and how far it takes to get as narrow as those are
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
        vec2 I = max(power.xy * exp(-0.15 * size.xy), vec2(0.00001));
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
#ifdef WORK
    // In a flask place.xy holds its scale and the outgoing swell's phase. Match both beams even during a bounce.
    wave = vec3(moving * swellAt(path.x - mix(power.z, place.y, gain(path.x / place.x)), from.w), place.x, 0.0);
    place.xy = vec2(0.0);
#else
    wave = moving * vec3(swellAt(path.x - power.z, from.w), 0.30, 1.0);
    // At a piece the light around a beam comes up out of the glass, and goes down into it
#if MANY == 1
    wave.y = power.w == 9.0 || power.w == 10.0 ? to.w : size.y;            // inside glass nothing stands around it, but it can end there; or how large the glass is drawn that it pours into
#else
    wave.y *= max(1.0 - step(0.0, size.x), smoothstep(size.x, size.x < 0.1 ? 0.45 : 0.5, path.x)) * (1.0 - smoothstep(to.w - 0.40, to.w, path.x));
#endif
#endif
    // As in Style.beamWidth and Style.beamAlpha. A power is costly, so not for every pixel.
    vec2 I = max(power.xy, vec2(0.00001));          // a power of nothing isn't sure to be nothing on every phone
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
        float soft = min(0.014, 0.6 * fwidth(across));
        float deep = smoothstep(0.13, 0.31, t) * (1.0 - smoothstep(0.71, 0.94, t));
        // Let neighbouring lanes touch through the soft edge in the glass.
        float overlap = 0.006 * max(deep, 1.0 - mix(strength.z, strength.w, t));
        float inside = 1.0 - smoothstep(-soft, soft, abs(across) - path.z - overlap);
        float edge = smoothstep(0.42, 0.98, abs(across) / path.z);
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
    vec2 fade = exp(vec2(-0.1500, -0.0825) * t);    // light fades by exp(-0.15 t), and how solid it is by 0.55 of that
    vec2 solid = min(vec2(1.0), strength.zw * fade.y);
    float y = abs(across);
#ifdef WORK
    float u = t / wave.y, open = spread(u), within = entered(u);
    vec2 width = 0.065 + strength.xy * fade.x;
    vec2 radii = 0.5 * width * (1.0 + mix(vec2(0.72), vec2(0.38), smoothstep(vec2(0.15), vec2(0.32), width)) * wave.x);
    float radius = carried(u, radii, destination.w);
    float soft = mix(path.z, radius * 0.95, open);
    float inside = 1.0 - smoothstep(radius - soft, radius + soft, y);
    inside *= mix(1.0, step(0.0011, strength.y), within);
    color.rgb = mix(color.rgb, destination.rgb, within);
    color.a *= inside * mix(solid.x, solid.y, gain(u)) * (1.0 - 0.18 * open);
    return color;
#else
    float k = smoothstep(-0.22, 0.22, t);           // from what comes in to what goes out
    float width = 0.065 + mix(strength.x, strength.y, k) * fade.x;
    float radius = 0.5 * width * (1.0 + mix(0.72, 0.38, smoothstep(0.15, 0.32, width)) * wave.x);

#if MANY > 1
    radius -= throat(radius, t + destination.x, 1.0, destination.z) + throat(radius, destination.y - t, 0.0, destination.z);
#else
    if (lens != 900.0 && lens != 8.0 && lens != 10.0) radius -= throat(radius, 0.0, smoothstep(-0.10, 0.10, t), 0.5);
    if (lens == 9.0 || lens == 10.0)
    {
        float u = t / wave.y, opened = smoothstep(0.0, 0.60, 0.5 + 1.32 * u);
        float w = radius + max(0.0, 0.30 * wave.y - 0.60 * radius) * opened;
        float blur = path.z + 0.22 * wave.y * opened;
        float fan = 1.0 - smoothstep(w - blur, w + blur, y);
        color.a *= solid.x * fan * (1.0 - smoothstep(-0.37, -0.16, u));
        return color;
    }
    float rests = lens == 7.0 || lens == 8.0 ? smoothstep(-0.34, wave.y, t) : 0.0;
    radius += max(0.0, 0.19 - 0.60 * radius) * rests;
#endif
    float edge = y - radius;
#if MANY > 1
    float before = 1.0;           // the glow ends softly where the other beam starts
    if (destination.w < 100.0)
    {
        float left = destination.w - t;                 // to where they meet
        before = clamp(left / 0.10, 0.0, 1.0);
        float open = (0.12 + 0.90 * width) * (0.60 + 0.33 * wave.z);
        float bell = open * exp(-max(left, 0.0) / 0.075) * opened(t + destination.x);
        float face = 0.012 + 1.6 * y * y * y;           // flat in the middle, and a little back further out
        // As far from the edge as it looks, though the bell is so steep
        edge = max((edge - bell) / sqrt(1.0 + 178.0 * bell * bell), face - left);
    }
#endif
    float soft = path.z;
    float inside = clamp(0.5 - edge / (2.0 * soft), 0.0, 1.0);

#if MANY == 1
    color.rgb = mix(color.rgb, destination.rgb, lens == 7.0 || lens == 8.0 ? rests : k);
#endif
#if MANY > 1
    // The light around it: a soft slope
    float closeness = clamp(1.0 - max(0.0, edge) / (0.02 + (0.10 + 0.95 * width) * wave.y), 0.0, 1.0);
    float glow = 0.74 * closeness * closeness * min(1.0, 2.0 * wave.y) * before;
    inside = max(inside, glow);
#else
    // In glass light sinks below the surface. The outside of the strand
    // catches the light and the middle is clear enough to see the motes.
    float depth = lens < 9.0 ? 1.0 - smoothstep(0.18, 0.32, abs(t)) : 0.0;
    inside = max(inside, depth * 0.32 * (1.0 - smoothstep(0.0, 0.078, edge)));
    if (lens == 6.0)
    {
        float gather = smoothstep(-0.13, 0.29, t);
        inside = mix(1.0 - smoothstep(0.0, radius + 0.10, y), inside, gather) * gather;
        depth = 0.0;
    }
    if (lens == 7.0 || lens == 8.0)
    {
        // Stay as bright as the arriving beam across the lip, then pour into the pool, with no bright banks of its own.
        float blur = mix(soft, min(radius, 0.15), sqrt(rests));
        inside = (1.0 - smoothstep(radius - blur, radius + blur, y)) * (1.0 - rests * rests);
        depth = 0.0;
    }
    float edgeLight = smoothstep(0.34, 0.91, y / max(0.001, radius));
    inside *= 1.0 - depth * (0.34 - 0.32 * edgeLight);
    color.rgb = mix(color.rgb, vec3(1.0), depth * 0.31 * edgeLight);
#endif
    return vec4(color.rgb, color.a * mix(solid.x, solid.y, k) * inside);
#endif
}
#endif
]]

-- Colors that meet in a mixer. One fill for all of them, in cells from its middle: each color comes in at its flat side as its beam, opens
-- like a spotlight as soon as it is in the glass, and runs on to every point. For each pixel their light is added up, as it is by the
-- rules, and looks as Style.light says: so they are the new color wherever they lie over each other, from the middle of the glass on.
-- ways: three for each way from a side to a point, those of one color one after the other. Towards the side, towards the point; half as
-- wide as the beam that comes in, as the light in the glass, as the beam that leaves, how solid it comes in; its light, 1 for the last way of a color
CODE.mix = [[
varying LOVE_HIGHP_OR_MEDIUMP vec2 at;

#ifdef VERTEX
uniform float reach;
vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    at = (2.0 * vertex_position.xy - 1.0) * reach;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec4 ways[12];
uniform vec4 leaves;          // the color that leaves and how solid it is
uniform vec4 flats;           // N, E, S, W: 1 by how far out that side is, without its point if it has one
uniform float leave;          // from there on the beam outside goes on, or a faint one would be brighter where both are
uniform vec4 look;            // how many ways; softness of an edge; how far the strands have come; how much of them there is, none where motes show the same

//PLUME<
// How far light on the way from a side to a point is from the middle of its way there: aside, and along, -0.38 to 0.38. u: towards the point, v: towards the side
#define BEND 0.26
vec2 course(float u, float v)
{
    float aside = u < BEND && v < BEND ? length(vec2(BEND - u, BEND - v)) - BEND : v > u ? -u : -v;
    vec2 near = 2.5 * max(vec2(u, v), vec2(0.0)), four = near * near * near * near;
    return vec2(aside, 0.4 * (four.x * near.x - four.y * near.y) / (four.x + four.y + 0.002));
}
// Half as wide as it is there: opens in the glass, and gathers again towards the point
float plume(float along, vec3 wide)
{
    return mix(mix(wide.x, wide.y, smoothstep(-0.36, -0.08, along)), wide.z, smoothstep(0.09, 0.35, along));
}
//PLUME>
// Is it in the point? That gets narrower, but never narrower than the light in it, w to each side: it leaves as wide as the beam outside is there
float inPoint(float u, float aside, float w)
{
    return smoothstep(0.12, 0.24, u) * smoothstep(-0.010, 0.030, max((0.485 - u) * 0.95, w + 0.030) - aside);
}
// And at a flat side: where a wide beam comes in its edges are near the corners of the glass
float inMouth(float v, float aside, float w) { return smoothstep(0.26, 0.34, v) * smoothstep(-0.010, 0.030, w + 0.030 - aside); }

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    // The glass, as build() in pieces.lua makes it: 1 at its edge. Far outside of it the powers would be too large for a phone
    vec4 q = clamp(vec4(-at.y, at.x, at.y, -at.x) * flats, 0.0, 1.3), q2 = q * q, q4 = q2 * q2;
    float r2 = min(dot(at, at) * 5.536, 2.0), r4 = r2 * r2;
    float glass = 1.0 - smoothstep(0.12, 1.05, r4 * r4 * r4 * r2 + dot(q4 * q4, q4 * q2));

    vec3 sum = vec3(0.0);
    float clear = 1.0, most = 0.0, own = 0.0, bright = 0.0, late = 0.0, fine = 0.0, over = 0.0;
    for (int i = 0; i < 4; i++)
    {
        if (float(i) >= look.x) break;
        vec4 way = ways[3 * i], wide = ways[3 * i + 1], light = ways[3 * i + 2];
        float u = dot(at, way.zw), v = dot(at, way.xy);
        vec2 c = dot(way.xy, way.zw) < -0.5 ? vec2(dot(at, vec2(-way.w, way.z)), u) : course(u, v);
        float w = plume(c.y, wide.xyz), open = smoothstep(-0.36, -0.12, c.y), done = smoothstep(0.16, 0.36, c.y);
        float soft = mix(look.y, w, open * (1.0 - done));
        float there = 1.0 - smoothstep(w - soft, w + soft, abs(c.x));
        // Outside of the glass there is only what is on its way in or out
        there *= max(glass, max(inPoint(u, abs(dot(at, vec2(-way.w, way.z))), w), inMouth(v, abs(dot(at, vec2(-way.y, way.x))), wide.x))) * step(u, leave);
        // Strands along the way. Where another one lies over it one sees only those of the first, or they would look woven
        fine += (1.0 - over) * there * open * sin(12.0 * c.x / w + 1.4 * sin(9.0 * c.y - look.z + 2.1 * float(i)));
        over = max(over, there);
        late = max(late, done * smoothstep(0.0, 0.25, there));    // where it isn't, it can't be on its way out either
        most = max(most, there);
        own = max(own, there);                                    // a color that parts to two points is there once
        bright = max(bright, there * wide.w * mix(1.0, 0.74, open));
        if (light.a > 0.5) { sum += light.rgb * smoothstep(0.04, 0.75, own); clear *= 1.0 - bright; own = 0.0; bright = 0.0; }
    }
    vec3 hue = sum / max(max(sum.r, max(sum.g, sum.b)), 0.001);
    hue = vec3(0.14 + 0.86 * hue.r, min(1.0, 0.14 + 0.78 * hue.g + 0.28 * hue.b * (1.0 - hue.g) + 0.08 * hue.r * hue.g * hue.b), 0.18 + 0.82 * hue.b);
    hue = mix(hue, leaves.rgb, late);
    float much = mix(1.0 - clear, leaves.a * most, late);
    fine *= look.w * (1.0 - late);
    hue = mix(hue, vec3(1.0), 0.15 * max(fine, 0.0));
    much *= 1.0 + 0.16 * min(fine, 0.0);
    return vec4(hue, color.a * much);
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
Shaders.THROAT = CODE.beam:match("//THROAT<(.-)//THROAT>")
Shaders.OPTICS = CODE.beam:match("//OPTICS<(.-)//OPTICS>")
Shaders.PLUME = CODE.mix:match("//PLUME<(.-)//PLUME>")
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

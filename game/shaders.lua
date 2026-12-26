-- The shaders of Chromatic Flow. Each is compiled the first time it is needed. If a
-- phone can't, get() returns nil and the piece is drawn in a plainer way instead.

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

-- A beam of light. Every stretch of beam is one rectangle, and everything about it travels
-- with its corners, so a whole board of beams is drawn in one go. Distances are in cells, t
-- along the beam and y across it, from the middle of the cell the stretch belongs to.
--
-- Swells move along the beam the way the light goes. Each one has a long shallow wake where
-- light gathers, a shoulder that rises to the crest, and a short nose in front, so its shape
-- shows the direction even in a still picture. tide changes those proportions a little over
-- time, or every swell would look like the same stamp. Small quick ripples overtake the
-- swells, like current in water; current is how far ahead of them they have got. And each
-- crest carries a glow along, in the colour of the beam, that trails behind it like a comet's.
--
-- Everything here repeats every 2 cells or a whole part of that, which is what keeps it
-- unbroken round corners and through pieces: see Style.flowAt.
--
-- Two beams that meet head-on twist around each other. Each rectangle draws only its own
-- strand, but works out where the other one is as well: where that passes in front, this one
-- leaves room for it and a thin dark edge. So it doesn't matter which is drawn first, and the
-- colours never lie over each other.
CODE.beam = [[
varying LOVE_HIGHP_OR_MEDIUMP vec4 path;
varying LOVE_HIGHP_OR_MEDIUMP vec4 strength;
varying LOVE_HIGHP_OR_MEDIUMP vec4 destination;
varying LOVE_HIGHP_OR_MEDIUMP vec3 lanes;
varying LOVE_HIGHP_OR_MEDIUMP vec4 twist;

#ifdef VERTEX
layout (location = 3) in vec4 BeamPath;    // t, y, how far the swells have moved (negative: none), softness of the edge
layout (location = 4) in vec4 BeamPower;   // brightness coming in and going out, where lanes and glow may start and end
layout (location = 5) in vec4 BeamEnd;     // colour going out, brightness of a beam coming the other way
layout (location = 6) in vec2 BeamTurn;    // how far the two have turned around each other (negative: straight lanes), and how much more with every cell

vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    path = BeamPath;
    destination = BeamEnd;
    lanes = vec3(BeamPower.zw, BeamTurn.y);
    // As in Style.beamWidth and Style.beamAlpha. Powers are costly, so not for every pixel.
    vec2 I = max(BeamPower.xy, vec2(0.0));
    strength = vec4(0.07 * pow(I, vec2(0.60)), 1.12 * pow(I, vec2(0.55)));
    // How wide the other beam is, how bright this one, and how they compare
    float other = max(BeamEnd.w, 0.0);
    twist = vec4(BeamTurn.x, 0.07 * pow(other, 0.60), I.x, log(max(I.x, 0.001) / max(other, 0.001)));
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform float tide;
uniform float current;

// Distance from the crest, negative behind it. It jumps where the beam is even.
float fromCrest(float t, float moved) { return mod(t - moved + 1.5, 2.0) - 1.5; }

float swellAt(float x)
{
    float wake = smoothstep(-1.26 - 0.085 * tide, -0.34, x);
    float shoulder = smoothstep(-0.55 + 0.045 * tide, 0.0, x);
    float nose = 1.0 - smoothstep(0.0, 0.30 + 0.02 * tide, x);
    return (0.275 * wake + 0.725 * shoulder) * nose;
}

float cometAt(float x)
{
    float tail = clamp((x + 1.35) / 1.35, 0.0, 1.0);
    return tail * tail * (1.0 - smoothstep(0.0, 0.34, x));
}

float rippleAt(float t, float moved)
{
    float x = 3.14159265 * mod(t - moved - current, 2.0);
    // Leaning forward a little, as waves do
    return sin(3.0 * x + 0.5 * sin(3.0 * x)) * 0.7 + sin(5.0 * x + 1.7) * 0.3;
}

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float t = path.x;
    float k = smoothstep(-0.22, 0.22, t);           // from what comes in to what goes out
    vec2 fade = exp(vec2(-0.0900, -0.0825) * t);    // light fades by exp(-0.15 t); 0.60 and 0.55 of that
    float width = 0.08 + mix(strength.x, strength.y, k) * fade.x;
    vec2 solid = min(vec2(1.0), strength.zw * fade.y);
    float moving = step(0.0, path.z);               // 0 for an even beam
    float x = fromCrest(t, path.z);
    float swell = moving * swellAt(x);
    float wide = smoothstep(0.15, 0.30, width);
    float ripple = moving * rippleAt(t, path.z) * (1.0 - 0.6 * swell);
    float radius = 0.5 * width * (1.0 + mix(0.60, 0.20, wide) * swell + mix(0.09, 0.05, wide) * ripple);

    // Beams that meet head-on start and end on their right. In between they change sides, as
    // seen from the side of a twist, and take turns in front: first the one that is closer to
    // where it comes from. But one that is much brighter always passes in front, or a thread of
    // light would seem to cut it up. Each makes way for the width of the other, so a thin one
    // winds around a thick one. Only the outer edge moves with the swells, so the two don't
    // touch where they are apart.
    float lane = 0.0;
    float right = 1.0;            // 1 on the right of the middle, -1 on the left
    float shift = 0.0;            // to the right, in cells
    float hidden = 0.0;           // by the other beam, in front
    float clear = 1.0;            // of the other beam, for the glow
    if (destination.w > 0.0)
    {
        float ends = smoothstep(lanes.x, lanes.x + 0.22, t) * (1.0 - smoothstep(lanes.y - 0.22, lanes.y, t));
        float there = smoothstep(0.014, 0.025, destination.w * exp(0.15 * t));
        lane = ends * there;
        float narrow = mix(1.0, 0.62, lane);
        float still = 0.5 * width * narrow;
        radius *= narrow;
        if (twist.x < 0.0) shift = lane * (0.012 + radius);
        else
        {
            right = cos(twist.x);
            right *= 1.5 - 0.5 * right * right;         // side by side for longer, crossing more quickly
            float otherLane = ends * smoothstep(0.014, 0.025, twist.z * exp(-0.15 * t));
            float otherWidth = 0.08 + twist.y / fade.x;
            float otherStill = 0.5 * otherWidth * mix(1.0, 0.62, otherLane);
            float otherSwell = moving * swellAt(fromCrest(-t, path.z));
            float otherRipple = moving * rippleAt(-t, path.z) * (1.0 - 0.6 * otherSwell);
            float otherWide = smoothstep(0.15, 0.30, otherWidth);
            float otherRadius = otherStill * (1.0 + mix(0.60, 0.20, otherWide) * otherSwell + mix(0.09, 0.05, otherWide) * otherRipple);
            shift = lane * right * (0.026 + otherStill + radius - still);
            float otherEdge = abs(path.y + otherLane * right * (0.026 + still + otherRadius - otherStill)) - otherRadius;
            clear = 1.0 - there * clamp(0.5 - otherEdge / (2.0 * path.w), 0.0, 1.0);
            if (lanes.z > 0.0)
            {
                // The same all through a crossing, so it is settled by the light in its middle
                float half_turn = floor(twist.x / 3.14159265);
                float crossing = t + ((half_turn + 0.5) * 3.14159265 - twist.x) / lanes.z;
                float brighter = twist.w - 0.30 * crossing;
                float behind = abs(brighter) < 1.4 ? mod(half_turn, 2.0) : step(brighter, 0.0);     // 1.4: four times
                float rim = max(0.020, 1.5 * path.w);
                hidden = behind * there * clamp(0.5 - (otherEdge - rim) / (2.0 * path.w), 0.0, 1.0);
            }
        }
    }
    float off = path.y - shift;
    float edge = abs(off) - radius;
    float inside = clamp(0.5 - edge / (2.0 * path.w), 0.0, 1.0) * (1.0 - hidden);

    // The glow that travels with a crest. Next to another beam it only shows on the free side.
    float closeness = clamp(1.0 - max(0.0, edge) / (0.14 + 0.9 * width), 0.0, 1.0);
    float glow = 0.46 * moving * cometAt(x) * closeness * closeness * closeness
               * smoothstep(lanes.x, lanes.x + 0.35, t) * (1.0 - smoothstep(lanes.y - 0.35, lanes.y, t))
               * clear * (1.0 - lane * (0.5 - 0.5 * right * (2.0 * step(0.0, off) - 1.0)));
    inside = max(inside, glow);
    return vec4(mix(color.rgb, destination.rgb, k), color.a * mix(solid.x, solid.y, k) * inside);
}
#endif
]]

local compiled = {}
function Shaders.get(name)
    if compiled[name] == nil then
        local code = CODE[name]
        if (love.getVersion and love.getVersion() or 12) < 12 then       -- LÖVE 11 knows no locations
            code = code:gsub("layout %(location = %d%) in", "attribute")
        end
        local ok, shader = pcall(function() return love.graphics.newShader(code) end)
        compiled[name] = ok and shader or false
        if not ok and love.graphics.newShader then print("[Chromatic Flow] no " .. name .. " shader: " .. tostring(shader)) end
    end
    return compiled[name] or nil
end

return Shaders

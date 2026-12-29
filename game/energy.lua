-- The light in the beams and in the glass, made of light: a stream of fine motes that runs along every beam, turns at a
-- Mirror, joins the other streams in an Orb, parts in a Prism, and flies on for a moment when its way is taken from it.
--
-- The solver says what there is, always. From its rays this makes a table of ways (links): every stretch of beam, and what
-- a piece does with the light, from each side it comes in to each point it leaves by. A way that light runs along gets motes,
-- in groups of 32, and gives them back when it is dark. The graphics card moves them, all in one go before the picture is
-- drawn, and draws them from the same memory. Nothing ever comes back from there, and nothing here changes the game.
--
-- A way that was there before a change keeps its motes. One that is gone lets go of them: they come apart like a wisp, and
-- the last are gone after LINGER. A new one is there at once, and its stream runs along it.
--
-- Only what can be seen has any: ways on the screen, and of a long beam the stretch that is there, with a little around it. When the
-- board is pushed, those that fall out on one side are set down in what comes in on the other, before it is seen: see sight().
-- There are only so many. So first every way says how many it would like, and then all get the same share of that, see share().
-- Two boards can have some at a time: the one that shows, and the one that just goes, which stands still until it is gone.
--
-- Not with reduced motion, not with Shapes on, which have to be read, and not on a card that can't: then beams are as they are without.

local Goals   = require "game.goals"
local Pieces  = require "game.pieces"
local Power   = require "game.power"
local Shaders = require "game.shaders"
local Steady  = require "game.steady"
local Style   = require "game.style"

local Energy = { on = true, strength = 1 }

local FLOW = Style.FLOW              -- cells a second, as all light in beams
local GROUP, MOST = 32, 2048         -- motes in a group, and groups there are at most
local LINKS, ROWS = 2048, 8          -- ways at most, and rows of four numbers for each
local LINGER, OUT = 0.45, 0.10       -- seconds: motes whose way the player took away, at most; and those whose light just went out, or has another color
local FADED = 0.3                    -- and until one that is too many has faded, a little more than in the shader
local SPARE = 80                     -- groups that nobody is promised, so a machine or a change finds some
local FAR, CLOSE = 20, 32            -- points a square: motes are thinner than a pixel from far away, and beams swell instead, softly from one to the other
local MUST, MORE = 0.45, 1.1         -- squares around the screen that must have motes, as long as one is; and those that get some, so that this isn't work for every picture
local DENSE = 1700                   -- motes for each cell of a beam one cell wide
local FADING = 0.15                  -- the solver's, per cell
local RIM = 0.38                     -- how far from its middle a piece takes over from a beam

Energy.RIM = RIM

-- What a way is
-- KEEP, SPREAD, FEED: light that finds no way out, in an Orb, in a Block and from the neck of a Boost. GIVE: what the glass of a Boost gives
-- to the beam. HOLD: light that is turned away, there or on the outside of any glass
-- JOIN: one color on its way through an Orb. MIX: one of several there
local BEAM, JOIN, KEEP, PART, PASS, FEED, HOLD, SPREAD, HEART, WELL, GIVE, MIX = 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11
Energy.KINDS = { BEAM = BEAM, JOIN = JOIN, KEEP = KEEP, PART = PART, PASS = PASS, FEED = FEED, HOLD = HOLD, SPREAD = SPREAD, HEART = HEART, WELL = WELL, GIVE = GIVE, MIX = MIX }

-- ── On the graphics card ─────────────────────────────────────────────────────

local SHARED = [[
#define GROUP 32
#define ROWS 8
#define PI 3.14159265359
// One way, see write(). 0: where it begins, which way. 1: length, kind, width at both ends. 2, 3: color and how solid, at both
// ends. 4: how far the light has come, speed, motes, when it began. 5: slope of a Mirror at both ends, or 9 for the opening of another piece, 8 if the next piece or ring is right behind that, when it ended (0: it
// hasn't), how long they fly on. 6: from and to where new ones come; side it comes in, point it leaves by, or of a beam, from and
// to where it can be seen. 7: turn or share held back, is it pressed against another beam, how long a mote is; 1: the player has just brought this
// light, -1: it was there before anybody looked, -2: another stretch of it can be seen since it began.
// For one color in an Orb 0.zw and 5.xy give its two lane centres and their shares of the width, for one of several 5.x is how wide it opens. For light that is turned away 0.zw, 5.xy, 6.w and 7.x are
// the outside of the glass: see Pieces.along.
readonly buffer Links { vec4 links[]; };
// Which motes belong to which way: where they are, the way, the number of the first, when they were given to it
readonly buffer Groups { vec4 groups[]; };
uint mix_(uint x) { x ^= x >> 16u; x *= 0x7feb352du; x ^= x >> 15u; x *= 0x846ca68bu; x ^= x >> 16u; return x; }
float chance(uint n, uint k) { return float(mix_(n * 7919u + k * 104729u + 17u) >> 8u) / 16777216.0; }
]]

local MOVE = SHARED .. [[
layout(local_size_x = GROUP) in;
// Two for each: its head and its tail; how far along it is, how much there is of it, its shade, how long it flies on
buffer Motes { vec4 motes[]; };
uniform vec4 clock;          // now, the time since the last picture, how far the flow has come, speed of the front

//WAVES//
//THROAT//
//OPTICS//
//PLUME//

float swellOf(float width) { return //SWELL//; }

struct Way { vec4 r[ROWS]; };

// Threads: where across a beam a mote is, -1 to 1. Most of them keep to one of six that wind around each other and move
// with the light, some are in between. All of it repeats after 48 cells, as the swells do: the flow begins again some day
#define TURN (2.0 * PI / 48.0)
float lane(uint n, float p, float t)
{
    float k = floor(6.0 * chance(n, 1u)), own = chance(n, 2u) + chance(n, 3u) - 1.0;
    float thread = ((k + 0.5) / 6.0 * 2.0 - 1.0) * 0.80 + 0.17 * sin(13.0 * TURN * p + 2.1 * k) + 0.11 * sin(24.0 * TURN * p - 0.9 * t + 1.3 * k) + 0.10 * own;
    float free_ = 2.0 * chance(n, 4u) - 1.0;
    return clamp(chance(n, 5u) < 0.30 ? free_ : thread, -1.0, 1.0);
}

vec2 turned(float a) { return vec2(cos(a), sin(a)); }

// Where a mote is on its way. s: how far along; n: its number
vec2 at(in Way w, float s, uint n)
{
    vec2 from = w.r[0].xy;
    if (s < 0.0 && w.r[1].y > 0.5) { from -= s * turned(w.r[6].z); s = 0.0; }       // still in the beam it comes from
    vec2 dir = w.r[0].zw, side = vec2(-dir.y, dir.x);
    float len = w.r[1].x, t = clamp(s / len, 0.0, 1.0), wide = mix(w.r[1].z, w.r[1].w, t);
    int kind = int(w.r[1].y + 0.5);
    float h = chance(n, 6u), g = chance(n, 7u), u = lane(n, w.r[4].x + s - clock.z, clock.x);
    float in_ = w.r[6].z, out_ = w.r[6].w;
    if (kind == 4)
    {
        float radius = carried(s - 0.38, 0.5 * w.r[1].zw, w.r[7].x);
        return from + dir * s + side * (radius * 0.93 * u);
    }
    if (kind == 0)
    {
        float radius = 0.5 * wide * (1.0 + swellOf(wide) * swellAt(w.r[4].x + s - clock.z, clock.z));
        // From a piece and into one it is narrower: see throat
        vec2 lean = w.r[5].xy;
        float trumpet = lean.x > 7.0 ? opened(0.38 + s) : 1.0;
        float full = radius;
        if (lean.x > 7.0) { radius -= throat(full, 0.38 + s, 1.0, lean.x > 8.5 ? 0.50 : 0.24); lean.x = 0.0; }
        if (lean.y > 7.0) { radius -= throat(full, 0.38 + len - s, 0.0, lean.y > 8.5 ? 0.50 : 0.24); lean.y = 0.0; }
        float y = radius * 0.93 * u;
        if (chance(n, 8u) < 0.10 && w.r[7].y < 0.5)                    // some in the light around it, as high as that stands
            y = sign(u) * radius * (1.10 + 0.54 * h);
        float x = s;
        if (w.r[7].y > 0.5)                                      // pressed flat, and flung aside
        {
            float left = max(0.0, len - s);
            y += u * (0.55 + 0.45 * h) * (0.12 + 0.90 * wide) * exp(-left / 0.085) * trumpet;
            x = min(x, len - 0.01 - 1.2 * y * y);
        }
        return from + dir * (x + mix(lean.x, lean.y, t) * y) + side * y;
    }
    float w0 = 0.465 * w.r[1].z * u, w1 = 0.465 * w.r[1].w * u;
    if (kind < 6 || kind > 8) { w0 -= 0.93 * u * throat(0.5 * w.r[1].z, 0.0, 0.0, 0.5); w1 -= 0.93 * u * throat(0.5 * w.r[1].w, 0.0, 1.0, 0.5); }
    vec2 a = turned(in_), b = turned(out_);
    if (kind == 1)
    {
        vec2 radii = riverRadii(t, 0.5 * w.r[1].zw);
        vec2 banks = radii * (dir + 0.93 * u * w.r[5].xy);
        vec2 p = river(t, w.r[7].x, vec2(-0.38, 0.38), banks, w.r[5].xy, radii);
        return from + b * p.x + vec2(-b.y, b.x) * p.y;
    }
    if (kind == 11)                                               // with others: opens in the glass, and they gather, see the mix shader
    {
        bool ahead = dot(a, b) < -0.5;
        float turn = clamp((s - 0.38 + BEND) / BEND, 0.0, 1.5707963);
        vec2 q = b * cos(turn) + a * sin(turn);
        vec2 p = ahead ? b * (s - 0.38) : s < 0.38 - BEND ? a * (0.38 - s) : turn < 1.5707963 ? BEND * (a + b - q) : b * (s - len + 0.38);
        float on = ahead ? s - 0.38 : course(dot(p, b), dot(p, a)).y;
        float open = smoothstep(-0.36, -0.12, on) * (1.0 - smoothstep(0.16, 0.36, on));
        float y = 0.93 * u * plume(on, vec3(0.5 * w.r[1].z - throat(0.5 * w.r[1].z, 0.0, 0.0, 0.5), w.r[5].x, 0.5 * w.r[1].w - throat(0.5 * w.r[1].w, 0.0, 1.0, 0.5))) * (1.0 + 0.55 * open);
        if (!ahead && y < -0.14) y = -0.14 - 0.08 * (1.0 - exp((y + 0.14) / 0.08));          // closer together on the inside of the bend, and not all at its middle
        return from + p - (ahead ? vec2(b.y, -b.x) : q) * y;
    }
    if (kind == 6)                                                // turned away: aside, and along the outside of the glass
    {
        float side = u < 0.0 ? -1.0 : 1.0, before = max(0.05, 0.38 - w.r[0].z), k = smoothstep(0.02, 0.30, t);
        vec2 way = side < 0.0 ? w.r[5].xy : vec2(w.r[6].w, w.r[7].x);
        float aside = abs(w0) + 0.80 * len * k * t * (0.65 + 0.35 * g), over = max(0.0, aside - w.r[0].w), half_ = 0.5 * way.y * over;
        float go = way.x + half_, off = mix(before, 0.012 + 0.14 * len * h * (0.4 + t), smoothstep(0.0, 0.34, t));
        over *= 1.0 - half_ * half_ / 6.0;
        vec2 b_ = side * vec2(-a.y, a.x), n_ = a * cos(go + half_) + b_ * sin(go + half_);
        if (aside <= w.r[0].w) n_ = a;
        return from + a * (w.r[0].z - sin(go) * over) + b_ * (min(aside, w.r[0].w) + cos(go) * over) + n_ * off;
    }
    if (kind == 10)                                               // out of the glass, into the beam that takes it along
    {
        float side = u < 0.0 ? -1.0 : 1.0, begins = mix(-0.17, 0.10, g);
        vec2 b_ = vec2(-b.y, b.x);
        return from + b * mix(begins, 0.42, t * (0.45 + 0.55 * t)) + b_ * mix(side * (0.11 + 0.06 * h), w1, smoothstep(0.0, 0.70, t));
    }
    if (kind == 3)                                                // bends over to its point
    {
        if (dot(a, b) < -0.5) return from + b * (s - 0.38) + vec2(-b.y, b.x) * mix(w0, w1, t);
        float turn = clamp((s - 0.25) / 0.204, 0.0, 1.0);
        vec2 q = b * cos(1.5708 * turn) + a * sin(1.5708 * turn);
        return from + a * max(0.13, 0.38 - s) + b * max(0.13, s - 0.324) - q * (0.13 + mix(w0, w1, turn));
    }
    if (kind == 2 || kind == 5 || kind == 7 || kind == 8)
    {
        vec2 across = vec2(-a.y, a.x);
        if (len < 1.0)                                         // in a working Boost the beam takes it along
        {
            float distance_ = 0.5 * len * t * (2.0 - t);
            return from + a * (0.38 - distance_) + across * (w0 + u * 0.115 * smoothstep(0.06, 0.34, distance_));
        }
        // Each thread keeps its side as the stream opens. Slow at the wall, turning along it in both directions.
        float lane_ = lane(n, w.r[4].x + g * 0.25, 0.0);
        float open = smoothstep(0.0, 0.32, t);
        float travel = min(1.0, t / 0.67);
        travel *= 2.0 - travel;
        float turn = smoothstep(0.43, 1.05, t);
        float bank = (kind == 5 || kind == 8 ? 0.264 : 0.315) - 0.053 * h;
        float along, aside;
        if (kind == 7)
        {
            along = mix(-bank, 0.08, smoothstep(0.62, 1.11, t));
            aside = sign(lane_) * bank * mix(abs(lane_) * 0.89, 1.0, smoothstep(0.36, 0.85, t));
        }
        else
        {
            float angle = sign(lane_) * (abs(lane_) * 1.05 + (1.60 - abs(lane_) * 0.62) * turn);
            along = -bank * cos(angle);
            aside = bank * sin(angle) * (kind == 5 ? 0.76 : 1.0);
        }
        return from + a * mix(0.38, along, travel) + across * mix(w0, aside, open);
    }
    vec2 heart = -0.13 * b + 0.13 * sqrt(h) * turned(2.0 * PI * g);    // wells up in a Light
    return from + mix(heart, b * 0.44 + vec2(-b.y, b.x) * w1, t * t * (3.0 - 2.0 * t));
}

void computemain()
{
    vec4 group = groups[gl_WorkGroupID.x];
    uint local_ = gl_LocalInvocationID.x, i = 2u * (uint(group.x) * uint(GROUP) + local_);
    int row = int(group.y) * ROWS;
    Way w;
    for (int k = 0; k < ROWS; k++) w.r[k] = links[row + k];
    uint rank = uint(group.z) + local_, n = rank + 4099u * uint(group.y);
    vec4 place = motes[i], own = motes[i + 1u];
    float dt = clock.y, len = w.r[1].x, long_ = (0.6 + 0.8 * chance(n, 9u)) * w.r[7].z;
    bool wanted = float(rank) < w.r[4].z && w.r[5].z == 0.0, beam = w.r[1].y < 0.5;
    // What can be seen of it, and where a mote begins again
    float lo = beam ? w.r[6].z : 0.0, hi = beam ? w.r[6].w : len, end = hi < len - 0.001 ? hi : len + long_;
    bool moved = w.r[7].w < -1.5 && w.r[4].w == clock.x, there = w.r[7].w < -0.5 && (moved || group.w == clock.x);
    vec2 fill = w.r[7].w < -1.5 && !moved ? vec2(lo, hi) : w.r[6].xy;
    if (group.w == clock.x) { place = vec4(0.0); own = vec4(0.0); }           // just given to it: what was here is over
    // Out of sight: set down in what has just come into it, at once. Whoever is still in sight stays, so nothing jumps, and it is as dense everywhere
    if (moved && own.y > 0.0 && own.w == 0.0 && (own.x < lo || own.x > end)) own = vec4(0.0);

    if (own.w > 0.0)                                              // by itself
    {
        vec2 way = place.xy - place.zw;
        float l = max(length(way), 0.0001);
        // Set free: slower than it came, each at its own speed, and apart
        vec2 go = w.r[1].y < 0.5 ? w.r[0].zw : way / l, aside = vec2(-go.y, go.x);
        vec2 step_ = (go * w.r[4].y * (0.25 + 0.65 * chance(n, 10u)) + aside * 0.55 * (chance(n, 16u) + chance(n, 17u) - 1.0)) * dt;
        place += vec4(step_, 0.92 * step_);
        own.w -= dt;
        if (own.w <= 0.0) own = vec4(0.0);
    }
    else if (own.y <= 0.0)                                        // not there
    {
        if (wanted)
        {
            float s = mix(fill.x, fill.y, chance(n, 11u + uint(clock.x * 60.0)));
            if (s > hi) s -= hi - lo;                             // the new stretch can be at both ends: it goes on at the beginning
            if (w.r[7].w < -0.5 || (clock.x - w.r[4].w) * clock.w >= s - w.r[6].x) own = vec4(s, there ? 1.0 : 0.0001, 0.0, 0.0);
        }
    }
    if (own.y > 0.0 && own.w == 0.0)
    {
        float u = lane(n, w.r[4].x + own.x - clock.z, clock.x);
        float wide_ = w.r[1].y > 10.5 ? smoothstep(0.05, 0.40, own.x / len) * (1.0 - smoothstep(0.50, 0.95, own.x / len)) : 0.0;
        own.x += w.r[4].y * (1.0 - 0.38 * wide_) * (1.10 - 0.28 * u * u) * (0.88 + 0.24 * chance(n, 12u)) * dt;          // slower where it opens, and quicker as it gathers
        if (w.r[5].z > 0.0 || hi >= len - 0.001 && own.x > end + 0.30)          // its way is gone, all of it or from here on
        {
            float some = chance(n, 13u);                          // most are gone soon: they thin out from the first picture on
            own.w = (w.r[5].z > 0.0 ? w.r[5].w : 0.40) * (0.12 + 0.88 * some * some);
        }
        else
        {
            if (own.x > end) own.x = lo + mod(own.x - lo, max(0.001, end - lo));          // that stretch may be shorter than a step
            own.y = clamp(own.y + (wanted ? dt / 0.10 : -dt / 0.25), 0.0, 1.0);
            // Where colors part, don't pull the new color back into the beam outside with the tail.
            float tail = own.x - long_;
            if (w.r[1].y == 4.0 && w.r[7].x > 0.0) tail = max(tail, min(own.x, 0.112));
            place = vec4(at(w, min(own.x, len), n), at(w, w.r[1].y < 0.5 || w.r[1].y > 8.5 && w.r[1].y < 10.5 ? max(tail, 0.0) : tail, n));
            // Threads are lighter and darker in turn, and what the player has just brought is a little lighter as it comes
            float k = floor(6.0 * chance(n, 1u)), p = w.r[4].x + own.x - clock.z;
            float since = clock.x - w.r[4].w - (own.x - w.r[6].x) / clock.w;
            own.z = 0.75 * sin(9.0 * TURN * p + 2.4 * k) + 0.5 * (chance(n, 14u) - 0.35) + (w.r[7].w > 0.5 && since > 0.0 && own.x >= w.r[6].x ? 0.20 * exp(-since / 0.08) : 0.0);
        }
    }
    motes[i] = place;
    motes[i + 1u] = own;
}
]]

local DRAW = "#pragma language glsl4\n" .. SHARED .. [[
varying vec2 across;
varying vec4 tint;

#ifdef VERTEX
readonly buffer Motes { vec4 motes[]; };
uniform vec4 look;            // the first group, half as wide as a mote is (in cells), a pixel (in cells), how much there is of all this
uniform vec4 board;           // where the board is, size of a cell
vec4 position(mat4 transform_projection, vec4 corner)
{
    int which = love_InstanceID, local_ = which - which / GROUP * GROUP;
    vec4 group = groups[int(look.x) + which / GROUP];
    int i = 2 * (int(group.x) * GROUP + local_);
    vec4 place = motes[i], own = motes[i + 1];
    int row = int(group.y) * ROWS;
    vec4 shape = links[row + 1], c0 = links[row + 2], c1 = links[row + 3];
    float t = clamp(own.x / shape.x, 0.0, 1.0);
    int kind = int(shape.y + 0.5);
    uint n = uint(group.z) + uint(local_) + 4099u * uint(group.y);
    // Join on the way to the point. In a Prism the tail is still in the arriving
    // beam when the head has already taken its own color.
    float change = kind == 0 ? t : smoothstep(0.25, 0.60, t);
    if (kind == 2 || kind == 7) change = smoothstep(0.10, 0.34, t);
    if (kind == 11) change = smoothstep(0.26, 0.52, t);           // from where they lie over each other
    if (kind == 4) change = smoothstep(0.075, 0.112, own.x);
    if (kind == 6) change = smoothstep(0.03, 0.17, t);
    if (kind == 3) change = smoothstep(0.28, 0.43, t - 0.08 * (1.0 - corner.x));
    vec4 c = mix(c0, c1, change);
    float shade = clamp(own.z, -1.0, 1.0), much = own.y * c.a;
    if (own.w > 0.0) { float left = clamp(own.w / 0.45, 0.0, 1.0); much *= left * left; }
    if (kind == 0 && chance(n, 8u) < 0.10) { much *= 0.30; shade = 0.0; }
    // Lighter and darker, always of its own color. White has hardly any darker: that would be gray
    float gray = min(c.r, min(c.g, c.b)) / max(c.r, max(c.g, c.b));
    vec3 own_ = shade > 0.0 ? mix(c.rgb, vec3(1.0), 0.50 * shade) : c.rgb * (1.0 + mix(0.55, 0.22, gray) * shade);
    float inside = kind == 0 || kind == 6 ? 0.0 : kind == 4 || kind == 10 ? 0.35 : kind == 9 ? 1.0 : smoothstep(0.05, 0.30, t);
    if (inside > 0.0)                                             // glass is bright itself, so they are lighter there
    {
        float strong = kind == 3 ? 1.0 : 0.0;
        float pale = kind == 8 ? 0.18 + 0.30 * max(shade, 0.0) : 0.02 + 0.46 * max(shade, 0.0) + 0.08 * strong;
        own_ = mix(own_, mix(c.rgb, vec3(1.0), pale), inside);
        much *= mix(1.0, (1.0 + 0.9 * strong) * 1.2, inside);
        if (kind == 1 || kind == 11) much *= mix(0.84, 0.42, smoothstep(0.30, 0.52, t));
        if (kind == 9 || kind == 10) much *= smoothstep(0.0, 0.25, t);
        much *= 1.0 - smoothstep(0.84, 1.0, t);
    }
    if (kind == 2 || kind == 5 || kind == 7 || kind == 8)
        much *= shape.x > 1.0 ? 0.48 - 0.25 * smoothstep(0.05, 0.60, t) : 0.8 * (1.0 - smoothstep(0.13, 0.78, t));
    if (kind == 6) much *= (1.0 - t) * (1.0 - t);
    if (kind > 0) much *= smoothstep(0.0, kind < 8 || kind == 11 ? 0.046 : 0.10, t);
    // By itself it has its own color, nothing paler, and is never brighter than it was
    much *= 0.10 + 0.24 * abs(shade);
    if (own.w == 0.0) c.rgb = own_;
    vec2 way = place.xy - place.zw;
    float l = length(way);
    vec2 d = l > 0.0001 ? way / l : vec2(1.0, 0.0), s = vec2(-d.y, d.x);
    // Never thinner than a pixel: there is less of it then
    float thin = look.y * (0.7 + 0.6 * chance(n, 15u)), half_ = max(thin, 0.75 * look.z);
    much *= thin / half_ * smoothstep(0.0, 0.03, l + 0.01);
    across = corner.xy;
    tint = vec4(c.rgb, much * look.w);
    vec2 p = mix(place.zw, place.xy, corner.x * 0.5 + 0.5) + d * corner.x * half_ + s * corner.y * half_ * 1.7;
    if (tint.a < 0.004) p = vec2(-99.0);
    return transform_projection * vec4(board.xy + (p - 0.5) * board.z, 0.0, 1.0);
}
#endif

#ifdef PIXEL
vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float y = 1.0 - across.y * across.y, x = 1.0 - across.x * across.x;
    return vec4(tint.rgb, color.a * tint.a * y * y * x);
}
#endif
]]

local mover, painter, square, buffers, tried          -- buffers: for each of two boards
local function prepare()
    local g, storage = love.graphics, { shaderstorage = true }
    local move, paint = g.newComputeShader((MOVE:gsub("//(%u+)//", Shaders))), g.newShader(DRAW)
    local two = {}
    for i = 1, 2 do
        two[i] = {
            links = g.newBuffer("floatvec4", LINKS * ROWS, storage), groups = g.newBuffer("floatvec4", MOST, storage),
            motes = g.newBuffer("floatvec4", MOST * GROUP * 2, storage),
            linkData = love.data.newByteData(LINKS * ROWS * 16), groupData = love.data.newByteData(MOST * 16),
        }
    end
    buffers = two
    square = g.newMesh({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }, "strip", "static")
    mover, painter = move, paint
end

-- Can it be done here? Tried once
local function ready()
    if tried then return mover ~= nil end
    tried = true
    local g = love.graphics
    if not (g.getSupported and g.newComputeShader and g.newBuffer and g.dispatchThreadgroups and g.getSupported().glsl4) then return false end
    local ok, why = pcall(prepare)
    if not ok then buffers = nil; print("[Chromatic Flow] no motes: " .. tostring(why)) end
    return ok
end
Energy.ready = ready

-- ── The table of the ways ────────────────────────────────────────────────────

local FACES = { "N", "E", "S", "W" }
local SIDES = { 1, 2, 3, 4 }
local DX, DY = { 0, 1, 0, -1 }, { -1, 0, 1, 0 }
local ANGLE = { -math.pi / 2, 0, math.pi / 2, math.pi }

-- Along a beam with this way, how much further one side of it gets to a Mirror than the other
local function slope(cell, f)
    local m = (cell.config.orient == "NW" or cell.config.orient == "SE") and 1 or -1       -- its line is x + m y = 0
    local dx, dy = DX[f], DY[f]
    return -(-dy + m * dx) / (dx + m * dy)
end

-- Does the piece take light in on this side?
local function takes(node, f)
    local kind = node.type
    if kind == "PRISM" then return f == node.into elseif kind == "BOOSTER" then return f == node.pass or f == node.feed end
    for _, into in ipairs(kind == "ORB" and node.ins or {}) do if into == f then return true end end
    return false
end
Energy.takes = takes

-- Every way light can go on this machine, dark ones too. A way has: key, kind, x, y (its cell), and where its light can be read:
-- o and at (three numbers from there), i and into. Beams have from and to, how far from the middle of their cell they run
function Energy.waysOf(machine, grid)
    local ways, comes = {}, {}
    for _, ray in ipairs(machine.rays) do
        local node, f, n = ray.node, ray.at / 3 + 1, #ray.beams
        local w = { key = node.x .. "," .. node.y .. "," .. FACES[f], kind = BEAM, x = node.x, y = node.y, f = f, ray = ray, node = node }
        w.from = node.type == "MIRROR" and 0 or RIM
        w.k0 = node.type == "MIRROR" and slope(node.cell, f) or 0
        w.k1 = 0
        if ray.target then
            local mirror = ray.target.type == "MIRROR"
            w.to, w.near = n - (mirror and 0 or RIM), n == 1
            if mirror then w.k1 = slope(ray.target.cell, f) end
            w.into_ = takes(ray.target, ray.into / 3 + 1)
            comes[ray.target] = comes[ray.target] or {}
            comes[ray.target][ray.into / 3 + 1] = ray
        else
            local x, y = node.x + DX[f] * (n - 1), node.y + DY[f] * (n - 1)
            local ring = grid:getHole(x, y)
            w.to, w.near = ring and n - 1 - RIM or n - 0.5, ring ~= nil and n == 2
            if ring and ring.entryDir == FACES[f] then
                ways[#ways + 1] = { key = w.key .. ">ring", kind = HEART, x = x, y = y, into = (f + 1) % 4 + 1, beam = ray.beams[n], ring = ring, along = n - 1, ray = ray }
            end
        end
        ways[#ways + 1] = w
    end
    for _, node in ipairs(machine.nodes) do
        local key, kind, come = node.x .. "," .. node.y .. ">", node.type, comes[node] or {}
        local function add(what, into, out)
            ways[#ways + 1] = { key = key .. what .. (into or "") .. (out or ""), kind = what, x = node.x, y = node.y, into = into, out = out, node = node, ray = into and come[into] }
        end
        if kind == "ORB" then
            for _, into in ipairs(node.ins) do
                if come[into] then
                    for _, out in ipairs(node.outs) do add(JOIN, into, out) end
                    if #node.outs == 0 then add(KEEP, into) end
                end
            end
        elseif kind == "PRISM" and come[node.into] then
            for c = 1, 3 do add(PART, node.into, node.outs[c]); ways[#ways].c = c end
        elseif kind == "BOOSTER" then
            if come[node.pass] then add(PASS, node.pass, node.exit); add(HOLD, node.pass, node.exit); add(GIVE, node.pass, node.exit) end
            if come[node.feed] then add(FEED, node.feed) end
        elseif kind == "SOURCE" then add(WELL, nil, node.outs[1])
        elseif kind == "WALL" and node.cell.config.look ~= "steel" then
            for into = 1, 4 do if come[into] then add(SPREAD, into) end end
        end
        if kind ~= "MIRROR" and kind ~= "WALL" then                   -- and what comes where the glass takes nothing in
            for into = 1, 4 do
                if come[into] and not takes(node, into) then add(HOLD, into) end
            end
        end
    end
    return ways
end

local LONG = { [BEAM] = 0.42, [JOIN] = 0.09, [KEEP] = 0.12, [PART] = 0.12, [PASS] = 0.30, [FEED] = 0.13, [HOLD] = 0.10, [SPREAD] = 0.12, [HEART] = 0.09, [WELL] = 0.10, [GIVE] = 0.12, [MIX] = 0.12 }     -- how long a mote is, as light in motion is
local FAINT = 0.012                  -- as the renderer: less than this isn't drawn
local INLET = FAINT * math.exp(-FADING)  -- the renderer reads the incoming beam one cell earlier
local light = Style.light

-- A number that stays the same as long as the light on a way does
local function pulse(w)
    local kind, node = w.kind, w.node
    local b = kind == BEAM and w.ray.beams[1] or w.beam
    if b then return b.r + 2.1 * b.g + 4.3 * b.b end
    local n, i, o = 0, Steady.light(node)
    if w.into then local at = w.into * 3; n = i[at - 2] + 2.1 * i[at - 1] + 4.3 * i[at] end
    if w.out then local at = w.out * 3; n = n + 9.7 * (o[at - 2] + 2.1 * o[at - 1] + 4.3 * o[at]) end
    if kind == GIVE or kind == FEED then
        local glass = Steady.glass(node.cell.glass)
        n = n + 31 * (glass.r + 2.1 * glass.g + 4.3 * glass.b)
        if kind == FEED then
            local at = node.exit * 3
            if o[at - 2] + o[at - 1] + o[at] > FAINT then n = n + 100 end
        end
    elseif kind == HOLD and not w.out then for f = w.into * 3 - 2, w.into * 3 do n = n + 13.1 * o[f] end
    elseif kind == KEEP or kind == JOIN or kind == SPREAD then for f = 1, 12 do n = n + 0.13 * f * i[f] end end
    return n
end

-- What runs along a way right now: brightness and color where it begins and where it ends, as the solver has them. nil if it
-- is dark. meeting(key) says where a beam runs into another one: the contact, and which of the two it is
local out, outgoing = {}, {}
function Energy.look(w, meeting, beams)
    local kind, node = w.kind, w.node
    out.stop, out.held, out.share, out.len, out.speed, out.kind = nil, nil, 1, nil, FLOW, kind
    if kind == BEAM then
        local b = w.ray.beams[1]
        local I = b.r + b.g + b.b
        if I <= FAINT then return nil end
        local stop = w.to
        if meeting then
            local e, step = meeting(w.key)
            if e then
                local far = (step > 0 and e.oneAt + (e.push or 0) or e.twoAt - (e.push or 0)) - (b.along or 0)
                if far < stop then stop, out.stop = far, true end
            end
        end
        out.len = stop - w.from
        if out.len <= 0.05 then return nil end
        out.I0, out.I1 = I * math.exp(-FADING * w.from), I * math.exp(-FADING * stop)
        out.c0 = light(b.r, b.g, b.b); out.c1 = out.c0
        out.along = (b.along or 0) + w.from
        out.speed = FLOW * math.min(1.6, 0.85 + 0.30 * I ^ 0.5)          -- strong light is quicker
        if out.I1 < FAINT then return nil end
        return out
    end
    local along = w.ray and (w.ray.beams[1].along or 0) + #w.ray.beams - RIM or 0          -- where the beam hands it over
    out.along = along
    if kind == HEART then
        local b = w.beam
        local I = b.r + b.g + b.b
        if I <= FAINT or beams and Goals.state(w.ring, beams) ~= "lit" or (w.ring.heart or 1) < 0.5 then return nil end          -- only what it takes in
        out.I0, out.I1, out.c0 = I, I, light(b.r, b.g, b.b)
        out.c1, out.len, out.along = out.c0, 1.28, (w.ray.beams[1].along or 0) + w.along - RIM
        out.speed = FLOW * 0.63
        return out
    end
    local i, o = Steady.light(node)
    local at, to = w.into and w.into * 3 - 2, w.out and w.out * 3 - 2
    local r, g, b = 0, 0, 0
    if at then r, g, b = i[at], i[at + 1], i[at + 2] end
    if kind == GIVE then
        local glass = Steady.glass(node.cell.glass)
        if glass.r + glass.g + glass.b < 0.02 then return nil end
        -- As much of it as joins the beam
        local before, after = r + g + b, o[to] + o[to + 1] + o[to + 2]
        local more = Power.work(glass, r, g, b)
        if after <= FAINT or more < 0.02 then return nil end
        out.c0 = light(o[to], o[to + 1], o[to + 2])
        out.I0, out.I1, out.len, out.share = math.min(3, more * before), after, 0.50, 0.5
        out.c1 = out.c0
        return out
    end
    if kind == WELL then r, g, b = o[to], o[to + 1], o[to + 2]
    elseif kind == PART then                              -- white comes in, and this much of it is this color
        local all = r + g + b
        local own = i[at + w.c - 1]
        if own <= FAINT then return nil end
        out.I0, out.I1, out.c0, out.share, out.len = all, own, light(r, g, b), own / all, 0.86
        out.c1 = light(w.c == 1 and 1 or 0, w.c == 2 and 1 or 0, w.c == 3 and 1 or 0)
        return out
    end
    local I = r + g + b
    if I <= ((kind == JOIN or kind == KEEP) and INLET or FAINT) then return nil end
    out.I0, out.I1, out.c0 = I, I, light(r, g, b)
    out.c1, out.len = out.c0, 0.6
    if kind == WELL then return out end
    if kind == JOIN then
        local O = o[to] + o[to + 1] + o[to + 2]
        if O > FAINT then
            local colors = 0
            for f = 1, 4 do outgoing[f] = 0 end
            for _, f in ipairs(node.ins) do
                local amount = i[f * 3 - 2] + i[f * 3 - 1] + i[f * 3]
                if amount > INLET then colors = colors + 1 end
            end
            for _, f in ipairs(node.outs) do outgoing[f] = O end
            out.I0, out.I1, out.c1 = I * math.exp(FADING * RIM), O * math.exp(-FADING * RIM), light(o[to], o[to + 1], o[to + 2])
            if colors > 1 then
                out.kind, out.mid, out.share = MIX, Style.plume(out.I0), 1 / #node.outs
                out.len = (w.into - w.out) % 4 == 2 and 0.76 or 0.6484          -- straight on, or round a bend: see course() in shaders.lua
                return out
            end
            out.bend, out.start, out.share = Style.riverPath(w.into, w.out, outgoing)
            out.len = out.bend == 0 and 0.76 or 0.66
            return out
        end
        -- Too faint to leave after division. Keep only one way per inlet.
        if w.out ~= node.outs[1] then return nil end
        kind, out.kind, to = KEEP, KEEP, nil
    end
    if to then
        local O = o[to] + o[to + 1] + o[to + 2]
        if kind == HOLD then                              -- what the glass doesn't carry along
            if select(2, Power.work(Steady.glass(node.cell.glass), r, g, b)) < 0.03 then return nil end
            local hr, hg, hb = Power.heldBack(Steady.glass(node.cell.glass), r, g, b)          -- in its own color
            out.c1 = light(hr, hg, hb)
            out.share, out.len, out.speed = (hr + hg + hb) / I, 0.62, 1.1
            return out
        end
        if O <= FAINT then return nil end
        out.I1, out.c1 = O, light(o[to], o[to + 1], o[to + 2])
        out.held = select(2, Power.work(Steady.glass(node.cell.glass), r, g, b))
        out.I0, out.I1 = I * math.exp(FADING * RIM), O * math.exp(-FADING * Pieces.LEAVE)
        out.len, out.speed, out.share = RIM + Pieces.LEAVE, FLOW * (O > I and 1.5 or 1), math.min(1, O / I)
    elseif kind == HOLD then
        if o[at] + o[at + 1] + o[at + 2] > FAINT then return nil end          -- light comes out there, and stops it before
        out.len, out.speed = node.type == "SOURCE" and 0.34 or 0.62, 1.1          -- as far as it is seen, see pieces.lua
    elseif kind == FEED then
        local glass = Steady.glass(node.cell.glass)
        local exit = node.exit * 3
        if o[exit - 2] + o[exit - 1] + o[exit] > FAINT then out.len = 0.72
        else out.len, out.speed = 1.28, FLOW * 0.63 end
        if glass.r + glass.g + glass.b > 0.02 then out.c1 = light(glass.r, glass.g, glass.b) end
    elseif kind == KEEP or kind == SPREAD then             -- takes on what is in there
        local R, G, B = 0, 0, 0
        for _, f in ipairs(kind == SPREAD and SIDES or node.ins) do R, G, B = R + i[f * 3 - 2], G + i[f * 3 - 1], B + i[f * 3] end
        out.c1, out.len, out.speed = light(R, G, B), 1.28, FLOW * 0.63
    end
    return out
end

-- ── Motes for the ways that are lit ──────────────────────────────────────────

-- One board and which motes it has. card: its buffers, nil without a graphics card. near: the ways that can be seen, window: how far
-- that goes. asked: how many motes all these would like on squares of 54 points; share: how much of that they get
local function newStage(grid, card)
    local s = { grid = grid, card = card, now = 0, ways = {}, near = {}, going = {}, freeGroups = {}, freeLinks = {}, window = { none = true }, old = {}, beams = 0, all = 0, asked = 0, share = 0, most = 0 }
    for i = MOST - 1, 0, -1 do s.freeGroups[#s.freeGroups + 1] = i end
    for i = LINKS - 1, 0, -1 do s.freeLinks[#s.freeLinks + 1] = i end
    return s
end
Energy.newStage = newStage

-- How far away a board is seen from: 0 near enough for motes, 1 too far. The small boards on the title are looked at as they are
local function distance(cam)
    if not cam or not cam.play then return 0 end
    local k = math.max(0, math.min(1, (CLOSE - cam.cs) / (CLOSE - FAR)))
    return k * k * (3 - 2 * k)
end

-- Takes a new way in: its motes come from from on, at the speed of the front. news: 1 if the player has brought this light, -1 if it
-- was there before the board was seen, 0 if a machine has lit it
local FRONT, ATONCE = 26, 1e6
local function begin(s, w, look, news)
    local link = table.remove(s.freeLinks)
    if not link then return end
    s.most = math.max(s.most, link)
    local lit = table.remove(s.old) or { groups = {}, given = {} }
    lit.link, lit.born, lit.fill0, lit.fill1, lit.lo, lit.hi = link, s.now, 0, look.len, 0, look.len
    lit.front, lit.news, lit.asks, lit.count, lit.need, lit.beam = news < 0 and ATONCE or FRONT, news, 0, 0, 0, w.kind == BEAM
    lit.less, lit.new, lit.moved, lit.dead, lit.told = nil, nil, nil, nil, nil
    w.lit = lit
end

-- Lets a way go. Its motes fly on for so long
local function finish(s, lit, long)
    lit.dead, lit.long = s.now, long
    s.going[#s.going + 1] = lit
    s.changed = true
end

local function write(s, w, look)
    local lit, d = w.lit, s.card and s.card.linkData
    if not d then return end
    local c0, c1, kind = look.c0, look.c1, look.kind
    local k0, k1, bend, wide = w.k0 or 0, w.k1 or 0, look.held or 0, Style.beamWidth(look.I0)
    local dx, dy, x, y = 0, 0, w.x, w.y
    if kind == BEAM then
        dx, dy = DX[w.f], DY[w.f]
        x, y = x + dx * w.from, y + dy * w.from
        local near = w.near and 8 or 9
        if w.node.type ~= "MIRROR" then k0 = near end
        if w.into_ and not look.stop then k1 = near end
    elseif kind == JOIN then
        dx, k0, k1, bend = look.start, look.share, 1, look.bend
    elseif kind == MIX then k0 = look.mid
    elseif kind == PASS then
        dx, dy = DX[w.out], DY[w.out]
        x, y = x - dx * RIM, y - dy * RIM
    end
    local a1 = kind == BEAM and lit.hi or w.out and ANGLE[w.out] or 0
    if kind == HOLD then
        local cell, face = w.node.cell, FACES[w.into]
        w.edge = w.edge or Pieces.along(Pieces.shape(cell.type, cell.config), face)
        local edge = w.edge
        dx, dy, k0, k1, a1, bend = edge[1], edge[2], edge[3], edge[4], edge[5], edge[6]
        if w.out then wide = wide - 2 * Style.throat(wide / 2, 0) end          -- at the mouth of a Boost; on the outside of a piece nothing narrows it
    end
    local pool = (kind == KEEP or kind == SPREAD or kind == FEED or kind == HEART) and look.len > 1
    d:setFloat(lit.link * ROWS * 16, x, y, dx, dy, look.len, kind, wide, Style.beamWidth(look.I1),
        c0[1], c0[2], c0[3], Style.beamAlpha(look.I0), c1[1], c1[2], c1[3], Style.beamAlpha(look.I1),
        look.along % 48, look.speed, lit.count, lit.news == -2 and lit.moved or lit.front == ATONCE and lit.born - 100 or lit.born, k0, k1, 0, 0,
        lit.fill0, lit.fill1, kind == BEAM and lit.lo or w.into and ANGLE[w.into] or 0, a1, bend, look.stop and 1 or 0, look.stop and 0.15 or pool and 0.21 or LONG[kind], lit.news)
end

-- How many motes a way would like to have
local function wanted(kind, look)
    local width = 0.5 * (Style.beamWidth(look.I0) + Style.beamWidth(look.I1))
    local n = DENSE * width * look.len * look.share
    if kind == HEART or kind == WELL then n = n * 0.9 elseif kind == PART then n = n * 1.5 elseif kind ~= BEAM then n = n * 0.8 end
    return n
end

local function giveBack(s, lit, keep)
    while #lit.groups > keep do
        s.freeGroups[#s.freeGroups + 1] = table.remove(lit.groups)
        table.remove(lit.given)
        s.changed = true
    end
    lit.less = nil
end

-- It is over, and what was used for it can be used again
local function free(s, lit)
    giveBack(s, lit, 0)
    s.freeLinks[#s.freeLinks + 1], s.old[#s.old + 1] = lit.link, lit
end

-- Nobody has any over: what flies on lets go of its groups, and so does whoever has more than it needs
local function collect(s)
    for _, lit in ipairs(s.going) do giveBack(s, lit, 0) end
    for _, w in ipairs(s.near) do if w.lit and #w.lit.groups > w.lit.need then giveBack(s, w.lit, w.lit.need) end end
end

local function countOf(asks, k) return math.max(1, math.floor(asks * k + 0.5)) end

-- The share of what all ways would like that everybody gets, so that it is enough for all. Smaller squares have room for fewer as well.
-- A machine that beats asks for more and for less all the time, and that alone changes nothing: SPARE is there for it
local function sharing(s, cam)
    local quality = math.max(0.25, math.min(1.15, cam.cs / 54)) * (1 - distance(cam))
    local asked, room, there = s.asked * quality, 1, MOST - SPARE
    if s.at and math.abs(asked - s.at) <= 0.05 * s.at then room = s.room
    else
        -- A way takes whole groups, on average half of one more than it has motes for; if that isn't enough, one
        if asked / GROUP + s.lit > there then
            for half = 0.5, 1, 0.5 do
                room = math.max(0.02, math.min(1, (there - half * s.lit) * GROUP / asked))
                local need = 0
                for _, w in ipairs(s.near) do if w.lit then need = need + math.ceil(countOf(w.lit.asks, quality * room) / GROUP) end end
                if need <= there then break end
            end
        end
        s.at = asked
    end
    s.room = room
    return quality * room
end

-- Now that all have asked, everybody gets as many as there are for them
local function share(s, cam)
    local k = sharing(s, cam)
    local all, d = math.abs(k - s.share) > 0.01 * s.share, s.card and s.card.linkData
    if all then s.share = k end
    if not all and not s.asks and not s.short then return end
    local short = false
    for _, w in ipairs(s.near) do
        local lit = w.lit
        if lit then
            if all or lit.new then
                local n = countOf(lit.asks, s.share)
                lit.new = nil
                if n ~= lit.count then
                    lit.count, lit.need = n, math.ceil(n / GROUP)
                    if d then d:setFloat((lit.link * ROWS + 4) * 16 + 8, n); s.told = true end
                    if #lit.groups <= lit.need + 1 then lit.less = nil else lit.less = lit.less or s.now end          -- given back once they have faded
                end
            end
            short = short or #lit.groups < lit.need
        end
    end
    s.asks, s.short = false, false
    if not short then return end
    local missing = 0
    for _, w in ipairs(s.near) do if w.lit then missing = missing + math.max(0, w.lit.need - #w.lit.groups) end end
    if missing > #s.freeGroups then collect(s) end
    for _, w in ipairs(s.near) do
        local lit = w.lit
        while lit and #lit.groups < lit.need do
            local g = table.remove(s.freeGroups)
            if not g then s.short = true; break end
            lit.groups[#lit.groups + 1], lit.given[#lit.given + 1] = g, s.now
            s.changed = true
        end
    end
end

-- Another machine: ways that are still there keep what they have
local function rebuild(s, view)
    local old = {}
    for _, w in ipairs(s.ways) do if w.lit then old[w.key] = w end end
    s.ways, s.machine = Energy.waysOf(view.machine, view.grid), view.machine
    for _, w in ipairs(s.ways) do
        local before = old[w.key]
        if before then w.lit, w.hue, old[w.key] = before.lit, before.hue, nil end
    end
    for _, w in pairs(old) do finish(s, w.lit, LINGER) end
    s.window.none = true
end

-- Which stretch of a way is in the window, from where it begins. nil if none is
local function within(w, win)
    if w.kind ~= BEAM then
        if w.x < win.l - 0.5 or w.x > win.r + 0.5 or w.y < win.t - 0.5 or w.y > win.b + 0.5 then return nil end
        return 0, math.huge
    end
    local a, b
    if DX[w.f] ~= 0 then
        if w.y < win.t - 0.5 or w.y > win.b + 0.5 then return nil end
        if DX[w.f] > 0 then a, b = win.l - w.x, win.r - w.x else a, b = w.x - win.r, w.x - win.l end
    else
        if w.x < win.l - 0.5 or w.x > win.r + 0.5 then return nil end
        if DY[w.f] > 0 then a, b = win.t - w.y, win.b - w.y else a, b = w.y - win.b, w.y - win.t end
    end
    if a >= w.to or b <= w.from then return nil end
    return math.max(0, a - w.from), b >= w.to and math.huge or b - w.from
end

-- What can be seen now. Most of the time that is still in the window, and nothing has to be done. A small board is all there. Returns
-- whether the window is another one
local function sight(s, cam)
    local win, r, cs = s.window, cam.play, cam.cs
    local x0, x1, y0, y1 = -1e6, 1e6, -1e6, 1e6
    if r then x0, y0 = (r.x - cam.x) / cs + 0.5, (r.y - cam.y) / cs + 0.5; x1, y1 = x0 + r.w / cs, y0 + r.h / cs end
    local holds = win.l and x0 - MUST >= win.l and x1 + MUST <= win.r and y0 - MUST >= win.t and y1 + MUST <= win.b
        and win.r - win.l <= 1.25 * (x1 - x0 + 2 * MORE)
    if holds and not win.none then return false end
    local first = win.l == nil
    if not holds then win.l, win.r, win.t, win.b = x0 - MORE, x1 + MORE, y0 - MORE, y1 + MORE end
    win.none = nil
    local near = s.near
    for i = #near, 1, -1 do near[i] = nil end
    for _, w in ipairs(s.ways) do
        local lo, hi = within(w, win)
        if lo then
            near[#near + 1] = w
            w.comes = not first and w.seen == false          -- it was there, but out of sight
            if not w.seen or lo ~= w.lo or hi ~= w.hi then w.pulse = nil end
            w.lo, w.hi, w.seen = lo, hi, true
        else
            if w.lit then free(s, w.lit); w.lit, s.changed = nil, true end          -- nobody sees it go
            w.seen = false
        end
    end
    s.asks = true
    return not holds and not first
end

-- Another stretch of this beam can be seen, from lo to hi: where that is new, which can be at both ends
local function move(s, lit, lo, hi)
    local a, b = math.max(lo, lit.lo), math.min(hi, lit.hi)
    if b <= a or hi - b + a - lo < 0.001 then lit.fill0, lit.fill1 = lo, hi          -- all of it, or nothing
    else lit.fill0, lit.fill1 = b, hi + a - lo end
    lit.lo, lit.hi, lit.news, lit.moved, lit.front = lo, hi, -2, s.now, ATONCE
end

local function another(a, b) return math.abs(a[1] - b[1]) + math.abs(a[2] - b[2]) + math.abs(a[3] - b[3]) > 0.2 end

-- Too far away for any: all of them go, and when somebody comes near again it is as if the board had just been opened
local function clear(s)
    if not s.machine then return end
    for _, w in ipairs(s.near) do if w.lit then free(s, w.lit) end end
    for i = #s.going, 1, -1 do free(s, table.remove(s.going, i)) end
    s.ways, s.near, s.machine, s.window, s.at, s.changed = {}, {}, nil, { none = true }, nil, true
    s.most = 0                                   -- nothing is told any more about ways that are gone
end

-- Everything that is only arithmetic: which ways are lit, and how many motes each has. Works without a graphics card
function Energy.plan(s, view, dt, meeting)
    s.now = s.now + math.max(dt, 0.001)          -- time always goes on: motes that were given out in this picture are told by it
    if distance(view.cam) >= 1 then return clear(s) end
    local fresh, edited = s.machine == nil, false
    if s.machine ~= view.machine then rebuild(s, view); edited = not fresh end
    local shifted = sight(s, view.cam)
    local contacts, asked, count = view.contacts and view.contacts.n > 0, 0, 0
    for _, w in ipairs(s.near) do
        local now, lit = pulse(w), w.lit
        -- Most of the time nothing has happened to it. A ring says for itself when it takes light in, and where two beams
        -- meet moves with their swells
        if fresh or edited or w.kind == HEART or not w.pulse or contacts and w.kind == BEAM and meeting and meeting(w.key) or math.abs(now - w.pulse) > 0.004 or lit and s.now - lit.born < 0.8 then
            w.pulse = now
            local look = Energy.look(w, meeting, view.beams)
            if look and w.lo >= look.len then look = nil end          -- it ends before it can be seen
            if lit and (not look or edited and another(w.hue, look.c0)) then
                finish(s, lit, edited and not look and LINGER or OUT)          -- of another color it is a new beam, and two at a time would be a lie
                w.lit = nil
            end
            if look then
                if not w.lit then begin(s, w, look, (fresh or w.comes) and -1 or edited and 1 or 0) end
                w.hue, lit = look.c0, w.lit
                if not lit then w.pulse = nil                    -- no room in the table right now: it asks again
                else
                    local lo, hi = w.lo, math.min(w.hi, look.len)
                    if lit.count == 0 then lit.lo, lit.hi, lit.fill0, lit.fill1 = lo, hi, lo, hi          -- it begins
                    elseif shifted and math.abs(lo - lit.lo) + math.abs(hi - lit.hi) > 0.001 then move(s, lit, lo, hi)
                    elseif edited and hi > lit.hi + 0.2 then             -- it goes on from where it ended
                        lit.fill0, lit.fill1, lit.born, lit.front, lit.news = lit.hi, hi, s.now, FRONT, 1
                    elseif s.now - lit.born > 0.6 or hi < lit.hi - 0.2 then
                        lit.fill0, lit.fill1, lit.front, lit.news = lo, hi, ATONCE, 0
                    end
                    lit.lo, lit.hi = lo, hi
                    local asks = wanted(w.kind, look) * (hi - lo) / look.len
                    if asks ~= lit.asks then lit.asks, lit.new, s.asks = asks, true, true end
                    write(s, w, look)
                    s.told = true
                end
            end
        end
        lit, w.comes = w.lit, nil
        if lit then
            asked, count = asked + lit.asks, count + 1
            if lit.less and s.now - lit.less > FADED then giveBack(s, lit, lit.need) end
        end
    end
    s.asked, s.lit = asked, count
    for i = #s.going, 1, -1 do
        local lit = s.going[i]
        if s.now - lit.dead > lit.long + 0.05 then
            free(s, table.remove(s.going, i))
            s.changed = true
        elseif s.card and not lit.told then
            lit.told, s.told = true, true
            s.card.linkData:setFloat((lit.link * ROWS + 5) * 16 + 8, lit.dead, lit.long)
        end
    end
    share(s, view.cam)
end

local function list(s, lit, n)
    for i, g in ipairs(lit.groups) do
        s.card.groupData:setFloat(n * 16, g, lit.link, (i - 1) * GROUP, lit.given[i])
        n = n + 1
    end
    return n
end

-- ── Every picture ────────────────────────────────────────────────────────────

local function alive(view)
    local prefs = view and view.prefs
    return Energy.on and view and view.machine and view.beams and not (prefs and (prefs.calm or prefs.shapes))
end

-- The board that shows, and the one before: it still does while a menu comes over it, and is as it was if the player goes back
local stages, stage = {}, nil
local function stageOf(grid) return stages[1] and stages[1].grid == grid and stages[1] or stages[2] and stages[2].grid == grid and stages[2] or nil end

-- Are there motes on this board now?
function Energy.shows(view) return stageOf(view.grid) ~= nil and alive(view) and true or false end

-- How much its beams swell, 0 to 1, see Style.swells: not at all where motes show the flow, and all of it from far away or without them
function Energy.swells(view) return Energy.shows(view) and distance(view.cam) or 1 end

-- Before the picture, once: on an iPhone the graphics card would have to put the screen away for it and fetch it again
local clock = { 0, 0, 0, FRONT }
function Energy.update(view, dt, meeting)
    -- An app that is put away may not ask anything of the graphics card any more, or iOS ends it
    if love.graphics.isActive and love.graphics.isActive() == false then return end
    if not alive(view) or not ready() then stage, stages[1], stages[2] = nil, nil, nil; return end
    local s = stageOf(view.grid)
    if not s then
        local i = stages[1] and stages[1] == stage and 2 or 1
        s = newStage(view.grid, buffers[i])
        stages[i] = s
    end
    stage = s
    local card = s.card
    Energy.plan(s, view, dt, meeting)
    if s.changed then
        local n = 0
        for _, w in ipairs(s.near) do if w.lit and w.kind == BEAM then n = list(s, w.lit, n) end end
        for _, lit in ipairs(s.going) do if lit.beam then n = list(s, lit, n) end end
        s.beams = n
        for _, w in ipairs(s.near) do if w.lit and w.kind ~= BEAM then n = list(s, w.lit, n) end end
        for _, lit in ipairs(s.going) do if not lit.beam then n = list(s, lit, n) end end
        s.all, s.changed = n, false
        if n > 0 then card.groups:setArrayData(card.groupData, 1, 1, n) end
    end
    if s.all == 0 then return end
    if s.told then card.links:setArrayData(card.linkData, 1, 1, (s.most + 1) * ROWS); s.told = false end
    clock[1], clock[2], clock[3] = s.now, dt, (view.time or 0) * FLOW % 384
    mover:send("Links", card.links)
    mover:send("Groups", card.groups)
    mover:send("Motes", card.motes)
    mover:send("clock", clock)
    mover:send("swells", Style.swells(Energy.swells(view)))
    love.graphics.dispatchThreadgroups(mover, s.all, 1, 1)
end

-- part: "beams", over those, or "glass", over the pieces
local look, board = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
function Energy.draw(view, part)
    local s = stageOf(view.grid)
    if not s or not alive(view) then return end
    local first, n = part == "beams" and 0 or s.beams, part == "beams" and s.beams or s.all - s.beams
    if n <= 0 then return end
    local cam, g = view.cam, love.graphics
    local x0, y0 = g.transformPoint(0, 0)
    local x1, y1 = g.transformPoint(1, 0)
    local pixels = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) * g.getDPIScale() * cam.cs
    look[1], look[2], look[3], look[4] = first, 0.0075, 1 / pixels, Energy.strength
    board[1], board[2], board[3] = cam.x, cam.y, cam.cs
    painter:send("Links", s.card.links)
    painter:send("Groups", s.card.groups)
    painter:send("Motes", s.card.motes)
    painter:send("look", look)
    painter:send("board", board)
    local before = g.getShader()
    g.setShader(painter)
    g.setBlendMode("alpha")
    Style.color(Style.white)
    g.drawInstanced(square, n * GROUP)
    g.setShader(before)
end

function Energy.stage() return stage end
function Energy.count() return stage and stage.all * GROUP or 0, stage and #stage.ways or 0 end

return Energy

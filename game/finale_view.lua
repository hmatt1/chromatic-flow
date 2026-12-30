-- How it looks when a level is solved, and the way on. What happens when is in finale.lua: light runs through
-- the board, every piece answers, the rings keep it until all have theirs, and then it comes home, into the ring
-- that leads on.
--
-- It is all light and glass: nothing falls, shakes or says well done. A small level is a small thing, a big machine
-- shines all over, because there is more of it.

local Style     = require "game.style"
local Energy    = require "game.energy"
local Shaders   = require "game.shaders"
local Pieces    = require "game.pieces"
local Glass     = require "game.glass"
local Particles = require "game.particles"
local Layout    = require "game.layout"
local Levels    = require "game.level_book"
local W         = require "game.widgets"
local Ready     = require "game.ready"

local FinaleView = { arrival = "new" }

-- ── Shaders ──────────────────────────────────────────────────────────────────

-- A level is solved, and light runs once more through all of it. Every ray is the same square, put in its
-- place by three groups of numbers: where it starts and which way it goes; its length, when the light sets
-- off, half the width of its beam, how bright it is; its color, and which pieces narrow it, see openings(). Distances are in cells, times in seconds.
-- A pixel looks for the nearest place the light has come to, and how far on the front is since then: the
-- front is round and wide, and what it leaves behind is richer than before, until kept lets go of it. Drawn so
-- that the brighter one wins, not added up, so nothing bleaches and corners don't show.
Shaders.add("run", "#define MANY 64\n" .. Shaders.THROAT .. [[
varying LOVE_HIGHP_OR_MEDIUMP vec4 place;
varying LOVE_HIGHP_OR_MEDIUMP vec4 tint;
varying LOVE_HIGHP_OR_MEDIUMP vec4 power;    // how bright it is; does it come out of a piece, does it go into one, and how far that takes
varying LOVE_HIGHP_OR_MEDIUMP vec2 cell;

#ifdef VERTEX
uniform vec4 rays[3 * MANY];
uniform vec2 clock;                     // now, and cells a second

vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    int i = 3 * love_InstanceID;
    vec4 from = rays[i], way = rays[i + 1];
    float front = (clock.x - way.y) * clock.y, room = 1.7;
    float come = clamp(front, 0.0, way.x);
    place = vec4(mix(-room, come + room, vertex_position.x), mix(-room, room, vertex_position.y), front, way.x);
    tint = vec4(rays[i + 2].rgb, way.z);
    float how = rays[i + 2].w;
    power = vec4(way.w, mod(how, 2.0), mod(floor(how * 0.5), 2.0), how > 3.5 ? 0.24 : 0.50);
    vertex_position.xy = from.xy + from.zw * place.x + vec2(-from.w, from.z) * place.y;
    if (front < 0.0) { vertex_position.xy = from.xy; }
    cell = vertex_position.xy;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec3 kept;                      // how much of its light stays, how soft an edge is, how strong all of it is

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float front = place.z;
    float s = clamp(place.x, 0.0, min(front, place.w));
    float d = length(vec2(place.x - s, place.y));
    float ago = max(0.0, front - s);                     // cells since the front was here
    float wake = exp(-0.60 * ago), crest = exp(-1.7 * ago) * smoothstep(-0.05, 0.55, ago + 0.12);
    float r = tint.a * exp(-0.09 * s) * (1.0 + 0.50 * kept.x) + (0.03 + 0.06 * power.x) * wake + 0.085 * crest;
    r -= power.y * throat(r, s, 1.0, power.w) + power.z * throat(r, place.w - s, 0.0, power.w);          // as narrow as its beam at a piece
    float core = 1.0 - smoothstep(r - kept.y - 0.05 * wake, r + kept.y, d);
    float g = max(0.0, 1.0 - max(0.0, d - 0.5 * r) / (0.24 + 0.14 * kept.x + 0.72 * wake));
    float glow = g * g * g * (0.40 * kept.x + 0.60 * wake);
    // The lines of the board catch the light that goes by
    vec2 line = abs(fract(cell) - 0.5);
    float etched = 1.0 - smoothstep(0.5 * kept.y, 2.0 * kept.y, min(0.5 - line.x, 0.5 - line.y));
    float far = max(0.0, 1.0 - d / 1.65);
    glow += etched * far * far * (0.62 * wake + 0.10 * kept.x);
    vec3 light = mix(tint.rgb, vec3(1.0), 0.62 * crest * smoothstep(r, 0.25 * r, d));
    float a = min(1.0, max(core * max(wake, kept.x), glow)) * kept.z * step(0.0, front);
    return vec4(light * a, a);
}
#endif
]])

-- A ring of light that goes out over the board, and only its lines catch it. The square is the whole board, in cells;
-- origin: where it starts, how far it has come and how wide it is. tints: its colors, each towards its own side
Shaders.add("ripple", [[
varying LOVE_HIGHP_OR_MEDIUMP vec2 cell;

#ifdef VERTEX
uniform vec4 board;

vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    vertex_position.xy = mix(board.xy, board.zw, vertex_position.xy);
    cell = vertex_position.xy;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec4 origin;
uniform vec2 power;                     // how strong it is, how soft an edge is
uniform vec3 sides[5];
uniform vec3 tints[5];

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    vec2 p = cell - origin.xy;
    float d = length(p), off = (d - origin.z) / origin.w;
    float wave = off > 0.0 ? max(0.0, 1.0 - 3.0 * off) : exp(1.6 * off);
    vec2 line = abs(fract(cell) - 0.5);
    float etched = 1.0 - smoothstep(0.5 * power.y, 2.2 * power.y, min(0.5 - line.x, 0.5 - line.y));
    vec2 way = p / max(d, 0.01);
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 5; i++)
    {
        vec2 away = way - sides[i].xy;
        float w = sides[i].z / (0.35 + dot(away, away));
        sum += tints[i] * w * w;
    }
    vec3 light = sum / max(max(sum.r, sum.g), max(sum.b, 0.0001));
    float a = min(1.0, wave * power.x * (0.10 + 0.90 * etched));
    return vec4(light * a, a);
}
#endif
]])

-- The incoming light catches both lips of the opening, runs around the glass and draws together inside it.
-- Turned with the beam, so the opening is always on the left. One cell, edge to edge.
Shaders.add("gather", [[
varying LOVE_HIGHP_OR_MEDIUMP vec2 at;

#ifdef VERTEX
vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    at = vertex_position.xy * 0.5;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec4 glint;                     // how far round, strength, how far in, length of the reflection
uniform float rim;                       // inside, or just outside when there are shapes to see

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float u = atan(abs(at.y) + 0.001, -at.x) / 3.141593;       // opening to far side, either way
    float r = length(at), behind = glint.x - u;
    float d = r - rim * (1.0 - glint.z);
    float w = 0.052 + 0.051 * glint.y;
    float tip = exp(-behind * behind / (w * w * 2.0));
    float width = (0.28 + 0.52 * tip) * w;
    float core = exp(-d * d / (width * width));
    float trail = smoothstep(-w * 1.75, 0.0, behind) * (1.0 - smoothstep(0.03, glint.w, behind));
    float light = core + (0.30 + 0.68 * tip) * exp(-d * d * 75.0);
    float a = trail * smoothstep(0.09, 0.15, u);
    if (rim > 0.4) a *= smoothstep(0.44, 0.455, r);
    if (rim < 0.28) a *= 1.0 - smoothstep(0.29, 0.315, r);     // don't recolor the other beats
    a *= 1.0 - smoothstep(0.470, 0.50, r);
    return vec4(mix(color.rgb, vec3(1.0), (0.26 + 0.56 * tip) * core), a * min(1.0, light) * color.a);
}
#endif
]])

-- Light on its way from a ring to the way on: a drop with a long tail along a curve. The square strip is
-- bent into place here; x goes from the end of the tail to the front, y from side to side.
Shaders.add("stream", [[
varying LOVE_HIGHP_OR_MEDIUMP vec3 at;

#ifdef VERTEX
uniform vec4 curve[2];                  // its four points
uniform vec4 part;                      // tail and front on the way, 0 to 1, half the room to the sides, length in points

vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    float t = mix(part.x, part.y, vertex_position.x), u = 1.0 - t;
    vec2 a = curve[0].xy, b = curve[0].zw, c = curve[1].xy, d = curve[1].zw;
    vec2 p = u * u * u * a + 3.0 * u * u * t * b + 3.0 * u * t * t * c + t * t * t * d;
    vec2 way = 3.0 * u * u * (b - a) + 6.0 * u * t * (c - b) + 3.0 * t * t * (d - c);
    way /= max(0.001, length(way));
    float ahead = vertex_position.x > 0.999 ? part.z * 0.5 : 0.0;         // room for its round front
    at = vec3((1.0 - vertex_position.x) * part.w - ahead, vertex_position.y * part.z, vertex_position.x);
    vertex_position.xy = p + way * ahead + vec2(-way.y, way.x) * at.y;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec3 drop;                      // half its width in points, how bright, and where its threads are

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float t = clamp(at.z, 0.0, 1.0);
    // Thin at its end, widest shortly behind the front, and round there, like a drop that falls
    float body = pow(t, 1.25) * sqrt(clamp(at.x / (2.2 * drop.x) + 0.10, 0.0, 1.0));
    float r = drop.x * body, d = abs(at.y), all = 0.0;
    for (int i = 0; i < 4; i++)
    {
        float f = float(i);
        float y = at.y - r * (1.0 - 0.45 * t) * sin(2.1 * f + drop.z + (3.0 + 0.7 * f) * t);
        float w = 0.55 + (0.8 + 0.3 * f) * body;
        all += exp(-y * y / (w * w));
    }
    float ahead = 1.0 - smoothstep(-0.4 * drop.x, 0.9 * drop.x, -at.x);
    float shine = min(1.0, all) * smoothstep(0.0, 0.3, t);
    vec2 off = vec2(at.x - 0.9 * drop.x, at.y) / (0.78 * drop.x);
    off.x *= off.x > 0.0 ? 0.42 : 1.0;                                     // the heart of the drop, drawn out backwards
    float heart = exp(-dot(off, off)) * smoothstep(0.3, 0.9, t);
    float veil = max(0.0, 1.0 - max(0.0, length(vec2(min(0.0, at.x - 1.2 * drop.x), d)) - 0.4 * r) / (3.0 + 2.6 * drop.x * body));
    float a = min(1.0, max(max(shine * ahead, heart), veil * veil * veil * 0.85 * body)) * drop.y;
    return vec4(mix(color.rgb, vec3(1.0), 0.70 * heart + 0.10 * shine) * a, a);
}
#endif
]])

-- The light in the way on. A disc of glass, 1 from its middle to its edge; spots are where the lights that came
-- home are now, tints their colors: x, y and how much there is of it. Where two of them meet they mix. fill:
-- how far the light has opened from the middle, 0 to 1. squeeze: how hard a finger presses, 0 to 1
Shaders.add("well", [[
varying LOVE_HIGHP_OR_MEDIUMP vec2 at;

#ifdef VERTEX
vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    at = vertex_position.xy;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec3 spots[5];
uniform vec3 tints[5];
uniform vec4 state;                     // fill, squeeze, how soft an edge is, pulse

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float r = length(at);
    // It turns, faster further in
    float turn = 1.9 * (1.0 - r) * (1.0 + 0.6 * state.y);
    vec2 p = mat2(cos(turn), sin(turn), -sin(turn), cos(turn)) * at;
    vec3 sum = vec3(0.0);
    float much = 0.0;
    for (int i = 0; i < 5; i++)
    {
        vec2 away = p - spots[i].xy;
        float w = spots[i].z / (0.14 + dot(away, away) * (1.6 + 1.5 * state.y));
        w *= w;
        sum += tints[i] * w;
        much += w;
    }
    vec3 light = sum / max(max(sum.r, sum.g), max(sum.b, 0.0001));
    float deep = clamp(much * 0.026, 0.0, 1.0);                            // brighter where one of them is
    // Glass gathers it along its edge, most on the side away from the room's light; the middle is for the number
    float edge = smoothstep(0.42, 0.95, r) * (0.75 + 0.25 * dot(at, vec2(0.55, 0.83)));
    float bright = 0.44 + 0.40 * deep + 0.46 * edge + 0.40 * state.y + 0.60 * state.w;
    float full = 1.0 - smoothstep(-0.40, 0.02, r - 1.42 * state.x);
    float inside = 1.0 - smoothstep(0.93 - state.z, 0.93 + state.z, r);
    light = mix(light, vec3(1.0), clamp(0.35 * (bright - 1.0), 0.0, 0.5));
    return vec4(light * min(1.0, bright), full * inside * color.a);
}
#endif
]])

-- The light of the way on, let go: a ring of it that opens over the screen. Outside of it is still the dark, inside what comes
-- next. front: its middle, how far it has come, and how strong it still is
Shaders.add("opening", [[
varying LOVE_HIGHP_OR_MEDIUMP vec2 at;

#ifdef VERTEX
uniform vec4 screen;

vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    vertex_position.xy = screen.xy + screen.zw * vertex_position.xy;
    at = vertex_position.xy;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec4 front;
uniform vec3 dark;
uniform vec3 spots[5];
uniform vec3 tints[5];

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    vec2 p = at - front.xy;
    float d = length(p);
    float turn = 0.9 - 0.0035 * d;                       // they go on turning as they go out
    vec2 way = mat2(cos(turn), sin(turn), -sin(turn), cos(turn)) * p / (d + 30.0);
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 5; i++)
    {
        vec2 away = way - normalize(spots[i].xy + vec2(0.0001));
        float w = spots[i].z / (0.55 + dot(away, away));
        sum += tints[i] * w * w;
    }
    vec3 light = sum / max(max(sum.r, sum.g), max(sum.b, 0.0001));
    float off = d - front.z;
    float outside = smoothstep(-6.0, 2.0, off);
    // All of it full of light as it sets off, and then more and more a ring
    float inner = off < 0.0 ? exp(off / (30.0 + 170.0 * front.w * front.w)) : exp(-off / 30.0);
    float a = inner * min(0.92, 1.2 * front.w);
    return vec4(mix(dark, light, min(1.0, a)), max(outside, min(1.0, a)));
}
#endif
]])

-- What they are drawn on, and what they are told, kept to be used again
local square, strip, disc, lens
-- Made with the first board, long before the first of them is solved, or that would stumble
local function prepare()
    if lens then return end
    local pts = {}
    for i = 0, 95 do pts[i * 2 + 1], pts[i * 2 + 2] = 0.94 * math.cos(i * math.pi / 48), 0.94 * math.sin(i * math.pi / 48) end
    lens = Glass.new(pts, 0, 0)
    if not love.graphics.newMesh then return end
    square = love.graphics.newMesh({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }, "strip", "static")
    disc = love.graphics.newMesh({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }, "strip", "static")
    local bent = {}
    for i = 0, 48 do bent[#bent + 1], bent[#bent + 2] = { i / 48, -1 }, { i / 48, 1 } end
    strip = love.graphics.newMesh(bent, "strip", "static")
end
local CLOCK, KEPT, CURVE1, CURVE2, PART, DROP, STATE, FRONT = { 0, 0 }, { 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
local BOARD, ORIGIN, POWER, SIDES, ONE = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0 }, {}, {}
for i = 1, 5 do SIDES[i], ONE[i] = { 0, 0, 0 }, { 0, 0, 0 } end
-- ── What is going on ─────────────────────────────────────────────────────────

local GONE, OPEN = 0.36, 0.32             -- the richer light goes, once the rings let go; the way on opens over the screen
local FLASH = 0.42                        -- how long a piece answers
local HALO = 0.50                         -- and a ring
local MANY, NUMBERS = 64, 12              -- rays at a time, and numbers for each, as the shader wants them
local SPARKS = { from = 0.42, slow = 0.7, fast = 4.2, short = 0.35, long = 0.95, small = 0.018, big = 0.060, alpha = 0.95 }

local won, score = nil, nil               -- the win that shows now, and what goes with it
local rays, sent = nil, false             -- numbers for the shader. Written once: nothing is made while it runs
local sparked = 0                         -- how many rings have had their sparks
local press, speed = 0, 0                 -- how hard the way on is pressed, 0 to 1. It swings back like a thing does
local lights, weights, clock = {}, {}, 0  -- the colors in it, how much there is of each; and how long they have been moving
local spots, tints = {}, {}
for i = 1, 5 do spots[i], tints[i] = { 0, 0, 0 }, { 0, 0, 0 } end
local opening = nil                       -- { x, y, t }: it has been pressed
local NUMBER = 34                         -- the size of the number in it
local shown, HIDE = 1, 0.08               -- is the way on there? It goes for as long as the player has something in the hand

local function effects(view)
    local prefs = view.prefs
    if prefs and prefs.calm then return 0 end
    return prefs and prefs.effects or 1
end
local function calm(view) return view.prefs and view.prefs.calm end
-- The brighter light wins, so that nothing bleaches where two lie over each other
local function brighter()
    local can = love.graphics.getSupported and love.graphics.getSupported().lighten
    love.graphics.setBlendMode(can and "lighten" or "add", "premultiplied")
end
local function smooth(t) t = math.max(0, math.min(1, t)); return t * t * (3 - 2 * t) end
local function since(view) return view.time - view.won.t end
local function centre(cam, x, y) return cam.x + (x - 0.5) * cam.cs, cam.y + (y - 0.5) * cam.cs end

-- The colors of the light that came home, at most five. Two that are the same are one, and more of it. Of a single
-- one there are three spots, or nothing would seem to move
local function setLights(colors)
    lights, weights = {}, {}
    for _, rgb in ipairs(colors) do
        local c, same = Style.light(rgb[1], rgb[2], rgb[3]), nil
        for i, l in ipairs(lights) do if math.abs(c[1] - l[1]) + math.abs(c[2] - l[2]) + math.abs(c[3] - l[3]) < 0.25 then same = i end end
        if same then weights[same] = weights[same] + 0.25
        elseif #lights < 5 then lights[#lights + 1], weights[#lights + 1] = c, 1 end
    end
    if #lights == 0 then lights[1], weights[1] = Style.light(1, 1, 1), 1 end
    for i = 2, #lights == 1 and 3 or 0 do lights[i], weights[i] = lights[1], 1 - 0.18 * i end
    for i, c in ipairs(lights) do for k = 1, 3 do tints[i][k] = c[k] end end
    for i = #lights + 1, 5 do spots[i][3] = 0 end
end

-- What narrows a ray, as in the renderer: 1 if it comes out of a piece, 2 if it goes into one that takes it in, 4 if that is right beside, or a ring is
local function openings(r)
    local out = r.node.type ~= "MIRROR" and 1 or 0
    local into = r.target and r.target.type ~= "MIRROR" and r.seen >= r.length and Energy.takes(r.target, r.into) and 2 or 0
    return out + into + ((r.target and r.length <= 1 or r.hole and r.length <= 1) and 4 or 0)
end
FinaleView.openings = openings

local function begin(view)
    won, score, sparked, sent = view.won, view.won and view.won.score, 0, false
    if not won then return end
    local colors = {}
    for _, ring in ipairs(view.grid:getHoles()) do
        for _, t in ipairs(ring.order or { ring.target }) do colors[#colors + 1] = { t.r, t.g, t.b } end
    end
    setLights(score and score.colors or colors)
    -- The colors of the levels that are shown with it are looked up now, not while it plays
    for _, level in ipairs(won.last and Levels.LIST or won.chapter and { unpack(Levels.LIST, (won.chapter - 1) * Levels.PER_CHAPTER + 1, won.chapter * Levels.PER_CHAPTER) } or {}) do W.lightOf(level) end
    if not score or not (love.data and love.data.newByteData) then return end
    rays = rays or love.data.newByteData(MANY * NUMBERS * 4)
    for i = 1, math.min(MANY, #score.rays) do
        local r = score.rays[i]
        local c = Style.light(r.color[1], r.color[2], r.color[3])
        rays:setFloat((i - 1) * NUMBERS * 4, r.x, r.y, r.dx, r.dy, r.seen, r.start, Style.beamWidth(r.power) / 2, r.strength, c[1], c[2], c[3], openings(r))
    end
end


-- On every screen, for it may open the levels
function FinaleView.opened(view, dt)
    if not opening then return end
    opening.t = opening.t + dt
    if opening.t >= (calm(view) and 0.08 or OPEN) then opening = nil end
end

-- Whoever leaves the board in the middle of it finds it over: then the win has no score any more
local function follow(view)
    if view.won ~= won then begin(view) end
    score = won and won.score
end

function FinaleView.update(view, dt)
    prepare()
    follow(view)
    if not calm(view) then clock = clock + dt end
    local to = Layout.nextOf(view) and 1 or 0
    shown = (calm(view) or not won) and to or shown < to and math.min(1, shown + dt / HIDE) or math.max(to, shown - dt / HIDE)
    if view.pressed == "next" then
        press, speed = math.max(0.7, press + (1 - press) * (1 - math.exp(-40 * dt))), 0
    elseif press ~= 0 or speed ~= 0 then
        if calm(view) then press, speed = 0, 0
        else
            speed = speed + (-1100 * press - 24 * speed) * dt
            press = press + speed * dt
            if math.abs(press) < 0.003 and math.abs(speed) < 0.1 then press, speed = 0, 0 end
        end
    end
    if not won or not score or effects(view) <= 0 then return end
    while score.rings[sparked + 1] and since(view) >= score.rings[sparked + 1].t do
        sparked = sparked + 1
        local r = score.rings[sparked]
        if FinaleView.arrival == "sparks" and since(view) - r.t < 0.2 then
            Particles.ring(r.x - 0.5, r.y - 0.5, Style.light(r.color[1], r.color[2], r.color[3]), 14, SPARKS, effects(view))
        end
    end
end

-- All of it is used once before the first level is solved, see ready.lua
local FIRST = {
    { "run", function(shader)
        CLOCK[1], CLOCK[2], KEPT[1], KEPT[2], KEPT[3] = 0, 1, 0, 1, 0
        shader:send("clock", CLOCK); shader:send("kept", KEPT)
        brighter(); love.graphics.drawInstanced(square, 1)
    end },
    { "ripple", function() brighter(); love.graphics.draw(square) end },
    { "gather", function() love.graphics.draw(disc) end },
    { "stream", function() brighter(); love.graphics.draw(strip) end },
    { "well", function() love.graphics.draw(disc) end },
    { "opening", function() love.graphics.draw(square) end },
}
for _, one in ipairs(FIRST) do
    Ready.use(Ready.WIN, function()
        prepare()
        local shader = square and Shaders.get(one[1])
        if not shader then return end
        love.graphics.setColor(0, 0, 0, 0)
        love.graphics.setShader(shader)
        one[2](shader)
    end)
end
Ready.use(Ready.WIN, function() Style.textC("0123456789", 0, 0, NUMBER, "bold") end)
for _, layer in ipairs(Glass.LAYERS) do Ready.make(Ready.WIN, function() prepare(); return lens[layer] end) end

-- Is there anything of it to be seen?
local function runs(view) return won ~= nil and won == view.won and score ~= nil and effects(view) > 0 end

-- ── The board ────────────────────────────────────────────────────────────────

-- Over the beams and under the pieces: light goes through glass, not over it
function FinaleView.drawRun(view)
    if not runs(view) then return end
    local t, cam = since(view), view.cam
    local kept = 1 - smooth((t - score.leave) / GONE)
    if t < 0 or kept <= 0 then return end
    local cs, shader = cam.cs, square and Shaders.get("run")
    love.graphics.push("all")
    love.graphics.translate(cam.x - 0.5 * cs, cam.y - 0.5 * cs)
    love.graphics.scale(cs)
    if shader and rays then
        if not sent then
            shader:send("rays", rays, 0, math.min(MANY, #score.rays) * NUMBERS * 4)
            sent = true
        end
        local pixels = love.graphics.getDPIScale and love.graphics.getDPIScale() or 1
        CLOCK[1], CLOCK[2] = t, 1 / score.square
        KEPT[1], KEPT[2], KEPT[3] = kept, 0.8 / (cs * pixels), effects(view)
        shader:send("clock", CLOCK)
        shader:send("kept", KEPT)
        brighter()
        love.graphics.setShader(shader)
        love.graphics.setColor(1, 1, 1)
        love.graphics.drawInstanced(square, math.min(MANY, #score.rays))
    else                                  -- plainer, for a phone that can't
        love.graphics.setBlendMode("add")
        for _, r in ipairs(score.rays) do
            local far = math.min(r.seen, (t - r.start) / score.square)
            if far > 0 then
                local c = Style.light(r.color[1], r.color[2], r.color[3])
                Style.glowLine(r.x, r.y, r.x + r.dx * far, r.y + r.dy * far, 0.8, c, 0.45 * kept * effects(view))
                if far < r.seen then Style.glowDot(r.x + r.dx * far, r.y + r.dy * far, 0.9, c, 0.9 * effects(view)) end
            end
        end
    end
    love.graphics.pop()
end

-- A wave over the board's lines, from (x, y) in cells. colors: up to five, and the side each goes to
local function drawRipple(view, x, y, radius, wide, strength, colors, sides)
    local shader, cam, grid = square and Shaders.get("ripple"), view.cam, view.grid
    if not shader or strength <= 0.004 then return end
    local cs, pixels = cam.cs, love.graphics.getDPIScale and love.graphics.getDPIScale() or 1
    love.graphics.push("all")
    love.graphics.translate(cam.x - 0.5 * cs, cam.y - 0.5 * cs)
    love.graphics.scale(cs)
    local out = (grid.room or 0) + 0.5           -- some squares more on every side, if it has them
    BOARD[1], BOARD[2], BOARD[3], BOARD[4] = 1 - out, 1 - out, grid.gridW + out, grid.gridH + out
    ORIGIN[1], ORIGIN[2], ORIGIN[3], ORIGIN[4] = x, y, radius, wide
    POWER[1], POWER[2] = strength, 0.8 / (cs * pixels)
    shader:send("board", BOARD)
    shader:send("origin", ORIGIN)
    shader:send("power", POWER)
    shader:send("sides", unpack(sides))
    shader:send("tints", unpack(colors))
    brighter()
    love.graphics.setShader(shader)
    love.graphics.setColor(1, 1, 1)
    love.graphics.draw(square)
    love.graphics.pop()
end

-- Every ring that opens sends one out, and so does the way on when all light has come home: over all of the board
function FinaleView.drawRipples(view)
    if not runs(view) then return end
    local t = since(view)
    for _, r in ipairs(score.rings) do
        local age = t - r.t
        if age > 0 and age < 0.7 then
            local c = Style.light(r.color[1], r.color[2], r.color[3])
            for k = 1, 3 do ONE[1][k] = c[k] end
            SIDES[1][1], SIDES[1][2], SIDES[1][3] = 0, 0, 1
            for i = 2, 5 do SIDES[i][3] = 0 end
            drawRipple(view, r.x, r.y, 0.4 + 4.4 * (1 - math.exp(-3.4 * age)), 1.0, 0.85 * (1 - age / 0.7) ^ 2 * effects(view), ONE, SIDES)
        end
    end
    local age, n = t - score.length, view.layout.next
    if n and age > 0 and age < 1.1 then
        local cam = view.cam
        for i = 1, 5 do                       -- the lights go out over the upper half, next to each other
            local a = -math.pi / 2 + (i - (#lights + 1) / 2) * 1.9 / #lights
            SIDES[i][1], SIDES[i][2], SIDES[i][3] = math.cos(a), math.sin(a), i <= #lights and 1 or 0
        end
        drawRipple(view, (n.x + n.w / 2 - cam.x) / cam.cs + 0.5, (n.y + n.h / 2 - cam.y) / cam.cs + 0.5,
            1 + 15 * (1 - (1 - age / 1.1) ^ 2.0), 3.6, math.min(1, 1.5 * (1 - age / 1.1) ^ 1.2) * effects(view), tints, SIDES)
    end
end

-- How bright a piece is by itself, a moment after the front came by: at once, then slower and slower, and a
-- little of it stays until the rings let go
local function answering(age, t)
    if age < 0 then return 0 end
    return math.min(1, age / 0.025) * math.exp(-5.5 * age) + 0.20 * (1 - smooth((t - score.leave) / GONE))
end

local BLOOM = { light = 1.0, mirror = 0.85, orb = 1.1, mix = 1.7, prism = 1.0, boost = 1.25, block = 0.8, cross = 0.55 }

local TURN = { E = 0, N = -math.pi / 2, W = math.pi, S = math.pi / 2 }
local GLINT = { 0, 0, 0, 0 }
local ROUND = 0.26
local function gather(view, a, x, y, cs, c, age, t, still, k)
    -- The first rings wait with the reflections together. On the last the stream is already leaving
    -- as they meet: draw them into the middle where its tail starts, not out after it.
    local pull = still and 0 or smooth(math.min(age - ROUND + 0.04, t - score.leave - 0.09) / 0.09)
    local fade = still and smooth((t - score.leave) / 0.18) or pull * pull
    if fade >= 1 then return end
    local shader = disc and Shaders.get("gather")
    if not shader then return end          -- the pool alone
    local u = math.min(1, age / ROUND)
    GLINT[1], GLINT[2] = still and 0.80 or 0.16 + 0.84 * (u + 0.50 * u * (1 - u)), a.strength
    GLINT[3] = pull
    -- Each ring has just one way in. Give a stronger beam a longer wake, shorter with many ways home.
    GLINT[4] = 0.16 + 0.30 * a.strength + 0.11 / #score.rings
    shader:send("glint", GLINT)
    shader:send("rim", view.prefs and view.prefs.shapes and 0.46 or a.hole.order and 0.27 or 0.294)
    love.graphics.setShader(shader)
    love.graphics.setBlendMode("alpha")
    Style.color(c, k * (1 - fade))
    love.graphics.draw(disc, x, y, TURN[a.from], cs * 0.5, cs * 0.5)
    love.graphics.setShader()
    love.graphics.setBlendMode("add")
end

-- What the light passes answers in its own way. Over the pieces
function FinaleView.drawAnswers(view)
    if not won or won ~= view.won or not score then return end
    local t, cam, still = since(view), view.cam, calm(view)
    if t < 0 or t > score.leave + GONE + 0.3 then return end
    local cs, k = cam.cs, still and 0.6 or effects(view)
    if k <= 0 then return end
    love.graphics.setBlendMode("add")
    for _, a in ipairs(score.answers) do
        local age = t - a.t
        if age >= 0 then
            local x, y = centre(cam, a.x, a.y)
            local c = Style.light(a.color[1], a.color[2], a.color[3])
            local now = still and smooth(age / 0.16) * (1 - smooth((t - score.leave) / GONE)) * 0.7 or answering(age, t)
            now = now * k * (0.55 + 0.45 * a.strength)
            local open = 1 - math.exp(-9 * age)
            if a.kind == "ring" then
                -- Full to the brim, until all have theirs
                local new = FinaleView.arrival == "new"
                if new and still then open = 1 end
                local pool = 0.75 * now + 0.35 * k * (1 - smooth((t - score.leave) / 0.18))
                -- Only a broad halo over the pool already in the ring, so the reflection stays clear.
                Style.glowDot(x, y, cs * (1.05 + 0.35 * open), c, new and 0.32 * pool or 0.60 * pool)
                if new then gather(view, a, x, y, cs, c, age, t, still, k) end
            else
                if a.node then Pieces.flare(a.node.type, a.node.cell.config, x, y, cs, c, math.min(1, now)) end
                if not still and age < 0.8 then
                    local gone = math.exp(-5 * age)
                    Style.glowDot(x, y, cs * BLOOM[a.kind] * (0.45 + 0.55 * open), c, 0.60 * gone * k)
                    if a.kind == "mix" then             -- it opens
                        Style.color(c, 0.75 * gone * gone * k)
                        love.graphics.setLineWidth(cs * 0.11 * gone)
                        love.graphics.circle("line", x, y, cs * (0.30 + 0.75 * open), 48)
                    elseif a.kind == "prism" or a.kind == "boost" then       -- every color is thrown its own way, and new strength ahead
                        for _, r in ipairs(a.outs) do
                            local far = cs * (0.4 + 1.9 * open)
                            Style.glowLine(x, y, x + r.dx * far, y + r.dy * far, cs * 1.15, Style.light(r.color[1], r.color[2], r.color[3]), 0.85 * gone * k, "out")
                        end
                    end
                end
            end
        end
    end
    love.graphics.setBlendMode("alpha")
end

-- When a ring opens: its halo, for renderer.lua. Seconds since the win
function FinaleView.ringAt(hole)
    for _, r in ipairs(score and score.rings or {}) do if r.hole == hole then return r.t end end
    return 0
end

-- ── Home ─────────────────────────────────────────────────────────────────────

local R = 42                              -- the radius of the way on
FinaleView.RADIUS = R

-- The light goes on the way it came into the ring, and then falls; the last of its way is along the arrow
local function curveOf(view, ring, bx, by)
    local x, y = centre(view.cam, ring.x, ring.y)
    local dx, dy = Style.dir(ring.d)
    local ex, sw = bx - R * 0.80, view.layout.sw
    local reach = math.max(90, math.min(230, 0.55 * math.sqrt((bx - x) ^ 2 + (by - y) ^ 2)))
    local px, py = math.max(-10, math.min(sw + 10, x + dx * reach)), y + dy * reach
    CURVE1[1], CURVE1[2], CURVE1[3], CURVE1[4] = x, y, px, py
    CURVE2[1], CURVE2[2], CURVE2[3], CURVE2[4] = math.max(-60, ex - 190), by + 10, ex, by
end

local function along(t)
    local u = 1 - t
    local a, b, c, d = u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t
    return a * CURVE1[1] + b * CURVE1[3] + c * CURVE2[1] + d * CURVE2[3], a * CURVE1[2] + b * CURVE1[4] + c * CURVE2[2] + d * CURVE2[4]
end

local TAIL = 0.133                        -- seconds behind the front, still flowing in as the lens fills

local function drawStreams(view, bx, by)
    if not runs(view) then return end
    local t = since(view)
    if t <= score.leave or t >= score.arrive + TAIL then return end
    local elapsed, flight = t - score.leave, score.arrive - score.leave
    local front = math.min(1, elapsed / flight) ^ 1.7
    local tail = math.max(0, (elapsed - TAIL) / flight) ^ 1.7
    local shader = strip and Shaders.get("stream")
    love.graphics.push("all")
    if shader then
        brighter()
        love.graphics.setShader(shader)
    else love.graphics.setBlendMode("add") end
    for _, ring in ipairs(score.rings) do
        if tail < 1 and front > tail then          -- in its very first moment it has no length
            curveOf(view, ring, bx, by)
            local c = Style.light(ring.color[1], ring.color[2], ring.color[3])
            if shader then
                local x0, y0, long = nil, nil, 0
                for i = 0, 8 do
                    local x, y = along(tail + (front - tail) * i / 8)
                    if x0 then long = long + math.sqrt((x - x0) ^ 2 + (y - y0) ^ 2) end
                    x0, y0 = x, y
                end
                PART[1], PART[2], PART[3], PART[4] = tail, front, 44, long
                DROP[1], DROP[2], DROP[3] = 9 * math.min(1, long / 60), effects(view), 2 * t + ring.x
                shader:send("curve", CURVE1, CURVE2)
                shader:send("part", PART)
                shader:send("drop", DROP)
                Style.color(c)
                love.graphics.draw(strip)
            else
                for i = 0, 40 do
                    local s = i / 40
                    local x, y = along(tail + (front - tail) * s)
                    Style.glowDot(x, y, 4 + 14 * s, c, 0.5 * s * effects(view))
                end
            end
        end
    end
    love.graphics.pop()
end

-- How much of its light has come, 0 to 1, and how much it still flashes from that
local function filled(view)
    if not score or won.quiet then return 1, 0 end
    local age = since(view) - score.length
    if calm(view) then return smooth(age / 0.25), 0 end
    return Layout.ease(math.max(0, math.min(1, age / 0.22))), age > 0 and math.exp(-6 * age) * effects(view) or 0
end

-- The ten levels of a chapter around it, as on the levels screen: once a chapter is finished, or if this is the way there
local CROWN, SMALL = 63, 6
local function drawCrown(view, x, y, chapter, alpha)
    local age = won.chapter and score and since(view) - score.length or 10
    for i = 1, Levels.PER_CHAPTER do
        local n = (chapter - 1) * Levels.PER_CHAPTER + i
        local level, a = Levels.LIST[n], -math.pi / 2 + 2 * math.pi * (i - 1) / Levels.PER_CHAPTER
        local rx, ry = x + CROWN * math.cos(a), y + CROWN * math.sin(a)
        -- One after the other, round from the opening the light came in by
        local late = calm(view) and 0 or 0.06 + 0.035 * ((i - 9) % Levels.PER_CHAPTER)
        local lit = view.solved[level.id] and math.max(0, math.min(1, (age - late) / 0.06)) or 0
        if lit < 1 then
            if not view.solved[level.id] and not Levels.isOpen(n, view.solved) then W.closed(rx, ry, 2)
            else W.gate(rx, ry, SMALL, Style.mute, a + math.pi) end
        end
        if lit > 0 then
            local previous, c = Style.fade(lit * alpha), W.lightOf(level)
            W.ring(rx, ry, SMALL, c)
            Style.unfade(previous)
            local flash = calm(view) and 0 or math.exp(-5 * math.max(0, age - late)) * effects(view)
            if flash > 0.02 then Style.glowSpot(rx, ry, 26, c, 0.9 * flash) end
        end
    end
end

-- After the very last level: the rings of the other four chapters rise over the way on, arch after arch, each ring in the
-- light the player has brought to it, like a window of glass. It stands for a moment, and then the board is there again
local ALL_AT, ALL_STAYS, ALL_GOES, ALL_APART = 0.40, 1.35, 0.70, 0.12
local ARCHES, NEAREST, FURTHEST, SPAN = #Levels.CHAPTERS - 1, 91, 200, 0.44 * math.pi      -- the first is outermost, and as wide as the screen. The chapter just solved is there, see drawCrown
local function drawAll(view, x, y)
    if not won.last or not runs(view) then return end
    local wide, arch = math.min(FURTHEST, (math.min(x, view.layout.sw - x) - 6) / 1.10), 0
    for chapter = 1, #Levels.LIST / Levels.PER_CHAPTER do
        arch = arch + (chapter ~= won.chapter and 1 or 0)
        local radius = NEAREST * (wide / NEAREST) ^ ((ARCHES - arch) / (ARCHES - 1))
        local age = chapter == won.chapter and 0 or since(view) - score.length - ALL_AT - (ARCHES - arch) * ALL_APART
        local goes = math.max(0, age - ALL_STAYS) / ALL_GOES
        if age > 0 and goes < 1 then
            local come = 1 - math.exp(-9 * age)
            local r, flash = radius * (0.80 + 0.20 * come + 0.10 * goes * goes), math.exp(-4.5 * age)
            local previous = Style.fade(math.min(1, age / 0.10) * (1 - goes) ^ 2 * effects(view))
            for i = 1, Levels.PER_CHAPTER do
                local level = Levels.LIST[(chapter - 1) * Levels.PER_CHAPTER + i]
                if view.solved[level.id] then
                    local a = -math.pi / 2 + SPAN * (2 * (i - 1) / (Levels.PER_CHAPTER - 1) - 1)
                    local rx, ry, size, c = x + r * math.cos(a), y + r * math.sin(a), 0.088 * radius, W.lightOf(level)
                    Style.color(Style.bg, 0.55)
                    love.graphics.circle("fill", rx, ry, size, 40)
                    Style.glowSpot(rx, ry, size * (2.2 + flash), c, 0.60 + 0.40 * flash)
                    W.arc(rx, ry, size, c, 1.8 + 0.013 * radius)
                end
            end
            Style.unfade(previous)
        end
    end
end

-- The way on, as it is everywhere, an arrow into a ring with the number of the next level; only this ring is a
-- lens of glass that has the light of this one in it. It is there from the first frame, and its light when it comes. After an
-- endless puzzle there is always another one, and it has no number
function FinaleView.drawWay(view)
    local r = view.layout.next
    if not view.won or not r or shown <= 0 then return end
    follow(view)
    local x, y = r.x + r.w / 2, r.y + r.h / 2
    local endless = view.level.def and view.level.def.endless
    local on = endless or Levels.after(view.level.number, view.solved)
    local come = (calm(view) or won.quiet) and 1 or smooth(since(view) / 0.12)
    local alpha = shown * (0.3 + 0.7 * come)
    local fill, pulse = filled(view)
    local hold = math.max(-0.4, press)
    drawStreams(view, x, y)

    local previous = Style.fade(alpha)
    -- Its light on what is around it. That is what can be seen beside a finger
    for i, c in ipairs(lights) do
        -- All at one speed, only swaying a little, or they would catch up with each other and be one
        local a = clock * 0.55 + 2 * math.pi * i / #lights + 0.30 * math.sin(clock * 0.7 + i * 1.7)
        local far = 0.50 + 0.12 * math.sin(clock * 0.8 + i * 2.1)
        spots[i][1], spots[i][2], spots[i][3] = far * math.cos(a) * (1 - 0.45 * hold), far * math.sin(a) * (1 - 0.45 * hold), weights[i]
        local wide = R * (1.9 + 1.5 * pulse + 0.55 * hold)
        Style.glowSpot(x + 0.55 * R * math.cos(a), y + 0.55 * R * math.sin(a), wide, c, fill * (0.42 + 0.58 * pulse + 0.40 * math.max(0, hold)) * 2.4 / #lights)
    end
    if not on or won.chapter then drawCrown(view, x, y, Levels.chapterOf(view.level.number), 1) end
    drawAll(view, x, y)

    love.graphics.push()
    love.graphics.translate(x, y)
    love.graphics.scale(1 - 0.075 * hold)
    prepare()
    Glass.drawBody(lens, R, Style.crystal_off)
    local shader = disc and Shaders.get("well")
    if fill > 0 then
        if shader then
            STATE[1], STATE[2], STATE[3], STATE[4] = calm(view) and 1 or fill, math.max(0, hold), 0.8 / R, pulse
            shader:send("spots", unpack(spots))
            shader:send("tints", unpack(tints))
            shader:send("state", STATE)
            love.graphics.setShader(shader)
            Style.color(Style.white, calm(view) and fill or 1)
            love.graphics.draw(disc, 0, 0, 0, R, R)
            love.graphics.setShader()
        else
            for i, c in ipairs(lights) do Style.pool(spots[i][1] * R * 0.75, spots[i][2] * R * 0.75, R * 0.60, c, 0.9 * fill) end
        end
    end
    Glass.drawShine(lens, R, nil, 0.9)
    if on then
        W.gate(0, 0, R, Style.glyph)
        Style.color(Style.glyph)
        Style.arrow(-R * 0.62, 0, 1, 0, R * 0.52, R * 0.27)
        local n, size = endless and "" or tostring(Levels.number(on)), NUMBER
        Style.color(Style.bg, 0.55 * fill)
        for i = 0, 3 do Style.textC(n, (i % 2 * 4 - 2), i < 2 and -2 or 2, size, "bold") end
        Style.color(Style.glyph)
        Style.textC(n, 0, 0, size, "bold")
    else W.arc(0, 0, R, Style.glyph, 2) end
    love.graphics.pop()
    Style.unfade(previous)
end

-- ── And on ───────────────────────────────────────────────────────────────────

-- It has been pressed: the light in it is let go, and opens over the screen. What it opens is there already, and
-- can be touched under it
function FinaleView.open(view)
    local r = view.layout.next
    -- Outside of its ring is still the level that is left, in the dark of its chapter
    Style.setChapter(view.level and Levels.chapterOf(view.level.number))
    opening = { x = r.x + r.w / 2, y = r.y + r.h / 2, t = 0, dark = Style.bg }
    Style.setChapter(nil)
    press, speed = 0, 0
end

function FinaleView.drawOpening(view)
    if not opening then return end
    local L, bleed = view.layout, Style.BLEED
    local x, y, w, h = -bleed, -bleed, L.sw + 2 * bleed, L.sh + 2 * bleed
    if calm(view) then
        Style.color(opening.dark, 1 - opening.t / 0.08)
        return love.graphics.rectangle("fill", x, y, w, h)
    end
    local k = 1 - (1 - math.min(1, opening.t / OPEN)) ^ 3
    local far = math.sqrt(math.max(opening.x, L.sw - opening.x) ^ 2 + math.max(opening.y, L.sh - opening.y) ^ 2) + 90
    local radius, shader = R + (far - R) * k, square and Shaders.get("opening")
    if shader then
        FRONT[1], FRONT[2], FRONT[3], FRONT[4] = opening.x, opening.y, radius, 1 - k * k
        BOARD[1], BOARD[2], BOARD[3], BOARD[4] = x, y, w, h
        shader:send("screen", BOARD)
        shader:send("front", FRONT)
        shader:send("dark", opening.dark)
        for i = 1, 5 do spots[i][3] = i <= #lights and weights[i] or 0 end
        shader:send("spots", unpack(spots))
        shader:send("tints", unpack(tints))
        love.graphics.setShader(shader)
        love.graphics.setColor(1, 1, 1)
        love.graphics.draw(square)
        love.graphics.setShader()
    else
        Style.color(opening.dark)
        love.graphics.setLineWidth(far * 2)
        love.graphics.circle("line", opening.x, opening.y, radius + far, 64)
    end
end

return FinaleView

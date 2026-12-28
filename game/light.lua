-- The light in the room. Beams and lit glass shine on the board around them, about five squares far, and what stands there
-- throws soft shadows and catches light on the edge that faces it. Every spot has the color of one light, or is dark:
-- colors mix in an Orb and nowhere else, so the board never shows one that nobody has made.
--
-- 1. The rules know where light is (view.beams). From that comes a list of lights: every stretch of beam, a square long at
--    most, and every piece or ring that is full of light.
-- 2. A compute shader makes a small map of the board from it: which color a spot has, how much of it, and how near that
--    light is. All stretches of one color count as one, wherever they are cut: the sum of 1/r^4 along them, turned back into
--    a distance. The nearest color wins, and where two are as near there is none, so a color only changes in the dark. More
--    light of one color makes it nearer, not brighter: a full board doesn't turn into fog.
-- 3. The board and the edges of what has no light of its own are lit from the map. The shine right at a beam and around lit
--    glass is drawn elsewhere, as ever, and lies on top.
--
-- The map is made before anything is drawn (an iPhone would have to put the screen away for it), only when the light has
-- changed, and never more than one for a picture. If a phone can't do it, there is no light in the room, and nothing else is different.

local Style   = require "game.style"
local Pieces  = require "game.pieces"
local Goals   = require "game.goals"
local Grip    = require "game.grip"

local Light = { on = true, made = 0 }     -- made: how many maps so far

-- How strong it is: on a board that rests, while a machine changes by itself, and while a solved level plays, when only that
-- counts. A little quieter where much moves, or it would be restless in the corner of the eye. Seconds from one to the other
local REST, MACHINE, FINALE = 0.85, 0.60, 0.40
local SETTLE, STILL = 1.5, 1.2            -- and how long nothing must have changed until a board counts as at rest
-- Light changes at once with whatever the player does. What a machine does it follows a little later, or a board that beats
-- would flash: seconds until two thirds of it can be seen
local COME, GO, PAUSE = 0.16, 0.34, 1 / 45        -- and it needs no new map sooner than this
local MOST, THINGS, HUES = 2048, 2048, 16 -- lights and pieces, more than fit on any board; and colors times how bright they are
local BLOCK, CROWD = 4, 200               -- squares, across and down: with more lights than this, a spot only looks at the blocks near it
local MANY = 90                           -- with more lights than this, two squares of a beam are one
local WIDE, HIGH = 176, 192               -- the largest map, with two texels for a square at least
local BLOCKS = WIDE / 2 / BLOCK * HIGH / 2 / BLOCK
local FINE, COARSE, LARGE = 6, 4, 260     -- texels for each square, and on a board with more squares than this
local PAD, AROUND, SHORT = 1, 3, 2.1      -- squares around a board that are in the map; and around a small one without a ground,
                                          -- where light ends sooner, or it would show how large that is

-- ── Shaders ──────────────────────────────────────────────────────────────────

local MAP = [[
layout(local_size_x = 8, local_size_y = 8) in;
layout(rgba16f) uniform writeonly highp image2D map;
// Two for each light: from and to; how bright, which color, 1 for a round one that has only a middle, and how much of it is
// there while it comes or goes. For each piece its middle, kind (1 glass, 2 a mirror, 3 a Block, 4 steel), 1 for "/" or -1.
// Both are sorted by blocks of squares, or all in one on a board with few. For each block: its first light, how many, its first
// piece, how many
readonly buffer Lights { vec4 lights[]; };
readonly buffer Things { vec4 things[]; };
readonly buffer Blocks { vec4 blocks[]; };
uniform vec4 hues[HUES];
uniform ivec4 counts;                   // blocks across and down, colors, and texels for each square
uniform float wide;                     // a block, in squares

// How much of the light from s gets to p. Shadows are soft at the sides, and fill up again further behind
float past(vec2 p, vec2 s)
{
    vec2 ray = s - p;
    float len = max(length(ray), 0.001), left = 1.0;
    ray /= len;
    // Only what is near enough to the ray to be in its way
    ivec2 from = max(ivec2(floor((min(p, s) - 0.9) / wide)), ivec2(0)), to = min(ivec2(floor((max(p, s) + 0.9) / wide)), counts.xy - 1);
    for (int y = from.y; y <= to.y; y++) for (int x = from.x; x <= to.x; x++)
    {
        vec4 block = blocks[y * counts.x + x];
        for (int i = int(block.z), last = i + int(block.w); i < last; i++)
        {
            vec4 thing = things[i];
            vec2 c = thing.xy - p;
            float along = dot(c, ray), aside = abs(ray.x * c.y - ray.y * c.x), blocks, lost;
            if (aside > 0.75 || along < -0.5 || along > len + 0.5) continue;
            if (thing.z == 2.0)                             // a mirror: does the ray cross its line?
            {
                vec2 n = vec2(0.7071 * thing.w, 0.7071);
                float a = dot(-c, n), b = dot(ray * len - c, n);
                if (a * b >= 0.0) continue;
                along = len * a / (a - b);
                blocks = 1.0 - smoothstep(0.30, 0.55, length(ray * along - c));
                lost = 0.80;
            }
            else
            {
                float r = thing.z == 1.0 ? 0.32 : 0.39, soft = 0.10 + 0.10 * max(0.0, along - r);
                blocks = (1.0 - smoothstep(r - soft, r + soft, aside)) * smoothstep(0.0, 0.14, along) * smoothstep(0.0, 0.14, len - along);
                along -= r;
                lost = thing.z == 4.0 ? 0.95 : thing.z == 3.0 ? 0.55 : 0.35;
            }
            left *= 1.0 - lost * blocks * (1.0 - smoothstep(1.2, 3.2, along));
        }
    }
    return left;
}

float away(float e) { return min(9.0, pow(1.5708 / max(e, 0.0001), 1.0 / 3.0)); }

void computemain()
{
    vec2 p = (vec2(gl_GlobalInvocationID.xy) + 0.5) / float(counts.w);
    float near[HUES], shine[HUES], claim[HUES];
    for (int k = 0; k < counts.z; k++) { near[k] = 0.0; shine[k] = 0.0; claim[k] = 0.0; }
    ivec2 from = max(ivec2(floor((p - 5.6) / wide)), ivec2(0)), to = min(ivec2(floor((p + 5.6) / wide)), counts.xy - 1);
    for (int y = from.y; y <= to.y; y++) for (int x = from.x; x <= to.x; x++)
    {
        vec4 block = blocks[y * counts.x + x];
        for (int i = int(block.x), last = i + int(block.y); i < last; i++)
        {
            vec4 ends = lights[2 * i], how = lights[2 * i + 1];
            vec2 middle = 0.5 * (ends.xy + ends.zw), off = p - ends.xy;
            float far = distance(p, middle), e;
            if (far > 5.6) continue;
            // No light is a point or a thread: half a square of softness, so there are no corners where colors meet
            if (how.z > 0.5) { float s = sqrt(far * far + 0.20); e = 1.5708 / (s * s * s); }
            else
            {
                vec2 dir = ends.zw - ends.xy;
                float len = length(dir), t = dot(off, dir) / len, s2 = max(0.0, dot(off, off) - t * t) + 0.25, s = sqrt(s2), u = len - t;
                e = (u / (u * u + s2) + t / (t * t + s2)) / (2.0 * s2) + (atan(u, s) + atan(t, s)) / (2.0 * s2 * s);
            }
            int k = int(how.y);
            e *= sqrt(how.x);
            // Faint light lights the board less than its share, or a faint beam would drown in what it gives itself. Shadows are of the
            // middle of each stretch, so a whole beam throws soft ones, and nobody sees them far away
            float q = e * how.x * min(1.0, sqrt(how.x)) * (far < 3.8 ? past(p, middle) : 1.0);
            near[k] += e; shine[k] += q; claim[k] += q * how.w * how.w * how.w;
        }
    }
    float most = 0.0, other = 0.0;
    int one = 0;
    for (int k = 0; k < counts.z; k++)                  // the same color may be there twice, brighter and fainter: see send
    {
        float all = 0.0;
        for (int j = 0; j < counts.z; j++) if (distance(hues[k].rgb, hues[j].rgb) < 0.2) all += claim[j];
        if (all > most) { most = all; one = k; }
    }
    float bright = 0.0, d = 0.0, weights = 0.0;
    for (int k = 0; k < counts.z; k++)
    {
        if (distance(hues[k].rgb, hues[one].rgb) >= 0.2)
        {
            float all = 0.0;
            for (int j = 0; j < counts.z; j++) if (distance(hues[k].rgb, hues[j].rgb) < 0.2) all += claim[j];
            other = max(other, all);
        }
        else if (near[k] > 0.00001)
        {
            // What gives most here counts most, not what is nearest, or a light that goes out would leave a hole in the others
            float at = away(near[k]), v = shine[k] / near[k], w = 20.0 * v * exp(-at) + 0.0001;
            w *= w; w *= w;
            bright += w * v; d += w * at; weights += w;
        }
    }
    vec4 lit = vec4(0.0, 0.0, 0.0, 9.0);
    if (most > 0.00001)
    {
        float gap = away(other) - away(most);          // it rises slowly out of the dark, or that would be a line, a ray, a diamond
        lit = vec4(hues[one].rgb * (bright / weights) * gap * gap / (gap * gap + 1.0), d / weights);
    }
    imageStore(map, ivec2(gl_GlobalInvocationID.xy), lit);
}
]]

-- How bright the light of the room is at a distance, of 255
local ROOM = [[
uniform LOVE_HIGHP_OR_MEDIUMP vec4 place;       // where the map begins, in squares; texels for each; how much further away everything is
uniform LOVE_HIGHP_OR_MEDIUMP vec2 size;        // of the map
vec3 room(vec4 here)
{
    float d = here.a * place.w, a = max(0.0, 1.0 - d * d / 27.0);
    return here.rgb * (125.0 * exp(-d / 1.35) * a * a / 255.0);
}
vec2 spot(vec2 cell) { return (cell + place.xy) * place.z / size; }
]]

-- On the board: added to it. Its lines catch a little more
local BOARD = ROOM .. [[
varying LOVE_HIGHP_OR_MEDIUMP vec2 cell;
uniform LOVE_HIGHP_OR_MEDIUMP vec4 board;       // squares across and down; pixels for each, or 0 without a ground; light on a line
uniform LOVE_HIGHP_OR_MEDIUMP vec4 rect;        // its part that is drawn, in squares

#ifdef VERTEX
vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    cell = mix(rect.xy, rect.zw, vertex_position.xy);
    vertex_position.xy = cell;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform sampler2D map;
vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    vec3 light = room(textureLod(map, spot(cell), 0.0)) * color.a;
    float some = clamp(max(light.r, max(light.g, light.b)) * 255.0, 0.0, 1.0);
    if (board.z > 0.0)
    {
        vec2 off = abs(cell - 0.5 * board.xy) - 0.5 * board.xy + rect.x + 0.25, side = abs(fract(cell + 0.5) - 0.5) * board.z;
        some *= clamp(0.5 - (length(max(off, vec2(0.0))) + min(max(off.x, off.y), 0.0) - 0.25) * board.z, 0.0, 1.0);
        light *= 1.0 + board.w * (1.0 - smoothstep(0.5, 1.5, min(side.x, side.y)));
    }
    // Half a step of noise, or such dark slopes show bands
    float noise = fract(52.9829189 * fract(dot(screen_coords, vec2(0.06711056, 0.00583715))));
    return vec4((light + (noise - 0.5) / 255.0) * some, 1.0);
}
#endif
]]

-- On an edge, of a mesh in squares: where it faces the light. That is where it gets nearer from the inside to the outside. Texture
-- coordinates say where the edge faces, or if there are none, away from the middle
local EDGE = ROOM .. [[
varying LOVE_HIGHP_OR_MEDIUMP vec3 light;

#ifdef VERTEX
uniform sampler2D map;
uniform LOVE_HIGHP_OR_MEDIUMP vec3 piece;       // its middle, and how much of the light it catches. As a color that couldn't be more than 1
uniform vec2 cap;                               // the side on which steel lies over this edge, as on a Boost, or 0, 0

vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    vec2 way = VertexTexCoord.xy;
    if (dot(way, way) < 0.01) way = vertex_position.xy / max(0.001, length(vertex_position.xy));
    vec2 at = piece.xy + vertex_position.xy + 0.10 * way;
    vec4 here = textureLod(map, spot(at), 0.0);
    float facing = clamp((textureLod(map, spot(at - 0.2 * way), 0.0).a - textureLod(map, spot(at + 0.2 * way), 0.0).a) / 0.36, 0.0, 1.0);
    light = room(here) * facing * facing * smoothstep(0.0, 0.15, VertexColor.a) * piece.z * (1.0 - smoothstep(0.12, 0.17, dot(vertex_position.xy, cap)));
    light /= 1.0 + 1.2 * max(light.r, max(light.g, light.b));
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords) { return vec4(light, 1.0); }
#endif
]]

-- ── The list of lights ───────────────────────────────────────────────────────

local OPPOSITE = { N = "S", S = "N", E = "W", W = "E" }
local FACES = { "N", "E", "S", "W" }
local FAINT = 0.012                       -- as everywhere, less can't be seen

local parsed = {}
local function place(key)
    local p = parsed[key]
    if not p then
        local x, y, d = key:match("^(-?%d+),(-?%d+),?(%u?)$")
        x, y = tonumber(x), tonumber(y)
        p = { x = x, y = y, cell = x .. "," .. y }
        if d ~= "" then
            p.dx, p.dy = Style.dir(d)
            p.after, p.before = (x + p.dx) .. "," .. (y + p.dy) .. "," .. d, (x - p.dx) .. "," .. (y - p.dy) .. "," .. d
            p.on, p.against = (x + p.dx) .. "," .. (y + p.dy), p.cell .. "," .. OPPOSITE[d]
        else
            p.out, p.into = {}, {}        -- what leaves a piece here, and what comes to it, by side
            for _, f in ipairs(FACES) do
                local dx, dy = Style.dir(f)
                p.out[f], p.into[f] = key .. "," .. f, (x + dx) .. "," .. (y + dy) .. "," .. OPPOSITE[f]
            end
        end
        parsed[key] = p
    end
    return p
end
local function sum(b) return b and b.r + b.g + b.b or 0 end
local function steel(cell) return cell.type == "WALL" and cell.config.look == "steel" end

-- The light a piece is full of: what leaves it, or if nothing can, all that comes in. ALL is used again for the next one
local ALL = { r = 0, g = 0, b = 0 }
local function within(cell, p, beams)
    local best, most = nil, FAINT
    for _, f in ipairs(FACES) do
        local b = beams[p.out[f]]
        if sum(b) > most then best, most = b, sum(b) end
    end
    if best or cell.type ~= "WALL" and (cell.type ~= "ORB" or #cell.config.outputs > 0) then return best, most end
    ALL.r, ALL.g, ALL.b = 0, 0, 0
    for _, f in ipairs(FACES) do
        local b = beams[p.into[f]]
        if sum(b) > FAINT then ALL.r, ALL.g, ALL.b = ALL.r + b.r, ALL.g + b.g, ALL.b + b.b end
    end
    if sum(ALL) > FAINT then return ALL, sum(ALL) end
end

local function far(a, b) return math.abs(a[1] - b[1]) + math.abs(a[2] - b[2]) + math.abs(a[3] - b[3]) end

-- This light is there, and so bright. One that changes its color goes, and another one comes in its place
local function add(m, key, ax, ay, bx, by, color, bright, round)
    local s = m.lights[key]
    if s and far(s.color, color) > 0.25 then
        s.goal, s.whole = 0, nil
        m.lights[key .. "'"], s = s, nil
    end
    if not s then
        s = { now = 0 }
        m.lights[key] = s
    end
    if math.min(color[1], color[2], color[3]) > 0.6 then bright = bright * 0.8 end          -- white is bright enough
    s.ax, s.ay, s.bx, s.by, s.color, s.goal, s.round, s.pass = ax, ay, bx, by, color, bright, round and 1 or 0, m.pass
    return s
end

-- How far along its way from the middle of its square a beam runs into another one, if it does near there
local function meets(contacts, p)
    local best
    for i = 1, contacts and contacts.n or 0 do
        local e = contacts[i]
        local ex, ey = e.x - p.x + 0.5, e.y - p.y + 0.5
        if math.abs(ex * p.dy) + math.abs(ey * p.dx) < 0.1 and math.abs(e.dx * p.dx + e.dy * p.dy) > 0.5 then
            local t = ex * p.dx + ey * p.dy
            if not best or math.abs(t) < math.abs(best) then best = t end
        end
    end
    return best
end

-- Everything that gives light on a board now. m: { lights = {}, neutral = {}, pass = 0 }, what is known of it so far. Places are
-- in squares from the corner of square 1, 1. A light that is no longer there is left with goal 0
function Light.collect(m, view)
    local grid, beams, contacts = view.grid, view.beams, view.contacts
    local cells = grid.cells
    m.pass = m.pass + 1
    for key, beam in pairs(beams) do
        local I, p = sum(beam), place(key)
        if I > FAINT and not grid:getHole(p.x, p.y) then            -- a ring has light of its own, or none
            local here, on = cells[p.cell], cells[p.on]
            local t0, t1 = here and (here.type == "MIRROR" and 0 or 0.30) or -0.5, 0.5
            if on then t1 = on.type == "MIRROR" and 1 or 0.68 elseif grid:getHole(p.x + p.dx, p.y + p.dy) then t1 = 0.60 end
            local other, stop = here and 0 or sum(beams[p.against]), meets(contacts, p)
            if stop and (other > FAINT or stop > t0) then t1 = math.min(t1, stop) elseif other > I then t1 = t0 end
            if t1 - t0 > 0.02 then
                local x, y = p.x - 0.5, p.y - 0.5
                local s = add(m, key, x + p.dx * t0, y + p.dy * t0, x + p.dx * t1, y + p.dy * t1, Style.light(beam.r, beam.g, beam.b),
                    Style.beamAlpha(I) * (1 + 0.1 * math.max(0, math.min(2, I - 1))))              -- very strong light a little more
                s.whole = t0 == -0.5 and t1 == 0.5 and p
            end
        end
    end
    local n = 0
    for key, cell in pairs(cells) do
        local p, kind = place(key), cell.type
        local x, y, b, I = p.x - 0.5, p.y - 0.5, nil, nil
        if kind == "BOOSTER" then                                   -- what it holds, where it holds it
            b = cell.glass
            I = b and math.min(1, sum(b)) or 0
            if I > 0.02 then
                local dx, dy = Style.dir(cell.config.feedFace)
                add(m, key, x + 0.12 * dx, y + 0.12 * dy, x + 0.12 * dx, y + 0.12 * dy, Style.light(b.r, b.g, b.b), 0.85 * I, true)
            end
        elseif kind ~= "PRISM" and kind ~= "MIRROR" and not steel(cell) then     -- each color of a Prism is only where it leaves
            b, I = within(cell, p, beams)
            if b then
                local dx, dy = 0, 0
                if kind == "SOURCE" then dx, dy = Style.dir(cell.config.dir) end
                x, y = x - 0.13 * dx, y - 0.13 * dy
                add(m, key, x, y, x, y, Style.light(b.r, b.g, b.b), Style.beamAlpha(I), true)
            end
        end
        -- Glass with light in it shows a color: another one on its edge would be a lie. So only what has none catches any
        local lit = m.lights[key] and m.lights[key].pass == m.pass
        for _, f in ipairs(FACES) do lit = lit or sum(beams[p.into[f]]) > FAINT or sum(beams[p.out[f]]) > FAINT end
        if not lit then n = n + 1; m.neutral[n] = key end
    end
    for i = n + 1, #m.neutral do m.neutral[i] = nil end
    for _, hole in ipairs(grid:getHoles()) do                       -- one that is lit is full of light
        local beam = Goals.state(hole, beams) == "lit" and (hole.heart or 1) > 0.5 and Goals.beamAt(hole, beams)
        if beam then
            local x, y = hole.x - 0.5, hole.y - 0.5
            add(m, hole.x .. "," .. hole.y, x, y, x, y, Style.light(beam.r, beam.g, beam.b), Style.beamAlpha(sum(beam)), true)
        end
    end
    for _, s in pairs(m.lights) do if s.pass ~= m.pass then s.goal = 0 else s.full = s.goal end end
end

-- Lets every light follow, or if there is no dt, be as it should be. Returns whether any is still on its way
local function follow(m, dt)
    local moving = false
    local come, go = dt and 1 - math.exp(-dt / COME) or 1, dt and 1 - math.exp(-dt / GO) or 1
    for key, s in pairs(m.lights) do
        local left = s.goal - s.now
        if not dt or math.abs(left) < 0.004 then s.now = s.goal
        else s.now = s.now + left * (left > 0 and come or go); moving = true end
        if s.now <= 0 and s.goal <= 0 then m.lights[key] = nil end
    end
    return moving
end

-- ── The maps ─────────────────────────────────────────────────────────────────

-- One for the board, and one for each small one that is large enough to see it. Made once and used for whatever board comes
local maps = {}
local able = nil                          -- can this phone do it? nil: not tried yet
local square
local edges = {}                          -- of steel and mirrors, see outlines

local function newMap()
    local m = { lights = {}, neutral = {}, pass = 0, hues = {}, counts = { 0, 0, 0, 0 }, place = { 0, 0, 0, 1 }, size = { WIDE, HIGH },
        board = { 0, 0, 0, 0 }, rect = { 0, 0, 0, 0 }, strength = REST, list = {}, inBlock = {}, pieces = {}, piecesIn = {}, flown = {}, sent = 0, wide = BLOCK }
    for i = 1, HUES do m.hues[i] = { 0, 0, 0, 0 } end
    m.canvas = love.graphics.newCanvas(WIDE, HIGH, { format = "rgba16f", dpiscale = 1, computewrite = true })
    m.canvas:setFilter("linear", "linear")
    m.lightData, m.blockData, m.thingData = love.data.newByteData(MOST * 32), love.data.newByteData(BLOCKS * 16), love.data.newByteData(THINGS * 16)
    m.lightBuffer = love.graphics.newBuffer("floatvec4", MOST * 2, { shaderstorage = true })
    m.blockBuffer = love.graphics.newBuffer("floatvec4", BLOCKS, { shaderstorage = true })
    m.thingBuffer = love.graphics.newBuffer("floatvec4", THINGS, { shaderstorage = true })
    return m
end

-- Edges that aren't glass, in squares: a band along each list of points { x, y, and where it faces there }
local function band(lists, width)
    local v, map = {}, {}
    for _, pts in ipairs(lists) do
        for i, p in ipairs(pts) do
            for _, row in ipairs({ { -width, 0 }, { -width / 2, 1 }, { width / 2, 1 }, { width, 0 } }) do
                v[#v + 1] = { p[1] + p[3] * row[1], p[2] + p[4] * row[1], p[3], p[4], 1, 1, 1, row[2] }
            end
            for q = i > 1 and #v - 7 or 0, i > 1 and #v - 5 or -1 do
                for _, k in ipairs({ q, q + 1, q + 4, q + 1, q + 5, q + 4 }) do map[#map + 1] = k end
            end
        end
    end
    local mesh = love.graphics.newMesh(v, "triangles", "static")
    mesh:setVertexMap(map)
    return mesh
end
local function outlines()
    local box = {}
    for i = 0, 64 do
        local x, y = math.cos(i * math.pi / 32), math.sin(i * math.pi / 32)
        local r, nx, ny = 0.365 / (math.abs(x) ^ 9 + math.abs(y) ^ 9) ^ (1 / 9), x * math.abs(x) ^ 7, y * math.abs(y) ^ 7
        local len = math.sqrt(nx * nx + ny * ny)
        box[i + 1] = { r * x, r * y, nx / len, ny / len }
    end
    edges.steel = band({ box }, 0.022)
    for _, k in ipairs({ 1, -1 }) do      -- a mirror has two sides
        for side = -1, 1, 2 do
            local nx, ny, pts = k * side * 0.7071, side * 0.7071, {}
            for i = 0, 6 do
                local t = -0.34 + 0.68 * i / 6
                pts[i + 1] = { t + nx * 0.055, -t * k + ny * 0.055, nx, ny }
            end
            edges[k * 2 + side] = band({ pts }, 0.022)
        end
    end
end

-- Steel that stands side by side is one wall, and only its outside has an edge. joins: which of the eight squares around hold
-- some, with the bits of Pieces' plates: 1 N, 2 E, 4 S, 8 W, 16 NE, 32 SE, 64 SW, 128 NW. nil if it is steel all around
local AROUND_IT = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 }, { 1, -1 }, { 1, 1 }, { -1, 1 }, { -1, -1 } }
local walls = {}
local function wall(joins)
    if joins == 0 then return edges.steel end
    if walls[joins] == nil then
        local function has(bit) return math.floor(joins / bit) % 2 == 1 end
        local lists, OUT, BEND = {}, 0.365, 0.095
        for k = 0, 3 do                   -- each side with the corner after it, going round clockwise
            local function strip(...)
                local list = { ... }
                for _, p in ipairs(list) do
                    for _ = 1, k do p[1], p[2], p[3], p[4] = -p[2], p[1], -p[4], p[3] end
                end
                lists[#lists + 1] = list
            end
            local here, after, before = has(2 ^ k), has(2 ^ ((k + 1) % 4)), has(2 ^ ((k + 3) % 4))
            if not here then
                local pts = {}
                local from, to = before and -0.5 or BEND - OUT, after and 0.5 or OUT - BEND
                for i = 0, 4 do pts[i + 1] = { from + (to - from) * i / 4, -OUT, 0, -1 } end
                for i = 1, after and 0 or 8 do
                    local a = math.pi / 2 * (i / 8 - 1)
                    pts[#pts + 1] = { OUT - BEND + BEND * math.cos(a), BEND - OUT + BEND * math.sin(a), math.cos(a), math.sin(a) }
                end
                strip(unpack(pts))
            elseif after and not has(16 * 2 ^ k) then
                strip({ OUT, -0.5, 1, 0 }, { OUT, -OUT, 1, 0 })
                strip({ OUT, -OUT, 0, -1 }, { 0.5, -OUT, 0, -1 })
            end
        end
        walls[joins] = #lists > 0 and band(lists, 0.022)
    end
    return walls[joins] or nil
end

local mapper, onBoard, onEdge             -- the shaders
function Light.ready()
    if able ~= nil then return able end
    able = false
    local g = love.graphics
    if not (g.newComputeShader and g.newBuffer and g.dispatchThreadgroups and g.getSupported and g.getSupported().glsl4) then return false end
    local ok, problem = pcall(function()
        mapper, onBoard, onEdge = g.newComputeShader(MAP, { defines = { HUES = HUES } }), g.newShader(BOARD), g.newShader(EDGE)
        square = g.newMesh({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }, "strip", "static")
        outlines()
        for _, name in ipairs({ "board", "door", "now", "after" }) do maps[name] = newMap() end
    end)
    if not ok then print("[Chromatic Flow] no light: " .. tostring(problem)) end
    able = ok
    return able
end

-- Has the light of a board changed since its last map? The rules make new beams for a new board, and change them in place
-- while glass fills. Returns that, and whether it was the player
local function news(m, view)
    local n, k = view.contacts and view.contacts.n or 0, 1
    for _, b in pairs(view.beams) do
        n = n + b.r * k + b.g * (k + 0.37) + b.b * (k + 0.71)
        k = k % 97 + 1
    end
    for i, hole in ipairs(view.grid:getHoles()) do if hole.heart and hole.heart > 0.5 then n = n + 7 * i end end          -- light goes to its middle, or not
    local other = m.beams ~= view.beams
    if not other and math.abs(n - m.last) < 1e-4 then return false end
    m.beams, m.last = view.beams, n
    return true, other
end

-- Two squares of the same beam that can be one light
local function joined(a, b)
    return a and b and a.whole and b.whole and math.abs(a.now - b.now) < 0.1 and far(a.color, b.color) < 0.12
end

local function dispatch(m, across, down)
    mapper:send("Lights", m.lightBuffer)
    mapper:send("Blocks", m.blockBuffer)
    mapper:send("Things", m.thingBuffer)
    mapper:send("hues", unpack(m.hues))
    mapper:send("counts", m.counts)
    mapper:send("wide", m.wide)
    mapper:send("map", m.canvas)
    love.graphics.dispatchThreadgroups(mapper, across, down, 1)
end

-- Which block of squares something is in
local function blockOf(x, y, wide, across, down)
    return math.max(0, math.min(down - 1, math.floor(y / wide))) * across + math.max(0, math.min(across - 1, math.floor(x / wide))) + 1
end

-- The numbers for the shader
local KIND = { MIRROR = 2, WALL = 3 }
local function send(m, view)
    local grid, room = view.grid, view.grid.room or 0
    local pad = (m.small and AROUND or PAD) + room
    local w, h = grid.gridW + 2 * pad, grid.gridH + 2 * pad
    local fine = math.floor(math.min(w * h > LARGE and COARSE or FINE, WIDE / w, HIGH / h))
    if fine < 2 then return false end                                -- far larger than any board there is
    m.place[1], m.place[2], m.place[3], m.place[4] = pad, pad, fine, m.small and SHORT or 1
    local n, things, hues, all, list, inBlock, pieces, piecesIn = 0, 0, 0, 0, m.list, m.inBlock, m.pieces, m.piecesIn
    for _ in pairs(m.lights) do all = all + 1 end
    local wide = all > CROWD and BLOCK or math.max(w, h)
    local across, down = math.ceil(w / wide), math.ceil(h / wide)
    for i = 1, across * down do inBlock[i], piecesIn[i] = 0, 0 end
    for _, s in pairs(m.lights) do
        local bx, by, p = s.bx, s.by, all > MANY and s.whole
        if p then
            local first = (p.x * p.dx + p.y * p.dy) % 2 == 0
            local other = m.lights[first and p.after or p.before]
            if joined(s, other) then if first then bx, by = other.bx, other.by else bx = nil end end
        end
        if bx and s.now > 0.004 and n < MOST then
            -- Lights of one color that are about as bright share a place, see the shader. If there is none left, the color counts
            local level, best, near = s.now > 0.55 and 3 or s.now > 0.25 and 2 or s.now > 0.1 and 1 or 0, nil, 0.12
            for i = 1, hues do
                local hue = m.hues[i]
                local d = far(hue, s.color)
                if hue[4] == level and d < near then best, near = i, d end
            end
            if not best and hues == HUES then
                near = math.huge
                for i = 1, hues do
                    local d = far(m.hues[i], s.color) + 0.01 * math.abs(m.hues[i][4] - level)
                    if d < near then best, near = i, d end
                end
            elseif not best then
                hues = hues + 1
                best = hues
                local hue = m.hues[best]
                hue[1], hue[2], hue[3], hue[4] = s.color[1], s.color[2], s.color[3], level
            end
            n = n + 1
            s.toX, s.toY, s.hue, s.block = bx, by, best, blockOf((s.ax + bx) / 2 + pad, (s.ay + by) / 2 + pad, wide, across, down)
            list[n], inBlock[s.block] = s, inBlock[s.block] + 1
        end
    end
    for key in pairs(grid.cells) do
        if things < THINGS then
            local p = place(key)
            local block = blockOf(p.x - 0.5 + pad, p.y - 0.5 + pad, wide, across, down)
            things = things + 1
            pieces[things], piecesIn[block] = key, piecesIn[block] + 1
        end
    end
    local light, thing = 0, 0
    for i = 1, across * down do                                      -- from here on inBlock is where the next one goes
        m.blockData:setFloat((i - 1) * 16, light, inBlock[i], thing, piecesIn[i])
        light, inBlock[i] = light + inBlock[i], light
        thing, piecesIn[i] = thing + piecesIn[i], thing
    end
    for i = 1, n do
        local s = list[i]
        m.lightData:setFloat(inBlock[s.block] * 32, s.ax + pad, s.ay + pad, s.toX + pad, s.toY + pad, s.now, s.hue - 1, s.round, math.min(1, s.now / math.max(0.01, s.full)))
        inBlock[s.block], list[i] = inBlock[s.block] + 1, nil
    end
    for i = 1, things do
        local key = pieces[i]
        local cell, p = grid.cells[key], place(key)
        local block, slash = blockOf(p.x - 0.5 + pad, p.y - 0.5 + pad, wide, across, down), (cell.config.orient == "NW" or cell.config.orient == "SE") and 1 or -1
        m.thingData:setFloat(piecesIn[block] * 16, p.x - 0.5 + pad, p.y - 0.5 + pad, steel(cell) and 4 or KIND[cell.type] or 1, slash)
        piecesIn[block], pieces[i] = piecesIn[block] + 1, nil
    end
    m.counts[1], m.counts[2], m.counts[3], m.counts[4], m.wide, m.sent = across, down, hues, fine, wide, n
    if n > 0 then m.lightBuffer:setArrayData(m.lightData, 1, 1, n * 2) end
    m.blockBuffer:setArrayData(m.blockData, 1, 1, across * down)
    if things > 0 then m.thingBuffer:setArrayData(m.thingData, 1, 1, things) end
    dispatch(m, math.ceil(w * fine / 8), math.ceil(h * fine / 8))
    return true
end

-- How strong it is right now, see above
local function strengthen(m, view, dt)
    local to = m.still < STILL and MACHINE or REST
    if m.young then
        if m.still < STILL and m.still < m.age then m.strength = MACHINE end          -- it was running already as it came up
        m.young = m.age < 0.5
    end
    m.strength = m.strength < to and math.min(to, m.strength + dt / SETTLE * (REST - MACHINE)) or math.max(to, m.strength - dt / SETTLE * (REST - MACHINE))
    local score, k = view.won and view.won.score, 1
    if score and score.rings[1] and not (view.prefs and view.prefs.calm) then
        local t = view.time - view.won.t
        local down, up = math.min(1, math.max(0, t / 0.20)), math.min(1, math.max(0, (t - score.rings[#score.rings].t) / 0.45))
        k = 1 - (1 - FINALE) * down * (1 - up * up * (3 - 2 * up))
    end
    m.shown = m.strength * k
end

-- One board, before a picture. may: is there a new map to be had for it? Returns whether it took that
local function prepare(name, view, small, may)
    if not view or not view.beams then return false end
    local m = maps[name]
    if m.grid ~= view.grid then                                      -- another board: nothing of the last one stays
        for key in pairs(m.lights) do m.lights[key] = nil end
        m.grid, m.beams, m.last, m.made, m.time, m.waits, m.hand = view.grid, nil, 0, false, view.time or 0, false, false
        m.seen, m.age, m.still, m.young, m.strength = nil, 0, STILL, true, REST
        for key in pairs(m.flown) do m.flown[key] = nil end
    end
    m.view, m.small = view, small
    local now = view.time or 0
    local dt = math.max(0, math.min(0.1, now - m.time))
    local changed, hand = news(m, view)
    m.waits, m.hand = m.waits or changed, m.hand or hand
    local passed = math.max(0, now - (m.seen or now))
    m.age, m.still = m.age + passed, changed and not hand and 0 or m.still + passed
    strengthen(m, view, math.min(0.1, passed))
    m.seen = now
    if not may or not (m.waits or m.moving) or not m.hand and m.made and dt < PAUSE then return false end
    if m.waits then Light.collect(m, view) end
    -- The player's own doing shows at once, and with reduced motion everything does
    m.moving = follow(m, not m.hand and m.made and not (view.prefs and view.prefs.calm) and dt or nil)
    m.waits, m.hand, m.time = false, false, now
    m.made = send(m, view)
    Light.made = Light.made + 1
    return true
end

-- ── What it lights ───────────────────────────────────────────────────────────

local function mapOf(view)
    if not Light.on or not able then return end
    for _, m in pairs(maps) do if m.view == view and m.grid == view.grid and m.made then return m end end
end

-- Is there light on this board? Then what is around a beam is lit from here
function Light.shows(view) return mapOf(view) ~= nil end

-- On a board that is seen from far away edges go first
local function detail(view)
    local k = math.max(0, math.min(1, (view.cam.cs - 20) / 6))
    return k * k * (3 - 2 * k)
end

local function begin(m, cam, shader)
    love.graphics.push("all")
    love.graphics.translate(cam.x, cam.y)
    love.graphics.scale(cam.cs)
    love.graphics.setBlendMode("add", "premultiplied")
    love.graphics.setColorMask(true, true, true, false)
    love.graphics.setShader(shader)
    shader:send("place", m.place)
    shader:send("size", m.size)
    shader:send("map", m.canvas)
    return shader
end

-- On the board, under the beams
function Light.draw(view)
    local m = mapOf(view)
    if not m then return end
    local grid, room = view.grid, view.grid.room or 0
    local out = m.small and AROUND - 0.2 or room
    local pixels = view.cam.cs * (love.graphics.getDPIScale and love.graphics.getDPIScale() or 1)
    m.rect[1], m.rect[2], m.rect[3], m.rect[4] = -out, -out, grid.gridW + out, grid.gridH + out
    m.board[1], m.board[2], m.board[3], m.board[4] = grid.gridW, grid.gridH, m.small and 0 or pixels, 0.28 * detail(view)
    local shader = begin(m, view.cam, onBoard)
    shader:send("board", m.board)
    shader:send("rect", m.rect)
    love.graphics.setColor(1, 1, 1, m.shown * Style.faded())
    love.graphics.draw(square)
    love.graphics.pop()
end

-- How much of the light around it an edge catches
local GLASS, MIRROR, STEEL = 18, 18, 16
local PIECE, CAP, NONE = { 0, 0, 0 }, { 0, 0 }, { 0, 0 }
local function edge(shader, mesh, p, a)
    PIECE[1], PIECE[2], PIECE[3] = p.x - 0.5, p.y - 0.5, a
    shader:send("piece", PIECE)
    love.graphics.draw(mesh, PIECE[1], PIECE[2])
end

-- Is a piece on its way, turning, giving, or in the hand? Then its edges aren't where the map has them
local function moves(view, key, p)
    local from, a = view.drag and view.drag.from, not (view.prefs and view.prefs.calm) and view.anims and view.anims[key]
    return from and from.x == p.x and from.y == p.y or view.turn and view.turn.x == p.x and view.turn.y == p.y
        or a and (math.abs(a.dx or 0) >= 0.02 or math.abs(a.dy or 0) >= 0.02 or math.abs(a.angle or 0) >= 0.03 or math.abs((a.scale or 1) - 1) >= 0.03)
end
-- Once it lies still its edges catch the light again, softly
local CATCH = 0.10
local function caught(m, view, key, p)
    local now, last = view.time or 0, nil
    if moves(view, key, p) then m.flown[key] = now; return 0 end
    last = m.flown[key]
    local k = last and (now - last) / CATCH or 1
    if k < 0 or k >= 1 then m.flown[key] = nil; return 1 end
    return k * k * (3 - 2 * k)
end

local function joinsOf(view, p)
    if not p.around then
        p.around = {}
        for i, d in ipairs(AROUND_IT) do p.around[i] = (p.x + d[1]) .. "," .. (p.y + d[2]) end
    end
    local joins = 0
    for i, key in ipairs(p.around) do
        local cell = view.grid.cells[key]
        if cell and steel(cell) and not moves(view, key, place(key)) then joins = joins + 2 ^ (i - 1) end
    end
    return joins
end

-- On the edges of all pieces without light of their own, over them. What steps back around a selected piece does so with its
-- edges, and what is moving or in the hand has none
function Light.edges(view)
    local m, seen, cam = mapOf(view), detail(view), view.cam
    if not m or seen <= 0 or #m.neutral == 0 then return end
    local shader, r, capped = begin(m, cam, onEdge), cam.play, false
    shader:send("cap", NONE)
    for _, key in ipairs(m.neutral) do
        local cell, p = view.grid.cells[key], place(key)
        local x, y = cam.x + (p.x - 0.5) * cam.cs, cam.y + (p.y - 0.5) * cam.cs
        local there = cell and not (r and (x < r.x - cam.cs or x > r.x + r.w + cam.cs or y < r.y - cam.cs or y > r.y + r.h + cam.cs))
        local a = there and caught(m, view, key, p) or 0
        a = a > 0 and a * m.shown * seen * Grip.dim(view, p.x, p.y) * Style.faded() or 0
        local boost = a > 0 and cell.type == "BOOSTER"                                    -- its steel lies over the glass
        if boost then CAP[1], CAP[2] = Style.dir(cell.config.feedFace); shader:send("cap", CAP)
        elseif capped then shader:send("cap", NONE) end
        capped = boost
        if a <= 0 then                                                                    -- nothing
        elseif cell.type == "MIRROR" then
            local k = (cell.config.orient == "NW" or cell.config.orient == "SE") and 2 or -2
            edge(shader, edges[k - 1], p, MIRROR * a)
            edge(shader, edges[k + 1], p, MIRROR * a)
        elseif steel(cell) then
            local outside = wall(joinsOf(view, p))
            if outside then edge(shader, outside, p, STEEL * a) end
        elseif cell.type ~= "SOURCE" then                                                 -- a Light has its own
            local glass = Pieces.shape(cell.type, cell.config)
            if glass and glass.rim then edge(shader, glass.rim, p, GLASS * a) end
        end
    end
    love.graphics.pop()
end

-- ── Before a picture ─────────────────────────────────────────────────────────

-- A graphics card gets a shader ready when it is used for the first time. So each is, once, with nothing to be seen, in the
-- first picture of all, when the app is still coming up
local warm = false
local NOWHERE = { x = 0, y = 0, cs = 0 }
local function use()
    local m = maps.board
    m.counts[4] = 1
    dispatch(m, 1, 1)
    local shader = begin(m, NOWHERE, onBoard)
    shader:send("board", m.board); shader:send("rect", m.rect)
    love.graphics.draw(square)
    love.graphics.pop()
    shader = begin(m, NOWHERE, onEdge)
    shader:send("piece", PIECE); shader:send("cap", NONE)
    love.graphics.draw(edges.steel)
    local glass = Pieces.shape("WALL")
    if glass and glass.rim then love.graphics.draw(glass.rim) end
    love.graphics.pop()
end

-- Before anything is drawn. The board, the running puzzle of the title, and both that are asked about before a reset. Those in
-- a list or a hint are too small to see it
function Light.prepare(view)
    if not Light.on or not Light.ready() then return end
    if not warm then warm = true; use() end
    local took = false
    if not view.screen then took = prepare("board", view, false, true)
    elseif view.screen == "title" then took = prepare("door", view.door, true, true) end
    if view.modal then
        took = prepare("now", view.modal.now, not view.modal.now.clip, not took) or took
        prepare("after", view.modal.after, not view.modal.after.clip, not took)
    end
end

-- ── For whoever measures (tools/light, measure.lua) ──────────────────────────

-- How fine the map of the board is, how many lights and colors are in it, and how strong it is now
function Light.state() local m = maps.board; return m and m.made and { m.counts[4], m.sent, m.counts[3], m.shown } or nil end
-- A new map for the next picture, though nothing has changed
function Light.again() for _, m in pairs(maps) do m.waits = true end end
-- As strong as it is after a while
function Light.settle() for _, m in pairs(maps) do m.strength = (m.still or 0) < STILL and MACHINE or REST; m.young = false end end

return Light

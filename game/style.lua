-- Colours, fonts and small drawing helpers shared by the Chromatic Flow visuals.
--
-- The one rule everything follows: saturated colour always means light. Pieces,
-- buttons and text are neutral, so any red, green or blue on screen is something
-- the player can use. Amber is reserved for "about to break", and pink-red UI for
-- deleting.
--
-- Effects made by light are in the colour of that light: its glow, sparks, rings and
-- hottest spots. They may be a little paler (Style.hot), laid over what is there rather
-- than added to it, or they would bleach towards white after all. White is only for white
-- light, the room's reflections on unlit glass, and the interface.
--
-- Light is never broken off: wherever a colour shows, it can be followed back to where it
-- came in. Light that has come to rest in glass is the exception: it is everywhere in it, and gets paler everywhere at once.
--
-- Colour is never the only cue. Each colour of light also has a shape: red is a
-- triangle, green a square and blue a circle.

local Shaders = require "game.shaders"

local Style = {}

Style.bg        = { 6 / 255, 7 / 255, 13 / 255 }
Style.board     = { 0.051, 0.059, 0.090 }
Style.grid      = { 0.62,  0.70,  0.95,  0.075 }
Style.slab      = { 0.082, 0.095, 0.142 }     -- under pieces that belong to a level
Style.tile_hi   = { 0.205, 0.232, 0.310 }
Style.tile_edge = { 0.390, 0.435, 0.550 }
Style.glyph     = { 0.94,  0.96,  1.00 }
Style.silver    = { 0.67,  0.73,  0.83 }
Style.glass     = { 0.105, 0.124, 0.180 }
Style.crystal   = { 0.77,  0.88,  1.00 }     -- the glass pieces are made of, before shading
Style.crystal_off = { 0.54,  0.63,  0.76 }
Style.crystal_lit = { 0.38,  0.43,  0.55 }    -- darker, so a rainbow inside stays rich
Style.asleep    = { 0.570, 0.625, 0.740 }    -- a piece on the board with no light in it
Style.mute      = { 0.55,  0.60,  0.72 }
Style.backing   = { 0.460, 0.510, 0.630 }
Style.steel_off = { 0.70,  0.71,  0.74 }      -- shades a booster's cap on the board
Style.groove    = { 0.400, 0.440, 0.530 }
Style.groove_off = { 0.225, 0.250, 0.315 }
Style.warn      = { 1.00,  0.66,  0.20 }
Style.danger    = { 1.00,  0.44,  0.49 }
Style.white     = { 1, 1, 1 }
Style.black     = { 0, 0, 0 }

-- Every chapter has its own dark: the background, the board, the slabs, and its lines as they look
-- on the board. None is lighter than the usual one, so nothing gets harder to see.
local function rgb(n) return { math.floor(n / 65536) / 255, math.floor(n / 256) % 256 / 255, n % 256 / 255 } end
local DARK = { [0] = { Style.bg, Style.board, Style.slab, Style.grid } }
for i, c in ipairs({
    { 0x03070f, 0x080f1c, 0x0e182b, 0x131b2d },        -- ink
    { 0x030609, 0x081010, 0x0e1a19, 0x121d21 },        -- sea glass
    { 0x07040f, 0x110b1d, 0x1d132c, 0x1c182d },        -- plum
    { 0x0b0403, 0x160c08, 0x24140e, 0x211919 },        -- copper
    { 0x040506, 0x0e0e0e, 0x181818, 0x191b1f },        -- graphite
}) do
    local d, thin = { rgb(c[1]), rgb(c[2]), rgb(c[3]), rgb(c[4]) }, 20 / 255
    for k = 1, 3 do d[4][k] = d[2][k] + (d[4][k] - d[2][k]) / thin end
    d[4][4] = thin
    DARK[i] = d
end
-- chapter: nil for the menus and the sandbox
function Style.setChapter(chapter)
    local d = DARK[chapter or 0] or DARK[0]
    Style.bg, Style.board, Style.slab, Style.grid = d[1], d[2], d[3], d[4]
end

-- The whole screen in the dark of now, at the start of a frame. Clearing costs nothing, where painting
-- it would cost as much as everything on a quiet board
function Style.clear() love.graphics.clear(Style.bg[1], Style.bg[2], Style.bg[3]) end

-- How far backgrounds extend past the layout, to cover the notch and home-bar strips
Style.BLEED = 120

local alphaMul = 1

-- Fades everything drawn until Style.unfade(previous). No closure, because
-- this runs for every piece on every frame.
function Style.fade(a)
    local previous = alphaMul
    alphaMul = previous * a
    return previous
end

function Style.unfade(previous) alphaMul = previous end

-- And how much that is now
function Style.faded() return alphaMul end

-- Fades everything drawn inside fn
function Style.withAlpha(a, fn)
    local previous = Style.fade(a)
    fn()
    Style.unfade(previous)
end

function Style.color(c, a)
    love.graphics.setColor(c[1], c[2], c[3], (a or c[4] or 1) * alphaMul)
end

function Style.rgb(r, g, b, a) love.graphics.setColor(r, g, b, (a or 1) * alphaMul) end

-- c, moved towards white by k
function Style.tint(c, k, a)
    love.graphics.setColor(c[1] + (1 - c[1]) * k, c[2] + (1 - c[2]) * k, c[3] + (1 - c[3]) * k, (a or 1) * alphaMul)
end

-- The hottest part of an effect: the light's own colour, a little paler
local hots = setmetatable({}, { __mode = "k" })
function Style.hot(c)
    local h = hots[c]
    if not h then
        h = { c[1] + (1 - c[1]) * 0.30, c[2] + (1 - c[2]) * 0.30, c[3] + (1 - c[3]) * 0.30 }
        hots[c] = h
    end
    return h
end

-- How wide and how solid a beam is drawn, on the board and inside pieces alike
-- Every brightness has its own width: the faintest beam is LEAST cells wide, so it stays easy to see, and
-- what is added to that is in proportion to the light. So three times the light looks like it, behind a Boost or an Orb.
local LEAST, GROWTH = 0.065, 0.095
function Style.beamWidth(intensity) return LEAST + GROWTH * intensity end
-- How much narrower to each side a beam is, half as wide as w at full width, off cells from the middle of a piece it goes into, or
-- with out comes out of: as in the shader
Style.FUNNEL, Style.SHORT = 0.50, 0.24
function Style.throat(w, off, out, long)
    local k = math.max(0, math.min(1, (off - 0.38) / (long or Style.FUNNEL)))
    return (out and 0.85 or 0.80) * math.max(0, w - (out and 0.115 or 0.150)) * (1 - k * k * (3 - 2 * k))
end
function Style.beamAlpha(intensity) return math.min(1, 1.12 * intensity ^ 0.55) end

-- Displayed colour of a beam: hue from the channel ratio, lifted a little so
-- pure blue stays readable on the dark board.
-- Cached per hue step, since this runs for every beam cell on every frame.
local lights = {}
function Style.light(r, g, b)
    local m = math.max(r, g, b)
    if m <= 0 then return Style.mute end
    local qr, qg, qb = math.floor(r / m * 31 + 0.5), math.floor(g / m * 31 + 0.5), math.floor(b / m * 31 + 0.5)
    local key = qr * 1024 + qg * 32 + qb
    local c = lights[key]
    if not c then
        r, g, b = qr / 31, qg / 31, qb / 31
        c = {
            0.14 + 0.86 * r,
            math.min(1, 0.14 + 0.78 * g + 0.28 * b * (1 - g) + 0.08 * r * g * b),
            0.18 + 0.82 * b,
        }
        lights[key] = c
    end
    return c
end

-- The colour stamps on pieces and targets are a little brighter than the beams,
-- blue most of all, so they hold up at small sizes.
Style.R = { 1.00, 0.25, 0.28 }
Style.G = { 0.20, 0.96, 0.38 }
Style.B = { 0.24, 0.54, 1.00 }
-- A Light of any other color looks like its beam
for ch, c in pairs(require("game.objects").LIGHTS) do Style[ch] = Style[ch] or Style.light(c[1], c[2], c[3]) end

-- The faces: "text" and "bold" for whatever has to be read at a glance, "book" for names. drop: how far down a face sits, as a share of its size, to look centred.
local FACES = {
    text   = { file = "assets/SpaceGrotesk-Medium.ttf", drop = 0.002 },
    bold   = { file = "assets/SpaceGrotesk-Bold.ttf", drop = 0.002 },
    book   = { file = "assets/Newsreader-Regular.ttf", drop = 0.09 },
    icons  = { file = "assets/MaterialIcons-Regular.ttf", drop = 0 },
}
for _, face in pairs(FACES) do face.sizes = {} end

-- Every file is read once, every size made once. LÖVE's own font stands in for one that is missing
local function load(face, size)
    if face.data == nil then
        local ok, data = pcall(function() return love.filesystem.newFileData(face.file) end)
        face.data = ok and data or false
    end
    local ok, f = pcall(love.graphics.newFont, face.data or face.file, size)
    if not ok and face ~= FACES.icons then ok, f = pcall(love.graphics.newFont, size) end
    return ok and f or false
end

function Style.font(size, name)
    local face = FACES[name or "text"]
    size = math.floor(size + 0.5)
    if face.sizes[size] == nil then face.sizes[size] = load(face, size) end
    if face.sizes[size] then love.graphics.setFont(face.sizes[size]) end
    return face.sizes[size], size * face.drop
end

Style.ICON = {
    settings = "\238\162\184",
    lock    = "\238\162\151",
    info    = "\238\162\143",
}

-- base: font size to draw from, scaled to size. Pass it for icons whose size
-- changes continuously, so zooming does not load a font for every step.
function Style.icon(name, cx, cy, size, base)
    local k = base and size / base or 1
    size = base or size
    local icons = FACES.icons.sizes
    if icons[size] == nil then icons[size] = load(FACES.icons, size) end
    local f = icons[size]
    if not f then return end
    love.graphics.setFont(f)
    local s = Style.ICON[name]
    love.graphics.print(s, cx - f:getWidth(s) * k / 2, cy - f:getHeight() * k / 2, 0, k, k)
end

-- Text vertically centred on cy. at: which part of it is at x, 0 its left end, 0.5 its middle, 1 its right end
local function text(str, x, cy, size, face, at)
    local f, drop = Style.font(size, face)
    if not f then return end
    local k = love.graphics.getDPIScale and love.graphics.getDPIScale() or 1          -- to a pixel of the screen: a point is three of them, and that can be seen
    love.graphics.print(str, math.floor((x - f:getWidth(str) * at) * k + 0.5) / k, math.floor((cy - f:getHeight() / 2 + drop) * k + 0.5) / k)
end
function Style.textC(str, cx, cy, size, face) text(str, cx, cy, size, face, 0.5) end
function Style.textL(str, x, cy, size, face) text(str, x, cy, size, face, 0) end

-- Soft falloff textures. A stretched gradient is far cheaper than stacking
-- translucent rectangles, and doesn't show bands.
-- They are all in one picture, or LÖVE would start a new draw call whenever they take turns.
local glows, bandEven, bandFade, spot, pool, pour, broad
local EVEN, FADE = 8, 64                    -- the band: an even part, then one that fades away
local function buildGlow()
    if glows ~= nil then return end
    glows = false
    if not (love.image and love.image.newImageData and love.graphics.newImage and love.graphics.newQuad) then return end
    local n, gap = 64, 2                    -- nothing in the gaps
    local at1, at2 = EVEN + FADE + gap, EVEN + FADE + n + gap * 2
    local at3 = at2 + n + gap
    local at4 = at3 + n + gap
    local wide = at4 + n
    local function away(x, y)               -- from the middle of a round one, 1 at its edge
        local dx, dy = (x + 0.5) / n * 2 - 1, (y + 0.5) / n * 2 - 1
        return math.sqrt(dx * dx + dy * dy)
    end
    local d = love.image.newImageData(wide, n)
    d:mapPixel(function(x, y)
        if x < EVEN + FADE then             -- the band
            local t = math.abs((y + 0.5) / n * 2 - 1)
            local k = math.min(1, math.max(0, 1 - (x - EVEN + 0.5) / FADE))
            return 1, 1, 1, (1 - t) ^ 2.6 * k * k * (3 - 2 * k)
        elseif x >= at1 and x < at1 + n then
            return 1, 1, 1, math.max(0, 1 - away(x - at1, y)) ^ 2.2
        elseif x >= at4 or x >= at3 and x < at3 + n then  -- a beam opening into a pool, without shaders
            local t, across = (x - (x >= at4 and at4 or at3) + 0.5) / n, math.abs((y + 0.5) / n * 2 - 1)
            local k = t * t * (3 - 2 * t)
            local start = x >= at4 and 0.68 or 0.25
            local edge = math.max(0, math.min(1, (start + (1 - start) * k - across) / (0.03 + 0.94 * k)))
            return 1, 1, 1, edge * edge * (3 - 2 * edge) * (1 - k * k)
        elseif x >= at2 and x < at2 + n then  -- solid in the middle and soft outside, a little darker towards the edge
            local r = away(x - at2, y)
            local k = math.max(0, math.min(1, (1 - r) / 0.72))
            local v = 1 - 0.20 * math.min(1, r / 0.6)
            return v, v, v, k * k * (3 - 2 * k)
        end
        return 1, 1, 1, 0
    end)
    glows = love.graphics.newImage(d)
    bandEven = love.graphics.newQuad(EVEN / 2, 0, 1, n, wide, n)
    bandFade = love.graphics.newQuad(EVEN, 0, FADE, n, wide, n)
    spot, pool = love.graphics.newQuad(at1, 0, n, n, wide, n), love.graphics.newQuad(at2, 0, n, n, wide, n)
    pour = love.graphics.newQuad(at3, 0, n, n, wide, n)
    broad = love.graphics.newQuad(at4, 0, n, n, wide, n)
end

-- Glow along a horizontal or vertical segment. The caller sets the additive
-- blend mode once around a run of these: switching it per call would split
-- every beam cell into its own draw call.
-- fade: "in" or "out" for a stretch that starts or ends with nothing.
function Style.glowLine(x1, y1, x2, y2, width, c, a, fade)
    buildGlow()
    if not glows then return end
    Style.color(c, a)
    if fade == "in" then x1, y1, x2, y2 = x2, y2, x1, y1 end
    local len = math.abs(x2 - x1) + math.abs(y2 - y1)
    love.graphics.draw(glows, fade and bandFade or bandEven, x1, y1, math.atan2(y2 - y1, x2 - x1),
        fade and len / FADE or len, width / 64, 0, 32)
end

-- A beam is one solid colour. Where it has no motes it swells gently: see the beam shader.
-- How much of that there is to see in the thickness: MORE for a thin beam, and LESS from about brightness 3 on. Always less
-- than what twice the light adds to the width, or it would hide how strong a beam is.
local MORE, LESS = 0.72, 0.38

-- How fast light is seen to run along a beam, everywhere: cells a second
Style.FLOW = 2.6

-- The swells are the same again after this many cells. The solver counts how many cells the light in a
-- beam has come (along), whichever way it turned, so they run on evenly around corners and through
-- pieces. flow is how far everything has moved; the result is that for the cell the beam is in.
-- from: -1 in the cell after it, for light coming in
local SPACING, AGAIN = 48, 384        -- and at the same time as well after this much flow
local STEP = 20              -- longest stretch of beam drawn at one width, in points
local clock = 0              -- the flow of what is being drawn, for what goes on slower
function Style.flowAt(flow, beam, from)
    clock = flow
    return flow - (beam.along or 0) + (from or 0)
end

-- How much of the swells there is, 0 to 1: see Energy.swells
local amount, told = 1, setmetatable({}, { __mode = "k" })
function Style.swells(k) amount = k; return k end

-- How much wider a beam is somewhere, 1 being twice as wide. s: how far along its way, less the flow. The same as in the beam shader
function Style.swellAt(s, flow)
    s, flow = s % SPACING, flow % AGAIN
    local slow = math.sin(math.pi / 24 * (5 * s + 2.5 * flow))
    local front, q = 0.24 + 0.10 * slow, (13 / 48 * s + 0.16 * slow) % 1
    local up, down = math.min(1, q / (1 - front)), math.max(0, (q - 1 + front) / front)
    return (0.52 * up * up * (1 - down * down * (3 - 2 * down)) - 0.129) * amount
end

-- For the plain way to draw a beam: its outline is a repeating texture, and sliding that along moves
-- every swell with one draw per stretch of beam
local swell, swellQuad
local SWELL_W, SWELL_H, SWELL_FILL = 1024, 64, 0.9
local ROWS, HIGHEST = 6, 0.75               -- sizes of swell, from full to slight, under each other; and then none
local function rowSwell(row) return row == ROWS and 0 or MORE + (LESS - MORE) * row / (ROWS - 1) end
local function buildSwell()
    if swell ~= nil then return end
    swell = false
    if not (love.image and love.image.newImageData and love.graphics.newImage and love.graphics.newQuad) then return end
    local d, wider, now = love.image.newImageData(SWELL_W, SWELL_H * (ROWS + 1)), {}, amount
    amount = 1
    for x = 0, SWELL_W - 1 do wider[x] = Style.swellAt((x + 0.5) * SPACING / SWELL_W, 0) end
    amount = now
    d:mapPixel(function(x, y)
        local size = rowSwell(math.floor(y / SWELL_H))
        local v = (y % SWELL_H + 0.5) / SWELL_H * 2 - 1
        local half = SWELL_FILL * (1 + size * wider[x]) / (1 + size * HIGHEST)
        return 1, 1, 1, math.max(0, math.min(1, (half - math.abs(v)) * SWELL_H / 2 / 1.5 + 0.5))
    end)
    swell = love.graphics.newImage(d, { mipmaps = true })
    swell:setWrap("repeat", "clamp")
    swellQuad = love.graphics.newQuad(0, 0, SWELL_W, SWELL_H, SWELL_W, SWELL_H * (ROWS + 1))
end

-- The plain way to draw a beam, for a phone that can't compile the shader.
-- Draws it from t0 to t1 along (dx, dy), measured in cells from the cell centre
-- at (cx, cy). flow is how many cells the swells have moved, from Style.flowAt; nil
-- draws an even beam. width is how wide it is at `from`, 0 unless given: light fades as
-- it travels, so the beam narrows, in steps too small to see.
local FADING = 0.15                      -- the solver's, per cell
local function plainBeam(cx, cy, dx, dy, t0, t1, cs, width, c, a, flow, from)
    if t1 <= t0 then return end
    buildSwell()
    Style.color(c, a)
    local perCell, angle = SWELL_W / SPACING, math.atan2(dy, dx)
    local bright = math.max(0, width / cs - LEAST) / GROWTH      -- what beamWidth was given
    local row = math.max(0, math.min(1, (width / cs - 0.15) / 0.15))
    row = flow and math.floor(row * (ROWS - 1) + 0.5) or ROWS
    local size = 1 + rowSwell(row) * HIGHEST
    local steps = math.max(1, math.ceil((t1 - t0) * cs / STEP))
    local len = (t1 - t0) / steps
    for i = 0, steps - 1 do
        local t = t0 + i * len
        local w = cs * Style.beamWidth(bright * math.exp(-FADING * (t + len / 2 - (from or 0))))
        local x, y = cx + dx * t * cs, cy + dy * t * cs
        if swell then
            swellQuad:setViewport((t - (flow or 0) % SPACING) * perCell, row * SWELL_H, len * perCell, SWELL_H)
            love.graphics.draw(swell, swellQuad, x, y, angle,
                cs / perCell, w * size / SWELL_FILL / SWELL_H, 0, SWELL_H / 2)
        else
            love.graphics.setLineWidth(w)
            love.graphics.line(x, y, x + dx * len * cs, y + dy * len * cs)
        end
    end
end

-- In a piece it is as narrow as at the opening, in the plain way too
local function inside(I, cs, leaves)
    local w = Style.beamWidth(I)
    return cs * (w - 2 * Style.throat(w / 2, 0, leaves))
end

-- Half as wide as it is at t, narrower at the pieces it comes out of and goes into: see Style.beam
local function halfAt(t, I, at, out, into, long)
    local half = Style.beamWidth(I * math.exp(-FADING * (t - (at or 0)))) / 2
    return half - Style.throat(half, t + (out or 9), true, long) - Style.throat(half, (into or 9) - t, false, long)
end

-- The usual way: every stretch of beam is a square that the beam shader puts in place. Between
-- Style.beginBeams and Style.endBeams they are collected and drawn together. Outside of that,
-- inside pieces, each is drawn at once, because glass goes under and over it.
--
-- What is different about each stretch goes to the shader as numbers. Never write to a mesh while a
-- frame is being drawn: on an iPhone LÖVE has to end the render pass for that, and the GPU puts the
-- whole screen into memory and fetches it again, every time.
local MANY, NUMBERS = Shaders.MANY, 20   -- stretches drawn at a time; numbers for each, as the shader wants them
local COLUMNS = 16                       -- how often the swells are worked out along each
local square, numbers                    -- the strip they are all made of, and room for the numbers of all of them
local shader, one, boosted, collecting, count = nil, nil, nil, false, 0
local pixels = 1                         -- per point

-- Once a frame, before anything with a beam in it is drawn
function Style.beginFrame()
    pixels = love.graphics.getDPIScale and love.graphics.getDPIScale() or 1
    shader, one = Shaders.get("beam"), Shaders.get("beam_one")
    boosted = Shaders.get("beam_boost")
    if not one or not boosted then shader = nil end
    collecting, count = false, 0
    if shader and not square then
        local across = {}
        for i = 0, COLUMNS do across[i * 2 + 1], across[i * 2 + 2] = { i / COLUMNS, 0 }, { i / COLUMNS, 1 } end
        square = love.graphics.newMesh(across, "strip", "static")
        numbers = love.data.newByteData(MANY * NUMBERS * 4)
    end
end

local function put(with, n)
    local before = love.graphics.getShader()
    with:send("stretches", numbers, 0, n * NUMBERS * 4)
    if told[with] ~= amount then with:send("swells", amount); told[with] = amount end
    love.graphics.setShader(with)
    love.graphics.setColor(1, 1, 1, alphaMul)
    love.graphics.drawInstanced(square, n)
    love.graphics.setShader(before)
end

-- Can it draw where two beams meet as it moves? Not in the plain way
function Style.meetingMoves() return shader ~= nil end

-- And colors that lie over each other in a mixer?
function Style.combines() return shader ~= nil and Shaders.get("mix") ~= nil end

function Style.beginBeams() collecting, count = shader ~= nil, 0 end

function Style.endBeams()
    if count > 0 then put(shader, count) end
    collecting, count = false, 0
end

-- I0, c0: brightness and colour coming in; I1, c1: going out. Both as they would be at t = 0.
-- stop: where it runs into a beam coming the other way, if it does. to: where the light around it ends.
local NOWHERE = 1000
local function stretch(cx, cy, dx, dy, t0, t1, cs, I0, c0, I1, c1, flow, stop, to, hold, lens, out, into, long)
    local moved, soft = flow and flow % SPACING or -1, 0.7 / (cs * pixels)
    -- Room for the beam at its widest, on top of a swell, and for what is pushed out to the sides
    local widest = Style.beamWidth(math.max(I0, I1) * math.exp(-FADING * t0))
    local half = (stop and 0.9 * widest + 2.1 * (0.12 + 0.90 * widest) or 0.9 * widest) + soft
    if collecting and flow then half = half + 0.14 + 1.31 * widest end          -- and for the glow
    -- A single strip can bend inside glass. It has no meeting, so that slot describes the bend.
    if lens then half = math.max(half, (lens == 9 or lens == 10) and 0.38 or 0.26) end
    if hold then half = math.max(half, 0.39) end
    numbers:setFloat(count * NUMBERS * 4, cx, cy, dx * cs, dy * cs, t0, t1, half, soft, I0, I1, moved, hold or lens or stop or NOWHERE,
        c0[1], c0[2], c0[3], clock % AGAIN, collecting and (out or 9) or c1[1], collecting and (into or 9) or c1[2], collecting and (long or Style.FUNNEL) or c1[3], to)
    if not collecting then return put(hold and boosted or one, 1) end
    count = count + 1
    if count == MANY then
        put(shader, count)
        count = 0
    end
end

-- Draws a beam of brightness I and colour c from t0 to t1 along (dx, dy), measured in cells
-- from (cx, cy). flow is from Style.flowAt; nil draws it without swells. I is its brightness
-- at at, 0 unless given. stop: see stretch. to: where a piece or a ring takes the light in, if it does. lens: its path in glass, see
-- pieces.lua. rest: it finds no way out and is gone by t1, in the color of the light that rests there. out: how far behind (cx, cy) the piece is
-- that it comes out of, into: how far ahead the one it goes into, if there are any: there it gets as narrow as they are. long: how far that takes. Within a piece
-- out or into is 0, and long how large the glass is drawn that it pours into
function Style.beam(cx, cy, dx, dy, t0, t1, cs, I, c, flow, at, stop, to, lens, rest, out, into, long)
    if t1 <= t0 then return end
    if shader then
        I = I * math.exp(FADING * (at or 0))
        -- No glow inside pieces: glass has its own
        return stretch(cx, cy, dx, dy, t0, t1, cs, I, c, I, rest or c, flow, stop, (lens == 9 or lens == 10) and (long or 1) or to or 9, nil, lens, out, into, long)
    end
    local within = not to and (out or into)
    local width = within and inside(I, cs, out) or cs * Style.beamWidth(I)
    if rest then buildGlow() end
    if rest and glows then
        local entering = I * math.exp(-FADING * (t0 - (at or 0)))
        local w = into and inside(entering, cs) or cs * Style.beamWidth(entering)
        Style.color(c, Style.beamAlpha(entering))
        local wide = w > 0.31 * cs
        love.graphics.draw(glows, wide and broad or pour, cx + dx * t0 * cs, cy + dy * t0 * cs, math.atan2(dy, dx),
            (t1 - t0) * cs / 64, (wide and 1.5 or 4) * w / 64, 0, 32)
        return
    end
    local wide = stop and stop - t1 < 0.01 and math.min(0.22, t1 - t0)
    -- In front of a piece in small steps, each a little narrower
    local a, b = t0, wide and t1 - wide or t1
    if width > 0.23 * cs and (out or into) and not within then
        local n = math.ceil((b - a) * cs / 2)
        for i = 0, n - 1 do
            local t = a + (b - a) * (i + 0.5) / n
            plainBeam(cx, cy, dx, dy, a + (b - a) * i / n, a + (b - a) * (i + 1) / n, cs, 2 * cs * halfAt(t, I, at, out, into, long), c, Style.beamAlpha(I), flow, t)
        end
    else plainBeam(cx, cy, dx, dy, a, b, cs, width, c, Style.beamAlpha(I), flow, at) end
    if wide then                         -- it opens out in front of the other one
        local x0, y0, x1, y1 = cx + dx * (t1 - wide) * cs, cy + dy * (t1 - wide) * cs, cx + dx * (t1 - 0.02) * cs, cy + dy * (t1 - 0.02) * cs
        local a, b = math.min(width * 0.45, cs * halfAt(t1 - wide, I, at, out, into, long)), width * 0.5 + 0.20 * cs          -- from as narrow as it is there
        Style.color(c, Style.beamAlpha(I))
        love.graphics.polygon("fill", x0 - dy * a, y0 + dx * a, x1 - dy * b, y1 + dx * b, x1 + dy * b, y1 - dx * b, x0 + dy * a, y0 - dx * a)
    end
end

-- A beam that changes on its way through a piece: brightness I0 and colour c0 coming in,
-- measured a cell before, and I1 and c1 going out. In a ring I1 = 0; c1 means it pools there, nil that it falls short. pooling: how large that pool is.
-- hold: how much of it a Boost holds back, 0 to 1; nil for all other pieces.
function Style.beamThrough(dx, dy, t0, t1, s, I0, c0, I1, c1, flow, hold, scale, leaving, pooling)
    if not hold and c1 then return Style.beam(0, 0, dx, dy, t0, t1, s, I0, c0, flow, -1, nil, nil, pooling and 10 or 8, c1, nil, nil, pooling) end
    c1 = I1 > 0 and c1 or c0
    scale = scale or 1
    if shader then
        return stretch(hold and scale or 0, hold and (leaving or flow or 0) % SPACING or 0, dx, dy, t0, t1, s, I0 * math.exp(-FADING), c0, I1, c1, flow, nil, 9, hold, not hold and 900 or nil)
    end
    local mouth = hold and -0.268 * scale or 0
    plainBeam(0, 0, dx, dy, t0, math.min(mouth, t1), s, hold and inside(I0, s) or s * Style.beamWidth(I0), c0, Style.beamAlpha(I0), flow, -1)
    if I1 <= 0 then return end
    if hold then
        local a = s * Style.edgeOf(I0 * math.exp(-FADING * (1 + mouth)), flow, mouth) * (1 - hold)
        local b = s * Style.edgeOf(I1 * math.exp(-FADING * t1), leaving, t1)
        local mid = (a + b) / 2 + 0.032 * scale * s
        love.graphics.push()
        love.graphics.rotate(math.atan2(dy, dx))
        Style.color(c1, Style.beamAlpha(I1))
        love.graphics.polygon("fill", mouth * s, -a, 0, -mid, t1 * s, -b, t1 * s, b, 0, mid, mouth * s, a)
        love.graphics.pop()
    else plainBeam(0, 0, dx, dy, 0, t1, s, inside(I1, s, true), c1, Style.beamAlpha(I1), flow) end
end

-- One color in an Orb, from side i to point j (N, E, S, W = 1..4): which way it bends, and, looking back from the side at all points,
-- where its lane begins, in radii, and what share of the width it has
function Style.riverPath(i, j, outgoing)
    local bend = 2 - (i - j) % 4
    local left, ahead, right = outgoing[(i + 2) % 4 + 1], outgoing[(i + 1) % 4 + 1], outgoing[i % 4 + 1]
    local total = left + ahead + right
    local split, side = outgoing[j] / total, 2 - (j - i) % 4
    return bend, side == 0 and (right - left) / total or -side * (1 - split), split
end

-- One strip from inlet to point. In place of the origin and strip height
-- send the two lanes; beam_one bends the vertices, not the picture.
function Style.river(dx, dy, t0, t1, s, I0, c0, I1, c1, flow, leaving, bend, start, split)
    if shader then
        numbers:setFloat(0, start, 0, dx * s, dy * s, t0, t1, split, 1,
            I0 * math.exp(-FADING), I1, flow and flow % SPACING or -1, bend + 1,
            c0[1], c0[2], c0[3], clock % AGAIN, c1[1], c1[2], c1[3], leaving and leaving % SPACING or -1)
        return put(one, 1)
    end
    -- A plain stroke up to the point. Pieces draws the end once.
    local a = s * math.min(0.108, 0.5 * Style.beamWidth(I0 * math.exp(-FADING)))
    local b = 0.5 * inside(I1, s, true)
    local x = a * start
    love.graphics.push()
    love.graphics.rotate(math.atan2(dy, dx))
    Style.color(c0, Style.beamAlpha(I0))
    love.graphics.setLineWidth(a * split + b)
    if bend == 0 then
        love.graphics.line(t0 * s, x, -0.20 * s, x, 0.04 * s, 0, 0.18 * s, 0)
    else
        local u, v = bend * x, bend * (split < 1 and 0.125 or 0.205) * s
        local w = 0.14 * s
        love.graphics.line(u, -bend * t0 * s, u, v, u + 0.076 * (w - u), 0.617 * v,
            u + 0.293 * (w - u), 0.293 * v, u + 0.617 * (w - u), 0.076 * v, w, 0, 0.18 * s, 0)
    end
    love.graphics.pop()
end

-- Colors that meet in a mixer, see the mix shader. It is asked for each way first, and then draws them all at once
local ways, WAYS, TWELVE = 0, nil, 12 * 4
local LEAVES, FLATS, LOOK = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
-- How wide light of this brightness opens in the glass, half of it: strong light takes more of the glass, and a faint one makes a small plume
function Style.plume(I) return math.min(0.215, 0.055 + 0.108 * math.sqrt(I)) end
-- Half as wide as a beam is at the opening of a piece, on a swell as well. at: -0.38 or 0.36. I: its brightness there
function Style.edgeOf(I, flow, at, open)
    local w = Style.beamWidth(I)
    local half = w / 2
    if flow and amount > 0 then
        local k = math.max(0, math.min(1, (w - 0.15) / 0.17))
        half = half * (1 + (MORE + (LESS - MORE) * k * k * (3 - 2 * k)) * Style.swellAt(at - flow, clock))
    end
    return open and half or half - Style.throat(half, 0, at > 0)
end
-- ax, ay: towards the side it comes in at; bx, by: towards the point. half0, half1: half as wide as it comes in and as it leaves, I how bright it is there,
-- light: its color as { r, g, b }, and times how much that is sent. last: the last way of this color
function Style.way(ax, ay, bx, by, half0, half1, I, light, last, times)
    WAYS = WAYS or love.data.newByteData(TWELVE * 4)
    WAYS:setFloat(ways * 48, ax, ay, bx, by, half0, Style.plume(I), half1, Style.beamAlpha(I), light.r * times, light.g * times, light.b * times, last and 1 or 0)
    ways = ways + 1
end
-- reach: how far it goes from the middle, leave: and where it goes out; s: size of a square; c: the color that leaves, I how bright; flats: see the shader
function Style.combine(reach, s, c, I, flats, flow, leave)
    local mix, before = Shaders.get("mix"), love.graphics.getShader()
    LEAVES[1], LEAVES[2], LEAVES[3], LEAVES[4] = c[1], c[2], c[3], Style.beamAlpha(I)
    for i = 1, 4 do FLATS[i] = flats[i] end
    LOOK[1], LOOK[2], LOOK[3], LOOK[4] = ways, 0.7 / (s * pixels), flow and flow * 9 % (2 * math.pi) or 0, amount
    mix:send("ways", WAYS)
    mix:send("leaves", LEAVES); mix:send("flats", FLATS); mix:send("look", LOOK); mix:send("reach", reach); mix:send("leave", leave)
    love.graphics.setShader(mix)
    love.graphics.setColor(1, 1, 1, alphaMul)
    love.graphics.draw(square, -reach * s, -reach * s, 0, 2 * reach * s, 2 * reach * s)
    love.graphics.setShader(before)
    ways = 0
end

-- Round glow; same blend-mode rule as glowLine
function Style.glowDot(cx, cy, radius, c, a)
    buildGlow()
    if not glows then return end
    Style.color(c, a)
    love.graphics.draw(glows, spot, cx - radius, cy - radius, 0, radius / 32, radius / 32)
end

-- A single round glow that looks after the blend mode itself
function Style.glowSpot(cx, cy, radius, c, a)
    love.graphics.setBlendMode("add")
    Style.glowDot(cx, cy, radius, c, a)
    love.graphics.setBlendMode("alpha")
end

-- The hottest part of an effect: its colour laid over what is there, soft at the edge.
-- Being laid over, not added, it can't bleach towards white.
function Style.core(cx, cy, radius, c, a) Style.glowDot(cx, cy, radius, Style.hot(c), a) end

-- A soft-edged pool of light in one colour
function Style.pool(cx, cy, radius, c, a)
    buildGlow()
    if not glows then return end
    Style.tint(c, 0.16, a)
    love.graphics.draw(glows, pool, cx - radius, cy - radius, 0, radius / 32, radius / 32)
end

local DIR = { N = { 0, -1 }, E = { 1, 0 }, S = { 0, 1 }, W = { -1, 0 } }
local OPP = { N = "S", S = "N", E = "W", W = "E" }

function Style.dir(d)
    local v = DIR[d]
    if not v then return 0, 0 end
    return v[1], v[2]
end

function Style.opposite(d) return OPP[d] end

local LEFT = { N = "W", W = "S", S = "E", E = "N" }
function Style.left(d) return LEFT[d] end

-- The shape that stands for a colour of light. mode is "fill" or "line". Triangles
-- point up, or along (dx, dy) if given.
function Style.symbol(ch, x, y, r, mode, dx, dy)
    mode = mode or "fill"
    if ch == "R" then
        local h = r * 1.22
        dx, dy = dx or 0, dy or -1
        local bx, by, w = x - dx * h * 0.68, y - dy * h * 0.68, h * 0.95
        love.graphics.polygon(mode, x + dx * h, y + dy * h, bx - dy * w, by + dx * w, bx + dy * w, by - dx * w)
    elseif ch == "G" then
        local s = r * 0.90
        love.graphics.rectangle(mode, x - s, y - s, s * 2, s * 2)
    else
        love.graphics.circle(mode, x, y, r)
    end
end

-- The colors there are in some light, as a list of their signs: whatever there is hardly any of doesn't count
function Style.signs(light)
    local out, least = {}, math.max(light.r, light.g, light.b) * 0.15
    for _, ch in ipairs({ "R", "G", "B" }) do if light[ch:lower()] > least then out[#out + 1] = ch end end
    return out
end

-- Solid arrowhead with its tip at (x,y), pointing along (dx,dy)
function Style.arrow(x, y, dx, dy, len, half)
    love.graphics.polygon("fill",
        x, y,
        x - dx * len - dy * half, y - dy * len + dx * half,
        x - dx * len + dy * half, y - dy * len - dx * half)
end

return Style

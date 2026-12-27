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
-- came in. So glass fills from the side its light enters by, and empties back to it.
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
    local d = DARK[chapter or 0]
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
-- Every brightness has its own width: the faintest beam is LEAST cells wide, so it stays
-- easy to see, and a brighter one is always wider, with no upper limit.
local LEAST, GROWTH, POWER = 0.08, 0.07, 0.6
function Style.beamWidth(intensity) return LEAST + GROWTH * intensity ^ POWER end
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

-- Follows the app's text-size setting, within what the fixed layout can hold
Style.textScale = 1
Style.MIN_TEXT  = 11

-- The faces: "text" and "bold" for whatever has to be read at a glance, "book" and "italic" for names
-- and the way on. drop: how far down a face sits, as a share of its size, to look centred.
local FACES = {
    text   = { file = "assets/SpaceGrotesk-Medium.ttf", drop = -0.035 },
    bold   = { file = "assets/SpaceGrotesk-Bold.ttf", drop = -0.035 },
    book   = { file = "assets/Newsreader-Regular.ttf", drop = 0.09 },
    italic = { file = "assets/Newsreader-Italic.ttf", drop = 0.09 },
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
    size = math.floor(size * Style.textScale + 0.5)
    if face.sizes[size] == nil then face.sizes[size] = load(face, size) end
    if face.sizes[size] then love.graphics.setFont(face.sizes[size]) end
    return face.sizes[size], size * face.drop
end

Style.ICON = {
    delete  = "\xee\xa1\xb2",
    reset   = "\xee\x81\x82",
    settings = "\xee\xa2\xb8",
    turn    = "\xee\x87\x81",
    hint    = "\xee\x83\xb0",
    lock    = "\xee\xa2\x97",
}

-- base: font size to draw from, scaled to size. Pass it for icons whose size
-- changes continuously, so zooming does not load a font for every step.
function Style.icon(name, cx, cy, size, base)
    local k = base and size / base or 1
    size = base or size
    local icons = FACES.icons.sizes              -- not Style.font: icons don't follow the text size
    if icons[size] == nil then icons[size] = load(FACES.icons, size) end
    local f = icons[size]
    if not f then return end
    love.graphics.setFont(f)
    local s = Style.ICON[name]
    love.graphics.print(s, cx - f:getWidth(s) * k / 2, cy - f:getHeight() * k / 2, 0, k, k)
end

-- Largest whole size, up to `size`, at which str fits in maxW
function Style.fitSize(str, size, maxW, face)
    while size * Style.textScale > Style.MIN_TEXT do
        local f = Style.font(size, face)
        if not f or f:getWidth(str) <= maxW then break end
        size = size - 1
    end
    return size
end

-- Text wrapped to width w and centred, starting at y
function Style.textWrap(str, x, y, w, size)
    if not Style.font(size) then return end
    love.graphics.printf(str, x, y, w, "center")
end

-- Text vertically centred on cy. at: which part of it is at x, 0 its left end, 0.5 its middle, 1 its right end
local function text(str, x, cy, size, face, at)
    local f, drop = Style.font(size, face)
    if not f then return end
    love.graphics.print(str, math.floor(x - f:getWidth(str) * at + 0.5), math.floor(cy - f:getHeight() / 2 + drop + 0.5))
end
function Style.textC(str, cx, cy, size, face) text(str, cx, cy, size, face, 0.5) end
function Style.textL(str, x, cy, size, face) text(str, x, cy, size, face, 0) end
function Style.textR(str, x, cy, size, face) text(str, x, cy, size, face, 1) end

-- The name of a place: small wide capitals, centred
function Style.caps(str, cx, cy)
    local f, space = Style.font(12, "bold"), 2
    if not f then return end
    local x = cx - (f:getWidth(str) + (#str - 1) * space) / 2
    for i = 1, #str do
        local c = str:sub(i, i)
        text(c, x, cy, 12, "bold", 0)
        x = x + f:getWidth(c) + space
    end
end

-- Soft falloff textures. A stretched gradient is far cheaper than stacking
-- translucent rectangles, and doesn't show bands.
-- They are all in one picture, or LÖVE would start a new draw call whenever they take turns.
local glows, bandEven, bandFade, spot, pool
local EVEN, FADE = 8, 64                    -- the band: an even part, then one that fades away
local function buildGlow()
    if glows ~= nil then return end
    glows = false
    if not (love.image and love.image.newImageData and love.graphics.newImage and love.graphics.newQuad) then return end
    local n, gap = 64, 2                    -- nothing in the gaps
    local at1, at2 = EVEN + FADE + gap, EVEN + FADE + n + gap * 2
    local wide = at2 + n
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
        elseif x >= at2 then                -- solid in the middle and soft outside, a little darker towards the edge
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

-- A beam is one solid colour, and pulses travel along it as a gentle swell in its
-- thickness. A swell rises slowly and drops off quickly in front, so its shape points
-- the way the light goes.
-- Thickness at the top of a swell, relative to the beam: for beams up to brightness 1, and
-- from about brightness 7. A wide beam needs less of a swell to show it.
Style.SWELL, Style.SWELL_WIDE = 1.6, 1.15

-- No two swells in a row are alike, but after this many cells they start again. The solver
-- counts how many cells the light in a beam has come (along), whichever way it turned, so they
-- run on evenly around corners and through pieces. flow is how far all swells have moved; the
-- result is that for the cell the beam is in. from: -1 in the cell after it, for light coming in
local SPACING = 48
local STEP = 20              -- longest stretch of beam drawn at one width, in points
function Style.flowAt(flow, beam, from) return flow - (beam.along or 0) + (from or 0) end

-- How much a beam swells, 0 to 1, s cells into those 48. The same as swellAt in the beam shader.
function Style.swellAt(s)
    s = s % SPACING
    local i = math.floor(s / 3)
    local later, size = (2 * i * i + 7 * i) / 16 % 1, (2 * i * i + 9 * i + 8) / 16 % 1
    local x = s - 3 * i - (1.29 + 1.33 * later)
    local wake = math.max(0, math.min(1, 1 + x / (1.12 + 1.17 * later)))
    local nose = math.max(0, math.min(1, x / (0.17 + 0.16 * size)))
    return (0.37 + 0.48 * size) * wake * wake * (1 - nose * nose * (3 - 2 * nose))
end

-- For the plain way to draw a beam: its outline is a repeating texture, and sliding that along
-- moves every swell with one draw per stretch of beam.
local swell, swellQuad
local SWELL_W, SWELL_H, SWELL_FILL = 1024, 64, 0.9
local ROWS = 6                              -- sizes of swell, from full to slight, under each other
local function rowSwell(row) return Style.SWELL + (Style.SWELL_WIDE - Style.SWELL) * row / (ROWS - 1) end
local function buildSwell()
    if swell ~= nil then return end
    swell = false
    if not (love.image and love.image.newImageData and love.graphics.newImage and love.graphics.newQuad) then return end
    local d, rise = love.image.newImageData(SWELL_W, SWELL_H * ROWS), {}
    for x = 0, SWELL_W - 1 do rise[x] = Style.swellAt((x + 0.5) * SPACING / SWELL_W) end
    d:mapPixel(function(x, y)
        local size = rowSwell(math.floor(y / SWELL_H))
        local half = SWELL_FILL * (1 + (size - 1) * rise[x]) / size
        local v = math.abs((y % SWELL_H + 0.5) / SWELL_H * 2 - 1)
        return 1, 1, 1, math.max(0, math.min(1, (half - v) * SWELL_H / 2 / 1.5 + 0.5))
    end)
    swell = love.graphics.newImage(d, { mipmaps = true })
    swell:setWrap("repeat", "clamp")
    swellQuad = love.graphics.newQuad(0, 0, SWELL_W, SWELL_H, SWELL_W, SWELL_H * ROWS)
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
    local bright = (math.max(0, width / cs - LEAST) / GROWTH) ^ (1 / POWER)      -- what beamWidth was given
    local row = math.max(0, math.min(1, (width / cs - 0.15) / 0.15))
    row = math.floor(row * (ROWS - 1) + 0.5)
    local size = rowSwell(row)
    local steps = math.max(1, math.ceil((t1 - t0) * cs / STEP))
    local len = (t1 - t0) / steps
    for i = 0, steps - 1 do
        local t = t0 + i * len
        local w = cs * Style.beamWidth(bright * math.exp(-FADING * (t + len / 2 - (from or 0))))
        local x, y = cx + dx * t * cs, cy + dy * t * cs
        if swell then
            local along = cs / perCell
            if flow then
                swellQuad:setViewport((t - flow % SPACING) * perCell, row * SWELL_H, len * perCell, SWELL_H)
            else
                -- One column from between the last swell and the first, stretched
                swellQuad:setViewport(SWELL_W - 4, row * SWELL_H, 1, SWELL_H)
                along = len * cs
            end
            love.graphics.draw(swell, swellQuad, x, y, angle,
                along, w * size / SWELL_FILL / SWELL_H, 0, SWELL_H / 2)
        else
            love.graphics.setLineWidth(w)
            love.graphics.line(x, y, x + dx * len * cs, y + dy * len * cs)
        end
    end
end

-- The usual way: every stretch of beam is a square that the beam shader puts in place. Between
-- Style.beginBeams and Style.endBeams they are collected and drawn together. Outside of that,
-- inside pieces, each is drawn at once, because glass goes under and over it.
--
-- What is different about each stretch goes to the shader as numbers. Never write to a mesh while a
-- frame is being drawn: on an iPhone LÖVE has to end the render pass for that, and the GPU puts the
-- whole screen into memory and fetches it again, every time.
local MANY, NUMBERS = Shaders.MANY, 20   -- stretches drawn at a time; numbers for each, as the shader wants them
local square, numbers                    -- the square, and room for the numbers of all of them
local shader, one, collecting, count = nil, nil, false, 0
local pixels = 1                         -- per point

-- Once a frame, before anything with a beam in it is drawn
function Style.beginFrame()
    pixels = love.graphics.getDPIScale and love.graphics.getDPIScale() or 1
    shader, one = Shaders.get("beam"), Shaders.get("beam_one")
    if not one then shader = nil end
    collecting, count = false, 0
    if shader and not square then
        square = love.graphics.newMesh({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }, "strip", "static")
        numbers = love.data.newByteData(MANY * NUMBERS * 4)
    end
end

local function put(with, n)
    local before = love.graphics.getShader()
    with:send("stretches", numbers, 0, n * NUMBERS * 4)
    love.graphics.setShader(with)
    love.graphics.setColor(1, 1, 1, alphaMul)
    love.graphics.drawInstanced(square, n)
    love.graphics.setShader(before)
end

function Style.beginBeams() collecting, count = shader ~= nil, 0 end

function Style.endBeams()
    if count > 0 then put(shader, count) end
    collecting, count = false, 0
end

-- I0, c0: brightness and colour coming in; I1, c1: going out. Both as they would be at t = 0.
-- stop: where it runs into a beam coming the other way, if it does. from, to: where the glow of
-- the swells may start and end.
local NOWHERE = 1000
local function stretch(cx, cy, dx, dy, t0, t1, cs, I0, c0, I1, c1, flow, stop, from, to)
    local moved, soft = flow and flow % SPACING or -1, 0.7 / (cs * pixels)
    -- Room for the beam at its widest, on top of a swell, and for what is pushed out to the sides
    local widest = Style.beamWidth(math.max(I0, I1) * math.exp(-FADING * t0))
    local half = (stop and math.max(0.85 * widest, math.min(0.56, 1.30 * (0.22 + 1.30 * widest))) or 0.85 * widest) + soft
    if collecting and flow then half = half + 0.14 + 0.9 * widest end          -- and for the glow
    numbers:setFloat(count * NUMBERS * 4, cx, cy, dx * cs, dy * cs, t0, t1, half, soft, I0, I1, moved, stop or NOWHERE,
        c0[1], c0[2], c0[3], from, c1[1], c1[2], c1[3], to)
    if not collecting then return put(one, 1) end
    count = count + 1
    if count == MANY then
        put(shader, count)
        count = 0
    end
end

-- Draws a beam of brightness I and colour c from t0 to t1 along (dx, dy), measured in cells
-- from (cx, cy). flow is from Style.flowAt; nil draws it without swells. I is its brightness
-- at at, 0 unless given. stop: see stretch. last: does the light end at t1? Then the glow does softly.
function Style.beam(cx, cy, dx, dy, t0, t1, cs, I, c, flow, at, stop, last)
    if t1 <= t0 then return end
    if shader then
        I = I * math.exp(FADING * (at or 0))
        -- No glow inside pieces: glass has its own
        return stretch(cx, cy, dx, dy, t0, t1, cs, I, c, I, c, flow, stop, collecting and -9 or 8, last and t1 or 9)
    end
    local width, wide = cs * Style.beamWidth(I), stop and stop - t1 < 0.01 and math.min(0.22, t1 - t0)
    plainBeam(cx, cy, dx, dy, t0, wide and t1 - wide or t1, cs, width, c, Style.beamAlpha(I), flow, at)
    if wide then                         -- it opens out in front of the other one
        local x0, y0, x1, y1 = cx + dx * (t1 - wide) * cs, cy + dy * (t1 - wide) * cs, cx + dx * (t1 - 0.02) * cs, cy + dy * (t1 - 0.02) * cs
        local a, b = width * 0.45, width * 0.5 + 0.20 * cs
        love.graphics.polygon("fill", x0 - dy * a, y0 + dx * a, x1 - dy * b, y1 + dx * b, x1 + dy * b, y1 - dx * b, x0 + dy * a, y0 - dx * a)
    end
end

-- A beam that changes on its way through a piece: brightness I0 and colour c0 coming in,
-- measured a cell before, and I1 and c1 going out. I1 = 0 lets it fade to nothing.
function Style.beamThrough(dx, dy, t0, t1, s, I0, c0, I1, c1, flow)
    c1 = I1 > 0 and c1 or c0
    if shader then
        return stretch(0, 0, dx, dy, t0, t1, s, I0 * math.exp(-FADING), c0, I1, c1, flow, nil, 8, 9)
    end
    plainBeam(0, 0, dx, dy, t0, math.min(0, t1), s, s * Style.beamWidth(I0), c0, Style.beamAlpha(I0), flow, -1)
    if I1 > 0 then plainBeam(0, 0, dx, dy, 0, t1, s, s * Style.beamWidth(I1), c1, Style.beamAlpha(I1), flow) end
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

-- Solid arrowhead with its tip at (x,y), pointing along (dx,dy)
function Style.arrow(x, y, dx, dy, len, half)
    love.graphics.polygon("fill",
        x, y,
        x - dx * len - dy * half, y - dy * len + dx * half,
        x - dx * len + dy * half, y - dy * len - dx * half)
end

return Style

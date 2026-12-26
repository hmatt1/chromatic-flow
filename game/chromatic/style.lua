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

local Style = {}

Style.bg        = { 0.027, 0.031, 0.051 }
Style.board     = { 0.051, 0.059, 0.090 }
Style.grid      = { 0.62,  0.70,  0.95,  0.075 }
Style.slab      = { 0.082, 0.095, 0.142 }     -- under pieces that belong to a level
Style.tile      = { 0.150, 0.172, 0.235 }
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
Style.dock      = { 0.066, 0.075, 0.114 }
Style.button    = { 0.140, 0.160, 0.225 }
Style.button_edge = { 0.400, 0.445, 0.560 }
Style.warn      = { 1.00,  0.66,  0.20 }
Style.danger    = { 1.00,  0.44,  0.49 }
Style.white     = { 1, 1, 1 }
Style.black     = { 0, 0, 0 }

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

local fonts = {}
function Style.font(size)
    size = math.floor(size * Style.textScale + 0.5)
    if fonts[size] == nil then
        local ok, f = pcall(love.graphics.newFont, size)
        fonts[size] = ok and f or false
    end
    if fonts[size] then love.graphics.setFont(fonts[size]) end
    return fonts[size]
end

local iconFonts = {}
Style.ICON = {
    back    = "\xee\x97\x8b",
    rotate  = "\xee\x90\x9a",
    flip    = "\xee\x8f\xa8",
    look    = "\xee\x90\x8a",
    examples = "\xee\x97\x83",
    delete  = "\xee\xa1\xb2",
    fix     = "\xee\xa1\xa9",
    pause   = "\xee\x80\xb4",
    help    = "\xee\xa2\x87",
    restart = "\xee\x97\x95",
    turn    = "\xee\x87\x81",
    hint    = "\xee\x83\xb0",
    done    = "\xee\x97\x8a",
    lock    = "\xee\xa2\x97",
}

-- base: font size to draw from, scaled to size. Pass it for icons whose size
-- changes continuously, so zooming does not load a font for every step.
function Style.icon(name, cx, cy, size, base)
    local k = base and size / base or 1
    size = base or size
    if iconFonts[size] == nil then
        local ok, f = pcall(love.graphics.newFont, "content/fonts/MaterialIcons-Regular.ttf", size)
        iconFonts[size] = ok and f or false
    end
    local f = iconFonts[size]
    if not f then return end
    love.graphics.setFont(f)
    local s = Style.ICON[name]
    love.graphics.print(s, cx - f:getWidth(s) * k / 2, cy - f:getHeight() * k / 2, 0, k, k)
end

-- Largest whole size, up to `size`, at which str fits in maxW
function Style.fitSize(str, size, maxW)
    while size * Style.textScale > Style.MIN_TEXT do
        local f = Style.font(size)
        if not f or f:getWidth(str) <= maxW then break end
        size = size - 1
    end
    return size
end

function Style.textFits(str, size, maxW)
    local f = Style.font(size)
    return not f or f:getWidth(str) <= maxW
end

-- Left-aligned text wrapped to width w, starting at y
function Style.textWrap(str, x, y, w, size, align)
    if not Style.font(size) then return end
    love.graphics.printf(str, x, y, w, align or "left")
end

-- Text centred on cx, vertically centred on cy
function Style.textC(str, cx, cy, size)
    local f = Style.font(size)
    if not f then return end
    love.graphics.print(str, math.floor(cx - f:getWidth(str) / 2 + 0.5), math.floor(cy - f:getHeight() / 2 + 0.5))
end

function Style.textL(str, x, cy, size)
    local f = Style.font(size)
    if not f then return end
    love.graphics.print(str, math.floor(x + 0.5), math.floor(cy - f:getHeight() / 2 + 0.5))
end

-- Soft falloff textures. A stretched gradient is far cheaper than stacking
-- translucent rectangles, and doesn't show bands.
local band, spot, pool
local bandEven, bandFade
local EVEN, FADE = 8, 64                    -- the band texture: an even part, then one that fades away
local function buildGlow()
    if band ~= nil then return end
    band, spot, pool = false, false, false
    if not (love.image and love.image.newImageData and love.graphics.newImage and love.graphics.newQuad) then return end
    local n = 64
    local d = love.image.newImageData(EVEN + FADE, n)
    d:mapPixel(function(x, y)
        local t = math.abs((y + 0.5) / n * 2 - 1)
        local k = math.min(1, math.max(0, 1 - (x - EVEN + 0.5) / FADE))
        return 1, 1, 1, (1 - t) ^ 2.6 * k * k * (3 - 2 * k)
    end)
    band = love.graphics.newImage(d)
    bandEven = love.graphics.newQuad(EVEN / 2, 0, 1, n, EVEN + FADE, n)
    bandFade = love.graphics.newQuad(EVEN, 0, FADE, n, EVEN + FADE, n)
    local e = love.image.newImageData(n, n)
    e:mapPixel(function(x, y)
        local dx, dy = (x + 0.5) / n * 2 - 1, (y + 0.5) / n * 2 - 1
        return 1, 1, 1, math.max(0, 1 - math.sqrt(dx * dx + dy * dy)) ^ 2.2
    end)
    spot = love.graphics.newImage(e)
    -- Solid in the middle and soft outside, a little darker towards the edge
    local p = love.image.newImageData(n, n)
    p:mapPixel(function(x, y)
        local dx, dy = (x + 0.5) / n * 2 - 1, (y + 0.5) / n * 2 - 1
        local r = math.sqrt(dx * dx + dy * dy)
        local k = math.max(0, math.min(1, (1 - r) / 0.72))
        local v = 1 - 0.20 * math.min(1, r / 0.6)
        return v, v, v, k * k * (3 - 2 * k)
    end)
    pool = love.graphics.newImage(p)
end

-- Glow along a horizontal or vertical segment. The caller sets the additive
-- blend mode once around a run of these: switching it per call would split
-- every beam cell into its own draw call.
-- fade: "in" or "out" for a stretch that starts or ends with nothing.
function Style.glowLine(x1, y1, x2, y2, width, c, a, fade)
    buildGlow()
    if not band then return end
    Style.color(c, a)
    if fade == "in" then x1, y1, x2, y2 = x2, y2, x1, y1 end
    local len = math.abs(x2 - x1) + math.abs(y2 - y1)
    love.graphics.draw(band, fade and bandFade or bandEven, x1, y1, math.atan2(y2 - y1, x2 - x1),
        fade and len / FADE or len, width / 64, 0, 32)
end

-- A beam is one solid colour, and pulses travel along it as a gentle swell in its
-- thickness. A swell rises slowly and drops off quickly in front, so its shape points
-- the way the light goes. The outline is a repeating texture: sliding it along moves
-- every swell seamlessly with one draw per stretch of beam.
-- Thickness at the top of a swell, relative to the beam: for beams up to brightness 1, and
-- from about brightness 7. A wide beam needs less of a swell to show it.
Style.SWELL, Style.SWELL_WIDE = 1.6, 1.15

-- Swells are two cells apart. Every step along a beam, whichever way it turns, flips
-- the checkerboard colour of the cell, so counting from that keeps them evenly
-- spaced around corners and through pieces.
local SPACING = 2
local STEP = 20              -- longest stretch of beam drawn at one width, in points
function Style.flowAt(flow, x, y) return flow - (x + y) % SPACING end

local swell, swellQuad
local SWELL_W, SWELL_H, SWELL_FILL = 128, 64, 0.9
local ROWS = 6                              -- sizes of swell, from full to slight, under each other
local function rowSwell(row) return Style.SWELL + (Style.SWELL_WIDE - Style.SWELL) * row / (ROWS - 1) end
local function buildSwell()
    if swell ~= nil then return end
    swell = false
    if not (love.image and love.image.newImageData and love.graphics.newImage and love.graphics.newQuad) then return end
    local d = love.image.newImageData(SWELL_W, SWELL_H * ROWS)
    d:mapPixel(function(x, y)
        local t, rise = (x + 0.5) / SWELL_W, 0
        if t > 0.25 and t <= 0.56 then rise = 0.5 - 0.5 * math.cos((t - 0.25) / 0.31 * math.pi)
        elseif t > 0.56 and t < 0.72 then rise = 0.5 + 0.5 * math.cos((t - 0.56) / 0.16 * math.pi) end
        local size = rowSwell(math.floor(y / SWELL_H))
        local half = SWELL_FILL * (1 + (size - 1) * rise) / size
        local v = math.abs((y % SWELL_H + 0.5) / SWELL_H * 2 - 1)
        return 1, 1, 1, math.max(0, math.min(1, (half - v) * SWELL_H / 2 / 1.5 + 0.5))
    end)
    swell = love.graphics.newImage(d, { mipmaps = true })
    swell:setWrap("repeat", "clamp")
    swellQuad = love.graphics.newQuad(0, 0, SWELL_W, SWELL_H, SWELL_W, SWELL_H * ROWS)
end

-- Draws a beam from t0 to t1 along (dx, dy), measured in cells from the cell centre
-- at (cx, cy). flow is how many cells the swells have moved, from Style.flowAt; nil
-- draws an even beam. width is how wide it is at `from`, 0 unless given: light fades as
-- it travels, so the beam narrows, in steps too small to see. scale makes it thinner.
local FADING = 0.15                      -- the solver's, per cell
function Style.beam(cx, cy, dx, dy, t0, t1, cs, width, c, a, flow, from, scale)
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
        local w = cs * Style.beamWidth(bright * math.exp(-FADING * (t + len / 2 - (from or 0)))) * (scale or 1)
        local x, y = cx + dx * t * cs, cy + dy * t * cs
        if swell then
            local along = cs / perCell
            if flow then
                swellQuad:setViewport((t + 0.5 - flow) * perCell, row * SWELL_H, len * perCell, SWELL_H)
            else
                -- One column from between the swells, stretched
                swellQuad:setViewport(SWELL_W * 0.9, row * SWELL_H, 1, SWELL_H)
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

-- A beam that changes on its way through a piece, from I0 to I1 in brightness and from c0
-- to c1 in colour, all in one stroke from t0 to t1. I1 = 0 lets it fade to nothing. Each
-- one drawn in a frame has its own small mesh, so none is changed while it is in use.
local SECTIONS = 12
local spans, spansUsed = {}, 0
function Style.beginFrame() spansUsed = 0 end

local function smoothstep(x)
    x = math.max(0, math.min(1, x))
    return x * x * (3 - 2 * x)
end

function Style.beamThrough(dx, dy, t0, t1, s, I0, c0, I1, c1, flow)
    buildSwell()
    if not (swell and love.graphics.newMesh) then
        Style.beam(0, 0, dx, dy, t0, 0, s, s * Style.beamWidth(I0), c0, Style.beamAlpha(I0), flow, -1)
        if I1 > 0 then Style.beam(0, 0, dx, dy, 0, t1, s, s * Style.beamWidth(I1), c1, Style.beamAlpha(I1), flow) end
        return
    end
    spansUsed = spansUsed + 1
    local mesh = spans[spansUsed]
    if not mesh then
        mesh = love.graphics.newMesh(SECTIONS * 2, "strip", "stream")
        mesh:setTexture(swell)
        spans[spansUsed] = mesh
    end
    c1 = I1 > 0 and c1 or c0
    local a0, a1 = Style.beamAlpha(I0) * alphaMul, (I1 > 0 and Style.beamAlpha(I1) or 0) * alphaMul
    local widest = Style.beamWidth(math.max(I0, I1))
    local row = math.floor(math.max(0, math.min(1, (widest - 0.15) / 0.15)) * (ROWS - 1) + 0.5)
    local size = rowSwell(row) / SWELL_FILL / 2 * s
    for i = 0, SECTIONS - 1 do
        local t = t0 + (t1 - t0) * i / (SECTIONS - 1)
        local k = smoothstep((t + 0.22) / 0.44)
        local w0 = Style.beamWidth(I0 * math.exp(-FADING * (t + 1)))
        local w1 = I1 > 0 and Style.beamWidth(I1 * math.exp(-FADING * t)) or w0 * 0.45
        local half = (w0 + (w1 - w0) * k) * size
        local r, g, b = c0[1] + (c1[1] - c0[1]) * k, c0[2] + (c1[2] - c0[2]) * k, c0[3] + (c1[3] - c0[3]) * k
        local a, u = a0 + (a1 - a0) * k, flow and (t + 0.5 - flow) / SPACING or 0.9
        local x, y = dx * t * s, dy * t * s
        mesh:setVertex(i * 2 + 1, x + dy * half, y - dx * half, u, row / ROWS, r, g, b, a)
        mesh:setVertex(i * 2 + 2, x - dy * half, y + dx * half, u, (row + 1) / ROWS, r, g, b, a)
    end
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(mesh)
end

-- Round glow; same blend-mode rule as glowLine
function Style.glowDot(cx, cy, radius, c, a)
    buildGlow()
    if not spot then return end
    Style.color(c, a)
    love.graphics.draw(spot, cx - radius, cy - radius, 0, radius / 32, radius / 32)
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
    if not pool then return end
    Style.tint(c, 0.16, a)
    love.graphics.draw(pool, cx - radius, cy - radius, 0, radius / 32, radius / 32)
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

-- How each Chromatic Flow piece is drawn and described. The board, the tray, the
-- dragged piece and the inspector all use this, so a piece looks the same everywhere.
--
-- Ports are the shared vocabulary: an arrowhead is where light leaves, a flat bar
-- is where light must enter.

local Style = require "game.chromatic.style"

local Pieces = {}

Pieces.INFO = {
    SOURCE   = { label = "Light",  name = "Light",    text = "Shines one color, one way" },
    MIRROR   = { label = "Mirror", name = "Mirror",   text = "Turns light around a corner" },
    SPLITTER = { label = "Split",  name = "Splitter", text = "Shares light between its arrows" },
    PRISM    = { label = "Prism",  name = "Prism",    text = "Separates red, green and blue" },
    COMBINER = { label = "Mix",    name = "Mixer",    text = "Blends two equal beams into one" },
    BOOSTER  = { label = "Boost",  name = "Booster",  text = "Light into + adds brightness" },
    WALL     = { label = "Block",  name = "Block",    text = "Stops light" },
}

local FACES = { "N", "E", "S", "W" }
local LIGHT = { R = Style.R, G = Style.G, B = Style.B }
local PRISM_OUT = { { "R", "outputR" }, { "G", "outputG" }, { "B", "outputB" } }
local NONE = {}

-- Where light enters and leaves: { inputs = {face,...}, outputs = {face,...} }
function Pieces.ports(objType, config)
    config = config or {}
    if objType == "SOURCE" then
        return {}, { config.dir or "E" }
    elseif objType == "MIRROR" then
        local o = config.orient or "NW"
        local faces = { o:sub(1, 1), o:sub(2, 2) }
        return faces, faces
    elseif objType == "SPLITTER" then
        local out, ins = config.outputs or {}, {}
        for _, f in ipairs(FACES) do
            local isOut = false
            for _, o in ipairs(out) do if o == f then isOut = true end end
            if not isOut then ins[#ins + 1] = f end
        end
        return ins, out
    elseif objType == "PRISM" then
        return { config.inputFace }, { config.outputR, config.outputG, config.outputB }
    elseif objType == "COMBINER" then
        return config.inputFaces or {}, { config.outputFace }
    elseif objType == "BOOSTER" then
        return { config.passFace, config.feedFace }, { config.exitFace }
    end
    return {}, {}
end

local function drawTile(s)
    local w = s * 0.82
    local r = w * 0.24
    Style.color(Style.black, 0.35)
    love.graphics.rectangle("fill", -w / 2, -w / 2 + s * 0.045, w, w, r, r)
    Style.color(Style.tile)
    love.graphics.rectangle("fill", -w / 2, -w / 2, w, w, r, r)
    Style.color(Style.tile_edge)
    love.graphics.setLineWidth(math.max(1, s * 0.022))
    love.graphics.rectangle("line", -w / 2, -w / 2, w, w, r, r)
end

local function outPort(face, s, c)
    local dx, dy = Style.dir(face)
    Style.color(c or Style.glyph)
    Style.arrow(dx * s * 0.47, dy * s * 0.47, dx, dy, s * 0.17, s * 0.13)
end

-- need: 0..1, pulses when the piece is waiting for light here
local function inPort(face, s, need)
    local dx, dy = Style.dir(face)
    local x, y = dx * s * 0.375, dy * s * 0.375
    local hw, hh = (dx ~= 0) and s * 0.035 or s * 0.13, (dx ~= 0) and s * 0.13 or s * 0.035
    if need and need > 0 then
        Style.color(Style.warn, 0.35 + 0.65 * need)
    else
        Style.color(Style.mute)
    end
    love.graphics.rectangle("fill", x - hw, y - hh, hw * 2, hh * 2, s * 0.03, s * 0.03)
end

local function stem(face, s, from, to, w, c)
    local dx, dy = Style.dir(face)
    Style.color(c or Style.glyph)
    love.graphics.setLineWidth(w)
    love.graphics.line(dx * s * from, dy * s * from, dx * s * to, dy * s * to)
end

local DRAW = {}

function DRAW.SOURCE(config, s)
    local c = LIGHT[config.color or "R"]
    stem(config.dir or "E", s, 0, 0.32, s * 0.10, c)
    Style.color(c)
    love.graphics.circle("fill", 0, 0, s * 0.215)
    Style.color(Style.bg)
    Style.symbol(config.color or "R", 0, 0, s * 0.105)
    outPort(config.dir or "E", s, c)
end

function DRAW.MIRROR(config, s)
    local o = config.orient or "NW"
    local ax, ay = Style.dir(o:sub(1, 1))
    local bx, by = Style.dir(o:sub(2, 2))
    -- (nx,ny) points at the reflecting corner; the other corner is solid backing
    local nx, ny = ax + bx, ay + by
    local h = s * 0.27
    Style.color(Style.backing)
    love.graphics.polygon("fill", nx * h, -ny * h, -nx * h, ny * h, -nx * h, -ny * h)
    Style.color(Style.glyph)
    love.graphics.setLineWidth(s * 0.095)
    love.graphics.line(nx * h, -ny * h, -nx * h, ny * h)
    Style.color(Style.mute)
    for i = 1, 2 do
        local dx, dy = Style.dir(o:sub(i, i))
        love.graphics.circle("fill", dx * s * 0.345, dy * s * 0.345, s * 0.045)
    end
end

function DRAW.SPLITTER(config, s)
    local outs = config.outputs or NONE
    for _, f in ipairs(outs) do stem(f, s, 0, 0.32, s * 0.085) end
    Style.color(Style.glyph)
    love.graphics.circle("fill", 0, 0, s * 0.085)
    for _, f in ipairs(FACES) do
        local isOut = false
        for _, o in ipairs(outs) do if o == f then isOut = true end end
        if not isOut then inPort(f, s) end
    end
    for _, f in ipairs(outs) do outPort(f, s) end
end

function DRAW.PRISM(config, s)
    local ix, iy = Style.dir(config.inputFace or "W")
    local t = s * 0.20
    -- Triangle with its point towards the incoming light
    local px, py = -iy, ix
    Style.color(Style.tile_hi)
    local ax, ay = ix * t, iy * t
    local bx, by = -ix * t * 0.62 + px * t * 0.86, -iy * t * 0.62 + py * t * 0.86
    local cx, cy = -ix * t * 0.62 - px * t * 0.86, -iy * t * 0.62 - py * t * 0.86
    love.graphics.polygon("fill", ax, ay, bx, by, cx, cy)
    Style.color(Style.glyph)
    love.graphics.setLineWidth(s * 0.06)
    love.graphics.polygon("line", ax, ay, bx, by, cx, cy)
    inPort(config.inputFace or "W", s)
    for _, out in ipairs(PRISM_OUT) do
        local ch, face = out[1], config[out[2]]
        local dx, dy = Style.dir(face)
        outPort(face, s, Style[ch])
        Style.symbol(ch, dx * s * 0.235, dy * s * 0.235, s * 0.058)
    end
end

function DRAW.COMBINER(config, s, o)
    local need = o.need or NONE
    for _, f in ipairs(config.inputFaces or {}) do stem(f, s, 0, 0.32, s * 0.055, Style.mute) end
    stem(config.outputFace or "E", s, 0, 0.32, s * 0.12)
    Style.color(Style.tile)
    love.graphics.circle("fill", 0, 0, s * 0.15)
    Style.color(Style.glyph)
    love.graphics.setLineWidth(s * 0.06)
    love.graphics.circle("line", 0, 0, s * 0.13)
    for _, f in ipairs(config.inputFaces or {}) do inPort(f, s, need[f]) end
    outPort(config.outputFace or "E", s)
end

function DRAW.BOOSTER(config, s, o)
    local need = o.need or NONE
    local dx, dy = Style.dir(config.exitFace or "E")
    local px, py = -dy, dx
    love.graphics.setLineWidth(s * 0.075)
    -- Chevrons fill in as the feed beam gets stronger
    for i = 0, 1 do
        local lit = math.max(0, math.min(1, (o.feed or 1) * 2 - i))
        Style.color(Style.glyph, 0.28 + 0.72 * lit)
        local tx = (-0.01 + i * 0.15) * s
        love.graphics.line(
            dx * (tx - s * 0.12) + px * s * 0.13, dy * (tx - s * 0.12) + py * s * 0.13,
            dx * tx, dy * tx,
            dx * (tx - s * 0.12) - px * s * 0.13, dy * (tx - s * 0.12) - py * s * 0.13)
    end
    inPort(config.passFace or "W", s, need[config.passFace])
    outPort(config.exitFace or "E", s)
    -- The feed port is a plus: light here is added to the main beam
    local fx, fy = Style.dir(config.feedFace or "N")
    local n = need[config.feedFace]
    if n and n > 0 then Style.color(Style.warn, 0.35 + 0.65 * n) else Style.color(Style.glyph) end
    local x, y, a, b = fx * s * 0.30, fy * s * 0.30, s * 0.085, s * 0.026
    love.graphics.rectangle("fill", x - a, y - b, a * 2, b * 2)
    love.graphics.rectangle("fill", x - b, y - a, b * 2, a * 2)
end

function DRAW.WALL(_, s)
    Style.color(Style.backing)
    love.graphics.setLineWidth(s * 0.055)
    local h = s * 0.24
    for i = -1, 1 do
        local k = i * s * 0.17
        love.graphics.line(math.max(-h, -h + k), math.min(h, h + k), math.min(h, h + k), math.max(-h, -h + k))
    end
end

-- Expects alpha blending and smooth lines, which Renderer.draw sets once.
-- opts: alpha, scale, angle, need {face->0..1}, feed 0..1, broken, time
function Pieces.draw(objType, config, cx, cy, size, opts)
    opts = opts or NONE
    config = config or NONE
    love.graphics.push()
    love.graphics.translate(cx, cy)
    if opts.scale and opts.scale ~= 1 then love.graphics.scale(opts.scale) end
    local previous = Style.fade(opts.alpha or 1)
    drawTile(size)
    if opts.angle and opts.angle ~= 0 then love.graphics.rotate(opts.angle) end
    if opts.broken then Style.fade(0.22) end
    if DRAW[objType] then DRAW[objType](config, size, opts) end
    Style.unfade(previous)
    love.graphics.pop()
end

return Pieces

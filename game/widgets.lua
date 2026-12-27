-- What the board's controls and the menus are both made of: rings, corners, open lines, and how
-- they answer a finger.

local Levels = require "game.level_book"
local Style  = require "game.style"

local W = {}

local pressT = {}                     -- button id -> 0..1 press amount
local RELEASE = 0.08

function W.reset() pressT = {} end

function W.update(view, dt)
    if view.pressed then pressT[view.pressed] = 1 end
    for id, v in pairs(pressT) do
        if id ~= view.pressed then
            v = v - dt / RELEASE
            pressT[id] = v > 0 and v or nil
        end
    end
end

function W.calm(view) return view.prefs and view.prefs.calm end

function W.background(L, a)
    Style.color(Style.bg, a)
    love.graphics.rectangle("fill", -Style.BLEED, -Style.BLEED, L.sw + Style.BLEED * 2, L.sh + Style.BLEED * 2)
end

-- Pieces are things: they give under a finger. Runs fn with the rect's centre as the origin, shrunk while pressed
function W.button(r, fn)
    love.graphics.push()
    love.graphics.translate(r.x + r.w / 2, r.y + r.h / 2)
    love.graphics.scale(1 - 0.07 * (pressT[r.id] or 0))
    fn(r.w, r.h)
    love.graphics.pop()
end

-- Everything else shows that it is touched: something round gets a ring, words get the corners that
-- a selected piece has. Both are there at once and fade when the finger lifts. w, h: half the size of
-- the words, or w alone for a ring's radius.
function W.touched(id, x, y, w, h)
    local k = pressT[id]
    if not k then return end
    Style.color(Style.glyph, k)
    love.graphics.setLineWidth(2)
    if not h then return love.graphics.circle("line", x, y, w, 64) end
    for _, l in ipairs(W.frame(x, y, w, h, 6)) do love.graphics.line(l) end
end

-- The largest size, up to `size`, at which str takes no more than two lines
function W.twoLines(str, size, w)
    while true do
        local f = Style.font(size)
        if not f or not f.getWrap then return size, 1, 14 end
        local lines = #select(2, f:getWrap(str, w))
        if lines <= 2 or (size - 1) * Style.textScale < Style.MIN_TEXT then return size, lines, f:getHeight() end
        size = size - 1
    end
end

-- Part of a circle, or all of it
function W.arc(x, y, r, color, width, from, to)
    Style.color(color)
    love.graphics.setLineWidth(width)
    if from then love.graphics.arc("line", "open", x, y, r, from, to, 48) else love.graphics.circle("line", x, y, r, 64) end
end

-- A ring that waits for its light: open on one side, the left one unless told otherwise
function W.gate(x, y, r, color, side)
    side = side or math.pi
    W.arc(x, y, r, color, 2, side + 0.47, side + 2 * math.pi - 0.47)
end

-- And one that has it. color: the light
function W.ring(x, y, r, color)
    Style.glowSpot(x, y, r * 1.95, color, 0.38)
    W.arc(x, y, r, color, r > 10 and 3 or 2.5)
end

-- A solved level is a ring in the light of its first one
function W.lightOf(level)
    local t = Levels.read(level).rings[1].target
    return Style.light(t.r, t.g, t.b)
end

-- A mirror, between two words to choose from
function W.slash(x, y, k, color)
    Style.color(color)
    love.graphics.setLineWidth(2.2)
    love.graphics.line(x - k, y + k, x + k, y - k)
end

-- Controls on the board are thin, flat, open lines: light glows and pieces have volume, so
-- nobody takes one for the other. They are a cool ivory, since white is a color of light here,
-- with a dark edge that keeps them clear of whatever they cross.
W.IVORY = { 0.898, 0.918, 0.961 }
function W.strokeWidth(cs) return math.max(2.2, math.min(3.2, 0.055 * cs)) end

-- lines: { { x, y, x, y, ... }, ... }
function W.marks(lines, width, color, alpha)
    color, alpha = color or W.IVORY, alpha or 1
    local function pass(c, a, w)
        Style.color(c, a)
        love.graphics.setLineWidth(w)
        for _, l in ipairs(lines) do
            love.graphics.line(unpack(l))
            love.graphics.circle("fill", l[1], l[2], w / 2, 12)
            love.graphics.circle("fill", l[#l - 1], l[#l], w / 2, 12)
        end
    end
    pass(Style.bg, 0.30, width + 5)
    pass(Style.bg, 0.90, width + 3)
    pass(color, alpha, width)
end

-- Four corners of a frame. w, h: half its size
function W.frame(cx, cy, w, h, len)
    return {
        { cx - w, cy - h + len, cx - w, cy - h, cx - w + len, cy - h },
        { cx + w - len, cy - h, cx + w, cy - h, cx + w, cy - h + len },
        { cx + w, cy + h - len, cx + w, cy + h, cx + w - len, cy + h },
        { cx - w + len, cy + h, cx - w, cy + h, cx - w, cy + h - len },
    }
end
function W.corners(cx, cy, half, len) return W.frame(cx, cy, half, half, len) end

-- An open arrow. way: 1 on, -1 back. size: 1 next to words, larger by itself
function W.chevron(x, y, way, color, size)
    local k = 7 * (size or 1)
    Style.color(color or Style.glyph)
    love.graphics.setLineWidth(2)
    love.graphics.line(x - way * k / 2, y - k, x + way * k / 2, y, x - way * k / 2, y + k)
end

return W

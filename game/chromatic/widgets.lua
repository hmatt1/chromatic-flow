-- What the board's controls and the menus are both made of: buttons that give when they are
-- pressed, their faces, and a few small pictures and bits of text.

local Style = require "game.chromatic.style"

local W = {}

local pressT = {}                     -- button id -> 0..1 press amount

function W.reset() pressT = {} end

function W.update(view, dt)
    if view.pressed then pressT[view.pressed] = 1 end
    for id, v in pairs(pressT) do
        if id ~= view.pressed then
            v = v - dt * 7
            pressT[id] = v > 0 and v or nil
        end
    end
end

function W.calm(view) return view.prefs and view.prefs.calm end

function W.background(L, a)
    Style.color(Style.bg, a)
    love.graphics.rectangle("fill", -Style.BLEED, -Style.BLEED, L.sw + Style.BLEED * 2, L.sh + Style.BLEED * 2)
end
local function pressScale(id) return 1 - 0.07 * (pressT[id] or 0) end

-- Runs fn with the rect's centre as the origin, shrunk while pressed
function W.button(r, fn)
    love.graphics.push()
    love.graphics.translate(r.x + r.w / 2, r.y + r.h / 2)
    love.graphics.scale(pressScale(r.id))
    fn(r.w, r.h)
    love.graphics.pop()
end

function W.plate(w, h, c, radius, edge)
    radius = radius or 14
    Style.color(c)
    love.graphics.rectangle("fill", -w / 2, -h / 2, w, h, radius, radius)
    if edge then
        Style.color(edge)
        love.graphics.setLineWidth(1)
        love.graphics.rectangle("line", -w / 2, -h / 2, w, h, radius, radius)
    end
end

function W.primary(r, label)
    W.button(r, function(w, h)
        W.plate(w, h, Style.glyph)
        Style.color(Style.bg)
        Style.textC(label, 0, 0, 17)
    end)
end

-- Icon and label centred together; just the icon if both don't fit
function W.iconLabel(icon, label, w, size)
    local f = Style.font(size)
    local tw = f and f:getWidth(label) or 0
    if tw + 30 + 16 <= w then
        Style.icon(icon, -(tw + 30) / 2 + 11, 0, 22)
        Style.textL(label, -(tw + 30) / 2 + 30, 0, size)
    else
        Style.icon(icon, 0, 0, 24)
    end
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

local GATE = { E = math.pi, S = -math.pi / 2, W = 0, N = math.pi / 2 }
-- part: how much of the light a bright ring asks for is arriving, 0 to 1
function W.miniRing(x, y, ring, color, thick, part)
    local a, r = GATE[ring.entryDir], 13
    Style.color(color)
    love.graphics.setLineWidth(thick and 5 or 2.2)
    local n, gap = ring.flashes or 1, 0.22
    local each = (math.pi * 2 - 1.1 - gap * (n - 1)) / n
    for i = 0, n - 1 do
        local from = a + 0.55 + i * (each + gap)
        love.graphics.arc("line", "open", x, y, r, from, from + each, 20)
    end
    if part then
        love.graphics.setLineWidth(2)
        love.graphics.arc("line", "open", x, y, 7.5, a + 0.55, a + 0.55 + (math.pi * 2 - 1.1) * math.min(1, part), 20)
    end
    local dx, dy = Style.dir(ring.entryDir)
    Style.arrow(x - dx * 9, y - dy * 9, dx, dy, 8, 6)
end

-- The way back
function W.chevron(x, y, scale, color)
    local k = scale or 1
    Style.color(color or Style.glyph, color and 1 or 0.85)
    love.graphics.setLineWidth(2.6 * k)
    love.graphics.line(x + 5 * k, y - 10 * k, x - 5 * k, y, x + 5 * k, y + 10 * k)
end

return W

-- What the board's controls and the menus are both made of: rings, corners, open lines, and how
-- they answer a finger.

local Levels = require "game.level_book"
local Mini   = require "game.miniature"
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

-- Part of a circle, or all of it
function W.arc(x, y, r, color, width, from, to, alpha)
    Style.color(color, alpha)
    love.graphics.setLineWidth(width)
    if from then love.graphics.arc("line", "open", x, y, r, from, to, 48) else love.graphics.circle("line", x, y, r, 64) end
end

-- A ring that waits for its light: open on one side, the left one unless told otherwise
-- missing: 0 to 1, how much it says that it is what somebody has to solve first. It lights up, and stays open
function W.gate(x, y, r, color, side, missing)
    side = side or math.pi
    if missing and missing > 0 then Style.glowSpot(x, y, r * 1.95, Style.white, 0.60 * missing) end
    W.arc(x, y, r, color, 2, side + 0.47, side + 2 * math.pi - 0.47)
    if missing and missing > 0 then W.arc(x, y, r, Style.white, r > 10 and 3 or 2.5, side + 0.47, side + 2 * math.pi - 0.47, missing) end
end

-- One that has just opened. It is all there from the first frame, and gray; a glint goes along it once and leaves it
-- white. k: how far on that is, 0 to 1
local GLINT = 0.9
function W.opening(x, y, r, k)
    local from, to = math.pi + 0.47, 3 * math.pi - 0.47
    local at, left = from + (to - from) * (1 - (1 - k) ^ 3), (1 - k) ^ 2
    W.arc(x, y, r, Style.mute, 2, from, to)
    if k <= 0 then return end
    W.arc(x, y, r, Style.glyph, 2, from, at)
    Style.glowSpot(x + r * math.cos(at), y + r * math.sin(at), 9, Style.white, 0.8 * left)
    W.arc(x, y, r, Style.white, 3, math.max(from, at - GLINT), at, left)
end

-- And one that nobody can get to yet: no ring, for a closed ring is solved
function W.closed(x, y, r, color)
    Style.color(color or Style.mute)
    love.graphics.circle("fill", x, y, r, 24)
end

-- And one that has it. color: the light
function W.ring(x, y, r, color)
    Style.glowSpot(x, y, r * 1.95, color, 0.38)
    W.arc(x, y, r, color, r > 10 and 3 or 2.5)
end

-- A solved level is a ring in the light of its first one that wants a mix, or else of its first
local function mixed(t) return (t.r > 0 and 1 or 0) + (t.g > 0 and 1 or 0) + (t.b > 0 and 1 or 0) > 1 end
function W.lightOf(level)
    local rings = Levels.read(level).rings
    local t = rings[1].target
    for _, ring in ipairs(rings) do if mixed(ring.target) then t = ring.target; break end end
    return Style.light(t.r, t.g, t.b)
end

-- ── Ways ─────────────────────────────────────────────────────────────────────

-- The way on: an arrow into the ring of a level. light: of one that is solved, which is closed, so the arrow
-- is outside. k: how far it has come, 0 to 1. Without a number it leads to the player's own board
local ASIDE = 4.5                    -- from a closed ring to the tip of the arrow
W.ASIDE = ASIDE
function W.way(id, x, y, r, number, light, k)
    k = k or 1
    if light then W.ring(x, y, r, light) else W.gate(x, y, r, Style.glyph) end
    W.touched(id, x, y, r + 7)
    Style.color(Style.glyph)
    local tip = x - (light and r + ASIDE or r * 0.66) - r * 0.6 * (1 - k)
    Style.arrow(tip, y, 1, 0, r * 0.56 * k, r * 0.30 * k)
    if number then Style.textC(tostring(number), x, y, math.floor(r * 0.86 + 0.5), "bold") end
end

-- The door to the levels: the circle they are in, as it looks there. lit: how much of their light
-- the rings of a chapter that was just finished have by now, 0 to 1
function W.levels(id, x, y, r, chapter, solved, lit)
    W.touched(id, x, y, r + 11)
    local size = r * 0.185
    for i = 1, Levels.PER_CHAPTER do
        local n = (chapter - 1) * Levels.PER_CHAPTER + i
        local level, a = Levels.LIST[n], -math.pi / 2 + 2 * math.pi * (i - 1) / Levels.PER_CHAPTER
        local rx, ry = x + r * math.cos(a), y + r * math.sin(a)
        if solved[level.id] then
            local k = lit or 1
            if k < 1 then W.arc(rx, ry, size, Style.silver, 1.8) end
            local previous = Style.fade(k)
            W.ring(rx, ry, size, W.lightOf(level))
            Style.unfade(previous)
        elseif Levels.isOpen(n, solved) then W.gate(rx, ry, size, Style.glyph, a + math.pi)
        else W.closed(rx, ry, 1.8) end
    end
end

-- Of the endless puzzles, among the rings of the chapters: a way that comes back into itself. k: half as wide as it is. come: how far on it
-- is as it draws itself, 0 to 1, with a glint at its tip until it is back where it began
local loop, part = {}, {}
function W.endless(x, y, k, color, come)
    come = come or 1
    if come <= 0 then return end
    local to, line = come * come * (3 - 2 * come), come < 1 and part or loop
    for i = 0, 48 do
        local a = 2 * math.pi * to * i / 48
        local s, c = math.sin(a), math.cos(a)
        line[2 * i + 1], line[2 * i + 2] = x + k * c / (1 + s * s), y + 1.25 * k * s * c / (1 + s * s)
    end
    Style.color(color)
    love.graphics.setLineWidth(2)
    love.graphics.line(line)
    if come < 1 then Style.glowSpot(line[97], line[98], 11, Style.white, 0.9 * math.min(1, (1 - come) / 0.25)) end
end

-- The corners around a small board that is touched
function W.around(mini, id)
    if not pressT[id] then return end
    local cam = mini.cam
    W.touched(id, cam.x + mini.w * cam.cs / 2, cam.y + mini.h * cam.cs / 2, mini.w * cam.cs / 2 + 7, mini.h * cam.cs / 2 + 7)
end

-- ── Signs ────────────────────────────────────────────────────────────────────

-- Back to how it was: two arrows that each make half of a circle. Against the clock, as time goes back
-- Foot and tip of each head are on the circle, so that it lies along it. Bent ones look like claws
local HALF, HEAD, HEAD_HALF = 7.8, 5.8, 3.2
function W.reload(x, y, color)
    Style.color(color)
    for side = 0, 1 do
        local from = side * math.pi + 0.72
        local foot = from - math.pi + 1.10
        local tip = foot - 2 * math.asin(HEAD / 2 / HALF)
        love.graphics.setLineWidth(2)
        love.graphics.arc("line", "open", x, y, HALF, foot - 0.12, from, 32)          -- a little into the head
        local bx, by = x + HALF * math.cos(foot), y + HALF * math.sin(foot)
        local tx, ty = x + HALF * math.cos(tip), y + HALF * math.sin(tip)
        local wx, wy = -(ty - by) / HEAD * HEAD_HALF, (tx - bx) / HEAD * HEAD_HALF
        love.graphics.polygon("fill", tx, ty, bx + wx, by + wy, bx - wx, by - wy)
        love.graphics.setLineWidth(0.6)                        -- so that its edges are smooth
        love.graphics.line(tx, ty, bx + wx, by + wy, bx - wx, by - wy, tx, ty)
    end
end

-- The can, in the same line. open: 0 to 1, how far its lid is up. k: how large, 1 in the bar and on glass
local LID, MOUTH, FLOOR, TALL, ROUND = 9, 6.8, 5.4, 9.6, 2
local body
function W.can(x, y, color, open, k)
    open, k = open or 0, k or 1
    if not body then
        body = { -MOUTH, -4 }
        local bottom = TALL
        for i = 0, 6 do
            local a = math.pi - math.pi / 2 * i / 6
            body[#body + 1], body[#body + 2] = -FLOOR + ROUND + ROUND * math.cos(a), bottom - ROUND + ROUND * math.sin(a)
        end
        for i = #body - 1, 1, -2 do body[#body + 1], body[#body + 2] = -body[i], body[i + 1] end
    end
    love.graphics.push()
    love.graphics.translate(x, y)
    love.graphics.scale(k)
    Style.color(color)
    love.graphics.setLineWidth(k > 1 and 1.5 or 2)
    love.graphics.line(body)
    love.graphics.setLineWidth(k > 1 and 1.2 or 1.4)
    for side = -1, 1, 2 do love.graphics.line(side * 2.3, -0.8, side * 2, 6) end
    -- The lid, on a hinge at its right end
    love.graphics.translate(LID + 2.5 * open, -7)
    love.graphics.rotate(1.30 * open)
    love.graphics.translate(-LID, 0)
    love.graphics.setLineWidth(k > 1 and 1.5 or 2)
    love.graphics.line(-LID, 0, LID, 0)
    love.graphics.line(-3, 0, -3, -3, 3, -3, 3, 0)
    love.graphics.pop()
end

-- The bulb: clear glass, in the line of everything else, on a screw of brushed steel, the same as the cap of a
-- Boost. Three turns of its thread, a dark gap between them, and the contact under them.
-- lit: is what it brought still there?
local GLASS_R, GLASS_Y, NECK, NECK_Y = 6.9, -4.8, 3.3, 4.2
local SCREW, SCREW_Y, TURN_H, PITCH, SLANT = 4.4, 5.4, 1.85, 2.6, 0.8
local outline, screw
local function buildBulb()
    outline = {}
    local open = 0.62                                          -- where the glass leaves the circle, from straight down
    local function add(px, py) outline[#outline + 1] = px; outline[#outline + 1] = py end
    local ex, ey = GLASS_R * math.sin(open), GLASS_Y + GLASS_R * math.cos(open)
    for i = 0, 5 do                                            -- up from the neck, in one bend
        local k = i / 6
        local mx, my = NECK, ey + 1.6
        add(-((1 - k) ^ 2 * NECK + 2 * k * (1 - k) * mx + k * k * ex), (1 - k) ^ 2 * NECK_Y + 2 * k * (1 - k) * my + k * k * ey)
    end
    for i = 0, 40 do
        local a = math.pi / 2 + open + (2 * math.pi - 2 * open) * i / 40
        add(GLASS_R * math.cos(a), GLASS_Y + GLASS_R * math.sin(a))
    end
    for i = 5, 0, -1 do add(-outline[i * 2 + 1], outline[i * 2 + 2]) end
    if not love.graphics.newMesh then return end
    local vertices, map, n = {}, {}, 14
    -- One turn, lighter above and darker below, across it the shine of brushed steel
    local function turn(y, half, h, slant)
        local first = #vertices
        for i = 0, n do
            local t = i / n
            local k = 0.66 + 0.36 * math.exp(-((t - 0.30) / 0.16) ^ 2) + 0.17 * math.exp(-((t - 0.80) / 0.10) ^ 2) - 0.24 * math.exp(-((t - 1) / 0.10) ^ 2)
            local at, round = y + slant * (0.5 - t), math.sqrt(math.max(0, 1 - (math.abs(2 * t - 1)) ^ 6))
            for _, row in ipairs({ { -h / 2 - 0.25, 1.15, 0 }, { -h / 2 + 0.2, 1.25, 1 }, { h / 2 - 0.2, 0.72, 1 }, { h / 2 + 0.25, 0.6, 0 } }) do
                local b = math.min(1.25, k * row[2])
                vertices[#vertices + 1] = { (2 * t - 1) * half, at + row[1] * (0.35 + 0.65 * round), 0, 0, math.min(1, 0.86 * b), math.min(1, 0.92 * b), math.min(1, 1.03 * b), row[3] }
            end
            if i > 0 then
                for r = 1, 3 do
                    local q = first + (i - 1) * 4 + r
                    for _, v in ipairs({ q, q + 1, q + 4, q + 1, q + 5, q + 4 }) do map[#map + 1] = v end
                end
            end
        end
    end
    for i = 0, 2 do turn(SCREW_Y + i * PITCH, SCREW - i * 0.25, TURN_H, SLANT) end
    turn(SCREW_Y + 3 * PITCH - 0.35, 1.7, 1.3, 0)
    screw = love.graphics.newMesh(vertices, "triangles", "static")
    screw:setVertexMap(map)
end
function W.bulb(x, y, color, lit)
    if not outline then buildBulb() end
    love.graphics.push()
    love.graphics.translate(x, y)
    if lit then
        Style.glowSpot(0, GLASS_Y, 20, Style.white, 0.50)
        Style.pool(0, GLASS_Y, GLASS_R + 1.5, Style.white, 1)
    end
    Style.color(color)
    love.graphics.setLineWidth(2)
    love.graphics.line(outline)
    Style.color(Style.white)
    if screw then love.graphics.draw(screw)
    else for i = 0, 2 do love.graphics.rectangle("fill", -SCREW, SCREW_Y + i * PITCH - TURN_H / 2, SCREW * 2, TURN_H) end end
    love.graphics.pop()
end

-- ── Switches ─────────────────────────────────────────────────────────────────

-- What a switch is about, in thin open lines. The shapes have the colors they stand for
W.SIGNS = {}
function W.SIGNS.sound(x, y)
    Style.color(Style.glyph)
    love.graphics.setLineWidth(2)
    love.graphics.line(x - 1, y - 9, x - 1, y + 9, x - 7, y + 4, x - 12, y + 4, x - 12, y - 4, x - 7, y - 4, x - 1, y - 9)
    love.graphics.arc("line", "open", x - 1, y, 7, -0.8, 0.8, 16)
    love.graphics.arc("line", "open", x - 1, y, 13, -0.8, 0.8, 16)
end
function W.SIGNS.haptics(x, y)
    Style.color(Style.glyph)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", x - 5.5, y - 10, 11, 20, 2.5, 2.5)
    for side = -1, 1, 2 do
        love.graphics.line(x + side * 10, y - 6, x + side * 10, y + 6)
        love.graphics.line(x + side * 14, y - 3, x + side * 14, y + 3)
    end
end
function W.SIGNS.shapes(x, y)
    for i, ch in ipairs({ "R", "G", "B" }) do
        Style.color(Style[ch])
        Style.symbol(ch, x + (i - 2) * 17, y, 5.5, "fill")
    end
end
-- This one does what it says: a short beam, and a swell runs along it, or it is flat. As on the board a swell
-- rises slowly and drops off quickly in front
local LONG, THIN, THICK, EVERY = 15, 1.5, 3.7, 1.5      -- half its length, half its width, that on a swell, seconds from one to the next
local WAKE, NOSE, COLUMN = 22, 4, 1
local upper, lower = {}, {}
function W.SIGNS.calm(x, y, on, time)
    love.graphics.setBlendMode("add")
    for side = -1, 1, 2 do Style.glowLine(x, y, x + side * (LONG + 12), y, 24, Style.glyph, 0.45, "out") end
    love.graphics.setBlendMode("alpha")
    Style.color(Style.glyph)
    local top = -LONG - NOSE + (time / EVERY % 1) * (2 * LONG + WAKE + NOSE)
    love.graphics.setLineWidth(COLUMN + 0.5)
    local n = 0
    for at = -LONG, LONG, COLUMN do
        local s = at - top
        local k = not on and 0 or s < 0 and math.max(0, 1 + s / WAKE) or math.max(0, 1 - s / NOSE)
        local half = THIN + (THICK - THIN) * k * k * (3 - 2 * k)
        love.graphics.line(x + at, y - half, x + at, y + half)
        upper[n + 1], upper[n + 2], lower[n + 1], lower[n + 2] = x + at, y - half, x + at, y + half
        n = n + 2
    end
    love.graphics.setLineWidth(1)                -- so that its edges are smooth
    love.graphics.line(upper)
    love.graphics.line(lower)
end

-- A small way of light. Off, a ring sits over the lamp and waits; dots show where it can go. On, it has
-- been drawn over to the other side and the light has followed it, as on the board. All of it is the
-- board's own ring and beam, so it does what light does there: it lies still without motion, and carries
-- the shapes with shapes on.
local LANE = 34                          -- the size of its cells
local WHITE, GLOW = { r = 1, g = 1, b = 1 }, 0.45
local FLOW = Style.FLOW                  -- as on the board
local gate = { grid = nil, beams = nil, anims = {}, cam = { x = 0, y = 0, cs = LANE }, prefs = { calm = false } }
local DARK, LIT = {}, { ["1,1,E"] = { r = GLOW, g = GLOW, b = GLOW } }
local SHAPES = { "R", "G", "B" }

local function carryShapes(x0, x1, y, moved)
    local size, step = 4.2, 20
    for i = -1, math.ceil((x1 - x0) / step) do
        local x = x0 + (i + moved * LANE / step % 1) * step
        local room = math.min(1, (x - x0 - 9) / 5, (x1 - 7 - x) / 5)
        if room > 0 then
            local ch = SHAPES[(i - math.floor(moved * LANE / step)) % 3 + 1]
            Style.color(Style.bg, 0.85 * room)
            Style.symbol(ch, x, y, size + 1.3, "fill", 1, 0)
            Style.color(Style.white, room)
            Style.symbol(ch, x, y, size, "fill", 1, 0)
        end
    end
end

-- From x0 to x1. k: where the ring is, 0 off and 1 on. time: how long the light has been flowing
function W.switch(x0, x1, y, on, k, prefs, time)
    local x, light = x0 + (x1 - x0) * k, Style.light(1, 1, 1)
    local still = prefs.calm
    if not gate.grid then
        gate.grid = { cells = {}, gridW = 1, gridH = 1, holes = { { x = 1, y = 1, entryDir = "E", target = WHITE } } }
        gate.grid.getHoles = function(self) return self.holes end
        gate.grid.getHole = function(self, cx, cy) return cx == 1 and cy == 1 and self.holes[1] or nil end
    end
    -- Where it can still go
    Style.color(Style.mute, 0.9)
    for i = 1, 3 do
        local dot = x0 + (x1 - x0) * (i + 0.35) / 3.35
        if dot > x + LANE * 0.5 then love.graphics.circle("fill", dot, y, 1.6, 12) end
    end
    -- How far the light has come when it is in the ring. Every switch is somewhere else in the pattern
    LIT["1,1,E"].along = (x - x0) / LANE + y / LANE
    if k > 0.02 then
        local flow = still and 0.5 or time * FLOW
        love.graphics.setBlendMode("add")
        local near = x - LANE / 2                 -- from there on it is the ring's
        if near > x0 then Style.glowLine(x0, y, near, y, LANE * 1.22, light, 0.30, "in") end
        Style.glowDot(x0, y, LANE * 0.5, light, 0.45)
        love.graphics.setBlendMode("alpha")
        Style.swells(1)                         -- no motes here
        Style.beginBeams(flow, still)
        Style.beam(x, y, 1, 0, (x0 - x) / LANE, -0.36, LANE, GLOW * 3, light, not (still or prefs.shapes) and Style.flowAt(flow, LIT["1,1,E"]) or nil, 0)
        Style.endBeams()
        if prefs.shapes then carryShapes(x0, x - LANE * 0.36, y, flow) end
        Style.pool(x0, y, 10, light, 1)           -- where it comes from: light, not a thing
    end
    gate.cam.x, gate.cam.y, gate.beams = x - LANE / 2, y - LANE / 2, on and LIT or DARK
    gate.time, gate.prefs.calm, gate.prefs.shapes = time, still, prefs.shapes
    if not on then gate.time = 0 end
    if Mini.paint then Mini.paint(gate) end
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

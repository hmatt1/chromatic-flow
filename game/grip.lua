-- Draws the grip: the controls on and around the frame of a selected piece. Where they are, and
-- why, is in layout.lua; what they do is in the scene.
--
-- They lie over a running machine, which is the answer to whatever the player does with them.
-- So they are thin, never sit on another piece or a ring if it can be helped, and step back when
-- they are left alone. The machine itself is never dimmed.

local Style     = require "game.style"
local Pieces    = require "game.pieces"
local Layout    = require "game.layout"
local W         = require "game.widgets"
local UI        = require "game.ui"
local TurnArrow = require "game.turn_arrow"

local Grip = {}

local PRESS_TIME, RELEASE_TIME, MISS_TIME = 0.065, 0.110, 0.28
local COME, COME_CALM = 0.14, 0.07              -- how long it takes to appear
local IDLE = 2.5                                -- left alone for this long, it steps back
local RESTING, OTHERS = 0.68, 0.32              -- how much of it stays then, and of the rest while one part is used
local AWAY, ASIDE, BACK = 0.22, 0.08, 0.10      -- seconds each of these takes

local push = { [1] = 0, [-1] = 0 }              -- how far each arrow is pressed, 0 to 1
local shownKey, shownT, idle = nil, 0, 0        -- the piece it is around, for how long, untouched for how long
local level, others = 1, 1                      -- how visible: the part being used or everything, and the rest

local function toward(v, target, dt, time)
    if v < target then return math.min(target, v + dt / time) end
    return math.max(target, v - dt / time)
end

-- The part under the finger: "turn_cw", "turn_ccw", or the id of a handle
local function used(view)
    if view.turn then return view.turn.way > 0 and "turn_cw" or "turn_ccw" end
    return view.adjust and view.adjust.id or view.pressed
end

function Grip.update(view, dt)
    local calm = W.calm(view)
    for way in pairs(push) do
        local held = used(view) == (way > 0 and "turn_cw" or "turn_ccw")
        push[way] = toward(push[way], held and 1 or 0, dt, calm and 1e-3 or held and PRESS_TIME or RELEASE_TIME)
    end
    local g = Layout.gripOf(view)
    local s = view.selected
    local key = g and s and s.x .. "," .. s.y .. (g.copy and "c" or "") or nil
    local new = key ~= shownKey
    shownT = key ~= nil and not new and shownT + dt or 0
    shownKey = key

    local note = view.note
    local pointing = view.lesson and view.lesson.buttons or note and note.buttons and (view.time or 0) - note.t < 1.2
    idle = (new or view.pressed or view.turn or view.adjust or pointing) and 0 or idle + dt
    local working = g ~= nil and (view.turn ~= nil or view.adjust ~= nil)
    local alone = idle > IDLE and not calm          -- with reduced motion nothing changes by itself
    level = toward(level, alone and RESTING or 1, dt * (1 - RESTING), alone and AWAY or BACK)
    others = toward(others, working and OTHERS or level, dt * (1 - OTHERS), calm and 1e-3 or working and ASIDE or BACK)
    if new then level, others = 1, 1 end
end

-- ── The arrows ───────────────────────────────────────────────────────────────

local function arrows(view, g, turned)
    local calm = W.calm(view)
    if view.turn then                                         -- the circle to follow
        Style.color(W.IVORY, 0.18)
        love.graphics.setLineWidth(1.5)
        love.graphics.circle("line", g.x, g.y, g.r, 64)
    end
    local lesson = view.lesson and view.lesson.buttons and view.lesson.buttons.turn and not view.turn
    local pulse = lesson and (view.pulse or 1) or 0
    for way, a in pairs({ [1] = g.cw, [-1] = g.ccw }) do
        local glow, weight = lesson and (calm and 0.18 or 0.20 * pulse) or 0, nil
        -- Only just missed: it lights up once, to show where it is
        local since = view.nudge and view.nudge.way == way and (view.time or 0) - view.nudge.t or MISS_TIME
        if since < MISS_TIME then
            local k = calm and 1 or 1 - since / MISS_TIME
            glow, weight = math.max(glow, 0.30 * k), 1 + 0.15 * k
        end
        -- It gives a little when pressed, but stays under the finger while it is dragged
        local move = calm and 0 or 2 * pulse - (view.turn and 0 or 1.5 * push[way])
        local mine = used(view) == (way > 0 and "turn_cw" or "turn_ccw")
        Style.withAlpha(mine and 1 or others, function()
            TurnArrow.draw(g.x, g.y, g.r + move, g.r, a + turned, way, push[way], glow, weight)
        end)
    end
end

-- ── The marks on the frame ───────────────────────────────────────────────────

-- They grow a little with the square, but never so much that they reach into the next one
local function size(g) return math.max(1, math.min(1.45, g.cs / 44)) end

-- Runs fn with the origin in the middle of the piece and "up" towards the side at angle a
local function facing(g, a, fn)
    love.graphics.push()
    love.graphics.translate(g.x, g.y)
    love.graphics.rotate(a + math.pi / 2)
    fn()
    love.graphics.pop()
end

-- A side of an Orb. Where light goes in, the frame is closed by a bar; where it comes out, it
-- opens into a point. The beam itself is the shaft of that arrow.
local function drawSide(g, h, open, off, active)
    local wide, deep = 6.5 * size(g), 5.5 * size(g)
    local y = -g.h - off
    facing(g, h.a, function()
        W.marks({ open and { -wide, y, 0, y - deep, wide, y } or { -wide, y, wide, y } },
            math.max(open and 0 or 3, W.strokeWidth(g.cs)) + (active and 0.75 or 0), active and Style.white or W.IVORY)
    end)
end

-- The bolt of a Boost can go to the other side: two points across the piece, and on the other
-- side of the frame an empty seat where it would land
local function drawAcross(g, a, at, active)
    local y = -(at or g.h)
    local color = active and Style.white or W.IVORY
    facing(g, a, function()
        local seat, z = g.h, size(g)
        y = y - (at and 0 or 3 * z)              -- clear of the bolt itself
        Style.withAlpha(at and 1 or 0.55, function()
            W.marks({ { -6 * z, seat - 3 * z, -6 * z, seat + 1, 6 * z, seat + 1, 6 * z, seat - 3 * z } }, 2.5, color)
        end)
        -- Nearly gone while it passes over the piece, which should stay in sight
        local over = at and math.abs(at) < g.h / 3
        local press = active and not at and 2 or 0
        Style.withAlpha(over and 0.25 or 1, function()
            W.marks({ { -6 * z, y - 5 * z + press, 0, y - z + press, 6 * z, y - 5 * z + press },
                { -6 * z, y + z + press, 0, y + 5 * z + press, 6 * z, y + z + press } }, 2.5, color)
        end)
    end)
end

-- A color of a Source is a flat square: rings and lights are round
local function drawColor(view, h, on)
    local ch, r = h.id:sub(-1), Layout.SWATCH / 2
    local function square(mode, more, corner)
        love.graphics.rectangle(mode, h.x - r - more, h.y - r - more, (r + more) * 2, (r + more) * 2, corner, corner)
    end
    Style.color(Style.bg, 0.92)
    square("fill", on and 5 or 2, on and 10 or 7)
    Style.color(Style[ch])
    square("fill", 0, 5)
    if view.prefs and view.prefs.shapes then
        Style.color(Style.bg)
        Style.symbol(ch, h.x, h.y, 5)
    end
    if on then
        Style.color(W.IVORY)
        love.graphics.setLineWidth(2)
        square("line", 3, 8)
    end
end

local function drawHandles(view, g, cell, turned)
    local adjust, mine = view.adjust, used(view)
    for _, h in ipairs(g.handles) do
        local active = mine == h.id
        if UI.pointed(view, h.id) then                  -- a lesson or a note is about it
            Style.glowSpot(g.x + math.cos(h.a) * g.h, g.y + math.sin(h.a) * g.h, 26, Style.white, 0.15 + 0.35 * (view.pulse or 1))
            active = true
        end
        Style.withAlpha(mine == h.id and 1 or others, function()
            local face = h.id:match("^out_(%a)$")
            if face then
                local open = false
                for _, f in ipairs(cell.config.outputs) do open = open or f == face end
                drawSide(g, h, open, adjust and adjust.id == h.id and adjust.dx * math.cos(h.a) + adjust.dy * math.sin(h.a) or 0, active)
            elseif h.id == "bolt" then
                drawAcross(g, h.a + turned, adjust and adjust.at, active)
            else
                drawColor(view, h, (cell.config.color or "R") == h.id:sub(-1))
            end
        end)
    end
end

-- The piece itself stays marked; a line leads from it to a larger copy of it
local function drawCopy(view, g, s, cell)
    local cs, rim = view.cam.cs, Layout.COPY_RIM
    local px, py = view.cam.x + (s.x - 0.5) * cs, view.cam.y + (s.y - 0.5) * cs
    local dx, dy = g.x - px, g.y - py
    local d = math.max(1, math.sqrt(dx * dx + dy * dy))
    if d - rim > cs * 0.6 then
        W.marks({ { px + dx / d * cs * 0.6, py + dy / d * cs * 0.6, px + dx / d * (d - rim), py + dy / d * (d - rim) } }, 1.5, Style.silver, 0.9)
    end
    Style.color(Style.bg, 0.94)
    love.graphics.circle("fill", g.x, g.y, rim, 72)
    Style.color(Style.silver, 0.45)
    love.graphics.setLineWidth(1.5)
    love.graphics.circle("line", g.x, g.y, rim, 72)
    local a = not W.calm(view) and view.anims and view.anims[s.x .. "," .. s.y]
    Pieces.draw(cell.type, cell.config, g.x, g.y, Layout.COPY,
        { glass = cell.glass, angle = view.turn and view.turn.angle or a and a.angle or 0 })
    W.marks(W.corners(g.x, g.y, g.h, g.cs * 0.15), W.strokeWidth(g.cs))
end

function Grip.draw(view)
    local g, s = Layout.gripOf(view), view.selected
    local cell = g and s and view.grid:get(s.x, s.y)
    if not cell then return end
    local calm = W.calm(view)
    local t = math.min(1, shownT / (calm and COME_CALM or COME))
    local k = 1 - (1 - t) ^ 3
    if k <= 0 then return end
    local turned = view.turn and view.turn.total or 0
    Style.withAlpha(k, function()
        if g.copy then drawCopy(view, g, s, cell) end
        love.graphics.push()
        if not calm and k < 1 then
            local grow = 0.88 + 0.12 * k
            love.graphics.translate(g.x * (1 - grow), g.y * (1 - grow))
            love.graphics.scale(grow)
        end
        if g.cw then arrows(view, g, turned) end
        drawHandles(view, g, cell, turned)
        love.graphics.pop()
    end)
end

return Grip
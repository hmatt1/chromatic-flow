-- Draws the grip: the controls on and around the frame of a selected piece. Where they are, and
-- why, is in layout.lua; what they do is in the scene.
--
-- They lie over a running machine, which is the answer to whatever the player does with them.
-- So they are thin, never sit on another piece or a ring if it can be helped, and while one of them
-- is used the others step back. The machine itself is never dimmed.

local Style     = require "game.style"
local Pieces    = require "game.pieces"
local Layout    = require "game.layout"
local W         = require "game.widgets"
local TurnArrow = require "game.turn_arrow"

local Grip = {}

local PRESS_TIME, RELEASE_TIME, MISS_TIME = 0.065, 0.08, 0.20
local COME, COME_CALM = 0.08, 0.05              -- how long it takes to appear
local OTHERS, ASIDE, BACK = 0.32, 0.08, 0.10    -- how much of the rest stays while one part is used; seconds to there and back

local push = { [1] = 0, [-1] = 0 }              -- how far each arrow is pressed, 0 to 1
local shownKey, shownT = nil, 0                 -- the piece it is around, and for how long
local others = 1                                -- how visible everything is but the part being used

local function toward(v, target, dt, time)
    if v < target then return math.min(target, v + dt / time) end
    return math.max(target, v - dt / time)
end

-- The part under the finger: "turn_cw", "turn_ccw", or the id of a handle
local function used(view)
    if view.turn then return view.turn.way > 0 and "turn_cw" or "turn_ccw" end
    local s, p = view.selected, view.pressedCell            -- a tap on a Boost itself is one for its bolt
    if s and (view.pressed == "copy" or view.pressed == "cell" and p and p.x == s.x and p.y == s.y) then
        local cell = view.grid:get(s.x, s.y)
        if cell and cell.type == "BOOSTER" then return "bolt" end
    end
    return view.adjust and view.adjust.id or view.pressed or view.hand and view.hand.control or nil      -- or the hand that shows it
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

    local working = g ~= nil and (view.turn ~= nil or view.adjust ~= nil and view.adjust.id ~= nil)
    others = new and 1 or toward(others, working and OTHERS or 1, dt * (1 - OTHERS), calm and 1e-3 or working and ASIDE or BACK)
end

-- ── The arrows ───────────────────────────────────────────────────────────────

local function arrows(view, g, turned)
    local calm = W.calm(view)
    if view.turn then                                         -- the circle to follow
        Style.color(W.IVORY, 0.18)
        love.graphics.setLineWidth(1.5)
        love.graphics.circle("line", g.x, g.y, g.r, 64)
    end
    for way, a in pairs({ [1] = g.cw, [-1] = g.ccw }) do
        local glow, weight = 0, nil
        -- Only just missed: it lights up once, to show where it is
        local since = view.nudge and view.nudge.way == way and (view.time or 0) - view.nudge.t or MISS_TIME
        if since < MISS_TIME then
            local k = calm and 1 or 1 - since / MISS_TIME
            glow, weight = math.max(glow, 0.30 * k), 1 + 0.15 * k
        end
        -- It gives a little when pressed, but stays under the finger while it is dragged
        local move = (calm or view.turn) and 0 or -1.5 * push[way]
        local mine = used(view) == (way > 0 and "turn_cw" or "turn_ccw")
        Style.withAlpha(mine and 1 or others, function()
            TurnArrow.draw(g.x, g.y, g.r + move, g.r, a + turned, way, push[way], glow, weight)
        end)
    end
end

-- ── The marks on the frame ───────────────────────────────────────────────────

-- Runs fn with the origin in the middle of the piece and "up" towards the side at angle a
local function facing(g, a, fn)
    love.graphics.push()
    love.graphics.translate(g.x, g.y)
    love.graphics.rotate(a + math.pi / 2)
    fn()
    love.graphics.pop()
end

-- A side of an Orb. Where light goes in, the frame is closed by a bar; where it comes out, it
-- opens into a point. The beam itself is the shaft of that arrow. It gives a little under a finger.
local function drawSide(g, h, open, active)
    local wide, deep = h.w / 2, h.d / 2
    local y = -g.mark + (active and 2 or 0)
    facing(g, h.a, function()
        W.marks({ open and { -wide, y + deep, 0, y - deep, wide, y + deep } or { -wide, y, wide, y } },
            math.max(open and 0 or 3, W.strokeWidth(g.cs)) + (active and 0.75 or 0), active and Style.white or W.IVORY)
    end)
end

-- The bolt of a Boost can go to the other side: a point across the piece. Only while it is
-- dragged, and until it is across, there is an empty seat on the other side, where it would land
local function drawAcross(g, h, a, at, active)
    local wide, deep = h.w / 2, h.d / 2
    local y = -(at or g.mark) + (active and not at and 2 or 0)
    local color = active and Style.white or W.IVORY
    facing(g, a, function()
        if at and at > 0 then
            local seat = g.mark
            W.marks({ { -wide, seat - 5, -wide, seat + 2, wide, seat + 2, wide, seat - 5 } }, 2.5, color)
        end
        -- Nearly gone while it passes over the piece, which should stay in sight
        Style.withAlpha(at and math.abs(at) < g.h / 2 and 0.25 or 1, function()
            W.marks({ { -wide, y - deep, 0, y + deep, wide, y - deep } }, W.strokeWidth(g.cs) + (active and 0.75 or 0), color)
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
        Style.symbol(ch, h.x, h.y, 6)
    end
    if on then
        Style.color(W.IVORY)
        love.graphics.setLineWidth(2)
        square("line", 3, 8)
    end
end

local function drawHandles(view, g, cell, turned)
    local adjust, mine = view.adjust, used(view)
    -- A finger that goes over the colors is on the one the piece has now, not where it came down
    if adjust and cell.type == "SOURCE" then mine = "color_" .. cell.config.color end
    for _, h in ipairs(g.handles) do
        local active = mine == h.id
        Style.withAlpha(active and 1 or others, function()
            local face = h.id:match("^out_(%a)$")
            if face then
                local open = false
                for _, f in ipairs(cell.config.outputs) do open = open or f == face end
                drawSide(g, h, open, active)
            elseif h.id == "bolt" then
                drawAcross(g, h, h.a + turned, adjust and adjust.at, active)
            else
                drawColor(view, h, (cell.config.color or "R") == h.id:sub(-1))
            end
        end)
    end
end

-- The piece itself stays marked; a line leads from it to a larger copy of it, with the light that is in it
local function drawCopy(view, g, s, cell, lightAt)
    local cs, rim = view.cam.cs, g.rim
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
        { glass = cell.glass, angle = view.turn and view.turn.angle or a and a.angle or 0, light = lightAt(view, s.x, s.y),
          reach = g.h / Layout.COPY })              -- up to its frame, as if that was a window
    W.marks(W.corners(g.x, g.y, g.h, g.cs * 0.15), W.strokeWidth(g.cs))
end

-- lightAt(view, x, y): the light in a piece as Pieces.draw wants it, see renderer.lua
function Grip.draw(view, lightAt)
    local g, s = Layout.gripOf(view), view.selected
    local cell = g and s and view.grid:get(s.x, s.y)
    if not cell then return end
    local calm = W.calm(view)
    local t = math.min(1, shownT / (calm and COME_CALM or COME))
    local k = 1 - (1 - t) ^ 3
    if k <= 0 then return end
    local turned = view.turn and view.turn.total or 0
    Style.withAlpha(k, function()
        if g.copy then drawCopy(view, g, s, cell, lightAt) end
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
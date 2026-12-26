-- Draws the grip: the arrows and handles around a selected piece. Where they are, and why, is
-- in layout.lua; what they do is in the scene.

local Style     = require "game.chromatic.style"
local Pieces    = require "game.chromatic.pieces"
local Layout    = require "game.chromatic.layout"
local W         = require "game.chromatic.widgets"
local UI        = require "game.chromatic.ui"
local TurnArrow = require "game.chromatic.turn_arrow"

local Grip = {}

local PRESS_TIME, RELEASE_TIME, MISS_TIME = 0.065, 0.110, 0.28
local COME, COME_CALM = 0.14, 0.07              -- how long it takes to appear
local PLATE = { 0.027, 0.031, 0.051, 0.94 }

local push = { [1] = 0, [-1] = 0 }              -- how far each arrow is pressed, 0 to 1
local shownKey, shownT = nil, 0                 -- the piece it is around, and for how long

function Grip.update(view, dt)
    local calm = W.calm(view)
    for way in pairs(push) do
        local held = view.turn and view.turn.way == way or view.pressed == (way > 0 and "turn_cw" or "turn_ccw")
        local step = calm and 1 or dt / (held and PRESS_TIME or RELEASE_TIME)
        push[way] = math.max(0, math.min(1, push[way] + (held and step or -step)))
    end
    local g = Layout.gripOf(view)
    local key = g and view.selected.x .. "," .. view.selected.y .. (g.copy and "c" or "") or nil
    shownT = key ~= nil and key == shownKey and shownT + dt or 0
    shownKey = key
end

local function arrows(view, g, turned)
    local calm = W.calm(view)
    if view.turn then                                         -- the circle to follow
        Style.color(Style.white, 0.18)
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
        TurnArrow.draw(g.x, g.y, g.r + move, g.r, a + turned, way, push[way], glow, weight)
    end
end

local function plate(on)
    local r = Layout.HANDLE
    Style.color(Style.bg, 0.85)                 -- so that it stands out on white light too
    love.graphics.circle("fill", 0, 0, r + 2.75, 40)
    Style.color(on and Style.glyph or PLATE, on and 1 or PLATE[4])
    love.graphics.circle("fill", 0, 0, r, 40)
    Style.color(on and Style.glyph or Style.silver)
    love.graphics.setLineWidth(1.5)
    love.graphics.circle("line", 0, 0, r, 40)
end

-- A side of an Orb: a white disc with an arrow where light comes out, a dark one with a flat
-- edge where it goes in
local function drawSide(config, face)
    local on = false
    for _, f in ipairs(config.outputs) do on = on or f == face end
    local dx, dy = Style.dir(face)
    plate(on)
    if on then
        Style.color(Style.bg)
        love.graphics.setLineWidth(4)
        love.graphics.line(-dx * 9, -dy * 9, dx * 2, dy * 2)
        Style.arrow(dx * 11, dy * 11, dx, dy, 11, 8)
    else
        Style.color(Style.glyph)
        love.graphics.setLineWidth(4)
        love.graphics.line(-dy * 8.5, dx * 8.5, dy * 8.5, -dx * 8.5)
    end
end

local function drawColor(view, ch, on)
    Style.color(Style.bg, 0.94)
    love.graphics.circle("fill", 0, 0, on and 17 or 14, 40)
    Style.color(Style[ch])
    love.graphics.circle("fill", 0, 0, 12, 40)
    if view.prefs and view.prefs.shapes then
        Style.color(Style.bg)
        Style.symbol(ch, 0, 0, 5.5)
    end
    if on then
        Style.color(Style.white)
        love.graphics.setLineWidth(2.5)
        love.graphics.circle("line", 0, 0, 16, 40)
    end
end

local function drawHandles(view, g, cell, turned)
    local adjust = view.adjust
    for _, h in ipairs(g.handles) do
        local x, y = h.x, h.y
        if adjust and adjust.id == h.id then
            x, y = x + adjust.dx, y + adjust.dy
            if h.id == "bolt" then                  -- where it would go
                love.graphics.push()
                love.graphics.translate(g.x * 2 - h.x, g.y * 2 - h.y)
                Style.color(Style.silver, 0.45)
                love.graphics.setLineWidth(1.5)
                love.graphics.circle("line", 0, 0, Layout.HANDLE, 40)
                Pieces.bolt(0, 0, 82)
                love.graphics.pop()
            end
        elseif turned ~= 0 then                     -- the bolt goes round with its piece
            x, y = g.x + math.cos(h.a + turned) * g.reach, g.y + math.sin(h.a + turned) * g.reach
        end
        W.button({ id = h.id, x = x, y = y, w = 0, h = 0 }, function()
            local face, ch = h.id:match("^out_(%a)$"), h.id:match("^color_(%a)$")
            if face then drawSide(cell.config, face)
            elseif ch then drawColor(view, ch, (cell.config.color or "R") == ch)
            else
                plate(false)
                Style.color(Style.glyph)
                Pieces.bolt(0, 0, 90)
            end
            if UI.pointed(view, h.id) then
                local k = view.pulse or 1
                Style.color(Style.white, 0.20 + 0.80 * k)
                love.graphics.setLineWidth(2.5)
                love.graphics.circle("line", 0, 0, Layout.HANDLE + 3 + 2 * k, 40)
            end
        end)
    end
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
        if g.copy then
            -- The piece itself stays marked; a line leads from it to its copy
            local cs, rim = view.cam.cs, Layout.COPY_RIM
            local px, py = view.cam.x + (s.x - 0.5) * cs, view.cam.y + (s.y - 0.5) * cs
            local dx, dy = g.x - px, g.y - py
            local d = math.max(1, math.sqrt(dx * dx + dy * dy))
            for pass = 1, d - rim > cs * 0.6 and 2 or 0 do       -- dark first, to be seen on a beam
                Style.color(pass == 1 and Style.bg or Style.silver, 0.9)
                love.graphics.setLineWidth(pass == 1 and 3.5 or 1.5)
                love.graphics.line(px + dx / d * cs * 0.6, py + dy / d * cs * 0.6, px + dx / d * (d - rim), py + dy / d * (d - rim))
            end
            love.graphics.setLineWidth(1.5)
            Style.color(PLATE)
            love.graphics.circle("fill", g.x, g.y, rim, 72)
            Style.color(Style.silver, 0.45)
            love.graphics.circle("line", g.x, g.y, rim, 72)
            local a = not calm and view.anims and view.anims[s.x .. "," .. s.y]
            Pieces.draw(cell.type, cell.config, g.x, g.y, Layout.COPY,
                { glass = cell.glass, angle = view.turn and view.turn.angle or a and a.angle or 0 })
        end
        love.graphics.push()
        if not calm and k < 1 then
            local grow = 0.88 + 0.12 * k
            love.graphics.translate(g.x * (1 - grow), g.y * (1 - grow))
            love.graphics.scale(grow)
        end
        if g.cw and not view.adjust then arrows(view, g, turned) end
        if not view.turn or cell.type == "BOOSTER" then drawHandles(view, g, cell, turned) end
        love.graphics.pop()
    end)
end

return Grip
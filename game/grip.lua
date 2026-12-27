-- Draws the grip: the controls on and around the frame of a selected piece. Where they are, and
-- why, is in layout.lua; what they do is in the scene.
--
-- They lie over a running machine, which is the answer to whatever the player does with them.
-- So they are thin, and while one of them is used the others step back. What stands around the piece steps back as
-- well, as far as its controls go: Grip.dim. Light never does, wherever it runs: it is the answer.

local Style     = require "game.style"
local Layout    = require "game.layout"
local W         = require "game.widgets"
local TurnArrow = require "game.turn_arrow"

local Grip = {}

local PRESS_TIME, RELEASE_TIME, MISS_TIME = 0.065, 0.08, 0.20
local GIVE, GIVE_TIME = 0.06, 0.08              -- how far a mark gives when it is used, in cells, and for how long
local COME, COME_CALM = 0.08, 0.05              -- how long it takes to appear
local OTHERS, ASIDE, BACK = 0.32, 0.08, 0.10    -- how much of the rest stays while one part is used; seconds to there and back

local push = { [1] = 0, [-1] = 0 }              -- how far each arrow is pressed, 0 to 1
local shown, shownT = nil, 0                    -- the piece it is around, and for how long
local others = 1                                -- how visible everything is but the part being used

local function toward(v, target, dt, time)
    if v < target then return math.min(target, v + dt / time) end
    return math.max(target, v - dt / time)
end

-- The part under the finger: "turn_cw", "turn_ccw", or the id of a handle
local function used(view)
    if view.turn then return view.turn.way > 0 and "turn_cw" or "turn_ccw" end
    local s, p = view.selected, view.pressedCell            -- a tap on a Boost itself is one for its bolt
    if s and view.pressed == "cell" and p and p.x == s.x and p.y == s.y then
        local cell = view.grid:get(s.x, s.y)
        if cell and cell.type == "BOOSTER" then return "bolt" end
    end
    return view.adjust and view.adjust.id or view.pressed or view.hand and view.hand.control or nil      -- or the hand that shows it
end

-- ── What is around it ────────────────────────────────────────────────────────

local HALO_COME, HALO_GO, HALO_CALM = 0.08, 0.10, 0.05       -- seconds, or for both with reduced motion
local PIECES, RINGS, LINES = 0.28, 0.30, 0.25                -- how much stays of pieces and slabs, of rings without light, of the lines
local BEYOND, SOFT = 12, 1                                   -- points beyond the controls; and from there on back to normal, in cells

-- x, y: its middle, in squares. r: how far it goes, in points. k: how much of it there is, 0 to 1. Each on its way from
-- what it was (x0 and so on) to what it will be (x1), t being how far. own, was: the piece it is around, and the last one
local halo = { view = nil, grid = nil, own = nil, was = nil, x = 0, y = 0, r = 0, k = 0, x0 = 0, y0 = 0, r0 = 0, k0 = 0, x1 = 0, y1 = 0, r1 = 0, k1 = 0, t = 1 }

-- Nothing steps back while there is something else to look at
local function hinted(view)
    local l = view.level
    return l and (l.snippet or l.ways or l.goal or l.show or l.picture) and true or false
end

local function updateHalo(view, g, dt)
    local h, s = halo, view.selected
    if h.grid ~= view.grid then h.grid, h.own, h.was, h.k, h.k1, h.t = view.grid, nil, nil, 0, 0, 1 end
    h.view = view
    if not g or hinted(view) or view.won then s = nil end
    if h.own ~= s or s and h.k1 == 0 then
        if s then
            if h.k <= 0 then h.x, h.y, h.r, h.own = s.x, s.y, g.far + BEYOND, nil end          -- it glides only from one piece to another
            h.x1, h.y1 = s.x, s.y
            if h.own and (h.own.x ~= s.x or h.own.y ~= s.y) then h.was = h.own elseif not h.own then h.was = nil end
            h.own = s
        end
        if s or h.k1 ~= 0 then
            h.x0, h.y0, h.r0, h.k0, h.k1, h.t = h.x, h.y, h.r, h.k, s and 1 or 0, 0
        end
    end
    if s then h.r1 = g.far + BEYOND end
    if h.t < 1 then h.t = math.min(1, h.t + dt / (W.calm(view) and HALO_CALM or h.k1 > 0 and HALO_COME or HALO_GO)) end
    local e = 1 - (1 - h.t) ^ 3
    h.x, h.y, h.r, h.k = h.x0 + (h.x1 - h.x0) * e, h.y0 + (h.y1 - h.y0) * e, h.r0 + (h.r1 - h.r0) * e, h.k0 + (h.k1 - h.k0) * e
    h.e = e
    if h.t >= 1 then
        h.was = nil
        if h.k1 == 0 then h.own, h.k = nil, 0 end
    end
end

-- What is left at a distance from the middle, in points, of something of which least would be
local function left(h, d, cs, least)
    local q = 1 - math.max(0, math.min(1, (d - h.r) / (SOFT * cs)))
    return 1 - (1 - least) * h.k * q * q * (3 - 2 * q)
end

-- How much there is to see of a piece, or of a ring without light, in this square: 1 for all of it
function Grip.dim(view, x, y, ring)
    local h = halo
    if h.k <= 0 or h.view ~= view then return 1 end
    local cs = view.cam.cs
    local a = left(h, math.sqrt((x - h.x) ^ 2 + (y - h.y) ^ 2) * cs, cs, ring and RINGS or PIECES)
    -- The piece itself is there, and the one before goes as it comes
    if h.own and h.own.x == x and h.own.y == y then return h.was and h.k1 > 0 and a + (1 - a) * h.e or 1 end
    if h.was and h.was.x == x and h.was.y == y then return a + (1 - a) * (1 - h.e) end
    return a
end

-- The lines of the board, x0, y0 being its corner and w, h its size: pieces of a line where they fade, and long ones
-- everywhere else. line(from, to, alpha) draws one of them
local STEPS = 5
local function part(from, to, a, b, alpha, line)
    a, b = math.max(from, a), math.min(to, b)
    if b > a then line(a, b, alpha) end
end
local function faded(h, at, from, to, middle, across, cs, line)
    local d = math.abs(at - across)
    local far = h.r + SOFT * cs
    if d >= far then return line(from, to, 1) end
    local inner = d < h.r and math.sqrt(h.r * h.r - d * d) or 0
    local outer = math.sqrt(far * far - d * d)
    part(from, to, from, middle - outer, 1, line)
    part(from, to, middle + outer, to, 1, line)
    if inner > 0 then part(from, to, middle - inner, middle + inner, left(h, 0, cs, LINES), line) end
    for i = 0, STEPS - 1 do
        local a, b = inner + (outer - inner) * i / STEPS, inner + (outer - inner) * (i + 1) / STEPS
        local alpha = left(h, math.sqrt(d * d + ((a + b) / 2) ^ 2), cs, LINES)
        part(from, to, middle + a, middle + b, alpha, line)
        part(from, to, middle - b, middle - a, alpha, line)
    end
end
local lineAt = 0
local function upright(a, b, alpha) Style.color(Style.grid, Style.grid[4] * alpha); love.graphics.line(lineAt, a, lineAt, b) end
local function level(a, b, alpha) Style.color(Style.grid, Style.grid[4] * alpha); love.graphics.line(a, lineAt, b, lineAt) end
function Grip.lines(view, x0, y0, w, h)
    local cs, H = view.cam.cs, halo
    local on = H.k > 0 and H.view == view
    local mx, my = view.cam.x + (H.x - 0.5) * cs, view.cam.y + (H.y - 0.5) * cs
    for i = 1, math.floor(w / cs + 0.5) - 1 do
        lineAt = x0 + i * cs
        if on then faded(H, lineAt, y0, y0 + h, my, mx, cs, upright) else upright(y0, y0 + h, 1) end
    end
    for i = 1, math.floor(h / cs + 0.5) - 1 do
        lineAt = y0 + i * cs
        if on then faded(H, lineAt, x0, x0 + w, mx, my, cs, level) else level(x0, x0 + w, 1) end
    end
end

function Grip.update(view, dt)
    local calm = W.calm(view)
    for way in pairs(push) do
        local held = used(view) == (way > 0 and "turn_cw" or "turn_ccw")
        push[way] = toward(push[way], held and 1 or 0, dt, calm and 1e-3 or held and PRESS_TIME or RELEASE_TIME)
    end
    local g = Layout.gripOf(view)
    local s = view.selected
    local new = not g or not shown or s.x ~= shown.x or s.y ~= shown.y
    shownT = not new and shownT + dt or 0
    shown = g and s or nil
    updateHalo(view, g, dt)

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

-- What was just used gives a little and settles, by itself: the piece it belongs to stays as it is. 1 to 0
local function giving(view, id)
    local g, s = view.give, view.selected
    if not g or g.id ~= id or g.x ~= s.x or g.y ~= s.y or W.calm(view) then return 0 end
    local u = ((view.time or 0) - g.t) / GIVE_TIME
    return u >= 0 and u < 1 and (1 - u) ^ 3 * math.min(1, view.prefs and view.prefs.effects or 1) or 0
end
local function inwards(g, k) return math.min(3, GIVE * g.cs) * k end

-- Runs fn with the origin at (x, y) and "up" towards the side at angle a
local function facing(x, y, a, fn)
    love.graphics.push()
    love.graphics.translate(x, y)
    love.graphics.rotate(a + math.pi / 2)
    fn()
    love.graphics.pop()
end

-- A side of an Orb. Where light goes in, the frame is closed by a bar; where it comes out, it
-- opens into a point. The beam itself is the shaft of that arrow. It gives a little under a finger.
local function drawSide(g, h, open, active, give)
    local wide, deep = h.w / 2, h.d / 2
    local y = math.max(active and 2 or 0, inwards(g, give))
    facing(h.x, h.y, h.a, function()
        W.marks({ open and { -wide, y + deep, 0, y - deep, wide, y + deep } or { -wide, y, wide, y } },
            math.max(open and 0 or 3, W.strokeWidth(g.cs)) + (active and 0.75 or 0), active and Style.white or W.IVORY)
    end)
end

-- The bolt of a Boost can go to the other side: a point across the piece. Only while it is
-- dragged, and until it is across, there is an empty seat on the other side, where it would land
local function drawAcross(g, h, a, at, active, give)
    local wide, deep = h.w / 2, h.d / 2
    local ux, uy, hx, hy = math.cos(a), math.sin(a), h.x, h.y
    if a ~= h.a then hx, hy = g.x + ux * g.mark, g.y + uy * g.mark end          -- it goes round with the piece while that is turned
    local home = (hx - g.x) * ux + (hy - g.y) * uy
    local y = at and home - at or math.max(active and 2 or 0, inwards(g, give))         -- from where it rests towards the piece
    local color = active and Style.white or W.IVORY
    facing(hx, hy, a, function()
        if at and at > 0 then
            local seat = home - Layout.along(g, g.to, ux, uy)
            W.marks({ { -wide, seat - 5, -wide, seat + 2, wide, seat + 2, wide, seat - 5 } }, 2.5, color)
        end
        -- Nearly gone while it passes over the piece, which should stay in sight
        Style.withAlpha(at and math.abs(at) < g.h / 2 and 0.25 or 1, function()
            W.marks({ { -wide, y - deep, 0, y + deep, wide, y - deep } }, W.strokeWidth(g.cs) + (active and 0.75 or 0), color)
        end)
    end)
end

-- A color of a Source is a flat square: rings and lights are round
local function drawColor(view, h, on, give)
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
        square("line", 3 - 2 * give, 8)
    end
end

local function drawHandles(view, g, cell, turned)
    local adjust, mine = view.adjust, used(view)
    -- A finger that goes over the colors is on the one the piece has now, not where it came down
    if adjust and cell.type == "SOURCE" then mine = "color_" .. cell.config.color end
    for _, h in ipairs(g.handles) do
        local active = mine == h.id
        Style.withAlpha(active and 1 or others, function()
            local face, give = h.id:match("^out_(%a)$"), giving(view, h.id)
            if face then
                local open = false
                for _, f in ipairs(cell.config.outputs) do open = open or f == face end
                drawSide(g, h, open, active, give)
            elseif h.id == "bolt" then
                drawAcross(g, h, h.a + turned, adjust and adjust.at, active, give)
            else
                drawColor(view, h, (cell.config.color or "R") == h.id:sub(-1), give)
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
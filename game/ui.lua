-- Everything around the board: the bar on top, the tray (or the place to drop a piece), the line above
-- it for hints and the way on, and the turn-your-phone screen. The menus are in home.lua, the glass
-- that asks is in modal.lua.
--
-- Words are for what a player asks for: hints and menus. The board speaks for itself, so by
-- default there are none. If something seems to need a sentence, first try to show it.

local Style   = require "game.style"
local Pieces  = require "game.pieces"
local Layout  = require "game.layout"
local Coach   = require "game.coach"
local Levels  = require "game.level_book"
local Modal   = require "game.modal"
local W       = require "game.widgets"

local UI = {}

local NOTE_TIME = 4                                   -- how long a note stays
local POINT_DELAY, TALK_DELAY = 1.5, 4.5              -- how long a lesson waits before it points, and before it speaks
local DEMO_START, DEMO_EVERY, DEMOS = 2, 4, 2         -- the piece that lifts out of the tray, before the words take over
local PIECE, FREE_PIECE = 44, 52                      -- size of a piece in the tray, with a number under it and without

local dockMode, dockT = "tray", 1     -- dockT goes 0 -> 1 after the dock changes
local nextT = 0                       -- and nextT once the level is solved
local demoT = 0
local lesson, lessonT, pulse = nil, 0, 1    -- what coach.lua has to teach now, since when, and how bright its outlines are

function UI.reset()
    dockMode, dockT, nextT = "tray", 1, 0
    W.reset()
    demoT = 0
    lesson, lessonT = nil, 0
end

local calm, button, twoLines = W.calm, W.button, W.twoLines

-- Shows how to move a piece, before the first one ever placed: the piece in the first slot
local function demoMove(view)
    if view.selected or not view.known or view.known.place or next(view.grid.cells) and not view.level then return nil end
    local kind = view.layout.tray[1].type
    return (not view.level or (view.level.left[kind] or 0) > 0) and kind or nil
end

function UI.update(view, dt)
    local mode, step = view.drag and "drag" or "tray", dt / Layout.fade(view, true)
    if mode ~= dockMode then dockMode, dockT = mode, 0 end
    dockT = math.min(1, dockT + step)
    W.update(view, dt)
    if view.layout.turned then return end
    Modal.update(view, dt)
    if view.screen then return end

    if view.note and view.time - view.note.t >= NOTE_TIME then view.note = nil end
    nextT = not view.won and 0 or view.won.quiet and 1 or math.min(1, nextT + dt / Layout.fade(view))
    demoT = demoMove(view) and not view.drag and not view.armed and not view.modal and demoT + dt or 0

    local now = Coach.next(view)
    if (now and now.key) ~= (lesson and lesson.key) then lessonT = 0 end
    lesson = now
    lessonT = lessonT + dt
    -- Two gentle pulses, then a steady outline
    pulse = calm(view) and 1 or lessonT - POINT_DELAY < 1.7 and 0.5 - 0.5 * math.cos((lessonT - POINT_DELAY) / 0.85 * 2 * math.pi) or 0.65
    view.lesson = lesson and lessonT > POINT_DELAY and lesson or nil
    view.pulse = pulse
end

-- Is a button being pointed at, by a lesson or by a note?
function UI.pointed(view, id)
    if view.lesson and view.lesson.buttons and view.lesson.buttons[id] then return true end
    local n = view.note
    return n and n.buttons and n.buttons[id] and (view.time or 0) - n.t < 1.2 or false
end

-- ── Goals the rings can't show ───────────────────────────────────────────────

-- A stopwatch: flashes that have to come within some seconds. left: 0 to 1 of the time
local function drawStopwatch(x, y, left, color, still)
    Style.color(color)
    love.graphics.setLineWidth(1.6)
    love.graphics.circle("line", x, y + 1, 8, 24)
    love.graphics.line(x - 2.5, y - 10, x + 2.5, y - 10)
    love.graphics.line(x, y - 10, x, y - 7)
    love.graphics.line(x, y + 1, x, y - 4)
    if left < 1 and not still then
        love.graphics.setLineWidth(3)
        love.graphics.arc("line", "open", x, y + 1, 11.5, -math.pi / 2, -math.pi / 2 + 2 * math.pi * left, 32)
    end
end

local function drawCheck(x, y, s, color)
    Style.color(color)
    love.graphics.setLineWidth(s * 0.14)
    love.graphics.line(x - s * 0.34, y + s * 0.02, x - s * 0.08, y + s * 0.28, x + s * 0.36, y - s * 0.26)
end

-- Next to the level's number: what is asked for besides lighting the rings. Ends at x
local function drawExtraGoal(view, x, y)
    local goals = view.goals
    for _, ring in ipairs(view.grid:getHoles()) do
        if ring.within and goals then
            local first, n = goals.times[ring][1], goals:count(ring)
            local left = first and math.max(0, ring.within - (goals.clock - first)) or ring.within
            if n >= ring.flashes then return drawCheck(x - 10, y, 18, Style.glyph) end
            local color, str = first and left < 3 and Style.warn or Style.silver, math.ceil(left) .. "s"
            local f = Style.font(15)
            drawStopwatch(x - (f and f:getWidth(str) or 0) - 16, y, left / ring.within, color, calm(view))
            Style.color(color)
            return Style.textR(str, x, y, 15)
        end
    end
end

local function bar(r, name, on)
    local x, y = r.x + r.w / 2, r.y + r.h / 2
    W.touched(r.id, x, y, 20)
    Style.color(on and Style.silver or Style.tile_hi)
    Style.icon(name, x, y, 24)
end

-- The number of a level stands in a ring that waits for its light, and gets it when it is solved
local function drawHud(view)
    local L, l = view.layout, view.level
    local cx, y = L.sw / 2, Layout.HUD_H / 2
    W.touched("home", L.home.x + 24, y, 20)
    W.chevron(L.home.x + 24, y, -1, Style.glyph, 1.23)
    bar(L.reset, l and "reset" or "delete", view.canReset)
    if not l then
        Style.color(Style.glyph)
        return Style.caps("SANDBOX", cx, y)
    end
    bar(L.hint, "hint", not view.won)
    if view.won then W.ring(cx, y, 18, W.lightOf(l.def)) else W.gate(cx, y, 18, Style.silver) end
    Style.color(Style.glyph)
    Style.textC(tostring(l.number), cx, y, 17)
    drawExtraGoal(view, cx - 28, y)
end

-- An outline around a button that is being pointed at
local function pointAt(view, id, w, h, radius)
    if not UI.pointed(view, id) then return end
    Style.color(Style.white, 0.20 + 0.80 * pulse)
    love.graphics.setLineWidth(2.5)
    local grow = 1 + 2 * pulse
    love.graphics.rectangle("line", -w / 2 - grow, -h / 2 - grow, w + grow * 2, h + grow * 2, radius, radius)
end

-- ── The line above the tray ──────────────────────────────────────────────────

-- Where something w x h goes. In the sandbox that is over the board, so it gets a dark ground there
local function place(view, w, h)
    local L = view.layout
    local x, y = (L.sw - w) / 2, L.dock.y - h - (L.strip and math.max(3, (L.strip.h - h) / 2) or 8)
    if not L.strip then
        Style.color(Style.bg, 0.88)
        love.graphics.rectangle("fill", x, y, w, h)
    end
    return x, y
end

-- The words to show, if any
local function words(view)
    local l, n = view.level, view.note
    if n and n.text then return n.text end
    if l and l.text and l.asked > 1 then return l.text end
    local delay = TALK_DELAY
    if demoMove(view) and not calm(view) then delay = DEMO_START + DEMO_EVERY * DEMOS - 1 end
    if lesson and lesson.text and lessonT > delay then
        local shown = false                     -- a hint is showing a piece: that is what to look at now
        for _, p in ipairs(l and l.shown or {}) do shown = shown or not p.done end
        if not shown and not (l and l.text) then return lesson.text end
    end
    if l and l.text then return l.text end
    if view.armed and view.known and not view.known.place then return "Tap a square." end
end

local function drawLine(view)
    if view.drag or view.won and Layout.nextOf(view) then return end
    local l, L = view.level, view.layout
    if l and l.picture and not (view.note and view.note.text) then                     -- a piece as it is, and as it should be
        local x, y = place(view, 146, 50)
        local from, to = l.picture.from, l.picture.to
        Pieces.draw(from.type, from.config, x + 35, y + 25, 38, { alpha = 0.55 })
        W.chevron(x + 72, y + 25, 1, Style.silver)
        Pieces.draw(to.type, to.config, x + 111, y + 25, 38)
        return
    end
    local str = words(view)
    if not str then return end
    local size, lines, lineH = Style.fitSize(str, 15, L.sw - 64), 1, 0
    local f = Style.font(size)
    if not f then return end
    local w, h = f:getWidth(str) + 32, 36
    if w > L.sw - 24 or size < 14 or str:find("\n") then
        w = math.min(L.sw - 24, 330)
        size, lines, lineH = twoLines(str, 15, w - 28)
        h = lines * lineH + 10
    end
    local x, y = place(view, w, h)
    Style.color(Style.glyph)
    if lines > 1 then Style.textWrap(str, x + 14, y + 5, w - 28, size)
    else Style.textC(str, L.sw / 2, y + h / 2, size) end
end

-- Shows that pieces can be dragged: the first one lifts out of the tray under a fingertip and
-- is gone before it gets anywhere. Where to put it is for the player to find out.
local function drawDemo(view)
    local kind = demoMove(view)
    if not kind or demoT < DEMO_START or view.pressed then return end
    local l = view.level       -- once there are words, they have that place
    if l and (l.text or demoT > (calm(view) and TALK_DELAY or DEMO_START + DEMO_EVERY * DEMOS - 1.5)) then return end
    local slot = view.layout.tray[1]
    local x, y0 = slot.x + slot.w / 2, slot.y + slot.h / 2
    if calm(view) then
        Style.color(Style.white, 0.8)
        love.graphics.setLineWidth(2.5)
        love.graphics.line(x, slot.y - 10, x, slot.y - 40)
        Style.arrow(x, slot.y - 52, 0, -1, 14, 9)
        return
    end
    local t = (demoT - DEMO_START) % DEMO_EVERY
    local move = math.max(0, math.min(1, (t - 0.3) / 0.9))
    move = move * move * (3 - 2 * move)
    local a = math.min(1, t / 0.2) * math.min(1, math.max(0, (1.6 - t) / 0.4))
    if a <= 0 then return end
    local y = y0 - 92 * move
    Pieces.draw(kind, view.configs[kind], x, y - 24 * move, 46, { alpha = a * 0.9 })
    Style.color(Style.white, 0.20 * a)
    love.graphics.circle("fill", x, y + 14, 20)
    Style.color(Style.white, 0.75 * a)
    love.graphics.setLineWidth(2)
    love.graphics.circle("line", x, y + 14, 20)
end

-- ── Dock ─────────────────────────────────────────────────────────────────────

-- A piece of a level that was let go over the tray goes back to its slot. How much of its way is
-- left, 1 to 0, or nil if there is none on its way.
local RETURN_TIME = 0.10
local function returning(view)
    local g = view.level and view.gone
    local k = g and ((view.time or 0) - g.t) / RETURN_TIME
    if not k or k >= 1 or calm(view) or view.prefs and view.prefs.effects == 0 then return nil end
    return (1 - k) ^ 3
end

-- size: how large it was in the hand, over the tray
function UI.drawReturn(view, size)
    local k, g = returning(view), view.gone
    if not k then return end
    for _, r in ipairs(view.layout.tray) do
        if r.type == g.type then
            local x, y = r.x + r.w / 2, r.y + r.h / 2
            Pieces.draw(g.type, g.config, x + (g.x - x) * k, y + (g.y - y) * k, PIECE + (size - PIECE) * k, { glass = g.glass })
        end
    end
end

local function drawTray(view)
    local l, back = view.level, returning(view)
    for _, r in ipairs(view.layout.tray) do
        local left = l and (l.left[r.type] or 0)
        local empty = left == 0 or left == 1 and back and view.gone.type == r.type       -- or it isn't there yet
        local x, y, size = r.x + r.w / 2, r.y + r.h / 2, math.min(l and PIECE or FREE_PIECE, r.w * 0.9)
        button(r, function()
            pointAt(view, r.id, 60, 60, 14)
            Pieces.draw(r.type, view.configs[r.type], 0, 0, size, { alpha = empty and 0.25 or 1 })
        end)
        if view.armed == r.type then          -- as on the board: this is what the next tap is about
            Style.color(Style.glyph)
            love.graphics.setLineWidth(2)
            for _, c in ipairs(W.corners(x, y, size / 2 + 5, 8)) do love.graphics.line(c) end
        end
        if l then                             -- how many are left
            Style.color(left == 0 and Style.mute or Style.glyph)
            Style.textC(tostring(left), x, y + 37, 14, "bold")
        end
    end
end

-- The rings of a finished chapter light up one after the other, and once they all are, they
-- glow a little more together. All of it takes 0.4 s. How much more, t seconds after the first began
local RING_EVERY, RING_FILL = 0.02, 0.08
local GLOW_MORE, GLOW_RISE, GLOW_SETTLE = 0.45, 0.04, 0.10
local function glowMore(view, t)
    t = t - (Levels.PER_CHAPTER - 1) * RING_EVERY - RING_FILL
    if calm(view) or t <= 0 or t >= GLOW_RISE + GLOW_SETTLE then return 0 end
    local k = t < GLOW_RISE and 1 - (1 - t / GLOW_RISE) ^ 3 or (1 - (t - GLOW_RISE) / GLOW_SETTLE) ^ 2
    return GLOW_MORE * k * (view.prefs and view.prefs.effects or 1)
end

-- Solved: how far the chapter is, and the way on, an arrow into the ring of the next level. It is there
-- with the last ring that lights up, only its arrow still flies. The board and the tray stay as they are, so players can enjoy what they made and go on building.
-- For the last level of a chapter its ten rings light up, one after the other.
local function drawNext(view)
    local r = Layout.nextOf(view)
    if not r then return end
    local n, solved, p, count = view.level.number, view.solved, view.layout.progress, 0
    for _, level in ipairs(Levels.LIST) do if solved[level.id] then count = count + 1 end end
    local on, y = Levels.after(n, solved), r.y + r.h / 2

    local chapter = view.won.chapter
    if n == #Levels.LIST or count == #Levels.LIST then
        Style.color(Style.glyph)
        Style.textL(count .. " / " .. #Levels.LIST, p.x + 2, y, 18, "bold")
    elseif chapter then
        view.won.t = view.won.t or view.time
        local t = view.time - view.won.t
        local more, step = glowMore(view, t), math.min(18, (p.w - 11) / (Levels.PER_CHAPTER - 1))
        for i = 1, Levels.PER_CHAPTER do
            local c = W.lightOf(Levels.LIST[(chapter - 1) * Levels.PER_CHAPTER + i])
            local lit = calm(view) and 1 or math.max(0, math.min(1, (t - (i - 1) * RING_EVERY) / RING_FILL))
            local x = p.x + (i - 1) * step
            Style.color(c, 0.30)
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("line", x, y, 5.5, 24)
            Style.glowSpot(x, y, 11, c, 0.38 * lit + more)
            Style.color(c, lit)
            love.graphics.setLineWidth(2.5)
            love.graphics.circle("line", x, y, 5.5, 24)
        end
    else
        W.ring(p.x + 12, y, 12, W.lightOf(view.level.def))
        Style.color(Style.silver)
        Style.textL(Levels.solvedIn(Levels.chapterOf(n), solved) .. " / " .. Levels.PER_CHAPTER, p.x + 38, y, 15)
    end

    local x = r.x + r.w / 2
    W.touched("next", x + (on and 0 or 5), y, 60, 21)
    Style.color(Style.glyph)
    Style.textC(on and "Next" or "Levels", x - 22, y, 24, "italic")
    if on then
        local grow = calm(view) and 1 or 1 - (1 - Layout.ease(nextT)) * (view.prefs and view.prefs.effects or 1)
        W.gate(x + 32, y, 18, Style.glyph)
        Style.arrow(x + 9 + 10 * grow, y, 1, 0, 10 * grow, 5 * grow)
        Style.textC(tostring(Levels.number(on)), x + 32, y, 16, "bold")
    else W.chevron(x + 32, y, 1) end
end

local function drawDropZone(view)
    local L, d = view.layout, view.drag
    if not d then return end
    local existing = d.from ~= nil
    local hot = d.overTrash
    local x, y, w, h = L.margin + 12, L.dock.y + 8, L.sw - L.margin * 2 - 24, L.dock.h - 16
    local c = existing and Style.danger or Style.mute
    if hot then
        Style.color(c, 0.22)
        love.graphics.rectangle("fill", x, y, w, h)
    end
    Style.color(c)
    love.graphics.setLineWidth(hot and 3 or 2)
    for _, l in ipairs(W.frame(x + w / 2, y + h / 2, w / 2, h / 2, 14)) do love.graphics.line(l) end
    local cx, cy = L.sw / 2, y + h / 2
    if existing then Style.icon("delete", cx, cy, 38)
    else                                       -- a new one, not wanted after all
        love.graphics.setLineWidth(3)
        love.graphics.line(cx - 10, cy - 10, cx + 10, cy + 10)
        love.graphics.line(cx - 10, cy + 10, cx + 10, cy - 10)
    end
end

local function drawDock(view)
    local mode = view.drag and "drag" or "tray"         -- from the live view, so it can't lag a frame behind input
    local previous = Style.fade(mode == dockMode and Layout.ease(dockT) or 0)
    if mode == "drag" then drawDropZone(view) else drawTray(view) end
    Style.unfade(previous)
end

local function drawTurn(view)
    local L = view.layout
    W.background(L, 0.96)
    Style.color(Style.glyph)
    Style.icon("turn", L.sw / 2, L.sh / 2 - 24, 48)
    Style.textC("Turn your phone upright.", L.sw / 2, L.sh / 2 + 30, 17)
end

-- ── Entry points ─────────────────────────────────────────────────────────────

function UI.draw(view)
    if view.screen then return end            -- a menu is coming up: two headings at once can't be read
    drawHud(view)
    drawLine(view)
    drawNext(view)
    drawDock(view)
    if not view.modal then drawDemo(view) end
end

function UI.drawOverlay(view)
    if view.layout.turned then drawTurn(view) else Modal.draw(view) end
end

return UI

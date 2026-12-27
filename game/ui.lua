-- Everything around the board: the bar on top, the tray, the line above it for hints and the way on, and
-- the turn-your-phone screen. The menus are in home.lua, the glass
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
local Snippets = require "game.snippets"
local W       = require "game.widgets"

local UI = {}

local NOTE_TIME = 3                                   -- how long a note stays
local POINT_DELAY, TALK_DELAY = 0.8, 4.5              -- how long a lesson waits before it points, and before it speaks
local DEMO_START, DEMO_EVERY, DEMOS = 1, 3, 2         -- the piece that lifts out of the tray, before the words take over
local PIECE, FREE_PIECE = 44, 52                      -- size of a piece in the tray of a level, and in the sandbox
local TURN_OVER = 2                                   -- both machines that remember have turned over after 1.6 s

local nextT = 0                       -- goes 0 -> 1 once the level is solved
local demoT = 0
local gesture = nil                   -- what a hand shows on the board, see snippets.lua: { key, cells, buttons, since }
local lesson, lessonT, pulse = nil, 0, 1    -- what coach.lua has to teach now, since when, and how bright its outlines are

function UI.reset()
    nextT = 0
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

-- What there is to show now, instead of words: a note, what goes with a hint, or a lesson
local function toShow(view)
    local n, l = view.note, view.level
    if view.drag or view.pressed or view.modal or view.won or l and l.snippet then return nil end
    if n and n.text == "Remove the marked pieces." then return { key = "back", cells = n.cells } end
    if n and n.text == "Let it run." then return { key = "wait" } end
    local p = l and l.text and l.shown[1]
    for _, one in ipairs(p and l.shown or {}) do if not one.done then p = one end end
    if p and l.text == "Make room here." then return { key = "move", cells = { [p.x .. "," .. p.y] = true } } end
    if p and l.text == "Wait for the color to change, then lift it." then
        p.since = p.since or view.time               -- until the machine has turned over, there is that to see
        if view.time - p.since < TURN_OVER then return nil end
        return { key = "back", cells = { [p.x .. "," .. p.y] = true } }
    end
    if view.armed and l and view.known and not view.known.place then return { key = "armed" } end
    if lesson and lessonT > (lesson.key:find("^place_") and DEMO_START or TALK_DELAY) then return lesson end
end

function UI.update(view, dt)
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
    -- Two quick pulses, and once more to stay
    local t = lessonT - POINT_DELAY
    pulse = calm(view) and 1 or t < 1 and 0.5 - 0.5 * math.cos(t / 0.5 * 2 * math.pi) or 0.65 * math.min(1, (t - 1) / 0.16)
    view.lesson = lesson and lessonT > POINT_DELAY and lesson or nil
    view.pulse = pulse
    if Snippets.on then
        if view.pressed or view.drag then lessonT = 0 end
        local g = toShow(view)
        if not g then gesture = nil
        elseif not gesture or gesture.key ~= g.key then gesture = { key = g.key, since = view.time } end
        if gesture then gesture.cells, gesture.buttons = g.cells, g.buttons end
        if gesture then view.lesson = nil end                -- one thing at a time
        if view.level and view.level.snippet then view.level.snippet:update(dt) end
    end
end

-- The hand that shows something on the board, over everything there
function UI.drawGesture(view)
    if Snippets.on and gesture and not view.screen then Snippets.gesture(view, gesture, gesture.since) end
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

-- Only there while there is something for it to do
local function bar(r, name, on)
    if not on then return end
    local x, y = r.x + r.w / 2, r.y + r.h / 2
    W.touched(r.id, x, y, 20)
    Style.color(Style.silver)
    Style.icon(name, x, y, 24)
end

-- The number of a level stands in a ring that waits for its light, and gets it when it is solved
local function drawHud(view)
    local L, l = view.layout, view.level
    local cx, y = L.sw / 2, Layout.HUD_H / 2
    W.touched("home", L.home.x + 24, y, 20)
    W.chevron(L.home.x + 24, y, -1, Style.glyph, 1.23)
    bar(L.reset, l and "reset" or "delete", view.canReset)
    if not l then return end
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
    if Snippets.on then return nil end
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
    if not kind or demoT < DEMO_START or view.pressed or Snippets.on then return end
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

-- What is used up is on the board, so it isn't here. Its place stays free, or the others would
-- move under the finger.
local function drawTray(view)
    local l, back = view.level, returning(view)
    for _, r in ipairs(view.layout.tray) do
        local left = l and (l.left[r.type] or 0)
        local empty = left == 0 or left == 1 and back and view.gone.type == r.type       -- or it isn't there yet
        local x, y, size = r.x + r.w / 2, r.y + r.h / 2, math.min(l and PIECE or FREE_PIECE, r.w * 0.9)
        if not empty then
            button(r, function()
                pointAt(view, r.id, 60, 60, 14)
                Pieces.draw(r.type, view.configs[r.type], 0, 0, size)
            end)
        end
        -- As on the board: this is what the next tap is about. And the piece in hand belongs here: let go
        -- over the tray, it is off the board
        local home = view.drag and view.drag.type == r.type
        if view.armed == r.type or home then
            Style.color(home and not view.drag.overTrash and Style.mute or Style.glyph)
            love.graphics.setLineWidth(2)
            for _, c in ipairs(W.corners(x, y, size / 2 + 5, 8)) do love.graphics.line(c) end
        end
        if l and left > 1 then                -- how many there are, if that can't be seen
            Style.color(Style.glyph)
            Style.textC(tostring(left), x, y + 37, 14, "bold")
        end
    end
end

-- The rings of a finished chapter light up one after the other, and once they all are, they
-- glow a little more together. All of it takes 0.4 s. How much more, t seconds after the first began
local RING_EVERY, RING_FILL = 0.02, 0.08
local GLOW_MORE, GLOW_RISE, GLOW_SETTLE = 0.45, 0.04, 0.10
-- How long ago the first of them began, and how much of its light the i-th has by now
local sinceChapter = 0
local function lightAt(i) return math.max(0, math.min(1, (sinceChapter - (i - 1) * RING_EVERY) / RING_FILL)) end
local function glowMore(view, t)
    t = t - (Levels.PER_CHAPTER - 1) * RING_EVERY - RING_FILL
    if calm(view) or t <= 0 or t >= GLOW_RISE + GLOW_SETTLE then return 0 end
    local k = t < GLOW_RISE and 1 - (1 - t / GLOW_RISE) ^ 3 or (1 - (t - GLOW_RISE) / GLOW_SETTLE) ^ 2
    return GLOW_MORE * k * (view.prefs and view.prefs.effects or 1)
end

-- Solved: the way on, an arrow into the ring of the next level. It is there with the last ring that lights
-- up, only its arrow still flies. The board and the tray stay as they are, so players can enjoy what they
-- made and go on building. For the last level of a chapter its ten rings light up, one after the other. If
-- nothing comes next, the way on is the door to the levels.
local function drawNext(view)
    local r = Layout.nextOf(view)
    if not r then return end
    local n, solved, p = view.level.number, view.solved, view.layout.progress
    local on, y = Levels.after(n, solved), r.y + r.h / 2

    local chapter = view.won.chapter
    if chapter then
        view.won.t = view.won.t or view.time
        sinceChapter = calm(view) and 60 or view.time - view.won.t
    end
    if chapter and on then
        local more, step = glowMore(view, sinceChapter), math.min(18, (p.w - 11) / (Levels.PER_CHAPTER - 1))
        for i = 1, Levels.PER_CHAPTER do
            local c = W.lightOf(Levels.LIST[(chapter - 1) * Levels.PER_CHAPTER + i])
            local lit = lightAt(i)
            local x = p.x + (i - 1) * step
            Style.color(c, 0.30)
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("line", x, y, 5.5, 24)
            Style.glowSpot(x, y, 11, c, 0.38 * lit + more)
            Style.color(c, lit)
            love.graphics.setLineWidth(2.5)
            love.graphics.circle("line", x, y, 5.5, 24)
        end
    end

    local x = r.x + r.w / 2
    if on then
        local k = calm(view) and 1 or 1 - (1 - Layout.ease(nextT)) * (view.prefs and view.prefs.effects or 1)
        W.way("next", x, y, 20, Levels.number(on), nil, k)
    else W.levels("next", x, y, 19, Levels.chapterOf(n), solved, chapter and lightAt) end
end

local function drawTurn(view)
    local L = view.layout
    W.background(L, 0.96)
    Style.color(Style.glyph)
    if Snippets.on then return Snippets.drawPhone(L.sw / 2, L.sh / 2, love.timer.getTime(), calm(view)) end
    Style.icon("turn", L.sw / 2, L.sh / 2 - 24, 48)
    Style.textC("Turn your phone upright.", L.sw / 2, L.sh / 2 + 30, 17)
end

-- ── Entry points ─────────────────────────────────────────────────────────────

function UI.draw(view)
    if view.screen then return end            -- a menu is coming up: two headings at once can't be read
    drawHud(view)
    drawLine(view)
    drawNext(view)
    if view.level and view.level.snippet then          -- in the place of the tray, so that the board stays in sight
        local L = view.layout
        view.level.snippet:draw(view.prefs, { x = 8, y = L.strip.y + 6, w = L.sw - 16, h = L.strip.h + L.dock.h - 10 })
    else drawTray(view) end
    if not view.modal then drawDemo(view) end
end

function UI.drawOverlay(view)
    if view.layout.turned then drawTurn(view) else Modal.draw(view) end
end

return UI

-- Everything around the board: the bar on top, the tray, what is above it for hints and the way on, and
-- the turn-your-phone screen. The menus are in home.lua, the glass that asks is in modal.lua.
--
-- There is nothing to read here. What players need to know is shown, by snippets.lua: a hint is a small
-- machine in the place of the tray, a lesson a hand on the board.

local Style   = require "game.style"
local Pieces  = require "game.pieces"
local Layout  = require "game.layout"
local Coach   = require "game.coach"
local Levels  = require "game.level_book"
local Modal   = require "game.modal"
local Snippets = require "game.snippets"
local W       = require "game.widgets"

local UI = {}

local NOTE_TIME = 1.2                                 -- how long both sides of an Orb stay marked that changed together
local POINT_DELAY, HAND_DELAY = 0.8, 4.5              -- how long a lesson waits before it points, and before a hand shows it
local FIRST_DELAY = 1                                 -- the very first one is what everything else needs: no waiting there
local LOOK_AGAIN = 0.25                               -- seconds until the coach has another look, if nothing was changed
local PIECE, FREE_PIECE = 44, 52                      -- size of a piece in the tray of a level, and in the sandbox

local nextT = 0                       -- goes 0 -> 1 once the level is solved
local gesture = nil                   -- what a hand shows on the board, see snippets.lua
local lesson, lessonT, pulse = nil, 0, 1    -- what coach.lua has to teach now, since when, and how bright its outlines are
local seen = { t = 0 }                -- the board as it was when the coach looked at it last, and how long ago

function UI.reset()
    nextT = 0
    W.reset()
    gesture, lesson, lessonT, seen.grid = nil, nil, 0, nil
end

local calm, button = W.calm, W.button

local function busy(view)
    return view.drag or view.turn or view.adjust or view.modal or view.won or view.armed
end

local function sameSet(a, b)
    if not a or not b then return a == b end
    for k, v in pairs(a) do if v and not b[k] then return false end end
    for k, v in pairs(b) do if v and not a[k] then return false end end
    return true
end

-- In the sandbox there is only the very first lesson
local FREE = { key = "place_SOURCE", hand = true, first = true }

-- Asks the coach, but only when something has changed, or now and then because light and glass do by themselves
local function teach(view, dt)
    seen.t = seen.t + dt
    local s, left, stop = view.selected, view.level and view.level.left, busy(view) and true or false
    if seen.grid ~= view.grid or seen.left ~= left or seen.s ~= s or seen.stop ~= stop or seen.t >= LOOK_AGAIN then
        seen.grid, seen.left, seen.s, seen.stop, seen.t = view.grid, left, s, stop, 0
        local now = not stop and Coach.next(view) or nil
        if not view.level and not stop and view.known and not view.known.place and not next(view.grid.cells) then now = FREE end
        -- The same lesson about the same things goes on
        if not (now and lesson and now.key == lesson.key and sameSet(now.buttons, lesson.buttons) and sameSet(now.cells, lesson.cells)) then
            if (now and now.key) ~= (lesson and lesson.key) then lessonT = 0 end
            lesson = now
        end
    end
    lessonT = lessonT + dt
end

-- What a hand shows now: what goes with a hint, or a lesson. It is gone with the first touch
local ARMED = { key = "armed" }
local function toShow(view)
    local l = view.level
    if view.touching or view.modal or view.won or l and l.snippet then return nil end
    if l and l.show then return view.time >= l.show.at and l.show or nil end
    if view.armed then return view.known and not view.known.place and ARMED or nil end
    if l and l.goal and not l.picture or not lesson or not lesson.hand then return nil end          -- a hint shows a square: that is what to look at
    return lessonT > (lesson.first and FIRST_DELAY or HAND_DELAY) and lesson or nil
end

function UI.update(view, dt)
    W.update(view, dt)
    if view.layout.turned then return end
    Modal.update(view, dt)
    if view.screen then return end

    if view.note and view.time - view.note.t >= NOTE_TIME then view.note = nil end
    nextT = not view.won and 0 or view.won.quiet and 1 or math.min(1, nextT + dt / Layout.fade(view))

    teach(view, dt)
    if view.touching then lessonT = 0 end
    local what = toShow(view)
    if not what then gesture = nil
    elseif not gesture or gesture.what ~= what then gesture = Snippets.show(view, what) end
    view.hand = nil
    if gesture then Snippets.move(view, gesture) end

    -- Until the hand comes, two quick pulses, and once more to stay
    local t = lessonT - POINT_DELAY
    pulse = calm(view) and 1 or t < 1 and 0.5 - 0.5 * math.cos(t / 0.5 * 2 * math.pi) or 0.65 * math.min(1, (t - 1) / 0.16)
    view.lesson = lesson and not gesture and t > 0 and lesson or nil
    view.pulse = pulse
    if view.level and view.level.snippet then view.level.snippet:update(dt) end
end

-- The hand, over everything there
function UI.drawHand(view)
    if gesture and not view.screen and not view.modal then Snippets.drawHand(view, gesture) end
end

-- Is a button being pointed at, by a lesson or by a note?
function UI.pointed(view, id)
    if view.lesson and view.lesson.buttons and view.lesson.buttons[id] then return true end
    local n = view.note
    return n and n.buttons and n.buttons[id] or false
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
    bar(L.hint, "hint", view.canHint)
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

-- ── Above the tray ──────────────────────────────────────────────────

local WRONG = { alpha = 0.55 }
-- A piece that is there but set wrong, as it is and as it should be
local function drawPicture(view)
    local l, L = view.level, view.layout
    if not l or not l.picture or l.snippet or view.drag or view.won then return end
    local from, to, x, y = l.picture.from, l.picture.to, L.sw / 2, L.strip.y + L.strip.h / 2
    Pieces.draw(from.type, from.config, x - 38, y, 38, WRONG)
    W.chevron(x, y, 1, Style.silver)
    Pieces.draw(to.type, to.config, x + 38, y, 38)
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
    local l, back, d, h = view.level, returning(view), view.drag, view.hand
    local out = d and not d.from and d.type or h and h.out and h.type           -- one that is in the hand isn't here
    for _, r in ipairs(view.layout.tray) do
        local left = l and (l.left[r.type] or 0) - (out == r.type and 1 or 0)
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
        local home = d and d.type == r.type or h and h.lifted and h.type == r.type
        if view.armed == r.type or home then
            Style.color(home and not (d and d.overTrash or h and h.over) and Style.mute or Style.glyph)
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
    Snippets.drawPhone(L.sw / 2, L.sh / 2, love.timer.getTime(), calm(view))
end

-- ── Entry points ─────────────────────────────────────────────────────────────

local STAGE = {}                          -- where a small machine plays
function UI.draw(view)
    if view.screen then return end            -- a menu is coming up: two headings at once can't be read
    drawHud(view)
    drawPicture(view)
    drawNext(view)
    if view.level and view.level.snippet then          -- in the place of the tray, so that the board stays in sight
        local L = view.layout
        STAGE.x, STAGE.y, STAGE.w, STAGE.h = 8, L.strip.y + 6, L.sw - 16, L.strip.h + L.dock.h - 10
        view.level.snippet:draw(view.prefs, STAGE)
    else drawTray(view) end
end

function UI.drawOverlay(view)
    if view.layout.turned then drawTurn(view) else Modal.draw(view) end
end

return UI

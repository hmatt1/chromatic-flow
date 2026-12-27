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
-- How long nobody has touched anything before a hand comes: for the very first move, which everything else
-- needs; with a piece of the tray picked; and for all other lessons
local FIRST_DELAY, ARMED_DELAY, HAND_DELAY = 3, 1.5, 4.5
local LOOK_AGAIN = 0.25                               -- seconds until the coach has another look, if nothing was changed
local PIECE, FREE_PIECE = 44, 52                      -- size of a piece in the tray of a level, and in the sandbox

local nextT = 0                       -- goes 0 -> 1 once the level is solved
local gesture = nil                   -- what a hand shows on the board, see snippets.lua
local lesson, lessonT = nil, 0        -- what coach.lua has to teach now, and for how long without a touch
local picked, pickedT = nil, 0        -- the piece of the tray that is picked, and the same
local seen = { t = 0 }                -- the board as it was when the coach looked at it last, and how long ago

function UI.reset()
    nextT = 0
    W.reset()
    gesture, lesson, lessonT, picked, pickedT, seen.grid = nil, nil, 0, nil, 0, nil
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
    if view.armed then return pickedT > ARMED_DELAY and view.known and not view.known.place and ARMED or nil end
    if l and l.goal and not l.picture or not lesson or not lesson.hand then return nil end          -- a hint shows a square: that is what to look at
    return lessonT > (lesson.first and FIRST_DELAY or HAND_DELAY) and lesson or nil
end

local function still(view) return calm(view) or view.prefs and view.prefs.effects == 0 end
-- While a piece that lay on the board is in the hand, the bar is a bin: it opens and lights up when the piece is over it
local BIN_TIME = 0.08
local function binFor(view)                        -- is it there, and is something over it?
    local d, h = view.drag, view.hand
    if d then return d.from ~= nil, d.overTrash end
    return h and h.bin or false, h and h.over
end
local function moveBin(view, dt)
    local there, over = binFor(view)
    local to = there and over and 1 or 0
    if not there then view.bin = nil
    elseif still(view) then view.bin = to
    else
        local at = view.bin or 0
        view.bin = at < to and math.min(to, at + dt / BIN_TIME) or math.max(to, at - dt / BIN_TIME)
    end
end
function UI.update(view, dt)
    W.update(view, dt)
    if view.layout.turned then return end
    Modal.update(view, dt)
    if view.screen then return end

    if view.note and view.time - view.note.t >= NOTE_TIME then view.note = nil end
    nextT = not view.won and 0 or view.won.quiet and 1 or math.min(1, nextT + dt / Layout.fade(view))

    teach(view, dt)
    pickedT = view.armed == picked and pickedT + dt or 0
    picked = view.armed
    if view.touching or view.tapped then lessonT, pickedT = 0, 0 end
    view.tapped = false
    local what = toShow(view)
    if not what then gesture = nil
    elseif not gesture or gesture.what ~= what then gesture = Snippets.show(view, what) end
    view.hand = nil
    if gesture then Snippets.move(view, gesture) end
    moveBin(view, dt)

    if view.level and view.level.snippet then view.level.snippet:update(dt) end
end

-- The hand, over everything there
function UI.drawHand(view)
    if gesture and not view.screen and not view.modal then Snippets.drawHand(view, gesture) end
end

-- Is a note about this button?
function UI.pointed(view, id)
    local n = view.note
    return n and n.buttons and n.buttons[id] or false
end

-- ── The bar ──────────────────────────────────────────────────────────────────

-- Only there while there is something for it to do
local function bar(r, on, draw, lit)
    if not on then return end
    local x, y = r.x + r.w / 2, r.y + r.h / 2
    W.touched(r.id, x, y, 20)
    draw(x, y, Style.glyph, lit)
end

-- The number of a level stands in a ring that waits for its light, and gets it when it is solved. It is gray: white is
-- what answers a tap. The bulb is lit as long as what it brought is there, and goes on with that
local function drawHud(view)
    local L, l = view.layout, view.level
    local cx, y = L.sw / 2, Layout.HUD_H / 2
    W.touched("home", L.home.x + 24, y, 20)
    W.chevron(L.home.x + 24, y, -1, Style.glyph, 1.23)
    bar(L.reset, view.canReset, l and W.reload or W.can)
    if not l then return end
    bar(L.hint, view.canHint, W.bulb, l.stage ~= nil)
    if view.won or view.solved[l.def.id] then W.ring(cx, y, 18, W.lightOf(l.def)) else W.gate(cx, y, 18, Style.silver) end
    Style.color(Style.silver)
    Style.textC(tostring(l.number), cx, y, 17)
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

-- A piece from the tray that was let go where it can't be goes back to its slot. How much of its way is
-- left, 1 to 0, or nil if there is none on its way.
local RETURN_TIME = 0.10
local function returning(view)
    local g = view.level and view.gone
    local k = g and g.back and ((view.time or 0) - g.t) / RETURN_TIME
    if not k or k >= 1 or still(view) then return nil end
    return (1 - k) ^ 3
end

-- One of the board that was let go over the bin falls in, and then the tray is there again. It can be touched
-- before that. How far on it is, 0 to 1, or nil
local FALL_TIME = 0.18
local function falling(view)
    local g = view.gone
    local k = g and not g.back and ((view.time or 0) - g.t) / FALL_TIME
    if not k or k >= 1 or still(view) or view.drag then return nil end
    return math.max(0, k)
end

-- size: how large it was in the hand
function UI.drawReturn(view, size)
    local g, k = view.gone, falling(view)
    if k then
        local x, y = Layout.bin(view.layout)
        k = k / 0.55
        if k >= 1 then return end
        local over = k * k                         -- down faster and faster, and to the middle at once
        Pieces.draw(g.type, g.config, x + (g.x - x) * (1 - k) ^ 2, g.y + (y + 4 - g.y) * over, size,
            { glass = g.glass, scale = (1 - Snippets.LESS) * (1 - 0.65 * k), alpha = math.min(1, (1 - k) * 4) })
        return
    end
    k = returning(view)
    if not k then return end
    for _, r in ipairs(view.layout.tray) do
        if r.type == g.type then
            local x, y = r.x + r.w / 2, r.y + r.h / 2
            Pieces.draw(g.type, g.config, x + (g.x - x) * k, y + (g.y - y) * k, PIECE + (size - PIECE) * k, { glass = g.glass })
        end
    end
end

local BIN_SIZE = 1.9
local function drawBin(view, open)
    local x, y = Layout.bin(view.layout)
    if open > 0 then Style.glowSpot(x, y - 6, 62, Style.white, 0.34 * open) end
    W.can(x, y, open > 0.5 and Style.white or Style.glyph, open, BIN_SIZE)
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
            button(r, function() Pieces.draw(r.type, view.configs[r.type], 0, 0, size) end)
        end
        -- As on the board: this is what the next tap is about. And a piece that is just being taken out belongs here:
        -- let go over the tray, it is back
        local home = out == r.type
        if view.armed == r.type or home then
            Style.color(home and Style.mute or Style.glyph)
            love.graphics.setLineWidth(2)
            for _, c in ipairs(W.corners(x, y, size / 2 + 5, 8)) do love.graphics.line(c) end
        end
        if l and left > 1 then                -- how many there are, if that can't be seen
            Style.color(Style.silver)
            Style.textC(tostring(left), x, y + 37, 14, "bold")
        end
    end
end

local function drawDock(view)
    if binFor(view) then return drawBin(view, view.bin or 0) end
    local k = falling(view)
    if not k then return drawTray(view) end
    local gone = math.max(0, (k - 0.75) / 0.25)            -- first the one, then the other
    local previous = Style.fade(1 - math.min(1, math.max(0, k - 0.5) / 0.25))
    drawBin(view, 1 - math.min(1, math.max(0, k - 0.3) / 0.3))
    Style.unfade(previous)
    previous = Style.fade(gone)
    drawTray(view)
    Style.unfade(previous)
end

-- A finished chapter is one moment for eye, ear and hand: its ten rings are lit all at once, with the chord that
-- opens after the level's own, see chapter in sounds.lua and haptics.lua. Until then they wait, a little dark.
-- How much of their light they have now
local CHORD, FILL = 0.56, 0.08
UI.CHORD = CHORD
local function chapterLight(view)
    local t = view.time - (view.won.t or 0) - CHORD
    if calm(view) then return t >= 0 and 1 or 0 end
    return 1 - (1 - math.max(0, math.min(1, t / FILL))) ^ 3
end

-- Solved: the way on, an arrow into the ring of the next level. It is there with the last ring that lights
-- up, only its arrow still flies. The board and the tray stay as they are, so players can enjoy what they
-- made and go on building. With the last level that was missing in a chapter, its ten rings are there too. If
-- nothing comes next, the way on is the door to the levels.
local function drawNext(view)
    local r = Layout.nextOf(view)
    if not r then return end
    local n, solved, p = view.level.number, view.solved, view.layout.progress
    local on, y = Levels.after(n, solved), r.y + r.h / 2

    local chapter = view.won.chapter
    local lit = chapter and chapterLight(view)
    if chapter then
        local step = math.min(18, (p.w - 11) / (Levels.PER_CHAPTER - 1))
        for i = 1, Levels.PER_CHAPTER do
            local c, x = W.lightOf(Levels.LIST[(chapter - 1) * Levels.PER_CHAPTER + i]), p.x + (i - 1) * step
            Style.color(c, 0.30)
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("line", x, y, 5.5, 24)
            Style.glowSpot(x, y, 11, c, 0.38 * lit)
            Style.color(c, lit)
            love.graphics.setLineWidth(2.5)
            love.graphics.circle("line", x, y, 5.5, 24)
        end
    end

    local x = r.x + r.w / 2
    if on then
        local k = calm(view) and 1 or 1 - (1 - Layout.ease(nextT)) * (view.prefs and view.prefs.effects or 1)
        W.way("next", x, y, 20, Levels.number(on), nil, k)
    else W.levels("next", x, y, 19, Levels.chapterOf(n), solved, lit) end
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
    else drawDock(view) end
end

function UI.drawOverlay(view)
    if view.layout.turned then drawTurn(view) else Modal.draw(view) end
end

return UI

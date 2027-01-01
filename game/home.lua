-- The places next to the board: the title, the levels and the settings. There is no pausing: the
-- player puts a board down, looks through the others and picks one up. The board waits as it was left.
--
-- They are made of three things: a small board or a small circle of rings is a door, a ring with an
-- arrow to it is the way on, and light that reaches a ring means yes.
--
-- What comes is there at once and fades in while it can already be touched, see Layout.fade.

local Layout = require "game.layout"
local Levels = require "game.level_book"
local Mini   = require "game.miniature"
local Pages  = require "game.pages"
local Pieces = require "game.pieces"
local Style  = require "game.style"
local Unveil = require "game.unveil"
local W      = require "game.widgets"

local Home = {}

local ASIDE, TURN = 28, 0.10     -- how far a chapter comes in from the side it was asked for on, and for how long
local FOLLOW, FURTHEST = 0.35, 48       -- how much of a finger's way across it goes along

-- What shows: "title", "levels", "settings", or "board"; how much of a menu there is over the board, 0 to
-- 1, and where that started from; and how far on all this is
local shown, cover, from, t = "board", 0, 0, 1
local fresh = false              -- did this menu take the place of another one?
-- The chapter that shows, which side it comes from, how far on that is, and how far a finger has moved it
local dial, side, dialT, slide = nil, 0, 1, 0

-- The switches: what each is about, and where its ring is, 0 to 1. They are where they belong when the
-- settings come up. Motion is saved the other way round, as motion to be reduced
local PREF = { toggle_sound = "sound", toggle_haptics = "haptics", toggle_shapes = "shapes", toggle_calm = "calm" }
local rings, SLIDE, flow = {}, 0.10, 0
local function isOn(prefs, name)
    if name == "calm" then return not prefs.calm end
    return prefs[name] and true or false
end

-- The game has just been opened: whatever shows is simply there
function Home.reset(view)
    shown = view and view.screen or "board"
    cover = shown == "board" and 0 or 1
    from, t, fresh = cover, 1, false
    dial, side, dialT, slide, rings = view and view.dial, 0, 1, 0, {}
end

local function turnDial(view, dt)
    local d = view.dial
    if d ~= dial then
        side = d and dial and d.turned or 0
        dial, dialT, slide = d, side == 0 and 1 or 0, 0         -- it comes from its own side, not from where the finger was
    end
    if not d then return end
    dialT = math.min(1, dialT + dt / (W.calm(view) and Layout.fade(view) or TURN))
    if d.drag then slide = math.max(-FURTHEST, math.min(FURTHEST, d.drag * FOLLOW))
    else slide = slide * math.exp(-30 * dt) end
    if d.mini then d.mini.time = d.mini.time + dt end
end

local function turnSwitches(view, dt)
    if shown == "settings" then flow = flow + dt end
    for id, name in pairs(PREF) do
        local to, ring = view.prefs and isOn(view.prefs, name) and 1 or 0, rings[id]
        if not ring then
            rings[id] = { at = to, to = to, t = 1 }
        elseif shown ~= "settings" or W.calm(view) then
            ring.at, ring.to, ring.t = to, to, 1
        else
            if ring.to ~= to then ring.from, ring.to, ring.t = ring.at, to, 0 end
            if ring.t < 1 then
                ring.t = math.min(1, ring.t + dt / SLIDE)
                ring.at = ring.from + (to - ring.from) * Layout.ease(ring.t)
            end
        end
    end
end

function Home.update(view, dt)
    local now = view.screen or "board"
    if now ~= shown then
        fresh = now ~= "board" and shown ~= "board"
        shown, from, t = now, cover, 0
    end
    t = math.min(1, t + dt / Layout.fade(view, now == "board"))
    cover = from + ((now == "board" and 0 or 1) - from) * Layout.ease(t)
    if now == "board" then return end
    if now == "levels" then turnDial(view, dt) end
    turnSwitches(view, dt)
end

function Home.amount() return cover end

local function middle(r) return r.x + r.w / 2, r.y + r.h / 2 end

local function back(L)
    local x, y = middle(L.back)
    W.touched("back", x, y, 20)
    W.chevron(x, y, -1, Style.glyph, 1.23)
end

-- ── Title ────────────────────────────────────────────────────────────────────

-- What there is to build with, as long as nothing has been built: the picture of an empty board of one's own
local function drawPieces(view, r)
    for i, kind in ipairs(view.pieces) do
        if not Unveil.isNew(view.unveil, kind) then
            local x, y, size = Unveil.seat(r, i, #view.pieces)
            Pieces.draw(kind, view.configs[kind], x, y, size)
        end
    end
end

-- The player's own board. The first time, it comes with a word: a picture alone never told anybody what it is
local function drawOwn(view, r)
    local u, empty = view.unveil, not next(view.other.grid.cells)
    local previous = Style.fade(Unveil.there(u))
    Mini.draw(view.other, view.prefs, r)
    Style.unfade(previous)
    if empty then drawPieces(view, r) end
    if u then
        Unveil.draw(view, r, view.pieces, empty)
        Style.color(Style.silver, Unveil.name(u))
        if Unveil.name(u) > 0 then Style.textC("Sandbox", r.x + r.w / 2, r.y + r.h + 18, 20, "book") end
    end
    W.around(view.other, "other")
end

-- The puzzle the player was at last, running. Under it the way back to it, between two doors: to the levels, and
-- to the player's own board, once that is earned. All of it is always in the same place, wherever one comes from
local function drawTitle(view)
    local L, level = view.layout, view.puzzle
    local x, y = middle(L.gear)
    W.touched("settings", x, y, 20)
    Style.color(Style.glyph)
    Style.icon("settings", x, y, 24)

    Style.textC("Chromatic Flow", L.name.x, L.name.y, math.min(48, math.floor((L.sw - 40) / 6.5)), "book")          -- on the smallest phones it would touch both sides
    Style.color(Style.silver)
    Style.textC("puzzle game", L.name.x, L.name.y + 40, 23, "book")

    if view.door then
        Mini.draw(view.door, view.prefs, L.door)
        W.around(view.door, "door")
    end
    x, y = middle(L.resume)
    W.way("resume", x, y, 27, level.number, view.solved[level.def.id] and W.lightOf(level.def))
    x, y = middle(L.levels)
    W.levels("levels", x, y, 27, Levels.chapterOf(level.number), view.solved)
    if view.other then drawOwn(view, L.other) end
end

-- ── Levels ───────────────────────────────────────────────────────────────────

-- How bright the rings are that somebody has to solve first, after a tap on what is closed. 0 to 1
local MISSING_FADE = 0.3
local function missing(view) return view.lock and math.min(1, view.lock.t / MISSING_FADE) or 0 end

-- At whole pixels, or a number would tremble while its ring moves
local function sharp(v)
    local pixels = love.graphics.getDPIScale and love.graphics.getDPIScale() or 1
    return math.floor(v * pixels + 0.5) / pixels
end

-- Ten rings in a circle that a finger can turn. A solved level is a ring in its light, an open one a ring that
-- waits for it, and of those that are closed the first has a lock. The arrow stands still, and shows which is in
-- the middle. It is white if that can be played, and gives a little with every tooth, its tip where it is
local RADIUS, TOOTH = 20, 0.065
local function drawRings(view, d)
    local L, first, locked = view.layout, (d.chapter - 1) * Levels.PER_CHAPTER, false
    for i = 1, Levels.PER_CHAPTER do
        local n = first + i
        local x, y, a = Layout.ring(L, d.at, i)
        x, y = sharp(x), sharp(y)
        local level, here = Levels.LIST[n], n == d.pick
        local open, solved = view.puzzle and view.puzzle.number == n or Levels.isOpen(n, view.solved), view.solved[level.id]
        if solved then W.ring(x, y, RADIUS, W.lightOf(level))
        elseif open then W.gate(x, y, RADIUS, Style.glyph, a + math.pi, missing(view))
        elseif not locked then
            Style.color(Style.mute)
            Style.icon("lock", x, y, 17)
            locked = true
        else W.closed(x, y, 3) end
        if open then                                 -- what is closed doesn't give under the finger
            W.touched("ring_" .. i, x, y, 26)
            love.graphics.push()
            love.graphics.translate(x, y)
            Style.color(Style.glyph)
            Style.textC(tostring(n), 0, 0, 17, here and "bold" or "text")
            love.graphics.pop()
        end
    end
    local c, u = L.dial, W.calm(view) and 1 or math.min(1, (d.tooth or TOOTH) / TOOTH)
    Style.color(d.mini and Style.glyph or Style.mute)
    Style.arrow(c.x, c.y - c.r + RADIUS + W.ASIDE, 0, -1, 11 - 2 * (1 - u) ^ 3, 7)
end

-- A chapter that is closed: a lock, and around it as many rings as it takes to open it. Those that are
-- solved in the chapter before have their light, the others are missing. before: that chapter
local function drawClosed(view, d, before)
    local c, n = view.layout.dial, 0
    Style.color(Style.mute)
    Style.icon("lock", c.x, c.y, 32)
    local first, r = (before - 1) * Levels.PER_CHAPTER, c.r * 0.40
    local function has(color)
        if n >= Levels.ENOUGH then return end
        local a = -math.pi / 2 + 2 * math.pi * n / Levels.ENOUGH
        W.ring(c.x + r * math.cos(a), c.y + r * math.sin(a), 8, color)
        n = n + 1
    end
    for i = first + 1, first + Levels.PER_CHAPTER do
        local level = Levels.LIST[i]
        if view.solved[level.id] then has(W.lightOf(level)) end
    end
    for _ = 1, Levels.goneIn(before, view.solved) do has(Style.white) end          -- solved, and not in the game any more
    for i = n, Levels.ENOUGH - 1 do
        local a = -math.pi / 2 + 2 * math.pi * i / Levels.ENOUGH
        local x, y = c.x + r * math.cos(a), c.y + r * math.sin(a)
        W.gate(x, y, 8, Style.mute, a + math.pi, missing(view))
    end
end

-- The endless puzzles: a ring for each difficulty, with its word, and the board that waits in the one that was played last. That one
-- has the arrow, as on the title. One that has nothing yet for this player is a dot
local NAME = { endless_easy = "Easy", endless_medium = "Medium", endless_hard = "Hard", endless_expert = "Expert" }
local board = { x = 0, y = 0, w = 0, h = 0 }         -- where the one in the middle goes
local function drawMini(view, mini, x, y)
    local k = math.min(1, view.layout.dial.r / 140)
    board.w, board.h = 148 * k, 160 * k
    board.x, board.y = x - board.w / 2, y - board.h / 2
    Mini.draw(mini, view.prefs, board)
    W.around(mini, "middle")
end
local function drawDoors(view, d)
    for _, r in ipairs(view.layout.doors) do
        local x, y, open = r.x + r.w / 2, r.y + 32, d.endless[r.id]
        if not open then W.closed(x, y, 5)
        elseif r.id == d.pick then W.way(r.id, x, y, 27)
        else
            W.gate(x, y, 27, Style.glyph)
            W.touched(r.id, x, y, 34)
        end
        Style.color(open and Style.glyph or Style.mute)
        Style.textC(NAME[r.id], x, y + 45, 20, "book")
    end
    if d.mini then drawMini(view, d.mini, middle(view.layout.waits)) end
end

local function drawChapter(view, d)
    local L, c = view.layout, view.layout.dial
    Style.color(Style.silver)
    Style.textC(d.endless and "Endless" or Levels.CHAPTERS[d.chapter], L.chapterName.x, L.chapterName.y, 40, "book")
    if d.endless then return drawDoors(view, d) end
    if not d.open then return drawClosed(view, d, d.chapter - 1) end
    drawRings(view, d)
    if not d.mini then
        Style.color(Style.mute)
        return Style.icon("lock", c.x, c.y, 32)
    end
    drawMini(view, d.mini, c.x, c.y)
end

-- The five chapters, the one that shows larger: closed in white, all light together, once all of it is
-- solved, open while there is something to solve, and a gray dot if nobody can get in yet. One that has just opened
-- lights up, once: from one end of the ring to the other. Behind them, when the last level is solved, come the endless puzzles, which
-- are never all solved: their sign draws itself, once, where nothing was.
-- A difficulty that has nothing yet for this player shows what is missing: chapters with something to solve
local OPENS, DRAWS = 0.24, 0.90
local function drawChapters(view, d)
    local new = view.opened
    for i, r in ipairs(view.layout.chapters) do
        local x, y = middle(r)
        local here = i == d.chapter
        local size = here and 11 or 6
        W.touched(r.id, x, y, 19)
        if Levels.solvedIn(i, view.solved) == Levels.PER_CHAPTER then W.ring(x, y, size, Style.white)
        elseif new and new.chapter == i and new.t < OPENS and not W.calm(view) then W.opening(x, y, size, math.max(0, new.t / OPENS))
        elseif Levels.chapterOpen(i, view.solved) then W.gate(x, y, size, Style.glyph, nil, d.endless and missing(view))
        else W.closed(x, y, here and 5 or 3) end
    end
    local r = view.layout.endless
    if not r.there then return end
    local x, y = middle(r)
    W.touched(r.id, x, y, 19)
    local come = new and new.chapter == #Levels.CHAPTERS + 1 and new.t < DRAWS and not W.calm(view) and math.max(0, new.t / DRAWS) or 1
    W.endless(x, y, d.endless and 15 or 9, Style.glyph, come)
end

local function drawLevels(view)
    local L, d = view.layout, view.dial
    back(L)
    if not d then return end

    local previous = Style.fade(Layout.ease(dialT))
    love.graphics.push()
    love.graphics.translate(slide + (W.calm(view) and 0 or side * ASIDE * (1 - Layout.ease(dialT))), 0)
    drawChapter(view, d)
    love.graphics.pop()
    Style.unfade(previous)
    drawChapters(view, d)
end

-- ── Settings ─────────────────────────────────────────────────────────────────

-- A sign and a switch, no words. What a switch does can be seen on the beams of all four: they lie still
-- without motion, and with shapes on they carry them
local function drawSettings(view)
    local L = view.layout
    back(L)
    local ix, iy = middle(L.info)
    W.touched("about", ix, iy, 20)
    Style.color(Style.silver)
    Style.icon("info", ix, iy, 24)
    for _, r in ipairs(L.toggles) do
        local y, name = r.y + r.h / 2, PREF[r.id]
        local on = isOn(view.prefs, name)
        W.touched(r.id, r.x + r.w / 2, y, r.w / 2 - 4, 28)
        W.SIGNS[name](r.x + 40, y, on, flow)
        local ring = rings[r.id]
        W.switch(r.x + r.w - 112, r.x + r.w - 36, y, on, ring and ring.at or on and 1 or 0, view.prefs, flow)
    end
end

-- ─────────────────────────────────────────────────────────────────────────────

-- Who made what, what the game knows about somebody, which is nothing, and where to write to: on the web, for it has to be somewhere. Three words
local function drawAbout(view)
    local L = view.layout
    back(L)
    for i, r in ipairs(L.pages) do
        local x, y = middle(r)
        W.touched(r.id, x, y, r.w / 2 - 20, 24)
        Style.color(Style.glyph)
        Style.textC(Pages.LIST[i].name, x, y, 28, "book")
    end
end

local DRAW = { title = drawTitle, levels = drawLevels, settings = drawSettings, about = drawAbout }

-- k: how much of it to show, see Home.amount
function Home.draw(view, k)
    if k < 1 then W.background(view.layout, k) end          -- fully there, the screen is already cleared to it
    if shown == "board" then return end          -- only the dark still lifts
    local previous = Style.fade(k * (fresh and Layout.ease(t) or 1))
    DRAW[shown](view)
    Style.unfade(previous)
end

return Home

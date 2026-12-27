-- The places next to the board: the title, the levels and the settings. There is no pausing: the
-- player puts a board down, looks through the others and picks one up. The board waits as it was left.
--
-- What comes is there at once and fades in while it can already be touched, see Layout.fade.

local Layout = require "game.layout"
local Levels = require "game.level_book"
local Mini   = require "game.miniature"
local Style  = require "game.style"
local W      = require "game.widgets"

local Home = {}

local NUMERALS = { "I", "II", "III", "IV", "V" }
local ASIDE, TURN = 28, 0.10     -- how far a chapter comes in from the side it was asked for on, and for how long
local FOLLOW, FURTHEST = 0.35, 48       -- how much of a finger's way across it goes along

-- What shows: "title", "levels", "settings", or "board"; how much of a menu there is over the board, 0 to
-- 1, and where that started from; and how far on all this is
local shown, cover, from, t = "board", 0, 0, 1
local fresh = false              -- did this menu take the place of another one?
-- The chapter that shows, which side it comes from, how far on that is, and how far a finger has moved it
local dial, side, dialT, slide = nil, 0, 1, 0
local machine                    -- the one on the title and in the settings

-- The beads of the switches, 0 to 1. They are where they belong when the settings come up
local PREF = { toggle_sound = "sound", toggle_haptics = "haptics", toggle_shapes = "shapes", toggle_calm = "calm" }
local beads, SLIDE = {}, 0.10

-- The game has just been opened: whatever shows is simply there
function Home.reset(view)
    shown = view and view.screen or "board"
    cover = shown == "board" and 0 or 1
    from, t, fresh = cover, 1, false
    dial, side, dialT, slide, beads = view and view.dial, 0, 1, 0, {}
end

local function turnDial(view, dt)
    local d = view.dial
    if d ~= dial then
        side = d and dial and d.turned or 0
        dial, dialT = d, side == 0 and 1 or 0
    end
    if not d then return end
    dialT = math.min(1, dialT + dt / (W.calm(view) and Layout.fade(view) or TURN))
    if d.drag then slide = math.max(-FURTHEST, math.min(FURTHEST, d.drag * FOLLOW))
    else slide = slide * math.exp(-30 * dt) end
    if d.mini then d.mini.time = d.mini.time + dt end
end

local function turnSwitches(view, dt)
    for id, name in pairs(PREF) do
        local to, at = view.prefs and view.prefs[name] and 1 or 0, beads[id]
        if shown ~= "settings" or not at or W.calm(view) then beads[id] = to
        elseif at < to then beads[id] = math.min(to, at + dt / SLIDE)
        else beads[id] = math.max(to, at - dt / SLIDE) end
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
    if machine then machine.time = machine.time + dt end
end

function Home.amount() return cover end

local function drawMachine(view, r)
    machine = machine or Mini.ofMachine("1;10,10,PRISM,WNES;10,13,WALL,glass;10,7,WALL,glass;13,10,WALL,glass;"
        .. "4,10,SOURCE,RE;6,10,ORB,E;6,12,SOURCE,BN;6,8,SOURCE,GS")
    Mini.draw(machine, view.prefs, r)
end

local function middle(r) return r.x + r.w / 2, r.y + r.h / 2 end

local function gear(L)
    local x, y = middle(L.gear)
    W.touched("settings", x, y, 20)
    Style.color(Style.silver)
    Style.icon("settings", x, y, 24)
end

local function header(L, name)
    local x, y = middle(L.back)
    W.touched("back", x, y, 20)
    W.chevron(x, y, -1, Style.glyph, 1.23)
    Style.color(Style.glyph)
    Style.caps(name, L.sw / 2, y)
end

-- ── Title ────────────────────────────────────────────────────────────────────

local function word(r, str)
    local x, y = middle(r)
    W.touched(r.id, x, y, 48, 20)
    Style.color(Style.glyph)
    Style.textC(str, x, y, 22, "book")
end

local function drawTitle(view)
    local L = view.layout
    gear(L)
    Style.color(Style.glyph)
    Style.textC("Chromatic", L.name.x, L.name.y, 55, "book")
    Style.textC("Flow", L.name.x, L.name.y + 56, 68, "italic")
    drawMachine(view, L.titleMachine)
    local s = L.start
    W.gate(s.x, s.y, s.r, Style.glyph, 0)
    W.touched("resume", s.x, s.y, s.r + 7)
    Style.color(Style.glyph)
    Style.arrow(s.x + 11, s.y, 1, 0, 17, 11)
    Style.textC("Continue", s.x, s.y + 54, 21, "book")
    word(L.levels, "Levels")
    word(L.sandbox, "Sandbox")
    W.slash(L.sw / 2, L.levels.y + L.levels.h / 2, 6, Style.mute)
end

-- ── Levels ───────────────────────────────────────────────────────────────────

-- Ten rings in a circle. A solved level is a ring in its light, an open one a ring that waits for it,
-- and of those that are closed the first has a lock.
local function drawRings(view, d)
    local L, first, locked = view.layout, (d.chapter - 1) * Levels.PER_CHAPTER, false
    local c, step = L.dial, 2 * math.pi / Levels.PER_CHAPTER
    for i, r in ipairs(L.rings) do
        local n, a = first + i, r.a
        local x, y = middle(r)
        local level, here = Levels.LIST[n], n == d.pick and d.open
        W.arc(c.x, c.y, c.r, Style.tile_hi, 1, a + 0.228, a + step - 0.228)
        local open = here or Levels.isOpen(n, view.solved)
        if view.solved[level.id] then W.ring(x, y, 20, W.lightOf(level))
        elseif open then W.gate(x, y, 20, here and Style.glyph or Style.silver, a + math.pi)
        elseif not locked then
            Style.color(Style.mute)
            Style.icon("lock", x, y, 17)
            locked = true
        else W.arc(x, y, 4, Style.mute, 1.6) end
        if open then
            W.touched(r.id, x, y, 24)
            Style.color(Style.glyph)
            Style.textC(tostring(n), x, y, 17, here and "bold" or "text")
        end
        if here then
            local dx, dy = math.cos(a), math.sin(a)
            Style.arrow(x - 13 * dx, y - 13 * dy, dx, dy, 10, 6)
        end
    end
end

local board = { x = 0, y = 0, w = 0, h = 0 }         -- where the one in the middle goes
local function drawChapter(view, d)
    local L, c, solved = view.layout, view.layout.dial, view.solved
    local x, y = L.chapterName.x, L.chapterName.y
    Style.color(Style.glyph)
    Style.textC(Levels.CHAPTERS[d.chapter], x, y, 40, "book")
    Style.color(Style.silver)
    Style.textC(Levels.solvedIn(d.chapter, solved) .. "  /  " .. Levels.PER_CHAPTER, x, y + 36, 15)
    drawRings(view, d)

    local gx, gy = middle(L.go)
    if d.open then
        local k = math.min(1, c.r / 140)
        board.w, board.h = 148 * k, 160 * k
        board.x, board.y = c.x - board.w / 2, c.y - board.h / 2
        Mini.draw(d.mini, view.prefs, board)
    else
        Style.color(Style.glyph)
        Style.icon("lock", c.x, c.y - 26, 32)
        Style.textC(Levels.CHAPTERS[d.chapter - 1], c.x, c.y + 10, 22, "book")
        Style.textC(Levels.solvedIn(d.chapter - 1, solved) .. "  /  " .. Levels.ENOUGH, c.x, c.y + 40, 16)
    end
    if d.open then
        W.touched("go", gx + 4, gy, 66, 20)
        Style.color(Style.glyph)
        Style.textC("Play  " .. d.pick, gx - 12, gy, 25, "italic")
        W.chevron(gx + 51, gy, 1)
    end
end

-- What would open a level: said above the finger that asked, in two short lines so that it covers nothing
local function drawLock(L, lock)
    local r = lock.id == "go" and L.go or lock.id == "middle" and L.middle or L.rings[tonumber(lock.id:match("%d+"))]
    local f, one, two = Style.font(15), lock.text[1], lock.text[2]
    if not f then return end
    local w = math.max(f:getWidth(one), f:getWidth(two)) / 2 + 3
    local x, y = middle(r)
    if lock.id ~= "go" then
        -- Not over the count under the chapter's name, which is close on a small phone
        local top = L.chapterName.y + 65
        y = r.y - 20
        if y < top then y = top - y <= 20 and top or r.y + r.h + 14 end
    end
    x = math.max(w + 2, math.min(L.sw - w - 2, x))
    Style.color(Style.bg, 0.92)
    love.graphics.rectangle("fill", x - w, y - 20, w * 2, 40)
    Style.color(Style.glyph)
    Style.textC(one, x, y - 9, 15)
    Style.textC(two, x, y + 9, 15)
end

local function turner(r, chapter, way)
    if not Levels.CHAPTERS[chapter] then return end
    local x, y = middle(r)
    W.touched(r.id, x, y, 22)
    W.chevron(x, y, way, Style.glyph, 1.29)
end

local function drawLevels(view)
    local L, d = view.layout, view.dial
    header(L, "LEVELS")
    gear(L)
    if not d then return end

    local previous = Style.fade(Layout.ease(dialT))
    love.graphics.push()
    love.graphics.translate(W.calm(view) and 0 or slide + side * ASIDE * (1 - Layout.ease(dialT)), 0)
    drawChapter(view, d)
    love.graphics.pop()
    Style.unfade(previous)

    turner(L.earlier, d.chapter - 1, -1)
    turner(L.later, d.chapter + 1, 1)
    for i, r in ipairs(L.chapters) do
        local x, y = middle(r)
        if i == d.chapter then W.gate(x, y, 16, Style.glyph) end
        W.touched(r.id, x, y, 21)
        Style.color(i == d.chapter and Style.glyph or Style.mute)
        Style.textC(NUMERALS[i], x, y, 16, "book")
    end
    if view.lock then drawLock(L, view.lock) end
end

-- ── Settings ─────────────────────────────────────────────────────────────────

local SWITCHES = {
    toggle_sound = "Sound", toggle_haptics = "Haptics", toggle_shapes = "Shapes on beams", toggle_calm = "Reduce motion",
}

local function drawBuild(view)
    local L, prefs = view.layout, view.prefs
    local ok, version = pcall(require, "version")
    if not ok then return end
    local x, y = L.build.x + L.build.w - 17, L.build.y + L.build.h / 2
    local effects = view.showEffects or (prefs.effects or 1) ~= 1
    W.touched("build", x - 30, y, 42, 20)
    Style.color(Style.silver)
    Style.textR("Build " .. version.build, x, effects and y - 9 or y, 14)
    if effects then
        Style.color(Style.mute)
        Style.textR(("Effects %d%%"):format((prefs.effects or 1) * 100), x, y + 10, 13)
    end
end

-- A bead on a short beam. k: 0 off, 1 on, or on its way from the one to the other
local function switch(x, y, on, k)
    k = on and Layout.ease(k) or 1 - Layout.ease(1 - k)
    Style.color(Style.silver)
    love.graphics.setLineWidth(2)
    love.graphics.line(x - 16, y, x + 16, y)
    W.arc(x + (on and -16 or 16), y, 3, Style.silver, 2)
    local at = x - 16 + 32 * k
    Style.color(Style.bg)
    love.graphics.circle("fill", at, y, 10, 40)
    Style.color(Style.glyph, k)
    love.graphics.circle("fill", at, y, 10, 40)
    W.arc(at, y, 10, on and Style.glyph or Style.silver, 2)
end

local function drawSettings(view)
    local L = view.layout
    header(L, "SETTINGS")
    drawBuild(view)
    drawMachine(view, L.settingsMachine)
    for _, r in ipairs(L.toggles) do
        local y, on = r.y + r.h / 2, view.prefs[PREF[r.id]]
        W.touched(r.id, r.x + r.w / 2, y, r.w / 2 - 4, 24)
        Style.color(Style.glyph)
        Style.textL(SWITCHES[r.id], r.x + 16, y, 21, "book")
        switch(r.x + r.w - 37, y, on, beads[r.id] or on and 1 or 0)
    end
end

-- ─────────────────────────────────────────────────────────────────────────────

local DRAW = { title = drawTitle, levels = drawLevels, settings = drawSettings }

-- k: how much of it to show, see Home.amount
function Home.draw(view, k)
    W.background(view.layout, k)
    if shown == "board" then return end          -- only the dark still lifts
    local previous = Style.fade(k * (fresh and Layout.ease(t) or 1))
    DRAW[shown](view)
    Style.unfade(previous)
end

return Home

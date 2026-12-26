-- Everything around the board: the top bar, the dock (tray / edit menu / the way back / solved),
-- the line for hints, the card about flashing rings and the turn-your-phone screen. The menus
-- are in home.lua.
--
-- Words are for what a player asks for: hints, menus, help. The board speaks for itself, so by
-- default there are none. If something seems to need a sentence, first try to show it.

local Style   = require "game.chromatic.style"
local Pieces  = require "game.chromatic.pieces"
local Layout  = require "game.chromatic.layout"
local Goals   = require "game.chromatic.goals"
local Coach   = require "game.chromatic.coach"
local Levels  = require "game.chromatic.level_book"
local W       = require "game.chromatic.widgets"

local UI = {}

local NOTE_TIME, ABOUT_TIME, LOOK_TIME = 4, 7, 6      -- how long a note, one about an example, and a look at a ring stay
local POINT_DELAY, TALK_DELAY = 1.5, 4.5              -- how long a lesson waits before it points, and before it speaks
local DEMO_START, DEMO_EVERY, DEMOS = 2, 4, 2         -- the piece that lifts out of the tray, before the words take over

local dockMode, dockT = "tray", 1     -- dockT eases 0 -> 1 after the dock changes
local overlayT = 0
local demoT = 0
local demoMove
local lesson, lessonT, pulse = nil, 0, 1    -- what coach.lua has to teach now, since when, and how bright its outlines are

function UI.reset()
    dockMode, dockT = "tray", 1
    W.reset()
    overlayT = 0
    demoT = 0
    lesson, lessonT = nil, 0
end

local calm, button, plate, primary, iconLabel, twoLines, miniRing =
    W.calm, W.button, W.plate, W.primary, W.iconLabel, W.twoLines, W.miniRing

local function wantedDock(view)
    if view.drag then return "drag" end
    if view.confirm then return "confirm" end
    if view.selected and view.grid:get(view.selected.x, view.selected.y) then return "inspect" end
    if view.won then return "won" end
    return "tray"
end

-- Shows how to move a piece, before the first one ever placed: the piece in the first slot
function demoMove(view)
    if view.selected or not view.known or view.known.place or next(view.grid.cells) and not view.level then return nil end
    local kind = view.layout.tray[1].type
    return (not view.level or (view.level.left[kind] or 0) > 0) and kind or nil
end

function UI.update(view, dt)
    local mode = wantedDock(view)
    if mode ~= dockMode then dockMode, dockT = mode, 0 end
    dockT = calm(view) and 1 or math.min(1, dockT + dt * 7)
    W.update(view, dt)
    overlayT = view.screen == "card" and math.min(1, overlayT + dt * 7) or 0
    if view.screen or view.layout.turned then return end

    if view.look and (view.time or 0) - view.look.t >= LOOK_TIME then view.look = nil end
    demoT = demoMove(view) and not view.drag and not view.armed and demoT + dt or 0

    local now = Coach.next(view)
    if (now and now.key) ~= (lesson and lesson.key) then lessonT = 0 end
    lesson = now
    lessonT = lessonT + dt
    -- Two gentle pulses, then a steady outline
    pulse = calm(view) and 1 or lessonT - POINT_DELAY < 1.7 and 0.5 - 0.5 * math.cos((lessonT - POINT_DELAY) / 0.85 * 2 * math.pi) or 0.65
    view.lesson = lesson and (lesson.now or lessonT > POINT_DELAY) and lesson or nil
    view.pulse = pulse
end

-- Is a button being pointed at, by a lesson or by a note?
local function pointed(view, id)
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

-- A piece on its way back into the tray. home: it is there
local function drawReturn(x, y, s, color, home)
    Style.color(color)
    love.graphics.setLineWidth(math.max(1.6, s * 0.08))
    love.graphics.line(x - s * 0.5, y + s * 0.12, x - s * 0.5, y + s * 0.42, x + s * 0.5, y + s * 0.42, x + s * 0.5, y + s * 0.12)
    if home then
        love.graphics.rectangle("fill", x - s * 0.20, y - s * 0.06, s * 0.40, s * 0.40, s * 0.08, s * 0.08)
    else
        love.graphics.rectangle("line", x - s * 0.48, y - s * 0.46, s * 0.36, s * 0.36, s * 0.08, s * 0.08)
        love.graphics.arc("line", "open", x, y - s * 0.04, s * 0.24, -math.pi / 2, 0, 12)
        Style.arrow(x + s * 0.24, y + s * 0.20, 0, 1, s * 0.24, s * 0.17)
    end
end

local function drawCheck(x, y, s, color)
    Style.color(color)
    love.graphics.setLineWidth(s * 0.14)
    love.graphics.line(x - s * 0.34, y + s * 0.02, x - s * 0.08, y + s * 0.28, x + s * 0.36, y - s * 0.26)
end

-- Next to the level's number: what is asked for besides lighting the rings
local function drawExtraGoal(view, x, y)
    local l, goals = view.level, view.goals
    if l.def.tidy then
        local home = Levels.ready(l.def, view.grid)
        drawReturn(x + 12, y, 22, home and Coach.changed(view) and Style.glyph or Style.silver, home and l.tried)
        return
    end
    for _, ring in ipairs(view.grid:getHoles()) do
        if ring.within and goals then
            local first, n = goals.times[ring][1], goals:count(ring)
            local left = first and math.max(0, ring.within - (goals.clock - first)) or ring.within
            if n >= ring.flashes then return drawCheck(x + 10, y, 18, Style.glyph) end
            local color = first and left < 3 and Style.warn or Style.silver
            drawStopwatch(x + 8, y, left / ring.within, color, calm(view))
            Style.color(color)
            Style.textL(math.ceil(left) .. "s", x + 24, y, 15)
            return
        end
    end
end

local function drawHud(view)
    local L = view.layout
    button(L.home, function() W.chevron(0, 0) end)
    button(L.reset, function()
        Style.color(Style.glyph, view.canReset and 0.85 or 0.25)
        if view.level or view.example then Style.icon("reset", 0, 0, 25) else Style.icon("delete", 0, 0, 23) end
    end)
    local y = Layout.HUD_H / 2
    Style.color(Style.glyph)
    if view.level then
        local str = tostring(view.level.number)
        Style.textC(str, L.sw / 2, y, 20)
        local f = Style.font(20)
        drawExtraGoal(view, L.sw / 2 + (f and f:getWidth(str) or 0) / 2 + 14, y)
    elseif view.example then
        button(L.about, function(w)
            local size = Style.fitSize(view.example.name, 18, w - 40)
            local f = Style.font(size)
            local half = (f and f:getWidth(view.example.name) or 0) / 2
            Style.color(Style.glyph)
            Style.textC(view.example.name, -10, 0, size)
            Style.color(Style.mute)
            Style.icon("help", half + 6, 0, 17)
        end)
    else
        Style.textC("My board", L.sw / 2, y, 18)
    end
end

-- An outline around a button that is being pointed at
local function pointAt(view, id, w, h, radius)
    if not pointed(view, id) then return end
    Style.color(Style.white, 0.20 + 0.80 * pulse)
    love.graphics.setLineWidth(2.5)
    local grow = 1 + 2 * pulse
    love.graphics.rectangle("line", -w / 2 - grow, -h / 2 - grow, w + grow * 2, h + grow * 2, radius, radius)
end

-- ── The line below the board ─────────────────────────────────────────────────

local function pill(view, w, h)
    local L = view.layout
    local x, y = (L.sw - w) / 2, L.dock.y - h - (L.strip and math.max(3, (L.strip.h - h) / 2) or 8)
    local r = math.min(18, h / 2)
    Style.color(Style.button, 0.96)
    love.graphics.rectangle("fill", x, y, w, h, r, r)
    Style.color(Style.button_edge)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", x, y, w, h, r, r)
    return x, y
end

-- What a mix is made of, as three bars: red, green and blue, each with its shape
local PARTS = { { "r", "R" }, { "g", "G" }, { "b", "B" } }
local function drawParts(x, y, c)
    local top = math.max(c.r, c.g, c.b, 1e-6)
    for i, p in ipairs(PARTS) do
        local cy, part = y + (i - 2) * 12, c[p[1]] / top
        Style.color(Style.silver, part > 0.04 and 1 or 0.35)
        Style.symbol(p[2], x, cy, 3.6)
        Style.color(Style.button_edge, 0.5)
        love.graphics.rectangle("fill", x + 9, cy - 2, 36, 4, 2, 2)
        if part > 0.04 then
            Style.color(Style[p[2]])
            love.graphics.rectangle("fill", x + 9, cy - 3, math.max(5, 36 * part), 6, 3, 3)
        end
    end
    return 45
end

-- A ring that was tapped: on the left what arrives, if anything, on the right what it wants.
-- Both have the same three bars, so the difference is there to be seen.
local function drawLook(view)
    local ring = view.look.ring
    local want, beam, from = ring.target, nil, nil
    local state, way = Goals.state(ring, view.beams)
    if state ~= "idle" and state ~= "lit" then
        beam, from = view.beams[ring.x .. "," .. ring.y .. "," .. way], way
    end
    local many = ring.within and ring.flashes .. " flashes"
    local f = many and Style.font(13)
    local extra = f and f:getWidth(many) + 12 or 0
    local w = 110 + extra + (beam and 118 or 0)
    local x, y = pill(view, w, 46)
    local cy = y + 23
    x = x + 14
    if beam then
        local I = beam.r + beam.g + beam.b
        local c, dx, dy = Style.light(beam.r, beam.g, beam.b), Style.dir(from)
        local width = math.max(2.5, math.min(12, 60 * (Style.beamWidth(I) - 0.05)))
        Style.color(c)
        love.graphics.setLineWidth(width)
        love.graphics.line(x + 13 - dx * 14, cy - dy * 14, x + 13 + dx * 4, cy + dy * 4)
        Style.arrow(x + 13 + dx * 14, cy + dy * 14, dx, dy, 11, math.max(6, width))
        drawParts(x + 40, cy, beam)
        Style.color(Style.silver)
        love.graphics.setLineWidth(2)
        love.graphics.line(x + 97, cy - 5, x + 102, cy, x + 97, cy + 5)
        x = x + 118
    end
    miniRing(x + 13, cy, ring, Style.light(want.r, want.g, want.b), ring.min ~= nil,
        state == "faint" and ring.min and (beam.r + beam.g + beam.b) / ring.min or nil)
    drawParts(x + 40, cy, want)
    if many then
        Style.color(Style.silver)
        Style.textL(many, x + 96, cy - 9, 13)
        Style.textL("in " .. ring.within .. "s", x + 96, cy + 9, 13)
    end
end

local function noteText(view)
    local n = view.note
    return n and (view.time or 0) - n.t < (n.long and ABOUT_TIME or NOTE_TIME) and n.text or nil
end

-- The words to show, if any
local function words(view)
    local l, n = view.level, noteText(view)
    if n then return n end
    if l and l.text and l.asked > 1 then return l.text end
    local delay = lesson and lesson.key == "back" and 2 or TALK_DELAY
    if demoMove(view) and not calm(view) then delay = DEMO_START + DEMO_EVERY * DEMOS - 1 end
    if lesson and lesson.text and lessonT > delay then
        local shown = false                     -- a hint is showing a piece: that is what to look at now
        for _, p in ipairs(l and l.shown or {}) do shown = shown or not p.done end
        if not shown and not (l and l.text) or lesson.key == "back" then return lesson.text end
    end
    if l and l.text then return l.text end
    if view.armed and view.known and not view.known.place then return "Tap a square." end
end

local function drawLine(view)
    if view.screen or view.drag or view.won or view.confirm then return end
    local l, L = view.level, view.layout
    if view.look then return drawLook(view) end
    if l and l.picture and not noteText(view) then                     -- a piece as it is, and as it should be
        local x, y = pill(view, 146, 50)
        local from, to = l.picture.from, l.picture.to
        Pieces.draw(from.type, from.config, x + 35, y + 25, 38, { alpha = 0.55 })
        Style.color(Style.silver)
        love.graphics.setLineWidth(2)
        love.graphics.line(x + 69, y + 19, x + 75, y + 25, x + 69, y + 31)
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
    local x, y = pill(view, w, h)
    Style.color(Style.glyph)
    if lines > 1 then Style.textWrap(str, x + 14, y + 5, w - 28, size, "center")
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
    local x, y0 = slot.x + slot.w / 2, slot.y + slot.h / 2 - 13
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

local function drawTray(view)
    local l = view.level
    for _, r in ipairs(view.layout.tray) do
        local armed = view.armed == r.type
        local size = math.min(r.w * 0.98, 52)
        local left = l and (l.left[r.type] or 0)
        local dy = l and -4 or -13                -- in a level there are no names below
        button(r, function(w, h)
            if armed then plate(math.min(w - 4, 72), h, Style.tile_hi, 12, Style.glyph) end
            pointAt(view, r.id, math.min(w - 10, 72), h - 14, 14)
            Pieces.draw(r.type, view.configs[r.type], 0, dy, size, { alpha = left == 0 and 0.22 or 1 })
            if not l then
                Style.color(armed and Style.glyph or Style.silver)
                local label = Pieces.INFO[r.type].name
                Style.textC(label, 0, 30, Style.fitSize(label, 12, w - 2))
            elseif left > 0 or not l.def.tidy then  -- how many are left, on a badge
                local x, y = size * 0.5, dy - size * 0.46
                Style.color(left == 0 and Style.button or Style.glyph)
                love.graphics.circle("fill", x, y, 10, 24)
                Style.color(left == 0 and Style.mute or Style.bg)
                Style.textC(tostring(left), x, y, 13)
            end
        end)
    end
    local hint = view.layout.hint
    if hint then
        -- What the next tap shows is no surprise: a question, then pieces of the answer
        local label = l.asked == 0 and "Hint" or "Show a piece"
        button(hint, function(w)
            Style.color(Style.button)
            love.graphics.circle("fill", 0, -10, 23, 40)
            Style.color(Style.button_edge)
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("line", 0, -10, 23, 40)
            Style.color(Style.glyph)
            Style.icon("hint", 0, -10, 26)
            Style.color(Style.silver)
            Style.textC(label, 0, 27, Style.fitSize(label, 12, w - 2))
        end)
    end
end

-- Solved. The board stays in view and keeps running, so players can enjoy what they made.
-- For the last level of a chapter its ten rings light up here, one after the other.
local function drawWon(view)
    local L, count = view.layout, 0
    for _, level in ipairs(Levels.LIST) do if view.solved[level.id] then count = count + 1 end end
    local all = count == #Levels.LIST
    local cx, cy = L.sw / 2, L.dock.y + 32
    local chapter = view.won.chapter
    view.won.t = view.won.t or view.time
    local wonT = view.time - view.won.t
    if all then
        Style.color(Style.glyph)
        Style.textC("All 50 solved.", cx, cy, 21)
    elseif chapter then
        for i = 1, Levels.PER_CHAPTER do
            local t = Levels.read(Levels.LIST[(chapter - 1) * Levels.PER_CHAPTER + i]).rings[1].target
            local c = Style.light(t.r, t.g, t.b)
            local k = calm(view) and 1 or math.max(0, math.min(1, (wonT - (i - 1) * 0.055) / 0.15))
            local x = cx + (i - 5.5) * 25
            Style.color(c, 0.30)
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("line", x, cy, 8, 24)
            Style.glowSpot(x, cy, 20, c, 0.5 * k)
            Style.color(c, k)
            love.graphics.setLineWidth(3.5)
            love.graphics.circle("line", x, cy, 8, 24)
        end
    else
        Style.color(Style.white, 0.9)
        love.graphics.setLineWidth(2.5)
        love.graphics.circle("line", cx, cy, 17, 40)
        drawCheck(cx, cy, 22, Style.white)
    end
    for _, r in ipairs(L.won) do
        if r.id == "next" then
            primary(r, Levels.after(view.level.number, view.solved) and "Next" or "Levels")
        else
            button(r, function(w, h)
                plate(w, h, Style.button, 14, Style.button_edge)
                Style.color(Style.glyph)
                Style.textC("Stay", 0, 0, 17)
            end)
        end
    end
end

-- One side of an orb. Both states look switched on, because both do something: a solid
-- arrow away from the orb where light leaves, a flat edge against it where light goes in.
local function sideToggle(config, face, w, h)
    local on = false
    for _, f in ipairs(config.outputs) do on = on or f == face end
    local dx, dy = Style.dir(face)
    if on then
        plate(w - 4, h - 4, Style.glyph, 12)
        Style.color(Style.bg)
        love.graphics.setLineWidth(5)
        love.graphics.line(-dx * 10, -dy * 10, dx * 4, dy * 4)
        Style.arrow(dx * 14, dy * 14, dx, dy, 12, 10)
    else
        plate(w - 4, h - 4, Style.button, 12, Style.button_edge)
        Style.color(Style.glyph)
        love.graphics.setLineWidth(5)
        love.graphics.line(-dx * 9 - dy * 11, -dy * 9 + dx * 11, -dx * 9 + dy * 11, -dy * 9 - dx * 11)
    end
end

local function drawInspector(view)
    local L, sel = view.layout, view.selected
    local cell = view.grid:get(sel.x, sel.y)
    if not cell then return end
    local info = Pieces.INFO[cell.type]
    local fixed = view.level and view.level.fixed[sel.x .. "," .. sel.y]
    -- A line about it, until the player has found out
    local text = info.text and not (view.known and view.known[info.known]) and info.text or nil
    local isOrb = cell.type == "ORB" and not fixed
    local tx, ty = L.margin + 76, L.dock.y + (text and 25 or 36)
    if isOrb then
        local c = Layout.orbCross(L)
        tx, ty = c.x + c.w + 16, L.dock.y + (text and 20 or 34)
    else
        Pieces.draw(cell.type, cell.config, L.margin + 40, L.dock.y + 36, 48)
    end
    Style.color(Style.glyph)
    Style.textL(info.name, tx, ty, 16)
    if fixed then
        local f = Style.font(16)
        Style.color(Style.mute)
        Style.icon("lock", tx + (f and f:getWidth(info.name) or 0) + 16, ty, 17)
    end
    if text then
        Style.color(Style.silver)
        Style.textL(text, tx, ty + 21, Style.fitSize(text, 14, L.sw - L.margin - 14 - tx))
    end
    if fixed then return end

    for _, r in ipairs(Layout.inspectorButtons(L, cell.type, view.level ~= nil)) do
        button(r, function(w, h)
            local side = r.id:match("^out_(%a)$")
            if side then
                sideToggle(cell.config, side, w, h)
                return pointAt(view, r.id, w - 4, h - 4, 13)
            end
            plate(w, h, Style.button, 14, Style.button_edge)
            pointAt(view, r.id, w, h, 15)
            local ch = r.id:match("^color_(%a)$")
            if ch then
                local on = (cell.config.color or "R") == ch
                Style.color(Style[ch])
                love.graphics.circle("fill", 0, 0, on and 16 or 13)
                if view.prefs and view.prefs.shapes then
                    Style.color(Style.bg)
                    Style.symbol(ch, 0, 0, on and 7 or 5.5)
                end
                if on then
                    Style.color(Style.white)
                    love.graphics.setLineWidth(2.5)
                    love.graphics.circle("line", 0, 0, 20)
                end
            elseif r.id == "delete" and view.level and view.level.def.tidy then      -- the goal, not a loss
                drawReturn(0, -1, 24, Style.glyph)
            elseif r.id == "delete" then
                Style.color(Style.danger)
                Style.icon("delete", 0, 0, 24)
            else
                Style.color(Style.glyph)
                local label = r.id == "flip" and "Flip" or "Rotate"
                if r.id == "look" then label = cell.config.look == "glass" and "Steel" or "Glass" end
                iconLabel(r.id, label, w, 16)
            end
        end)
    end
    if isOrb then
        local c = Layout.orbCross(L)
        Pieces.draw(cell.type, cell.config, c.x + c.w / 2, c.y + c.h / 2, 46)
    end
end

local function drawDropZone(view)
    local L, d = view.layout, view.drag
    if not d then return end
    local existing = d.from ~= nil
    local hot = d.overTrash
    local x, y, w, h = L.margin + 12, L.dock.y + 14, L.sw - L.margin * 2 - 24, L.dock.h - 28
    local back = existing and view.level and view.level.def.tidy       -- it has to go back: that is the goal
    local c = back and Style.glyph or existing and Style.danger or Style.mute
    Style.color(c, hot and 0.22 or 0.07)
    love.graphics.rectangle("fill", x, y, w, h, 18, 18)
    Style.color(c, hot and 1 or 0.7)
    love.graphics.setLineWidth(hot and 2.5 or 1.5)
    love.graphics.rectangle("line", x, y, w, h, 18, 18)
    Style.color(c)
    if back then drawReturn(L.sw / 2, y + h / 2 - 14, 32, c)
    elseif existing then Style.icon("delete", L.sw / 2, y + h / 2 - 12, 28) end
    Style.textC(back and "Return to tray" or existing and (hot and "Release to delete" or "Delete") or "Cancel",
        L.sw / 2, y + h / 2 + (existing and 18 or 0), 14)
end

-- The way back to an empty board, or to how it was: asked down here, far from the button in
-- the corner, so that a nervous double tap up there can't do it
local function drawConfirm(view)
    local L, mine = view.layout, not view.level and not view.example
    Style.color(Style.glyph)
    Style.textC(mine and "Clear this board?" or view.level and "Reset this level?" or "Reset this example?", L.sw / 2, L.dock.y + 32, 18)
    for _, r in ipairs(L.confirm) do
        button(r, function(w, h)
            local yes = r.id == "reset_yes"
            plate(w, h, Style.button, 14, Style.button_edge)
            if yes then
                Style.color(Style.danger, 0.28)
                love.graphics.rectangle("fill", -w / 2, -h / 2, w, h, 14, 14)
                Style.color(Style.danger)
                love.graphics.setLineWidth(1.5)
                love.graphics.rectangle("line", -w / 2, -h / 2, w, h, 14, 14)
            end
            Style.color(Style.glyph)
            Style.textC(not yes and "Cancel" or mine and "Clear" or "Reset", 0, 0, 17)
        end)
    end
end

local function drawDock(view)
    local r = view.layout.dock
    Style.color(Style.dock)
    love.graphics.rectangle("fill", r.x - Style.BLEED, r.y, r.w + Style.BLEED * 2, r.h + Style.BLEED)
    Style.color(Style.tile_hi)
    love.graphics.setLineWidth(1)
    love.graphics.line(r.x - Style.BLEED, r.y, r.x + r.w + Style.BLEED, r.y)

    local ease = 1 - (1 - dockT) ^ 3
    love.graphics.push()
    love.graphics.translate(0, (1 - ease) * 10)
    -- Drawn from the live view, not dockMode, so it can't lag a frame behind input
    local mode = wantedDock(view)
    Style.withAlpha(mode == dockMode and ease or 0, function()
        if mode == "drag" then drawDropZone(view)
        elseif mode == "inspect" then drawInspector(view)
        elseif mode == "won" then drawWon(view)
        elseif mode == "confirm" then drawConfirm(view)
        else drawTray(view) end
    end)
    love.graphics.pop()
end

-- ── Full-screen panels ───────────────────────────────────────────────────────

local function panel(p)
    Style.color(Style.dock)
    love.graphics.rectangle("fill", p.x, p.y, p.w, p.h, 24, 24)
    Style.color(Style.button_edge)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", p.x, p.y, p.w, p.h, 24, 24)
    -- Light catching the top edge, as on the pieces
    local x, w, n = p.x + 26, p.w - 52, 40
    for i = 0, n - 1 do
        local t = (i + 0.5) / n
        Style.color(Style.white, 0.75 * math.sin(t * math.pi) * (1 - 0.6 * t))
        love.graphics.rectangle("fill", x + w * i / n, p.y - 0.5, w / n, 1.25)
    end
end

UI.drawSmallBoard = nil     -- set by renderer.lua: draws view.demo

-- The one card there is: rings in parts count flashes. With reduced motion, three rings side
-- by side show the same thing standing still.
local function drawCard(view)
    local L = view.layout
    local p, b = L.card, L.cardBoard
    panel(p)
    if calm(view) then
        for i = 1, 3 do
            local x, y, r = L.sw / 2 + (i - 2) * 84, b.y + b.h / 2, 21
            for k = 0, 2 do
                local from = math.pi + 0.5 + k * 1.86
                Style.color(Style.R, k < i and 1 or 0.45)
                love.graphics.setLineWidth(k < i and 7 or 2)
                love.graphics.arc("line", "open", x, y, r, from, from + 1.62, 16)
            end
            if i < 3 then
                Style.color(Style.silver)
                love.graphics.setLineWidth(2)
                love.graphics.line(x + 39, y - 5, x + 44, y, x + 39, y + 5)
            end
        end
    elseif view.demo and UI.drawSmallBoard then
        UI.drawSmallBoard(view.demo, b)
    end
    local cy = (b.y + b.h + L.cardClose.y) / 2
    Style.color(Style.glyph, 0.95)
    Style.textC("Each flash fills one part.", L.sw / 2, cy - 11, Style.fitSize("Each flash fills one part.", 16, p.w - 30))
    Style.textC("Changes restart the count.", L.sw / 2, cy + 12, Style.fitSize("Changes restart the count.", 16, p.w - 30))
    primary(L.cardClose, "Play")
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
    drawHud(view)
    drawLine(view)
    drawDock(view)
    if not view.screen and not view.confirm then drawDemo(view) end
end

function UI.drawOverlay(view)
    if view.layout.turned then
        drawTurn(view)
    elseif view.screen == "card" then
        local ease = calm(view) and 1 or 1 - (1 - overlayT) ^ 3
        W.background(view.layout, 0.80 * ease)
        love.graphics.push()
        love.graphics.translate(0, (1 - ease) * 14)
        Style.withAlpha(ease, function() drawCard(view) end)
        love.graphics.pop()
    end
end

return UI

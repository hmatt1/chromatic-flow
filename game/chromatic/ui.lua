-- Pause button, dock (tray / inspector / delete zone / solved), hints, the opening demo,
-- and the pause, help, level list, new piece and turn-your-phone screens.

local Style   = require "game.chromatic.style"
local Pieces  = require "game.chromatic.pieces"
local Layout  = require "game.chromatic.layout"
local Goals   = require "game.chromatic.goals"
local Coach   = require "game.chromatic.coach"
local Examples = require "game.chromatic.examples"
local Levels  = require "game.chromatic.level_book"

local UI = {}

local NOTE_TIME = 4                      -- how long the line about a tapped ring stays
local HINT_DELAY, HINT_TIME = 1.2, 8     -- wait before a "why isn't this working" hint, and its total time

local dockMode, dockT = "tray", 1     -- dockT eases 0 -> 1 after the dock changes
local pressT = {}                     -- button id -> 0..1 press amount
local overlayT = 0
local trouble, troubleT, shownT = nil, 0, {}
local demoT = 0
local demoMove
local lesson, pulse = {}, 1           -- what coach.lua says, and how bright what it points at is now

function UI.reset()
    dockMode, dockT, pressT = "tray", 1, {}
    overlayT = 0
    trouble, troubleT, shownT = nil, 0, {}
    demoT = 0
end

local function calm(view) return view.prefs and view.prefs.calm end

local function wantedDock(view)
    if view.drag then return "drag" end
    if view.selected and view.grid:get(view.selected.x, view.selected.y) then return "inspect" end
    if view.won then return "won" end
    return "tray"
end

-- The first target whose light arrives but won't do: kind, message
local function findTrouble(view)
    for _, hole in ipairs(view.grid:getHoles()) do
        local state = not hole.flashes and Goals.state(hole, view.beams)
        if state == "wrong_color" then         -- tapping the ring says what to change
            return state, "This ring needs " .. Goals.colorName(hole.target) .. " light"
        elseif state == "wrong_side" then
            return state, "Light must enter from the arrow side"
        elseif state == "faint" then
            return state, hole.min and "This ring needs brighter light" or "This light is too faint"
        end
    end
end

-- The first move to show: a piece and the cell it goes to. In the sandbox a Light, before
-- anything is built; on the first level its Mirror.
function demoMove(view)
    local l = view.level
    if view.selected then return nil end
    if not l then
        return not view.built and next(view.grid.cells) == nil and "SOURCE" or nil
    end
    local p = Levels.read(l.def).solution[1]
    if l.number == 1 and l.left[p.type] == 1 and l.asked < 2 then return p.type, p.x, p.y end
end

function UI.update(view, dt)
    local mode = wantedDock(view)
    if mode ~= dockMode then dockMode, dockT = mode, 0 end
    dockT = calm(view) and 1 or math.min(1, dockT + dt * 7)
    if view.pressed then pressT[view.pressed] = 1 end
    for id, v in pairs(pressT) do
        if id ~= view.pressed then
            v = v - dt * 7
            pressT[id] = v > 0 and v or nil
        end
    end
    overlayT = view.paused and math.min(1, overlayT + dt * 7) or 0
    if view.paused or view.layout.turned then return end

    demoT = demoMove(view) and not view.drag and not view.armed and demoT + dt or 0

    -- What to teach now, for the tip line, the buttons and the board alike
    local text, buttons, cell = Coach.next(view)
    lesson.text, lesson.buttons, lesson.cell = text, buttons, cell
    view.lesson = lesson
    pulse = calm(view) and 1 or 0.5 + 0.5 * math.sin((view.time or 0) * 5)

    local kind = findTrouble(view)
    if kind ~= trouble then trouble, troubleT = kind, 0 end
    if kind then
        troubleT = troubleT + dt
        if troubleT > HINT_DELAY then shownT[kind] = (shownT[kind] or 0) + dt end
    end
end

local function pressScale(id) return 1 - 0.07 * (pressT[id] or 0) end

-- Runs fn with the rect's centre as the origin, shrunk while pressed
local function button(r, fn)
    love.graphics.push()
    love.graphics.translate(r.x + r.w / 2, r.y + r.h / 2)
    love.graphics.scale(pressScale(r.id))
    fn(r.w, r.h)
    love.graphics.pop()
end

local function plate(w, h, c, radius, edge)
    radius = radius or 14
    Style.color(c)
    love.graphics.rectangle("fill", -w / 2, -h / 2, w, h, radius, radius)
    if edge then
        Style.color(edge)
        love.graphics.setLineWidth(1)
        love.graphics.rectangle("line", -w / 2, -h / 2, w, h, radius, radius)
    end
end

local function primary(r, label)
    button(r, function(w, h)
        plate(w, h, Style.glyph)
        Style.color(Style.bg)
        Style.textC(label, 0, 0, 17)
    end)
end

-- Icon and label centred together; just the icon if both don't fit
local function iconLabel(icon, label, w, size)
    local f = Style.font(size)
    local tw = f and f:getWidth(label) or 0
    if tw + 30 + 16 <= w then
        Style.icon(icon, -(tw + 30) / 2 + 11, 0, 22)
        Style.textL(label, -(tw + 30) / 2 + 30, 0, size)
    else
        Style.icon(icon, 0, 0, 24)
    end
end

-- ── Top bar ──────────────────────────────────────────────────────────────────

-- The largest size, up to `size`, at which str takes no more than two lines
local function twoLines(str, size, w)
    while true do
        local f = Style.font(size)
        if not f or not f.getWrap then return size, 1, 14 end
        local lines = #select(2, f:getWrap(str, w))
        if lines <= 2 or (size - 1) * Style.textScale < Style.MIN_TEXT then return size, lines, f:getHeight() end
        size = size - 1
    end
end

local function drawHud(view)
    local L = view.layout
    Style.color(Style.glyph, 0.85)
    button(L.pause, function() Style.icon("pause", 0, 0, 28) end)
    button(L.list, function() Style.icon("examples", 0, 0, 28) end)
    local l, e = view.level, view.example
    if not l and not e then return end
    local w = L.sw - L.margin * 2 - 124
    local name, text = l and l.number .. ".  " .. l.def.name or e.name, l and l.def.goal or e.text
    Style.color(Style.glyph)
    Style.textC(name, L.sw / 2, 14, Style.fitSize(name, 16, w))
    local size = twoLines(text, l and 14 or 13, w)
    Style.color(Style.silver)
    Style.textWrap(text, (L.sw - w) / 2, 26, w, size, "center")
end

-- An outline around a button that coach.lua points at
local function pointAt(id, w, h, radius)
    if not (lesson.buttons and lesson.buttons[id]) then return end
    Style.color(Style.white, 0.25 + 0.75 * pulse)
    love.graphics.setLineWidth(2.5)
    local grow = 1 + 2 * pulse
    love.graphics.rectangle("line", -w / 2 - grow, -h / 2 - grow, w + grow * 2, h + grow * 2, radius, radius)
end

-- ── Hints ────────────────────────────────────────────────────────────────────

-- How a ring that must flash fast is doing: "2 of 4 flashes, 8 seconds left"
local function flashTimer(view)
    for _, ring in ipairs(view.grid:getHoles()) do
        local n = ring.within and view.goals and view.goals:count(ring) or 0
        if n > 0 then
            local left = math.max(0, math.ceil(ring.within - (view.goals.clock - view.goals.times[ring][1])))
            return n .. " of " .. ring.flashes .. " flashes, " .. left .. (left == 1 and " second" or " seconds") .. " left"
        end
    end
end

-- The line to show, and a piece to picture next to it
local function hint(view)
    if view.paused or view.drag then return nil end
    local l = view.level
    if l and view.won then return nil end
    if view.note and (view.time or 0) - view.note.t < NOTE_TIME then return view.note.text end
    if view.armed then return "Tap a cell to place: " .. Pieces.INFO[view.armed].name end
    local hurry = l and flashTimer(view)
    if l and l.text and l.asked > 1 then return l.text, l.picture end
    if lesson.text then return lesson.text end
    if l and l.text then return l.text end
    if hurry then return hurry end
    if not l and next(view.grid.cells) == nil then
        return not view.built and "Drag a Light onto the board" or nil
    end
    if trouble and troubleT > HINT_DELAY and (shownT[trouble] or 0) < HINT_TIME then
        local what, msg = findTrouble(view)
        if what == "wrong_color" and view.known and not view.known.ring then return "Tap the ring to see what it needs" end
        return msg
    end
    return l and (Coach.remark(view) or l.def.tip)
end

local function drawHint(view)
    local str, picture = hint(view)
    if not str then return end
    local L = view.layout
    local size, lines, lineH = Style.fitSize(str, 15, L.sw - 64), 1, 0
    local f = Style.font(size)
    if not f then return end
    local w, h = f:getWidth(str) + 32, 36
    if picture then size = Style.fitSize(str, 15, L.sw - 122); w, h = Style.font(size):getWidth(str) + 32, 46 end
    if not picture and w > L.sw - 24 or size < 14 then          -- too long for one line
        w = math.min(L.sw - 24, 400)
        size, lines, lineH = twoLines(str, 14, w - 28)
        h = lines * lineH + 12
    end
    if picture then w = w + 46 end
    local x, y = (L.sw - w) / 2, L.dock.y - h - (L.strip and math.max(3, (L.strip.h - h) / 2) or 8)
    Style.color(Style.button, 0.96)
    local r = math.min(18, h / 2)
    love.graphics.rectangle("fill", x, y, w, h, r, r)
    Style.color(Style.button_edge)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", x, y, w, h, r, r)
    Style.color(Style.glyph)
    if picture then
        Pieces.draw(picture.type, picture.config, x + 30, y + h / 2, 38)
        Style.color(Style.glyph)
        Style.textL(str, x + 60, y + h / 2, size)
    elseif lines > 1 then Style.textWrap(str, x + 14, y + 6, w - 28, size, "center")
    else Style.textC(str, L.sw / 2, y + h / 2, size) end
end

-- Shows the first move instead of describing it: a piece travelling from the tray to the
-- board under a fingertip, until the player makes a move.
local function drawDemo(view)
    local kind, gx, gy = demoMove(view)
    if not kind or demoT < 0.8 or calm(view) or view.pressed then return end
    local t = (demoT - 0.8) % 2.8
    local move = math.max(0, math.min(1, (t - 0.35) / 1.25))
    move = move * move * (3 - 2 * move)
    local a = math.min(1, t / 0.25) * math.min(1, math.max(0, (2.4 - t) / 0.35))
    if a <= 0 then return end
    local L, slot = view.layout, view.layout.tray[1]
    local x0, y0 = slot.x + slot.w / 2, slot.y + slot.h / 2 - 13
    local x1, y1 = L.sw * 0.40, L.play.y + L.play.h * 0.62
    if gx then x1, y1 = view.cam:cellCentre(gx, gy); y1 = y1 + 30 end
    local x, y = x0 + (x1 - x0) * move, y0 + (y1 - y0) * move
    local lift = 30 * math.min(1, move * 4)
    Pieces.draw(kind, view.configs[kind], x, y - lift, 46, { alpha = a * 0.9 })
    Style.color(Style.white, 0.20 * a)
    love.graphics.circle("fill", x, y + 14, 20)
    Style.color(Style.white, 0.75 * a)
    love.graphics.setLineWidth(2)
    love.graphics.circle("line", x, y + 14, 20)
end

-- ── Dock ─────────────────────────────────────────────────────────────────────

local function drawTray(view)
    for _, r in ipairs(view.layout.tray) do
        local armed = view.armed == r.type
        local size = math.min(r.w * 0.98, 52)
        local label = Pieces.INFO[r.type].label
        local left = view.level and (view.level.left[r.type] or 0)
        button(r, function(w, h)
            if armed then plate(math.min(w - 4, 72), h, Style.tile_hi, 12, Style.glyph) end
            pointAt(r.id, math.min(w - 10, 72), h - 6, 14)
            Pieces.draw(r.type, view.configs[r.type], 0, -13, size, { alpha = left == 0 and 0.22 or 1 })
            Style.color(armed and Style.glyph or left == 0 and Style.mute or Style.silver)
            Style.textC(label, 0, 30, Style.fitSize(label, 12, w - 2))
            if left then                         -- how many are left, on a badge
                local x, y = size * 0.5, -13 - size * 0.46
                Style.color(left == 0 and Style.button or Style.glyph)
                love.graphics.circle("fill", x, y, 10, 24)
                Style.color(left == 0 and Style.mute or Style.bg)
                Style.textC(tostring(left), x, y, 13)
            end
        end)
    end
    local hint = view.layout.hint
    if hint then
        button(hint, function(w)
            Style.color(Style.button)
            love.graphics.circle("fill", 0, -13, 23, 40)
            Style.color(Style.button_edge)
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("line", 0, -13, 23, 40)
            Style.color(Style.glyph)
            Style.icon("hint", 0, -13, 26)
            Style.color(Style.silver)
            Style.textC("Hint", 0, 30, Style.fitSize("Hint", 12, w - 2))
        end)
    end
end

-- The level is solved. The board stays in view, so the player can enjoy what they made.
local function drawWon(view)
    local L = view.layout
    local last = true
    for _, level in ipairs(Levels.LIST) do last = last and view.solved[level.id] end
    Style.color(Style.glyph)
    Style.textC(last and "All " .. #Levels.LIST .. " levels solved!" or "Solved!", L.sw / 2, L.dock.y + 34, 22)
    for _, r in ipairs(L.won) do
        if r.id == "next" then
            primary(r, last and "All levels" or "Next level")
        else
            button(r, function(w, h)
                plate(w, h, Style.button, 14, Style.button_edge)
                Style.color(Style.glyph)
                Style.textC("Stay here", 0, 0, Style.fitSize("Stay here", 16, w - 12))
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
    local x = L.margin
    local isOrb = cell.type == "ORB" and not (view.level and view.level.fixed[sel.x .. "," .. sel.y])
    if isOrb then
        local c = Layout.orbCross(L)
        local tx = c.x + c.w + 16
        local w = L.sw - x - 14 - tx
        Style.color(Style.glyph)
        Style.textL(info.name, tx, L.dock.y + 16, 17)
        Style.color(Style.silver)
        Style.textWrap(info.text, tx, L.dock.y + 27, w, Style.fitSize(info.text, 13, w * 1.8))
    else
        Pieces.draw(cell.type, cell.config, x + 40, L.dock.y + 36, 48)
        Style.color(Style.glyph)
        Style.textL(info.name, x + 76, L.dock.y + 25, 17)
        Style.color(Style.silver)
        Style.textL(info.text, x + 76, L.dock.y + 47, Style.fitSize(info.text, 14, L.sw - x * 2 - 76 - 12))
    end

    if view.level and view.level.fixed[sel.x .. "," .. sel.y] then
        local str, y = "Part of the level. It stays where it is.", L.dock.y + 93
        Style.color(Style.mute)
        local size = Style.fitSize(str, 14, L.sw - x * 2 - 70)
        local f = Style.font(size)
        local w = f and f:getWidth(str) or 0
        Style.icon("lock", L.sw / 2 - w / 2 - 6, y, 18)
        Style.textL(str, L.sw / 2 - w / 2 + 10, y, size)
        return
    end
    for _, r in ipairs(Layout.inspectorButtons(L, cell.type)) do
        button(r, function(w, h)
            local side = r.id:match("^out_(%a)$")
            if side then
                sideToggle(cell.config, side, w, h)
                return pointAt(r.id, w - 4, h - 4, 13)
            end
            plate(w, h, Style.button, 14, Style.button_edge)
            pointAt(r.id, w, h, 15)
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
            elseif r.id == "delete" then
                Style.color(Style.danger)
                Style.icon("delete", 0, 0, 24)
            else
                Style.color(Style.glyph)
                local label = r.id == "flip" and "Flip" or "Rotate"
                if r.id == "look" then label = cell.config.look == "glass" and "Make it steel" or "Make it glass" end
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
    local c = existing and Style.danger or Style.mute
    Style.color(c, hot and 0.22 or 0.07)
    love.graphics.rectangle("fill", x, y, w, h, 18, 18)
    Style.color(c, hot and 1 or 0.7)
    love.graphics.setLineWidth(hot and 2.5 or 1.5)
    love.graphics.rectangle("line", x, y, w, h, 18, 18)
    Style.color(c)
    if existing then Style.icon("delete", L.sw / 2, y + h / 2 - 12, 28) end
    Style.textC(existing and (hot and "Release to delete" or "Drop here to delete") or "Drop here to cancel",
        L.sw / 2, y + h / 2 + (existing and 18 or 0), 14)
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
        else drawTray(view) end
    end)
    love.graphics.pop()
end

-- ── Full-screen panels ───────────────────────────────────────────────────────

local function dim(view, a)
    local L = view.layout
    Style.color(Style.bg, a)
    love.graphics.rectangle("fill", -Style.BLEED, -Style.BLEED, L.sw + Style.BLEED * 2, L.sh + Style.BLEED * 2)
end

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

local TOGGLES = {
    toggle_sound  = { "Sound", "sound" },
    toggle_shapes = { "Shapes on light", "shapes" },
    toggle_calm   = { "Reduce motion", "calm" },
}

local function drawToggle(r, label, on)
    button(r, function(w)
        Style.color(Style.glyph)
        Style.textL(label, -w / 2 + 4, 0, 16)
        local tw, th, x = 48, 28, w / 2 - 50
        Style.color(on and Style.glyph or Style.button)
        love.graphics.rectangle("fill", x, -th / 2, tw, th, th / 2, th / 2)
        Style.color(on and Style.glyph or Style.button_edge)
        love.graphics.setLineWidth(1.5)
        love.graphics.rectangle("line", x, -th / 2, tw, th, th / 2, th / 2)
        Style.color(on and Style.bg or Style.mute)
        love.graphics.circle("fill", on and x + tw - 14 or x + 14, 0, 10)
    end)
end

local LABELS = {
    help    = { "help", "How to play" },
    clear   = { "delete", "Clear board" },
    exit    = { "back", "Exit" },
}

local function drawPause(view)
    local L = view.layout
    panel(L.pausePanel)
    Style.color(Style.glyph)
    Style.textC("Paused", L.sw / 2, L.pausePanel.y + 30, 20)
    for _, r in ipairs(L.pauseMenu) do
        local t = TOGGLES[r.id]
        if r.id == "resume" then
            primary(r, "Resume")
        elseif t then
            drawToggle(r, t[1], view.prefs and view.prefs[t[2]])
        else
            button(r, function(w, h)
                local sure = r.id == "clear" and view.confirmClear
                local label = r.id == "clear" and (view.example or view.level) and "Reset" or LABELS[r.id][2]
                plate(w, h, Style.button, 14, sure and Style.danger or Style.button_edge)
                Style.color(sure and Style.danger or Style.glyph)
                iconLabel(LABELS[r.id][1], sure and "Tap again" or label, w, 15)
            end)
        end
    end
end

-- Each row pairs a picture from the game with one short line
local HELP = {
    { "Light every ring in its own color to solve a level. Tap a ring to see what it needs.",
      function(x, y)
          Style.color(Style.G)
          love.graphics.setLineWidth(3)
          love.graphics.arc("line", "open", x, y, 14, -math.pi + 0.5, math.pi - 0.5, 32)
          Style.arrow(x - 11, y, 1, 0, 8, 6)
      end },
    { "Light goes into a piece at a flat side and comes out at a point.",
      function(x, y) Pieces.draw("ORB", { outputs = { "N", "E" } }, x, y, 42) end },
    { "Light fades with distance. Move pieces closer together to make it stronger.",
      function(x, y)
          local n = 24
          for i = 0, n - 1 do
              Style.color(Style.R, 1 - 0.85 * i / n)
              local h = 9 * (1 - 0.75 * i / n)
              love.graphics.rectangle("fill", x - 20 + 40 * i / n, y - h / 2, 40 / n, h)
          end
      end },
    { "Boost fills with the light on its bolt. The beam's own color makes it stronger, other colors weaken it.",
      function(x, y)
          Pieces.draw("BOOSTER", { passFace = "W", feedFace = "N", exitFace = "E" }, x, y, 42, { glass = { r = 0, g = 0.8, b = 0 } })
      end },
    { "Tap a piece to select it. Tap or drag the round arrows next to it to turn it.",
      function(x, y) Pieces.draw("MIRROR", { orient = "NW" }, x, y, 42) end },
    { "Pinch or double-tap to zoom. Drop a piece on the tray to delete it.",
      function(x, y)
          Style.color(Style.glyph)
          love.graphics.setLineWidth(2)
          love.graphics.circle("line", x - 9, y + 7, 7)
          love.graphics.circle("line", x + 9, y - 7, 7)
      end },
}

local function drawHelp(view)
    local L = view.layout
    local p = L.helpPanel
    panel(p)
    Style.color(Style.glyph)
    Style.textC("How to play", L.sw / 2, p.y + 28, 20)
    local top, bottom = p.y + 54, L.helpClose.y - 8
    local rowH = (bottom - top) / #HELP
    for i, row in ipairs(HELP) do
        local cy = top + (i - 0.5) * rowH
        row[2](p.x + 40, cy)
        local w = p.w - 74 - 14
        local size, f, lines = 14, nil, 1
        repeat
            f = Style.font(size)
            lines = f and f.getWrap and #select(2, f:getWrap(row[1], w)) or 1
            size = size - 1
        until not f or lines * f:getHeight() <= rowH - 2 or size * Style.textScale < Style.MIN_TEXT
        size = size + 1
        Style.color(Style.glyph, 0.9)
        Style.textWrap(row[1], p.x + 74, cy - (f and lines * f:getHeight() or 0) / 2, w, size)
    end
    primary(L.helpClose, "Got it")
end

local function wide(r, label)
    button(r, function(w, h)
        plate(w, h, Style.button, 14, Style.button_edge)
        Style.color(Style.glyph)
        Style.textC(label, 0, 0, Style.fitSize(label, 17, w - 12))
    end)
end

local function drawExamples(view)
    local L = view.layout
    panel(L.examplesPanel)
    Style.color(Style.glyph)
    Style.textC("Sandbox", L.sw / 2, L.examplesPanel.y + 27, 20)
    local open = view.example and view.example.id or not view.level and "mine"
    for _, r in ipairs(L.examplesList) do
        local id = r.id:match("^open_(.+)$")
        if id then
            local e = Examples.get(id)
            local label = e and e.name or "My board"
            button(r, function(w, h)
                local here = id == open
                plate(w, h, here and Style.tile_hi or Style.button, 12, here and Style.glyph or Style.button_edge)
                Style.color(Style.glyph)
                Style.textC(label, 0, 0, Style.fitSize(label, 15, w - 12))
            end)
        elseif r.id == "resume" then
            primary(r, "Close")
        else
            wide(r, "Levels")
        end
    end
end

-- Each level is a small ring, lit in the colour of its first ring once it is solved
local function drawLevels(view)
    local L = view.layout
    panel(L.levelsPanel)
    local n = 0
    for _, level in ipairs(Levels.LIST) do if view.solved[level.id] then n = n + 1 end end
    Style.color(Style.glyph)
    Style.textL("Levels", L.levelsPanel.x + 18, L.levelsPanel.y + 27, 20)
    local str = n .. " of " .. #Levels.LIST .. " solved"
    local f = Style.font(14)
    Style.color(Style.silver)
    Style.textL(str, L.levelsPanel.x + L.levelsPanel.w - 18 - (f and f:getWidth(str) or 0), L.levelsPanel.y + 28, 14)
    for _, r in pairs(L.chapters) do
        Style.color(Style.mute)
        Style.textL(r.id, r.x + 2, r.y + r.h / 2 + 1, 12)
    end
    for _, r in ipairs(L.levelsList) do
        local i = tonumber(r.id:match("^level_(%d+)$"))
        if i then
            local level = Levels.LIST[i]
            local done, open = view.solved[level.id], Levels.isOpen(i, view.solved)
            local here = view.level and view.level.number == i
            button(r, function(w, h)
                plate(w, h, here and Style.tile_hi or open and Style.button or Style.dock, 12, here and Style.glyph or open and Style.button_edge or Style.tile)
                if done then
                    local t = Levels.read(level).rings[1].target
                    local c, rad = Style.light(t.r, t.g, t.b), math.min(w, h) * 0.40
                    Style.glowSpot(0, 0, rad * 1.9, c, 0.45)
                    Style.color(c, 0.28)
                    love.graphics.circle("fill", 0, 0, rad, 32)
                    Style.color(c)
                    love.graphics.setLineWidth(2.5)
                    love.graphics.circle("line", 0, 0, rad, 32)
                end
                if open then
                    Style.color(Style.glyph)
                    Style.textC(tostring(i), 0, 0, 16)
                else
                    Style.color(Style.mute, 0.55)
                    Style.icon("lock", 0, 0, 16)
                end
            end)
        elseif r.id == "sandbox" then
            wide(r, "Sandbox")
        else
            primary(r, "Close")
        end
    end
end

-- What a new piece does, under a small board where it is at work
local CARD = {
    MIRROR  = "It turns light around a corner, and works on both sides.",
    ORB     = "Light goes in at flat sides, mixes, and comes out at arrows. The four buttons around it change its sides.",
    WALL    = "It stops light.",
    PRISM   = "It splits light into red, green and blue. Each color leaves by its own point.",
    SOURCE  = "Now you place Lights too. Tap one to pick its color.",
    BOOSTER = "Light on the bolt fills it. That color gets stronger, others fade. The beam slowly washes it clear.",
    FLASH   = "Each flash fills one part of the ring. Let the machine run by itself: moving a piece starts the count again.",
}

UI.drawSmallBoard = nil     -- set by renderer.lua: draws view.demo

local function drawCard(view)
    local L, text = view.layout, CARD[view.card]
    if not text then return end
    local p = L.card
    panel(p)
    Style.color(Style.silver)
    local info = Pieces.INFO[view.card]
    Style.textC(info and "New piece" or "New goal", L.sw / 2, p.y + 26, 14)
    Style.color(Style.glyph)
    Style.textC(info and info.label or "Flashing rings", L.sw / 2, p.y + 50, 24)
    if view.demo and UI.drawSmallBoard then UI.drawSmallBoard(view.demo, L.cardBoard) end

    local w = p.w - 40
    local size, f, lines = 15, nil, 1
    repeat
        f = Style.font(size)
        lines = f and f.getWrap and #select(2, f:getWrap(text, w)) or 1
        size = size - 1
    until not f or lines <= 3 or size * Style.textScale < Style.MIN_TEXT
    local h = f and lines * f:getHeight() or 0
    local top, bottom = L.cardBoard.y + L.cardBoard.h, L.cardClose.y
    Style.color(Style.glyph, 0.92)
    Style.textWrap(text, p.x + 20, (top + bottom - h) / 2, w, size + 1, "center")
    primary(L.cardClose, "Got it")
end

local function drawTurn(view)
    local L = view.layout
    dim(view, 0.96)
    Style.color(Style.glyph)
    Style.icon("turn", L.sw / 2, L.sh / 2 - 24, 48)
    Style.textC("Turn your phone upright to play", L.sw / 2, L.sh / 2 + 30, 17)
end

-- ── Entry points ─────────────────────────────────────────────────────────────

function UI.draw(view)
    drawHud(view)
    drawHint(view)
    drawDock(view)
    if not view.paused then drawDemo(view) end
end

function UI.drawOverlay(view)
    if view.layout.turned then
        drawTurn(view)
    elseif view.paused then
        local ease = calm(view) and 1 or 1 - (1 - overlayT) ^ 3
        dim(view, 0.80 * ease)
        love.graphics.push()
        love.graphics.translate(0, (1 - ease) * 14)
        Style.withAlpha(ease, function()
            if view.paused == "help" then drawHelp(view)
            elseif view.paused == "examples" then drawExamples(view)
            elseif view.paused == "levels" then drawLevels(view)
            elseif view.paused == "card" then drawCard(view)
            else drawPause(view) end
        end)
        love.graphics.pop()
    end
end

return UI

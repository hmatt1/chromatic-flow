-- Pause button, dock (tray / inspector / delete zone), hints, the opening demo, and the
-- pause, help and turn-your-phone screens.

local Style   = require "game.chromatic.style"
local Pieces  = require "game.chromatic.pieces"
local Layout  = require "game.chromatic.layout"
local Status  = require "game.chromatic.status"
local Examples = require "game.chromatic.examples"

local UI = {}

local HINT_DELAY, HINT_TIME = 1.2, 8     -- wait before a "why isn't this working" hint, and its total time

local dockMode, dockT = "tray", 1     -- dockT eases 0 -> 1 after the dock changes
local pressT = {}                     -- button id -> 0..1 press amount
local overlayT = 0
local trouble, troubleT, shownT = nil, 0, {}
local demoT = 0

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
    return "tray"
end

-- The first target whose light arrives but can't score: kind, message
local function findTrouble(view)
    for _, hole in ipairs(view.grid:getHoles()) do
        local state = Status.target(hole, view.beams)
        if state == "wrong_color" then
            return "wrong_color", "This ring needs " .. Status.recipe(hole.target)
        elseif state == "wrong_side" then
            return "wrong_side", "Light must enter from the arrow side"
        end
    end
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

    demoT = not view.built and next(view.grid.cells) == nil and not view.drag and not view.armed and demoT + dt or 0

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

local function drawHud(view)
    local L = view.layout
    Style.color(Style.glyph, 0.85)
    button(L.pause, function() Style.icon("pause", 0, 0, 28) end)
    button(L.examples, function() Style.icon("examples", 0, 0, 28) end)
    local e = view.example
    if not e then return end
    local w = L.sw - L.margin * 2 - 124
    Style.color(Style.glyph)
    Style.textC(e.name, L.sw / 2, 14, Style.fitSize(e.name, 16, w))
    -- As big as fits in two lines
    local size, f = 13, nil
    repeat
        f = Style.font(size)
        size = size - 1
    until not f or not f.getWrap or #select(2, f:getWrap(e.text, w)) <= 2 or size * Style.textScale < Style.MIN_TEXT
    Style.color(Style.silver)
    Style.textWrap(e.text, (L.sw - w) / 2, 26, w, size + 1, "center")
end

-- ── Hints ────────────────────────────────────────────────────────────────────

local function hint(view)
    if view.paused or view.drag then return nil end
    if view.armed then return "Tap a cell to place: " .. Pieces.INFO[view.armed].name end
    if next(view.grid.cells) == nil then
        return not view.built and "Drag a Light onto the board" or nil
    end
    if trouble and troubleT > HINT_DELAY and (shownT[trouble] or 0) < HINT_TIME then
        local _, msg = findTrouble(view)
        return msg
    end
end

local function drawHint(view)
    local str = hint(view)
    if not str then return end
    local L = view.layout
    local size = Style.fitSize(str, 15, L.sw - 64)
    local f = Style.font(size)
    if not f then return end
    local w, h = f:getWidth(str) + 32, 36
    local x, y = (L.sw - w) / 2, L.dock.y - h - 8
    Style.color(Style.button, 0.96)
    love.graphics.rectangle("fill", x, y, w, h, h / 2, h / 2)
    Style.color(Style.button_edge)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", x, y, w, h, h / 2, h / 2)
    Style.color(Style.glyph)
    Style.textC(str, L.sw / 2, y + h / 2, size)
end

-- Shows the first move instead of describing it: a Light travelling from the
-- tray to the board under a fingertip, until the player makes a move.
local function drawDemo(view)
    if demoT < 0.8 or calm(view) or view.pressed then return end
    local t = (demoT - 0.8) % 2.8
    local move = math.max(0, math.min(1, (t - 0.35) / 1.25))
    move = move * move * (3 - 2 * move)
    local a = math.min(1, t / 0.25) * math.min(1, math.max(0, (2.4 - t) / 0.35))
    if a <= 0 then return end
    local L, slot = view.layout, view.layout.tray[1]
    local x0, y0 = slot.x + slot.w / 2, slot.y + slot.h / 2 - 13
    local x1, y1 = L.sw * 0.40, L.play.y + L.play.h * 0.62
    local x, y = x0 + (x1 - x0) * move, y0 + (y1 - y0) * move
    local lift = 30 * math.min(1, move * 4)
    Pieces.draw("SOURCE", view.configs.SOURCE, x, y - lift, 46, { alpha = a * 0.9 })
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
        button(r, function(w, h)
            if armed then plate(math.min(w - 4, 72), h, Style.tile_hi, 12, Style.glyph) end
            Pieces.draw(r.type, view.configs[r.type], 0, -13, size)
            Style.color(armed and Style.glyph or Style.silver)
            Style.textC(label, 0, 30, Style.fitSize(label, 12, w - 2))
        end)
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
    local isOrb = cell.type == "ORB"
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

    for _, r in ipairs(Layout.inspectorButtons(L, cell.type)) do
        button(r, function(w, h)
            local side = r.id:match("^out_(%a)$")
            if side then return sideToggle(cell.config, side, w, h) end
            plate(w, h, Style.button, 14, Style.button_edge)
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

local function primary(r, label)
    button(r, function(w, h)
        plate(w, h, Style.glyph)
        Style.color(Style.bg)
        Style.textC(label, 0, 0, 17)
    end)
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
                local label = r.id == "clear" and view.example and "Reset" or LABELS[r.id][2]
                plate(w, h, Style.button, 14, sure and Style.danger or Style.button_edge)
                Style.color(sure and Style.danger or Style.glyph)
                iconLabel(LABELS[r.id][1], sure and "Tap again" or label, w, 15)
            end)
        end
    end
end

-- Each row pairs a picture from the game with one short line
local HELP = {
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
    { "Tap a piece to select it. Tap again to rotate.",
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

local function drawExamples(view)
    local L = view.layout
    panel(L.examplesPanel)
    Style.color(Style.glyph)
    Style.textC("Examples", L.sw / 2, L.examplesPanel.y + 27, 20)
    local open = view.example and view.example.id or "mine"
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
        else
            primary(r, "Close")
        end
    end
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
            else drawPause(view) end
        end)
        love.graphics.pop()
    end
end

return UI

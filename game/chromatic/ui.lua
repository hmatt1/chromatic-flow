-- HUD, dock (tray / inspector / delete zone), hints, the opening demo, and the
-- pause, help, turn-your-phone and game-over screens.

local Style   = require "game.chromatic.style"
local Pieces  = require "game.chromatic.pieces"
local Layout  = require "game.chromatic.layout"
local Status  = require "game.chromatic.status"
local Session = require "game.chromatic.session"

local UI = {}

local HINT_DELAY, HINT_TIME = 1.2, 8     -- wait before a "why isn't this working" hint, and its total time

-- A short dip while rearranging pieces is normal, so the countdown shows from here
UI.WARN_LEFT = 8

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
    if view.paused or view.gameOver or view.layout.turned then return end

    demoT = view.session.elapsed == 0 and next(view.grid.cells) == nil and not view.drag and not view.armed and demoT + dt or 0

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

-- ── HUD ──────────────────────────────────────────────────────────────────────

-- The most urgent thing the player should know, or nil
local function alert(view)
    local left = Session.timeLeft(view.session)
    if left and left <= UI.WARN_LEFT then
        return string.format("Going dark! %d seconds left", math.ceil(left))
    end
    local broken, over = false, false
    for _, vs in pairs(view.session.vertexStates or {}) do
        if vs.collapsed then broken = true
        elseif vs.overloadTime > 0 then over = true end
    end
    if over then return "Overload! Move or split the light" end
    if broken then return "Tap the broken piece to fix it" end
end

local function drawHud(view)
    local L, s = view.layout, view.session
    Style.color(Style.glyph, 0.85)
    button(L.pause, function() Style.icon("pause", 0, 0, 28) end)
    button(L.undo, function()
        Style.color(Style.glyph, view.canUndo and 0.85 or 0.28)
        Style.icon("undo", 0, 0, 26)
    end)

    local room = L.sw - L.margin * 2 - 124
    Style.color(Style.white)
    Style.textC(tostring(math.floor(s.totalScore)), L.sw / 2, 22, 28)
    local msg = alert(view)
    if msg then
        Style.color(Style.warn)
        Style.textC(msg, L.sw / 2, 48, Style.fitSize(msg, 14, room))
    else
        -- Power is what breaks pieces, so it has the middle and the brightest text; what
        -- it earns is on its left, and the best score, which can wait, on its right.
        local best = "Best " .. math.max(view.best or 0, math.floor(s.totalScore))
        local rate, power = string.format("+%.1f/s", view.rate or 0), string.format("Power %.1fx", s.gamma)
        local mid, gap = L.sw / 2, 12
        local f = Style.font(14)
        local half = f and f:getWidth(power) / 2 or 0
        Style.color(Style.glyph)
        Style.textC(power, mid, 48, 14)
        local w = room / 2 - half - gap         -- space on each side of it
        Style.color(Style.silver)
        if Style.textFits(rate, 13, w) then Style.textC(rate, mid - half - gap - w / 2, 48, 13) end
        Style.color(Style.mute)
        if Style.textFits(best, 12, w) then Style.textC(best, mid + half + gap + w / 2, 48, 12) end
    end
end

-- ── Hints ────────────────────────────────────────────────────────────────────

local function hint(view)
    if view.gameOver or view.paused or view.drag then return nil end
    if view.armed then return "Tap a cell to place: " .. Pieces.INFO[view.armed].name end
    if alert(view) then return nil end          -- one message at a time, the urgent one
    if next(view.grid.cells) == nil then
        return view.session.elapsed == 0 and "Drag a Light onto the board" or nil
    end
    if trouble and troubleT > HINT_DELAY and (shownT[trouble] or 0) < HINT_TIME then
        local _, msg = findTrouble(view)
        return msg
    end
    if (view.rate or 0) <= 0 and view.session.elapsed < 45 then
        return "Aim light into a ring, from its arrow side"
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
                iconLabel("rotate", "Rotate", w, 16)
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

-- A light whose beam is running out
local function fadingLight(cx, cy, color, k)
    local x, n = cx - 52, 40
    local c = Style[color]
    Style.glowSpot(x, cy, 44, c, 0.55 * k)
    for i = 0, n - 1 do
        local t = i / n
        Style.color(c, (1 - t) ^ 1.6 * k)
        local h = 5.5 * (1 - 0.75 * t)
        love.graphics.rectangle("fill", x + 18 + 104 * t, cy - h / 2, 104 / n, h)
    end
    Pieces.draw("SOURCE", { color = color, dir = "E" }, x, cy, 42, { alpha = 0.45 + 0.55 * k })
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
    restart = { "restart", "Restart" },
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
                plate(w, h, Style.button, 14, Style.button_edge)
                Style.color(Style.glyph)
                iconLabel(LABELS[r.id][1], LABELS[r.id][2], w, 16)
            end)
        end
    end
end

-- Each row pairs a picture from the game with one short line
local HELP = {
    { "Send light of the same color into each ring, from its arrow side.",
      function(x, y)
          Style.color(Style.R)
          love.graphics.setLineWidth(2)
          love.graphics.circle("line", x + 4, y, 15)
          Style.arrow(x - 14, y, 1, 0, 8, 6)
      end },
    { "Light goes into a piece at a flat side and comes out at a point.",
      function(x, y) Pieces.draw("ORB", { outputs = { "N", "E" } }, x, y, 42) end },
    { "Tap a piece to select it. Tap again to rotate.",
      function(x, y) Pieces.draw("MIRROR", { orient = "NW" }, x, y, 42) end },
    { "Power keeps rising. Too much light breaks a piece; tap it to fix it.",
      function(x, y)
          Pieces.draw("ORB", { outputs = { "N", "E" } }, x, y, 42, { broken = true })
          Style.color(Style.warn)
          Style.icon("fix", x, y, 22)
      end },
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

local function drawTurn(view)
    local L = view.layout
    dim(view, 0.96)
    Style.color(Style.glyph)
    Style.icon("turn", L.sw / 2, L.sh / 2 - 24, 48)
    Style.textC("Turn your phone upright to play", L.sw / 2, L.sh / 2 + 30, 17)
end

local function drawGameOver(view)
    local L, t = view.layout, view.gameOverTime or 0
    dim(view, 0.78 * math.min(1, t * 2))
    local a = math.max(0, math.min(1, (t - 0.25) * 4))
    if a <= 0 then return end

    local p = L.panel
    local score = math.floor(view.session.totalScore)
    local best = score > 0 and score >= (view.best or 0)
    love.graphics.push()
    love.graphics.translate(0, calm(view) and 0 or (1 - a) * 16)
    Style.withAlpha(a, function()
        panel(p)
        local k = calm(view) and 0.6 or 0.35 + 0.65 * math.exp(-math.max(0, t - 0.6) * 0.9)
        fadingLight(L.sw / 2, p.y + 36, view.configs.SOURCE.color or "R", k)
        Style.color(Style.silver)
        Style.textC("The light went out", L.sw / 2, p.y + 76, 16)
        Style.color(Style.white)
        Style.textC(tostring(score), L.sw / 2, p.y + 116, 44)
        Style.color(best and Style.glyph or Style.mute)
        Style.textC(best and "New best!" or ("Best " .. (view.best or 0)), L.sw / 2, p.y + 156, 15)
        primary(L.again, "Play again")
        button(L.exit, function()
            Style.color(Style.glyph, 0.85)
            Style.textC("Exit", 0, 0, 16)
        end)
    end)
    love.graphics.pop()
end

-- ── Entry points ─────────────────────────────────────────────────────────────

function UI.draw(view)
    drawHud(view)
    drawHint(view)
    drawDock(view)
    if not view.paused and not view.gameOver then drawDemo(view) end
end

function UI.drawOverlay(view)
    if view.layout.turned then
        drawTurn(view)
    elseif view.gameOver then
        drawGameOver(view)
    elseif view.paused then
        local ease = calm(view) and 1 or 1 - (1 - overlayT) ^ 3
        dim(view, 0.80 * ease)
        love.graphics.push()
        love.graphics.translate(0, (1 - ease) * 14)
        Style.withAlpha(ease, function()
            if view.paused == "help" then drawHelp(view) else drawPause(view) end
        end)
        love.graphics.pop()
    end
end

return UI

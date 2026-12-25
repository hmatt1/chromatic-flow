-- FILE: ~/love2d-iphone/game/scenes/chromatic_flow.lua
--
-- Chromatic Flow: input, editing and simulation. Everything on screen is drawn
-- by game.chromatic.renderer from the `view` table built here.

local Grid     = require "game.chromatic.grid"
local Solver   = require "game.chromatic.solver"
local Scoring  = require "game.chromatic.scoring"
local Session  = require "game.chromatic.session"
local Layout   = require "game.chromatic.layout"
local Camera   = require "game.chromatic.camera"
local Gestures = require "game.chromatic.gestures"
local Objects  = require "game.chromatic.objects"
local Renderer = require "game.chromatic.renderer"
local UI       = require "game.chromatic.ui"

local CF = {}

local GRID_W, GRID_H   = 16, 20
local MAX_STEP         = 1 / 20
local MAX_SIM_STEP     = 0.25   -- so coming back from a phone call doesn't skip ahead
local SOLVE_INTERVAL   = 0.1
local UNDO_LIMIT       = 40

local PICK_RADIUS      = 22
local BUTTON_SLOP      = 8
local LIFT             = 44     -- points a held piece floats above the finger
local LIFT_RATE        = 18     -- 1/s
local SNAP_STICKINESS  = 0.2    -- cells of advantage the current target keeps
local DROP_REACH       = 1      -- cells from the drawn centre a drop may land
local TWITCH_TIME      = 0.12   -- a pick-up this short and small was a sloppy tap
local TWITCH_DIST      = 14

local ZOOM_IN_CS       = 48
local CROWD_CS         = 34     -- below this size, a tap between two pieces zooms in instead of guessing
local CROWD_MARGIN     = 10     -- how much nearer one piece must be to be a clear choice
local EDGE_ZONE        = 48
local EDGE_SPEED       = 520    -- points per second at full depth
local EDGE_DELAY       = 0.15   -- so passing through the edge on the way to the dock doesn't pan
local EDGE_RAMP        = 0.3
local CATCH_SPEED      = 60     -- touching a board gliding faster than this only stops it

local ANIM_TIME        = 0.6
local GAME_OVER_DELAY  = 0.5
local LEAVE_DELAY      = 0.06   -- see CF:_leave
local AWAY_GAP         = 1      -- seconds between frames that mean the app was in the background

local SOUNDS = {
    pickup = "hover", snap = "tick", drop = "release", rotate = "tap", reject = "denied",
    delete = "drop", undo = "glide", select = "tick", repair = "on", button = "tap",
    fading = "warning", lit = "chime", allLit = "complete", overload = "warning", broken = "error",
}

local soundOn = true

local function setting(key)
    return _G.Settings and _G.Settings.get and _G.Settings.get(key)
end

local function play(name)
    if soundOn and (setting("sfxVolume") or 1) > 0 and _G.Foley and _G.Foley.play then _G.Foley.play(SOUNDS[name]) end
end

local function copyConfig(c)
    local copy = {}
    for k, v in pairs(c or {}) do
        if type(v) == "table" then
            local sub = {}
            for i, w in ipairs(v) do sub[i] = w end
            v = sub
        end
        copy[k] = v
    end
    return copy
end

local function screenSize()
    return _G.windowWidth or love.graphics.getWidth(), _G.windowHeight or love.graphics.getHeight()
end

local function sameCell(a, x, y)
    return a ~= nil and a.x == x and a.y == y
end

-- Stored as 1 / 0 because Settings.get can't tell a saved false from a missing value.
local PREF_KEYS = { sound = "cf_sound", shapes = "cf_shapes", calm = "cf_reduce_motion" }

local function loadPrefs()
    local prefs = {
        sound  = setting(PREF_KEYS.sound) ~= 0,
        shapes = setting(PREF_KEYS.shapes) == 1,
        calm   = setting(PREF_KEYS.calm) == 1,
        textScale = math.max(1, math.min(1.2, tonumber(setting("fontScale")) or 1)),
    }
    soundOn = prefs.sound
    return prefs
end

-- Lifecycle -------------------------------------------------------------------

function CF:load()
    local sw, sh = screenSize()
    local layout = Layout.compute(sw, sh, GRID_W, GRID_H)

    self.grid = Grid.new()
    self.grid:generateHoles(4)
    self.session  = Session.new()
    self.cam      = Camera.new(layout, GRID_W, GRID_H)
    self.gestures = Gestures.new(self)

    self.history        = {}
    self.held           = nil    -- finger and lift state behind view.drag
    self.solverDirty    = true
    self.sinceSolve     = 0
    self.collapsedCount = 0
    self.lastSnapSound  = -1
    self.started        = false  -- the clock waits for the first piece
    self.litHoles       = {}
    self.overloaded     = 0
    self.fading         = false
    self.leaving        = nil
    self.lastClock      = os.time()
    self:_hookFocus()

    self.view = {
        layout = layout, cam = self.cam, grid = self.grid,
        beams = {}, rhoMap = {}, delivered = {},
        session = self.session, time = 0,
        configs = {
            SOURCE   = { color = "R", dir = "E" },
            MIRROR   = { orient = "NW" },
            SPLITTER = { inputFace = "W", outputs = { "N", "E" } },
            PRISM    = { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" },
            COMBINER = { inputFaces = { "N", "W", "S" }, outputFace = "E" },
            BOOSTER  = { feedFace = "N", passFace = "W", exitFace = "E" },
            WALL     = {},
        },
        selected = nil, armed = nil, pressed = nil, pressedCell = nil, drag = nil,
        anims = {},
        rate = 0,
        best = (_G.Settings and _G.Settings.get and _G.Settings.get("cf_best_score")) or 0,
        canUndo = false,
        gameOver = false, gameOverTime = 0,
        paused = nil,            -- "menu" | "help" while paused
        prefs = loadPrefs(),
    }
end

function CF:unload()
    self.gestures:cancel()
    self:_saveBest()
    self:_flush()
    if self.focusHook and love.focus == self.focusHook then love.focus = self.prevFocus end
    self.focusHook = nil
end

function CF:pause()  self.gestures:cancel() end
function CF:resume() self.gestures:cancel() end

function CF:onResize(w, h)
    self.gestures:cancel()
    self.view.layout = Layout.compute(w, h, GRID_W, GRID_H)
    self.cam:resize(self.view.layout)
end

function CF:_saveBest()
    local score = math.floor(self.session.totalScore)
    if score > self.view.best then
        self.view.best = score
        if _G.Settings and _G.Settings.set then _G.Settings.set("cf_best_score", score) end
    end
end

-- The engine also queues this touch as a TAP and delivers it a frame or two
-- later, to whichever scene is on top by then. Leaving at once would press
-- whatever menu item lies under the button.
function CF:_flush()
    -- Settings writes wait half a second, which the app may not have left
    if _G.Settings and _G.Settings.save then _G.Settings.save() end
end

function CF:_leave()
    if self.leaving then return end
    self.gestures:cancel()
    self:_saveBest()
    self.leaving = 0
end

function CF:_pause()
    local view = self.view
    if view.paused or view.gameOver then return end
    self.gestures:cancel()
    self.cam:stop()
    view.paused = "menu"
    self:_saveBest()
    self:_flush()
end

function CF:_togglePref(name)
    local prefs = self.view.prefs
    prefs[name] = not prefs[name]
    if name == "sound" then soundOn = prefs.sound end
    if _G.Settings and _G.Settings.set then _G.Settings.set(PREF_KEYS[name], prefs[name] and 1 or 0) end
end

-- Pauses when a call, a notification or another app takes over. This has to be
-- the event: iOS can suspend the app before another update runs, and by the next
-- one the window has its focus back. main.lua doesn't use love.focus.
function CF:_hookFocus()
    if self.focusHook then return end
    local previous = love.focus
    self.prevFocus = previous
    self.focusHook = function(focused)
        if previous then previous(focused) end
        if self.started then self:_pause() end
    end
    love.focus = self.focusHook
end

-- A second way to notice time away. The wall clock is checked too, because the
-- frame timer can stand still while the phone is asleep.
function CF:_watchGap(dt)
    local now = os.time()
    local away = dt > AWAY_GAP or now - self.lastClock > AWAY_GAP + 1
    self.lastClock = now
    if away and self.started then self:_pause() end
end

-- Raw input -------------------------------------------------------------------

function CF:touchpressed(id, x, y)  self.gestures:down(id, x, y, false) end
function CF:touchmoved(id, x, y)    self.gestures:move(id, x, y) end
function CF:touchreleased(id, x, y) self.gestures:up(id, x, y) end

function CF:mousepressed(x, y, button, istouch)
    if istouch or button ~= 1 then return end
    self.gestures:down("mouse", x, y, true)
end

function CF:mousemoved(x, y, _, _, istouch)
    if istouch then return end
    self.mouseX, self.mouseY = x, y
    self.gestures:move("mouse", x, y)
end

function CF:mousereleased(x, y, button, istouch)
    if istouch or button ~= 1 then return end
    self.gestures:up("mouse", x, y)
end

function CF:wheelmoved(_, dy)
    local view = self.view
    if not dy or dy == 0 or view.gameOver or view.paused or view.layout.turned or self.leaving or not self.gestures:isIdle() then return end
    local area = view.layout.play
    local x = self.mouseX or area.x + area.w / 2
    local y = self.mouseY or area.y + area.h / 2
    if not Layout.hit(area, x, y) then return end
    self.cam:zoomAt(x, y, self.cam:targetCs() * 1.15 ^ dy, 0.12)
end

function CF:onInput(action, pressed)
    -- Taps and drags also arrive here from the engine; the raw events cover them.
    if action ~= "UI_BACK" or not pressed or self.leaving then return end
    local view = self.view
    self.gestures:cancel()
    if view.gameOver then self:_leave()
    elseif view.paused == "help" then view.paused = "menu"
    elseif view.paused then view.paused = nil
    else self:_pause() end
end

-- Hit testing -----------------------------------------------------------------

-- Exact rects win over slop, so neighbours can't steal each other's touches.
local function rectAt(rects, x, y)
    for _, r in ipairs(rects) do
        if Layout.hit(r, x, y) then return r end
    end
    for _, r in ipairs(rects) do
        if Layout.hit(r, x, y, BUTTON_SLOP) then return r end
    end
    return nil
end

-- Pieces and cells hidden behind the HUD or dock can't be what the player means.
function CF:_inView(gx, gy)
    local px, py = self.cam:cellCentre(gx, gy)
    return Layout.hit(self.view.layout.play, px, py, self.cam.cs * 0.25)
end

-- Returns the piece's cell, and whether a neighbour was nearly as close.
function CF:_pieceAt(x, y)
    local gx, gy = self.cam:toCell(x, y)
    local exact = self.grid:get(gx, gy) ~= nil
    -- An armed tap is aimed at an empty cell, so don't pull it to a neighbour.
    if self.view.armed then
        if exact then return gx, gy end
        return nil
    end

    local reach = math.ceil(PICK_RADIUS / self.cam.cs)
    local best, second, bx, by = PICK_RADIUS, math.huge, nil, nil
    for cy = gy - reach, gy + reach do
        for cx = gx - reach, gx + reach do
            if self.grid:get(cx, cy) and self:_inView(cx, cy) then
                local px, py = self.cam:cellCentre(cx, cy)
                local d = math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
                if d <= best then
                    if bx then second = best end
                    best, bx, by = d, cx, cy
                elseif d < second then
                    second = d
                end
            end
        end
    end
    if exact then bx, by = gx, gy end
    return bx, by, bx ~= nil and second <= PICK_RADIUS and second - best < CROWD_MARGIN
end

function CF:hit(x, y)
    local view = self.view
    local L = view.layout
    if L.turned or self.leaving then return nil end
    if view.paused then
        local r = rectAt(view.paused == "help" and { L.helpClose } or L.pauseMenu, x, y)
        if r then return "button", r end
        return nil
    end
    if view.gameOver then
        if view.gameOverTime < GAME_OVER_DELAY then return nil end
        local r = rectAt({ L.again, L.exit }, x, y)
        if r then return "button", r end
        return nil
    end

    if Layout.hit(L.play, x, y) then
        local gx, gy, crowded = self:_pieceAt(x, y)
        if gx then return "piece", { x = gx, y = gy, crowded = crowded } end
        return "board"
    elseif y < L.play.y then
        local r = rectAt({ L.pause, L.undo }, x, y)
        if r and (r ~= L.undo or view.canUndo) then return "button", r end
    else
        local cell = self:_selectedPiece()
        if cell then
            local r = rectAt(Layout.inspectorButtons(L, cell.type), x, y)
            if r then return "button", r end
        else
            local r = rectAt(L.tray, x, y)
            if r then return "tray", r end
        end
    end
    return nil
end

function CF:canPinch(x, y)
    return Layout.hit(self.view.layout.play, x, y)
end

function CF:inside(_, rect, x, y)
    return Layout.hit(rect, x, y, BUTTON_SLOP)
end

function CF:leftTray(_, y)
    return y < self.view.layout.dock.y
end

-- Gesture callbacks -------------------------------------------------------------

function CF:press(kind, data)
    local view = self.view
    if kind == "piece" then
        view.pressed, view.pressedCell = "cell", data
    elseif kind ~= "board" then
        view.pressed = data.id
    end
    self.caughtGlide = false
    if kind == "piece" or kind == "board" then
        self.caughtGlide = self.cam:speed() > CATCH_SPEED
        self.cam:stop()
    end
end

function CF:unpress()
    self.view.pressed, self.view.pressedCell = nil, nil
end

function CF:tap(kind, data, x, y)
    if kind == "button" then
        self:_button(data.id)
    elseif kind == "tray" then
        self.view.armed = self.view.armed ~= data.type and data.type or nil
        play("select")
    elseif self.caughtGlide then
        return
    elseif kind == "piece" then
        if data.crowded and self.cam:targetCs() < CROWD_CS and not sameCell(self.view.selected, data.x, data.y) then
            self.cam:zoomAt(x, y, ZOOM_IN_CS, 0.28)
        else
            self:_tapPiece(data.x, data.y)
        end
    else
        self:_tapBoard(x, y)
    end
end

function CF:_tapPiece(x, y)
    if not self.grid:get(x, y) then return end
    if Session.isCollapsed(self.session, x, y) then
        Session.restoreVertex(self.session, x, y)
        self.solverDirty = true
        self:_animate(x, y, { scale = 0.75 })
        play("repair")
    elseif sameCell(self.view.selected, x, y) then
        self:_rotate(x, y)
    else
        self:_select(x, y)
        play("select")
    end
end

function CF:_tapBoard(x, y)
    local view = self.view
    if not view.armed then
        view.selected = nil
        return
    end
    local gx, gy = self.cam:toCell(x, y)
    if not self.grid:isInBounds(gx, gy) then return end
    if self:_isFree(gx, gy) then
        self:_place(gx, gy, view.armed, view.configs[view.armed])
        self:_animate(gx, gy, { scale = 0.5 })
        play("drop")
    else
        self:_animate(gx, gy, { shake = 0.12 })
        play("reject")
    end
end

function CF:doubleTap(x, y)
    if self.view.armed then return false end
    local cam = self.cam
    if cam:targetCs() > cam.minCs * 1.15 then
        cam:zoomAt(x, y, cam.minCs, 0.28)
    else
        cam:zoomAt(x, y, math.max(ZOOM_IN_CS, cam.minCs * 1.5), 0.28)
    end
    return true
end

function CF:panStart(x, y)        self.cam:panStart(x, y) end
function CF:panMove(dx, dy, x, y) self.cam:panMove(dx, dy, x, y) end
function CF:panEnd()              self.cam:panEnd() end
function CF:gestureCancel()       self.cam:release() end
function CF:pinchStart(...)       self.cam:pinchStart(...) end
function CF:pinchMove(...)        self.cam:pinchMove(...) end

-- Dragging ----------------------------------------------------------------------

function CF:dragStart(kind, data, x0, y0, x, y, isMouse)
    local view = self.view
    local drag = { valid = false, overTrash = false }
    local cx, cy
    if kind == "piece" then
        local cell = self.grid:get(data.x, data.y)
        drag.type, drag.config = cell.type, cell.config
        drag.from = { x = data.x, y = data.y }
        cx, cy = self.cam:cellCentre(data.x, data.y)
        view.anims[data.x .. "," .. data.y] = nil
    else
        drag.type, drag.config = data.type, view.configs[data.type]
        cx, cy = data.x + data.w / 2, data.y + data.h / 2
    end
    view.drag = drag
    self.held = {
        kind = kind, data = data,
        x = x, y = y, x0 = x0, y0 = y0,
        -- Starts where the piece was, then eases to its place above the finger.
        ox = cx - x0, oy = cy - y0,
        lift = isMouse and 0 or -LIFT,
        age = 0, edgeTime = 0,
    }
    self:_aimDrag(true)
    play("pickup")
end

function CF:dragMove(x, y)
    self.held.x, self.held.y = x, y
    self:_aimDrag()
end

function CF:_isFree(x, y)
    if not self.grid:isInBounds(x, y) or self.grid:getHole(x, y) then return false end
    local drag = self.view.drag
    return self.grid:get(x, y) == nil or (drag ~= nil and sameCell(drag.from, x, y))
end

-- Picks the free cell nearest to the drawn piece. The current one keeps a small
-- advantage so the target doesn't flicker on a boundary.
function CF:_aimDrag(silent)
    local view, held, cam = self.view, self.held, self.cam
    local drag, L = view.drag, view.layout
    drag.x, drag.y = held.x + held.ox, held.y + held.oy

    local overDock = drag.y >= L.dock.y
    drag.overTrash = overDock and drag.from ~= nil

    local bx, by, over = nil, nil, false
    if not overDock and drag.y >= L.play.y - cam.cs / 2 then
        local u, v = (drag.x - cam.x) / cam.cs + 0.5, (drag.y - cam.y) / cam.cs + 0.5
        local gx, gy = math.floor(u + 0.5), math.floor(v + 0.5)
        local best = math.huge
        for cy = gy - 1, gy + 1 do
            for cx = gx - 1, gx + 1 do
                if self:_isFree(cx, cy) and self:_inView(cx, cy) then
                    local d = math.sqrt((cx - u) ^ 2 + (cy - v) ^ 2)
                    if d <= DROP_REACH + 1e-6 then
                        if drag.valid and sameCell(drag.cell, cx, cy) then d = d - SNAP_STICKINESS end
                        if d < best then best, bx, by = d, cx, cy end
                    end
                end
            end
        end
        if not bx and self.grid:isInBounds(gx, gy) and self:_inView(gx, gy) then
            bx, by, over = gx, gy, true
        end
    end

    if not bx then
        drag.cell, drag.valid = nil, false
        return
    end
    local changed = not sameCell(drag.cell, bx, by)
    drag.valid = not over
    if changed then
        drag.cell = { x = bx, y = by }
        if drag.valid and not silent and view.time - self.lastSnapSound > 0.04 then
            self.lastSnapSound = view.time
            play("snap")
        end
    end
end

local function edgePush(pos, lo, hi)
    if pos < lo + EDGE_ZONE then return math.min(1, (lo + EDGE_ZONE - pos) / EDGE_ZONE) end
    if pos > hi - EDGE_ZONE then return -math.min(1, (pos - hi + EDGE_ZONE) / EDGE_ZONE) end
    return 0
end

function CF:_updateDrag(dt)
    local held, drag = self.held, self.view.drag
    if not held then return end
    held.age = held.age + dt
    local k = 1 - math.exp(-LIFT_RATE * dt)
    held.ox = held.ox - held.ox * k
    held.oy = held.oy + (held.lift - held.oy) * k
    drag.x, drag.y = held.x + held.ox, held.y + held.oy

    local p = self.view.layout.play
    local px, py = 0, 0
    if drag.y < p.y + p.h then
        px = edgePush(drag.x, p.x, p.x + p.w)
        py = edgePush(drag.y, p.y, p.y + p.h)
    end
    if px == 0 and py == 0 then
        held.edgeTime = 0
    else
        held.edgeTime = held.edgeTime + dt
        local ramp = math.max(0, math.min(1, (held.edgeTime - EDGE_DELAY) / EDGE_RAMP))
        if ramp > 0 then
            local s = EDGE_SPEED * ramp * dt
            self.cam:nudge(px * math.abs(px) * s, py * math.abs(py) * s)
        end
    end
    self:_aimDrag()
end

function CF:_clearDrag()
    self.view.drag, self.held = nil, nil
end

-- Anim from where the piece was drawn to the cell it now belongs to.
function CF:_glideFrom(drag, x, y)
    local cx, cy = self.cam:cellCentre(x, y)
    self:_animate(x, y, {
        dx = (drag.x - cx) / self.cam.cs, dy = (drag.y - cy) / self.cam.cs, scale = 1.12,
    })
end

function CF:dragEnd()
    self:_aimDrag(true)
    local drag, held = self.view.drag, self.held
    local from, cell = drag.from, drag.cell
    local twitch = held.age < TWITCH_TIME
        and (held.x - held.x0) ^ 2 + (held.y - held.y0) ^ 2 < TWITCH_DIST * TWITCH_DIST
    self:_clearDrag()

    if twitch then
        -- The finger slipped during a tap, so do what the tap would have done.
        if from then self:_glideFrom(drag, from.x, from.y) end
        self:tap(held.kind, held.data, held.x0, held.y0)
    elseif not from then
        if drag.valid then
            self:_place(cell.x, cell.y, drag.type, drag.config)
            self:_select(cell.x, cell.y)
            self:_glideFrom(drag, cell.x, cell.y)
            play("drop")
        end
    elseif drag.overTrash then
        self:_delete(from.x, from.y)
    elseif not drag.valid or sameCell(from, cell.x, cell.y) then
        self:_glideFrom(drag, from.x, from.y)
        play(drag.valid and "drop" or "reject")
    else
        self:_move(from, cell)
        self:_glideFrom(drag, cell.x, cell.y)
        play("drop")
    end
end

function CF:dragCancel()
    local drag = self.view.drag
    self:_clearDrag()
    if drag and drag.from then self:_glideFrom(drag, drag.from.x, drag.from.y) end
end

-- Editing -------------------------------------------------------------------------

function CF:_selectedPiece()
    local s = self.view.selected
    return s and self.grid:get(s.x, s.y) or nil
end

function CF:_select(x, y)
    self.view.selected = { x = x, y = y }
    self.view.armed = nil
end

local function snapshot(cell)
    return cell and { type = cell.type, config = copyConfig(cell.config) } or nil
end

-- Records what the given cells hold now, as one undo step.
function CF:_remember(a, b)
    local step = { { x = a.x, y = a.y, was = snapshot(self.grid:get(a.x, a.y)) } }
    if b then step[2] = { x = b.x, y = b.y, was = snapshot(self.grid:get(b.x, b.y)) } end
    self.history[#self.history + 1] = step
    if #self.history > UNDO_LIMIT then table.remove(self.history, 1) end
    self.view.canUndo = true
    self.solverDirty = true
end

function CF:_place(x, y, objType, config)
    self:_remember({ x = x, y = y })
    Session.restoreVertex(self.session, x, y)
    self.grid:place(x, y, { type = objType, config = copyConfig(config) })
end

function CF:_move(from, to)
    local cell = self.grid:get(from.x, from.y)
    self:_remember(from, to)
    Session.restoreVertex(self.session, from.x, from.y)
    Session.restoreVertex(self.session, to.x, to.y)
    self.grid:remove(from.x, from.y)
    self.grid:place(to.x, to.y, cell)
    if not self.view.armed then self:_select(to.x, to.y) end
end

function CF:_delete(x, y)
    self:_remember({ x = x, y = y })
    Session.restoreVertex(self.session, x, y)
    self.grid:remove(x, y)
    self.view.anims[x .. "," .. y] = nil
    if sameCell(self.view.selected, x, y) then self.view.selected = nil end
    play("delete")
end

function CF:_configure(x, y, config)
    local cell = self.grid:get(x, y)
    self:_remember({ x = x, y = y })
    cell.config = config
    self.view.configs[cell.type] = copyConfig(config)
end

function CF:_undo()
    local step = table.remove(self.history)
    if not step then return end
    local view = self.view
    for _, c in ipairs(step) do
        local now = self.grid:get(c.x, c.y)
        self.grid:remove(c.x, c.y)
        if c.was then self.grid:place(c.x, c.y, c.was) end
        if not (now and c.was) then Session.restoreVertex(self.session, c.x, c.y) end
        view.anims[c.x .. "," .. c.y] = nil
        if c.was then self:_animate(c.x, c.y, { scale = 0.75 }) end
    end
    local s = view.selected
    if s and not self.grid:get(s.x, s.y) then
        local origin = step[2] and step[1]
        view.selected = origin and { x = origin.x, y = origin.y } or nil
    end
    view.canUndo = #self.history > 0
    self.solverDirty = true
    play("undo")
end

local ORIENT_CW = { NW = "NE", NE = "NW", SE = "NE", SW = "NW" }   -- a mirror has two positions

-- The same piece turned a quarter clockwise.
function CF._rotated(objType, config)
    local turn = Objects.Dir.rotateRight
    local out = copyConfig(config)
    if objType == "SPLITTER" then
        if #(out.outputs or {}) < 2 then out.inputFace, out.outputs = "S", { "W", "N" } end
        out.inputFace = Objects.splitterInput(out)
    end
    for k, v in pairs(out) do
        if type(v) == "table" then
            for i, d in ipairs(v) do v[i] = turn(d) end
        elseif k == "orient" then
            out[k] = ORIENT_CW[v]
        elseif k ~= "color" and type(v) == "string" then
            out[k] = turn(v)
        end
    end
    return out
end

-- Switches one of a splitter's arrows, named as seen by light coming in. Two always
-- stay on: switching off one of the last two brings back the third.
function CF._withOutput(config, which)
    local face = Objects.splitterInput(config)
    local faces = Objects.splitterFaces(face)
    local on, count = {}, 0
    for _, o in ipairs(config.outputs) do on[o], count = true, count + 1 end
    local target = faces[which]
    if on[target] and count <= 2 then
        for _, f in pairs(faces) do on[f] = true end
    end
    on[target] = not on[target] or nil
    local outputs = {}
    for _, k in ipairs({ "L", "F", "R" }) do
        if on[faces[k]] then outputs[#outputs + 1] = faces[k] end
    end
    return { inputFace = face, outputs = outputs }
end

function CF:_rotate(x, y)
    local cell = self.grid:get(x, y)
    if not cell then return end
    if cell.type == "WALL" then
        self:_animate(x, y, { shake = 0.12 })
        play("reject")
        return
    end
    self:_configure(x, y, CF._rotated(cell.type, cell.config))
    local a = self.view.anims[x .. "," .. y]
    self:_animate(x, y, { angle = -math.pi / 2 + (a and a.angle or 0) })
    play("rotate")
end

function CF:_button(id)
    local view = self.view
    local pref = id:match("^toggle_(%a+)$")
    if pref then
        self:_togglePref(pref)
        play("button")
        return
    elseif id == "pause" then
        play("button")
        self:_pause()
        return
    elseif id == "resume" then
        play("button")
        view.paused = nil
        return
    elseif id == "help" or id == "help_close" then
        play("button")
        view.paused = id == "help" and "help" or "menu"
        return
    elseif id == "exit" then
        play("button")
        self:_leave()
        return
    elseif id == "again" or id == "restart" then
        play("button")
        self:_saveBest()
        self:load()
        return
    elseif id == "undo" then
        self:_undo()
        return
    end

    local cell = self:_selectedPiece()
    if not cell then return end
    local x, y = self.view.selected.x, self.view.selected.y
    if id == "rotate" then
        self:_rotate(x, y)
    elseif id == "delete" then
        self:_delete(x, y)
    elseif cell.type == "SPLITTER" then
        local which = id:match("^out_([LFR])$")
        if which then
            self:_configure(x, y, CF._withOutput(cell.config, which))
            self:_animate(x, y, { scale = 0.88 })
            play("button")
        end
    elseif cell.type == "SOURCE" then
        local colour = id:match("^color_([RGB])$")
        if colour and colour ~= cell.config.color then
            local config = copyConfig(cell.config)
            config.color = colour
            self:_configure(x, y, config)
            self:_animate(x, y, { scale = 0.85 })
            play("button")
        end
    end
end

-- Piece animations ------------------------------------------------------------------

-- Fields that aren't given carry on from their current value.
function CF:_animate(x, y, from)
    local key = x .. "," .. y
    local a = self.view.anims[key]
    if not a then
        a = { dx = 0, dy = 0, scale = 1, angle = 0 }
        self.view.anims[key] = a
    end
    a.dx, a.dy = from.dx or a.dx, from.dy or a.dy
    a.scale, a.angle = from.scale or a.scale, from.angle or a.angle
    a.dx0, a.dy0, a.scale0, a.angle0, a.t = a.dx, a.dy, a.scale, a.angle, 0
    a.shake = from.shake or 0
end

function CF:_updateAnims(dt)
    local anims = self.view.anims
    for key, a in pairs(anims) do
        a.t = a.t + dt
        if a.t >= ANIM_TIME then
            anims[key] = nil
        else
            local settle = math.exp(-20 * a.t) * (1 + 20 * a.t)
            a.dx, a.dy, a.angle = a.dx0 * settle, a.dy0 * settle, a.angle0 * settle
            a.dx = a.dx + a.shake * math.exp(-9 * a.t) * math.sin(45 * a.t)
            a.scale = 1 + (a.scale0 - 1) * math.exp(-13 * a.t) * math.cos(20 * a.t)
        end
    end
end

-- Simulation --------------------------------------------------------------------------

function CF:_countCollapsed()
    local n = 0
    for _, vs in pairs(self.session.vertexStates) do
        if vs.collapsed then n = n + 1 end
    end
    return n
end

function CF:_solve()
    local view = self.view
    local layout = self.grid:toLayout()
    self.collapsedCount = self:_countCollapsed()
    if self.collapsedCount > 0 then
        -- The solver sees collapsed pieces as walls; the grid keeps the real ones.
        local cells = {}
        for key, cell in pairs(layout.cells) do
            local vs = self.session.vertexStates[key]
            cells[key] = vs and vs.collapsed and { type = "WALL", config = {} } or cell
        end
        layout.cells = cells
    end
    view.beams, view.rhoMap, view.delivered = Solver.solve(layout, Session.getGamma(self.session))
    view.rate = Scoring.totalScoreRate(view.delivered, self.grid:getHoles())
    self.solverDirty = false
    self.sinceSolve = 0
end

-- Sounds for things that happen on their own, away from the player's finger.
function CF:_announce()
    local view, states = self.view, self.session.vertexStates
    local newlyLit, lit, holes = false, 0, self.grid:getHoles()
    for _, hole in ipairs(holes) do
        local on = Scoring.scoreRate(view.delivered[hole], hole) > 0
        if on then lit = lit + 1 end
        if on and not self.litHoles[hole] then newlyLit = true end
        self.litHoles[hole] = on
    end
    if newlyLit then play(lit == #holes and #holes > 1 and "allLit" or "lit") end

    local over = 0
    for _, vs in pairs(states) do
        if not vs.collapsed and vs.overloadTime > 0 then over = over + 1 end
    end
    if self:_countCollapsed() > self.collapsedCount then play("broken")
    elseif over > self.overloaded then play("overload") end
    self.overloaded = over

    local left = Session.timeLeft(self.session)
    local fading = left ~= nil and left <= UI.WARN_LEFT
    if fading and not self.fading then play("fading") end
    self.fading = fading
end

function CF:_simulate(dt)
    local view = self.view
    if not self.started then
        self.started = next(self.grid.cells) ~= nil
        if not self.started then return end
    end
    self.sinceSolve = self.sinceSolve + dt
    if self.solverDirty or self.sinceSolve >= SOLVE_INTERVAL - 1e-9 then self:_solve() end
    Session.update(self.session, dt, view.rate, view.rhoMap)
    self:_announce()
    if self:_countCollapsed() ~= self.collapsedCount then self.solverDirty = true end

    if self.session.isOver then
        self.gestures:cancel()
        view.gameOver, view.gameOverTime = true, 0
        view.selected, view.armed = nil, nil
        self:_saveBest()
    end
end

function CF:update(dt)
    local view = self.view
    local step = math.min(dt, MAX_STEP)
    if self.leaving then
        local due = self.leaving < LEAVE_DELAY
        self.leaving = self.leaving + step
        if due and self.leaving >= LEAVE_DELAY and _G.SceneManager and _G.SceneManager.pop then
            _G.SceneManager.pop()
        end
        return
    end
    if not view.gameOver then self:_watchGap(dt) end
    local frozen = view.paused or view.layout.turned
    if not frozen then view.time = view.time + dt end

    self.gestures:update(dt)
    self.cam:update(step)
    self:_updateDrag(step)
    self:_updateAnims(step)

    if not view.gameOver and not frozen then self:_simulate(math.min(dt, MAX_SIM_STEP)) end
    if view.gameOver then view.gameOverTime = view.gameOverTime + step end

    if Renderer.update then Renderer.update(view, step) end
end

function CF:draw()
    Renderer.draw(self.view)
end

return CF

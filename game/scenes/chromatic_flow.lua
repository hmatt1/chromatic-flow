-- FILE: ~/love2d-iphone/game/scenes/chromatic_flow.lua
--
-- Chromatic Flow: input, editing and simulation. Everything on screen is drawn
-- by game.chromatic.renderer from the `view` table built here.

local Grid     = require "game.chromatic.grid"
local Solver   = require "game.chromatic.solver"
local Board    = require "game.chromatic.board"
local Examples = require "game.chromatic.examples"
local Layout   = require "game.chromatic.layout"
local Camera   = require "game.chromatic.camera"
local Gestures = require "game.chromatic.gestures"
local Objects  = require "game.chromatic.objects"
local Renderer = require "game.chromatic.renderer"

local CF = {}

local GRID_W, GRID_H   = 16, 20
local MAX_STEP         = 1 / 20
local MAX_SIM_STEP     = 0.25   -- so coming back from a phone call doesn't skip ahead
local GLASS_STEP       = 1 / 30 -- glass changes in steps of this, so a machine runs the same on any phone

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
local LEAVE_DELAY      = 0.06   -- see CF:_leave

local SOUNDS = {
    pickup = "hover", snap = "tick", drop = "release", rotate = "tap", reject = "denied",
    delete = "drop", select = "tick", button = "tap",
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
local BOARD_KEY, OPEN_KEY = "cf_board", "cf_example"      -- the player's own board, and which one is open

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
    self.example = Examples.get(setting(OPEN_KEY))
    local saved = setting(self:_boardKey())
    self.changed = type(saved) == "string" and saved ~= ""
    Board.decode(self.changed and saved or self.example and self.example.board, self.grid)
    self.cam      = Camera.new(layout, GRID_W, GRID_H)
    self.gestures = Gestures.new(self)

    self.held           = nil    -- finger and lift state behind view.drag
    self.solverDirty    = true
    self.machine        = nil    -- the board as compiled by the solver
    self.owed           = 0      -- time the glass hasn't caught up with yet
    self.lastSnapSound  = -1
    self.leaving        = nil
    self:_hookFocus()

    self.view = {
        layout = layout, cam = self.cam, grid = self.grid,
        beams = {}, delivered = {}, time = 0,
        configs = {
            SOURCE   = { color = "R", dir = "E" },
            MIRROR   = { orient = "NW" },
            ORB      = { outputs = { "N", "E" } },
            PRISM    = { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" },
            BOOSTER  = { feedFace = "N", passFace = "W", exitFace = "E" },
            WALL     = {},
        },
        selected = nil, armed = nil, pressed = nil, pressedCell = nil, drag = nil,
        anims = {},
        built = next(self.grid.cells) ~= nil,   -- has the player placed anything yet?
        paused = nil,            -- "menu" | "help" | "examples" while paused
        example = self.example,  -- the example on the board, or nil for the player's own
        confirmClear = false,    -- the next tap on Clear board does it
        prefs = loadPrefs(),
    }
end

function CF:unload()
    self.gestures:cancel()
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

-- Every example keeps the player's changes under its own name, so trying one never
-- touches the player's own board
function CF:_boardKey()
    return self.example and BOARD_KEY .. "_" .. self.example.id or BOARD_KEY
end

-- An example nobody has changed isn't saved, so it starts fresh every time
function CF:_saveBoard()
    if self.example and not self.changed then return end
    if _G.Settings and _G.Settings.set then _G.Settings.set(self:_boardKey(), Board.encode(self.grid)) end
end

-- Puts another board on the table: an example, or the player's own if id is nil
function CF:_open(id)
    self:_saveBoard()
    if _G.Settings and _G.Settings.set then _G.Settings.set(OPEN_KEY, id or "") end
    self:load()
end

-- Writes everything now. Settings writes wait half a second, which the app may not
-- have left, and the glass has changed since the last edit.
function CF:_flush()
    self:_saveBoard()
    if _G.Settings and _G.Settings.save then _G.Settings.save() end
end

-- The engine also queues this touch as a TAP and delivers it a frame or two
-- later, to whichever scene is on top by then. Leaving at once would press
-- whatever menu item lies under the button.
function CF:_leave()
    if self.leaving then return end
    self.gestures:cancel()
    self.leaving = 0
end

function CF:_pause(screen)
    local view = self.view
    if view.paused then return end
    self.gestures:cancel()
    self.cam:stop()
    view.paused, view.confirmClear = screen or "menu", false
    self:_flush()
end

function CF:_togglePref(name)
    local prefs = self.view.prefs
    prefs[name] = not prefs[name]
    if name == "sound" then soundOn = prefs.sound end
    if _G.Settings and _G.Settings.set then _G.Settings.set(PREF_KEYS[name], prefs[name] and 1 or 0) end
end

-- Saves when a call, a notification or another app takes over. This has to be the
-- event: iOS can suspend the app before another update runs, and may never bring it
-- back. main.lua doesn't use love.focus.
function CF:_hookFocus()
    if self.focusHook then return end
    local previous = love.focus
    self.prevFocus = previous
    self.focusHook = function(focused)
        if previous then previous(focused) end
        if not focused then
            self.gestures:cancel()
            self:_flush()
        end
    end
    love.focus = self.focusHook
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
    if not dy or dy == 0 or view.paused or view.layout.turned or self.leaving or not self.gestures:isIdle() then return end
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
    if view.paused == "help" then view.paused = "menu"
    elseif view.paused then view.paused = nil
    else self:_pause() end
end

-- Hit testing -----------------------------------------------------------------

-- Exact rects win over slop, so neighbours can't steal each other's touches.
local PAUSED_BUTTONS = {
    menu     = function(L) return L.pauseMenu end,
    help     = function(L) return { L.helpClose } end,
    examples = function(L) return L.examplesList end,
}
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
        local r = rectAt(PAUSED_BUTTONS[view.paused](L), x, y)
        if r then return "button", r end
        return nil
    end
    if Layout.hit(L.play, x, y) then
        local gx, gy, crowded = self:_pieceAt(x, y)
        if gx then return "piece", { x = gx, y = gy, crowded = crowded } end
        return "board"
    elseif y < L.play.y then
        local r = rectAt({ L.pause, L.examples }, x, y)
        if r then return "button", r end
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
    if sameCell(self.view.selected, x, y) then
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
        drag.type, drag.config, drag.glass = cell.type, cell.config, cell.glass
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

-- Call after every change to the board
function CF:_edited()
    self.solverDirty, self.changed = true, true
    self:_saveBoard()
end

function CF:_place(x, y, objType, config)
    self.grid:place(x, y, { type = objType, config = copyConfig(config) })
    self.view.built = true
    self:_edited()
end

function CF:_move(from, to)
    local cell = self.grid:get(from.x, from.y)
    self.grid:remove(from.x, from.y)
    self.grid:place(to.x, to.y, cell)
    self:_edited()
    if not self.view.armed then self:_select(to.x, to.y) end
end

function CF:_delete(x, y)
    self.grid:remove(x, y)
    self:_edited()
    self.view.anims[x .. "," .. y] = nil
    if sameCell(self.view.selected, x, y) then self.view.selected = nil end
    play("delete")
end

function CF:_configure(x, y, config)
    local cell = self.grid:get(x, y)
    cell.config = config
    self.view.configs[cell.type] = copyConfig(config)
    self:_edited()
end

-- Empties the board, or resets an example. There is no way back from this, so the
-- button has to be tapped twice.
function CF:_clear(confirmed)
    local view = self.view
    play(confirmed and "delete" or "button")
    if not confirmed then
        view.confirmClear = true
        return
    end
    self.grid:clear()
    view.selected, view.armed, view.anims, view.paused = nil, nil, {}, nil
    self:_edited()
    if self.example then                -- an example goes back to how it came
        Board.decode(self.example.board, self.grid)
        if _G.Settings and _G.Settings.set then _G.Settings.set(self:_boardKey(), "") end
        self.changed = false
    end
end

local ORIENT_CW = { NW = "NE", NE = "NW", SE = "NE", SW = "NW" }   -- a mirror has two positions

-- The same piece turned a quarter clockwise.
function CF._rotated(config)
    local turn = Objects.Dir.rotateRight
    local out = copyConfig(config)
    for k, v in pairs(out) do
        if type(v) == "table" then
            for i, d in ipairs(v) do v[i] = turn(d) end
        elseif k == "orient" then
            out[k] = ORIENT_CW[v]
        elseif k ~= "color" and k ~= "look" and type(v) == "string" then
            out[k] = turn(v)
        end
    end
    return out
end

-- Turns one side of an orb from arrow to input or back. An orb needs at least one of
-- each, so when that would run out, the opposite side turns the other way.
function CF._withArrow(config, face)
    local on, count = {}, 0
    for _, f in ipairs(config.outputs) do on[f], count = true, count + 1 end
    if count == (on[face] and 1 or 3) then
        local across = Objects.Dir.opposite(face)
        on[across] = not on[across]
    end
    on[face] = not on[face]
    local outputs = {}
    for _, f in ipairs({ "N", "E", "S", "W" }) do
        if on[f] then outputs[#outputs + 1] = f end
    end
    return { outputs = outputs }
end

function CF:_rotate(x, y)
    local cell = self.grid:get(x, y)
    if not cell then return end
    if cell.type == "WALL" then
        self:_animate(x, y, { shake = 0.12 })
        play("reject")
        return
    end
    self:_configure(x, y, CF._rotated(cell.config))
    local a = self.view.anims[x .. "," .. y]
    self:_animate(x, y, { angle = -math.pi / 2 + (a and a.angle or 0) })
    play("rotate")
end

function CF:_button(id)
    local view = self.view
    local confirmed = view.confirmClear
    view.confirmClear = false
    local pref = id:match("^toggle_(%a+)$")
    if pref then
        self:_togglePref(pref)
        play("button")
        return
    elseif id:find("^open_") then
        play("button")
        local which = id:sub(6)
        self:_open(which ~= "mine" and which or nil)
        return
    elseif id == "examples" then
        play("button")
        self:_pause("examples")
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
    elseif id == "clear" then
        self:_clear(confirmed)
        return
    end

    local cell = self:_selectedPiece()
    if not cell then return end
    local x, y = self.view.selected.x, self.view.selected.y
    if id == "rotate" then
        self:_rotate(x, y)
    elseif id == "delete" then
        self:_delete(x, y)
    elseif id == "flip" and cell.type == "BOOSTER" then
        -- The beam keeps its way; the power moves to the other side of it
        local config = copyConfig(cell.config)
        config.feedFace = Objects.Dir.opposite(config.feedFace)
        self:_configure(x, y, config)
        self:_animate(x, y, { scale = 0.85 })
        play("rotate")
    elseif id == "look" and cell.type == "WALL" then
        self:_configure(x, y, { look = cell.config.look ~= "glass" and "glass" or nil })
        self:_animate(x, y, { scale = 0.85 })
        play("button")
    elseif cell.type == "ORB" then
        local face = id:match("^out_([NESW])$")
        if face then
            self:_configure(x, y, CF._withArrow(cell.config, face))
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

function CF:_simulate(dt)
    local view = self.view
    if self.solverDirty then
        self.machine = Solver.compile(self.grid:toLayout())
        view.beams, self.solverDirty = self.machine.beams, false
    end
    self.owed = self.owed + dt
    while self.owed >= GLASS_STEP - 1e-9 do
        self.machine:step(GLASS_STEP)
        self.owed = self.owed - GLASS_STEP
    end
    if #self.grid.holes > 0 then view.delivered = self.machine:delivered() end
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
    local frozen = view.paused or view.layout.turned
    if not frozen then view.time = view.time + dt end

    self.gestures:update(dt)
    self.cam:update(step)
    self:_updateDrag(step)
    self:_updateAnims(step)

    if not frozen then self:_simulate(math.min(dt, MAX_SIM_STEP)) end

    if Renderer.update then Renderer.update(view, step) end
end

function CF:draw()
    Renderer.draw(self.view)
end

return CF

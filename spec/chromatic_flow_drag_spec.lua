-- Chromatic Flow controls, driven through the raw event methods with a stubbed renderer.

local saved = {
    renderer = package.loaded["game.chromatic.renderer"],
    scene    = package.loaded["game.scenes.chromatic_flow"],
    Settings = _G.Settings, SceneManager = _G.SceneManager, Foley = _G.Foley,
    w = _G.windowWidth, h = _G.windowHeight,
}
local rendered = { updates = 0, draws = 0 }
package.loaded["game.chromatic.renderer"] = {
    update = function(view, dt) rendered.updates = rendered.updates + 1; rendered.view = view; rendered.dt = dt end,
    draw   = function(view) rendered.draws = rendered.draws + 1; rendered.view = view end,
}
package.loaded["game.scenes.chromatic_flow"] = nil

local CF      = require "game.scenes.chromatic_flow"
local Layout  = require "game.chromatic.layout"
local Session = require "game.chromatic.session"
local Solver  = require "game.chromatic.solver"

local DT = 1 / 60
local settings, pops, sounds

local function frames(s, n) for _ = 1, n or 1 do s:update(DT) end end

local function new_scene()
    settings, pops, sounds = {}, 0, {}
    _G.windowWidth, _G.windowHeight = 390, 844
    _G.Settings = { get = function(k) return settings[k] end, set = function(k, v) settings[k] = v end }
    _G.SceneManager = { pop = function() pops = pops + 1 end }
    _G.Foley = { play = function(n) assert(n, "sound without a name"); sounds[#sounds + 1] = n end }
    local s = setmetatable({}, { __index = CF })
    s:load()
    s.grid.holes = {
        { x = 16, y = 1, entryDir = "W", target = { r = 1, g = 0, b = 0 }, cos_min = 0.85, I_threshold = 1 },
    }
    return s
end

local MIRROR = { orient = "NW" }
local function put(s, x, y, t, c)
    s.grid:place(x, y, { type = t or "MIRROR", config = c or { orient = MIRROR.orient } })
end
local function at(s, x, y) return s.cam:cellCentre(x, y) end
local function tap(s, x, y, id)
    s:touchpressed(id or 1, x, y, 0, 0, 1)
    s:touchreleased(id or 1, x, y, 0, 0, 1)
end
local function tapCell(s, x, y) local px, py = at(s, x, y); tap(s, px, py) end
local function centre(r) return r.x + r.w / 2, r.y + r.h / 2 end
local function slot(s, t)
    for _, r in ipairs(s.view.layout.tray) do if r.type == t then return r end end
end
local function button(s, id)
    local sel = s.view.selected
    local cell = s.grid:get(sel.x, sel.y)
    for _, r in ipairs(Layout.inspectorButtons(s.view.layout, cell.type)) do
        if r.id == id then return r end
    end
end
local function menu(s, id)
    for _, r in ipairs(s.view.layout.pauseMenu) do if r.id == id then return r end end
end
local function tapButton(s, id) tap(s, centre(button(s, id))) end
local function tapUndo(s) tap(s, centre(s.view.layout.undo)) end
-- Picks a piece up, waits for the lift, and holds it over a cell.
local function hold(s, x0, y0, gx, gy)
    s:touchpressed(1, x0, y0)
    s:touchmoved(1, x0, y0 - 12)
    frames(s, 40)
    local px, py = at(s, gx, gy)
    s:touchmoved(1, px, py + 44)
    frames(s, 1)
    return px, py + 44
end
local function dragTo(s, fx, fy, gx, gy)
    local x, y = at(s, fx, fy)
    local ex, ey = hold(s, x, y, gx, gy)
    s:touchreleased(1, ex, ey)
end
local function near(a, b, eps)
    assert(math.abs(a - b) <= (eps or 0.01), "Expected " .. tostring(a) .. ", got " .. tostring(b))
end
local function isAt(s, x, y, t)
    local c = s.grid:get(x, y)
    assert(c and c.type == t, "expected " .. t .. " at " .. x .. "," .. y)
    return c
end
local function count(s) local n = 0; for _ in pairs(s.grid.cells) do n = n + 1 end; return n end
local function clean(s)
    assert.is_nil(s.view.drag)
    assert.is_nil(s.view.pressed)
    assert.is_true(s.gestures:isIdle())
end
local function zoomIn(s)
    s:mousemoved(195, 388, 0, 0, false)
    s:wheelmoved(0, 5)
    frames(s, 30)
end

describe("Chromatic controls: tapping pieces", function()
    it("shows the press on touch down", function()
        local s = new_scene(); put(s, 5, 5)
        local x, y = at(s, 5, 5)
        s:touchpressed(1, x, y)
        assert.equal("cell", s.view.pressed)
        assert.equal(5, s.view.pressedCell.x)
        s:touchreleased(1, x, y)
        clean(s)
    end)

    it("selects, then rotates clockwise, and empty board only deselects", function()
        local s = new_scene(); put(s, 5, 5)
        tapCell(s, 5, 5)
        assert.equal(5, s.view.selected.x)
        assert.equal("NW", s.grid:get(5, 5).config.orient)
        tapCell(s, 5, 5)
        assert.equal("NE", s.grid:get(5, 5).config.orient)
        near(-math.pi / 2, s.view.anims["5,5"].angle)
        assert.equal("NE", s.view.configs.MIRROR.orient)
        tapCell(s, 10, 12)
        assert.is_nil(s.view.selected)
        isAt(s, 5, 5, "MIRROR")
        assert.is_nil(s.grid:get(10, 12))
    end)

    it("6pt of wobble taps, 8pt picks up", function()
        local s = new_scene(); put(s, 5, 5)
        local x, y = at(s, 5, 5)
        s:touchpressed(1, x, y); s:touchmoved(1, x + 6, y); s:touchreleased(1, x + 6, y)
        assert.is_not_nil(s.view.selected)
        s:touchpressed(1, x, y); s:touchmoved(1, x + 8, y)
        assert.is_not_nil(s.view.drag)
        assert.is_nil(s.view.pressed)
        s:touchreleased(1, x + 8, y)
        isAt(s, 5, 5, "MIRROR")
    end)

    it("picks the nearest piece within 22pt, exact cell first", function()
        local s = new_scene(); put(s, 5, 5); put(s, 7, 5)
        local x, y = at(s, 5, 5)
        tap(s, x + 20, y)
        assert.equal(5, s.view.selected.x)
        s.view.selected = nil
        tap(s, x, y + 24)
        assert.is_nil(s.view.selected)
        put(s, 6, 5, "WALL", {})
        tap(s, x + 22, y)
        assert.equal(6, s.view.selected.x)
    end)

    it("holding a piece deletes nothing", function()
        local s = new_scene(); put(s, 5, 5)
        local x, y = at(s, 5, 5)
        s:touchpressed(1, x, y); frames(s, 90)
        s:onInput("LONG_PRESS", true, { x = x, y = y })
        s:touchreleased(1, x, y)
        isAt(s, 5, 5, "MIRROR")
    end)

    it("ignores the engine's duplicate TAP and DRAG actions", function()
        local s = new_scene(); put(s, 5, 5)
        local x, y = at(s, 5, 5)
        s:onInput("TAP", true, { x = x, y = y })
        s:onInput("DRAG", true, { x = x, y = y, id = 1 })
        assert.is_nil(s.view.selected)
        clean(s)
    end)

    it("repairs a collapsed piece, which can still be dragged", function()
        local s = new_scene(); put(s, 5, 5)
        s.session.vertexStates["5,5"] = { overloadTime = 5, collapsed = true }
        tapCell(s, 5, 5)
        assert.is_false(Session.isCollapsed(s.session, 5, 5))
        assert.is_nil(s.view.selected)
        assert.is_false(s.view.canUndo)
        s.session.vertexStates["5,5"] = { overloadTime = 5, collapsed = true }
        dragTo(s, 5, 5, 9, 9)
        isAt(s, 9, 9, "MIRROR")
        assert.is_false(Session.isCollapsed(s.session, 9, 9))
    end)
end)

describe("Chromatic controls: dragging pieces", function()
    it("eases to 44pt above the finger and stays in the grid meanwhile", function()
        local s = new_scene(); put(s, 5, 5)
        local x, y = at(s, 5, 5)
        s:touchpressed(1, x, y); s:touchmoved(1, x + 10, y)
        near(x + 10, s.view.drag.x); near(y, s.view.drag.y)
        frames(s, 3)
        assert(s.view.drag.y < y - 5 and s.view.drag.y > y - 44, "should be easing")
        frames(s, 40)
        near(y - 44, s.view.drag.y, 0.1)
        assert.equal(5, s.view.drag.from.x)
        isAt(s, 5, 5, "MIRROR")
    end)

    it("a mouse drag has no lift", function()
        local s = new_scene(); put(s, 5, 5)
        local x, y = at(s, 5, 5)
        s:mousepressed(x, y, 1, false)
        s:mousemoved(x + 60, y, 60, 0, false)
        frames(s, 40)
        near(y, s.view.drag.y, 0.1)
        s:mousereleased(x + 60, y, 1, false)
        assert.equal(1, count(s))
        assert.is_nil(s.grid:get(5, 5))
    end)

    it("lands under the drawn piece, not the finger", function()
        local s = new_scene(); put(s, 5, 5)
        dragTo(s, 5, 5, 9, 12)
        isAt(s, 9, 12, "MIRROR")
        assert.is_nil(s.grid:get(5, 5))
        assert.equal(9, s.view.selected.x)
        clean(s)
    end)

    it("the target cell has hysteresis", function()
        local s = new_scene(); put(s, 5, 5)
        local x, y = at(s, 5, 5)
        local ex, ey = hold(s, x, y, 9, 9)
        local cs = s.cam.cs
        s:touchmoved(1, ex + cs * 0.55, ey)
        assert.equal(9, s.view.drag.cell.x)
        s:touchmoved(1, ex + cs * 0.65, ey)
        assert.equal(10, s.view.drag.cell.x)
        s:touchmoved(1, ex + cs * 0.45, ey)
        assert.equal(10, s.view.drag.cell.x)
    end)

    it("an occupied cell or target sends it to a free neighbour, harming nothing", function()
        local s = new_scene(); put(s, 5, 5); put(s, 9, 9, "WALL", {})
        dragTo(s, 5, 5, 9, 9)
        isAt(s, 9, 9, "WALL")
        assert.equal(2, count(s))
        assert.is_nil(s.grid:get(5, 5))
        local sel = s.view.selected
        assert.equal(1, math.abs(sel.x - 9) + math.abs(sel.y - 9))

        s = new_scene(); put(s, 5, 5)
        dragTo(s, 5, 5, 16, 1)
        assert.is_nil(s.grid:get(16, 1))
        assert.equal(1, count(s))
        assert.is_nil(s.grid:get(5, 5))
    end)

    it("springs home when everything nearby is taken", function()
        local s = new_scene(); put(s, 2, 2)
        for x = 8, 10 do for y = 8, 10 do put(s, x, y, "WALL", {}) end end
        local x, y = at(s, 2, 2)
        local ex, ey = hold(s, x, y, 9, 9)
        assert.is_false(s.view.drag.valid)
        s:touchreleased(1, ex, ey)
        isAt(s, 2, 2, "MIRROR")
        isAt(s, 9, 9, "WALL")
        assert.is_false(s.view.canUndo)
        near(7, s.view.anims["2,2"].dx, 0.05)
        frames(s, 60)
        assert.is_nil(s.view.anims["2,2"])
    end)

    it("dropping on the dock deletes", function()
        local s = new_scene(); put(s, 5, 5)
        local x, y = at(s, 5, 5)
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 10); frames(s, 40)
        s:touchmoved(1, x, 800); frames(s, 1)
        assert.is_true(s.view.drag.overTrash)
        assert.is_nil(s.view.drag.cell)
        s:touchreleased(1, x, 800)
        assert.equal(0, count(s))
        clean(s)
    end)

    it("a quick sloppy tap does not move the piece", function()
        local s = new_scene(); put(s, 5, 5)
        local x, y = at(s, 5, 5)
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 10); frames(s, 5)
        s:touchreleased(1, x, y - 10)
        isAt(s, 5, 5, "MIRROR")
        assert.is_false(s.view.canUndo)
    end)

    it("auto-pans near an edge when zoomed in, not on a fitted board", function()
        for _, zoom in ipairs({ true, false }) do
            local s = new_scene()
            if zoom then zoomIn(s) end
            local gx, gy = s.cam:toCell(195, 388)
            put(s, gx, gy)
            local x, y = at(s, gx, gy)
            s:touchpressed(1, x, y); s:touchmoved(1, x + 10, y); frames(s, 30)
            s:touchmoved(1, 385, y); frames(s, 1)
            local camX, cellX = s.cam.x, s.view.drag.cell.x
            frames(s, 60)
            if zoom then
                assert(s.cam.x < camX - 50, "should pan")
                assert(s.view.drag.cell.x > cellX, "target should follow the board")
            else
                near(camX, s.cam.x)
            end
        end
    end)

    it("a second finger is ignored", function()
        local s = new_scene(); put(s, 5, 5); put(s, 12, 12)
        local x, y = at(s, 5, 5)
        local ex, ey = hold(s, x, y, 9, 9)
        local cs = s.cam.cs
        local ox, oy = at(s, 12, 12)
        s:touchpressed(2, ox, oy); s:touchmoved(2, ox + 50, oy); s:touchreleased(2, ox + 50, oy)
        assert.equal(cs, s.cam.cs)
        s:touchreleased(1, ex, ey)
        isAt(s, 9, 9, "MIRROR"); isAt(s, 12, 12, "MIRROR")
        clean(s)
    end)

    it("pause, resume, resize and unload cancel safely", function()
        for _, how in ipairs({ "pause", "resume", "onResize", "unload" }) do
            local s = new_scene(); put(s, 5, 5)
            local x, y = at(s, 5, 5)
            local ex, ey = hold(s, x, y, 9, 9)
            s[how](s, 430, 932)
            clean(s)
            s:touchmoved(1, ex, ey); s:touchreleased(1, ex, ey)
            isAt(s, 5, 5, "MIRROR")
            assert.equal(1, count(s))
        end
    end)
end)

describe("Chromatic controls: tray", function()
    it("drag up places a new piece and selects it", function()
        local s = new_scene()
        s.view.configs.SOURCE = { color = "B", dir = "S" }
        local x, y = centre(slot(s, "SOURCE"))
        s:touchpressed(1, x, y)
        assert.equal("tray_SOURCE", s.view.pressed)
        s:touchreleased(1, x, y); tap(s, x, y)
        local ex, ey = hold(s, x, y, 6, 6)
        assert.is_nil(s.view.drag.from)
        s:touchreleased(1, ex, ey)
        local c = isAt(s, 6, 6, "SOURCE")
        assert.equal("B", c.config.color)
        assert.not_equal(s.view.configs.SOURCE, c.config)
        assert.equal(6, s.view.selected.x)
    end)

    it("dropping it back on the dock just cancels", function()
        local s = new_scene()
        local x, y = centre(slot(s, "PRISM"))
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 20); frames(s, 40)
        assert.is_false(s.view.drag.overTrash)
        s:touchmoved(1, x, 820); s:touchreleased(1, x, 820)
        assert.equal(0, count(s))
        assert.is_false(s.view.canUndo)
        clean(s)
    end)

    it("tap arms, places repeatedly, and tapping the slot again disarms", function()
        local s = new_scene()
        local x, y = centre(slot(s, "WALL"))
        tap(s, x, y)
        assert.equal("WALL", s.view.armed)
        tapCell(s, 4, 4); tapCell(s, 5, 4)
        isAt(s, 4, 4, "WALL"); isAt(s, 5, 4, "WALL")
        assert.equal("WALL", s.view.armed)
        tapCell(s, 16, 1)
        assert.equal(2, count(s))
        tap(s, x, y)
        assert.is_nil(s.view.armed)
        tapCell(s, 10, 10)
        assert.equal(2, count(s))
    end)

    it("an armed tap on a piece selects it and disarms", function()
        local s = new_scene(); put(s, 5, 5)
        tap(s, centre(slot(s, "WALL")))
        tapCell(s, 5, 5)
        assert.is_nil(s.view.armed)
        assert.equal(5, s.view.selected.x)
        assert.equal(1, count(s))
    end)
end)

describe("Chromatic controls: inspector", function()
    it("colour, rotate and delete act on the selected piece", function()
        local s = new_scene(); put(s, 5, 5, "SOURCE", { color = "R", dir = "E" })
        tapCell(s, 5, 5)
        tapButton(s, "color_G"); tapButton(s, "rotate")
        assert.same({ color = "G", dir = "S" }, s.grid:get(5, 5).config)
        assert.same({ color = "G", dir = "S" }, s.view.configs.SOURCE)
        tapButton(s, "delete")
        assert.equal(0, count(s))
        assert.is_nil(s.view.selected)
    end)

    it("each side of an orb switches between arrow and input", function()
        local s = new_scene(); put(s, 5, 5, "ORB", { outputs = { "N", "E" } })
        tapCell(s, 5, 5)
        local function out() return table.concat(s.grid:get(5, 5).config.outputs) end
        tapButton(s, "out_S"); assert.equal("NES", out())
        tapButton(s, "out_W"); assert.equal("NSW", out())       -- needs an input, so the side across becomes one
        tapButton(s, "out_N"); assert.equal("SW", out())
        tapButton(s, "out_S"); assert.equal("W", out())
        tapButton(s, "out_W"); assert.equal("E", out())         -- needs an arrow, so it moves across
        math.randomseed(7)
        local seen = {}
        for _ = 1, 400 do
            local face = ({ "N", "E", "S", "W" })[math.random(4)]
            local had = out():find(face) ~= nil
            tapButton(s, "out_" .. face)
            local now = out()
            assert((now:find(face) ~= nil) ~= had, "the side that was tapped must change")
            assert(#now >= 1 and #now <= 3, "arrows: " .. now)
            seen[now] = true
        end
        local n = 0
        for _ in pairs(seen) do n = n + 1 end
        assert.equal(14, n, "every arrangement can be reached")
    end)

    it("rotating an orb turns all its arrows", function()
        local s = new_scene(); put(s, 5, 5, "ORB", { outputs = { "N", "S", "W" } })
        tapCell(s, 5, 5); tapButton(s, "rotate")
        assert.equal("EWN", table.concat(s.grid:get(5, 5).config.outputs))
    end)

    it("an orb's buttons sit on the sides they change", function()
        for _, width in ipairs({ 320, 390, 1024 }) do
            local L = Layout.compute(width, 844, 16, 20)
            local c = Layout.orbCross(L)
            local mx, my = centre(c)
            local want = { out_N = { 0, -1 }, out_E = { 1, 0 }, out_S = { 0, 1 }, out_W = { -1, 0 } }
            for _, r in ipairs(Layout.inspectorButtons(L, "ORB")) do
                assert(r.y >= L.dock.y and r.y + r.h <= L.dock.y + L.dock.h, r.id .. " leaves the dock")
                if want[r.id] then
                    local x, y = centre(r)
                    local reach = (c.w - r.w) / 2
                    assert(math.abs(x - mx - want[r.id][1] * reach) < 0.01 and math.abs(y - my - want[r.id][2] * reach) < 0.01, r.id)
                end
            end
        end
    end)

    it("every piece rotates clockwise", function()
        local p = CF._rotated({ inputFace = "W", outputR = "N", outputG = "E", outputB = "S" })
        assert.same({ inputFace = "N", outputR = "E", outputG = "S", outputB = "W" }, p)
        local b = CF._rotated({ feedFace = "N", passFace = "W", exitFace = "E" })
        assert.same({ feedFace = "E", passFace = "N", exitFace = "S" }, b)
        assert.equal("NW", CF._rotated({ orient = "SW" }).orient)
    end)

    it("sliding off a button cancels it", function()
        local s = new_scene(); put(s, 5, 5)
        tapCell(s, 5, 5)
        local x, y = centre(button(s, "delete"))
        s:touchpressed(1, x, y)
        assert.equal("delete", s.view.pressed)
        s:touchmoved(1, x, y - 80)
        assert.is_nil(s.view.pressed)
        s:touchreleased(1, x, y - 80)
        isAt(s, 5, 5, "MIRROR")
    end)
end)

describe("Chromatic controls: guessing what was meant", function()
    -- Zoomed in, with row gy's centre at screen height sy
    local function rowAt(s, gy, sy)
        s.cam.cs = 48
        s.cam.x = -100
        s.cam.y = sy - (gy - 0.5) * 48
    end

    it("a tap that slips selects the piece, even at the edge of the delete zone", function()
        local s = new_scene(); put(s, 5, 10)
        rowAt(s, 10, s.view.layout.dock.y - 4)
        local x, y = at(s, 5, 10)
        s:mousepressed(x, y, 1, false)
        s:mousemoved(x, y + 10, 0, 10, false)
        assert.is_true(s.view.drag.overTrash)
        s:mousereleased(x, y + 10, 1, false)
        isAt(s, 5, 10, "MIRROR")
        assert.equal(5, s.view.selected.x)
        assert.is_false(s.view.canUndo)
        clean(s)
    end)

    it("a tray tap that slips arms the piece", function()
        local s = new_scene()
        local x, y = centre(slot(s, "PRISM"))
        s:touchpressed(1, x, y)
        s:touchmoved(1, x, y - 10)
        s:touchreleased(1, x, y - 10)
        assert.equal("PRISM", s.view.armed)
        assert.equal(0, count(s))
    end)

    it("never picks up a piece hidden behind the dock", function()
        local s = new_scene(); put(s, 5, 10)
        local dockY = s.view.layout.dock.y
        s.cam.cs, s.cam.x, s.cam.y = 32, 0, dockY + 18 - 9.5 * 32   -- top edge 2pt below the dock's
        local x = at(s, 5, 10)
        tap(s, x, dockY - 2)
        assert.is_nil(s.view.selected)
    end)

    it("never drops a piece into a cell hidden behind the HUD", function()
        local s = new_scene(); put(s, 5, 2, "WALL", {}); put(s, 5, 8)
        local top = s.view.layout.play.y
        rowAt(s, 2, top + 4)
        s.view.selected = nil
        local x, y = at(s, 5, 8)
        s:mousepressed(x, y, 1, false)
        s:mousemoved(x, y - 20, 0, -20, false)
        local tx = at(s, 5, 2)
        s:mousemoved(tx, top + 1, 0, 0, false)
        local c = s.view.drag.cell
        assert(c == nil or c.y ~= 1, "aimed at the hidden first row")
        s:mousereleased(tx, top + 1, 1, false)
        assert.is_nil(s.grid:get(5, 1))
        assert.equal(2, count(s))
    end)

    it("a long stall on the last frame can't skip the game-over tap guard", function()
        local s = new_scene(); put(s, 5, 5); frames(s, 1)
        s.session.isOver = true
        s:update(0.9)
        assert.is_true(s.view.gameOver)
        assert(s.view.gameOverTime < 0.5)
    end)
end)
describe("Chromatic: pausing", function()
    local function playing()
        local s = new_scene()
        put(s, 5, 5, "SOURCE", { color = "R", dir = "E" })
        frames(s, 2)
        return s
    end

    it("freezes the clock and ignores the board until resumed", function()
        local s = playing()
        tap(s, centre(s.view.layout.pause))
        local elapsed, gamma = s.session.elapsed, s.session.gamma
        frames(s, 120)
        assert.equal(elapsed, s.session.elapsed)
        assert.equal(gamma, s.session.gamma)
        tapCell(s, 5, 5); s:wheelmoved(0, 5)
        assert.is_nil(s.view.selected)
        tap(s, centre(menu(s, "resume")))
        assert.is_nil(s.view.paused)
        frames(s, 2)
        assert(s.session.elapsed > elapsed)
    end)

    it("pausing in the middle of a drag puts the piece back", function()
        local s = playing()
        local x, y = at(s, 5, 5)
        hold(s, x, y, 9, 9)
        s:onInput("UI_BACK", true)
        clean(s)
        isAt(s, 5, 5, "SOURCE")
    end)

    it("pauses by itself when the app loses focus or was in the background", function()
        local heard = {}
        local original = love.focus
        love.focus = function(f) heard[#heard + 1] = f end
        local before = love.focus
        local s = playing()
        -- Both events can arrive together, after the app is already back
        love.focus(false); love.focus(true)
        assert.equal("menu", s.view.paused)
        assert.equal(2, #heard)
        s:unload()
        assert.equal(before, love.focus)
        s = playing(); s:load(); s:unload()
        assert.equal(before, love.focus)

        s = playing()
        s.lastClock = os.time() - 60        -- asleep: the wall clock moved, dt didn't
        frames(s, 1)
        assert.equal("menu", s.view.paused)
        s:unload()

        s = playing()
        local elapsed = s.session.elapsed
        s:update(30)
        assert.equal("menu", s.view.paused)
        assert.equal(elapsed, s.session.elapsed)

        -- Nothing to protect before the first move
        s = new_scene(); frames(s, 1); love.focus(false); frames(s, 1)
        assert.is_nil(s.view.paused)
        love.focus = original
    end)

    it("writes the best score and settings at once when pausing", function()
        local s = playing()
        local saves = 0
        _G.Settings.save = function() saves = saves + 1 end
        s.session.totalScore = 30
        s:onInput("UI_BACK", true)
        assert.equal(30, settings.cf_best_score); assert.equal(1, saves)
    end)

    it("closing pause with a button still held doesn't press it later", function()
        local s = playing()
        s:onInput("UI_BACK", true)
        local x, y = centre(menu(s, "restart"))
        s:mousepressed(x, y, 1, false)
        s:onInput("UI_BACK", true)
        s:mousereleased(x, y, 1, false)
        isAt(s, 5, 5, "SOURCE")
        clean(s)
    end)

    it("remembers the settings, including ones turned off", function()
        local s = playing()
        assert.is_true(s.view.prefs.sound); assert.is_false(s.view.prefs.calm)
        tap(s, centre(s.view.layout.pause))
        for _, id in ipairs({ "toggle_sound", "toggle_shapes", "toggle_calm" }) do tap(s, centre(menu(s, id))) end
        local n = #sounds
        tap(s, centre(menu(s, "resume")))
        assert.equal(n, #sounds)
        s:load()
        assert.is_false(s.view.prefs.sound)
        assert.is_true(s.view.prefs.shapes); assert.is_true(s.view.prefs.calm)
        s:_togglePref("sound")
        assert.equal(1, settings.cf_sound)
    end)

    it("help opens and returns to the menu, and restart starts over", function()
        local s = playing()
        tap(s, centre(s.view.layout.pause))
        tap(s, centre(menu(s, "help")))
        assert.equal("help", s.view.paused)
        tap(s, centre(s.view.layout.helpClose))
        assert.equal("menu", s.view.paused)
        tap(s, centre(menu(s, "restart")))
        assert.is_nil(s.view.paused); assert.equal(0, count(s))
    end)

    it("a phone turned sideways freezes the game and takes no input", function()
        local s = playing()
        s:onResize(844, 370)
        local elapsed = s.session.elapsed
        frames(s, 30); tapCell(s, 5, 5)
        local cs = s.cam.cs
        s:wheelmoved(0, 5); frames(s, 10)
        assert.equal(cs, s.cam.cs)
        assert.equal(elapsed, s.session.elapsed)
        assert.is_nil(s.view.selected)
        s:onResize(390, 844); frames(s, 2)
        assert(s.session.elapsed > elapsed)
    end)

    it("the clock waits for the first piece", function()
        local s = new_scene(); frames(s, 300)
        assert.equal(0, s.session.elapsed)
        put(s, 5, 5); frames(s, 2)
        assert(s.session.elapsed > 0)
    end)
end)

describe("Chromatic: feedback", function()
    it("a tap between two small pieces zooms in instead of guessing", function()
        local s = new_scene(); put(s, 5, 5); put(s, 6, 5)
        local x, y = at(s, 5, 5)
        tap(s, x + s.cam.cs / 2, y)
        assert.is_nil(s.view.selected)
        frames(s, 30)
        assert(s.cam.cs > 40, "should have zoomed in")
        tapCell(s, 6, 5)
        assert.equal(6, s.view.selected.x)
    end)

    it("plays a sound when a target lights, a piece overloads and a piece breaks", function()
        local s = new_scene()
        s.grid.holes[1] = { x = 8, y = 5, entryDir = "E", target = { r = 1, g = 0, b = 0 }, cos_min = 0.85, I_threshold = 1 }
        put(s, 6, 5, "SOURCE", { color = "R", dir = "E" })
        local function heard(name) local n = 0; for _, v in ipairs(sounds) do if v == name then n = n + 1 end end; return n end
        frames(s, 30)
        assert.equal(1, heard("chime"))
        put(s, 7, 10, "ORB", { outputs = { "N", "E" } })
        put(s, 6, 10, "SOURCE", { color = "R", dir = "E" })
        s.session.elapsed, s.solverDirty = 400, true
        frames(s, 20)
        assert.equal(1, heard("warning"))
        s.session.vertexStates["7,10"].overloadTime = 4.99
        frames(s, 20)
        assert.equal(1, heard("error"))
    end)
end)

describe("Chromatic controls: undo", function()
    local function source() return { color = "R", dir = "E" } end

    it("undoes place, move, rotate, colour, arrows and delete exactly", function()
        local s = new_scene()
        tap(s, centre(slot(s, "WALL"))); tapCell(s, 3, 3)
        tapUndo(s)
        assert.equal(0, count(s))
        assert.is_false(s.view.canUndo)

        s = new_scene(); put(s, 5, 5, "SOURCE", source())
        dragTo(s, 5, 5, 9, 9); tapUndo(s)
        assert.same(source(), isAt(s, 5, 5, "SOURCE").config)
        assert.is_nil(s.grid:get(9, 9))
        assert.equal(5, s.view.selected.x)

        for _, id in ipairs({ "rotate", "color_B", "delete" }) do
            s = new_scene(); put(s, 5, 5, "SOURCE", source())
            tapCell(s, 5, 5); tapButton(s, id)
            assert.is_true(s.view.canUndo)
            tapUndo(s)
            assert.same(source(), isAt(s, 5, 5, "SOURCE").config)
        end

        s = new_scene(); put(s, 5, 5, "ORB", { outputs = { "S", "W" } })
        tapCell(s, 5, 5); tapButton(s, "out_N"); tapUndo(s)
        assert.equal("SW", table.concat(s.grid:get(5, 5).config.outputs))
    end)

    it("keeps 40 steps and leaves time and score alone", function()
        local s = new_scene(); put(s, 5, 5)
        tapCell(s, 5, 5)
        for _ = 1, 45 do tapCell(s, 5, 5) end
        s.session.totalScore, s.session.elapsed = 12, 34
        for _ = 1, 45 do tapUndo(s) end
        assert.is_false(s.view.canUndo)
        -- 5 of 45 quarter turns are beyond the limit: NW + 5 = NE
        assert.equal("NE", s.grid:get(5, 5).config.orient)
        assert.equal(12, s.session.totalScore)
        assert.equal(34, s.session.elapsed)
    end)
end)

describe("Chromatic controls: camera", function()
    it("one finger pans with inertia that stops", function()
        local s = new_scene(); zoomIn(s)
        s:touchpressed(1, 300, 400)
        for i = 1, 8 do s:touchmoved(1, 300 - i * 9, 400); frames(s, 1) end
        s:touchreleased(1, 228, 400)
        local x = s.cam.x
        frames(s, 6)
        assert(s.cam.x < x - 5, "should glide")
        frames(s, 300)
        assert.equal(0, s.cam:speed())
        clean(s)
    end)

    it("touching a gliding board only stops it", function()
        local s = new_scene(); zoomIn(s)
        local gx, gy = s.cam:toCell(195, 388)
        s.view.selected = { x = gx, y = gy }; put(s, gx, gy)
        s.cam.vx = 500
        tap(s, 60, 200)
        assert.equal(0, s.cam:speed())
        assert.is_not_nil(s.view.selected)
    end)

    it("pan to pinch to pan never jumps, and edits nothing", function()
        local s = new_scene(); zoomIn(s)
        local gx, gy = s.cam:toCell(300, 400)
        put(s, gx, gy)
        local cam = s.cam
        local function steady(fn)
            local x, y, cs = cam.x, cam.y, cam.cs
            fn()
            near(x, cam.x, 0.001); near(y, cam.y, 0.001); near(cs, cam.cs, 0.001)
        end
        s:touchpressed(1, 100, 300); s:touchmoved(1, 100, 320); s:touchmoved(1, 100, 330)
        steady(function() s:touchpressed(2, 300, 400) end)
        local mx, my = 200, 365
        local wx, wy = (mx - cam.x) / cam.cs, (my - cam.y) / cam.cs
        s:touchmoved(1, 90, 325); s:touchmoved(2, 310, 405)
        near(mx, cam.x + wx * cam.cs, 0.001); near(my, cam.y + wy * cam.cs, 0.001)
        assert(cam.cs > 48, "should zoom in")
        steady(function() s:touchreleased(1, 90, 325) end)
        local x = cam.x
        s:touchmoved(2, 305, 405)
        near(x - 5, cam.x)
        s:touchreleased(2, 305, 405)
        clean(s)
        isAt(s, gx, gy, "MIRROR")
        assert.is_nil(s.view.selected)
        assert.is_false(s.view.canUndo)
    end)

    it("double tap zooms in about the point, then back to fit", function()
        local s = new_scene()
        local fit = s.cam.cs
        for _, want in ipairs({ 48, fit }) do
            tap(s, 195, 388); frames(s, 5); tap(s, 195, 388)
            frames(s, 40)
            near(want, s.cam.cs)
        end
    end)

    it("wheel zoom keeps the point under the cursor", function()
        local s = new_scene(); zoomIn(s)
        local wx = (150 - s.cam.x) / s.cam.cs
        s:mousemoved(150, 400, 0, 0, false)
        s:wheelmoved(0, 1); frames(s, 20)
        near(150, s.cam.x + wx * s.cam.cs)
    end)

    it("survives unknown releases and scrambled touches", function()
        local s = new_scene(); put(s, 5, 5); put(s, 8, 12, "WALL", {})
        s:touchreleased(77, 10, 10); s:touchmoved(77, 10, 10)
        local seed = 12345
        local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648; return math.floor(seed / 65536) % n end
        for _ = 1, 3000 do
            local id, x, y, op = rnd(3), rnd(390), 70 + rnd(774), rnd(8)
            if op < 2 then s:touchpressed(id, x, y)
            elseif op < 6 then s:touchmoved(id, x, y)
            elseif op == 6 then s:touchreleased(id, x, y)
            else s:_updateDrag(DT); s.cam:update(DT); s:_updateAnims(DT); s.gestures:update(DT) end
            assert(s.cam.x == s.cam.x and s.cam.cs == s.cam.cs, "NaN camera")
        end
        for id = 0, 2 do s:touchreleased(id, 100, 100) end
        clean(s)
    end)
end)

describe("Chromatic simulation", function()
    local function counting(fn)
        local real, n = Solver.solve, 0
        Solver.solve = function(...) n = n + 1; return real(...) end
        local ok, err = pcall(fn, function() return n end)
        Solver.solve = real
        assert(ok, err)
    end

    it("solves at most every 0.1s when idle, but updates the session every frame", function()
        counting(function(n)
            local s = new_scene(); put(s, 5, 5)
            frames(s, 60)
            assert(n() >= 9 and n() <= 11, "solved " .. n() .. " times")
            near(1, s.session.elapsed, 0.001)
        end)
    end)

    it("solves in the same update as an edit", function()
        counting(function(n)
            local s = new_scene(); put(s, 5, 5, "SOURCE", { color = "R", dir = "E" })
            frames(s, 1)
            assert.is_not_nil(s.view.beams["6,5,E"])
            tapCell(s, 5, 5); tapCell(s, 5, 5)
            local before = n()
            frames(s, 1)
            assert.equal(before + 1, n())
            assert.is_nil(s.view.beams["6,5,E"])
            assert.is_not_nil(s.view.beams["5,6,S"])
        end)
    end)

    it("a collapse forces a new solve and blocks the piece", function()
        counting(function(n)
            local s = new_scene()
            put(s, 2, 5, "SOURCE", { color = "R", dir = "E" })
            put(s, 3, 5, "ORB", { outputs = { "N", "E" } })
            s.session.elapsed, s.session.gamma = 400, 8.5
            frames(s, 1)
            assert.is_not_nil(s.view.beams["4,5,E"])
            s.session.vertexStates["3,5"].overloadTime = 4.99
            frames(s, 1)
            assert.is_true(Session.isCollapsed(s.session, 3, 5))
            local before = n()
            frames(s, 1)
            assert.equal(before + 1, n())
            assert.is_nil(s.view.beams["4,5,E"])
            isAt(s, 3, 5, "ORB")
            tapCell(s, 3, 5); frames(s, 1)
            assert.is_not_nil(s.view.beams["4,5,E"])
        end)
    end)

    it("hands one reused view to the renderer, with a clamped step", function()
        local s = new_scene()
        rendered.updates, rendered.draws = 0, 0
        s:update(0.5); s:draw()
        assert.equal(1, rendered.updates); assert.equal(1, rendered.draws)
        assert.equal(s.view, rendered.view)
        near(0.05, rendered.dt, 1e-9)
    end)
end)

describe("Chromatic session end and leaving", function()
    it("leaving takes two taps, pause then exit, and saves a beaten best score", function()
        local s = new_scene()
        s.session.totalScore = 41.9
        tap(s, centre(s.view.layout.pause))
        assert.equal("menu", s.view.paused)
        assert.equal(0, pops)
        tap(s, centre(menu(s, "exit")))
        frames(s, 10)
        assert.equal(1, pops)
        assert.equal(41, settings.cf_best_score)
    end)

    it("escape and unload save too, and never lower the best", function()
        local s = new_scene(); s.session.totalScore = 7
        s:onInput("UI_BACK", true)
        assert.equal("menu", s.view.paused)
        assert.equal(0, pops); assert.equal(7, settings.cf_best_score)
        s:onInput("UI_BACK", true)
        assert.is_nil(s.view.paused)
        s = new_scene(); s.session.totalScore = 9
        s:unload()
        assert.equal(9, settings.cf_best_score)
        s = new_scene(); s.view.best = 50; s.session.totalScore = 9
        s:unload()
        assert.is_nil(settings.cf_best_score)
    end)

    it("game over cancels the drag and only again and exit respond, after 0.5s", function()
        local s = new_scene(); put(s, 5, 5)
        local x, y = at(s, 5, 5)
        hold(s, x, y, 9, 9)
        s.session.totalScore, s.session.isOver = 20, true
        frames(s, 1)
        assert.is_true(s.view.gameOver)
        assert.equal(20, settings.cf_best_score)
        clean(s)
        local ax, ay = centre(s.view.layout.again)
        tap(s, ax, ay)
        assert.is_true(s.view.gameOver)
        frames(s, 35)
        tapCell(s, 5, 5); tap(s, centre(s.view.layout.pause))
        assert.is_nil(s.view.selected); assert.is_nil(s.view.paused); assert.equal(0, pops)
        tap(s, ax, ay)
        assert.is_false(s.view.gameOver)
        assert.equal(0, count(s)); assert.equal(20, s.view.best)

        put(s, 5, 5); s.session.isOver = true; frames(s, 35)
        tap(s, centre(s.view.layout.exit)); frames(s, 10)
        assert.equal(1, pops)
    end)

    it("leaving does not press what is underneath on the menu", function()
        local Touch = require "engine.input.touch_handler"
        local Input = require "engine.input.input_manager"
        for _, hz in ipairs({ 60, 120 }) do
            Input.init(); Touch.init()
            local s = new_scene()
            local menuTaps, onTop = 0, true
            _G.SceneManager = { pop = function() onTop = false end }
            Input.registerListener("scenes", function(action, pressed, meta)
                if onTop then s:onInput(action, pressed, meta)
                elseif action == "TAP" then menuTaps = menuTaps + 1 end
            end)
            s:onInput("UI_BACK", true)
            local x, y = centre(menu(s, "exit"))
            Touch.touchpressed(1, x, y); s:touchpressed(1, x, y)
            Touch.touchreleased(1, x, y); s:touchreleased(1, x, y)
            for _ = 1, 30 do
                Input.update(1 / hz)
                if onTop then s:update(1 / hz) end
            end
            assert.is_false(onTop)
            assert.equal(0, menuTaps)
        end
        require("engine.input.input_manager").init()
    end)

    it("only uses sounds that exist", function()
        local f = assert(io.open("engine/audio/foley.lua")); local src = f:read("*a"); f:close()
        local s = new_scene(); put(s, 5, 5)
        dragTo(s, 5, 5, 9, 9); tapCell(s, 9, 9); tapUndo(s); tapButton(s, "delete")
        assert(#sounds > 4, "expected sounds")
        for _, n in ipairs(sounds) do assert(src:find("\n    " .. n .. "%s*= { spec"), "no such cue: " .. n) end
    end)
end)

package.loaded["game.chromatic.renderer"] = saved.renderer
package.loaded["game.scenes.chromatic_flow"] = saved.scene
_G.Settings, _G.SceneManager, _G.Foley = saved.Settings, saved.SceneManager, saved.Foley
_G.windowWidth, _G.windowHeight = saved.w, saved.h

-- Chromatic Flow controls, driven through the raw event methods with a stubbed renderer.

local saved = {
    renderer = package.loaded["game.renderer"],
    scene    = package.loaded["game.scene"],
}
local rendered = { updates = 0, draws = 0, ended = 0 }
package.loaded["game.renderer"] = {
    update = function(view, dt) rendered.updates = rendered.updates + 1; rendered.view = view; rendered.dt = dt end,
    endEffects = function() rendered.ended = rendered.ended + 1 end,
    draw   = function(view) rendered.draws = rendered.draws + 1; rendered.view = view end,
}
package.loaded["game.scene"] = nil

local CF      = require "game.scene"
local Layout  = require "game.layout"
local Save    = require "game.save"
local Screen  = require "game.screen"
local Sounds  = require "game.sounds"
local Solver  = require "game.solver"

local Levels  = require "game.level_book"
local Map     = require "touch_map"

local DT = 1 / 60
local settings, sounds

local function frames(s, n) for _ = 1, n or 1 do s:update(DT) end end

local function new_scene()
    settings, sounds = { open = "mine", camera = "0,0,0" }, {}          -- all of the board is in sight
    Screen.w, Screen.h = 390, 844
    Save.get, Save.set, Save.flush = function(k) return settings[k] end, function(k, v) settings[k] = v end, function() end
    Sounds.play = function(n) assert(Sounds.EVENTS[n], "no such sound: " .. tostring(n)); sounds[#sounds + 1] = n end
    local s = setmetatable({}, { __index = CF })
    s:load()
    s.grid.holes = {
        { x = 16, y = 1, entryDir = "W", target = { r = 1, g = 0, b = 0 } },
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
local function handle(s, id)
    for _, h in ipairs(Layout.gripOf(s.view).handles) do if h.id == id then return h.x, h.y end end
    error("no handle " .. id)
end
-- Taps a button on a menu or on the glass that asks, and lets the change settle
local function go(s, r) frames(s, 15); tap(s, centre(r)); frames(s, 15) end
local function pick(s, list, id)
    for _, r in ipairs(s.view.layout[list]) do if r.id == id then return go(s, r) end end
    error("no " .. id)
end
-- Where a turning arrow of the selected piece is: way 1 clockwise, -1 the other
local function arrowAt(s, way, turned)
    local g = Layout.gripOf(s.view)
    local a = (way > 0 and g.cw or g.ccw) + (turned or 0)
    return g.x + math.cos(a) * g.r, g.y + math.sin(a) * g.r
end
local function tapArrow(s, way) tap(s, arrowAt(s, way)) end
-- Drags the clockwise arrow round the piece by an angle
local function turnBy(s, angle, keep)
    s:touchpressed(1, arrowAt(s, 1))
    local x, y
    for i = 1, 40 do x, y = arrowAt(s, 1, angle * i / 40); s:touchmoved(1, x, y); frames(s, 1) end
    if not keep then s:touchreleased(1, x, y) end
end
local function tapHandle(s, id) tap(s, handle(s, id)) end
-- Pulls a handle along by some points
local function pull(s, id, dx, dy, keep)
    local x, y = handle(s, id)
    s:touchpressed(1, x, y)
    for i = 1, 10 do s:touchmoved(1, x + dx * i / 10, y + dy * i / 10); frames(s, 1) end
    if not keep then s:touchreleased(1, x + dx, y + dy) end
end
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
local function remove(s, x, y)
    local px, py = at(s, x, y)
    s:touchpressed(1, px, py); s:touchmoved(1, px, py - 12); frames(s, 40)
    s:touchmoved(1, px, s.view.layout.dock.y + 60); frames(s, 1); s:touchreleased(1, px, s.view.layout.dock.y + 60)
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

    it("a tap selects, another one changes the piece, one elsewhere lets go of it", function()
        local s = new_scene(); put(s, 5, 5); put(s, 9, 9, "PRISM", { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" })
        local function orient() return s.grid:get(5, 5).config.orient end
        tapCell(s, 5, 5); assert.equal(5, s.view.selected.x); assert.equal("NW", orient())
        assert.is_nil(Layout.gripOf(s.view))                      -- a mirror needs nothing around it
        tapCell(s, 5, 5); assert.equal("NE", orient()); assert.equal(5, s.view.selected.x)
        near(-math.pi / 2, s.view.anims["5,5"].angle)
        assert.equal("NE", s.view.configs.MIRROR.orient)
        tapCell(s, 5, 5); assert.equal("NW", orient())
        tapCell(s, 9, 9); assert.equal(9, s.view.selected.x)
        local function side() return s.grid:get(9, 9).config.inputFace end
        assert.equal("W", side()); tapArrow(s, 1); assert.equal("N", side()); tapArrow(s, -1); tapArrow(s, -1); assert.equal("S", side())
        tapCell(s, 9, 9); assert.equal("W", side())
        tapCell(s, 3, 14)
        assert.is_nil(s.view.selected); assert.equal(2, count(s)); assert.equal("deselect", sounds[#sounds])
        local n = #sounds; frames(s, 40); tapCell(s, 3, 14); assert.equal(n, #sounds)           -- there was nothing to let go of
    end)

    it("a mirror catches the light when it is turned, on the new way only and for a moment", function()
        local s = new_scene(); s.grid.holes = {}; put(s, 2, 9, "SOURCE", { color = "G", dir = "E" }); put(s, 8, 9); s:_edited(); frames(s, 5)
        s:_select(8, 9); assert.is_nil(s.view.flick)
        tapCell(s, 8, 9); frames(s, 1)
        local n, way = 0, nil; for d, e in pairs(s.view.flick.exits) do n, way = n + 1, d; assert.equal(1.25, e.reach) end
        assert.equal(1, n); local first = way
        put(s, 8, way == "N" and 10 or 8, "WALL", {}); tapCell(s, 8, 9); frames(s, 1)                  -- the other way, onto a block
        for d, e in pairs(s.view.flick.exits) do assert.not_equal(first, d); assert.equal(0.48, e.reach) end
        put(s, 3, 3); s:_edited(); assert.is_nil(s.view.flick)                    -- any other change ends it
        s.view.prefs.calm = true; tapCell(s, 8, 9); assert.is_nil(s.view.flick)
        s.view.prefs.calm = false; put(s, 12, 12); s:_select(12, 12); tapCell(s, 12, 12); frames(s, 1)
        assert.is_nil(next(s.view.flick.exits))                                   -- no light, no flick
    end)

    it("a ring next to a selected piece keeps its tap", function()
        local s = new_scene(); put(s, 6, 5, "ORB", { outputs = { "E", "S" } })
        s.grid.holes = { { x = 7, y = 5, entryDir = "E", target = { r = 1, g = 0, b = 0 } } }; s:_edited()
        for _, cs in ipairs({ 36, 49, 60 }) do
            local x, y = at(s, 6, 5); s.cam:zoomAt(x, y, cs, 0.1); frames(s, 40); s:_select(6, 5); frames(s, 2)
            tapCell(s, 7, 5)
            assert.same({ "E", "S" }, s.grid:get(6, 5).config.outputs); assert.is_nil(s.view.selected)
        end
    end)

    it("a mirror lit from both sides catches both colors", function()
        local s = new_scene(); s.grid.holes = {}
        put(s, 2, 9, "SOURCE", { color = "G", dir = "E" }); put(s, 12, 9, "SOURCE", { color = "R", dir = "W" }); put(s, 8, 9)
        s:_edited(); frames(s, 5); s:_select(8, 9); tapCell(s, 8, 9); frames(s, 1)
        local n, r, g = 0, 0, 0
        for _, e in pairs(s.view.flick.exits) do n, r, g = n + 1, r + e.beam.r, g + e.beam.g end
        assert.equal(2, n); assert(r > 0 and g > 0)
    end)

    it("Orbs and Prisms answer a new mix the player makes, whichever way, and nothing a machine does", function()
        local function mixed(s) frames(s, 1); local out = {}; for key in pairs(s.view.mixes or {}) do if key ~= "t" then out[#out + 1] = key end end; table.sort(out); return table.concat(out, " ") end
        local s = new_scene(); s.grid.holes = {}
        put(s, 2, 9, "SOURCE", { color = "R", dir = "E" }); put(s, 6, 13, "SOURCE", { color = "B", dir = "N" }); put(s, 9, 2, "ORB", { outputs = { "N" } })
        assert.equal("", mixed(s))                                                                    -- just opened
        s:_place(6, 9, "ORB", { outputs = { "E" } }); assert.equal("6,9", mixed(s)); assert.equal(s.view.time, s.view.mixes.t)       -- placed
        s:_place(10, 9, "PRISM", { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" }); assert.equal("10,9", mixed(s))
        s:_place(12, 16, "WALL", {}); assert.equal("", mixed(s))                                      -- elsewhere: the same light as before
        s:_place(4, 9, "WALL", {}); assert.equal("10,9 6,9", mixed(s))                                 -- less in it: another color
        s:_delete(4, 9); assert.equal("10,9 6,9", mixed(s))
        s:_move({ x = 6, y = 9 }, { x = 7, y = 9 }); assert.equal("10,9 7,9", mixed(s)); s:_move({ x = 7, y = 9 }, { x = 6, y = 9 }); mixed(s)
        s:_configure(2, 9, { color = "G", dir = "E" }); assert.equal("10,9 6,9", mixed(s))              -- a handle
        s:_select(6, 9); s:_handle("out_N"); assert.equal("", mixed(s))                               -- the same mix, going more ways
        s:_rotate(2, 9); assert.equal("10,9 6,9", mixed(s)); s:_goto("title"); assert.is_nil(s.view.mixes); s:_goto(nil)
        s.view.prefs.calm = true; s:_rotate(2, 9); assert.equal("", mixed(s)); s.view.prefs.calm = false
        s:_rotate(2, 9); s:_reset(); assert.equal("", mixed(s))
        -- A Boost whose glass turns the beam from yellow to red
        put(s, 2, 9, "SOURCE", { color = "R", dir = "E" }); put(s, 4, 5, "SOURCE", { color = "G", dir = "S" }); put(s, 4, 9, "ORB", { outputs = { "E" } })
        put(s, 7, 9, "BOOSTER", { feedFace = "N", passFace = "W", exitFace = "E" }); put(s, 7, 5, "SOURCE", { color = "R", dir = "S" }); put(s, 11, 9, "ORB", { outputs = { "E" } })
        s:_edited(); assert.equal("11,9 4,9", mixed(s))
        local t, b = s.view.mixes.t, s.view.beams["11,9,E"]; assert(b.g > 0.5 * b.r)
        frames(s, 300); assert(b.g < 0.1 * b.r, "the machine did change it"); assert.equal(t, s.view.mixes.t)
    end)

    it("dragging an arrow turns the piece with the finger, to the nearest quarter", function()
        local s = new_scene(); put(s, 5, 5, "SOURCE", { color = "R", dir = "E" })
        tapCell(s, 5, 5)
        local function dir() return s.grid:get(5, 5).config.dir end
        turnBy(s, math.rad(30), true)
        near(math.rad(30), s.view.turn.angle, 0.02); assert.equal("E", dir())
        s:touchreleased(1, arrowAt(s, 1, math.rad(30)))
        assert.is_nil(s.view.turn); near(math.rad(30), s.view.anims["5,5"].angle, 0.02); assert.equal("E", dir())
        turnBy(s, math.rad(70)); assert.equal("S", dir()); near(math.rad(-20), s.view.anims["5,5"].angle, 0.02)
        turnBy(s, math.rad(-90)); assert.equal("E", dir())
        turnBy(s, math.rad(270)); assert.equal("N", dir())
        turnBy(s, math.rad(360)); assert.equal("N", dir())
        assert.equal(5, s.view.selected.x); clean(s)
        -- Called off, it goes back to how it was, from where it is seen to be
        for _, by in ipairs({ 100, 30, 200, 360, -100 }) do
            for _, off in ipairs({ function() s:back() end, function() s:focus(false) end, function() s:touchcancelled(1) end }) do
                turnBy(s, math.rad(by), true); local total = s.view.turn.total; off()
                assert.is_nil(s.view.turn); assert.equal("N", dir()); assert.equal("N", s.view.configs.SOURCE.dir); clean(s)
                near(1, math.cos(s.view.anims["5,5"].angle - total), 1e-6); assert(math.abs(s.view.anims["5,5"].angle) <= math.pi)
                frames(s, 20)
            end
        end
    end)

    it("everything around a piece can be reached wherever it is, and the piece itself too", function()
        for _, zoom in ipairs({ false, true }) do
            for _, c in ipairs({ { 1, 1 }, { 16, 1 }, { 1, 20 }, { 16, 20 }, { 8, 1 }, { 8, 20 }, { 1, 9 }, { 16, 9 }, { 8, 9 } }) do
                for _, t in ipairs({ "PRISM", "ORB", "BOOSTER", "SOURCE" }) do
                    local s = new_scene(); s.grid.holes = {}
                    put(s, c[1], c[2], t, s.view.configs[t])
                    if zoom then local x, y = at(s, c[1], c[2]); s.cam:zoomAt(x, y, 48, 0.01); frames(s, 5) end
                    local where = t .. " at " .. c[1] .. "," .. c[2]
                    tapCell(s, c[1], c[2]); assert.equal(c[1], s.view.selected.x)
                    local g, p = Layout.gripOf(s.view), s.view.layout.play
                    assert.equal(t == "ORB", g.cw == nil)
                    if not zoom then assert.is_true(g.copy) elseif c[1] == 8 and c[2] == 9 then assert.is_false(g.copy) end
                    for i, h in ipairs(g.handles) do
                        assert(h.x - 4 >= p.x and h.x + 4 <= p.x + p.w and h.y - 4 >= p.y and h.y + 4 <= p.y + p.h, where .. ": " .. h.id .. " is off")
                        local kind, data = s:hit(h.x, h.y); assert.equal("handle", kind); assert.equal(h.id, data.id)
                        for j = i + 1, #g.handles do
                            local o = g.handles[j]
                            assert((h.x - o.x) ^ 2 + (h.y - o.y) ^ 2 > 44 ^ 2, where .. ": too close together")
                        end
                    end
                    for way = -1, g.cw and 1 or -2, 2 do
                        local x, y = arrowAt(s, way)
                        assert(Layout.hit(p, x, y), where .. ": arrow outside")
                        for _, off in ipairs({ -0.35, 0, 0.38 }) do
                            local kind, data = s:hit(arrowAt(s, way, off * way)); assert.equal("turn", kind); assert.equal(way, data.way)
                        end
                    end
                    local kind = s:hit(at(s, c[1], c[2])); assert.equal("piece", kind)
                end
            end
        end
    end)

    -- Every piece of every solution, with all the others there, on both phones
    local function openLevel(phone, level)
        local s = new_scene()
        settings.open = "level:" .. level.id
        Screen.w, Screen.h = phone.w, phone.h
        s:load(); s.quiet, s.guard = 0, 0
        return s
    end
    -- How far the nearest other piece or ring is from a point
    local function toNearest(s, p, x, y)
        local best = math.huge
        local function add(gx, gy)
            local px, py = at(s, gx, gy)
            if gx ~= p.x or gy ~= p.y then best = math.min(best, math.sqrt((px - x) ^ 2 + (py - y) ^ 2)) end
        end
        for key in pairs(s.grid.cells) do local gx, gy = key:match("(%d+),(%d+)"); add(tonumber(gx), tonumber(gy)) end
        for _, ring in ipairs(s.grid.holes) do add(ring.x, ring.y) end
        return best
    end

    it("every control in every level is 44 points to touch, or 32 with nothing else in it next to another piece", function()
        local n = 0
        Map.each(openLevel, function(phone, number, s, p, g)
            for _, c in ipairs(Map.controls(g)) do
                local m = Map.measure(s, c)
                local where = ("%s level %d, %s %d,%d %s: %d x %d, clear %.0f"):format(phone.name, number, p.type, p.x, p.y, c.id, m.across, m.out, m.clear)
                n = n + 1
                assert(m.clear >= 32, where)
                assert(m.across >= 44 and m.out >= 44 or not g.copy and toNearest(s, p, c.x, c.y) < 48, where)
                assert(c.w >= 24, where .. ": drawn too small")
            end
        end)
        assert(n > 400, "only " .. n)
    end)

    it("the larger copy is not in the way of the light of its own piece", function()
        for _, c in ipairs({ { 3, 18 }, { 16, 3 }, { 8, 9 }, { 1, 1 }, { 16, 20 }, { 8, 20 } }) do
            for _, t in ipairs({ "PRISM", "ORB", "BOOSTER", "SOURCE" }) do
                local s = new_scene(); s.grid.holes = {}; put(s, c[1], c[2], t, s.view.configs[t]); s:_select(c[1], c[2])
                local g, cam, x, y = Layout.gripOf(s.view), s.cam, at(s, c[1], c[2])
                assert.is_true(g.copy)
                local off = g.y + g.rim <= cam.y or g.y - g.rim >= cam.y + 20 * cam.cs
                assert(off or math.abs(g.x - x) >= g.rim and math.abs(g.y - y) >= g.rim, t .. " at " .. c[1] .. "," .. c[2])
            end
        end
    end)

    it("the grip is worked out again only when something it depends on is different, and costs no memory meanwhile", function()
        local s = new_scene(); s.grid.holes = {}; put(s, 8, 9, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" }); put(s, 3, 3); s:_select(8, 9)
        local g = Layout.gripOf(s.view); assert.is_true(g.copy)
        local function same() local now = Layout.gripOf(s.view); local was = now == g; g = now; return was end
        assert.is_true(same())
        collectgarbage(); collectgarbage("stop"); local before = collectgarbage("count")
        for _ = 1, 200 do Layout.gripOf(s.view) end
        local more = collectgarbage("count") - before; collectgarbage("restart")
        assert(more < 1, more .. " KB")
        s:_handle("bolt"); assert.is_false(same()); assert.equal(math.pi / 2, g.handles[1].a)
        put(s, 12, 12); assert.is_false(same()); s.grid.cells["12,12"] = nil; assert.is_false(same()); assert.is_true(same())
        s.grid.holes = { { x = 5, y = 5, entryDir = "E", target = { r = 1, g = 0, b = 0 } } }; assert.is_false(same())
        s.grid.holes[1].x = 6; assert.is_false(same()); assert.is_true(same())
        s.cam.x = s.cam.x + 1; assert.is_false(same())
        s:onResize(375, 667); assert.is_false(same()); assert.is_true(same())
        s:_select(3, 3); assert.is_nil(Layout.gripOf(s.view))
        put(s, 3, 3, "ORB", { outputs = { "N" } }); assert.equal(4, #Layout.gripOf(s.view).handles)
    end)

    it("the larger copy goes along when the board is moved, and doesn't jump", function()
        for _, t in ipairs({ "PRISM", "ORB", "BOOSTER", "SOURCE" }) do
            local s = new_scene(); s.grid.holes = {}
            for x = 2, 15, 3 do for y = 2, 19, 4 do put(s, x, y) end end
            put(s, 8, 9, t, s.view.configs[t]); s:_edited()
            s.cam.cs, s.cam.x, s.cam.y = 32, -50, 0; s:_select(8, 9)
            local g = Layout.gripOf(s.view); assert.is_true(g.copy)
            for i = 1, 160 do
                local dx, dy = i <= 40 and 1 or i <= 80 and -1 or 0, i > 80 and (i <= 120 and 1 or -1) or 0
                s.cam.x, s.cam.y = s.cam.x + dx, s.cam.y + dy
                local now = Layout.gripOf(s.view)
                assert(math.abs(now.x - g.x) <= 1.01 and math.abs(now.y - g.y) <= 1.01, t .. " jumped at step " .. i)
                g = now
            end
        end
    end)

    it("in every level the middle of the piece and of all others stay theirs, and nothing is drawn on them", function()
        Map.each(openLevel, function(phone, number, s, p, g)
            local where = ("%s level %d, %s %d,%d"):format(phone.name, number, p.type, p.x, p.y)
            local still = g.sides and 5 or 8                    -- of an Orb only the very middle does nothing
            for dx = -still, still, still do for dy = -still, still, still do assert.equal("own", Map.at(s, g.x + dx, g.y + dy)) end end
            local function free(x, y, what)
                if x == p.x and y == p.y then return end
                local px, py = at(s, x, y)
                if g.copy then
                    assert(math.sqrt((px - g.x) ^ 2 + (py - g.y) ^ 2) > g.rim, where .. ": the copy hides " .. x .. "," .. y)
                elseif px > 0 and px < phone.w then
                    assert.equal(what, Map.at(s, px, py))
                    for _, c in ipairs(Map.controls(g)) do
                        assert(math.sqrt((px - c.x) ^ 2 + (py - c.y) ^ 2) > 22, where .. ": " .. c.id .. " covers " .. x .. "," .. y)
                    end
                end
            end
            for key in pairs(s.grid.cells) do local x, y = key:match("(%d+),(%d+)"); free(tonumber(x), tonumber(y), "other") end
            for _, ring in ipairs(s.grid.holes) do free(ring.x, ring.y, "ring") end
            -- The copy stays where it is whatever the piece is changed to
            if g.copy then
                s:_rotate(p.x, p.y); local now = Layout.gripOf(s.view); assert.equal(g.x, now.x); assert.equal(g.y, now.y)
                for _ = 1, 3 do s:_rotate(p.x, p.y) end
            end
        end)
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
        s:touchreleased(1, x, y)
        isAt(s, 5, 5, "MIRROR")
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
        assert.equal(9, s.view.selected.x)          -- what was just moved is selected
        dragTo(s, 9, 12, 4, 4)
        assert.equal(4, s.view.selected.x)          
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
        local near = 0
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do if s.grid:get(9 + d[1], 9 + d[2]) then near = near + 1 end end
        assert.equal(1, near)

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
        near(7, s.view.anims["2,2"].dx, 0.05)
        frames(s, 60)
        assert.is_nil(s.view.anims["2,2"])
    end)

    it("dropping on the dock deletes", function()
        local s = new_scene(); put(s, 5, 5)
        local x, y = at(s, 5, 5)
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 10); frames(s, 40)
        local down = s.view.layout.dock.y + 56           -- the finger; the piece is 44pt above it
        s:touchmoved(1, x, down); frames(s, 1)
        assert.is_true(s.view.drag.overTrash)
        assert.is_nil(s.view.drag.cell)
        s:touchreleased(1, x, down)
        assert.equal(0, count(s))
        clean(s)
    end)

    it("only what the hand drops into the dock leaves a copy to shrink there, until the next change", function()
        local s = new_scene(); put(s, 5, 5, "SOURCE", { color = "B", dir = "N" }); put(s, 9, 9); put(s, 12, 12)
        remove(s, 5, 5)
        local g = s.view.gone
        local ended = rendered.ended; frames(s, 5); assert.equal(ended, rendered.ended)
        s:_goto("title"); s:_goto(nil); assert(rendered.ended > ended); assert.is_nil(s.view.gone); s.view.gone = g; frames(s, 20)
        assert.equal("SOURCE", g.type); assert.equal("B", g.config.color); assert(g.t <= s.view.time)
        near(at(s, 5, 5), g.x); assert(g.y > s.view.layout.dock.y); assert.is_nil(s.grid:get(5, 5))
        s:_rotate(9, 9); assert.is_nil(s.view.gone)
        remove(s, 9, 9); s:_goto("title"); assert.is_nil(s.view.gone); s:_goto(nil)
        frames(s, 20); s:_select(12, 12); s:deleteSelected(); assert.equal(0, count(s)); assert.is_nil(s.view.gone)
        put(s, 5, 5); s:_reset(); assert.is_nil(s.view.gone)
        put(s, 5, 5); local px, py = at(s, 5, 5)                                  -- called off
        s:touchpressed(1, px, py); s:touchmoved(1, px, py - 12); frames(s, 40)
        s:touchmoved(1, px, s.view.layout.dock.y + 60); frames(s, 1); s:back()
        isAt(s, 5, 5, "MIRROR"); assert.is_nil(s.view.gone)
    end)

    it("the bin takes what lay on the board, wherever over the bar it is let go; what is called off stays", function()
        local s = new_scene(); put(s, 5, 5); put(s, 9, 9)
        local x, y = at(s, 5, 5); local dock = s.view.layout.dock
        for _, off in ipairs({ "back", "cancelled", "focus" }) do
            s:touchpressed(1, x, y); s:touchmoved(1, x, y - 12); frames(s, 40); s:touchmoved(1, 60, dock.y + 60); frames(s, 1); assert.is_true(s.view.drag.overTrash)
            -- A second finger on the tray that isn't there now does nothing
            local tx, ty = centre(slot(s, "ORB")); s:touchpressed(2, tx, ty); s:touchreleased(2, tx, ty); assert.is_nil(s.view.armed); assert.is_not_nil(s.view.drag)
            if off == "back" then s:back() elseif off == "cancelled" then s:touchcancelled(1) else s:focus(false) end
            s:touchreleased(1, 60, dock.y + 60); assert.equal(2, count(s)); assert.is_nil(s.view.gone); frames(s, 20); s.view.selected = nil
        end
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 12); frames(s, 40); s:touchmoved(1, 60, dock.y + 60); frames(s, 1); s:touchreleased(1, 60, dock.y + 60)
        assert.equal(1, count(s)); assert.equal("delete", sounds[#sounds]); assert.is_nil(s.view.gone.back)
        tap(s, centre(slot(s, "ORB"))); assert.equal("ORB", s.view.armed)                   -- the tray is there to touch in the same frame
    end)

    it("a quick sloppy tap does not move the piece", function()
        local s = new_scene(); put(s, 5, 5)
        local x, y = at(s, 5, 5)
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 10); frames(s, 5)
        s:touchreleased(1, x, y - 10)
        isAt(s, 5, 5, "MIRROR")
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

    it("losing the screen and a new size cancel safely", function()
        for _, how in ipairs({ { "focus", false }, { "onResize", 430, 932 } }) do
            local s = new_scene(); put(s, 5, 5)
            local x, y = at(s, 5, 5)
            local ex, ey = hold(s, x, y, 9, 9)
            s[how[1]](s, how[2], how[3])
            clean(s)
            s:touchmoved(1, ex, ey); s:touchreleased(1, ex, ey)
            isAt(s, 5, 5, "MIRROR")
            assert.equal(1, count(s))
        end
    end)
end)

describe("Chromatic controls: tray", function()
    it("drag up places a new piece, and the tray stays", function()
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
        tapCell(s, 12, 12); assert.is_nil(s.view.selected)
    end)

    it("dropping it back on the dock just cancels", function()
        local s = new_scene()
        local x, y = centre(slot(s, "PRISM"))
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 20); frames(s, 40)
        assert.is_false(s.view.drag.overTrash)
        s:touchmoved(1, x, 820); s:touchreleased(1, x, 820)
        assert.equal(0, count(s))
        clean(s)
    end)

    it("let go where it can't be, it goes back into the tray: refused by a taken square, put down over the tray", function()
        local function letGo(gx, gy)
            local s = new_scene(); s.grid.holes = {}
            for x = 8, 10 do for y = 8, 10 do put(s, x, y, "WALL", {}) end end
            local x, y = centre(slot(s, "ORB"))
            local ex, ey = hold(s, x, y, gx or 9, gy or 9)
            if not gx then ex, ey = x, s.view.layout.dock.y + 20; s:touchmoved(1, ex, ey); frames(s, 1) end
            local was = { x = s.view.drag.x, y = s.view.drag.y }
            s:touchreleased(1, ex, ey); assert.equal(9, count(s)); assert.is_nil(s.view.drag)
            return s.view.gone, sounds[#sounds], was
        end
        local gone, sound, was = letGo(9, 9)
        assert.is_true(gone.back); assert.equal("ORB", gone.type); assert.equal("reject", sound)
        assert.equal(was.x, gone.x); assert.equal(was.y, gone.y)                  -- from where the hand held it
        gone, sound = letGo(); assert.is_true(gone.back); assert.equal("drop", sound)
        -- One that finds its square doesn't
        local s = new_scene(); local x, y = centre(slot(s, "ORB")); s:touchreleased(1, hold(s, x, y, 6, 6)); assert.is_nil(s.view.gone)
    end)

    it("a tap on the tray and one on the board place a piece, which is selected then", function()
        local s = new_scene()
        local x, y = centre(slot(s, "WALL"))
        tap(s, x, y)
        assert.equal("WALL", s.view.armed)
        tapCell(s, 4, 4); isAt(s, 4, 4, "WALL"); assert.is_nil(s.view.armed); assert.equal(4, s.view.selected.x)
        tapCell(s, 5, 9); assert.equal(1, count(s)); assert.is_nil(s.view.selected)       -- only one
        tapCell(s, 4, 4); tap(s, x, y); assert.is_nil(s.view.selected); assert.equal("WALL", s.view.armed)
        tap(s, x, y); assert.is_nil(s.view.armed)
        tapCell(s, 10, 10)
        assert.equal(1, count(s))
    end)

    it("a mirror just put down flips with one tap", function()
        local s = new_scene()
        local x, y = centre(slot(s, "MIRROR"))
        s:touchreleased(1, hold(s, x, y, 6, 6)); isAt(s, 6, 6, "MIRROR"); assert.equal(6, s.view.selected.x)
        tapCell(s, 6, 6); assert.equal("NE", s.grid:get(6, 6).config.orient)
        for _, r in ipairs(s.view.layout.tray) do assert.equal("tray", (s:hit(centre(r)))) end       -- the tray is always there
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

describe("Chromatic controls: handles", function()
    it("the colors of a source, by tapping one or going over them", function()
        local s = new_scene(); put(s, 5, 5, "SOURCE", { color = "R", dir = "E" })
        tapCell(s, 5, 5)
        tapHandle(s, "color_G"); tapCell(s, 5, 5)
        assert.same({ color = "G", dir = "S" }, s.grid:get(5, 5).config)
        assert.same({ color = "G", dir = "S" }, s.view.configs.SOURCE)
        local x, y = handle(s, "color_R"); local bx, by = handle(s, "color_B")
        pull(s, "color_R", bx - x, by - y, true); assert.equal("B", s.grid:get(5, 5).config.color)
        s:back(); assert.equal("G", s.grid:get(5, 5).config.color); assert.is_nil(s.view.screen)     -- called off
        pull(s, "color_R", bx - x, by - y); assert.equal("B", s.grid:get(5, 5).config.color); clean(s)
    end)

    it("each side of an orb switches between arrow and input", function()
        local s = new_scene(); put(s, 5, 5, "ORB", { outputs = { "N", "E" } })
        tapCell(s, 5, 5)
        local function out() return table.concat(s.grid:get(5, 5).config.outputs) end
        tapHandle(s, "out_S"); assert.equal("NES", out())
        tapHandle(s, "out_W"); assert.equal("NESW", out())      -- all four: nothing can go in
        for _, side in ipairs({ "N", "E", "S" }) do tapHandle(s, "out_" .. side) end
        assert.equal("W", out()); tapHandle(s, "out_W"); assert.equal("", out())         -- and none: nothing comes out
        assert.same({}, s.view.configs.ORB.outputs)             -- the next one starts as this one was left
        tapHandle(s, "out_W"); assert.equal("W", out())
        math.randomseed(7)
        local seen = {}
        for _ = 1, 400 do
            local face = ({ "N", "E", "S", "W" })[math.random(4)]
            local was = out()
            tapHandle(s, "out_" .. face)
            local now = out()
            for f in ("NESW"):gmatch(".") do
                assert(((now:find(f) ~= nil) ~= (was:find(f) ~= nil)) == (f == face), "only the side that was tapped changes: " .. was .. " " .. face .. " " .. now)
            end
            seen[now] = true
        end
        local n = 0
        for _ in pairs(seen) do n = n + 1 end
        assert.equal(16, n, "every arrangement can be reached")
    end)

    -- An Orb in the middle of the board, selected, in squares of cs points; under 34 it has a larger copy
    local function orbScene(cs, outputs)
        local s = new_scene(); s.grid.holes = {}; put(s, 8, 9, "ORB", { outputs = outputs or { "N" } }); s:_edited()
        s.cam:fit(); s.cam:zoomAt(195, 380, cs, 0.01); frames(s, 5); s:_select(8, 9); frames(s, 1)
        assert.equal(cs < 34, Layout.gripOf(s.view).copy)
        return s, function() return table.concat(s.grid:get(8, 9).config.outputs) end
    end
    local FACES = { "N", "E", "S", "W" }
    local function meant(dx, dy) return math.abs(dx) > math.abs(dy) and (dx > 0 and "E" or "W") or (dy > 0 and "S" or "N") end
    local function changed(was, now)
        local all = ""
        for _, f in ipairs(FACES) do if (was:find(f) ~= nil) ~= (now:find(f) ~= nil) then all = all .. f end end
        return all
    end

    it("a tap anywhere on a selected Orb changes the side it is nearest to, and in the very middle none", function()
        for _, cs in ipairs({ 24, 48, 62 }) do
            local s, out = orbScene(cs)
            local cx, cy = at(s, 8, 9); local half, n = math.floor(cs / 2) - 1, { 0, 0 }
            for dy = -half, half, 3 do for dx = -half, half, 3 do if math.abs(dx) ~= math.abs(dy) or dx == 0 then
                local far = math.sqrt(dx * dx + dy * dy)
                local was = out(); tap(s, cx + dx, cy + dy)
                assert.equal(far >= 8 and meant(dx, dy) or "", changed(was, out())); n[far >= 8 and 1 or 2] = n[far >= 8 and 1 or 2] + 1
                assert.equal(8, s.view.selected.x); clean(s)
            end end end
            assert(n[1] > 10 and n[2] > 0)
        end
        -- And on the copy, up to its rim and beyond
        local s, out = orbScene(24); local g = Layout.gripOf(s.view)
        for _, r in ipairs({ 10, 25, 40, 55 }) do for a = 5, 355, 10 do
            local dx, dy = math.cos(math.rad(a)) * r, math.sin(math.rad(a)) * r
            local was = out(); tap(s, g.x + dx, g.y + dy); if a % 90 ~= 45 then assert.equal(meant(dx, dy), changed(was, out())) end
        end end
        local was = out(); tap(s, g.x, g.y); assert.equal(was, out()); assert.is_not_nil(s.view.selected)
    end)

    it("the space around an Orb belongs to its sides as well, up to where the next piece begins", function()
        local s, out = orbScene(48)
        local cx, cy = at(s, 8, 9)
        for _, r in ipairs({ 30, 45, 60, 75 }) do for a = 5, 355, 10 do if a % 90 ~= 45 then
            local dx, dy = math.cos(math.rad(a)) * r, math.sin(math.rad(a)) * r
            local was = out(); tap(s, cx + dx, cy + dy); assert.equal(meant(dx, dy), changed(was, out()))
        end end end
        s, out = orbScene(56); cx, cy = at(s, 8, 9); put(s, 9, 9); s:_edited(); frames(s, 1); assert.is_false(Layout.gripOf(s.view).copy)
        local was = out(); tapCell(s, 9, 9); assert.equal(was, out()); assert.equal(9, s.view.selected.x)
        s:_select(8, 9); tap(s, cx + 32, cy); assert.equal("E", changed(was, out()))
        was = out(); tap(s, cx, cy + 90); assert.equal(was, out()); assert.is_nil(s.view.selected)                 -- far away: let go of it
    end)

    it("the mark of the side that is meant answers while the finger is down", function()
        for _, cs in ipairs({ 24, 48 }) do
            local s, out = orbScene(cs); local cx, cy = at(s, 8, 9)
            s:touchpressed(1, cx + 10, cy); assert.equal("out_E", s.view.pressed); assert.equal("N", out())        -- nothing yet
            s:touchreleased(1, cx + 10, cy); assert.equal("NE", out()); clean(s)
            s:touchpressed(1, cx, cy); assert.equal("cell", s.view.pressed); s:touchreleased(1, cx, cy); assert.equal("NE", out()); clean(s)
            s:touchpressed(1, handle(s, "out_W")); assert.equal("out_W", s.view.pressed); s:touchcancelled(1); assert.equal("NE", out()); clean(s)
        end
        -- One that isn't selected is only selected by a tap, wherever that is
        local s, out = orbScene(48); s.view.selected = nil; local cx, cy = at(s, 8, 9)
        tap(s, cx + 18, cy); assert.equal("N", out()); assert.equal(8, s.view.selected.x)
    end)

    it("next to an Orb a finger can slide to another side, or off it all, before it lifts", function()
        for _, cs in ipairs({ 24, 48 }) do
            local s, out = orbScene(cs); local g = Layout.gripOf(s.view)
            local function slide(from, x, y, keep)
                local x0, y0 = handle(s, from)
                s:touchpressed(1, x0, y0)
                for i = 1, 10 do s:touchmoved(1, x0 + (x - x0) * i / 10, y0 + (y - y0) * i / 10); frames(s, 1) end
                if not keep then s:touchreleased(1, x, y); clean(s); assert.is_nil(s.view.adjust) end
            end
            local sx, sy = handle(s, "out_S")
            slide("out_E", sx, sy, true); assert.equal("out_S", s.view.adjust.id); assert.equal("N", out())
            s:touchreleased(1, sx, sy); assert.equal("NS", out()); clean(s)
            slide("out_E", g.x + 130, g.y, true); assert.is_nil(s.view.adjust.id); s:touchreleased(1, g.x + 130, g.y); assert.equal("NS", out()); clean(s)
            slide("out_E", g.x + 45, g.y); assert.equal("NES", out())                    -- further out is still the same side,
            slide("out_E", g.x + 130, g.y, true); s:touchmoved(1, handle(s, "out_E")); s:touchreleased(1, handle(s, "out_E")); assert.equal("NS", out())        -- and so is back again
            slide("out_E", sx, sy, true); s:back(); assert.equal("NS", out()); clean(s); assert.is_nil(s.view.screen)
            slide("out_E", sx, sy, true); s:touchcancelled(1); assert.equal("NS", out()); clean(s)
            isAt(s, 8, 9, "ORB")
        end
    end)

    it("a drag that begins on an Orb moves it, from any side, and changes nothing about it", function()
        for _, off in ipairs({ { 0, 0 }, { 18, 0 }, { -18, 0 }, { 0, 18 }, { 0, -18 } }) do
            local s, out = orbScene(48, { "N", "W" }); local cx, cy = at(s, 8, 9)
            s:touchpressed(1, cx + off[1], cy + off[2])
            for i = 1, 12 do s:touchmoved(1, cx + off[1] + i * 4, cy + off[2] + i * 8); frames(s, 1) end
            assert.is_not_nil(s.view.drag); assert.is_nil(s.view.pressed); assert.is_nil(s.view.adjust); frames(s, 30)
            local x, y = at(s, 9, 11); s:touchmoved(1, x + off[1], y + 44); s:touchmoved(1, x, y + 44); frames(s, 10); s:touchreleased(1, x, y + 44)
            assert.is_nil(s.grid:get(8, 9)); assert.same({ "N", "W" }, isAt(s, 9, 11, "ORB").config.outputs); clean(s)
        end
        -- One that slipped during a tap is a tap on that side
        local s, out = orbScene(48); local cx, cy = at(s, 8, 9)
        s:touchpressed(1, cx + 15, cy); s:touchmoved(1, cx + 24, cy + 3); assert.is_not_nil(s.view.drag); s:touchreleased(1, cx + 24, cy + 3)
        assert.equal("NE", out()); isAt(s, 8, 9, "ORB"); clean(s)
    end)

    it("an Orb never turns, and only the side under the finger ever changes, whatever fingers do", function()
        for _, cs in ipairs({ 24, 48 }) do
            local s, out = orbScene(cs); put(s, 8, 8); put(s, 10, 9); s:_edited()
            for way = -1, 1, 2 do s:_rotate(8, 9, way) end; assert.equal("N", out()); assert.is_nil(s.view.anims["8,9"])
            local seed = 4711
            local function rnd(n) seed = (seed * 16807) % 2147483647; return seed % n end
            local flips, camX, camY, camCs = 0, s.cam.x, s.cam.y, s.cam.cs
            for i = 1, 1500 do
                s.cam:stop(); s.cam.x, s.cam.y, s.cam.cs = camX, camY, camCs
                if not s.grid:get(8, 9) then s.grid:clear(); put(s, 8, 9, "ORB", { outputs = { "N" } }); put(s, 8, 8); put(s, 10, 9); s:_edited() end
                s:_select(8, 9); frames(s, 1)
                local cell, was, grip = s.grid:get(8, 9), out(), Layout.gripOf(s.view)
                local on = grip.copy and rnd(2) == 0 and grip or nil
                local cx, cy = at(s, 8, 9); if on then cx, cy = on.x, on.y end
                local x, y = cx + rnd(161) - 80, cy + rnd(161) - 80
                s:touchpressed(1, x, y)
                for _ = 1, rnd(4) do x, y = x + rnd(41) - 20, y + rnd(41) - 20; s:touchmoved(1, x, y); frames(s, rnd(3)) end
                -- What answers now is all that may change
                local lit = s.view.adjust and (s.view.adjust.id or "") or s.view.pressed or ""
                local dragged = s.view.drag ~= nil
                if rnd(8) == 0 then s:touchcancelled(1); lit, dragged = "", false else s:touchreleased(1, x, y) end
                local now = changed(was, table.concat(cell.config.outputs))
                assert(now == "" or #now == 1 and (dragged or lit == "out_" .. now), ("%d: %s changed, %s was lit"):format(i, now, lit))
                if not dragged then assert.equal(lit:match("^out_(.)$") or "", now) end
                assert(not s.view.anims["8,9"] or s.view.anims["8,9"].angle == 0, "turned")
                if now ~= "" then flips = flips + 1 end
                clean(s)
                if s.view.screen then s:_goto(nil) end                 -- it went back from the edge; the title leads to a puzzle
            end
            assert(flips > 200, "only " .. flips)
        end
    end)

    it("a tap anywhere on a Boost sends its bolt across and never turns it; only the arrows do", function()
        for _, cs in ipairs({ 24, 48 }) do
            local s = new_scene(); s.grid.holes = {}; put(s, 8, 9, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" }); s:_edited()
            s.cam:fit(); s.cam:zoomAt(195, 380, cs, 0.01); frames(s, 5); s:_select(8, 9); frames(s, 1)
            local g, cx, cy = Layout.gripOf(s.view), at(s, 8, 9); local n = 0
            for _, on in ipairs(g.copy and { { cx, cy, cs }, { g.x, g.y, 48 } } or { { cx, cy, cs } }) do
                for dx = -0.4, 0.41, 0.2 do for dy = -0.4, 0.41, 0.2 do
                    local was = s.grid:get(8, 9).config.feedFace
                    tap(s, on[1] + dx * on[3], on[2] + dy * on[3]); frames(s, 25)
                    local c, now = s.grid:get(8, 9).config, Layout.gripOf(s.view)
                    assert(now and now.x == g.x and now.y == g.y, ("%d: after %.1f %.1f of %d the copy went from %.0f %.0f to %s %s, selected %s"):format(cs, dx, dy, on[3], g.x, g.y, tostring(now and now.x), tostring(now and now.y), tostring(s.view.selected and s.view.selected.x)))
                    assert.equal("W", c.passFace); assert.equal("E", c.exitFace); assert.equal(was == "N" and "S" or "N", c.feedFace); n = n + 1
                    assert.equal(8, s.view.selected.x)
                end end
            end
            assert(n >= 25); s:_rotate(8, 9, 1); assert.equal("N", s.grid:get(8, 9).config.passFace); clean(s)
        end
    end)

    it("the bolt can be dragged across", function()
        local s = new_scene(); s.grid.holes = {}; put(s, 8, 9, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" })
        tapCell(s, 8, 9)
        local function face() return s.grid:get(8, 9).config.feedFace end
        pull(s, "bolt", 0, 30); assert.equal("N", face())             -- not far enough
        pull(s, "bolt", 0, 80, true); assert.equal("S", face()); s:back(); assert.equal("N", face())
        pull(s, "bolt", 0, 120); assert.equal("S", face()); clean(s)
        pull(s, "bolt", 0, -120); assert.equal("N", face())
    end)

    it("flipping a booster moves its power to the other side, in all 8 arrangements", function()
        local s = new_scene(); put(s, 5, 5, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" })
        tapCell(s, 5, 5)
        local OPP, seen, n = { N = "S", S = "N", E = "W", W = "E" }, {}, 0
        for _ = 1, 4 do
            for _ = 1, 2 do
                local was = s.grid:get(5, 5).config
                tapHandle(s, "bolt")
                local c = s.grid:get(5, 5).config
                assert.equal(was.passFace, c.passFace); assert.equal(was.exitFace, c.exitFace)
                assert.equal(OPP[was.feedFace], c.feedFace)
                local key = c.passFace .. c.exitFace .. c.feedFace
                if not seen[key] then seen[key], n = true, n + 1 end
            end
            s:_rotate(5, 5, 1)
        end
        assert.equal(8, n)
        -- The next one placed starts out the same way round
        tapHandle(s, "bolt")
        assert.same(s.grid:get(5, 5).config, s.view.configs.BOOSTER)
    end)

    it("a block is glass, and in the sandbox a tap makes it steel", function()
        local s = new_scene(); put(s, 5, 5, "WALL", {})
        tapCell(s, 5, 5); assert.is_nil(s.grid:get(5, 5).config.look)
        tapCell(s, 5, 5); assert.equal("steel", s.grid:get(5, 5).config.look)
        assert.equal("steel", s.view.configs.WALL.look)
        tapCell(s, 5, 5); assert.is_nil(s.grid:get(5, 5).config.look)
    end)

    it("every piece rotates clockwise", function()
        local p = CF._rotated({ inputFace = "W", outputR = "N", outputG = "E", outputB = "S" })
        assert.same({ inputFace = "N", outputR = "E", outputG = "S", outputB = "W" }, p)
        local b = CF._rotated({ feedFace = "N", passFace = "W", exitFace = "E" })
        assert.same({ feedFace = "E", passFace = "N", exitFace = "S" }, b)
        assert.equal("NW", CF._rotated({ orient = "SW" }).orient)
    end)

    it("sliding off a button cancels it", function()
        local s = new_scene()
        local x, y = centre(s.view.layout.home)
        s:touchpressed(1, x, y)
        assert.equal("home", s.view.pressed)
        s:touchmoved(1, x, y + 80)
        assert.is_nil(s.view.pressed)
        s:touchreleased(1, x, y + 80)
        assert.is_nil(s.view.screen)
    end)
end)

describe("Chromatic controls: forgiveness", function()
    -- Holds a piece from (5,5) with the finger placed so that the piece is drawn at (gx, gy), in cells
    local function over(s, gx, gy)
        local x, y = at(s, 1, 1)
        x, y = x + (gx - 1) * s.cam.cs, y + (gy - 1) * s.cam.cs + 44
        s:touchmoved(1, x, y)
        return x, y
    end
    local function pickUp(s)
        s = s or new_scene(); s.grid.holes = {}; put(s, 5, 5)
        local x, y = at(s, 5, 5)
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 12); frames(s, 40)
        return s, x, y
    end

    it("a square held for a while counts, even if the finger rolls off as it lifts", function()
        local s = pickUp(); over(s, 9, 12); frames(s, 18)
        local x, y = over(s, 9.7, 12); frames(s, 2); s:touchreleased(1, x, y)
        isAt(s, 9, 12, "MIRROR")
        -- But a new square that was meant wins: hit squarely, or held
        s = pickUp(); over(s, 9, 12); frames(s, 18)
        x, y = over(s, 10, 12); s:touchreleased(1, x, y); isAt(s, 10, 12, "MIRROR")
        s = pickUp(); over(s, 9, 12); frames(s, 18)
        x, y = over(s, 9.7, 12); frames(s, 6); s:touchreleased(1, x, y); isAt(s, 10, 12, "MIRROR")
        -- And one it only flew over never does
        s = pickUp(); over(s, 9, 12); frames(s, 2)
        x, y = over(s, 9.7, 12); s:touchreleased(1, x, y); isAt(s, 10, 12, "MIRROR")
    end)

    it("bringing a piece back to where it was picked up puts it back", function()
        local s, x, y = pickUp()
        s:touchmoved(1, x + 100, y - 60); frames(s, 10)
        s:touchmoved(1, x + 5, y + 3); frames(s, 8)
        assert.same({ x = 5, y = 5 }, s.view.drag.cell)
        s:touchreleased(1, x + 5, y + 3)
        isAt(s, 5, 5, "MIRROR"); assert.equal(1, count(s))
        -- A quick round trip is no tap either
        s = new_scene(); put(s, 5, 5)
        s:touchpressed(1, x, y); s:touchmoved(1, x + 80, y); s:touchmoved(1, x, y - 2); s:touchreleased(1, x, y - 2)
        assert.is_nil(s.view.selected)
    end)

    it("a finger that lets go in the tray takes the piece off, however quickly", function()
        for _, down in ipairs({ 25, 48, 58, 90 }) do for _, n in ipairs({ 0, 1, 3, 14 }) do
            local s = pickUp(); local x, y = at(s, 5, 5), s.view.layout.dock.y + down
            s:touchmoved(1, x, y); frames(s, n); s:touchreleased(1, x, y)
            assert.equal(0, count(s), down .. " " .. n)
        end end
        -- Above the tray it is nothing yet
        local s = pickUp(); local x, y = at(s, 5, 5), s.view.layout.dock.y - 4
        s:touchmoved(1, x, y); frames(s, 1); s:touchreleased(1, x, y); assert.equal(1, count(s))
    end)

    it("the squares at the lower edge can be reached with the finger in the tray, and a slip there takes nothing off", function()
        local slips, reached = 0, 0
        for _, cs in ipairs({ 30, 40, 48, 60 }) do for _, n in ipairs({ 0, 2, 20 }) do
            local function low()                                     -- zoomed in, and down to the last row
                local s = new_scene(); s.grid.holes = {}
                s.cam:zoomAt(195, 380, cs, 0.01); frames(s, 5); s.cam:nudge(0, -9999); frames(s, 30)
                local gx, gy = s.cam:toCell(195, 380); put(s, gx, gy)
                local x, y = at(s, gx, gy); s:touchpressed(1, x, y); s:touchmoved(1, x, y - 12); frames(s, 40)
                x, y = at(s, gx, 20); y = y + 44; reached = reached + (y >= s.view.layout.dock.y and 1 or 0); return s, gx, x, y
            end
            local s, gx, x, y = low()
            s:touchmoved(1, x, y); frames(s, n); assert.is_false(s.view.drag.overTrash); s:touchreleased(1, x, y); isAt(s, gx, 20, "MIRROR")
            -- It was meant, and the finger rolls on a little as it lifts
            s, gx, x, y = low()
            local down = s.view.layout.dock.y + 44 + 6 - y; if down < 0.8 * cs then
                s:touchmoved(1, x, y); frames(s, 12); s:touchmoved(1, x, y + down); frames(s, 1); s:touchreleased(1, x, y + down); isAt(s, gx, 20, "MIRROR")
                slips = slips + 1
            end
        end end
        assert(slips >= 6 and reached >= 12, slips .. " " .. reached)
    end)

    it("just missing a turning arrow keeps it there, and trying again turns the piece", function()
        local s = new_scene(); s.grid.holes = {}; put(s, 8, 9, "SOURCE", { color = "R", dir = "E" })
        s.cam:zoomAt(195, 380, 48, 0.01); frames(s, 5)
        tapCell(s, 8, 9)
        local px, py = at(s, 8, 9)
        local x, y = arrowAt(s, 1)
        local r = math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
        local mx, my = px + (x - px) * (r + 33) / r, py + (y - py) * (r + 33) / r
        local function dir() return s.grid:get(8, 9).config.dir end
        tap(s, mx, my); assert.equal(8, s.view.selected.x); assert.equal("E", dir())
        frames(s, 8); tap(s, mx, my); assert.equal("S", dir())
        frames(s, 40); tap(s, 40, 640); assert.is_nil(s.view.selected)
    end)

    it("the arrows keep out of the way of other pieces, which can be picked up all the same", function()
        local s = new_scene(); s.grid.holes = {}
        put(s, 8, 9, "PRISM", { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" })
        s.cam:zoomAt(195, 380, 40, 0.01); frames(s, 5); tapCell(s, 8, 9)
        for _, c in ipairs({ { 7, 8 }, { 9, 8 } }) do put(s, c[1], c[2]) end
        for way = -1, 1, 2 do local _, y = arrowAt(s, way); local _, py = at(s, 8, 9); assert(y > py, "should be below") end
        for x = 5, 11 do for y = 6, 12 do if not s.grid:get(x, y) then put(s, x, y) end end end
        for x = 5, 11 do for y = 6, 12 do
            local px, py = at(s, x, y)
            if (x ~= 8 or y ~= 9) and Layout.hit(s.view.layout.play, px, py) then assert.equal("piece", (s:hit(px, py))) end
        end end
    end)

    it("a flick of an arrow turns the piece, the same way slowly does not, and a wobble is a tap", function()
        local function by(degrees, n)
            local s = new_scene(); s.grid.holes = {}; put(s, 8, 9, "SOURCE", { color = "R", dir = "E" }); tapCell(s, 8, 9)
            s:touchpressed(1, arrowAt(s, 1))
            local x, y
            for i = 1, n do x, y = arrowAt(s, 1, math.rad(degrees) * i / n); s:touchmoved(1, x, y); frames(s, 1) end
            s:touchreleased(1, x, y)
            return s.grid:get(8, 9).config.dir
        end
        assert.equal("S", by(42, 6)); assert.equal("E", by(42, 40))
        assert.equal("N", by(-42, 6))
        assert.equal("S", by(10, 3))
    end)

    it("four quick taps on an arrow are four turns, without winding up", function()
        local s = new_scene(); s.grid.holes = {}; put(s, 8, 9, "SOURCE", { color = "R", dir = "E" }); tapCell(s, 8, 9)
        for _, want in ipairs({ "S", "W", "N", "E" }) do
            tapArrow(s, 1); assert.equal(want, s.grid:get(8, 9).config.dir)
            assert(math.abs(s.view.anims["8,9"].angle) <= math.rad(136)); frames(s, 4)
        end
    end)

    it("a tap on a ring with a piece in mind refuses there, and moves nothing", function()
        local s = new_scene()
        tap(s, centre(slot(s, "ORB"))); tapCell(s, 16, 1)
        assert.equal(16, s.view.refused.x); assert.equal(s.view.time, s.view.refused.t); assert.equal("reject", sounds[#sounds])
        assert.is_nil(next(s.view.anims)); assert.equal("ORB", s.view.armed); assert.equal(0, count(s))
    end)

    it("a piece is in its place 0.10 s after a turn or a drop, and four quick turns don't jump", function()
        local s = new_scene(); s.grid.holes = {}; put(s, 8, 9, "SOURCE", { color = "R", dir = "E" }); s:_select(8, 9)
        s:_rotate(8, 9); frames(s, 6); assert(math.abs(s.view.anims["8,9"].angle) < math.rad(6))
        frames(s, 10); assert.is_nil(s.view.anims["8,9"])
        -- What is seen: its position and how far it is off that. A tap must not change the sum
        local dirs, quarters = { E = 0, S = 1, W = 2, N = 3 }, nil
        local function seen()
            local a = s.view.anims["8,9"]
            return (dirs[s.grid:get(8, 9).config.dir] * math.pi / 2 + (a and a.angle or 0)) % (2 * math.pi)
        end
        for _ = 1, 4 do quarters = seen(); s:_rotate(8, 9); near(0, (seen() - quarters + 1) % (2 * math.pi) - 1, 1e-6); frames(s, 5) end
    end)

    it("a zoom on its way stops when a piece is picked up", function()
        local s = new_scene(); put(s, 5, 5)
        s:_zoom(195, 388, 48); frames(s, 4)
        local x, y = at(s, 5, 5)
        s:touchpressed(1, x, y); s:touchmoved(1, x + 10, y)
        local cs = s.cam.cs; frames(s, 10); assert.equal(cs, s.cam.cs)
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
        s:mousereleased(x, y + 10, 1, false)
        isAt(s, 5, 10, "MIRROR")
        assert.equal(5, s.view.selected.x)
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

end)
describe("Chromatic: pausing", function()
    local function playing()
        local s = new_scene()
        put(s, 5, 5, "SOURCE", { color = "R", dir = "E" })
        frames(s, 2)
        return s
    end

    -- How full the glass of a booster at 7,5 is, with red light on its side
    local function filling()
        local s = playing()
        s.grid:remove(5, 5)
        put(s, 7, 5, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" })
        put(s, 7, 2, "SOURCE", { color = "R", dir = "S" })
        s.solverDirty = true
        return s, function() return s.grid:get(7, 5).glass.r end
    end

    it("on the title the machine waits and the board can't be touched, and it is all there afterwards", function()
        local s, full = filling()
        frames(s, 6)
        s.view.selected = { x = 7, y = 5 }; s.cam:zoomAt(195, 388, 60, 0.01); frames(s, 6)
        local zoom = s.cam:targetCs()
        tap(s, centre(s.view.layout.home)); assert.equal("title", s.view.screen)
        local was = full()
        assert(was > 0 and was < 1)
        frames(s, 120)
        assert.equal(was, full())
        s:wheelmoved(0, 5)
        go(s, s.view.layout.other)
        assert.is_nil(s.view.screen); assert.equal(7, s.view.selected.x); assert.equal(zoom, s.cam:targetCs())
        assert(full() > was)
    end)

    it("a machine runs the same at any frame rate, and a long gap skips nothing ahead", function()
        local results = {}
        for i, hz in ipairs({ 30, 60, 120 }) do
            local s, full = filling()
            for _ = 1, hz / 10 do s:update(1 / hz) end
            results[i] = full()
        end
        near(results[1], results[2], 1e-9); near(results[1], results[3], 1e-9)
        local s, full = filling()
        s:update(60)
        assert(full() < 1, "a minute away should not count")
    end)

    it("escape in the middle of a drag puts the piece back, and only that", function()
        local s = playing()
        local x, y = at(s, 5, 5)
        hold(s, x, y, 9, 9)
        s:back()
        clean(s); assert.is_nil(s.view.screen)
        isAt(s, 5, 5, "SOURCE")
    end)

    it("saves when another app takes over, and carries on when it comes back", function()
        local s, full = filling()
        local saves = 0
        Save.flush = function() saves = saves + 1 end
        frames(s, 6)
        s:focus(false)
        assert.equal(1, saves)
        s:focus(true)
        assert.equal(1, saves)
        assert.is_nil(s.view.screen)
        local again = setmetatable({}, { __index = CF })
        again:load()
        near(full(), again.grid:get(7, 5).glass.r, 1e-4)
    end)

    it("the board is saved on every edit and is back the next time", function()
        local s = new_scene()
        tap(s, centre(slot(s, "ORB"))); tapCell(s, 3, 3)
        local again = setmetatable({}, { __index = CF })
        for _, step in ipairs({ { "S", "NES" }, { "W", "NESW" }, { "N", "ESW" }, { "E", "SW" }, { "S", "W" }, { "W", "" } }) do
            tapHandle(s, "out_" .. step[1]); again:load()
            assert.equal(step[2], table.concat(again.grid:get(3, 3).config.outputs))
        end
        dragTo(s, 3, 3, 9, 9); remove(s, 9, 9)
        again:load()
        assert.equal(0, count(again))
    end)

    it("remembers the settings, including ones turned off", function()
        local s = playing()
        assert.is_true(s.view.prefs.sound); assert.is_false(s.view.prefs.calm)
        go(s, s.view.layout.home); go(s, s.view.layout.gear)
        assert.equal("settings", s.view.screen)
        for _, id in ipairs({ "toggle_sound", "toggle_shapes", "toggle_calm" }) do pick(s, "toggles", id) end
        local n = #sounds
        go(s, s.view.layout.back)
        assert.equal("title", s.view.screen); assert.equal(n, #sounds)
        s:load()
        assert.is_false(s.view.prefs.sound)
        assert.is_true(s.view.prefs.shapes); assert.is_true(s.view.prefs.calm)
        s:_togglePref("sound")
        assert.equal(1, settings.sound)
    end)

    it("clearing the board asks first, on a glass of its own that waits for an answer", function()
        local s = playing(); frames(s, 1)
        local L = s.view.layout
        local cancel, yes = L.ask[1], L.ask[2]
        go(s, L.reset); assert.equal("clear", s.view.modal.kind)
        tap(s, L.ask.panel.x + 8, L.ask.panel.y + 8); assert.is_not_nil(s.view.modal)     -- the glass itself is no answer
        tap(s, centre(cancel)); assert.is_nil(s.view.modal); assert.equal("back", sounds[#sounds])
        go(s, L.reset); tapCell(s, 9, 2); assert.is_nil(s.view.modal); assert.is_nil(s.view.selected)      -- anywhere else is a no, and only that
        go(s, L.reset); tap(s, centre(L.tray[2])); assert.is_nil(s.view.modal); assert.is_nil(s.view.armed)
        go(s, L.reset); s:back(); assert.is_nil(s.view.modal); assert.is_nil(s.view.screen)
        go(s, L.reset); s:deleteSelected(); s:wheelmoved(0, 5)
        local time = s.view.time; frames(s, 60 * 20)
        assert.is_not_nil(s.view.modal); assert(s.view.time > time + 19, "the board stood still")       -- it doesn't go away by itself
        assert.equal(1, count(s))
        tap(s, centre(yes))
        assert.equal(0, count(s)); assert.is_nil(s.view.modal); frames(s, 1)
        assert.is_nil(next(s.view.beams))
        go(s, L.reset); assert.is_nil(s.view.modal)             -- nothing left to clear
        local again = setmetatable({}, { __index = CF })
        again:load()
        assert.equal(0, count(again))
    end)

    it("the tap that asks can't answer, and neither can a finger that was there before", function()
        local s = playing(); frames(s, 1)
        local L = s.view.layout
        local x, y = centre(L.ask[2])
        s:touchpressed(2, x, y)                                  -- a finger resting on the board, where Clear will be
        s:_button("reset"); s:touchreleased(2, x, y)
        assert.is_not_nil(s.view.modal); assert.equal(1, count(s))
        -- One that goes down on Cancel and lifts somewhere else did nothing
        s:touchpressed(1, centre(L.ask[1])); s:touchmoved(1, 195, 100); s:touchreleased(1, 195, 100); assert.is_not_nil(s.view.modal)
        tap(s, x, y); assert.equal(0, count(s))
    end)

    it("a phone turned sideways freezes the machine and takes no input", function()
        local s, full = filling()
        frames(s, 6)
        s:onResize(844, 370)
        local was = full()
        frames(s, 30); tapCell(s, 7, 5)
        local cs = s.cam.cs
        s:wheelmoved(0, 5); frames(s, 10)
        assert.equal(cs, s.cam.cs)
        assert.equal(was, full())
        assert.is_nil(s.view.selected)
        s:onResize(390, 844); frames(s, 4)
        assert(full() > was)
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

    it("with reduced motion a double tap doesn't travel, it is there", function()
        local s = new_scene(); s.view.prefs.calm = true
        tap(s, 195, 388); frames(s, 5); tap(s, 195, 388); frames(s, 1)
        assert.equal(48, s.cam.cs); assert.is_nil(s.cam.anim)
    end)

    it("wheel zoom keeps the point under the cursor", function()
        local s = new_scene(); zoomIn(s)
        local wx = (150 - s.cam.x) / s.cam.cs
        s:mousemoved(150, 400, 0, 0, false)
        s:wheelmoved(0, 1); frames(s, 20)
        near(150, s.cam.x + wx * s.cam.cs)
    end)

    it("a finger the system takes away drops, deletes and taps nothing", function()
        local s = new_scene(); put(s, 5, 5); put(s, 9, 9, "ORB", { outputs = { "E" } })
        local x, y = at(s, 5, 5)
        s:touchpressed(1, x, y); s:touchcancelled(1, x, y); clean(s); assert.is_nil(s.view.selected)
        hold(s, x, y, 12, 12); s:touchcancelled(1, 0, 0); clean(s); isAt(s, 5, 5, "MIRROR"); assert.equal(2, count(s))
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 12); frames(s, 40); s:touchmoved(1, x, s.view.layout.dock.y + 60); frames(s, 20)
        assert.is_true(s.view.drag.overTrash); s:touchcancelled(1); clean(s); isAt(s, 5, 5, "MIRROR"); assert.is_nil(s.view.gone)
        local tx, ty = centre(slot(s, "PRISM"))
        s:touchpressed(1, tx, ty); s:touchcancelled(1); clean(s); assert.is_nil(s.view.armed)
        hold(s, tx, ty, 12, 12); s:touchcancelled(1); clean(s); assert.equal(2, count(s))
        s:_select(9, 9); frames(s, 2); pull(s, "out_N", 0, -20, true); s:touchcancelled(1); clean(s)
        assert.same({ "E" }, s.grid:get(9, 9).config.outputs)
        s:touchpressed(1, centre(s.view.layout.home)); s:touchcancelled(1); clean(s); assert.is_nil(s.view.screen)
        s:touchpressed(1, 5, 120); s:touchmoved(1, 20, 120); s:touchcancelled(1); s:touchmoved(1, 90, 120); clean(s); assert.is_nil(s.view.screen)
        s:touchcancelled(77)
        -- The others go on: one of a pinch still moves the board, and one that waited has its turn
        zoomIn(s)
        s:touchpressed(1, 150, 400); s:touchpressed(2, 250, 400); s:touchmoved(1, 140, 400); s:touchmoved(2, 260, 400)
        s:touchcancelled(1); assert.equal("pan", s.gestures.mode); local was = s.cam.x; s:touchmoved(2, 250, 400); near(was - 10, s.cam.x)
        s:touchreleased(2, 250, 400); clean(s); frames(s, 120)
        s:touchpressed(1, tx, ty); s:touchpressed(2, centre(slot(s, "MIRROR"))); s:touchcancelled(1); s:touchreleased(2, centre(slot(s, "MIRROR")))
        assert.equal("MIRROR", s.view.armed); clean(s)
        s.view.armed = nil; go(s, s.view.layout.home); go(s, s.view.layout.levels); local chapter = s.view.dial.chapter
        s:touchpressed(1, 300, 400); s:touchmoved(1, 200, 400); assert.is_not_nil(s.view.dial.drag); s:touchcancelled(1)
        assert.is_nil(s.view.dial.drag); assert.equal(chapter, s.view.dial.chapter)
    end)

    it("a thumb that rests on the board, at the edge or on the tray doesn't block the other hand", function()
        for _, rest in ipairs({ "board", "edge", "tray" }) do
            local function resting(s)
                if rest == "board" then s:touchpressed(9, 300, 600) elseif rest == "edge" then s:touchpressed(9, 6, 600) else s:touchpressed(9, centre(slot(s, "WALL"))) end
                frames(s, 30)
            end
            local s = new_scene(); put(s, 5, 5); resting(s)
            tapCell(s, 5, 5); assert.equal(5, s.view.selected.x); s:touchreleased(9, 300, 600); clean(s)
            s = new_scene(); put(s, 5, 5); resting(s); local cs = s.cam.cs
            dragTo(s, 5, 5, 9, 12); isAt(s, 9, 12, "MIRROR"); assert.equal(cs, s.cam.cs)
            s = new_scene(); resting(s)
            local x, y = hold(s, 0, 0, 0, 0); s:touchreleased(1, x, y)          -- outside of everything: nothing
            x, y = centre(slot(s, "ORB")); x, y = hold(s, x, y, 7, 7); s:touchreleased(1, x, y); isAt(s, 7, 7, "ORB")
            s = new_scene(); resting(s); tap(s, centre(s.view.layout.home)); assert.equal("title", s.view.screen)
        end
    end)

    it("quick thumbs lose no taps, and two fingers on the controls of a piece zoom", function()
        local s = new_scene()
        s:touchpressed(1, centre(slot(s, "MIRROR"))); frames(s, 5); s:touchpressed(2, at(s, 4, 6)); frames(s, 2)
        s:touchreleased(1, centre(slot(s, "MIRROR"))); frames(s, 3); s:touchreleased(2, at(s, 4, 6)); isAt(s, 4, 6, "MIRROR"); clean(s)
        put(s, 8, 9, "SOURCE", { color = "R", dir = "E" }); s:_select(8, 9); frames(s, 30)
        for i = 1, 4 do
            s:touchpressed(i, arrowAt(s, 1)); frames(s, 2)
            if i > 1 then s:touchreleased(i - 1, arrowAt(s, 1)) end
            frames(s, 5)
        end
        s:touchreleased(4, arrowAt(s, 1)); assert.equal("E", s.grid:get(8, 9).config.dir); assert(s.view.anims["8,9"]); clean(s)
        -- On the larger copy of an Orb: zoomed, and still the same Orb
        put(s, 8, 9, "ORB", { outputs = { "N", "E" } }); s:_select(8, 9); frames(s, 2)
        local g, cs = Layout.gripOf(s.view), s.cam.cs; assert.is_true(g.copy)
        s:touchpressed(1, g.x - 30, g.y); s:touchpressed(2, g.x + 30, g.y)
        for i = 1, 20 do s:touchmoved(1, g.x - 30 - i * 3, g.y); s:touchmoved(2, g.x + 30 + i * 3, g.y); frames(s, 1) end
        assert(s.cam.cs > cs * 2, "should zoom"); s:touchreleased(1, g.x - 90, g.y); s:touchreleased(2, g.x + 90, g.y)
        assert.same({ "N", "E" }, s.grid:get(8, 9).config.outputs); clean(s)
    end)

    it("survives unknown releases and scrambled touches", function()
        local s = new_scene(); put(s, 5, 5); put(s, 8, 12, "WALL", {})
        s:touchreleased(77, 10, 10); s:touchmoved(77, 10, 10)
        local seed = 12345
        local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648; return math.floor(seed / 65536) % n end
        for _ = 1, 3000 do
            local id, x, y, op = rnd(3), rnd(390), 70 + rnd(774), rnd(9)
            if op < 2 then s:touchpressed(id, x, y)
            elseif op < 6 then s:touchmoved(id, x, y)
            elseif op == 6 then s:touchreleased(id, x, y)
            elseif op == 8 then s:touchcancelled(id, x, y)
            else s:_updateDrag(DT); s.cam:update(DT); s:_updateAnims(DT); s.gestures:update(DT) end
            assert(s.cam.x == s.cam.x and s.cam.cs == s.cam.cs, "NaN camera")
        end
        for id = 0, 2 do s:touchreleased(id, 100, 100) end
        clean(s)
    end)
end)

describe("Chromatic simulation", function()
    local function counting(fn)
        local real, n = Solver.compile, 0
        Solver.compile = function(...) n = n + 1; return real(...) end
        local ok, err = pcall(fn, function() return n end)
        Solver.compile = real
        assert(ok, err)
    end

    it("works out the board again only after an edit, in the same update", function()
        counting(function(n)
            local s = new_scene(); put(s, 5, 5, "SOURCE", { color = "R", dir = "E" })
            frames(s, 60)
            assert.equal(1, n())
            assert.is_not_nil(s.view.beams["6,5,E"])
            tapCell(s, 5, 5); tapArrow(s, 1)
            frames(s, 1)
            assert.equal(2, n())
            assert.is_nil(s.view.beams["6,5,E"])
            assert.is_not_nil(s.view.beams["5,6,S"])
        end)
    end)

    it("moving a booster takes its light along", function()
        local s = new_scene()
        s.grid:place(5, 5, { type = "BOOSTER", config = { passFace = "W", exitFace = "E", feedFace = "N" }, glass = { r = 0.6, g = 0, b = 0 } })
        dragTo(s, 5, 5, 9, 9)
        near(0.6, s.grid:get(9, 9).glass.r, 0.05)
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

describe("Chromatic: leaving", function()
    it("escape goes back one step at a time, and the title is where it ends", function()
        local s = new_scene()
        s:back(); assert.equal("title", s.view.screen)
        go(s, s.view.layout.gear); s:back(); assert.equal("title", s.view.screen)
        local n = #sounds
        s:back(); frames(s, 10); assert.equal("title", s.view.screen); assert.equal(n, #sounds)
    end)

    it("delete on a keyboard removes the selected piece", function()
        local s = new_scene(); put(s, 5, 5); put(s, 9, 9)
        s:deleteSelected(); assert.equal(2, count(s))
        tapCell(s, 5, 5); s:back(); s:deleteSelected(); assert.equal(2, count(s))       -- not from the title
        go(s, s.view.layout.other); s:deleteSelected(); assert.equal(1, count(s)); isAt(s, 9, 9, "MIRROR")
    end)

    it("a swipe in from the left edge goes back; anything else there works as always", function()
        local s = new_scene(); put(s, 1, 9)
        local function swipe(y, dx, dy)
            s:touchpressed(1, 5, y)
            for i = 1, 10 do s:touchmoved(1, 5 + dx * i / 10, y + dy * i / 10); frames(s, 1) end
            s:touchreleased(1, 5 + dx, y + dy)
        end
        swipe(120, 30, 0); assert.is_nil(s.view.screen)
        swipe(120, 80, 70); assert.is_nil(s.view.screen)
        clean(s)
        swipe(120, 44, 6); assert.equal("title", s.view.screen); clean(s)
        swipe(500, 80, 0); assert.equal("title", s.view.screen)
        go(s, s.view.layout.gear); swipe(500, 80, 0); assert.equal("title", s.view.screen)
        go(s, s.view.layout.levels); swipe(500, 80, 0); assert.equal("title", s.view.screen)
        go(s, s.view.layout.other); s:_ask("clear"); swipe(500, 80, 0); assert.is_nil(s.view.modal); assert.is_nil(s.view.screen)
        local _, y = at(s, 1, 9)
        s:touchpressed(1, 12, y); s:touchreleased(1, 12, y); assert.equal(1, s.view.selected.x)    -- a tap on a piece there
        dragTo(s, 1, 9, 6, 9); assert.is_nil(s.view.screen); isAt(s, 6, 9, "MIRROR")
        local x0, y0 = 5, select(2, at(s, 1, 12))
        s:touchpressed(1, x0, y0); s:touchreleased(1, x0, y0); assert.is_nil(s.view.selected)      -- and next to one
    end)

end)

package.loaded["game.renderer"] = saved.renderer
package.loaded["game.scene"] = saved.scene

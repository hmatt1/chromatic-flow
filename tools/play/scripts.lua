-- What the finger does. P is described in main.lua.

local S = {}

-- The first minutes of somebody new
function S.start(P)
    P.shot(60); P.shot(130); P.shot(400)
    P.press("hint"); P.shot(5); P.press("hint"); P.shot(5)
    P.place("MIRROR", 4, 6); P.wait(110); P.shot(); P.check(P.view().won ~= nil, "level 1 solved")
    P.press("next"); P.place("ORB", 3, 3); P.shot(100); P.remove(3, 3); P.place("ORB", 4, 5); P.wait(110); P.shot(); P.check(P.view().won ~= nil, "level 2 solved")
    P.open("level:sides"); P.place("MIRROR", 4, 5); P.shot(100); P.shot(550); P.tap(P.cell(4, 5)); P.wait(110); P.shot(); P.check(P.view().won ~= nil, "both sides solved")
end

-- The first chapter as somebody plays it: what one sees first, what one tries, and the way out. $env:ONLY for one of them
function S.opening(P)
    local function try(id, ...)
        if os.getenv("ONLY") and os.getenv("ONLY") ~= id then return end
        P.Save.set("board_level_" .. id, ""); P.open("level:" .. id); P.shot(60)
        for _, step in ipairs({ ... }) do
            if type(step) == "function" then step(P.scene())
            elseif type(step) == "string" then local x, y = step:match("tap (%d+),(%d+)"); P.tap(P.cell(tonumber(x), tonumber(y)))
            else P.place(step[1], step[2], step[3]) end
            P.shot(12); P.shot(45)
        end
        P.check(P.view().won ~= nil, id .. " solved")
    end
    P.knowsAll()
    try("mix", { "ORB", 4, 5 })
    try("held", { "MIRROR", 4, 4 })
    try("sides", { "MIRROR", 4, 5 }, "tap 4,5")
    try("dye", { "MIRROR", 4, 1 }, "tap 4,1", function(s) s:_move({ x = 4, y = 1 }, { x = 4, y = 2 }); s:_configure(4, 2, { orient = "NW" }) end, { "MIRROR", 7, 2 }, "tap 7,2")
    try("friend", { "MIRROR", 4, 3 }, "tap 4,3", { "MIRROR", 6, 3 }, { "ORB", 6, 5 }, function(s) s:_configure(6, 5, { outputs = { "E", "S" } }) end)
end
-- $env:AREAS = 1 lays over the board what a tap does: every control in a color of its own, the piece itself in
-- white, other pieces in gray
local function areas(P)
    local s = P.scene()
    if os.getenv("AREAS") then
        local Map, draw, shown, dots = require "spec.touch_map", s.draw, nil, nil
        local COLORS = { out_N = { 1, 0.4, 0.2 }, out_E = { 0.2, 0.9, 0.4 }, out_S = { 0.3, 0.6, 1 }, out_W = { 1, 0.9, 0.2 },
            bolt = { 1, 0.4, 0.9 }, turn_cw = { 0.2, 0.9, 0.9 }, turn_ccw = { 1, 0.6, 0.2 }, own = { 1, 1, 1 }, other = { 0.5, 0.5, 0.6 },
            color_R = { 1, 0.2, 0.2 }, color_G = { 0.2, 1, 0.2 }, color_B = { 0.3, 0.4, 1 } }
        s.draw = function(self)
            draw(self)
            local p, sel = self.view.layout.play, self.view.selected
            if not sel then return end
            if sel ~= shown then                -- thousands of taps: once for every piece is enough
                shown, dots = sel, {}
                for y = p.y + 1, p.y + p.h - 1, 3 do
                    for x = p.x + 1, p.x + p.w - 1, 3 do
                        local c = COLORS[Map.at(self, x, y)]
                        if c then dots[#dots + 1] = { x, y, c } end
                    end
                end
            end
            for _, d in ipairs(dots) do
                love.graphics.setColor(d[3][1], d[3][2], d[3][3], 0.42)
                love.graphics.rectangle("fill", d[1] - 1.5, d[2] - 1.5, 3, 3)
            end
            love.graphics.setColor(1, 1, 1)
        end
    end
end

-- An Orb with no point and with all four, next to a glass Block: without light, with one color, with a mix, and with
-- shapes. Then a finger on one of its sides, and taps on the piece and on its marks
function S.orb(P)
    P.knowsAll()
    local Board, s = require "game.board", P.scene()
    for _, shapes in ipairs({ 0, 1 }) do
        P.Save.set("shapes", shapes); P.open("mine"); P.view().prefs.shapes = shapes == 1
        s.grid:clear()
        Board.decode("1;3,3,ORB,none;5,3,ORB,NESW;7,3,WALL,glass;3,6,ORB,none;2,6,SOURCE,RE;6,6,ORB,NESW;5,6,SOURCE,RE;9,6,WALL,glass;8,6,SOURCE,RE;"
            .. "3,9,ORB,none;2,9,SOURCE,RE;3,8,SOURCE,BS;6,9,ORB,NESW;5,9,SOURCE,RE;6,8,SOURCE,BS;9,9,WALL,glass;8,9,SOURCE,RE;9,8,SOURCE,BS", s.grid)
        s:_edited(); s.view.selected = nil
        s.cam.cs = 40; s.cam.x, s.cam.y = -20, 100; P.shot(40)
    end
    P.Save.set("shapes", 0); P.open("level:share"); P.place("ORB", 4, 5); P.shot(20)
    local x, y = P.cell(4, 5)
    P.down(x + 18, y); P.shot(6); P.up(x + 18, y); P.check(#s.grid:get(4, 5).config.outputs == 1, "right side closed"); P.shot(20)
    P.tap(x, y); P.check(#s.grid:get(4, 5).config.outputs == 1, "the middle does nothing")
    P.tap(x, y - 20); P.check(#s.grid:get(4, 5).config.outputs == 0, "none left"); P.shot(20)
    local ex, ey = P.handle("out_E")
    local sx, sy = P.handle("out_S")
    P.down(ex, ey); P.move(ex, ey, sx, sy); P.shot(6); P.up(sx, sy); P.check(s.grid:get(4, 5).config.outputs[1] == "S", "slid from the right to the bottom"); P.shot(20)
    P.tap(P.handle("out_N")); P.shot(40); P.check(P.view().won ~= nil, "solved"); P.tap(x, y)
    for _, id in ipairs({ "out_E", "out_W" }) do P.tap(P.handle(id)) end
    P.check(#s.grid:get(4, 5).config.outputs == 4, "all four"); P.shot(20)
    local mx, my = P.cell(3, 7)
    P.down(x + 18, y); P.move(x + 18, y, mx, my + 44); P.wait(10); P.shot(1); P.up(mx, my + 44); P.wait(20)
    P.check(s.grid:get(3, 7) ~= nil and #s.grid:get(3, 7).config.outputs == 4, "a drag moves it")
end

-- What there is around every piece
function S.controls(P)
    P.knowsAll()
    areas(P)
    P.open("level:share"); P.place("ORB", 4, 5); P.shot(30); P.tap(P.handle("out_S")); P.shot(30)
    P.open("level:ember"); P.place("BOOSTER", 3, 4); P.shot(30)
    local x, y = P.handle("bolt")
    P.down(x, y); P.move(x, y, x, y + 100, 14); P.shot(3); P.up(x, y + 100); P.shot(30)
    P.open("level:heartbeat"); P.place("SOURCE", 7, 6); P.tap(P.handle("color_B")); P.shot(30)
    P.open("level:rainbow"); P.place("PRISM", 5, 4); P.shot(30); P.remove(5, 4)
    P.Save.set("solved", ""); P.open("mine"); P.scene().cam:fit(); P.place("ORB", 16, 3); P.shot(30); P.place("SOURCE", 3, 18); P.shot(30); P.place("BOOSTER", 8, 9); P.shot(30)
end

-- In a level where the order counts: what has to be done before the solution is one
local function steps(P)
    local s = P.scene()
    for _, step in ipairs(s.level.steps or {}) do
        local p = P.Levels.pieces(step[1])[1]
        s:_place(p.x, p.y, p.type, p.config); P.wait(90); s:_delete(p.x, p.y); P.wait(60)
    end
end
-- And where a Block has to do its work once the rest is there, and is taken off again
local function lift(P)
    local s = P.scene()
    local b = P.Levels.read(s.level).lift
    if b then P.wait(60); s:_place(b.x, b.y, b.type, {}); P.wait(80); s:_delete(b.x, b.y) end
end
-- Puts the solution of a level on the board and lets it run, without the end of the level
local function solved(P, id)
    P.open("level:" .. id)
    local s, level = P.scene(), P.Levels.get(id)
    P.Levels.solve(level, s.grid); s:_edited(); P.wait(100)
    s.view.won, s.goals.solved = nil, true
    return s, P.Levels.read(level).solution
end
-- Selects the piece of the solution with the most around it
local function selectBusiest(s, solution)
    local best, most
    for _, p in ipairs(solution) do
        local n = 0
        for key in pairs(s.grid.cells) do
            local x, y = key:match("(%d+),(%d+)")
            if math.abs(x - p.x) <= 2 and math.abs(y - p.y) <= 2 then n = n + 1 end
        end
        if p.type ~= "MIRROR" and p.type ~= "WALL" and n > (most or 0) then best, most = p, n end
    end
    s:_select(best.x, best.y)
end

-- The controls where they are most in the way: crowded levels, solved and running
function S.crowded(P)
    P.knowsAll()
    areas(P)
    for _, id in ipairs({ "common", "snow", "everything", "key", "round", "onebeam", "g_stays", "stairs" }) do
        selectBusiest(solved(P, id)); P.shot(25)
    end
end

-- Every kind of piece alone, then levels 10, 15, 20, 30, 32, 43, 45, 47 and 50
function S.touch(P)
    P.knowsAll()
    areas(P)
    P.open("level:share"); P.place("ORB", 4, 5); P.shot(30)
    P.open("level:ember"); P.place("BOOSTER", 3, 4); P.shot(30)
    P.open("level:heartbeat"); P.place("SOURCE", 7, 6); P.shot(30)
    P.open("level:rainbow"); P.place("PRISM", 5, 4); P.shot(30)
    for _, n in ipairs({ 10, 15, 20, 30, 32, 43, 45, 47, 50 }) do selectBusiest(solved(P, P.Levels.LIST[n].id)); P.shot(25) end
end

-- A blue Source in its own light, taken elsewhere, and over a blue beam; its colors, dragged from the first to the
-- last; on small squares next to the light it changes, also while the board is moved
function S.source(P)
    P.knowsAll()
    P.open("mine")
    local s = P.scene()
    s:_place(3, 9, "SOURCE", { color = "B", dir = "E" }); s:_place(14, 5, "SOURCE", { color = "B", dir = "W" })
    s.cam:zoomAt(195, 330, 44, 0.01); P.wait(5)
    s.cam.x = 0; s:_select(3, 9); P.shot(30)
    local x, y = P.cell(3, 9)
    local x1, y1 = P.cell(3, 12)
    P.down(x, y); P.wait(2); P.move(x, y, x1, y1 + 44); P.shot(10)
    local x2, y2 = P.cell(3, 5)
    P.move(x1, y1 + 44, x2, y2 + 44); P.shot(10); P.scene():back(); P.wait(30)
    s:_select(3, 9); P.tap(P.handle("color_R")); P.wait(20)
    local rx, ry = P.handle("color_R")
    local bx, by = P.handle("color_B")
    P.down(rx, ry); P.wait(3); P.move(rx, ry, bx, by, 13); P.shot(6); P.up(bx, by)
    for _, dir in ipairs({ "S", "E" }) do
        P.open("mine"); s:_place(8, 8, "SOURCE", { color = "R", dir = dir }); s:_select(8, 8); P.shot(30)
        s.cam:zoomAt(195, 330, 32, 0.01); P.wait(5)
        P.shot(20); s.cam.x = s.cam.x + 40; P.shot(5); s.cam.x = s.cam.x - 80; P.shot(5)
    end
end

-- A Boost at rest, pressed, dragged halfway and across; in a crowd; and all with reduced motion. $env:NO_MARK = 1: as
-- it would be without a mark at the bolt
function S.boost(P)
    P.knowsAll()
    if os.getenv("NO_MARK") then
        local Grip = require "game.grip"
        local draw, gripOf = Grip.draw, P.Layout.gripOf
        Grip.draw = function(view)
            P.Layout.gripOf = function(v) local g = gripOf(v); return g and setmetatable({ handles = {} }, { __index = g }) end
            draw(view)
            P.Layout.gripOf = gripOf
        end
    end
    for _, calm in ipairs({ 0, 1 }) do
        P.Save.set("reduce_motion", calm); P.Save.set("board_level_ember", "")
        P.open("level:ember"); P.place("BOOSTER", 3, 4); P.shot(30)
        local x, y = P.handle("bolt")
        P.down(x, y); P.shot(6); P.move(x, y, x, y + 24, 8); P.shot(3); P.move(x, y + 24, x, y + 62, 8); P.shot(3); P.up(x, y + 62); P.shot(30)
        P.Save.set("known", "place,select,turn,mirror,ring,place_BOOSTER,place_MIRROR"); P.Save.set("board_level_ember", "")
        P.open("level:ember"); P.place("BOOSTER", 3, 4); P.shot(330); P.knowsAll()
    end
end

-- A Boost at work: the board without its last piece, and then that piece goes in. Every second frame is a picture, for films. $env:ONLY = "brighter,key"
-- for some levels, $env:FRAMES = 40 for how many pictures, $env:CALM = 1 for reduced motion, $env:SHAPES = 1, $env:OFF = 1: afterwards it is taken away
local LASTLY = { brighter = "4,10", ember = "3,7", key = "3,5", wash = "4,3", company = "3,5", standin = "4,5", evenmore = "5,3" }
function S.power(P)
    P.knowsAll(); P.Save.set("reduce_motion", os.getenv("CALM") and 1 or 0); P.Save.set("shapes", os.getenv("SHAPES") and 1 or 0)
    local s, count = P.scene(), tonumber(os.getenv("FRAMES") or 40)
    for n in (os.getenv("ONLY") or "brighter,ember,key,standin,evenmore,blink"):gmatch("[%w_]+") do
        local level = P.Levels.get(n)
        P.Save.set("board_level_" .. level.id, ""); P.open("level:" .. level.id)
        local last
        for _, p in ipairs(P.Levels.read(level).solution) do
            if p.x .. "," .. p.y == LASTLY[n] then last = p else s.grid:place(p.x, p.y, { type = p.type, config = p.config }) end
        end
        s:_edited(); s.view.selected = nil; s.goals.update = function() return false end
        P.wait(150)
        local update = s.update
        local function film()
            local from, to
            s.update = function(self, dt) update(self, dt * 2 / 3) end
            for _ = 1, count do to = P.shot(1); from = from or to end
            s.update = nil
            return from, to
        end
        local from, to = film()
        if last then
            s:_place(last.x, last.y, last.type, last.config); s.view.selected = nil; from, to = film()
            if os.getenv("OFF") then s:_delete(last.x, last.y); local _, over = film(); to = over end
        end
        local x0, y0 = P.cell(1, 1)
        local x1, y1 = P.cell(s.grid.gridW, s.grid.gridH)
        local cs = s.cam.cs
        print("strip", "power_" .. n, from, to, math.floor(x0 - cs / 2), math.floor(y0 - cs / 2), math.floor(x1 - x0 + cs), math.floor(y1 - y0 + cs))
    end
end

-- What the solved levels of $env:ONLY cost while they run: milliseconds a frame for the game's own work and for all of it, and
-- kilobytes of garbage a second. Without the JIT, as on an iPhone, unless $env:JIT = 1
function S.cost(P)
    if jit and not os.getenv("JIT") then jit.off() end
    P.knowsAll()
    for n in (os.getenv("ONLY") or "21,30,47,50"):gmatch("%d+") do
        local level, s = P.Levels.LIST[tonumber(n)], P.scene()
        P.Save.set("board_level_" .. level.id, ""); P.open("level:" .. level.id)
        P.Levels.solve(level, s.grid); s:_edited(); s.view.selected = nil; s.goals.update = function() return false end
        P.wait(200)
        local update, draw, clock, own, frames = s.update, s.draw, love.timer.getTime, 0, 1200
        s.update = function(self, dt) local t = clock(); update(self, dt); own = own + clock() - t end
        local calls = 0
        s.draw = function(self) local t = clock(); draw(self); own = own + clock() - t; calls = love.graphics.getStats().drawcalls end
        collectgarbage("collect"); collectgarbage("stop")
        local before, began = collectgarbage("count"), clock()
        P.wait(frames)
        local all, garbage = clock() - began, collectgarbage("count") - before
        collectgarbage("restart"); s.update, s.draw = nil, nil
        print(("cost %s: own %.3f ms, all %.3f ms, garbage %.1f KB/s, %d draw calls"):format(n, own / frames * 1000, all / frames * 1000, garbage / frames * 60, calls))
    end
end

-- A Boost in the tray, in the hand, in the hand over its square, and full in the hand; then the others beside it
function S.promise(P)
    P.knowsAll(); P.open("level:brighter"); P.shot(30)
    local x, y = P.button("tray", 1)
    P.down(x, y); P.wait(2); P.move(x, y, x, y - 90); P.shot(5)
    local x1, y1 = P.cell(4, 10)
    P.move(x, y - 90, x1, y1 + 44); P.shot(8); P.up(x1, y1 + 44); P.shot(60)
    P.open("level:ember"); P.place("BOOSTER", 4, 2); P.scene().grid:get(4, 2).glass.g = 1
    x, y = P.cell(4, 2); P.down(x, y); P.wait(2); P.move(x, y, x, y + 120); P.shot(5); P.up(x, y + 120)
    P.open("mine"); P.shot(30)
end

-- As somebody who has solved the first n levels
local function solved(P, n)
    local ids = {}
    for i = 1, n do ids[i] = P.Levels.LIST[i].id end
    P.Save.set("solved", table.concat(ids, ","))
end
local function solve(P)
    local s = P.scene()
    steps(P); P.Levels.solve(s.level, s.grid); s:_edited(); lift(P)
    for _ = 1, 1800 do if P.view().won then break end P.wait() end
    P.check(P.view().won ~= nil, s.level.id .. " solved")
    P.shot(110)
end

-- A ring on the levels screen, by its number in the chapter
local function ring(P, i)
    local view = P.view()
    return P.Layout.ring(view.layout, view.dial.at, i)
end
local function toRing(P, i) P.tap(ring(P, i)); P.wait(30) end

-- Every screen, and all ways between them. The pictures are in the order of the art director's: title,
-- levels halfway, settings, a level, reset, solved, chapter finished, levels for somebody new, first
-- Next, a crowded board, the last level, sandbox, clear, the first level with rings that flash; and then a
-- closed chapter, what opens a level, somebody turning to the next chapter, and the dark of every chapter
function S.menus(P)
    local s = P.scene()
    P.knowsAll(); solved(P, 25)
    P.open("level:" .. P.Levels.LIST[26].id); s:_place(6, 7, "BOOSTER", s.view.configs.BOOSTER); s:start(); P.wait(2)
    P.check(P.view().screen == "title", "coming back shows the title"); P.shot(50)
    P.press("levels"); P.check(P.view().screen == "levels", "to the levels"); P.shot()
    P.press("back"); P.check(P.view().screen == "title", "from there back to the title")
    P.press("gear"); P.shot(); P.press("toggles", 2); P.shot(); P.press("toggles", 3); P.shot(); P.press("toggles", 1); P.press("toggles", 2); P.shot()
    P.press("toggles", 1); P.press("toggles", 3)
    P.press("back"); P.check(P.view().screen == "title", "from the settings back to the title")
    P.press("resume"); P.check(not P.view().screen and s.grid:get(6, 7) ~= nil, "Continue"); P.shot(50)
    P.press("reset"); P.shot()
    P.press("ask", 1); P.check(not P.view().modal and s.grid:get(6, 7) ~= nil, "Cancel")
    solve(P); P.press("next"); P.check(P.view().level.number == 27, "Next")
    solved(P, 9); P.open("level:" .. P.Levels.LIST[10].id); solve(P)
    solved(P, 0); P.open("level:" .. P.Levels.LIST[1].id); P.wait(30); P.press("home"); P.shot()
    P.tap(ring(P, 1)); P.wait(16); P.check(P.view().level.number == 1 and not P.view().screen, "level 1"); solve(P)
    solved(P, 38); P.open("level:" .. P.Levels.LIST[40].id); solve(P)
    solved(P, 49); P.open("level:" .. P.Levels.LIST[50].id); solve(P)
    P.press("next"); P.check(P.view().screen == "levels", "after the last one, the levels")
    P.press("back"); P.shot(); P.press("other"); P.check(not P.view().screen and not P.view().level, "Sandbox is the free board"); s.cam:fit()
    require("game.board").decode("1;10,10,PRISM,WNES;10,13,WALL,glass;10,7,WALL,glass;13,10,WALL,glass;"
        .. "4,10,SOURCE,RE;6,10,ORB,E;6,12,SOURCE,BN;6,8,SOURCE,GS", s.grid)
    s:_edited(); P.shot(60); P.press("reset"); P.shot()
    P.press("ask", 1); P.press("home"); P.shot(); P.check(P.view().puzzle.number == 50, "the puzzle is still in the middle"); P.press("other"); P.check(not P.view().screen and next(s.grid.cells) ~= nil, "a tap on the small board")
    P.press("reset"); P.press("ask", 2); P.check(next(s.grid.cells) == nil, "Clear")
    P.open("level:" .. P.Levels.LIST[41].id); P.shot(60); P.check(not P.view().modal, "nothing before a level")

    -- Back at once: this level was left solved, and would count again
    P.knowsAll(); solved(P, 25); P.open("level:" .. P.Levels.LIST[26].id); P.press("home")
    toRing(P, 9); P.shot(5); P.check(P.view().screen == "levels" and P.view().lock ~= nil, "a closed level says no")
    P.press("chapters", 4); P.press("middle"); P.shot(5); P.press("chapters", 3); P.press("chapters", 2); P.shot()
    local x, y = P.button("middle")
    P.down(x, y); P.move(x, y, x + 90, y, 9); P.shot(1); P.up(x + 90, y); P.wait(3); P.shot(1); P.wait(20)
    P.check(P.view().dial.chapter == 1, "a finger turns to another chapter"); P.shot()
    for i, n in ipairs({ 1, 15, 26, 40, 50 }) do
        solved(P, 48); P.open("level:" .. P.Levels.LIST[n].id); P.shot(55)
    end

    -- A piece on its way off the board, and before anything has been solved in the last level: the tray stays
    P.open("level:" .. P.Levels.LIST[26].id)
    local x0, y0 = P.cell(6, 7)
    local y1 = P.view().layout.dock.y + 62
    if not s.grid:get(6, 7) then s:_place(6, 7, "BOOSTER", s.view.configs.BOOSTER) end
    P.down(x0, y0); P.wait(2); P.move(x0, y0, x0, y0 + 90); P.shot(5); P.move(x0, y0 + 90, x0, y1); P.shot(10)
    P.up(x0, y1); P.wait(20); P.check(not s.grid:get(6, 7), "a piece goes back to the tray")

    -- As on an iPhone, which has something to feel: four switches, and a finger on one of them
    local real = love.system
    love.system = setmetatable({ hasHaptics = function() return true end, playHaptic = function() end, prepareHaptics = function() end,
        stopHaptics = function() end, newHaptic = function() return { play = function() end } end }, { __index = real })
    s:onResize(P.view().layout.sw, P.view().layout.sh)
    s:_goto("title"); P.press("gear"); P.shot()
    P.check(#P.view().layout.toggles == 4, "four switches")
    x, y = P.button("toggles", 2)
    P.down(x, y); P.shot(3); P.up(x, y); P.wait(3); P.shot(1); P.wait(20); P.check(not P.view().prefs.haptics, "Vibration is off"); P.press("toggles", 2)
    love.system = real
end

-- Pictures for the App Store, see tools/store.ps1. Not the last level, nor what comes after it: whoever gets there is to be surprised
local OWN = "1;11,16,SOURCE,WE;15,16,PRISM,WNES;21,16,WALL,glass;15,13,WALL,glass;15,23,WALL,glass;18,13,SOURCE,WS;18,17,PRISM,NESW;18,23,WALL,glass;21,17,WALL,glass;11,17,WALL,glass;21,20,SOURCE,WW;17,20,PRISM,ESWN;11,20,WALL,glass;17,23,WALL,glass;17,13,WALL,glass;14,23,SOURCE,WN;14,19,PRISM,SWNE;14,13,WALL,glass;11,19,WALL,glass;21,19,WALL,glass"
function S.store(P)
    P.knowsAll(); P.Save.set("endless_open", 0); P.Save.set("unveiled", "SOURCE,MIRROR,ORB,PRISM,BOOSTER,WALL")
    local s = P.scene()
    local function open(n) solved(P, n - 1); P.open("level:" .. P.Levels.LIST[n].id); s:_goto(nil); P.wait(20) end
    local function won(n, frames)
        open(n); steps(P); P.Levels.solve(s.level, s.grid); s:_edited(); lift(P)
        for _ = 1, 1800 do if P.view().won then break end P.wait() end
        P.check(P.view().won ~= nil, s.level.id .. " solved"); P.shot(frames or 150)
    end
    won(tonumber(os.getenv("FIRST") or 20)); won(26); open(12); P.shot(60); won(14); won(36); won(47, tonumber(os.getenv("AT") or 150))
    P.Save.set("board", OWN); P.Save.set("camera", nil); solved(P, 40); P.open("mine"); P.shot(tonumber(os.getenv("RUN") or 200))
    open(26); s:_goto("levels"); P.shot(60)
end

-- The settings, and what is behind them
function S.about(P)
    P.scene():_goto("title"); P.wait(20); P.press("gear"); P.shot(20); P.press("info"); P.shot(20); local x, y = P.button("pages", 2); P.down(x, y); P.shot(3); P.up(x, y - 200); P.wait(10)
    P.check(P.view().screen == "about", "three words"); P.press("back"); P.press("back"); P.check(P.view().screen == "title", "and back")
end

-- With shapes on no color is the only sign: the dots of a piece in hand, and those of a hint
function S.shaped(P)
    P.knowsAll(); P.Save.set("shapes", 1)
    local s = P.scene()
    P.open("level:mix"); P.wait(60); local x0, y0 = P.button("tray", 1); local x, y = P.cell(4, 5)
    P.down(x0, y0); P.wait(2); P.move(x0, y0, x, y + 44); P.shot(30); P.up(x0, y0); P.wait(20)
    for _, id in ipairs({ "mix", "g_orange", "rainbow" }) do P.open("level:" .. id); P.wait(30); P.press("hint"); P.press("hint"); P.shot(60); P.shot(25) end
    P.check(s.view.prefs.shapes, "shapes are on")
end

-- The monkey of spec/monkey.lua in the real game, with all that is drawn: $env:SEED, and $env:STEPS for each of $env:COUNT saves. Prints how much memory
-- it takes on the way, which mustn't grow
function S.monkey(P)
    local Monkey = require "spec.monkey"
    local s, Screen = P.scene(), require "game.screen"
    local seed, steps, count = tonumber(os.getenv("SEED") or 1), tonumber(os.getenv("STEPS") or 300), tonumber(os.getenv("COUNT") or 5)
    local real = Screen.update
    for k = seed, seed + count - 1 do
        for name in pairs({ solved = 1, open = 1, known = 1, opened = 1, endless_open = 1, puzzle = 1 }) do P.Save.set(name, nil) end
        for name, value in pairs(Monkey.save(k)) do P.Save.set(name, value) end
        s:start(); P.wait(2)
        local world = { scene = P.scene, update = function(dt)
            s:update(dt); P.Save.update(dt); P.wait() end,
            restart = function() P.Save.flush(); P.Save.load(); s:start(); P.wait(2) end,
            resize = function(w, h) Screen.w, Screen.h = w, h; s:onResize(w, h); P.wait() end }
        local wrong = Monkey.new(world, k):play(steps)
        P.check(not wrong, "monkey " .. k .. (wrong and ": " .. wrong or ""))
        for id = 1, 4 do s:touchcancelled(id) end
        Screen.update = real; Screen.update(); s:onResize(Screen.w, Screen.h); collectgarbage(); collectgarbage()
        local g = love.graphics.getStats()
        print(("memory %.1f MB, textures %.1f MB, %d of them, %d canvases"):format(collectgarbage("count") / 1024, (g.texturememory or 0) / 2 ^ 20, g.textures or g.images or 0, g.canvases or 0))
    end
end

-- The endless puzzles: the levels before they are there; the last level is solved and their sign draws itself; and then each difficulty is
-- picked, one puzzle solved, on to the next, one skipped, and back. $env:STUB = a file with boards, instead of game/endless_data.lua, and its list
-- expert, if it has one, instead of game/endless_expert.lua
function S.endless(P)
    if os.getenv("STUB") then
        local stub = assert(loadfile(os.getenv("STUB")))()
        if stub.easy then package.loaded["game.endless_data"] = stub end
        package.loaded["game.endless_expert"] = stub.expert
        require("game.endless").load(true)
    end
    P.knowsAll(); P.Save.set("endless_seed", 7)
    local s = P.scene()
    local function page() P.press("levels"); if not P.view().dial.endless then P.press("endless") end end
    P.Save.set("endless_open", 0)
    solved(P, 49); P.open("level:" .. P.Levels.LIST[50].id); s:_goto("levels"); P.wait(20); P.shot(); P.check(not P.view().layout.endless.there, "nothing hints at it")
    s:_goto(nil); solve(P); P.wait(400); P.press("next"); P.check(P.view().screen == "levels" and P.view().opened, "from the last level to the levels")
    P.wait(20); local from, to = P.shot(2), nil; for _ = 1, 11 do to = P.shot(5) end; print("strip", "infinity", from, to, 0, 520, 375, 100); P.wait(20); P.shot()
    P.press("endless"); P.check(P.view().dial.endless.endless_expert, "all four are open"); P.shot()
    P.Save.set("endless_open", 1); solved(P, 45); P.open("level:" .. P.Levels.LIST[46].id); s:_goto("title"); P.wait(20); page(); P.shot()
    local x, y = P.button("doors", 2)
    P.down(x, y); P.shot(2); P.up(x, y - 200); P.wait(10)
    for i in ipairs(P.view().layout.doors) do
        P.press("doors", i); P.check(not P.view().screen and s.level.endless, "in"); P.shot(60)
        local first = s.level
        solve(P); P.press("next"); P.check(s.level.n > first.n and not P.view().won, "on to the next"); P.shot(60)
        local second = s.level.n
        s:_place(1, 0, "MIRROR", { orient = "NW" }); s.view.selected = nil; P.wait(20)
        if i == 1 then x, y = P.button("skip"); P.down(x, y); P.shot(2); P.up(x, y); P.wait(20) else P.press("skip") end
        P.check(s.level.n > second and not s.changed, "skipped"); P.shot(40)
        for k = 1, 3 do P.press("hint"); if i == 2 then P.shot(k == 1 and 30 or 60) end end
        local p = P.Levels.read(s.level).solution[1]; s:_place(p.x, p.y, p.type, p.config); P.wait(20)
        P.press("home"); P.check(P.view().screen == "levels" and P.view().dial.endless and P.view().dial.mini.grid:get(p.x, p.y), "back, and it is as it was left"); P.shot()
    end
    P.press("back"); P.shot(); P.check(P.view().puzzle.number == 46, "the title has the level"); P.press("resume"); P.check(P.view().level.number == 46, "and leads there")
end

-- The endless puzzles of $env:ONLY (easy, medium, hard or expert) from number $env:FROM on: each as it comes, and solved.
-- $env:FILE: another file with lists of boards, and ONLY is one of those. For expert it is a file with one list
function S.samples(P)
    P.knowsAll(); P.Levels.allOpen = true
    local kind, from, all = os.getenv("ONLY") or "easy", tonumber(os.getenv("FROM") or 1), {}
    local file, expert = os.getenv("FILE") and assert(loadfile(os.getenv("FILE")))(), kind == "expert"
    if expert and file then package.loaded["game.endless_expert"] = file end
    local list = expert and require "game.endless_expert" or not expert and require("game.endless_data")[kind]
    if not expert and file then kind = "easy"; list = require("game.endless_data").easy; for i = math.max(#list, #file[os.getenv("ONLY") or "easy"]), 1, -1 do list[i] = file[os.getenv("ONLY") or "easy"][i] end end
    for _, map in ipairs(list) do if map ~= "---" then all[#all + 1] = map end end
    for i = #list, 2, -1 do list[i] = nil end
    for i = from, math.min(#all, from + 11) do
        list[1] = all[i]; require("game.endless").load(true)
        P.Save.set("endless_seed", i); P.Save.set("endless_" .. kind, 0); P.Save.set("board_level_endless_" .. kind, ""); P.Save.set("endless_" .. kind .. "_map", "")
        P.open("level:endless_" .. kind); P.shot(40)
        local s = P.scene(); P.check(s.level.endless, kind .. " " .. i .. " can be read"); steps(P); P.Levels.solve(s.level, s.grid); s:_edited(); lift(P)
        P.wait(100); for _ = 1, 400 do if s.view.won then break end P.wait() end; P.check(s.view.won ~= nil, kind .. " " .. i); P.shot(150)
    end
end
-- The title before the sandbox, when it comes, and afterwards; when a Prism and a Block join it; and into a board that
-- has something on it. $env:CALM = 1 for reduced motion, $env:ONLY = "7" for one of them, $env:DOOR = 26 for another level on the table
function S.doors(P)
    P.knowsAll(); P.Save.set("reduce_motion", os.getenv("CALM") and 1 or 0)
    local function title(name, n, unveiled, board, times)
        if os.getenv("ONLY") and os.getenv("ONLY") ~= name then return end
        solved(P, n); P.Save.set("unveiled", unveiled); P.Save.set("board", board or "")
        P.open("level:" .. P.Levels.LIST[tonumber(os.getenv("DOOR")) or n + 1].id); P.wait(20)
        local s, from, to = P.scene(), nil, nil
        local x, y = P.button("home")
        P.tap(x, y); P.wait(20); P.press("back")
        s:_goto(nil); P.Save.set("unveiled", unveiled); P.wait(20); s:_goto("title")
        local clock = 0
        for _, t in ipairs(times) do
            while clock < t do P.wait(); clock = clock + 1 / 60 end
            to = P.shot(0); clock = clock + 2 / 60; from = from or to
        end
        print("strip", "title_" .. name, from, to, 0, 0, P.view().layout.sw, P.view().layout.sh)
    end
    local EARNED = "SOURCE,MIRROR,ORB,BOOSTER"
    title("6", 6, "", nil, { 0.6 })
    title("7", 7, "", nil, { 0.02, 0.14, 0.26, 0.38, 0.50, 0.62, 0.74, 0.86, 0.98, 1.10, 1.22, 1.40, 1.80 })
    title("8", 8, EARNED, nil, { 0.6 })
    title("14", 14, EARNED, nil, { 0.02, 0.26, 0.38, 0.50, 0.62, 0.74, 0.90, 1.20 })
    title("22", 22, EARNED .. ",PRISM", "1;8,8,ORB,E;5,8,SOURCE,RE;8,11,SOURCE,BN;12,8,MIRROR,NW", { 0.02, 0.26, 0.38, 0.50, 0.62, 0.74, 0.90, 1.20 })
end

-- The circle of the levels: as it comes up, turned by a finger, let go of with a flick, a tap on another level and on one
-- that is closed. $env:CALM = 1 for reduced motion
function S.dial(P)
    P.knowsAll(); P.Save.set("reduce_motion", os.getenv("CALM") and 1 or 0)
    solved(P, 25); P.open("level:" .. P.Levels.LIST[26].id); P.wait(30)
    local s, view = P.scene(), P.view()
    local c = view.layout.dial
    local function strip(name, from, to) print("strip", name, from, to, 0, 56, view.layout.sw, 560) end
    s:_goto("levels"); view = P.view()
    local from, to
    for _, n in ipairs({ 1, 3, 3, 3, 4, 8 }) do to = P.shot(n); from = from or to end
    strip("open", from, to); from = nil
    P.check(view.dial.pick == 26 and math.abs(view.dial.at - 6) < 0.05, "it comes up with the level of the player")
    -- A finger goes a third of the way around
    local a0 = math.rad(100)
    local function at(a) return c.x + math.cos(a) * c.r, c.y + math.sin(a) * c.r end
    P.down(at(a0)); P.wait(2)
    for i = 1, 5 do
        for k = 1, 5 do local x, y = at(a0 + math.rad(22) * (i - 1 + k / 5)); s:touchmoved(1, x, y); P.wait() end
        to = P.shot(0); from = from or to
    end
    P.wait(12); s:touchreleased(1, at(a0 + math.rad(110))); to = P.shot(2); to = P.shot(30); strip("turn", from, to); from = nil
    P.check(view.dial.pick == 23, "three levels back: " .. view.dial.pick)
    P.down(at(a0)); for i = 1, 6 do s:touchmoved(1, at(a0 - math.rad(9) * i)); P.wait() end; s:touchreleased(1, at(a0 - math.rad(54)))
    for _, n in ipairs({ 0, 3, 3, 4, 6, 30 }) do to = P.shot(n); from = from or to end
    strip("flick", from, to); from = nil
    P.check(view.dial.pick > 25 or os.getenv("CALM") ~= nil and view.dial.pick == 25, "a flick goes on: " .. view.dial.pick)
    P.tap(ring(P, 2)); for _, n in ipairs({ 0, 2, 2, 30 }) do to = P.shot(n); from = from or to end
    strip("tap", from, to); from = nil; P.check(view.dial.pick == 22 and view.screen == "levels", "a tap turns it there")
    P.tap(ring(P, 9)); to = P.shot(6); from = to; to = P.shot(30); strip("closed", from, to)
    P.check(view.dial.pick == 29 and view.dial.mini == nil and view.lock ~= nil, "a closed one: the lock, and what is missing")
    toRing(P, 7); toRing(P, 7); P.check(not P.view().screen and P.view().level.number == 27, "a tap on the one at the arrow plays it")
    -- How long a notch takes: the slowest frame of ten turned past, with boards nobody has looked at yet
    s:_goto("levels"); P.wait(30); view = P.view()
    local update, draw, slow, sum, count = s.update, s.draw, 0, 0, 0
    local began
    s.update = function(self, dt) began = love.timer.getTime(); update(self, dt) end
    s.draw = function(self) draw(self); if not began then return end; local t = (love.timer.getTime() - began) * 1000; slow, sum, count = math.max(slow, t), sum + t, count + 1 end
    P.down(at(a0)); for i = 1, 60 do s:touchmoved(1, at(a0 + math.rad(6) * i)); P.wait() end; P.up(at(a0)); P.wait(20)
    s.update, s.draw = nil, nil
    print(("a turn past ten levels: %.2f ms a frame, the slowest %.2f"):format(sum / count, slow))
end

-- A piece of the board on its way into the bin, in a level and in the sandbox; one from the tray; and the hand that shows
-- it. $env:CALM = 1 for reduced motion
function S.bin(P)
    P.knowsAll(); solved(P, 12); P.Save.set("reduce_motion", os.getenv("CALM") and 1 or 0)
    for _, what in ipairs({ "level:enough", "mine" }) do
        P.open(what); P.wait(20)
        local s, x, y = P.scene(), what == "mine" and 7 or 3, what == "mine" and 9 or 3
        s:_place(x, y, "MIRROR", { orient = "NW" }); s.view.selected = nil; P.wait(10)
        local x0, y0 = P.cell(x, y)
        local dock = s.view.layout.dock.y
        P.down(x0, y0); P.wait(2); P.move(x0, y0, x0, y0 + 60, 8); local from = P.shot(1)
        P.move(x0, y0 + 60, 200, dock + 20, 12); P.shot(2); P.move(200, dock + 20, 195, dock + 66, 6); P.shot(8)
        P.up(195, dock + 66); local to
        for _ = 1, 4 do to = P.shot(1) end
        to = P.shot(10); P.check(not s.grid:get(x, y), "it is off the board")
        print("strip", "bin_" .. what:sub(1, 4), from, to)
        local tx, ty = P.button("tray", 1)
        P.down(tx, ty); P.wait(2); P.move(tx, ty, tx, ty - 90, 8); P.shot(3); P.up(tx, ty - 90); P.wait(20)
    end
    P.open("level:enough"); P.Levels.solve(P.scene().level, P.scene().grid); P.scene():_place(6, 2, "MIRROR", P.scene().view.configs.MIRROR)
    P.scene().view.selected = nil; P.scene().goals.update = function() return false end; P.wait(20)
    for _ = 1, 3 do P.press("hint") end
    for _ = 1, 400 do if P.view().hand and P.view().hand.bin then break end P.wait() end
    P.shot(1); P.shot(50); P.shot(20); P.shot(20)
end

-- The sandbox as it is seen the first time, empty and with something on it, and after it was left zoomed in
function S.camera(P)
    P.knowsAll(); solved(P, 31)
    P.Save.set("camera", ""); P.Save.set("board", ""); P.open("mine"); P.shot(30)
    P.Save.set("camera", ""); P.Save.set("board", "1;4,4,SOURCE,RE;7,4,ORB,E;7,6,SOURCE,BN;10,4,PRISM,WNES"); P.open("mine"); P.shot(30)
    P.scene().cam:zoomAt(200, 300, 66, 0.01); P.wait(5); P.press("home"); P.shot(80); P.press("resume"); P.shot(10); P.press("home"); P.press("back"); P.press("other"); P.shot(10)
    P.scene():doubleTap(200, 400); P.shot(30)
end

-- The bar at its size, and its signs large. $env:PLAY_SCALE = 2 for the pixels of a phone
function S.signs(P)
    P.knowsAll(); solved(P, 3)
    P.open("level:" .. P.Levels.LIST[4].id); P.wait(30); P.shot(20)
    P.scene():_place(1, 1, "MIRROR", { orient = "NW" }); P.scene().view.selected = nil; P.shot(20)
    P.press("hint"); P.shot(20); P.tap(P.cell(3, 9)); P.press("reset"); P.shot(20)
    local W, Style = require "game.widgets", require "game.style"
    P.scene().draw = function()
        love.graphics.push("all"); love.graphics.setLineStyle("smooth"); love.graphics.clear(Style.bg); Style.beginFrame()
        for i, k in ipairs({ 1, 2, 4 }) do
            for j = 1, 4 do
                love.graphics.push(); love.graphics.translate(70 * j + 10, ({ 40, 100, 200 })[i]); love.graphics.scale(k)
                if j == 1 then W.bulb(0, 0, Style.glyph) elseif j == 2 then W.bulb(0, 0, Style.glyph, true)
                elseif j == 3 then W.reload(0, 0, Style.glyph) else W.can(0, 0, Style.glyph) end
                love.graphics.pop()
            end
        end
        love.graphics.pop()
    end
    P.shot(3)
end

-- Every level as it comes. S.boards1 to S.boards5: by chapter
for chapter = 1, 5 do
    S["boards" .. chapter] = function(P)
        P.knowsAll()
        for i, level in ipairs(P.Levels.LIST) do
            if P.Levels.chapterOf(i) == chapter then P.open("level:" .. level.id); P.shot(90) end
        end
    end
end

-- The snippets by themselves, for a look and for the strips: one row for each, before, while and after its acts.
-- MOMENTS: for those that change by themselves. $env:ONLY = "bend,swap" for some of them. $env:TIMES = "0.5,1.3" for other moments than these
local MOMENTS = {
    circle = { 0.7, 1.31, 1.9, 2.4, 2.85, 3.3, 3.8 }, chain = { 0.7, 1.31, 1.75, 3.3 }, wash = { 0.7, 1.31, 1.75, 3.1 },
    memory = { 0.7, 1.31, 2.7, 3.26, 5.0 },
}
function S.snippets(P)
    local Snippets, Style, Renderer = require "game.snippets", require "game.style", require "game.renderer"
    P.open("level:first")
    local s, names, only = P.scene(), {}, os.getenv("ONLY")
    for name in pairs(Snippets.LIST) do if not only or ("," .. only .. ","):find("," .. name .. ",") then names[#names + 1] = name end end
    table.sort(names)
    local player, back
    s.draw = function()
        love.graphics.push("all"); love.graphics.origin(); love.graphics.scale(P.SCALE); love.graphics.setLineStyle("smooth")
        love.graphics.clear(Style.bg)
        Style.beginFrame()
        if player then player:draw({ calm = os.getenv("CALM") ~= nil }, { x = 8, y = 4, w = love.graphics.getWidth() / P.SCALE - 16, h = 140 }) end
        love.graphics.pop()
    end
    s.update = function() if player and not back then player:update(1 / 60) end end
    for _, name in ipairs(names) do
        player = Snippets.new(name)
        local acts, times = player.acts, {}
        if os.getenv("TIMES") then for t in os.getenv("TIMES"):gmatch("[%d.]+") do times[#times + 1] = tonumber(t) end
        else
            times[1] = 0.7
            for i, act in ipairs(acts) do
                times[#times + 1] = act.done - 0.24
                times[#times + 1] = (acts[i + 1] and acts[i + 1].t or acts.length) - 0.3
            end
        end
        if not os.getenv("TIMES") and MOMENTS[name] then times = MOMENTS[name] end
        local from, to
        for _, t in ipairs(times) do
            while player.t < t do P.wait() end
            back = true; to = P.shot(1); back = false
            from = from or to
        end
        print("strip", name, from, to, ("%.1f s"):format(acts.length))
    end
end

-- The ladder of hints in the game: the machine, the way back, the square, the piece. $env:ONLY = "loop,mix"
function S.ladder(P)
    P.knowsAll(); P.Save.set("reduce_motion", os.getenv("CALM") and 1 or 0)
    for id in (os.getenv("ONLY") or "loop,welcome,g_orange,g_remember,stack,heartbeat"):gmatch("[%w_]+") do
        P.open("level:" .. id); P.wait(60)
        for i = 1, P.Levels.chapterOf(P.Levels.number(P.Levels.get(id))) == 1 and 4 or 3 do P.press("hint"); P.shot(i == 1 and 30 or 60) end
    end
end
-- Only the way back from the rings, on the boards of $env:ONLY, as it runs out
function S.ways(P)
    P.knowsAll(); P.Save.set("reduce_motion", os.getenv("CALM") and 1 or 0)
    for id in (os.getenv("ONLY") or "loop,crossroads"):gmatch("[%w_]+") do
        P.open("level:" .. id); local from = P.shot(60); 
        P.view().level.ways = require("game.snippets").ways(P.scene().level, P.scene().grid, P.view().time)
        local to
        for _, frames in ipairs(id == "crossroads" and { 14, 68, 126, 126 } or { 14, 60 }) do to = P.shot(frames) end
        print("strip", "way_" .. id, from, to, 0, 56, 375, 463)
    end
end

-- A phone gets up
function S.phone(P)
    local Snippets, Style, t = require "game.snippets", require "game.style", 0
    P.scene().draw = function()
        love.graphics.clear(Style.bg); love.graphics.setLineStyle("smooth")
        Snippets.drawPhone(187, 200, t)
    end
    for _, at in ipairs({ 0.4, 0.85, 1.6 }) do t = at; P.shot(1) end
    print("strip", "phone", 1, 3, 87, 100, 200, 200)
end

-- What a hand shows on the board, one after the other. $env:ONLY = "mirror,room" for some, $env:CALM = 1 for reduced motion
local LOOKS = { once = { 0.02, 0.62, 1.04 }, tap = { 0.02, 0.62, 2.82 }, lift = { 0.02, 0.44, 0.95, 1.75 }, dots = { 0.10, 0.25, 0.60, 1.20 } }
function S.lessons(P)
    local Snippets, s, only, calm = require "game.snippets", P.scene(), os.getenv("ONLY"), os.getenv("CALM")
    local ALL = "place_MIRROR,place_ORB,place_PRISM,place_SOURCE,place_BOOSTER,place_WALL,place"
    local function open(id, known)
        P.Save.set("known", known); P.Save.set("reduce_motion", calm and 1 or 0)
        for _, level in ipairs(P.Levels.LIST) do P.Save.set("board_level_" .. level.id, "") end
        P.open("level:" .. id)
    end
    -- where: what of the screen to cut out for a strip, x, y, w, h; or a square of the board, with what is around it
    local function show(name, where, start)
        if only and not ("," .. only .. ","):find("," .. name .. ",") then return end
        local begin, g = Snippets.show, nil
        Snippets.show = function(...) g = begin(...); return g end
        start()
        for _ = 1, 900 do if g then break end P.wait() end
        P.check(g ~= nil, name)
        local from, to
        for _, t in ipairs(calm and { 0.5 } or g.kind == "tap" and #g.list == 1 and LOOKS.once or LOOKS[g.name] or LOOKS[g.kind]) do
            if name == "room" or name == "extra" then t = t + 2.8 end          -- the second time: the first one began while the bulb was tapped
            while P.view().time - g.since < t do P.wait() end
            to = P.shot(0); from = from or to
        end
        local x, y, w, h = where[1], where[2], where[3], where[4]
        if not w then
            local cx, cy = P.cell(x, y)
            w, h = 200, 200
            x, y = math.max(0, math.min(375 - w, cx - w / 2)), math.max(56, math.min(667 - h, cy - h / 2))
        end
        print("strip", name, from, to, x, y, w, h)
        Snippets.show = begin
    end
    local function piece(id, x, y, kind, config, selected, known)
        open(id, ALL .. "," .. known); s:_place(x, y, kind, config or s.view.configs[kind])
        s.view.selected = selected and { x = x, y = y } or nil
    end
    show("place", { 60, 350, 255, 317 }, function() open("sides", "nothing") end)
    show("armed", { 0, 56, 375, 611 }, function() open("sides", "nothing"); P.press("tray", 1) end)
    show("select", { 4, 2 }, function() piece("ember", 4, 2, "BOOSTER", nil, false, "") end)
    show("select_ORB", { 4, 5 }, function() piece("share", 4, 5, "ORB", nil, false, "") end)
    show("mirror", { 4, 5 }, function() piece("sides", 4, 5, "MIRROR", nil, true, "select") end)
    show("arrow_off", { 4, 5 }, function() piece("share", 4, 5, "ORB", nil, true, "select") end)
    show("arrow_on", { 4, 5 }, function() piece("share", 4, 5, "ORB", nil, true, "select,arrow_off") end)
    show("turn", { 4, 4 }, function() piece("behind", 4, 4, "PRISM", nil, true, "select") end)
    show("color", { 7, 6 }, function() piece("heartbeat", 7, 6, "SOURCE", nil, true, "select") end)
    show("flip", { 3, 4 }, function() piece("ember", 3, 4, "BOOSTER", nil, true, "select") end)
    show("fill", { 80, 130, 295, 230 }, function()
        piece("ember", 3, 4, "BOOSTER", { passFace = "W", feedFace = "S", exitFace = "E" }, false, "select,flip,mirror")
    end)
    local function hints(n) P.wait(20); for _ = 1, n do P.press("hint") end end
    show("room", { 80, 90, 295, 300 }, function() P.knowsAll(); open("g_orange", P.Save.get("known")); s:_place(4, 4, "MIRROR", s.view.configs.MIRROR); s.view.selected = nil; hints(3) end)
    show("extra", { 0, 56, 375, 611 }, function()
        P.knowsAll(); open("enough", P.Save.get("known")); P.Levels.solve(s.level, s.grid); s:_place(6, 2, "MIRROR", s.view.configs.MIRROR)
        s.view.selected = nil; s.goals.update = function() return false end; hints(3)
    end)
    show("lift", { 0, 100, 375, 567 }, function()
        P.knowsAll(); open("winner", P.Save.get("known")); P.Levels.solve(s.level, s.grid); s:_edited(); P.wait(60); hints(3); s:_place(2, 2, "WALL", {}); s.view.selected = nil
    end)
    if not only then                              -- right, and only has to run: no bulb
        P.knowsAll(); open("heartbeat", P.Save.get("known")); P.shot(30); P.Levels.solve(s.level, s.grid); s:_edited(); P.shot(60)
        P.check(not s.view.canHint, "no bulb while it runs")
    end
end

-- Rings that count flashes, for strips: heartbeat from the last piece until it is solved, and with one flash too few so
-- far; faster with flashes that come too slowly, and in time
function S.flashes(P)
    P.knowsAll()
    local s = P.scene()
    local function count() local n = 0; for _, ring in ipairs(s.goals.rings) do n = n + s.goals:count(ring) end return n end
    local function wait(what, ready) for _ = 1, 3600 do if ready() then return end P.wait() end P.check(false, what) end
    -- laid: puts the pieces there. moments: after how many flashes, or a function that says when
    local function strip(name, id, before, laid, moments, ...)
        P.Save.set("board_level_" .. id, ""); P.open("level:" .. id)
        local from, to = before and P.shot(200) or nil, nil
        if laid then laid(); s.view.selected = nil; to = P.shot(20); from = from or to end
        for i, m in ipairs(moments) do
            wait(name .. " " .. i, type(m) == "function" and m or function() return count() >= m end); to = P.shot(type(m) == "function" and 1 or 14); from = from or to
        end
        print("strip", name, from, to, ...)
    end
    local function last() P.Levels.solve(s.level, s.grid); s:_edited() end
    local function won() return s.view.won ~= nil and s.view.time - s.view.won.t > 0.3 end
    strip("beat", "heartbeat", true, last, { 1, 3, 5, won }, 0, 0, 375, 667)
    strip("beat_short", "heartbeat", true, last, { 1, 2, 4, 5 }, 0, 0, 375, 667)
    -- As the level comes; and with both ways made short
    local function age() local ring = s.goals.rings[1]; local t = s.goals.times[ring][s.goals:count(ring)]; return t and s.goals.clock - t or 0 end
    local function first() return s.goals.times[s.goals.rings[1]][1] or 0 end
    local one
    strip("slow", "faster", false, nil, { 1, function() return age() > 1.6 end,
        function() one = first(); return s.goals.clock - one > s.goals.rings[1].within - 0.12 end, function() return first() ~= one end, 1 }, 60, 90, 260, 300)
    strip("fast", "faster", false, last, { 1, function() return age() > 0.7 end, 2, won }, 60, 90, 260, 300)
end

-- The end of a chapter, moment by moment: with something next, with the last level of all, and with one that was left out
function S.finish(P)
    P.knowsAll()
    local s = P.scene()
    for _, n in ipairs({ 10, 50, 13 }) do
        local ids, level = {}, P.Levels.LIST[n]
        for i = 1, n == 10 and 10 or 50 do if i ~= n then ids[#ids + 1] = P.Levels.LIST[i].id end end
        P.Save.set("solved", table.concat(ids, ",")); P.Save.set("board_level_" .. level.id, ""); P.open("level:" .. level.id)
        P.Levels.solve(level, s.grid); s:_edited()
        for _ = 1, 1800 do if s.view.won then break end P.wait() end
        local at, from, to = s.view.time, nil, nil
        for _, t in ipairs({ 0.05, 0.30, 0.50, 0.57, 0.62, 0.70 }) do
            while s.view.time - at < t - 0.02 do P.wait() end
            to = P.shot(0); from = from or to
        end
        P.check(s.view.won and s.view.won.chapter == P.Levels.chapterOf(n), "chapter of level " .. n .. " finished")
        print("strip", "finish_" .. n, from, to, 0, 0, 375, 667)
    end
end

-- A level is solved, 12 pictures each from the first light until all of it is home. $env:ONLY = "1,45" for some levels,
-- $env:CALM = 1 for reduced motion, $env:ANSWER = 2 for another answer than ours, $env:LAST = 1: it was the last of its chapter,
-- $env:TIMES = "0.5,1.3" for other moments, in shares of its length
function S.finale(P)
    P.knowsAll(); P.Save.set("reduce_motion", os.getenv("CALM") and 1 or 0)
    love.math.setRandomSeed(1)
    local Answers, s = require "game.answers", P.scene()
    for n in (os.getenv("ONLY") or "1,2,14,16,29,45,47,50"):gmatch("%d+") do
        n = tonumber(n)
        local level, ids = P.Levels.LIST[n], {}
        for i = 1, os.getenv("LAST") and math.max(n, n % 10 == 0 and n or n - n % 10 + 10) or n - 1 do if i ~= n then ids[#ids + 1] = P.Levels.LIST[i].id end end
        P.Save.set("solved", table.concat(ids, ",")); P.Save.set("board_level_" .. level.id, ""); P.open("level:" .. level.id)
        steps(P)
        for _, p in ipairs(Answers.pieces(level, Answers.of(level)[tonumber(os.getenv("ANSWER") or 1)])) do s:_place(p.x, p.y, p.type, p.config) end
        local p = P.Levels.read(level).lift
        if p then P.wait(60); s:_place(p.x, p.y, p.type, {}); P.wait(80); s:_delete(p.x, p.y) end
        s.view.selected = nil
        for _ = 1, 2400 do if s.view.won then break end P.wait() end
        P.check(s.view.won ~= nil, "level " .. n)
        local score, at, times = s.view.won.score, s.view.won.t, {}
        if os.getenv("TIMES") then for t in os.getenv("TIMES"):gmatch("[%d.]+") do times[#times + 1] = tonumber(t) end
        else times = { 0.03, 0.12, 0.23, 0.34, 0.45, 0.56, 0.70, 0.82, 0.92, 1.0, 1.12, 1.6 } end
        local from, to
        for _, share in ipairs(times) do
            while s.view.time - at < share * score.length - 0.02 do P.wait() end
            to = P.shot(0); from = from or to
        end
        print("strip", "finale_" .. n, from, to, 0, 0, love.graphics.getWidth(), love.graphics.getHeight())
    end
end
-- The way on under a finger, frame by frame: pressed, slid off, pressed again, let go, and the next level
function S.press(P)
    P.knowsAll()
    local s = P.scene()
    for n in (os.getenv("ONLY") or "2,26"):gmatch("%d+") do
        solved(P, tonumber(n) - 1); P.open("level:" .. P.Levels.LIST[tonumber(n)].id)
        P.Levels.solve(s.level, s.grid); s:_edited()
        for _ = 1, 1800 do if P.view().won then break end P.wait() end
        P.wait(150); P.shot(0)
        local x, y = P.button("next")
        P.down(x, y); P.shot(0); P.shot(4); love.touchmoved(1, x, y - 160); P.shot(0); P.shot(2); P.up(x, y - 160); P.wait(20)
        P.down(x, y); P.wait(5); P.up(x, y)
        for _, frames in ipairs({ 0, 0, 0, 0, 1, 2, 8 }) do P.shot(frames) end
        P.check(P.view().level.number == tonumber(n) + 1, "the next level")
    end
end

-- The two levels that remember
function S.memory(P)
    P.knowsAll()
    for _, id in ipairs({ "winner", "awake" }) do
        P.open("level:" .. id); P.shot(80)
        local s = P.scene(); local p = P.Levels.read(s.level).lift
        P.Levels.solve(s.level, s.grid); s:_edited(); P.shot(60)
        P.place("WALL", p.x, p.y); P.shot(80); P.remove(p.x, p.y); P.shot(20)
        for _ = 1, 600 do if P.view().won then break end P.wait() end
        P.shot(90); P.check(P.view().won ~= nil, id .. " solved")
    end
end

-- What happens when a mirror is flipped, frame by frame
function S.flip(P)
    P.knowsAll()
    P.open("level:sides"); P.place("MIRROR", 4, 5); P.wait(60)
    P.down(P.cell(4, 5)); P.wait(2); P.up(P.cell(4, 5))
    for _ = 1, 9 do P.shot(1) end
end

-- First pictures after a touch, including another touch before the first has settled.
-- P.shot itself takes two frames. $env:CALM = 1 for reduced motion.
function S.motion(P)
    P.knowsAll(); P.Save.set("reduce_motion", os.getenv("CALM") and 1 or 0)
    local s = P.scene()
    local function series(name, x, y, waits)
        local first, last
        for _, frames in ipairs(waits) do last = P.shot(frames); first = first or last end
        print("strip", name, first, last, x, y)
    end
    for _, row in ipairs({ 4, 5 }) do
        P.Save.set("board_level_sides", ""); P.open("level:sides")
        P.place("MIRROR", 4, row); P.wait(20)
        local x, y = P.cell(4, row)
        P.down(x, y); P.shot(1); P.up(x, y); P.shot(1)
        P.down(x, y); P.up(x, y)
        series("flip" .. row, x, y, { 1, 0, 0, 3 })
    end
    for _, id in ipairs({ "mix", "loop" }) do
        P.open("level:" .. id)
        local slot
        for i, r in ipairs(P.view().layout.tray) do if r.type == "ORB" then slot = i end end
        local x, y = P.cell(4, 5)
        P.press("tray", slot); P.down(x, y); P.wait(3); P.up(x, y)
        series("marks_" .. id, x, y, { 1, 0, 0, 3 })
        local dock = P.view().layout.dock.y + 66
        P.down(x, y); P.wait(2); P.move(x, y, x, dock); P.wait(5); P.up(x, dock)
        P.shot(0)
        local tx, ty = P.button("tray", slot)
        P.down(tx, ty); P.shot(1); P.wait(); P.up(tx, ty)
        series("again_" .. id, tx, ty, { 1, 0, 0, 2 })
        P.check(P.view().armed == "ORB", "picked the Orb up again")
    end
    s:_goto("title"); P.wait(20); P.press("gear")
    local x, y = P.button("toggles", 1)
    P.down(x, y); P.shot(1); P.up(x, y); P.shot(1)
    P.down(x, y); P.up(x, y)
    series("reverse", x, y, { 1, 0, 0, 0 })
    local motion = #P.view().layout.toggles
    P.press("toggles", motion); P.press("toggles", motion)
    P.check(P.view().prefs.calm == (os.getenv("CALM") ~= nil), "motion switched twice")

    P.Save.set("endless_seed", 7)
    for _, n in ipairs({ 4, 10, #P.Levels.LIST, 0, 1 }) do
        solved(P, n == 0 and 9 or n - 1)
        if n == 0 then P.open("level:endless_easy")
        else
            local id = P.Levels.LIST[n].id
            P.Save.set("board_level_" .. id, ""); P.open("level:" .. id)
        end
        steps(P); P.Levels.solve(s.level, s.grid); s:_edited()
        for _ = 1, 1200 do if P.view().won then break end P.wait() end
        local win = assert(P.view().won, s.level.id)
        x, y = P.button("next")
        if n == 1 then
            P.down(x, y); P.shot(0); P.up(x, y)
            series("immediate", x, y, { 1, 5, 11 })
            P.check(not P.view().won and P.view().level.number == 2, "on to the next at once")
        else
            local start = math.floor(win.score.length * 60 + 0.5)
            print("home", n, win.score.length, start)
            series("catch" .. n, x, y, { start - 12, 6, 0, 0, 0, 1, 1, 3 })
            if win.last then P.shot(45) end
            if n == 0 then P.press("next"); P.check(s.level.endless and not P.view().won, "another endless puzzle") end
        end
    end
end

-- Levels with spare pieces: as they come, and solved in another way than ours. S.own1 to S.own5: by chapter
local function own(chapter)
    return function(P)
        P.knowsAll()
        local ways = require "spec.own_ways"
        for i, level in ipairs(P.Levels.LIST) do
            if ways[level.id] and P.Levels.chapterOf(i) == chapter then
                P.open("level:" .. level.id); P.shot(40)
                for _, p in ipairs(P.Levels.pieces(ways[level.id])) do P.scene():_place(p.x, p.y, p.type, p.config) end
                P.scene().view.selected = nil
                local lift = P.Levels.read(level).lift
                if lift then P.wait(60); P.scene():_place(lift.x, lift.y, lift.type, {}); P.wait(80); P.scene():_delete(lift.x, lift.y) end
                for _ = 1, 80 do if not P.view().won then P.wait(30) end end
                P.shot()
                P.check(P.view().won ~= nil, level.id .. " solved another way")
            end
        end
    end
end
for chapter = 1, 5 do S["own" .. chapter] = own(chapter) end

-- Beams that run into each other head-on
function S.collide(P)
    P.knowsAll()
    local Board, s = require "game.board", P.scene()
    local function show(board, x, y, cs, shapes)
        P.open("mine")
        for key in pairs(s.grid.cells) do s.grid.cells[key] = nil end
        Board.decode(board, s.grid); s:_edited()
        s.view.selected, s.view.prefs.shapes = nil, shapes
        if cs then
            local play = s.cam.play
            s.cam.cs, s.cam.x, s.cam.y = cs, play.x + play.w / 2 - (x - 0.5) * cs, play.y + play.h / 2 - (y - 0.5) * cs
        else s.cam:fit() end
        P.shot(40); P.shot(12)
    end
    -- Two strong; a weak one, from an Orb with three ways out; one with little left after
    -- another Orb; 1 and 2 cells; magenta against yellow, with a third beam across
    local rows = "1;5,3,SOURCE,RE;12,3,SOURCE,GW;"
        .. "5,5,SOURCE,RE;12,5,ORB,NSW;13,5,SOURCE,BW;"
        .. "5,8,SOURCE,GE;12,8,ORB,NSW;13,8,ORB,NSW;14,8,SOURCE,RW;"
        .. "5,11,SOURCE,RE;7,11,SOURCE,BW;9,11,SOURCE,GE;12,11,SOURCE,RW;"
        .. "4,14,SOURCE,RE;5,14,ORB,E;5,15,SOURCE,BN;12,14,ORB,W;13,14,SOURCE,RW;12,13,SOURCE,GS;8,16,SOURCE,GN"
    local mirrors = "1;5,4,SOURCE,RE;11,4,MIRROR,NE;11,12,MIRROR,NW;5,12,SOURCE,BE;5,8,SOURCE,GE;8,1,SOURCE,RS;8,16,SOURCE,GN"
    show(rows, 8.5, 6, 42); show(rows, 8.5, 12, 42); show(rows, 8.5, 6, 42, true)
    show(mirrors, 8.5, 8, 42); show(rows)
    s.view.prefs.shapes = false
end

-- What answers the hand and the light, frame by frame. $env:FEEL = "0", "0.55" or "calm" for a
-- comparison; $env:FEEL_PART = "hold" and so on for only one of them
local feel = {}
function S.feel(P)
    local how, part = os.getenv("FEEL") or "1", os.getenv("FEEL_PART")
    love.math.setRandomSeed(1)          -- the same sparks every time
    P.knowsAll()
    P.Save.set("effects", tonumber(how) or 1); P.Save.set("reduce_motion", how == "calm" and 1 or 0)
    for _, f in ipairs(feel) do
        if not part or part == f[1] then
            P.Save.set("board_level_sides", ""); P.Save.set("board_level_g_culprit", ""); P.Save.set("board_level_mix", ""); P.Save.set("board", "")       -- as nobody has touched it
            f[2](P)
        end
    end
end
-- n pictures, one for every frame of the game: a picture takes three, so time goes slower meanwhile
local function show(P, n)
    local s = P.scene()
    local update = s.update
    s.update = function(self, dt) update(self, dt / 3) end
    P.wait(2)
    for _ = 1, n do P.shot(1) end
    s.update = update
end

-- A square closes in on the piece
feel[#feel + 1] = { "hold", function(P)
    P.open("level:sides"); P.place("MIRROR", 4, 5)
    local x0, y0 = P.cell(4, 5)
    local x1, y1 = P.cell(3, 4)
    P.down(x0, y0); P.wait(2); P.move(x0, y0, x1, y1 + 44); P.wait(10)
    local x2 = P.cell(2, 4)
    P.scene():touchmoved(1, x2, y1 + 44); show(P, 6); P.wait(10); P.up(x2, y1 + 44)
end }

-- A piece let go over the dock
feel[#feel + 1] = { "gone", function(P)
    P.open("level:sides"); P.place("MIRROR", 4, 5)
    local x, y0 = P.cell(4, 5)
    local y1 = P.view().layout.dock.y + 80
    P.down(x, y0); P.wait(2); P.move(x, y0, x, y1); P.wait(12); P.shot(1)
    P.up(x, y1); show(P, 8)
end }

-- A ring accepts light, and then the level is solved
feel[#feel + 1] = { "ring", function(P)
    P.open("level:g_culprit"); P.place("MIRROR", 3, 3); P.place("MIRROR", 6, 3); P.tap(P.cell(6, 3)); P.wait(60)
    local s = P.scene()
    s:_rotate(3, 3); show(P, 24)
    s:_rotate(6, 3); P.wait(30); s:_rotate(6, 3)
    for _ = 1, 200 do if P.view().won then break end P.wait() end
    P.check(P.view().won ~= nil, "solved"); show(P, 30)
end }

-- Light lands on the back of a source, on its sides, and a mix on one near its own color
feel[#feel + 1] = { "source", function(P)
    P.open("mine")
    local s = P.scene()
    local function put(x, y, kind, config) s:_place(x, y, kind, config) end
    for i, c in ipairs({ { "B", "R", "E" }, { "G", "B", "N" }, { "R", "G", "S" }, { "G", "G", "E" } }) do
        local y = 5 + i * 2
        put(4, y, "SOURCE", { color = c[1], dir = "E" }); put(6, y, "WALL", {}); put(8, y, "SOURCE", { color = c[2], dir = c[3] })
    end
    s.grid:place(5, 11, { type = "ORB", config = { outputs = { "E" } } }); put(5, 12, "SOURCE", { color = "B", dir = "N" })
    s.view.selected = nil
    local x, y = P.cell(7, 10)
    s.cam:zoomAt(x, y, 60, 0.01); P.wait(60)
    for i = 7, 13, 2 do s.grid:remove(6, i) end
    s:_edited(); show(P, 16); P.wait(40); P.shot(1)
end }

-- What a piece in hand will do: right, next to it, in the dark, between two lights, and taken from its own beam
feel[#feel + 1] = { "guide", function(P)
    P.open("level:sides"); P.wait(20)
    local s, r = P.scene(), P.view().layout.tray[1]
    local x, y = r.x + r.w / 2, r.y + r.h / 2
    P.down(x, y); P.wait(2)
    for _, c in ipairs({ { 4, 5 }, { 3, 5 }, { 2, 3 } }) do
        local x1, y1 = P.cell(c[1], c[2]); P.move(x, y, x1, y1 + 44, 12); x, y = x1, y1 + 44; P.shot(8)
        local seen, n = s.view.foreseen, 0
        for _, d in ipairs({ "N", "E", "S", "W" }) do local b = seen.beams[c[1] .. "," .. c[2] .. "," .. d]; if b and b.r + b.g + b.b > 0.012 then n = n + 1 end end
        P.check(n == (c[2] == 5 and 2 or 0), "ways from " .. c[1] .. "," .. c[2])
    end
    local x1, y1 = P.cell(3, 5); P.move(x, y, x1, y1 + 44, 12); P.up(x1, y1 + 44); P.shot(12)
    x, y = P.cell(3, 5); x1, y1 = P.cell(5, 5); P.down(x, y); P.wait(2); P.move(x, y, x1, y1 + 44); P.shot(8); P.up(x1, y1 + 44); show(P, 6)
end }

-- Why a ring doesn't take the light: wrong side, another color, half of a mix, too weak; and enough
feel[#feel + 1] = { "why", function(P)
    local s = P.scene()
    local G, Y = { r = 0, g = 1, b = 0 }, { r = 1, g = 1, b = 0 }
    for _, shapes in ipairs({ false, true }) do
        P.open("mine"); s.grid:clear(); s.view.prefs.shapes, s.grid.holes = shapes, {}
        for i, c in ipairs({ { "G", "N", G }, { "R", "N", G }, { "R", "E", G }, { "R", "E", Y }, { "G", "E", G, 2 }, { "G", "E", G, 1.25 }, { "G", "E", G, 1 } }) do
            s.grid.holes[i] = { x = 5, y = 3 + i, entryDir = c[2], target = c[3], min = c[4] }
            s:_place(3, 3 + i, "SOURCE", { color = c[1], dir = "E" })
        end
        local play = s.cam.play
        s.view.selected, s.cam.cs, s.cam.x, s.cam.y = nil, 60, play.x + play.w / 2 - 4 * 60, play.y + play.h / 2 - 6.5 * 60; P.wait(40); P.shot(1)
    end
end }

-- A new mix in an Orb, and a new rainbow in a Prism
feel[#feel + 1] = { "orb", function(P)
    P.open("level:mix"); P.wait(60)
    P.scene():_place(4, 5, "ORB", { outputs = { "E" } }); show(P, 13)
end }
feel[#feel + 1] = { "prism", function(P)
    P.open("level:rainbow"); P.wait(60)
    P.scene():_place(5, 4, "PRISM", { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" }); show(P, 13)
end }

-- The last level of a chapter is solved: its ten rings
feel[#feel + 1] = { "chapter", function(P)
    local ids = {}
    for i = 1, 10 do if i ~= 2 then ids[#ids + 1] = P.Levels.LIST[i].id end end
    P.Save.set("solved", table.concat(ids, ","))
    P.open("level:mix"); P.place("ORB", 4, 5)
    for _ = 1, 200 do if P.view().won then break end P.wait() end
    P.check(P.view().won and P.view().won.chapter == 1, "chapter finished")
    P.wait(30); show(P, 14)
end }

-- The same on crowded boards: the last piece of the solution goes in, comes out and goes back
for _, id in ipairs({ "everything", "stairs" }) do
    feel[#feel + 1] = { id, function(P)
        P.open("level:" .. id)
        local s, level = P.scene(), P.Levels.get(id)
        P.Levels.solve(level, s.grid)
        local first
        for _, p in ipairs(P.Levels.read(level).solution) do if p.type == "ORB" or p.type == "PRISM" then first = p; break end end
        s.grid:remove(first.x, first.y); s:_edited(); P.wait(60)
        s:_place(first.x, first.y, first.type, first.config); show(P, 6)
        P.wait(id == "everything" and 72 or 360); show(P, 6)
        P.remove(first.x, first.y); P.shot(1)
    end }
end

return S

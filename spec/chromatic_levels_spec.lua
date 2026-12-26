-- Levels: every one can be solved and says so, and playing them works from first tap to last.

local saved = {
    renderer = package.loaded["game.chromatic.renderer"],
    scene    = package.loaded["game.scenes.chromatic_flow"],
    Settings = _G.Settings, SceneManager = _G.SceneManager, Foley = _G.Foley,
    w = _G.windowWidth, h = _G.windowHeight,
}
package.loaded["game.chromatic.renderer"] = { update = function() end, draw = function() end }
package.loaded["game.scenes.chromatic_flow"] = nil

local CF     = require "game.scenes.chromatic_flow"
local Levels = require "game.chromatic.level_book"
local Goals  = require "game.chromatic.goals"
local Grid   = require "game.chromatic.grid"
local Solver = require "game.chromatic.solver"
local Layout = require "game.chromatic.layout"

local Coach  = require "game.chromatic.coach"

local STEP = 1 / 30

local function board(level)
    local g = Grid.new()
    Levels.lay(level, g); Levels.fill(level, g)
    return g
end

-- Runs a board for some time. Returns when it was solved, or nil.
local function play(level, g, seconds)
    local goals, machine = Goals.new(g.holes, level.hold), Solver.compile(g:toLayout())
    for i = 1, seconds / STEP do
        machine:step(STEP)
        if goals:update(machine.beams, STEP, Levels.ready(level, g)) then return i * STEP end
    end
end

local function put(level, g)
    for key in pairs(g.cells) do g.cells[key] = nil end
    Levels.lay(level, g); Levels.solve(level, g)
end

describe("Levels", function()

    it("are 50, in chapters of equal size, with everything a player needs to read", function()
        assert.equal(50, #Levels.LIST); assert.equal(0, #Levels.LIST % #Levels.CHAPTERS)
        local ids, names = {}, {}
        for i, level in ipairs(Levels.LIST) do
            assert(not ids[level.id] and not names[level.name], level.id .. " is there twice")
            assert(level.id:match("^[%w_]+$"), "saving needs a plain id")
            ids[level.id], names[level.name] = true, true
            assert(#level.name <= 22, level.id .. ": name")
            assert(#level.goal > 10 and #level.goal <= 72, level.id .. ": goal is " .. #level.goal .. " long")
            assert(#level.hint > 20 and #level.hint <= 105, level.id .. ": hint is " .. #level.hint .. " long")
            assert(not level.tip or #level.tip <= 42, level.id .. ": tip")
            assert.equal(i, Levels.number(level)); assert.equal(level, Levels.get(level.id))
        end
    end)

    it("give a piece only once it is unlocked, and unlock all six, one at a time", function()
        local open, n = {}, 0
        for _, level in ipairs(Levels.LIST) do
            local l = Levels.read(level)
            if level.unlock then
                assert(not open[level.unlock] and l.give[level.unlock], level.id)
                assert(Levels.DEMOS[level.unlock], "no card for " .. level.unlock)
                open[level.unlock], n = true, n + 1
            end
            for kind, count in pairs(l.give) do assert(count > 0 and open[kind], level.id .. " gives a locked " .. kind) end
            assert(#l.rings > 0 and l.w <= 10 and l.h <= 13, level.id)
        end
        assert.equal(#Layout.TRAY_TYPES, n)
    end)

    for _, level in ipairs(Levels.LIST) do
        it(level.name .. ": not solved yet, and the solution solves it", function()
            assert.is_nil(play(level, board(level), 30))
            local g = board(level)
            put(level, g)
            for kind, left in pairs(Levels.left(level, g)) do assert(left == 0, "the solution leaves over a " .. kind) end
            if level.tidy then
                assert.is_nil(play(level, g, 5))
                for _, p in ipairs(Levels.read(level).solution) do g:remove(p.x, p.y) end
            end
            local t = play(level, g, 60)
            assert(t, "the solution doesn't work")
            assert(t < 32, "takes " .. t .. " seconds")
        end)

        it(level.name .. ": every piece of the solution is needed", function()
            if level.tidy then return end
            for _, p in ipairs(Levels.read(level).solution) do
                local g = board(level)
                put(level, g); g:remove(p.x, p.y)
                assert(not play(level, g, 30), "works without the " .. p.type .. " at " .. p.x .. "," .. p.y)
            end
        end)
    end

    it("use a Prism only to split light, with at least two of its colors needed", function()
        local found = 0
        for _, level in ipairs(Levels.LIST) do
            local g = board(level)
            put(level, g)
            for key, cell in pairs(g.cells) do
                if cell.type == "PRISM" then
                    found = found + 1
                    local c, used = cell.config, 0
                    for _, side in ipairs({ "outputR", "outputG", "outputB" }) do
                        local was = c[side]
                        c[side] = c.inputFace                  -- sent back to where it came from, so it is lost
                        if not play(level, g, 40) then used = used + 1 end
                        c[side] = was
                    end
                    assert(used >= 2, level.name .. " needs only " .. used .. " color of the Prism at " .. key)
                end
            end
        end
        assert(found >= 11)
    end)

    it("three unsolved ones are always open", function()
        local solved = {}
        local function open() local n = 0; for i = 1, 50 do if Levels.isOpen(i, solved) then n = n + 1 end end; return n end
        assert.equal(3, open())
        solved.turns = true
        assert.is_true(Levels.isOpen(4, solved)); assert.is_false(Levels.isOpen(5, solved)); assert.equal(4, open())
        for _, level in ipairs(Levels.LIST) do solved[level.id] = true end
        assert.equal(50, open())
    end)
end)

describe("Goals", function()
    local function ring(t) t.x, t.y, t.entryDir, t.target = 1, 1, "E", { r = 1, g = 0, b = 0 }; return t end
    local ON, OFF = { ["1,1,E"] = { r = 1, g = 0, b = 0 } }, { ["1,1,E"] = { r = 0.02, g = 0, b = 0 } }
    local function run(goals, beams, seconds)
        local won = false
        for _ = 1, seconds / STEP do won = goals:update(beams, STEP) or won end
        return won
    end

    it("a steady ring must stay lit for a moment, and is won once", function()
        local g = Goals.new({ ring({}) })
        assert.is_false(run(g, ON, 1)); run(g, OFF, 0.1)
        assert.is_false(run(g, ON, 1)); assert.is_true(run(g, ON, 0.5))
        assert.is_false(run(g, ON, 5))
        g:reset(); assert.is_true(run(g, ON, 2))
    end)

    it("a flashing ring counts how often it lights up, and starts over after an edit", function()
        local r = ring({ flashes = 3 })
        local g = Goals.new({ r })
        run(g, ON, 1); assert.equal(0, g:count(r))        -- lit from the start is no flash
        for i = 1, 2 do run(g, OFF, 1); run(g, ON, 1); assert.equal(i, g:count(r)) end
        g:reset(); assert.equal(0, g:count(r))
        local won = false
        for _ = 1, 4 do won = run(g, OFF, 1) or won; won = run(g, ON, 1) or won end
        assert.is_true(won)
    end)

    it("a ring in a hurry is content once it had its flashes, even if the win comes later", function()
        local g = Goals.new({ ring({ flashes = 3, within = 7 }) })
        run(g, OFF, 1); run(g, ON, 0.1)
        run(g, OFF, 3); run(g, ON, 0.1)
        run(g, OFF, 3.5)                           -- the third flash comes just before time is up
        assert.is_true(run(g, ON, 1.5))
    end)

    it("a ring in a hurry forgets flashes that are too long ago", function()
        for gap, wins in pairs({ [1] = true, [4] = false }) do
            local g = Goals.new({ ring({ flashes = 3, within = 7 }) })
            local won = false
            for _ = 1, 8 do won = run(g, OFF, gap) or won; won = run(g, ON, gap) or won end
            assert.equal(wins, won)
        end
    end)

    it("says what is wrong with a color", function()
        local yellow, red = { r = 1, g = 1, b = 0 }, { r = 1, g = 0, b = 0 }
        assert.equal("more green", Goals.advice({ r = 1, g = 0, b = 0 }, yellow))
        assert.equal("more red", Goals.advice({ r = 0.2, g = 1, b = 0 }, yellow))
        assert.equal("no blue", Goals.advice({ r = 1, g = 1, b = 1 }, yellow))
        assert.equal("no green", Goals.advice({ r = 0, g = 1, b = 0 }, red))
        assert.equal("Needs bright yellow light from the left", Goals.describe({ target = yellow, entryDir = "E", min = 2 }))
    end)
end)

-- ── Playing ──────────────────────────────────────────────────────────────────

local settings, sounds
local function load()
    local s = setmetatable({}, { __index = CF })
    s:load()
    return s
end
local function new_scene(open)
    settings, sounds = { cf_open = open }, {}
    _G.windowWidth, _G.windowHeight = 390, 766
    _G.Settings = { get = function(k) return settings[k] end, set = function(k, v) settings[k] = v end }
    _G.SceneManager = { pop = function() end }
    _G.Foley = { play = function(n) sounds[#sounds + 1] = n end }
    return load()
end
local function frames(s, seconds) for _ = 1, seconds * 60 do s:update(1 / 60) end end
local function tap(s, x, y) s:touchpressed(1, x, y); s:touchreleased(1, x, y) end
local function centre(r) return r.x + r.w / 2, r.y + r.h / 2 end
local function press(s, list, id)
    for _, r in ipairs(list) do if r.id == id then return tap(s, centre(r)) end end
    error("no button " .. id)
end
local function tapCell(s, x, y) tap(s, s.cam:cellCentre(x, y)); frames(s, 0.5) end
local function close(s)
    for _ = 1, 9 do
        if s.view.paused ~= "card" then return end
        frames(s, 0.2); tap(s, centre(s.view.layout.cardClose))
    end
    error("the cards never end")
end
local function place(s, kind, x, y) press(s, s.view.layout.tray, "tray_" .. kind); tapCell(s, x, y) end
local function cells(s) local n = 0; for _ in pairs(s.grid.cells) do n = n + 1 end; return n end
local function inspector(s, id)
    local cell = s:_selectedPiece()
    press(s, Layout.inspectorButtons(s.view.layout, cell.type), id)
end

describe("The level list", function()
    it("never overlaps, however small the screen", function()
        for _, h in ipairs({ 480, 548, 568, 647, 766 }) do
            local list = Layout.compute(320, h, 7, 9, { "MIRROR" }).levelsList
            for i = 6, #list do
                local above = list[i - 5]
                if i <= 50 then assert(list[i].y >= above.y + above.h + 1, h .. ": row above " .. list[i].id) end
            end
            assert(list[51].y >= list[50].y + list[50].h, h .. ": the buttons below")
        end
    end)
end)

describe("Playing levels", function()

    it("someone new starts at level 1, sees the Mirror's card once, solves it and goes on", function()
        local s = new_scene()
        assert.equal("first", s.level.id); assert.equal("card", s.view.paused); assert.equal("MIRROR", s.view.card)
        assert.equal(1, #s.view.layout.tray)
        frames(s, 0.5); assert(s.view.demo.time > 0.4)
        close(s); assert.is_nil(s.view.paused)
        place(s, "MIRROR", 4, 6)
        assert.equal(0, s.view.level.left.MIRROR); assert.is_nil(s.view.armed)
        frames(s, 0.4); assert.is_nil(s.view.won)
        frames(s, 1); assert.is_not_nil(s.view.won); assert.equal("first", settings.cf_solved)
        assert.equal("success", sounds[#sounds])
        press(s, s.view.layout.won, "next")
        assert.equal("turns", s.level.id); assert.is_nil(s.view.paused); assert.is_nil(s.view.won)
        -- Back to the first one: it is as it was left, and there is no fanfare again
        s:_open("level:first"); sounds = {}
        frames(s, 2)
        assert.is_not_nil(s.view.won); assert.is_true(s.view.won.quiet); assert.equal(0, #sounds)
    end)

    it("a level's own pieces can be looked at, but not moved, turned or deleted", function()
        local s = new_scene("level:first"); close(s)
        tapCell(s, 1, 6)
        assert.equal(1, s.view.selected.x)
        tapCell(s, 1, 6); assert.equal("E", s.grid:get(1, 6).config.dir)
        for _, r in ipairs(Layout.inspectorButtons(s.view.layout, "SOURCE")) do tap(s, centre(r)) end
        assert.same({ color = "R", dir = "E" }, s.grid:get(1, 6).config)
        local x, y = s.cam:cellCentre(1, 6)
        s:touchpressed(1, x, y); s:touchmoved(1, x + 60, y - 60); assert.is_nil(s.view.drag); s:touchreleased(1, x + 60, y - 60)
        assert.equal(1, cells(s))
    end)

    it("the tray runs out, and gets a piece back when it is deleted", function()
        local s = new_scene("level:first"); close(s)
        place(s, "MIRROR", 2, 2)
        s.view.selected = nil
        local x, y = centre(s.view.layout.tray[1])
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 200); assert.is_nil(s.view.drag); s:touchreleased(1, x, y - 200)
        tap(s, x, y); assert.is_nil(s.view.armed); assert.equal(2, cells(s))
        tapCell(s, 2, 2); inspector(s, "delete")
        assert.equal(1, s.view.level.left.MIRROR)
    end)

    it("tapping a ring says what it needs", function()
        local s = new_scene("level:first"); close(s)
        tapCell(s, 4, 2)
        assert.equal("Needs red light from below", s.view.note.text)
    end)

    it("hints: words first, then one piece at a time, and following them solves any level", function()
        for _, level in ipairs(Levels.LIST) do
            local s = new_scene("level:" .. level.id); close(s)
            if level.start then for key in pairs(s.grid.cells) do if not s.view.level.fixed[key] then s.grid.cells[key] = nil end end; s:_edited() end
            frames(s, 0.1)
            local function hint() tap(s, centre(s.view.layout.hint)) end
            hint()
            assert.equal(level.hint, s.view.level.text); assert.equal(0, #s.view.level.shown)
            local needed = #Levels.read(level).solution
            for i = 1, needed do
                hint(); hint()                             -- asking again shows nothing new until it is placed
                assert.equal(i, #s.view.level.shown)
                local p = s.view.level.shown[i]
                assert.is_false(p.done)
                assert(s.view.level.text:find("^Put a"), s.view.level.text)
                s:_place(p.x, p.y, p.type, p.config)
                assert.is_true(p.done)
                frames(s, 0.1)
            end
            if level.tidy then
                assert(s.view.level.text:find("back to the tray"))
                frames(s, 6)
                assert.is_nil(s.view.won)
                local p = s.view.level.shown[1]
                s:_delete(p.x, p.y)
                assert.equal(level.after, s.view.level.text)      -- and not "put it back"
            end
            for _ = 1, 35 do if not s.view.won then frames(s, 1) end end
            assert(s.view.won, level.id .. " isn't solved")
        end
    end)

    it("a hint about a piece that is there but set wrong says so", function()
        local s = new_scene("level:share"); close(s)
        frames(s, 0.1)
        place(s, "ORB", 4, 5); s.view.selected = nil
        tap(s, centre(s.view.layout.hint)); tap(s, centre(s.view.layout.hint))
        assert(s.view.level.text:find("arrows"), s.view.level.text)
        assert.is_false(s.view.level.shown[1].done)
        s:_configure(4, 5, { outputs = { "S", "N" } })
        assert.is_true(s.view.level.shown[1].done)
    end)

    it("a card comes up the first time a piece is met, in whatever order levels are played", function()
        settings = nil
        local s = new_scene("level:white")
        local met = {}
        while s.view.paused == "card" do met[#met + 1] = s.view.card; frames(s, 0.2); tap(s, centre(s.view.layout.cardClose)) end
        assert.same({ "MIRROR", "ORB" }, met)
        s:_open("level:share"); assert.is_nil(s.view.paused)
        s:_open("level:heartbeat"); met = {}
        while s.view.paused == "card" do met[#met + 1] = s.view.card; frames(s, 0.2); tap(s, centre(s.view.layout.cardClose)) end
        assert.same({ "BOOSTER", "FLASH" }, met)
    end)

    it("the machine on the card about flashing really flashes", function()
        local g = Grid.new(); Levels.lay(Levels.DEMOS.FLASH, g)
        local goals, machine = Goals.new(g.holes), Solver.compile(g:toLayout())
        for _ = 1, 30 / STEP do machine:step(STEP); goals:update(machine.beams, STEP) end
        assert.equal(3, goals:count(g.holes[1]))
    end)

    it("holding a piece doesn't stop the clock, so a slow machine stays too slow", function()
        local s = new_scene("level:faster"); close(s)
        local ring = s.grid.holes[1]
        local x, y = s.cam:cellCentre(1, 4)
        for _ = 1, 12 do
            s:touchpressed(1, x, y); s:touchmoved(1, x + 30, y); frames(s, 2.5)
            s:touchmoved(1, x + 1, y); s:gestureCancel(); s.gestures:cancel()
            frames(s, 1)
        end
        assert(s.goals.clock > 40, "the clock stood still"); assert.is_nil(s.view.won)
        assert(s.goals:count(ring) < 4)
    end)

    it("winning with a finger on a button lets go of it", function()
        local s = new_scene("level:first"); close(s)
        place(s, "MIRROR", 4, 6); s.view.selected = nil
        local x, y = centre(s.view.layout.hint)
        s:touchpressed(1, x, y); assert.equal("hint", s.view.pressed)
        frames(s, 2); assert.is_not_nil(s.view.won)
        s:touchreleased(1, x, y)
        assert.is_nil(s.view.pressed); assert.equal(0, s.view.level.asked)
    end)

    it("the edge of the hint button belongs to it, and tapping a fixed piece twice doesn't zoom", function()
        local s = new_scene("level:first"); close(s)
        local r = s.view.layout.hint
        tap(s, r.x + 3, r.y + 30); assert.equal(1, s.view.level.asked); assert.is_nil(s.view.armed)
        local cs = s.cam.cs
        local x, y = s.cam:cellCentre(1, 6)
        tap(s, x, y); tap(s, x, y); frames(s, 1)
        assert.equal(cs, s.cam.cs); assert.is_not_nil(s.view.selected)
    end)

    it("work is kept per level, and Reset brings it back as it came", function()
        local s = new_scene("level:faster")
        assert.equal(0, s.view.level.left.SOURCE); assert.equal(8, cells(s))
        s:_delete(1, 4)
        assert.equal(1, s.view.level.left.SOURCE)
        s = load()
        assert.equal(1, s.view.level.left.SOURCE); assert.equal(7, cells(s))
        s:_open("mine"); assert.is_nil(s.level); assert.equal(0, cells(s)); assert.equal(6, #s.view.layout.tray)
        s:_open("level:faster"); assert.equal(7, cells(s))
        s:_clear(true); assert.equal(8, cells(s)); assert.equal(0, s.view.level.left.SOURCE)
        s = load(); assert.equal(8, cells(s))
    end)

    it("a saved board can't bring pieces a level doesn't give", function()
        settings = nil
        local s = new_scene("level:first")
        settings.cf_board_level_first = "1;1,6,SOURCE,BN;2,2,PRISM,WNES;3,3,MIRROR,NW;4,4,MIRROR,NW;9,9,MIRROR,NW;4,2,MIRROR,NW"
        s = load()
        assert.equal(2, cells(s)); assert.equal(0, s.view.level.left.MIRROR)
        assert.same({ color = "R", dir = "E" }, s.grid:get(1, 6).config)
    end)

    it("the list opens levels that are unlocked, and the sandbox", function()
        local s = new_scene("level:first"); close(s)
        tap(s, centre(s.view.layout.list)); assert.equal("levels", s.view.paused)
        press(s, s.view.layout.levelsList, "level_4"); assert.equal("first", s.level.id); assert.equal("levels", s.view.paused)
        press(s, s.view.layout.levelsList, "level_3"); assert.equal("sides", s.level.id); assert.is_nil(s.view.paused)
        tap(s, centre(s.view.layout.list)); press(s, s.view.layout.levelsList, "sandbox")
        press(s, s.view.layout.examplesList, "open_mine"); assert.is_nil(s.level)
        tap(s, centre(s.view.layout.list)); press(s, s.view.layout.examplesList, "levels")
        assert.equal("levels", s.view.paused)
        press(s, s.view.layout.levelsList, "resume"); assert.is_nil(s.view.paused)
    end)

    it("after the last level the list opens; before that, the next unsolved one", function()
        local s = new_scene("level:yours"); close(s)
        s.solved.yours = true
        assert.equal("first", s:_nextLevel().id)
        for _, level in ipairs(Levels.LIST) do s.solved[level.id] = true end
        s:_button("next"); assert.equal("levels", s.view.paused)
    end)

    it("a tap in the moment a panel appears presses nothing", function()
        local s = new_scene("level:first")
        tap(s, centre(s.view.layout.cardClose)); assert.equal("card", s.view.paused); close(s)
        place(s, "MIRROR", 4, 6)
        for _ = 1, 200 do if not s.view.won then s:update(1 / 60) end end
        press(s, s.view.layout.won, "next"); assert.equal("first", s.level.id)
        frames(s, 0.2); press(s, s.view.layout.won, "next"); assert.equal("turns", s.level.id)
    end)

    it("placing quickly, tapping and dragging mixed, never uses more pieces than there are", function()
        local s = new_scene("level:corner"); close(s)
        local x, y = centre(s.view.layout.tray[1])
        tap(s, x, y); tapCell(s, 2, 2); tapCell(s, 3, 2); tapCell(s, 5, 2)
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 60); s:update(1 / 60)
        local px, py = s.cam:cellCentre(6, 4)
        for _ = 1, 20 do s:touchmoved(1, px, py + 44); s:update(1 / 60) end
        s:touchreleased(1, px, py + 44)
        assert.equal(0, s.view.level.left.MIRROR); assert.is_nil(s.view.armed)
        tapCell(s, 2, 4); assert.equal(0, s.view.level.left.MIRROR)
    end)

    it("staying after a win brings the tray back, and an edit makes it winnable again", function()
        local s = new_scene("level:first"); close(s)
        place(s, "MIRROR", 4, 6); frames(s, 2)
        press(s, s.view.layout.won, "stay")
        assert.is_nil(s.view.won); frames(s, 3); assert.is_nil(s.view.won)
        tapCell(s, 4, 6); inspector(s, "rotate"); frames(s, 2); assert.is_nil(s.view.won)
        inspector(s, "rotate"); frames(s, 2); assert.is_not_nil(s.view.won)
    end)
end)

describe("The coach", function()
    local function says(s) return (Coach.next(s.view)) end
    local function points(s) local _, buttons = Coach.next(s.view); return buttons or {} end
    local function aims(s) local _, _, cell = Coach.next(s.view); return cell end

    it("walks through changing the arrows of an Orb, without giving the answer", function()
        local s = new_scene("level:share"); close(s); frames(s, 0.1)
        assert.equal("Drag the Orb into the beam", says(s)); assert.is_true(points(s).tray_ORB)
        place(s, "ORB", 4, 5)
        assert.equal("Tap your Orb to see its buttons", says(s)); assert.equal("4,5", aims(s))
        tapCell(s, 4, 5)
        assert.equal("Tap an arrow below to make it flat", says(s))
        local b = points(s); assert(b.out_N and b.out_E and not b.out_S and not b.out_W)
        inspector(s, "rotate"); assert.equal("Tap an arrow below to make it flat", says(s))
        inspector(s, "rotate"); inspector(s, "rotate"); inspector(s, "rotate")
        inspector(s, "out_E")
        assert.equal("Tap a flat side below to add an arrow", says(s))
        b = points(s); assert(not b.out_N and b.out_E and b.out_S and b.out_W)
        inspector(s, "out_S")
        assert.is_nil(says(s)); assert(s.view.note.text:find("flat sides"))
        frames(s, 2); assert.is_not_nil(s.view.won)
        -- Learned once is learned for good
        s = load(); s:_clear(true); assert.is_nil(says(s))
    end)

    it("explains why the side across changes too", function()
        local s = new_scene("level:share"); close(s)
        place(s, "ORB", 4, 5); tapCell(s, 4, 5)
        inspector(s, "out_N"); inspector(s, "out_E")
        assert(s.view.note.text:find("a way in and a way out"))
    end)

    it("teaches turning, the way back to the tray, colors and flipping where they are needed", function()
        local s = new_scene("level:first"); close(s)
        place(s, "MIRROR", 2, 6); assert.is_nil(says(s))          -- the first level needs no turning
        s:_open("level:turns"); assert.is_nil(says(s))
        place(s, "MIRROR", 4, 2); s.view.armed = nil
        assert.equal("Tap your Mirror to select it", says(s)); tapCell(s, 4, 2)
        assert.equal("Tap or drag a round arrow to turn it", says(s)); assert.is_true(points(s).turn)
        inspector(s, "rotate")
        assert.equal("Tap an empty square to see the tray", says(s)); tapCell(s, 2, 5); assert.is_nil(says(s))
        s:_open("level:yourlight"); close(s); s:_learn("place_PRISM")
        assert.equal("Drag a Light onto the board", says(s)); place(s, "SOURCE", 4, 7); tapCell(s, 4, 7)
        assert.is_true(points(s).color_B); inspector(s, "color_G"); assert.is_true(points(s).turn)
        inspector(s, "rotate"); assert.is_nil(says(s))
        s:_open("level:below"); close(s); place(s, "BOOSTER", 4, 3); tapCell(s, 4, 3)
        assert.is_true(points(s).flip); inspector(s, "flip"); assert.is_nil(points(s).flip)
    end)

    it("says when to take the Block off again", function()
        local s = new_scene("level:memory"); close(s)
        s:_place(5, 3, "WALL", {}); frames(s, 0.2)
        assert.is_nil(says(s))
        frames(s, 5)
        assert.equal("Drag your Block back to the tray", says(s)); assert.equal("5,3", aims(s))
        s:_delete(5, 3); frames(s, 0.1); assert.is_nil(says(s))
        frames(s, 5); assert.is_not_nil(s.view.won)
    end)

    it("shows which Lights can be moved", function()
        local s = new_scene("level:faster"); close(s); frames(s, 0.1)
        assert(says(s):find("can move")); assert.equal("SOURCE", s.grid.cells[aims(s)].type)
        s:_move({ x = 1, y = 4 }, { x = 3, y = 4 }); assert.is_nil(says(s))
    end)

    it("never says more than fits on a line, and only in levels", function()
        local s = new_scene("mine"); assert.is_nil(says(s))
        local f = assert(io.open("game/chromatic/coach.lua")); local src = f:read("*a"); f:close()
        for text in src:gmatch('"(%u%l*[^"]- [^"]-)"') do assert(#text <= 42, text) end
    end)
end)

package.loaded["game.chromatic.renderer"] = saved.renderer
package.loaded["game.scenes.chromatic_flow"] = saved.scene
_G.Settings, _G.SceneManager, _G.Foley = saved.Settings, saved.SceneManager, saved.Foley
_G.windowWidth, _G.windowHeight = saved.w, saved.h
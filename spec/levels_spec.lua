-- Levels: every one can be solved and says so, and playing them works from first tap to last.

local saved = {
    renderer = package.loaded["game.renderer"],
    scene    = package.loaded["game.scene"],
}
package.loaded["game.renderer"] = { update = function() end, draw = function() end }
package.loaded["game.scene"] = nil

local CF     = require "game.scene"
local Levels = require "game.level_book"
local Goals  = require "game.goals"
local Grid   = require "game.grid"
local Solver = require "game.solver"
local Layout = require "game.layout"
local Save   = require "game.save"
local Screen = require "game.screen"
local Sounds = require "game.sounds"

local Coach  = require "game.coach"

local STEP = 1 / 30

local function board(level)
    local g = Grid.new()
    Levels.lay(level, g); Levels.fill(level, g)
    return g
end

-- Runs a board for some time. Returns when it was solved, or nil. goals: what was reached before
local function play(level, g, seconds, goals)
    local machine = Solver.compile(g:toLayout())
    if goals then goals:reset() else goals = Goals.new(g.holes, level.hold) end
    for i = 1, seconds / STEP do
        machine:step(STEP)
        if goals:update(machine.beams, STEP) then return i * STEP end
    end
end

local function put(level, g)
    for key in pairs(g.cells) do g.cells[key] = nil end
    Levels.lay(level, g); Levels.solve(level, g)
end

describe("Levels", function()

    it("are 50, in chapters of equal size, and every one has something to discover", function()
        assert.equal(50, #Levels.LIST); assert.equal(10, Levels.PER_CHAPTER)
        local ids, names, lessons = {}, {}, {}
        for i, level in ipairs(Levels.LIST) do
            assert(not ids[level.id] and not names[level.name] and not lessons[level.learn], level.id .. " is there twice")
            assert(level.id:match("^[%w_]+$"), "saving needs a plain id")
            ids[level.id], names[level.name], lessons[level.learn] = true, true, true
            assert(#level.learn > 15, level.id .. " has nothing to learn")
            assert(not level.goal and not level.tip, "the board says what it wants")
            for line in level.hint:gmatch("[^\n]+") do assert(#line <= 45, level.id .. ": a hint is one short line") end
            assert(level.hint:sub(-1) == "?", level.id .. ": a first hint is a question")
            if level.steps then assert.equal(math.max(1, #level.steps), #Levels.read(level).solution) end
            assert.equal(i, Levels.number(level)); assert.equal(level, Levels.get(level.id))
        end
    end)

    it("bring in one new piece at a time", function()
        local met, n = {}, 0
        for _, level in ipairs(Levels.LIST) do
            local l, new = Levels.read(level), 0
            for kind, count in pairs(l.give) do
                assert(count > 0)
                if not met[kind] then met[kind], n, new = true, n + 1, new + 1 end
            end
            assert(new <= 1, level.id .. " brings " .. new .. " new pieces")
            assert(#l.rings > 0 and l.w <= 11 and l.h <= 13, level.id)
        end
        assert.equal(#Layout.TRAY_TYPES, n)
    end)

    for _, level in ipairs(Levels.LIST) do
        it(level.name .. ": not solved yet, and the solution solves it", function()
            assert.is_nil(play(level, board(level), 30))
            if level.steps then return end
            local g = board(level)
            put(level, g)
            for kind, left in pairs(Levels.left(level, g)) do assert.equal(level.spare and level.spare[kind] or 0, left) end
            local t = play(level, g, 60)
            assert(t, "the solution doesn't work")
            assert(t < 32, "takes " .. t .. " seconds")
        end)

        it(level.name .. ": every piece of the solution is needed", function()
            if level.steps then return end
            for _, p in ipairs(Levels.read(level).solution) do
                local g = board(level)
                put(level, g); g:remove(p.x, p.y)
                assert(not play(level, g, 30), "works without the " .. p.type .. " at " .. p.x .. "," .. p.y)
            end
        end)
    end

    -- In these, a Block changes what the board remembers. The board itself has to see to it that
    -- the Block can't stay, and nothing but the right squares may do
    for _, level in ipairs(Levels.LIST) do
        if level.steps then
            it(level.name .. ": is solved by taking the Block off again, and only from the right squares", function()
                local l = Levels.read(level)
                local g, goals = board(level), Goals.new(Levels.read(level).rings, level.hold)
                assert.is_nil(play(level, g, 8, goals))
                for i, p in ipairs(l.solution) do
                    assert.equal(p, Levels.step(level, goals))
                    g:place(p.x, p.y, { type = p.type, config = {} }); assert.is_nil(play(level, g, 9, goals))
                    assert.equal(i, math.max(1, goals:count(l.rings[1])))            -- nothing happens while it is there
                    g:remove(p.x, p.y)
                    local t = play(level, g, 30, goals)
                    assert.equal(i == #l.solution, t ~= nil)
                end
                for y = 1, l.h do for x = 1, l.w do
                    local first = l.solution[1]
                    if (x ~= first.x or y ~= first.y) and not g:get(x, y) and not g:getHole(x, y) then
                        local other = board(level)
                        goals = Goals.new(other.holes, level.hold)
                        play(level, other, 6, goals)
                        other:place(x, y, { type = "WALL", config = {} }); assert.is_nil(play(level, other, 9, goals))
                        other:remove(x, y); assert.is_nil(play(level, other, 9, goals))
                        assert(goals:count(l.rings[1]) <= 1, "a Block at " .. x .. "," .. y .. " does it too")
                    end
                end end
            end)
        end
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

    it("a hard one can wait: three are open in a chapter, and eight solved open the next", function()
        local solved = {}
        local function open()
            local out = {}
            for i = 1, 50 do if Levels.isOpen(i, solved) and not solved[Levels.LIST[i].id] then out[#out + 1] = i end end
            return table.concat(out, " ")
        end
        local function solve(...) for _, i in ipairs({ ... }) do solved[Levels.LIST[i].id] = true end end
        assert.equal("1 2 3", open())
        solve(2); assert.equal("1 3 4", open())
        solve(1, 4, 5, 6, 7, 8); assert.equal("3 9 10", open())
        solve(9); assert.equal("3 10 11 12 13", open())
        assert.equal(Levels.LIST[11], Levels.after(10, solved)); assert.equal(Levels.LIST[10], Levels.after(9, solved))
        solve(11, 12, 13, 14, 15, 16, 17); assert.equal("3 10 18 19 20", open())
        assert.is_nil(Levels.after(20, solved))                 -- the next chapter is still closed
        -- Somebody who was further on under older rules stays there
        solved = {}; solve(34); assert.equal("1 2 3 11 12 13 21 22 23 31 32 33", open())
        for i = 1, 50 do solve(i) end
        assert.is_nil(Levels.after(50, solved)); assert.equal("", open())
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

end)

-- ── Playing ──────────────────────────────────────────────────────────────────

local settings, sounds
local function load()
    local s = setmetatable({}, { __index = CF })
    s:load()
    return s
end
local function new_scene(open)
    settings, sounds = { open = open }, {}
    Screen.w, Screen.h = 390, 766
    Save.get, Save.set, Save.flush = function(k) return settings[k] end, function(k, v) settings[k] = v end, function() end
    Sounds.play = function(n) sounds[#sounds + 1] = n end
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
        if s.view.screen ~= "card" then return end
        frames(s, 0.2); tap(s, centre(s.view.layout.cardClose))
    end
    error("the cards never end")
end
local function place(s, kind, x, y) press(s, s.view.layout.tray, "tray_" .. kind); tapCell(s, x, y) end
local function cells(s) local n = 0; for _ in pairs(s.grid.cells) do n = n + 1 end; return n end
-- "again": a tap on the selected piece. Or a handle around it
local function change(s, id)
    if id == "again" then return tapCell(s, s.view.selected.x, s.view.selected.y) end
    for _, h in ipairs(Layout.gripOf(s.view).handles) do if h.id == id then tap(s, h.x, h.y); return frames(s, 0.5) end end
    error("no handle " .. id)
end

describe("Playing levels", function()

    it("someone new is in level 1 at once, solves it and goes on", function()
        local s = new_scene()
        assert.equal("first", s.level.id); assert.is_nil(s.view.screen)
        assert.equal(1, #s.view.layout.tray)
        place(s, "MIRROR", 4, 6)
        assert.equal(0, s.view.level.left.MIRROR); assert.is_nil(s.view.armed)
        assert.equal(Goals.QUICK, s.goals.hold)
        frames(s, 1); assert.is_not_nil(s.view.won); assert.equal("first", settings.solved)
        assert.equal("solved", sounds[#sounds])
        press(s, s.view.layout.won, "next")
        assert.equal("turns", s.level.id); assert.is_nil(s.view.screen); assert.is_nil(s.view.won)
        -- Back to the first one: it is as it was left, and there is no fanfare again
        s:_open("level:first"); sounds = {}
        frames(s, 2)
        assert.is_not_nil(s.view.won); assert.is_true(s.view.won.quiet); assert.equal(0, #sounds)
    end)

    it("a level's own pieces show a lock, and can't be moved, turned or deleted", function()
        local s = new_scene("level:first"); close(s)
        tapCell(s, 1, 6)
        assert.is_nil(s.view.selected); assert.equal(1, s.view.lockMark.x)
        tapCell(s, 1, 6); assert.equal("E", s.grid:get(1, 6).config.dir)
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
        s:_delete(2, 2)
        assert.equal(1, s.view.level.left.MIRROR)
    end)

    it("a level is solved at once where light can't change by itself, and says so in every such level", function()
        local quick = 0
        for i, level in ipairs(Levels.LIST) do
            local l, boost = Levels.read(level), false
            for _, p in pairs(l.fixed) do boost = boost or p.type == "BOOSTER" end
            for _, p in ipairs(l.solution) do boost = boost or p.type == "BOOSTER" end
            boost = boost or (l.give.BOOSTER or 0) > 0
            if boost then assert(Levels.hold(level) >= Goals.HOLD, level.id .. ": a Boost could light a ring in passing")
            elseif not level.hold then
                quick = quick + 1
                assert.equal(Goals.QUICK, Levels.hold(level))
                local s = new_scene("level:" .. level.id); close(s)
                if not l.rings[1].order then
                    Levels.solve(level, s.grid); s:_edited(); s.touched = true
                    local n = 0
                    while not s.view.won and n < 120 do s:update(1 / 60); n = n + 1 end
                    assert(s.view.won and n <= 26, level.id .. ": took " .. n .. " frames")
                end
            end
            if i <= 30 then assert(not boost, level.id) end
        end
        assert(quick >= 30)
    end)

    it("a board from an older map of a level isn't used, and strange ones do no harm", function()
        local level = Levels.get("wall")
        local function fill(text) local g = Grid.new(); Levels.lay(level, g); return Levels.fill(level, g, text), g end
        local g = Grid.new(); Levels.lay(level, g); Levels.solve(level, g)
        local Board = require "game.board"
        local text = Board.encode(g)
        assert.is_true((fill(text)))
        local turned = text:gsub("SOURCE,G(%a)", function(d) return "SOURCE,G" .. (d == "N" and "S" or "N") end)
        assert(turned ~= text); assert.is_false((fill(turned)))
        assert.is_false((fill(text:gsub(";[^;]*WALL[^;]*", "", 1))))
        local ok, err = pcall(fill, text .. ";999999999999999999999999,1,MIRROR,NW;0,0,MIRROR,NW"); assert(ok, err)
    end)

    it("a tap on a ring opens nothing, it only lets go of what is selected", function()
        local s = new_scene("level:first")
        place(s, "MIRROR", 2, 2); s:_select(2, 2)
        tapCell(s, 4, 2); assert.is_nil(s.view.selected); assert.is_nil(s.view.note); assert.is_nil(s.view.lockMark)
    end)

    it("hints: words first, then one piece at a time, and following them solves any level", function()
        for _, level in ipairs(Levels.LIST) do
            local s = new_scene("level:" .. level.id); close(s)
            if level.start then for key in pairs(s.grid.cells) do if not s.view.level.fixed[key] then s.grid.cells[key] = nil end end; s:_edited() end
            frames(s, 0.1)
            local function hint() tap(s, centre(s.view.layout.hint)) end
            hint()
            assert.equal(level.hint, s.view.level.text); assert.equal(0, #s.view.level.shown)     -- and nothing on the board
            local needed = level.steps and 0 or #Levels.read(level).solution
            for _ = 1, level.steps and #Levels.read(level).solution or 0 do      -- one after the other, and off again
                frames(s, 6); hint(); hint()
                local p = s.view.level.shown[1]
                s:_place(p.x, p.y, p.type, p.config); assert(s.view.level.text:find("lift"))
                frames(s, 9); assert.is_nil(s.view.won)
                s:_delete(p.x, p.y); assert.is_nil(s.view.level.text); assert.equal(0, #s.view.level.shown)
            end
            for i = 1, needed do
                hint(); hint()                             -- asking again shows nothing new until it is placed
                assert.equal(i, #s.view.level.shown)
                local p = s.view.level.shown[i]
                assert.is_false(p.done)
                assert.is_nil(s.view.level.text)            -- the board shows it
                s:_place(p.x, p.y, p.type, p.config)
                assert.is_true(p.done)
                frames(s, 0.1)
            end
            for _ = 1, 35 do if not s.view.won then frames(s, 1) end end
            assert(s.view.won, level.id .. " isn't solved")
        end
    end)

    it("a hint about a piece that is there but set wrong shows both", function()
        local s = new_scene("level:share")
        frames(s, 0.1)
        place(s, "ORB", 4, 5); s.view.selected = nil
        tap(s, centre(s.view.layout.hint)); tap(s, centre(s.view.layout.hint))
        assert.same({ "N", "E" }, s.view.level.picture.from.config.outputs)
        assert.same({ "N", "S" }, s.view.level.picture.to.config.outputs)
        s:_configure(4, 5, { outputs = { "S", "N" } })
        assert.is_nil(s.view.level.picture)
    end)

    it("saves of older versions keep their credit and what was learned", function()
        local s = new_scene("level:leftover")
        assert.equal("common", s.level.id)
        settings.solved, settings.known = "first,leftover", "place_MIRROR,turn_MIRROR"
        s = load()
        assert.is_true(s.solved.common); assert.is_nil(s.solved.leftover)
        assert.is_true(s.known.place and s.known.turn and s.known.select)
    end)

    it("the question goes once the player tries something, and pieces in the way are pointed out", function()
        local s = new_scene("level:detour"); frames(s, 0.1)
        tap(s, centre(s.view.layout.hint)); assert.is_not_nil(s.view.level.text)
        place(s, "MIRROR", 5, 5); assert.is_nil(s.view.level.text); s.view.armed = nil
        tap(s, centre(s.view.layout.hint))               -- the question again, not a piece of the answer
        assert.equal(s.level.hint, s.view.level.text); assert.equal(0, #s.view.level.shown)
        for _ = 1, 9 do
            tap(s, centre(s.view.layout.hint))
            local p = s.view.level.shown[#s.view.level.shown]
            if p and not p.done then s:_place(p.x, p.y, p.type, p.config); frames(s, 0.05) end
        end
        assert.equal("Remove the marked pieces.", s.view.note.text); assert.is_true(s.view.note.cells["5,5"])
    end)

    it("only rings that flash get a card, once it is closed never again, and it really flashes", function()
        for _, level in ipairs(Levels.LIST) do
            local s = new_scene("level:" .. level.id)
            assert.equal(Levels.flashes(level) and "card" or nil, s.view.screen)
        end
        local s, most = new_scene("level:heartbeat"), 0
        for _ = 1, 60 * 5 do s:update(1 / 60); most = math.max(most, s.view.demo.goals:count(s.view.demo.grid.holes[1])) end
        assert.equal(3, most)
        close(s); s:_open("level:round"); assert.is_nil(s.view.screen)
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
        local s = new_scene("level:first"); close(s); s.goals.hold = 1.2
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
        assert.equal(cs, s.cam.cs); assert.is_not_nil(s.view.lockMark)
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
        s:_reset(); assert.equal(8, cells(s)); assert.equal(0, s.view.level.left.SOURCE)
        s = load(); assert.equal(8, cells(s))
    end)

    it("a saved board can't bring pieces a level doesn't give", function()
        settings = nil
        local s = new_scene("level:first")
        settings.board_level_first = "1;1,6,SOURCE,RE;5,5,SOURCE,BN;2,2,PRISM,WNES;3,3,MIRROR,NW;4,4,MIRROR,NW;9,9,MIRROR,NW;4,2,MIRROR,NW"
        s = load()
        assert.equal(2, cells(s)); assert.equal(0, s.view.level.left.MIRROR)
        assert.same({ color = "R", dir = "E" }, s.grid:get(1, 6).config)
    end)

    it("a board saved on an older map of a level starts fresh", function()
        local s = new_scene("level:yourlight")
        settings.board_level_yourlight = "1;1,5,SOURCE,RE;2,5,ORB,E;4,5,ORB,NE;7,7,SOURCE,GN;4,8,SOURCE,BN"     -- one that was at 7,7 is at 2,4 now
        s = load()
        assert.is_nil(s.grid:get(7, 7)); assert.is_nil(s.grid:get(4, 8)); assert.equal(1, s.view.level.left.SOURCE)
        frames(s, 0.1); assert.is_false(s.view.canReset)
    end)

    it("Home opens levels that are unlocked, and the sandbox", function()
        local s = new_scene("level:first"); close(s)
        local function go(r) frames(s, 0.25); tap(s, centre(r)); frames(s, 0.25) end
        local function pick(list, id) frames(s, 0.25); press(s, s.view.layout[list], id); frames(s, 0.25) end
        go(s.view.layout.home); assert.equal("levels", s.view.screen)
        pick("levels", "level_4"); assert.equal("first", s.level.id); assert.equal("levels", s.view.screen)
        assert.equal(1, s.view.lock.chapter); pick("levels", "level_14"); assert.equal("Solve 8 in Paths.", s.view.lock.text)
        pick("levels", "level_3"); assert.equal("sides", s.level.id); assert.is_nil(s.view.screen)
        go(s.view.layout.home); pick("tabs", "tab_sandbox"); assert.equal("sandbox", s.view.screen)
        pick("boards", "open_mine"); assert.is_nil(s.level)
        go(s.view.layout.home); assert.equal("sandbox", s.view.screen); pick("tabs", "tab_levels")
        assert.equal("levels", s.view.screen); pick("levels", "level_1"); assert.equal("first", s.level.id)
    end)

    it("spare pieces make room for ways of one's own, in which every piece counts", function()
        local own = require "spec.own_ways"
        for _, level in ipairs(Levels.LIST) do
            assert.equal(level.spare ~= nil, own[level.id] ~= nil, level.id)
            local pieces = own[level.id] and Levels.pieces(own[level.id]) or {}
            local function wins(without)
                local g = board(level)
                for i, p in ipairs(pieces) do if i ~= without then assert(g:place(p.x, p.y, { type = p.type, config = p.config }), level.id) end end
                for kind, left in pairs(Levels.left(level, g)) do assert(left >= 0, level.id .. " doesn't give that many " .. kind) end
                return play(level, g, 40)
            end
            if #pieces > 0 then assert(wins(), level.id .. " takes only one answer") end
            for i, p in ipairs(pieces) do assert(not wins(i), level.id .. " works without " .. p.type .. " at " .. p.x .. "," .. p.y) end
        end
    end)

    -- A Boost that is moved or turned keeps the color in its glass, and that lights a ring for a while
    it("can't be solved by what is left in a Boost", function()
        for _, try in ipairs({
            { "itself", "R", "3,5 +WS" }, { "itself", "R", "1,1 /  1,2 \\  6,2 @NES  6,5 +WN" },
            { "tight", "B", "3,5 \\  3,4 +SW" }, { "tight", "B", "1,1 /  1,2 \\  3,2 +SW  3,5 \\" },
            { "strongred", "R", "2,3 \\  7,3 /  5,4 +SW" }, { "strongred", "R", "2,3 \\  7,3 /  1,4 /  5,4 +SW" },
            { "evenmore", "R", "2,6 +WN  3,6 +WN" }, { "evenmore", "R", "3,2 @E  6,2 \\  5,6 +WN  6,6 +WN" },
            { "twocolors", "G", "3,4 +EN  6,4 /  7,4 /  8,4 +WN" }, { "twocolors", "R", "2,1 /  2,4 +EN  3,4 /  7,4 +WS" },
        }) do
            local level, full = Levels.get(try[1]), try[2]
            local g = board(level)
            for _, p in ipairs(Levels.pieces(try[3])) do
                local glass = p.type == "BOOSTER" and { r = full == "R" and 1 or 0, g = full == "G" and 1 or 0, b = full == "B" and 1 or 0 } or nil
                assert(g:place(p.x, p.y, { type = p.type, config = p.config, glass = glass }), try[3])
            end
            assert(not play(level, g, 20), level.id .. " is solved for a moment by " .. try[3])
        end
    end)

    it("spare pieces may be left over", function()
        local s = new_scene("level:wall"); put(s.level, s.grid); s:_edited(); frames(s, 3)
        assert.is_not_nil(s.view.won); assert.equal(2, s.view.level.left.MIRROR)
    end)

    it("a level is put back to how it came, and only when there is something to put back", function()
        local s = new_scene("level:first"); frames(s, 0.1); assert.is_false(s.view.canReset)
        place(s, "MIRROR", 2, 2); s.view.armed = nil; frames(s, 0.3); assert.is_true(s.view.canReset)
        tap(s, centre(s.view.layout.reset)); frames(s, 0.3); press(s, s.view.layout.confirm, "reset_yes")
        assert.equal(1, s.view.level.left.MIRROR); assert.equal(1, cells(s)); frames(s, 0.1); assert.is_false(s.view.canReset)
    end)

    it("after the last level the list opens; before that, the next unsolved one", function()
        local s = new_scene("level:yours"); close(s)
        for _, level in ipairs(Levels.LIST) do s.solved[level.id] = true end
        s:_button("next"); assert.equal("levels", s.view.screen)
    end)

    it("a tap in the moment a panel appears presses nothing", function()
        local s = new_scene("level:heartbeat")
        tap(s, centre(s.view.layout.cardClose)); assert.equal("card", s.view.screen); close(s)
        s = new_scene("level:first")
        place(s, "MIRROR", 4, 6)
        for _ = 1, 200 do if not s.view.won then s:update(1 / 60) end end
        press(s, s.view.layout.won, "next"); assert.equal("first", s.level.id)
        frames(s, 0.2); press(s, s.view.layout.won, "next"); assert.equal("turns", s.level.id)
    end)

    it("placing quickly, tapping and dragging mixed, never uses more pieces than there are", function()
        local s = new_scene("level:detour"); close(s)
        local x, y = centre(s.view.layout.tray[1])
        for _, cx in ipairs({ 2, 3, 5, 6, 7 }) do tap(s, x, y); tapCell(s, cx, 2) end
        tap(s, x, y); tapCell(s, 4, 2)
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
        tapCell(s, 4, 6); change(s, "again"); frames(s, 2); assert.is_nil(s.view.won)
        change(s, "again"); frames(s, 2); assert.is_not_nil(s.view.won)
    end)
end)

describe("The coach", function()
    local NONE = {}
    local function now(s) return Coach.next(s.view) or NONE end

    it("walks through changing the arrows of an Orb, without giving the answer", function()
        local s = new_scene("level:share"); frames(s, 0.1)
        assert.is_true(now(s).buttons.tray_ORB)
        place(s, "ORB", 4, 5)
        assert.equal("arrow_off", now(s).key)                  -- it is selected already
        tapCell(s, 2, 2); assert.equal("select_ORB", now(s).key); assert.is_true(now(s).cells["4,5"])
        tapCell(s, 4, 5); assert.equal("arrow_off", now(s).key)
        local b = now(s).buttons; assert(b.out_N and b.out_E and not b.out_S and not b.out_W)
        for _ = 1, 4 do change(s, "again") end
        assert.equal("arrow_off", now(s).key)                  -- turning it isn't it
        change(s, "out_E")
        assert.equal("arrow_on", now(s).key)
        b = now(s).buttons; assert(not b.out_N and b.out_E and b.out_S and b.out_W)
        change(s, "out_S")
        assert.equal(NONE, now(s))
        frames(s, 2); assert.is_not_nil(s.view.won)
        s = load(); s:_reset(); assert.equal(NONE, now(s))  -- learned once is learned for good
    end)

    it("only asks for what the level needs: three arrows need none removed", function()
        local s = new_scene("level:threeways"); s:_learn("turn"); s:_learn("place_MIRROR")
        s:_place(4, 5, "ORB", { outputs = { "N", "E" } }); s:_select(4, 5)
        assert.equal("arrow_on", now(s).key)
        s = new_scene("level:mix"); s:_learn("place_MIRROR"); s:_place(4, 5, "ORB", { outputs = { "N", "E" } }); s:_select(4, 5)
        assert.equal("arrow_off", now(s).key)
    end)

    it("points at both sides when the one across changes too, and says why once", function()
        local s = new_scene("level:share")
        place(s, "ORB", 4, 5)
        change(s, "out_N"); change(s, "out_E")
        assert.equal("Keep one way in and one way out.", s.view.note.text)
        assert.is_true(s.view.note.buttons.out_E and s.view.note.buttons.out_W)
        change(s, "out_W"); assert.is_nil(s.view.note.text); assert.is_true(s.view.note.buttons.out_E)
    end)

    it("teaches flipping a mirror, turning, colors and moving the bolt", function()
        local s = new_scene("level:first")
        place(s, "MIRROR", 2, 6); assert.equal(NONE, now(s))         -- the first level needs no flipping
        s:_open("level:turns")
        place(s, "MIRROR", 4, 2)
        assert.equal("mirror", now(s).key); assert.is_true(now(s).cells["4,2"]); change(s, "again")
        assert.equal(NONE, now(s))
        s:_open("level:yourlight"); s:_learn("place_PRISM")
        assert.is_true(now(s).buttons.tray_SOURCE); place(s, "SOURCE", 4, 7)
        assert.is_true(now(s).buttons.color_B); change(s, "color_G"); assert.is_nil(now(s).buttons and now(s).buttons.color_B)
        s:_open("level:below"); place(s, "BOOSTER", 4, 1)
        assert.is_true(now(s).buttons.bolt); change(s, "bolt")
        assert.equal("fill", now(s).key)                             -- nothing is on the bolt yet
    end)

    it("shows every source that can be moved", function()
        local s = new_scene("level:faster"); close(s); frames(s, 0.1)
        local n = 0; for key in pairs(now(s).cells) do n = n + 1; assert.equal("SOURCE", s.grid.cells[key].type) end
        assert.equal(3, n)
        s:_move({ x = 1, y = 4 }, { x = 3, y = 4 }); assert.equal(NONE, now(s))
    end)

    it("says it the first time a change costs a count", function()
        local s = new_scene("level:heartbeat"); close(s); put(s.level, s.grid); s:_edited(); frames(s, 8)
        s:_rotate(3, 3); assert.equal("Changes restart the count.", s.view.note.text)
        s = load(); put(s.level, s.grid); s:_edited(); frames(s, 8); s:_rotate(3, 3); assert.is_nil(s.view.note)
    end)

    it("keeps to the levels", function() assert.equal(NONE, now(new_scene("mine"))) end)
end)

package.loaded["game.renderer"] = saved.renderer
package.loaded["game.scene"] = saved.scene

-- The title, the levels, the settings and everything between them and a board: where one gets to, that
-- the first frame of each already answers, and that no solved level or board is ever lost.

local saved = { renderer = package.loaded["game.renderer"], scene = package.loaded["game.scene"] }
package.loaded["game.renderer"] = { update = function() end, draw = function() end }
package.loaded["game.scene"] = nil

local CF     = require "game.scene"
local Layout = require "game.layout"
local Levels = require "game.level_book"
local Save   = require "game.save"
local Screen = require "game.screen"
local Dial   = require "game.dial"
local Sandbox = require "game.sandbox"
local Sounds = require "game.sounds"

local real = { get = Save.get, set = Save.set, flush = Save.flush, play = Sounds.play }
local settings, sounds

-- The game as it starts with this save
local function start(save)
    settings, sounds = save or {}, {}
    Screen.w, Screen.h = 390, 766
    Save.get, Save.flush = function(k) return settings[k] end, function() end
    Save.set = function(k, v) settings[k] = v end
    Sounds.play = function(n) assert(Sounds.EVENTS[n] or n == "unlock", "no such sound: " .. tostring(n)); sounds[#sounds + 1] = n end
    local s = setmetatable({}, { __index = CF })
    s:start()
    return s
end
local function first(n)                          -- the first n levels, as a save has them
    local ids = {}
    for i = 1, n do ids[i] = Levels.LIST[i].id end
    return table.concat(ids, ",")
end
local function frames(s, n) for _ = 1, n or 1 do s:update(1 / 60) end end
local function centre(r) return r.x + r.w / 2, r.y + r.h / 2 end
local function tap(s, r) local x, y = centre(r); s:touchpressed(1, x, y); s:touchreleased(1, x, y) end
-- Where level i of the chapter is in the circle now, a tap there, and one that has come to rest
local function ringAt(s, i) local x, y = Layout.ring(s.view.layout, s.view.dial.at, i); return x, y end
local function tapRing(s, i) local x, y = ringAt(s, i); s:touchpressed(1, x, y); s:touchreleased(1, x, y) end
local function toRing(s, i) tapRing(s, i); frames(s, 60) end
-- A finger that goes around the circle, from one angle by another, in degrees; it is still down at the end
local function around(s, from, by, steps, id)
    local c = s.view.layout.dial
    local function at(a) return c.x + math.cos(math.rad(a)) * c.r, c.y + math.sin(math.rad(a)) * c.r end
    s:touchpressed(id or 1, at(from))
    for i = 1, steps or 20 do s:touchmoved(id or 1, at(from + by * i / (steps or 20))); s:update(1 / 60) end
    return at(from + by)
end
local function drag(s, x0, y0, x1, y1)
    s:touchpressed(1, x0, y0)
    for i = 1, 8 do s:touchmoved(1, x0 + (x1 - x0) * i / 8, y0 + (y1 - y0) * i / 8); s:update(1 / 60) end
    s:touchreleased(1, x1, y1)
end
local function solve(s)
    Levels.solve(s.level, s.grid); s:_edited()
    for _ = 1, 60 * 40 do if s.view.won then return end s:update(1 / 60) end
    error(s.level.id .. " isn't solved")
end
local function pieces(s) local n = 0; for _ in pairs(s.grid.cells) do n = n + 1 end return n end

describe("Menus: starting", function()

    it("somebody new is in level 1 at once", function()
        local s = start()
        assert.is_nil(s.view.screen); assert.equal("first", s.level.id); assert.equal("level:first", settings.open)
    end)

    it("whoever comes back sees the title, one tap from the board as it was", function()
        local s = start({ open = "level:sides", solved = first(2), board_level_sides = "1;1,1,MIRROR,NE" })
        assert.equal("title", s.view.screen); assert.equal("sides", s.level.id); assert.equal(0, #sounds)
        tap(s, s.view.layout.resume); assert.is_nil(s.view.screen); assert.equal("sides", s.level.id)
        -- From the player's own board too it is the puzzle, the last one that was open
        s = start({ open = "mine", puzzle = "sides", solved = first(12), board = "1;3,3,ORB,NE;5,5,MIRROR,NW" })
        s:_open("level:sides"); s:_place(1, 1, "MIRROR", { orient = "NW" }); s:_open("mine"); assert.equal("sides", settings.puzzle); s = start(settings)
        assert.equal("title", s.view.screen); assert.equal(4, s.view.puzzle.number); assert.is_not_nil(s.view.door.grid:get(1, 1))
        tap(s, s.view.layout.resume); assert.is_nil(s.view.screen); assert.equal("sides", s.level.id); assert.is_not_nil(s.grid:get(1, 1))
        -- One that isn't there any more, or was never saved
        for _, id in ipairs({ "gone", false }) do
            s = start({ open = "mine", puzzle = id or nil, solved = first(12) }); assert.equal(13, s.view.puzzle.number)
            tap(s, s.view.layout.door); assert.equal(13, Levels.number(s.level)); assert.equal(s.level.id, settings.puzzle)
        end
        -- Before anything was ever opened, but not new
        s = start({ solved = "first" }); assert.equal("title", s.view.screen); assert.equal("first", s.level.id)
        s = start({ known = "place" }); assert.equal("title", s.view.screen)
    end)

    it("the title waits: no sound over it, and nothing between it and the board", function()
        local s = start({ open = "level:heartbeat", solved = first(41), unveiled = "SOURCE,MIRROR,ORB,PRISM,BOOSTER,WALL" })
        assert.equal(0, #sounds)
        tap(s, s.view.layout.resume); assert.is_nil(s.view.modal); assert.is_nil(s.view.screen); assert.same({ "enter" }, sounds)
    end)

    it("a save with something open that isn't there lands on the player's level, and loses nothing", function()
        for _, id in ipairs({ "rhythm", "level:notthere" }) do
            local save = { open = id, solved = first(13), sound = 0, board = "1;3,3,ORB,NE;5,5,MIRROR,NW",
                board_level_turns = "1;4,2,MIRROR,NE;4,6,MIRROR,NW" }
            local s = start(save)
            assert.equal("title", s.view.screen); assert.equal(14, Levels.number(s.level)); assert.equal("level:" .. s.level.id, settings.open)
            assert.equal(first(13), (function() local ids = {}; for i = 1, 13 do assert.is_true(s.solved[Levels.LIST[i].id]); ids[i] = Levels.LIST[i].id end return table.concat(ids, ",") end)())
            assert.equal(first(13), settings.solved); assert.equal(0, settings.sound)
            assert.equal("1;4,2,MIRROR,NE;4,6,MIRROR,NW", settings.board_level_turns)
            tap(s, s.view.layout.other); assert.equal(2, pieces(s)); assert.equal("1;3,3,ORB,NE;5,5,MIRROR,NW", settings.board)
        end
        assert.equal("first", start({ open = "rhythm" }).level.id)
        assert.equal(50, Levels.number(start({ open = "rhythm", solved = first(50) }).level))
    end)

    it("where somebody is: the next one after the last they solved, or else the first one open", function()
        local function at(...) local set = {}; for _, n in ipairs({ ... }) do set[Levels.LIST[n].id] = true end return Levels.number(Levels.current(set)) end
        assert.equal(1, at()); assert.equal(2, at(1)); assert.equal(6, at(1, 2, 3, 5)); assert.equal(1, at(10))
        local all = {}; for i = 1, 49 do all[i] = i end; assert.equal(50, at(unpack(all)))
        table.remove(all, 7); all[#all + 1] = 50; assert.equal(7, at(unpack(all)))
    end)
end)

describe("Menus: getting about", function()

    it("every screen and the way back from it", function()
        local s = start({ open = "level:sides", solved = first(12) })
        local L = s.view.layout
        tap(s, L.gear); assert.equal("settings", s.view.screen); tap(s, L.back); assert.equal("title", s.view.screen)
        tap(s, L.levels); assert.equal("levels", s.view.screen); assert.equal(1, s.view.dial.chapter)
        tap(s, L.chapters[2]); assert.equal(2, s.view.dial.chapter)
        s:back(); assert.equal("title", s.view.screen); s:back(); assert.equal("title", s.view.screen)
        tap(s, L.resume); tap(s, s.view.layout.home); assert.equal("levels", s.view.screen); assert.equal(4, s.view.dial.pick)
        tap(s, L.back); tap(s, L.other); assert.is_nil(s.view.screen); assert.is_nil(s.level); assert.equal("mine", settings.open)
        tap(s, s.view.layout.home); assert.equal("title", s.view.screen)
        tap(s, s.view.layout.other); assert.is_nil(s.view.screen); assert.is_nil(s.level)                     -- the one that is there already
        s:back(); tap(s, s.view.layout.levels); assert.equal(1, s.view.dial.chapter); assert.equal(4, s.view.dial.pick)
        tap(s, s.view.layout.middle); assert.equal(4, Levels.number(s.level))
    end)

    it("the title shows the board as it was left, running, and a tap on it goes there", function()
        -- heartbeat needs a machine that flashes: what runs on the title must not touch the real one
        local function look(save)
            local s = start(save)
            local was, time = require("game.board").encode(s.grid), s.view.time
            local door = s.view.door
            assert.not_equal(s.grid, door.grid); assert.not_equal(s.view.beams, door.beams)
            local before = door.time; frames(s, 90)
            assert(door.time > before + 1.4, "it stands still")
            assert.equal(was, require("game.board").encode(s.grid)); assert.equal(time, s.view.time)
            tap(s, s.view.layout.door); assert.is_nil(s.view.screen)
            return s, door
        end
        local s, door = look({ open = "level:sides", solved = first(2) })
        assert.equal("sides", s.level.id); assert.is_nil(s.view.won)
        s, door = look({ open = "level:first", solved = first(1) }); assert.equal("first", s.level.id)          -- a solved one
        s = look({ open = "level:heartbeat", solved = first(41) }); assert.equal("heartbeat", s.level.id)
        s = start({ open = "mine", puzzle = "sides", solved = first(12), board = "1;9,9,ORB,NE;11,12,MIRROR,NW" })
        door = s.view.other; assert.is_true(door.clip); assert.equal(7, door.w)                             -- only the part in use
        local n = 0; for _ in pairs(door.grid.cells) do n = n + 1 end; assert.equal(2, n)
        -- Coming back with something new on it
        s = start({ open = "level:first" }); s:_goto(nil); s:_place(2, 2, "MIRROR", { orient = "NW" }); s:_goto("title")
        assert.equal("MIRROR", s.view.door.grid:get(2, 2).type)
    end)

    it("nothing on the title ever changes places, or what it leads to: levels, puzzle, sandbox", function()
        local places
        for _, save in ipairs({ { open = "level:sides", solved = first(2) }, { open = "level:sides", solved = first(12) }, { open = "level:sides", solved = first(12) },
            { open = "mine", puzzle = "sides", solved = first(12) }, { open = "mine", puzzle = "sides", solved = first(50), board = "1;3,3,ORB,NE" } }) do
            local s = start(save); local L = s.view.layout
            local now = ("%s %s %s %s"):format(L.levels.x, L.resume.x, L.other.x, L.resume.y); places = places or now; assert.equal(places, now)
            assert(L.levels.x < L.resume.x and L.resume.x < L.other.x); assert(math.abs(L.resume.x + L.resume.w / 2 - L.sw / 2) < 0.01)
            assert.equal(4, s.view.puzzle.number); assert.equal(Levels.read(Levels.get("sides")).fixed, s.view.door.fixed)
            tap(s, L.resume); assert.equal("sides", s.level.id); assert.is_nil(s.view.screen)
        end
    end)

    it("behind the settings are three words that lead out of the game, and the way back is the way it came", function()
        local Pages, open, seen = require "game.pages", nil, {}; open, Pages.open = Pages.open, function(id) seen[#seen + 1] = id; return true end
        for _, from in ipairs({ "title", "levels" }) do
            local s = start({ open = "level:sides", solved = first(12) }); if from == "levels" then tap(s, s.view.layout.levels); s:_goto("settings") else tap(s, s.view.layout.gear) end
            tap(s, s.view.layout.info); assert.equal("about", s.view.screen); seen = {}
            for i, r in ipairs(s.view.layout.pages) do tap(s, r); assert.equal(Pages.LIST[i].id, seen[i]); assert.equal("about", s.view.screen) end; assert.equal(3, #seen)
            tap(s, s.view.layout.back); assert.equal("settings", s.view.screen); tap(s, s.view.layout.back); assert.equal(from, s.view.screen)
            s:_goto("settings"); s:_goto("about"); s:back(); s:back(); assert.equal(from, s.view.screen)
        end
        Pages.open = open
    end)

    it("beside it is one's own board, from a level and from that board itself", function()
        local s = start({ open = "level:sides", solved = first(12), board = "1;3,3,ORB,NE" })
        assert.is_not_nil(next(s.view.other.grid.cells)); tap(s, s.view.layout.other); assert.is_nil(s.level); assert.equal(1, pieces(s))
        s:_place(5, 5, "MIRROR", { orient = "NW" }); s:_goto("title"); frames(s, 20)
        local n = 0; for _ in pairs(s.view.other.grid.cells) do n = n + 1 end; assert.equal(2, n); assert.equal(4, s.view.puzzle.number)
        tap(s, s.view.layout.other); assert.is_nil(s.level); assert.is_nil(s.view.screen); assert.equal(2, pieces(s))
    end)

    it("what a machine does on the title, the one it was copied from doesn't", function()
        local Mini = require "game.miniature"
        local level = Levels.get("heartbeat")
        local mini, twin = Mini.ofLevel(level), Mini.ofLevel(level)
        for _ = 1, 60 do Mini.run(mini, 1 / 60) end
        assert(mini.time > 0.99 and twin.time == 0)
        assert.not_equal(mini.grid.holes[1], Levels.read(level).rings[1])          -- counting on it leaves the level's own rings alone
    end)

    it("every small board that can be seen runs, on a copy, and none that can't", function()
        local Mini, Goals = require "game.miniature", require "game.goals"
        local step, ran = Mini.step, {}
        Mini.step = function(mini, dt) ran[mini] = true; return step(mini, dt) end
        local function glass(grid) local sum = 0; for _, c in pairs(grid.cells) do if c.glass then sum = sum + c.glass.r * 3 + c.glass.g * 5 + c.glass.b * 7 end end return sum end
        -- Runs a while: which boards moved, by the light in their glass
        local function alive(s, ...)
            local was, out = {}, {}
            for i, mini in ipairs({ ... }) do was[i] = glass(mini.grid) end
            ran = {}; frames(s, 40)
            for i, mini in ipairs({ ... }) do out[i] = ran[mini] and glass(mini.grid) ~= was[i] or false end
            return unpack(out)
        end
        local ok, err = pcall(function()
            local free = "1;3,3,SOURCE,RE;6,3,BOOSTER,WEN;6,1,SOURCE,GS"
            local s = start({ open = "level:heartbeat", solved = first(41), board = free })
            Levels.solve(s.level, s.grid); s:_edited(); s:_goto(nil); frames(s, 30); s:_goto("title")
            local before = glass(s.grid)
            assert.same({ true, true }, { alive(s, s.view.door, s.view.other) })
            tap(s, s.view.layout.levels); local mini = s.view.dial.mini
            assert.equal(41, s.view.dial.pick); assert.is_true((alive(s, mini))); assert.is_nil(ran[s.view.door])
            assert.equal(before, glass(s.grid))                                    -- the real one waits
            assert.equal(Levels.read(s.level).fixed, mini.fixed)                   -- and its own pieces stand on their slabs
            frames(s, 60 * 8); local n = 0; for _, ring in ipairs(mini.goals.rings) do n = n + mini.goals:count(ring) end; assert(n > 0, "its rings count")
            s:_goto("settings"); ran = {}; frames(s, 5); assert.is_nil(next(ran))
            -- Before a reset: in a level the one that is runs itself, behind the glass; in the sandbox both are copies
            s:_goto(nil); s:_button("reset"); alive(s, s.view.modal.after); assert.is_true(ran[s.view.modal.after]); s:_answer("cancel")
            s:_open("mine"); s:_button("reset"); assert.is_true((alive(s, s.view.modal.now)))
        end)
        Mini.step = step
        assert(ok, err)
        -- What the rings had counted is still counted in the small one
        local s = start({ open = "level:heartbeat", solved = first(41) }); s:_goto(nil); solve(s); s:_goto("levels")
        for i, ring in ipairs(s.view.dial.mini.goals.rings) do assert.equal(s.goals:count(s.goals.rings[i]), s.view.dial.mini.goals:count(ring)) end
    end)

    it("a ring with an order keeps its color for the level, and has the one it is at on a small board", function()
        local s = start({ open = "level:blink", solved = first(44) }); s:_goto(nil)
        local own = Levels.read(s.level).rings[1].target
        Levels.solve(s.level, s.grid); s:_edited(); s.goals.hold = 1e9
        local ring = s.goals.rings[1]; for _ = 1, 600 do if s.goals:count(ring) >= 1 and ring.target ~= own then break end frames(s, 1) end
        assert.not_equal(own, ring.target)
        assert.equal(own, Levels.read(s.level).rings[1].target)
        s:_goto("levels"); local mini = s.view.dial.mini; assert.same(ring.target, mini.grid.holes[1].target)
    end)

    it("the glass before a reset keeps showing the board that was, while it fades", function()
        local s = start({ open = "level:first" }); s:_place(4, 6, "MIRROR", { orient = "NW" }); frames(s, 2); s:_button("reset")
        local now = s.view.modal.now; assert.is_not_nil(now.grid:get(4, 6)); assert.equal(Levels.read(s.level).fixed, now.fixed)
        s:_button("reset_yes"); assert.is_nil(s.grid:get(4, 6)); assert.is_not_nil(now.grid:get(4, 6))
    end)

    it("a board that brings the game down twice in a row is put aside, and nothing else is touched or lost", function()
        local save = { open = "level:sides", solved = first(12), board = "1;3,3,ORB,NE", board_level_sides = "1;4,4,MIRROR,NW", puzzle = "sides" }
        local s = start(save); s:_goto(nil); s:crashed(); assert.equal("1 level:sides", settings.crashed)
        s = start(settings); assert.equal("1;4,4,MIRROR,NW", settings.board_level_sides)
        frames(s, 60 * 11); assert.equal("1 level:sides", settings.crashed)                      -- waiting on the title says nothing about the board
        s:_goto(nil); frames(s, 60 * 11); assert.equal("", settings.crashed)
        s:crashed(); s = start(settings); s:_goto(nil); frames(s, 60 * 2); s:crashed(); assert.equal("2 level:sides", settings.crashed)
        s = start(settings); assert.equal("", settings.board_level_sides); assert(settings.aside_board_level_sides:find("4,4,MIRROR,NW")); assert.equal("", settings.crashed)
        assert.equal(first(12), settings.solved); assert.equal("1;3,3,ORB,NE", settings.board); assert.equal(4, Levels.number(s.level))
        -- Two mistakes in two places are not the fault of the second
        s = start({ open = "level:sides", solved = first(12), board = "1;3,3,ORB,NE" }); s:_goto(nil); s:crashed(); s = start(settings); s:_open("mine"); s:crashed()
        assert.equal("1 mine", settings.crashed); s = start(settings); assert.is_not_nil(s.grid:get(3, 3))
        -- In the menus: first the board of the puzzle, which is small there, and only if that doesn't help the player's own
        s = start({ open = "mine", puzzle = "sides", solved = first(12), board = "1;3,3,ORB,NE", board_level_sides = "1;4,4,MIRROR,NW" })
        s:crashed(); s = start(settings); s:crashed(); assert.equal("2 menu", settings.crashed); s = start(settings); assert.equal("", settings.board_level_sides); assert.equal("1;3,3,ORB,NE", settings.board)
        s:crashed(); s = start(settings); assert.equal("1;3,3,ORB,NE", settings.board); s:crashed(); s = start(settings); assert.equal("", settings.board); assert.equal("1;3,3,ORB,NE", settings.aside_board); assert.equal("", settings.crashed)
        -- What an older build has written, and before there is a scene at all
        s = start({ open = "level:sides", solved = first(12), board_level_sides = "1;4,4,MIRROR,NW", crashed = 2 }); assert.equal("1;4,4,MIRROR,NW", settings.board_level_sides)
        CF.crashed(nil); assert.equal("1 menu", settings.crashed)
    end)

    it("the door to a board nobody has built on yet shows an empty one, not the puzzle", function()
        local s = start({ open = "level:sides", solved = first(12) }); s:_goto(nil); s:_place(2, 2, "MIRROR", { orient = "NW" }); s:_goto("title")
        assert.is_nil(next(s.view.other.grid.cells)); assert.is_not_nil(next(s.view.door.grid.cells))
        s:_open("mine"); s:_place(5, 5, "MIRROR", { orient = "NW" }); s:_open("level:sides"); s:_goto("title"); local key, cell = next(s.view.other.grid.cells); assert.equal("MIRROR", cell.type); assert.is_nil(next(s.view.other.grid.cells, key))
    end)

    it("whatever is asked for while a machine runs, in every level and at any moment, nothing goes wrong", function()
        for _, level in ipairs(Levels.LIST) do
            local s = start({ open = "level:" .. level.id, solved = first(50) }); s:_goto(nil)
            Levels.solve(level, s.grid)
            s:_edited(); s.changed = true
            for _ = 1, 45 do
                frames(s, 17)
                s:_ask("reset"); frames(s, 4); s:_answer("cancel"); frames(s, 1)
                s:_goto("title"); frames(s, 4); s:_goto("levels"); frames(s, 4); s:_goto(nil); frames(s, 1)
            end
        end
    end)

    it("a window that is put away, or thinner than anything, changes nothing", function()
        local s = start({ open = "level:first" }); s:_goto(nil); local cs = s.cam.cs
        s:onResize(0, 0); s:focus(false); s:onResize(390, 844); s:onResize(Screen.w, Screen.h); assert.equal(cs, s.cam.cs)
        s = start({ open = "mine", solved = first(12) }); s:_goto(nil); s:onResize(0, 0); s:focus(false); assert(settings.camera:match("^%-?[%d.]+,%-?[%d.]+,[%d.]+$"), settings.camera)
        for _, w in ipairs({ 1, 60, 90, 150 }) do
            s:onResize(w, 500); s:_place(3, 3, "MIRROR", { orient = "NW" }); s:_ask("reset"); frames(s, 3)
            local L = s.view.layout; assert(L.ask[1].w > 0 and L.play.w > 0); for _, r in ipairs(L.tray) do assert(r.w > 0) end
            s:_answer("cancel")
        end
    end)

    it("a finger that rests on the circle turns nothing once another chapter is there, nor one that left without a word", function()
        local s = start({ open = "level:first", solved = first(3) }); tap(s, s.view.layout.levels); local L = s.view.layout
        local x, y = L.dial.x + L.dial.r, L.dial.y
        s:touchpressed(1, x, y); frames(s, 30); s:touchpressed(2, centre(L.chapters[2])); s:touchreleased(2, centre(L.chapters[2])); assert.equal(2, s.view.dial.chapter)
        local pick = s.view.dial.pick
        for i = 1, 20 do s:touchmoved(1, L.dial.x + L.dial.r * math.cos(i / 8), L.dial.y + L.dial.r * math.sin(i / 8)); frames(s, 1) end
        s:touchreleased(1, x, y); assert.equal(pick, s.view.dial.pick); assert(not s.view.dial.held)
        s = start({ open = "level:first", solved = first(3) }); tap(s, s.view.layout.levels); frames(s, 40)
        s:touchpressed(1, x, y); frames(s, 5); local bx, by = centre(L.back); s:touchpressed(1, bx, by); s:touchmoved(1, bx + 2, by); s:touchreleased(1, bx + 2, by); assert(s.view.screen ~= "levels")
    end)

    it("a board of one's own that isn't earned yet waits: the game goes on with the puzzle, and has it again later", function()
        local save = { open = "mine", puzzle = "sides", solved = first(3), board = "1;3,3,ORB,NE" }
        local s = start(save); assert.equal("sides", s.level.id); assert.equal("title", s.view.screen); assert.is_nil(s.view.other); assert.equal("1;3,3,ORB,NE", settings.board)
        s = start({ open = "mine", board = "1;3,3,ORB,NE" }); assert.equal(1, Levels.number(s.level)); assert.equal("1;3,3,ORB,NE", settings.board)
        save.solved, save.open = first(12), "mine"; s = start(save); assert.is_nil(s.level); assert.is_not_nil(s.grid:get(3, 3))
    end)

    it("a piece that was left on the squares around a puzzle can be seen when it is opened again", function()
        for _, at in ipairs({ { -1, 3 }, { 0, 0 }, { 8, 9 }, { 3, 8 } }) do
            local s = start({ open = "level:first" }); s:_goto(nil); local home = s.cam.cs
            assert(s.grid:isInBounds(at[1], at[2])); s:_place(at[1], at[2], "MIRROR", { orient = "NW" }); frames(s, 2); s = start(settings); s:_goto(nil); frames(s, 2)
            assert.is_not_nil(s.grid:get(at[1], at[2])); assert(s.cam.cs < home)
            local x, y = s.cam:cellCentre(at[1], at[2]); local p, half = s.view.layout.play, s.cam.cs / 2 - 0.01
            assert(x - half >= p.x and x + half <= p.x + p.w and y - half >= p.y and y + half <= p.y + p.h, at[1] .. "," .. at[2])
            s:_delete(at[1], at[2]); s = start(settings); s:_goto(nil); assert.equal(home, s.cam.cs)
        end
    end)

    it("a reset while another finger holds or turns a piece lets go of it", function()
        local s = start({ open = "level:sides" }); s:_goto(nil); s:_place(4, 4, "MIRROR", { orient = "NW" }); s.view.selected = nil; frames(s, 2)
        local x, y = s.cam:cellCentre(4, 4)
        for _, how in ipairs({ "down", "drag" }) do
            if not s.grid:get(4, 4) then s:_place(4, 4, "MIRROR", { orient = "NW" }); s.view.selected = nil end
            s:touchpressed(1, x, y); if how == "drag" then s:touchmoved(1, x + 30, y - 40); frames(s, 2); assert.is_not_nil(s.view.drag) end
            s:_button("reset"); s:_button("reset_yes"); frames(s, 1); assert.is_nil(s.view.drag); assert.is_nil(s.grid:get(4, 4))
            s:touchmoved(1, x + 60, y - 60); frames(s, 1); s:touchreleased(1, x + 60, y - 60); frames(s, 1); assert.is_nil(s.view.drag)
        end
    end)

    it("light and pieces on the squares around a puzzle bring nothing down, on any screen", function()
        for _, level in ipairs(Levels.LIST) do
            local s = start({ open = "level:" .. level.id, solved = first(12), sandbox = "" }); s:_goto(nil)
            local room = s.grid.room or 0
            for _, p in ipairs({ { 1 - room, 1, "SOURCE", { color = "R", dir = "S" } }, { s.grid.gridW + room, 2 - room, "ORB", { outputs = { "N", "E" } } }, { 2, s.grid.gridH + room, "MIRROR", { orient = "NW" } } }) do
                if s.grid:isInBounds(p[1], p[2]) and not s.grid:get(p[1], p[2]) and not s.grid:getHole(p[1], p[2]) then s:_place(p[1], p[2], p[3], p[4]) end
            end
            frames(s, 3); s:_button("hint"); frames(s, 3)
            for _, to in ipairs({ "title", "levels", "title" }) do s:_goto(to); frames(s, 30) end
            s:_goto(nil); s:_button("reset"); frames(s, 3); s:_button("reset_yes"); frames(s, 3)
        end
    end)

    it("after a reset the rings that are counted are the ones on the board, in every level, and it can be drawn", function()
        for _, level in ipairs(Levels.LIST) do
            local s = start({ open = "level:" .. level.id }); s:_goto(nil); frames(s, 2)
            s:_place(1, 1, "MIRROR", { orient = "NW" }); s:_button("reset"); s:_button("reset_yes"); frames(s, 2)
            assert.equal(#s.grid.holes, #s.goals.rings); assert.equal(s.goals, s.view.goals)
            for i, ring in ipairs(s.grid:getHoles()) do assert.equal(ring, s.goals.rings[i]); assert(s.view.goals:count(ring) <= 1) end
        end
    end)

    it("a button that isn't there isn't in the way of the one beside it", function()
        local s = start({ open = "level:first" }); s:_goto(nil); frames(s, 2); local L = s.view.layout
        assert.is_false(s:_canReset()); assert.is_true(s:_canHint())
        local kind, r = s:hit(L.reset.x + 4, L.hint.y + 20); assert.equal("button", kind); assert.equal("hint", r.id)
        s:_place(1, 1, "MIRROR", { orient = "NW" }); kind, r = s:hit(L.reset.x + 4, L.hint.y + 20); assert.equal("reset", r.id)
    end)

    it("a tap in the very first frame of a screen counts, wherever it came from", function()
        -- Not one update between what brings a screen up and the next tap, and with one
        for _, wait in ipairs({ 0, 1 }) do
            local s = start({ open = "level:first", solved = "first", board_level_first = "1;4,6,MIRROR,NW;1,6,SOURCE,RE" })
            local function on(name, i) frames(s, wait); local r = s.view.layout[name]; tap(s, i and r[i] or r) end
            on("gear"); on("toggles", 2); assert.is_true(s.view.prefs.shapes)
            on("back"); on("levels"); on("chapters", 2); on("chapters", 1); assert.equal(1, s.view.dial.chapter)
            frames(s, wait); tapRing(s, 2); assert.equal(2, s.view.dial.pick); on("middle"); assert.equal("mix", s.level.id); assert.is_nil(s.view.screen)
            on("tray", 1); assert.equal("ORB", s.view.armed)                        -- the new board is there to play
            frames(s, wait); local x, y = s.cam:cellCentre(2, 2); s:touchpressed(1, x, y); s:touchreleased(1, x, y); assert.is_not_nil(s.grid:get(2, 2))
            on("reset"); assert.is_not_nil(s.view.modal); on("ask", 2); assert.is_nil(s.view.modal); assert.is_nil(s.grid:get(2, 2))
            on("home"); on("back"); on("resume"); on("hint"); assert.equal(1, s.view.level.asked)
            solve(s); tap(s, s.view.layout.next); assert.equal("held", s.level.id)     -- Next in the frame it is solved
            on("tray", 1); assert.equal("MIRROR", s.view.armed)
        end
    end)

    it("a finger that brought a screen up does nothing on it until it has lifted", function()
        local s = start({ open = "level:first", solved = "first" }); tap(s, s.view.layout.resume)
        s:touchpressed(1, 5, 400); for i = 1, 9 do s:touchmoved(1, 5 + i * 12, 400); frames(s) end
        assert.equal("levels", s.view.screen)
        s:touchmoved(1, 300, 400); s:touchmoved(1, 195, 388); s:touchreleased(1, 195, 388)
        assert.equal("levels", s.view.screen); assert.equal(1, s.view.dial.chapter); assert.is_nil(s.view.dial.drag); assert.is_nil(s.view.pressed)
        -- Neither does one that was resting where Next comes up
        tap(s, s.view.layout.middle); local x, y = centre(s.view.layout.next)
        s:touchpressed(2, x, y); solve(s); s:touchreleased(2, x, y); assert.equal("first", s.level.id)
        tap(s, s.view.layout.next); assert.equal("mix", s.level.id)
    end)
end)

describe("Menus: levels", function()

    it("a ring turns to the arrow and opens from there; one that is closed shows what is missing for it", function()
        local s = start({ open = "level:first", solved = first(1) }); tap(s, s.view.layout.levels)
        local L = s.view.layout
        tapRing(s, 5); assert.equal("levels", s.view.screen); assert.equal("reject", sounds[#sounds])
        assert.equal(5, s.view.dial.pick); assert.is_nil(s.view.dial.mini)
        assert.is_not_nil(s.view.lock); frames(s, 60 * 2); assert.is_nil(s.view.lock)
        tap(s, L.chapters[2]); assert.is_false(s.view.dial.open); assert.is_nil(s.view.dial.mini)
        tap(s, L.middle); assert.is_not_nil(s.view.lock); assert.equal("levels", s.view.screen)
        s.view.lock, sounds = nil, {}
        for i = 1, 10 do tapRing(s, i); assert(not s.view.lock and #sounds == 0, "there is no ring " .. i) end
        tap(s, L.chapters[1]); assert.is_nil(s.view.lock)
        toRing(s, 4); assert.equal("levels", s.view.screen); assert.equal(4, s.view.dial.pick)
        tapRing(s, 4); assert.is_nil(s.view.screen); assert.equal(4, Levels.number(s.level))
    end)

    it("what has nothing to do isn't there, so a finger finds nothing either", function()
        local s = start({ open = "level:first", solved = "" }); s:_goto(nil); sounds = {}
        local L = s.view.layout
        s:touchpressed(1, centre(L.reset)); assert.is_nil(s.view.pressed); s:touchreleased(1, centre(L.reset))
        assert.is_nil(s.view.modal); assert.equal(0, #sounds)
        solve(s); sounds = {}
        s:touchpressed(1, centre(L.hint)); assert.is_nil(s.view.pressed); s:touchreleased(1, centre(L.hint))
        assert.equal(0, s.view.level.asked); assert.equal(0, #sounds)
        tap(s, L.reset); assert.equal("reset", s.view.modal.kind)              -- and now that one is
    end)

    it("before a reset there are two boards to choose from: as it is, and as it would be", function()
        local function n(mini) local c = 0; for _ in pairs(mini.grid.cells) do c = c + 1 end return c end
        local s = start({ open = "level:first", solved = "" }); s:_goto(nil)
        local own = pieces(s)
        s:_place(2, 2, "MIRROR", { orient = "NW" }); tap(s, s.view.layout.reset)
        assert.equal(own + 1, n(s.view.modal.now)); assert.equal(own, n(s.view.modal.after))
        tap(s, s.view.layout.ask[1]); assert.equal(own + 1, pieces(s))
        tap(s, s.view.layout.reset); tap(s, s.view.layout.ask[2]); assert.equal(own, pieces(s))
        s = start({ open = "mine", solved = first(12), board = "1;3,3,ORB,NE;12,5,MIRROR,NW" }); s:_goto(nil); tap(s, s.view.layout.reset)
        assert.equal(2, n(s.view.modal.now)); assert.equal(0, n(s.view.modal.after)); assert.equal(s.view.modal.now.w, s.view.modal.after.w)
        tap(s, s.view.layout.ask[1]); assert.equal(2, pieces(s)); tap(s, s.view.layout.reset); tap(s, s.view.layout.ask[2]); assert.equal(0, pieces(s))
    end)

    it("eight of ten open the next chapter", function()
        for n, open in pairs({ [7] = false, [8] = true }) do
            local s = start({ open = "level:first", solved = first(n) }); tap(s, s.view.layout.levels); tap(s, s.view.layout.chapters[2])
            assert.equal(open, s.view.dial.open); assert.equal(11, s.view.dial.pick)
            tap(s, s.view.layout.middle); assert.equal(open and 11 or 1, Levels.number(s.level))
        end
    end)

    it("the arrow back answers at its left edge too, where a swipe back begins", function()
        local s = start({ open = "level:first", solved = first(25) }); tap(s, s.view.layout.levels)
        local r = s.view.layout.back
        s:touchpressed(1, r.x + 2, r.y + r.h / 2); assert.equal("back", s.view.pressed); s:touchreleased(1, r.x + 2, r.y + r.h / 2); assert.equal("title", s.view.screen)
        tap(s, s.view.layout.levels); drag(s, 4, 400, 90, 400); assert.equal("title", s.view.screen)          -- and below it is one
    end)

    it("chapters turn by their rings and by a finger going across, and end at both ends", function()
        local s = start({ open = "level:first", solved = first(25) }); tap(s, s.view.layout.levels)
        local L = s.view.layout
        local function at() return s.view.dial.chapter end
        tap(s, L.chapters[1]); assert.equal(1, at()); drag(s, 100, 640, 200, 640); assert.equal(1, at()); tap(s, L.chapters[5]); assert.equal(5, at())
        drag(s, 100, 388, 200, 392); assert.equal(4, at())                       -- starts on the middle, and doesn't open it
        drag(s, 200, 640, 120, 640); assert.equal(5, at()); drag(s, 300, 640, 200, 640); assert.equal(6, at())        -- behind them are the endless puzzles
        drag(s, 300, 640, 200, 640); assert.equal(6, at()); drag(s, 200, 640, 300, 640); assert.equal(5, at())
        drag(s, 200, 300, 230, 300); assert.equal(5, at())                       -- too short: it goes back
        drag(s, 200, 300, 240, 460); assert.equal(5, at()); assert.is_nil(s.view.dial.drag); assert.equal("levels", s.view.screen)
        s:mousepressed(200, 300, 1, false); s:mousemoved(300, 300, 100, 0, false); s:mousereleased(300, 300, 1, false); assert.equal(4, at())
        s:touchpressed(1, 200, 300); s:touchmoved(1, 260, 300); s:focus(false); assert.is_nil(s.view.dial.drag)
        s:touchreleased(1, 260, 300); assert.equal(4, at())
    end)

    it("the board in the middle is the one on the table, or the next to solve, as they were left", function()
        local s = start({ open = "level:sides", solved = first(12), board_level_sides = "", board_level_mix = "1;4,4,MIRROR,NW" })
        s:_goto(nil); s:_place(1, 1, "MIRROR", { orient = "NW" }); s:_goto("levels")
        assert.equal(4, s.view.dial.pick); assert.equal("MIRROR", s.view.dial.mini.grid:get(1, 1).type)
        s:_turnTo(2); assert.equal(13, s.view.dial.pick); assert.is_nil(s.view.dial.mini.grid:get(1, 1))
        local id = Levels.LIST[13].id
        s:_level(13); for i = 1, 9 do if s.grid:place(i, 1, { type = s.view.layout.tray[1].type, config = s.view.configs[s.view.layout.tray[1].type] }) then break end end
        s:_edited(); local n = pieces(s); s:_open("level:first"); s:_goto("levels"); s:_turnTo(2)
        local left = 0; for _ in pairs(s.view.dial.mini.grid.cells) do left = left + 1 end
        assert.equal(n, left, id); assert.equal("first", s.level.id); assert.equal("level:first", settings.open)        -- looking changes nothing
    end)

    it("the level on the table can always be gone back to, even in a chapter that is closed", function()
        local s = start({ open = "level:stairs", solved = first(3) }); tap(s, s.view.layout.levels)
        assert.equal(5, s.view.dial.chapter); assert.is_true(s.view.dial.open)
        tap(s, s.view.layout.middle); assert.is_nil(s.view.screen); assert.equal("stairs", s.level.id)
    end)
end)

describe("Menus: a chapter opens", function()

    -- Level n on the table, the ones before it solved but for some
    local function solving(n, save)
        local s = start(save or { open = "level:" .. Levels.LIST[n].id, solved = first(n - 1) }); s:_goto(nil); solve(s)
        return s
    end

    it("shows itself at its ring on the first visit to the levels, once, and a restart before that loses nothing", function()
        local s = solving(7); assert.is_nil(settings.opened)
        s = solving(8); assert.equal(2, settings.opened); assert.is_nil(s.view.opened)
        s = start(settings); assert.equal("title", s.view.screen); tap(s, s.view.layout.gear); tap(s, s.view.layout.back); assert.equal(2, settings.opened)
        sounds = {}; tap(s, s.view.layout.levels); assert.equal(2, s.view.opened.chapter); assert.same({ "enter" }, sounds)
        assert(s.view.opened.t < 0); assert.equal(2, settings.opened); assert.same({ "enter" }, sounds); frames(s, 60); assert.is_nil(settings.opened)         -- once the circle rests
        assert.same({ "enter", "opened" }, sounds)          -- once, quietly
        tap(s, s.view.layout.gear); s:_goto("title"); tap(s, s.view.layout.levels); assert.is_nil(s.view.opened)
        s = start(settings); tap(s, s.view.layout.levels); assert.is_nil(s.view.opened)
        for n = 9, 10 do s = solving(n); s:_goto("levels"); assert.is_nil(settings.opened); assert.is_nil(s.view.opened) end
    end)

    it("waits for the next visit if nobody stayed to see it, and is over for whoever goes there", function()
        local s = solving(8); s:_goto("levels"); frames(s, 6); s:_goto(nil); assert.equal(2, settings.opened); assert.is_nil(s.view.opened)
        s:_goto("levels"); assert.is_not_nil(s.view.opened); tap(s, s.view.layout.chapters[2]); assert.equal(2, s.view.dial.chapter)       -- it was open all along
        assert.is_true(s.view.dial.open); assert.is_nil(s.view.opened); assert.is_nil(settings.opened)
    end)

    it("a double tap on what opens something: the second one doesn't count for what is there then", function()
        -- On the way from the last level to the levels, the next tap would be on another chapter, and the sign of the endless puzzles never seen
        local s = solving(50, { open = "level:" .. Levels.LIST[50].id, solved = first(49), endless_open = 0 }); frames(s, 40)
        local x, y = centre(s.view.layout.next); for _ = 1, 2 do s:touchpressed(1, x, y); s:touchreleased(1, x, y); frames(s, 4) end
        assert.equal("levels", s.view.screen); assert.equal(5, s.view.dial.chapter); assert.equal(6, s.view.opened.chapter); frames(s, 60); assert.is_nil(settings.opened)
        -- A short while later the same place is like any other, and another place is at once
        s = start({ open = "level:first", solved = first(20) }); tap(s, s.view.layout.levels); local c = s.view.layout.chapters; tap(s, c[2]); assert.equal(2, s.view.dial.chapter); tap(s, c[3]); assert.equal(3, s.view.dial.chapter)
        -- Somebody who looks at another chapter meanwhile is shown the new one the next time
        s = solving(8); s:_goto("levels"); tap(s, s.view.layout.chapters[3]); assert.equal(2, settings.opened); s:_goto("title"); s:_goto("levels"); assert.equal(2, s.view.opened.chapter)
        -- A puzzle nobody has seen isn't skipped
        s = start({ open = "level:first", solved = first(50) }); s:_open("level:endless_easy"); frames(s, 20); local n = s.level.n; x, y = centre(s.view.layout.skip)
        for _ = 1, 2 do s:touchpressed(1, x, y); s:touchreleased(1, x, y); frames(s, 4) end; assert.equal(n + 1, s.level.n)
        frames(s, 20); s:touchpressed(1, x, y); s:touchreleased(1, x, y); assert.equal(n + 2, s.level.n)
    end)

    it("a tap on a Mirror of a board that was left solved takes nothing away, also before its rings are lit again", function()
        local s = solving(1); s:_goto("title"); s = start(settings); s:_goto(nil); assert.is_nil(s.view.won)
        local at = Levels.read(s.level).solution[1]; local was = s.grid:get(at.x, at.y).config.orient
        s:_tapPiece(at.x, at.y); assert.equal(was, s.grid:get(at.x, at.y).config.orient); frames(s, 60); assert.is_not_nil(s.view.won)
        s:_tapPiece(at.x, at.y); s:_tapPiece(at.x, at.y); assert.not_equal(was, s.grid:get(at.x, at.y).config.orient)          -- once more is meant
    end)

    it("not for what was open already: an older save, a level solved again, the last chapter, and with all of it open", function()
        local s = start({ open = "level:first", solved = first(9) }); tap(s, s.view.layout.levels); assert.is_nil(s.view.opened)
        s = solving(3, { open = "level:sides", solved = first(8) }); assert.is_nil(settings.opened)
        s = solving(50); assert.is_nil(settings.opened)          -- who had the endless puzzles from build 232 on isn't shown them again
        Levels.allOpen = true
        local ok, err = pcall(function()
            s = solving(8); assert.is_nil(settings.opened); settings.opened = 2; s:_goto("levels"); assert.is_nil(s.view.opened)
        end)
        Levels.allOpen = nil; assert(ok, err)
        for _, odd in ipairs({ "", 0, 9, "2" }) do s = start({ open = "level:first", solved = first(8), opened = odd }); tap(s, s.view.layout.levels); frames(s, 60); assert.is_nil(s.view.opened) end
    end)
end)

describe("Menus: the dial", function()

    -- Level 26 on the table, at the sixth place; 21 to 25 are solved, 27 and 28 open, 29 and 30 closed
    local function dial(save)
        local s = start(save or { open = "level:" .. Levels.LIST[26].id, solved = first(25) })
        tap(s, s.view.layout.levels); frames(s, 60); sounds = {}
        return s, s.view.dial
    end
    local function count(name) local n = 0; for _, one in ipairs(sounds) do if one == name then n = n + 1 end end return n end

    it("comes to rest with a small turn when it opens, with the player's level at the arrow; not with Reduce motion", function()
        local s = start({ open = "level:" .. Levels.LIST[26].id, solved = first(25) }); sounds = {}; tap(s, s.view.layout.levels)
        local d = s.view.dial; assert(d.at > 6.3 and d.pick == 26); frames(s, 60); assert.equal(6, d.at); assert.equal(26, d.pick)
        assert.equal(0, count("ratchet"))
        local x, y = Layout.ring(s.view.layout, d.at, 6); assert(math.abs(x - 195) < 0.01 and y < s.view.layout.dial.y - 100, "at the top")
        s = start({ open = "level:first", solved = "first", reduce_motion = 1 }); tap(s, s.view.layout.levels); assert.equal(1, s.view.dial.at)
    end)

    it("turns one to one with a finger, with a notch and another board for every level", function()
        local s, d = dial()
        local x, y = around(s, 100, 36 * 3); assert(math.abs(d.at - 3) < 1e-6, "at " .. d.at)
        assert.equal(23, d.pick); assert.equal(Levels.read(Levels.LIST[23]).fixed, d.mini.fixed); assert.equal(3, count("ratchet"))
        frames(s, 10); s:touchreleased(1, x, y); frames(s, 60); assert.equal(3, d.at); assert.equal(23, d.pick); assert.equal("levels", s.view.screen)
        -- Not quite there: it goes on to the nearest, and a little back again
        x, y = around(s, 100, 36 * 0.8); frames(s, 10); s:touchreleased(1, x, y); local least = 9
        for _ = 1, 60 do frames(s); least = math.min(least, d.at) end
        assert.equal(2, d.at); assert(least < 2 and least > 1.9, "no swing: " .. least); assert.equal(22, d.pick)
        -- Past the end of the circle it goes on with the other end
        x, y = around(s, 100, 36 * 3); frames(s, 10); s:touchreleased(1, x, y); frames(s, 60); assert.equal(9, d.at); assert.equal(29, d.pick)
    end)

    it("a flick goes on for a few levels, and a touch stops it there without playing anything", function()
        local s, d = dial()
        local x, y = around(s, 100, -54, 6); s:touchreleased(1, x, y); assert.equal("flick", d.how); assert(math.abs(d.to - 7.5) >= 1.4, "to " .. d.to)
        local to = Dial.wrap(d.to); frames(s, 90); assert.equal(to, d.at); assert.equal(20 + to, d.pick)
        x, y = around(s, 100, 54, 6); s:touchreleased(1, x, y); frames(s, 3); local was, middle = d.at, d.to
        tapRing(s, Dial.wrap(d.at)); assert.equal("levels", s.view.screen); frames(s, 60); assert(d.at ~= Dial.wrap(middle) and math.abs(d.at - Dial.wrap(was)) <= 1)
        s = start({ open = "level:" .. Levels.LIST[26].id, solved = first(25), reduce_motion = 1 }); tap(s, s.view.layout.levels); d = s.view.dial
        x, y = around(s, 100, 54, 6); s:touchreleased(1, x, y)
        local low, high = d.to, d.at; assert(math.abs(d.to - 4.5) <= 0.5); frames(s, 1)
        for _ = 1, 30 do assert(d.at >= math.min(low, high) - 1e-6 and d.at <= math.max(low, high) + 1e-6, "it swings"); frames(s) end
    end)

    it("a tap on another ring turns it to the arrow the short way, and counts at once; a second one there plays it", function()
        local s, d = dial()
        tapRing(s, 8); assert.equal(28, d.pick); assert.equal(8, d.to); assert.equal(1, count("ratchet"))
        frames(s, 60); assert.equal(8, d.at); assert.equal(1, count("ratchet")); assert.equal("levels", s.view.screen)     -- what went by was never shown
        tapRing(s, 1); assert.equal(11, d.to); frames(s, 60); assert.equal(1, d.at); assert.equal(21, d.pick)           -- over the end
        tapRing(s, 1); assert.is_nil(s.view.screen); assert.equal(21, Levels.number(s.level))
        s, d = dial(); tapRing(s, 7); tap(s, s.view.layout.middle); assert.equal(27, Levels.number(s.level))               -- not even a frame between
        s, d = dial(); local x, y = ringAt(s, 4)
        for _ = 1, 2 do s:touchpressed(1, x, y); frames(s, 3); s:touchreleased(1, x, y); frames(s, 3) end
        assert.is_nil(s.view.screen); assert.equal(24, Levels.number(s.level))                                         -- twice in the same place
    end)

    it("one tooth for every level that comes to the middle, however it gets there, and none for anything else", function()
        local Haptics = require "game.haptics"; local play, felt = Haptics.play, {}
        Haptics.play = function(name) felt[#felt + 1] = name end
        local ok, err = pcall(function()
            local function picks(s, d, fn)                       -- how often another level came to the middle, by looking every frame
                local pick, n, real = d.pick, 0, s._pick
                s._pick = function(self, to) if to ~= self.view.dial.pick then n = n + 1 end; return real(self, to) end
                felt, sounds = {}, {}; fn(); s._pick = nil
                assert.equal(n, count("ratchet")); assert.equal(n, #felt); for _, name in ipairs(felt) do assert.equal("pick", name) end
                return n
            end
            local s, d = dial()
            assert.equal(1, picks(s, d, function() tapRing(s, 2); frames(s, 90) end)); assert.equal(22, d.pick)
            assert.equal(3, picks(s, d, function() local x, y = around(s, 100, -36 * 3); frames(s, 10); s:touchreleased(1, x, y); frames(s, 60) end)); assert.equal(25, d.pick)
            -- Caught on its way: nothing more, and the middle has what is at the arrow
            local x, y = around(s, 100, 54, 6); s:touchreleased(1, x, y); frames(s, 6); assert.is_true(Dial.coasts(d))
            assert.equal(0, picks(s, d, function() s:touchpressed(1, ringAt(s, 1)); frames(s, 20) end)); s:touchreleased(1, ringAt(s, 1)); frames(s, 60)
            -- Taken hold of while it is on its way to a ring that was tapped: the finger has it now
            toRing(s, 6); tapRing(s, 2); frames(s, 3); x, y = around(s, 100, 9, 3); assert.equal(20 + Dial.wrap(d.notch), d.pick); s:touchreleased(1, x, y); frames(s, 60); assert.equal(20 + d.at, d.pick)
            -- A no is a no and nothing else
            toRing(s, 6); felt, sounds = {}, {}; tapRing(s, 9); frames(s, 60); assert.same({ "reject" }, felt); assert.same({ "reject" }, sounds); assert.equal(29, d.pick)
            math.randomseed(3)
            for _ = 1, 40 do picks(s, d, function() local px, py = around(s, math.random(360), math.random(-200, 200), math.random(2, 12)); s:touchreleased(1, px, py); frames(s, 80) end) end
        end)
        Haptics.play = play; assert(ok, err)
    end)

    it("closed ones turn along: a lock in the middle, and what is missing lights up", function()
        local s, d = dial()
        local x, y = around(s, 100, -36 * 3); assert.equal(29, d.pick); assert.is_nil(d.mini); assert.is_nil(s.view.lock)
        frames(s, 10); s:touchreleased(1, x, y); for _ = 1, 60 do if s.view.lock then break end frames(s) end
        assert.is_not_nil(s.view.lock); frames(s, 90); assert.is_nil(s.view.lock)
        tap(s, s.view.layout.middle); assert.equal("reject", sounds[#sounds]); assert.is_not_nil(s.view.lock); assert.equal("levels", s.view.screen)
        toRing(s, 8); assert.is_not_nil(d.mini); assert.is_nil(s.view.lock)
        -- A chapter that is closed has no circle to turn
        tap(s, s.view.layout.chapters[4]); around(s, 100, 72); assert.is_nil(s.spin); s:touchreleased(1, 0, 0)
    end)

    it("across the middle it is still another chapter, and that isn't turned", function()
        local s = dial(); local x, y = around(s, 100, 36); frames(s, 10); s:touchreleased(1, x, y); assert.equal(3, s.view.dial.chapter)
        drag(s, 180, 383, 280, 385); assert.equal(2, s.view.dial.chapter); assert.equal(1, s.view.dial.at); assert.equal(11, s.view.dial.pick)
    end)

    it("a second finger does nothing meanwhile, and a call puts it to rest where it is", function()
        local s, d = dial()
        local x, y = around(s, 100, 36 * 1.3); local at = d.at
        for _, r in ipairs({ s.view.layout.middle, s.view.layout.back, s.view.layout.chapters[1] }) do
            local bx, by = centre(r); s:touchpressed(2, bx, by); s:touchmoved(2, bx + 60, by); frames(s, 2); s:touchreleased(2, bx + 60, by)
        end
        s:touchpressed(2, ringAt(s, 1)); s:touchreleased(2, ringAt(s, 1))
        assert.equal(at, d.at); assert.equal("levels", s.view.screen); assert.equal(3, s.view.dial.chapter); assert.is_true(d.held)
        s:focus(false); assert.is_nil(s.spin); assert.is_false(d.held); frames(s, 60); assert.equal(5, d.at); assert.equal(25, d.pick)
        s:touchmoved(1, 40, 300); s:touchreleased(1, 40, 300); frames(s, 5); assert.equal(5, d.at)               -- that finger is forgotten
        x, y = around(s, 100, 36 * 1.3, 4); s:touchcancelled(1); assert.is_nil(s.spin); assert.equal("settle", d.how); frames(s, 60); assert.equal(4, d.at)
        -- The same finger down again without having left; and two that would pinch leave the board behind alone
        around(s, 100, 20); s:touchpressed(1, centre(s.view.layout.chapters[1])); s:touchreleased(1, centre(s.view.layout.chapters[1])); assert.equal(1, s.view.dial.chapter)
        local cs = s.cam.cs; s:touchpressed(1, 180, 383); s:touchpressed(2, 210, 383); s:touchmoved(1, 175, 330); s:touchmoved(2, 215, 440); frames(s, 5); assert.equal(cs, s.cam.cs)
        s:touchreleased(1, 175, 330); s:touchreleased(2, 215, 440)
    end)

    it("a mouse turns it too, and every flick ends on a level", function()
        local s, d = dial(); local c = s.view.layout.dial
        s:mousepressed(c.x, c.y + c.r, 1, false); s:mousemoved(c.x - c.r, c.y, 0, 0, false); frames(s, 10); s:mousereleased(c.x - c.r, c.y, 1, false)
        frames(s, 90); assert(d.at == 3 or d.at == 4); assert.equal(20 + d.at, d.pick)
        math.randomseed(5)
        for _ = 1, 60 do
            local x, y = around(s, math.random(360), math.random(-200, 200), math.random(2, 12)); s:touchreleased(1, x, y); frames(s, math.random(0, 40))
        end
        frames(s, 200); assert.equal(math.floor(d.at), d.at); assert(d.at >= 1 and d.at <= 10); assert.equal(20 + d.at, d.pick); assert.equal("levels", s.view.screen)
    end)

    it("small boards that were looked at are kept, a limited number, and none longer than a visit", function()
        local Mini = require "game.miniature"
        local real, made = Mini.ofLevel, 0
        Mini.ofLevel = function(...) made = made + 1; return real(...) end
        local ok, err = pcall(function()
            local s, d = dial({ open = "level:first", solved = first(50) }); made = 0
            local x, y = around(s, 100, 360, 60); frames(s, 10); s:touchreleased(1, x, y); assert.equal(9, made); assert.equal(1, d.pick)
            x, y = around(s, 100, -360, 60); frames(s, 10); s:touchreleased(1, x, y); assert.equal(9, made)
            for i = 1, 5 do tap(s, s.view.layout.chapters[i]); x, y = around(s, 100, 360, 60); frames(s, 10); s:touchreleased(1, x, y) end
            assert(#s.minis <= 12, "keeps " .. #s.minis)
            s:_goto(nil); s:_place(2, 2, "MIRROR", { orient = "NW" }); s:_goto("levels"); assert.is_not_nil(s.view.dial.mini.grid:get(2, 2))
        end)
        Mini.ofLevel = real; assert(ok, err)
    end)
end)

describe("Menus: the sandbox", function()

    local function set(n) local out = {}; for i = 1, n do out[Levels.LIST[i].id] = true end return out end
    local function names(list) return table.concat(list, " ") end
    local function onTitle(n, more)
        local save = { open = "level:" .. Levels.LIST[math.min(50, n + 1)].id, solved = first(n) }
        for k, v in pairs(more or {}) do save[k] = v end
        return start(save)
    end
    local FOUR = "BOOSTER,MIRROR,ORB,SOURCE"               -- a Boost is on the board of the third level

    it("is earned with level 7, and has the pieces of the levels that are solved", function()
        for n, pieces in pairs({ [7] = "SOURCE MIRROR ORB BOOSTER", [13] = "SOURCE MIRROR ORB BOOSTER", [14] = "SOURCE MIRROR ORB PRISM BOOSTER",
            [21] = "SOURCE MIRROR ORB PRISM BOOSTER", [22] = "SOURCE MIRROR ORB PRISM BOOSTER WALL", [50] = "SOURCE MIRROR ORB PRISM BOOSTER WALL" }) do
            assert.is_true(Sandbox.isOpen(set(n))); assert.equal(pieces, names(Sandbox.pieces(set(n))), n .. " solved")
            local s = onTitle(n); tap(s, s.view.layout.other); assert.is_nil(s.level)
            local tray = {}; for i, r in ipairs(s.view.layout.tray) do tray[i] = r.type end; assert.equal(pieces, names(tray))
            local L = s.view.layout; assert(math.abs(L.tray[1].x + L.tray[#tray].x + L.tray[#tray].w - L.sw) < 0.01, "the tray isn't in the middle")
        end
        assert.is_false(Sandbox.isOpen(set(6))); assert.is_false(Sandbox.isOpen({}))
        assert.is_true(Sandbox.isOpen({ loop = true }), "whoever left 7 out isn't left out")
        assert.is_true(Sandbox.isOpen({ first = true, threeways = true }), "a level that is gone has earned it as well")
    end)

    -- turns, crossing, wall and the others were in the first chapter, before the sandbox
    it("isn't earned by a level that is gone and was before it", function()
        for id in ("detour three turns crossing wall corner tangle"):gmatch("%S+") do assert.is_false(Sandbox.isOpen({ first = true, [id] = true }), id) end
    end)

    -- V13, for saves of build 228: it came with Mix then, and had Orb and Block from levels that are gone
    it("is there for whoever had it before the chapters were cut anew, with all its pieces", function()
        local function set(ids) local out = {}; for id in ids:gmatch("%S+") do out[id] = true end; return out end
        assert.is_true(Sandbox.isOpen(set("first turns sides crossing wall again corner tangle mix"))); assert.is_false(Sandbox.isOpen(set("first mix held")))
        assert.is_true(Sandbox.isOpen(set("g_three")))
        assert.equal("SOURCE MIRROR ORB WALL", table.concat(Sandbox.pieces(set("first turns sides crossing wall again corner tangle firstcome keepout")), " "))
        assert.equal("SOURCE MIRROR ORB PRISM", table.concat(Sandbox.pieces(set("first sides pair")), " "))
    end)
    it("remembers from where its board was seen, also after the app was closed, and on another screen", function()
        local function near(a, b, off) assert(math.abs(a - b) <= (off or 0.02), a .. " and " .. b) end
        local s = start({ open = "mine", solved = first(12) }); s:_goto(nil)
        s.cam:zoomAt(100, 200, 60, 0.01); frames(s, 5); local x, y, cs = s.cam:view(); near(60, cs)
        s:focus(false); s = start(settings); s:_goto(nil); local x2, y2, cs2 = s.cam:view(); near(x, x2); near(y, y2); near(cs, cs2)
        -- Over the title and a level and back; what a level does with its camera is its own
        s:_goto("title"); tap(s, s.view.layout.resume); assert.equal(s.cam.homeCs, s.cam.cs); s.cam:zoomAt(200, 300, 70, 0.01); frames(s, 5)
        s:_goto("title"); tap(s, s.view.layout.other); x2, y2, cs2 = s.cam:view(); near(x, x2); near(y, y2); near(cs, cs2)
        -- While it still zooms, it is where it goes
        s.cam:zoomAt(195, 300, 48, 0.2); s:focus(false); assert(settings.camera:find(",48.00$"), settings.camera)
        -- Another size: the same square in the middle, as far as the edges allow, and nothing beyond them
        s = start(settings); s:_goto(nil); x, y = s.cam:view(); s:onResize(430, 850); x2, y2, cs2 = s.cam:view(); near(48, cs2); near(x, x2, 0.6); near(y, y2, 1.5)
        s:onResize(1024, 1366); s:focus(false); assert(s.cam.cs >= s.cam.minCs and s.cam.cs <= s.cam.maxCs)
        -- All of it stays all of it
        settings.camera = nil; s:onResize(390, 766); s.cam:zoomAt(195, 300, 1, 0.01); frames(s, 5); s:focus(false); assert(settings.camera:find(",12.19$"), settings.camera)
        s = start(settings); near(s.cam.minCs, s.cam.cs, 0.01); s:onResize(375, 667); assert.equal(s.cam.minCs, s.cam.cs)
        for _, bad in ipairs({ "", "x", "1,2", "nan,1,2", "9999,-50,500" }) do settings.camera = bad; s = start(settings); assert(s.cam.cs >= s.cam.minCs and s.cam.cs <= s.cam.maxCs); local lo, hi = s.cam:boundsX(s.cam.cs); assert(s.cam.x >= lo - 0.01 and s.cam.x <= hi + 0.01) end
    end)

    it("what is built far out is in its small picture as well, on the title and before a reset", function()
        local Mini = require "game.miniature"
        local text = "1;-5,-5,MIRROR,NE;22,26,ORB,E;5,5,MIRROR,NW"
        local n = 0; for _ in pairs(Mini.ofBoard(text).grid.cells) do n = n + 1 end; assert.equal(3, n)
        local s = start({ open = "mine", solved = first(12), board = "1;-6,-6,MIRROR,NE;-5,-6,MIRROR,NW" }); n = 0
        s:_goto("title"); for _ in pairs(s.view.other.grid.cells) do n = n + 1 end; assert.equal(2, n)
    end)

    it("a board left with all of it in sight, when it was 16 by 20, is seen from as near as then", function()
        local s = start({ open = "mine", solved = first(12), board = "1;5,5,MIRROR,NE", camera = "8.00,10.00,0.00" }); s:_goto(nil)
        assert.equal(s.cam.homeCs, s.cam.cs)
    end)

    it("is seen from near enough to begin with, in the middle of what is there", function()
        local function look(board)
            local s = start({ open = "mine", solved = first(12), board = board }); s:_goto(nil)
            for key in pairs(s.grid.cells) do
                local x, y = s.cam:cellCentre(tonumber(key:match("^%d+")), tonumber(key:match("%d+$")))
                assert(Layout.hit(s.view.layout.play, x, y), key .. " isn't in sight")
            end
            return s, s.cam:view()
        end
        local s, x, y, cs = look(""); assert(cs > 43 and cs < 45, "at " .. cs); assert(math.abs(x - 8) < 0.01 and math.abs(y - 10) < 0.01)
        s, x, y, cs = look("1;6,6,ORB,NE;8,8,MIRROR,NW"); assert(cs > 43 and math.abs(x - 6.5) < 0.01 and y < 8)
        s, x, y, cs = look("1;1,1,ORB,NE;16,20,MIRROR,NW"); assert(cs > 20 and cs < 24)          -- all that is built, or something would be missing
        s, x, y, cs = look("1;3,9,ORB,NE;14,9,MIRROR,NW"); assert(cs > 24 and cs < 43)
    end)

    it("before that its place is empty, and nothing can be touched there", function()
        local s = onTitle(6); local L = s.view.layout
        assert.is_nil(s.view.other); assert.is_nil(s.view.unveil); assert.is_nil(settings.unveiled)
        for x = L.resume.x + L.resume.w + 10, L.sw - 2, 4 do s:touchpressed(1, x, L.resume.y + 40); s:touchreleased(1, x, L.resume.y + 40) end
        assert.equal("title", s.view.screen); assert.equal(7, Levels.number(s.level))
        s:onResize(375, 667); tap(s, s.view.layout.other); assert.equal("title", s.view.screen); tap(s, s.view.layout.resume); assert.is_nil(s.view.screen)
    end)

    it("is unveiled the next time on the title and not in the level, once, with everything there to touch from the first frame", function()
        local s = start({ open = "level:share", solved = first(6) }); assert.is_nil(s.view.unveil); s:_goto(nil); solve(s)
        assert.is_nil(s.view.unveil); assert.is_nil(settings.unveiled); assert(not table.concat(sounds, " "):find("unlock"))
        tap(s, s.view.layout.home); assert.is_nil(s.view.unveil); tap(s, s.view.layout.back)
        local u = s.view.unveil; assert.is_true(u.whole); assert.equal(4, #u.pieces); assert.equal("unlock", sounds[#sounds]); assert.equal(FOUR, settings.unveiled)
        tap(s, s.view.layout.other); assert.is_nil(s.level); assert.is_nil(s.view.unveil)
        s:back(); assert.is_nil(s.view.unveil); frames(s, 20); tap(s, s.view.layout.other); s:back(); s:back(); assert.is_nil(s.view.unveil)
        -- Closed in the middle of it: it was there
        s = onTitle(7); assert.is_not_nil(s.view.unveil); frames(s, 20); s:focus(false)
        s = start(settings); assert.is_nil(s.view.unveil); assert.is_not_nil(s.view.other); assert.equal(0, #sounds)
    end)

    it("a Prism and a Block join it later, without a word", function()
        local s = onTitle(14, { unveiled = FOUR }); assert.equal("PRISM", names(s.view.unveil.pieces)); assert.is_false(s.view.unveil.whole); assert.equal(0, #sounds)
        s = start(settings); assert.is_nil(s.view.unveil)
        s = onTitle(22, { unveiled = FOUR .. ",PRISM" }); assert.equal("WALL", names(s.view.unveil.pieces)); assert.is_false(s.view.unveil.whole)
        s = onTitle(13, { unveiled = FOUR }); assert.is_nil(s.view.unveil)
    end)

    it("a later piece is heard as it lands, but no hand has put it there, so none feels it", function()
        local Haptics, Unveil = require "game.haptics", require "game.unveil"; local play, landing, felt = Haptics.play, Unveil.landing, {}
        Haptics.play = function(name) felt[#felt + 1] = name end; Unveil.landing = function() return 0.5 end          -- known once it has been drawn
        local s = onTitle(14, { unveiled = FOUR }); frames(s, 60); Haptics.play, Unveil.landing = play, landing
        assert.is_true(s.view.unveil.landed); assert.same({ "drop" }, sounds); assert.equal(0, #felt)
    end)

    it("play.bat has it all from the start, and nothing to unveil", function()
        Levels.allOpen = true
        local ok, err = pcall(function()
            local s = onTitle(0, { known = "place" }); assert.is_not_nil(s.view.other); assert.is_nil(s.view.unveil); assert.is_nil(settings.unveiled)
            tap(s, s.view.layout.other); assert.equal(6, #s.view.layout.tray)
        end)
        Levels.allOpen = nil; assert(ok, err)
    end)

    it("its light has a way from nearly every board, goes only where light can go, and ends at the place", function()
        local Mini, Unveil, none = require "game.miniature", require "game.unveil", 0
        for _, size in ipairs({ { 375, 667 }, { 390, 766 } }) do
            local L = Layout.compute(size[1], size[2], 7, 9)
            for n = 7, 50 do
                local mini = Mini.ofLevel(Levels.LIST[n]); Mini.draw(mini, {}, L.door)
                local way = Unveil.findWay(mini, L.other)
                if not way then none = none + 1
                else
                    local last = way[#way]; assert.equal("S", last.dir); assert(math.abs(last.y + last.length - L.other.y) < 0.01)
                    assert(last.x > L.other.x and last.x < L.other.x + L.other.w)
                    for _, c in ipairs(way.corners) do assert(c.orient and c.x >= 12 and c.x <= size[1] - 12, "level " .. n .. ": a Mirror at " .. c.x) end
                end
            end
        end
        assert(none <= 16, none .. " without a way")
    end)
end)

describe("Menus: solved, and on", function()

    it("Next goes on in every case", function()
        local function after(id, done) local s = start({ open = "level:" .. id, solved = done }); s:_goto(nil); solve(s); frames(s, 12); return s end
        local s = after(Levels.LIST[26].id, first(25)); assert.is_nil(s.view.won.chapter)
        tap(s, s.view.layout.next); assert.equal(27, Levels.number(s.level)); assert.is_nil(s.view.won)
        s = after("friend", first(9)); assert.equal(1, s.view.won.chapter)                 -- the last of its chapter
        tap(s, s.view.layout.next); assert.equal(11, Levels.number(s.level))
        s = after("stairs", first(49)); tap(s, s.view.layout.next); assert.equal("levels", s.view.screen); assert.equal(5, s.view.dial.chapter)
        s = after("first", ""); tap(s, s.view.layout.next); assert.equal(2, Levels.number(s.level))
        -- One that was solved before: the way on is there again without any fanfare
        s:_open("level:first"); sounds = {}; frames(s, 120); assert.is_true(s.view.won.quiet); assert.equal(0, #sounds)
        tap(s, s.view.layout.next); assert.equal(2, Levels.number(s.level))
    end)

    it("Next waits while a piece is in the hand, the tray makes room for it, and what is solved stays solved", function()
        local s = start({ open = "level:faster", solved = first(41) }); s:_goto(nil); solve(s)
        local L = s.view.layout
        assert.is_not_nil(Layout.nextOf(s.view))
        local spare; for _, r in ipairs(L.tray) do if s:_left(r.type) > 0 then spare = r end end
        tap(s, spare); assert.equal(spare.type, s.view.armed)          -- it still lies where the way on comes up: whoever reaches for it gets it
        tap(s, spare); assert.is_nil(s.view.armed); assert.equal("faster", s.level.id); frames(s, 12)
        assert(spare.x + spare.w <= L.next.x, "the tray should have made room")
        tap(s, spare); assert.equal(spare.type, s.view.armed); assert.is_not_nil(Layout.nextOf(s.view)); tap(s, spare)
        local x, y = centre(spare); s:touchpressed(1, x, y); s:touchmoved(1, x, y - 60); assert.is_not_nil(s.view.drag); assert.is_nil(Layout.nextOf(s.view))
        s:back(); assert.is_not_nil(Layout.nextOf(s.view))
        local home = spare.x; s:_reset(); assert.is_nil(s.view.won); assert.is_nil(Layout.nextOf(s.view)); assert(settings.solved:find("faster"))
        frames(s, 12); assert(spare.x > home, "and come back")
    end)

    it("a level solved while the glass asks keeps its credit whatever the answer", function()
        for i, solvedAfter in ipairs({ true, false }) do
            local s = start({ open = "level:first", solved = "" }); s:_goto(nil)
            Levels.solve(s.level, s.grid); s:_edited(); tap(s, s.view.layout.reset); assert.equal("reset", s.view.modal.kind)
            frames(s, 120); assert.is_not_nil(s.view.won); assert.is_not_nil(s.view.modal)
            tap(s, s.view.layout.ask[i])
            assert.equal(solvedAfter, s.view.won ~= nil); assert.equal("first", settings.solved)
        end
    end)
end)

Save.get, Save.set, Save.flush, Sounds.play = real.get, real.set, real.flush, real.play
package.loaded["game.renderer"], package.loaded["game.scene"] = saved.renderer, saved.scene

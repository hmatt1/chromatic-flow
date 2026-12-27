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
local Sounds = require "game.sounds"

local real = { get = Save.get, set = Save.set, flush = Save.flush, play = Sounds.play }
local settings, sounds

-- The game as it starts with this save
local function start(save)
    settings, sounds = save or {}, {}
    Screen.w, Screen.h = 390, 766
    Save.get, Save.flush = function(k) return settings[k] end, function() end
    Save.set = function(k, v) settings[k] = v end
    Sounds.play = function(n) assert(Sounds.EVENTS[n], "no such sound: " .. tostring(n)); sounds[#sounds + 1] = n end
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
        s = start({ open = "mine", board = "1;3,3,ORB,NE;5,5,MIRROR,NW" }); assert.equal("title", s.view.screen)
        tap(s, s.view.layout.resume); assert.is_nil(s.level); assert.equal(2, pieces(s))
        -- Before anything was ever opened, but not new
        s = start({ solved = "first" }); assert.equal("title", s.view.screen); assert.equal("first", s.level.id)
        s = start({ known = "place" }); assert.equal("title", s.view.screen)
    end)

    it("the title waits: no sound over it, and nothing between it and the board", function()
        local s = start({ open = "level:heartbeat", solved = first(41) })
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
        local s = start({ open = "level:sides", solved = first(2) })
        local L = s.view.layout
        tap(s, L.gear); assert.equal("settings", s.view.screen); tap(s, L.back); assert.equal("title", s.view.screen)
        tap(s, L.levels); assert.equal("levels", s.view.screen); assert.equal(1, s.view.dial.chapter)
        tap(s, L.chapters[2]); assert.equal(2, s.view.dial.chapter)
        s:back(); assert.equal("title", s.view.screen); s:back(); assert.equal("title", s.view.screen)
        tap(s, L.resume); tap(s, s.view.layout.home); assert.equal("levels", s.view.screen); assert.equal(3, s.view.dial.pick)
        tap(s, L.back); tap(s, L.other); assert.is_nil(s.view.screen); assert.is_nil(s.level); assert.equal("mine", settings.open)
        tap(s, s.view.layout.home); assert.equal("title", s.view.screen)
        tap(s, s.view.layout.door); assert.is_nil(s.view.screen); assert.is_nil(s.level)                     -- the one that is there already
        s:back(); tap(s, s.view.layout.levels); assert.equal(1, s.view.dial.chapter); assert.equal(3, s.view.dial.pick)
        tap(s, s.view.layout.middle); assert.equal("sides", s.level.id)
    end)

    it("the title shows the board as it was left, running, and a tap on it goes there", function()
        -- Level 42 needs a machine that flashes: what runs on the title must not touch the real one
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
        s, door = look({ open = "mine", solved = first(2), board = "1;9,9,ORB,NE;11,12,MIRROR,NW" })
        assert.is_nil(s.level); assert.is_true(door.clip); assert.equal(7, door.w)                             -- only the part in use
        local n = 0; for _ in pairs(door.grid.cells) do n = n + 1 end; assert.equal(2, n)
        look({ open = "mine", solved = first(2), board = "" })
        -- Coming back with something new on it
        s = start({ open = "level:first" }); s:_goto(nil); s:_place(2, 2, "MIRROR", { orient = "NW" }); s:_goto("title")
        assert.equal("MIRROR", s.view.door.grid:get(2, 2).type)
    end)

    it("beside it is the other board: one's own from a level, and the level that is next from there", function()
        local s = start({ open = "level:sides", solved = first(4), board = "1;3,3,ORB,NE" })
        assert.is_not_nil(next(s.view.other.grid.cells)); tap(s, s.view.layout.other); assert.is_nil(s.level); assert.equal(1, pieces(s))
        s:_goto("title"); assert.is_nil(s.view.other); frames(s, 2)                   -- the way on, with its number
        tap(s, s.view.layout.other); assert.equal(5, Levels.number(s.level)); assert.is_nil(s.view.screen)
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
        local s = start({ open = "level:memory", solved = first(47) }); s:_goto(nil)
        local own = Levels.read(s.level).rings[1].target
        local p = Levels.read(s.level).solution[1]; frames(s, 60 * 4)
        s:_place(p.x, p.y, p.type, {}); frames(s, 60 * 4); s:_delete(p.x, p.y); frames(s, 60 * 6)
        local ring = s.goals.rings[1]; assert.equal(2, s.goals:count(ring)); assert.not_equal(own, ring.target)
        assert.equal(own, Levels.read(s.level).rings[1].target)
        s:_goto("levels"); local mini = s.view.dial.mini; assert.same(ring.target, mini.grid.holes[1].target)
    end)

    it("the glass before a reset keeps showing the board that was, while it fades", function()
        local s = start({ open = "level:first" }); s:_place(4, 6, "MIRROR", { orient = "NW" }); frames(s, 2); s:_button("reset")
        local now = s.view.modal.now; assert.is_not_nil(now.grid:get(4, 6)); assert.equal(Levels.read(s.level).fixed, now.fixed)
        s:_button("reset_yes"); assert.is_nil(s.grid:get(4, 6)); assert.is_not_nil(now.grid:get(4, 6))
    end)

    it("a board that brings the game down twice in a row is put back, and nothing else is lost", function()
        local save = { open = "level:sides", solved = first(4), board = "1;3,3,ORB,NE", board_level_sides = "1;4,4,MIRROR,NW", crashed = 1 }
        local s = start(save); assert.equal("1;4,4,MIRROR,NW", settings.board_level_sides); frames(s, 60 * 11); assert.equal(0, settings.crashed)
        save.crashed, save.board_level_sides = 2, "1;4,4,MIRROR,NW"
        s = start(save); assert.equal("", settings.board_level_sides); assert.equal(first(4), settings.solved); assert.equal("1;3,3,ORB,NE", settings.board); assert.equal(3, Levels.number(s.level))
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
            on("rings", 2); assert.equal("turns", s.level.id); assert.is_nil(s.view.screen)
            on("tray", 1); assert.equal("MIRROR", s.view.armed)                     -- the new board is there to play
            frames(s, wait); local x, y = s.cam:cellCentre(2, 2); s:touchpressed(1, x, y); s:touchreleased(1, x, y); assert.is_not_nil(s.grid:get(2, 2))
            on("reset"); assert.is_not_nil(s.view.modal); on("ask", 2); assert.is_nil(s.view.modal); assert.is_nil(s.grid:get(2, 2))
            on("home"); on("back"); on("resume"); on("hint"); assert.equal(1, s.view.level.asked)
            solve(s); tap(s, s.view.layout.next); assert.equal("sides", s.level.id)     -- Next in the frame it is solved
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
        tap(s, s.view.layout.next); assert.equal("turns", s.level.id)
    end)
end)

describe("Menus: levels", function()

    it("rings open their level; one that is closed shows what is missing for it", function()
        local s = start({ open = "level:first", solved = first(1) }); tap(s, s.view.layout.levels)
        local L = s.view.layout
        tap(s, L.rings[5]); assert.equal("levels", s.view.screen); assert.equal("reject", sounds[#sounds])
        assert.is_not_nil(s.view.lock); frames(s, 60 * 2); assert.is_nil(s.view.lock)
        tap(s, L.chapters[2]); assert.is_false(s.view.dial.open); assert.is_nil(s.view.dial.mini)
        tap(s, L.middle); assert.is_not_nil(s.view.lock); assert.equal("levels", s.view.screen)
        s.view.lock, sounds = nil, {}
        for i, r in ipairs(L.rings) do tap(s, r); assert(not s.view.lock and #sounds == 0, "there is no ring " .. i) end
        tap(s, L.chapters[1]); assert.is_nil(s.view.lock)
        tap(s, L.rings[4]); assert.is_nil(s.view.screen); assert.equal(4, Levels.number(s.level))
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
        s = start({ open = "mine", board = "1;3,3,ORB,NE;12,5,MIRROR,NW" }); s:_goto(nil); tap(s, s.view.layout.reset)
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
        drag(s, 200, 640, 120, 640); assert.equal(5, at()); drag(s, 300, 300, 200, 300); assert.equal(5, at())
        drag(s, 200, 300, 230, 300); assert.equal(5, at())                       -- too short: it goes back
        drag(s, 200, 300, 240, 460); assert.equal(5, at()); assert.is_nil(s.view.dial.drag); assert.equal("levels", s.view.screen)
        s:mousepressed(200, 300, 1, false); s:mousemoved(300, 300, 100, 0, false); s:mousereleased(300, 300, 1, false); assert.equal(4, at())
        s:touchpressed(1, 200, 300); s:touchmoved(1, 260, 300); s:focus(false); assert.is_nil(s.view.dial.drag)
        s:touchreleased(1, 260, 300); assert.equal(4, at())
    end)

    it("the board in the middle is the one on the table, or the next to solve, as they were left", function()
        local s = start({ open = "level:sides", solved = first(12), board_level_sides = "", board_level_mix = "1;4,4,MIRROR,NW" })
        s:_goto(nil); s:_place(1, 1, "MIRROR", { orient = "NW" }); s:_goto("levels")
        assert.equal(3, s.view.dial.pick); assert.equal("MIRROR", s.view.dial.mini.grid:get(1, 1).type)
        s:_turnTo(2); assert.equal(13, s.view.dial.pick); assert.is_nil(s.view.dial.mini.grid:get(1, 1))
        local id = Levels.LIST[13].id
        s:_level(13); for i = 1, 9 do if s.grid:place(i, 1, { type = s.view.layout.tray[1].type, config = s.view.configs[s.view.layout.tray[1].type] }) then break end end
        s:_edited(); local n = pieces(s); s:_open("level:first"); s:_goto("levels"); s:_turnTo(2)
        local left = 0; for _ in pairs(s.view.dial.mini.grid.cells) do left = left + 1 end
        assert.equal(n, left, id); assert.equal("first", s.level.id); assert.equal("level:first", settings.open)        -- looking changes nothing
    end)

    it("the level on the table can always be gone back to, even in a chapter that is closed", function()
        local s = start({ open = "level:yours", solved = first(3) }); tap(s, s.view.layout.levels)
        assert.equal(5, s.view.dial.chapter); assert.is_true(s.view.dial.open)
        tap(s, s.view.layout.middle); assert.is_nil(s.view.screen); assert.equal("yours", s.level.id)
    end)
end)

describe("Menus: solved, and on", function()

    it("Next goes on in every case", function()
        local function after(id, done) local s = start({ open = "level:" .. id, solved = done }); s:_goto(nil); solve(s); return s end
        local s = after("yourlight", first(25)); assert.is_nil(s.view.won.chapter)
        tap(s, s.view.layout.next); assert.equal(27, Levels.number(s.level)); assert.is_nil(s.view.won)
        s = after("tangle", first(9)); assert.equal(1, s.view.won.chapter)                 -- the last of its chapter
        tap(s, s.view.layout.next); assert.equal(11, Levels.number(s.level))
        s = after("yours", first(49)); tap(s, s.view.layout.next); assert.equal("levels", s.view.screen); assert.equal(5, s.view.dial.chapter)
        s = after("first", ""); tap(s, s.view.layout.next); assert.equal(2, Levels.number(s.level))
        -- One that was solved before: the way on is there again without any fanfare
        s:_open("level:first"); sounds = {}; frames(s, 120); assert.is_true(s.view.won.quiet); assert.equal(0, #sounds)
        tap(s, s.view.layout.next); assert.equal(2, Levels.number(s.level))
    end)

    it("Next steps aside for a piece in hand or a tap on the tray, and what is solved stays solved", function()
        local s = start({ open = "level:wall", solved = first(4) }); s:_goto(nil); solve(s)
        local L = s.view.layout
        assert.is_not_nil(Layout.nextOf(s.view))
        local spare; for _, r in ipairs(L.tray) do if s:_left(r.type) > 0 then spare = r end end
        tap(s, spare); assert.equal(spare.type, s.view.armed); assert.is_nil(Layout.nextOf(s.view))
        tap(s, L.next); assert.equal("wall", s.level.id)
        tap(s, spare); assert.is_not_nil(Layout.nextOf(s.view))
        local x, y = centre(spare); s:touchpressed(1, x, y); s:touchmoved(1, x, y - 60); assert.is_not_nil(s.view.drag); assert.is_nil(Layout.nextOf(s.view))
        s:back(); assert.is_not_nil(Layout.nextOf(s.view))
        s:_reset(); assert.is_nil(s.view.won); assert.is_nil(Layout.nextOf(s.view)); assert(settings.solved:find("wall"))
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

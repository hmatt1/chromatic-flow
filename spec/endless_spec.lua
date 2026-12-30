-- The endless puzzles: their order and their views, that every one of those can be solved, and that nothing of them gets into the chapters.

local saved = {}
for _, name in ipairs({ "game.renderer", "game.scene", "game.endless", "game.endless_data", "game.layout" }) do saved[name] = package.loaded[name] end
local there, REAL = pcall(require, "game.endless_data")
-- Boards of our own, so that this doesn't hang on which ones there are. As in the file, with one sign or another between the rows
local BOARDS = {
    easy = {
        ". . . . . .\n. . . *R^ . .\n. . . . . .\nR> . . ?/ . ?\\\n. . . . . .\nG> . . . . ?/\n*G< . . ?/ . .",
        ". . Rv . . .|. . . . . .|B> . ?@E . ?\\ .|. . . . . .|. . . . . .|*M< . . . ?/ .",
        ". . . . . .\nO> . ?\\ . . .\n. . . . . .\n. . ?\\ . . *O>",
        ". ?/ . . ?\\ .\n. . . . . .\nB> ?/ # . . .\n. . . . *Bv .",
    },
    medium = {
        ". . . *R^ . .\n. . . . . .\nY> . . ?%W . *G>\n. . . . . .",
        "O> . ?\\ . . .\n. . . . . .\n. . *Ov . *R^ .\n. . . . . .\nY> . . . ?%W *G>",
        ". . . Gv . .\n. . . . . .\nR> . ?# @E . *C>\n. . . . . .\n. . . B^ . .",
        "V> . ?\\ . . .\n. . . . . .\n. . ?\\ . . *V>",
    },
    hard = {
        "G> . . ?+WS . . *G>!\n. . . . . . .\nG> . . ?/ . . .",
        ". . . Bv . .\n. . . . . .\n. . . ?# . .\nR> . . +WNB . *R>\n. . . . . .",
        ". . . Gv . .\nR> . . ?@ES . *Y>\n. . . . . .\n*Y< . . ?/ . .",
    },
}
package.loaded["game.renderer"] = { update = function() end, draw = function() end }
package.loaded["game.scene"], package.loaded["game.endless"], package.loaded["game.layout"], package.loaded["game.endless_data"] = nil, nil, nil, BOARDS

local Endless = require "game.endless"
local CF      = require "game.scene"
local Goals   = require "game.goals"
local Grid    = require "game.grid"
local Layout  = require "game.layout"
local Levels  = require "game.level_book"
local Sandbox = require "game.sandbox"
local Save    = require "game.save"
local Screen  = require "game.screen"
local Solver  = require "game.solver"
local Sounds  = require "game.sounds"
local STEP    = require("game.objects").Rules.STEP

local real = { get = Save.get, set = Save.set, flush = Save.flush, play = Sounds.play }
local settings, sounds
local function save(values)
    settings, sounds = values or {}, {}
    settings.endless_seed = settings.endless_seed or 11
    Save.get, Save.flush = function(k) return settings[k] end, function() end
    Save.set = function(k, v) settings[k] = v end
    Sounds.play = function(n) assert(Sounds.EVENTS[n] or n == "unlock", "no such sound: " .. tostring(n)); sounds[#sounds + 1] = n end
end
local function start(values)
    save(values)
    Screen.w, Screen.h = 375, 667
    local s = setmetatable({}, { __index = CF })
    s:start()
    return s
end
local function first(n) local ids = {}; for i = 1, n do ids[i] = Levels.LIST[i].id end return table.concat(ids, ",") end
local ALL = #Levels.LIST
local function frames(s, n) for _ = 1, n or 1 do s:update(1 / 60) end end
local function centre(r) return r.x + r.w / 2, r.y + r.h / 2 end
local function tap(s, r) local x, y = centre(r); s:touchpressed(1, x, y); s:touchreleased(1, x, y) end
local function solve(s)
    Levels.solve(s.level, s.grid); s:_edited(); s.view.selected = nil
    for _ = 1, 600 do if s.view.won then return end s:update(1 / 60) end
    error("isn't solved: " .. s.level.map)
end
-- On the page of them, from the start of the game, as somebody who has solved so many levels; and in one of them
local function page(n, values)
    values = values or {}; values.solved = first(n); values.open = values.open or "level:" .. Levels.LIST[math.min(n + 1, ALL)].id
    local s = start(values); tap(s, s.view.layout.levels)
    if not s.view.dial.endless then tap(s, s.view.layout.endless) end
    return s
end
local function playing(i, n, values) local s = page(n or ALL, values); tap(s, s.view.layout.doors[i]); return s end
-- Leaves a piece there that this puzzle gives, or it wouldn't be kept
local function put(s, x, y)
    local kind = s.view.layout.tray[1].type
    assert(not s.grid:get(x, y) and s.grid:isInBounds(x, y)); s:_place(x, y, kind, s.view.configs[kind]); s.view.selected = nil
end
local function mine(mini) local n = 0; for key in pairs(mini.grid.cells) do if not mini.fixed[key] then n = n + 1 end end return n end
local EVERY = { MIRROR = true, ORB = true, PRISM = true, BOOSTER = true, WALL = true, SOURCE = true }

-- How long it takes to be won, nil if it isn't. Where no glass changes it is as it is after a moment
local function play(level, answer)
    local g = Grid.new(); Levels.lay(level, g)
    if answer then Levels.solve(level, g) end
    local machine, goals = Solver.compile(g:toLayout()), Goals.new(g.holes)
    for i = 1, (machine.changes and 5 or 0.5) / STEP do
        machine:step(STEP)
        if goals:update(machine.beams, STEP, true, machine) then return i * STEP end
    end
end
local function prove(map, name)
    local n = 0
    for _, view in ipairs(Endless.views(map)) do
        local level = { id = "endless_easy", endless = true, map = Endless.view(map, view) }
        assert(not play(level), name .. " is won as it comes, view " .. view[1] .. "," .. view[2])
        assert(play(level, true), name .. " isn't won by its answer, view " .. view[1] .. "," .. view[2])
        n = n + 1
    end
    return n
end

describe("Endless: the order", function()

    it("in every round all of them once, in the first as they are, and it hangs on nothing but the seed and the number", function()
        save()
        for _, id in ipairs(Endless.IDS) do
            local list, seen, rounds = BOARDS[id:match("_(%a+)$")], {}, {}
            for n = 0, 6 * #list - 1 do
                local level, round = Endless.level(id, n), math.floor(n / #list)
                assert.equal(id, level.id); assert.is_true(level.endless)
                seen[round] = seen[round] or {}; assert(not seen[round][level.board]); seen[round][level.board] = true
                rounds[round] = (rounds[round] or "") .. level.board .. " "
                if round == 0 then assert.equal(Endless.view(list[level.board]:gsub("|", "\n"), { 1, 1 }), level.map) end
                if round == 1 then assert.not_equal(Endless.view(list[level.board]:gsub("|", "\n"), { 1, 1 }), level.map) end
                seen[n .. "map"] = level.map
            end
            local other = false; for round = 1, 5 do other = other or rounds[round] ~= rounds[0] end; assert(other, "always the same order")
            for n = 6 * #list - 1, 0, -1 do assert.equal(seen[n .. "map"], Endless.level(id, n).map) end          -- whatever was asked for before
        end
        local function order(seed) settings.endless_seed = seed; local out = ""; for n = 0, 15 do out = out .. Endless.level("endless_easy", n).board end return out end
        assert.equal(order(11), order(11)); assert(order(11) ~= order(12) or order(11) ~= order(13))
    end)

    it("a seed that is damaged is made anew", function()
        for _, bad in ipairs({ 1 / 0, -1 / 0, 0 / 0, 1.5, -3, 1e300, "x" }) do
            save({ endless_seed = bad }); assert(Endless.level("endless_easy", 5)); assert(settings.endless_seed ~= bad)
            for n = 0, 9 do assert(Endless.level("endless_hard", n).map) end
        end
    end)
    it("every player has a seed of their own, made once and kept", function()
        save(); settings.endless_seed = nil; Endless.get("endless_easy", EVERY)
        local seed = settings.endless_seed; assert.equal("number", type(seed)); Endless.next("endless_easy", EVERY); assert.equal(seed, settings.endless_seed)
    end)

    it("the same board never comes twice in a row, unless there is no other", function()
        for seed = 1, 60 do
            save({ endless_seed = seed }); local last
            for _ = 1, 20 do local level = Endless.next("endless_hard", EVERY); assert.not_equal(last, level.board); last = level.board end
        end
        save(); local known, last = { MIRROR = true, PRISM = true }, nil
        for _ = 1, 4 do local level = Endless.next("endless_medium", known); assert.not_equal(last, level.map); last = level.map end
        known = { WALL = true, BOOSTER = true, ORB = false }
        for _ = 1, 4 do local level = Endless.next("endless_hard", known); assert.equal(2, level.board) end
    end)

    it("only pieces the player has met: others are passed over, and come once they have", function()
        save(); local known = { MIRROR = true, WALL = true, SOURCE = true }
        for _ = 1, 30 do local level = Endless.next("endless_easy", known); assert(not level.map:find("[@%%+]"), level.map) end
        assert.is_nil(Endless.get("endless_hard", known)); assert.is_nil(settings.endless_hard)
        local seen = false; for _ = 1, 10 do seen = seen or Endless.next("endless_easy", EVERY).map:find("@") ~= nil end; assert(seen)
        -- From the levels that are solved, whether the sandbox is there yet or not
        local none = Sandbox.known({}); assert.is_nil(next(none.mine)); none.mine = nil; assert.is_nil(next(none)); local one = Sandbox.known({ [Levels.LIST[1].id] = true })
        assert.is_true(one.mine.MIRROR); for kind in pairs(one.mine) do assert.equal("MIRROR", kind) end
        one.mine = nil; for kind in pairs(one) do assert(kind == "MIRROR" or kind == "SOURCE", kind) end
        local pieces, all = Sandbox.pieces((function() local set = {}; for _, l in ipairs(Levels.LIST) do set[l.id] = true end return set end)()), 0
        for _ in pairs(pieces) do all = all + 1 end; assert.equal(#Layout.TRAY_TYPES, all)
    end)

    it("a piece that was only on a board of the level is on the boards here too, but in the hand only once it has been there", function()
        -- held has a Boost of its own, and brighter is the first that gives one
        local known = Sandbox.known({ first = true, mix = true, held = true }); assert.is_true(known.BOOSTER); assert.is_nil(known.mine.BOOSTER); assert.is_true(known.mine.ORB)
        assert.is_true(Sandbox.known({ brighter = true }).mine.BOOSTER)
        local real, there = { unpack(BOARDS.easy) }, 0; for i = #BOARDS.easy, 1, -1 do BOARDS.easy[i] = nil end
        BOARDS.easy[1], BOARDS.easy[2] = ". . Rv . .|R> . ?+WN . *R>", ". Gv . . .|. ?/ . . *G>|R> . +WG . *R>"          -- in the hand, on the board
        local ok, problem = pcall(function()
            save()
            for _ = 1, 6 do local level = Endless.next("endless_easy", known); assert(not level.map:find("?+", 1, true), "gives a Boost"); there = there + (level.map:find("+", 1, true) and 1 or 0) end
            assert.equal(6, there); known.mine.BOOSTER = true
            local given = 0; for _ = 1, 6 do given = given + (Endless.next("endless_easy", known).map:find("?+", 1, true) and 1 or 0) end; assert(given > 0)
        end)
        for i, map in ipairs(real) do BOARDS.easy[i] = map end
        assert(ok, problem)
    end)

    it("one that is there no more, or can't be read, or a number that makes no sense: on to another one", function()
        local list, hard = BOARDS.easy, BOARDS.hard
        for _, odd in ipairs({ -1, 1.5, "x", 1e300, 0 / 0, 999 }) do save({ endless_easy = odd }); assert.is_not_nil(Endless.get("endless_easy", EVERY)) end
        save(); Endless.get("endless_easy", EVERY); settings.endless_easy = 3
        local kept = { unpack(list) }; for i = #list, 2, -1 do list[i] = nil end
        settings.endless_seed = 5; assert.is_not_nil(Endless.get("endless_easy", EVERY))
        list[1] = ". . what .\nR> . . *R>"; settings.endless_seed = 6; settings.endless_easy_map = "what . what"
        local ok = pcall(function() assert.is_nil(Endless.get("endless_easy", EVERY)) end)
        for i, map in ipairs(kept) do list[i] = map end
        assert(ok); BOARDS.hard = hard; assert.is_nil(Endless.get("endless_none", EVERY)); assert.is_nil(Endless.get(nil, EVERY))
    end)

    it("the one somebody is at stays, whatever an update does to the others, and to the pieces it takes", function()
        local list = BOARDS.easy; local all = { unpack(list) }
        save(); local map = Endless.next("endless_easy", EVERY).map
        settings.endless_seed = 77; for i = 1, #list do list[i] = "R> . *R>" end          -- so that the one before isn't remembered
        local ok, e = pcall(function() assert.equal((map:gsub("|", "\n")), Endless.get("endless_easy", {}).map); assert.not_equal(map, Endless.next("endless_easy", EVERY).map) end)
        for i, m in ipairs(all) do list[i] = m end
        assert(ok, e)
    end)

    it("a saved board that is damaged is passed over, and what isn't for the player isn't kept", function()
        for _, bad in ipairs({ "+XX *R>", "%X *R>", "@XYZ *R>", "*X>", "R> . *R>| .", "*RB> .", "R> 7", "", 5 }) do
            save(); Endless.next("endless_easy", EVERY); settings.endless_seed = 41; settings.endless_easy_map = bad
            local level = Endless.get("endless_easy", EVERY); assert.is_not_nil(level); assert.not_equal(bad, settings.endless_easy_map)
            Solver.compile((function() local g = Grid.new(); Levels.lay(level, g); return g:toLayout() end)())
        end
        save({ endless_medium = 0 }); local map
        Endless.get("endless_medium", { MIRROR = true }); map = settings.endless_medium_map; assert(not map or not map:find("[@%%+#]"), map)
    end)

    it("what was read of them goes with them: nothing piles up", function()
        save(); local seen = setmetatable({}, { __mode = "k" })
        for _ = 1, 100 do for _, id in ipairs(Endless.IDS) do seen[Endless.next(id, EVERY)] = true end end
        collectgarbage(); collectgarbage(); local n = 0; for _ in pairs(seen) do n = n + 1 end; assert(n <= 3, n .. " are still there")
    end)
end)

describe("Endless: another view of the same board", function()

    it("mirrored and in other colors, a Prism with red and blue swapped, and orange and violet as they are", function()
        for map, n in pairs({ ["R> ?/ *R>"] = 12, ["R> ?@E G^"] = 24, ["W> ?/ *W>"] = 4, ["Y> ?%W *G>"] = 4, ["O> ?/ *O>"] = 4, ["R> ?@E *V>"] = 4, ["O> ?%W *R^"] = 2 }) do
            local all, seen = Endless.views(map), {}
            assert.equal(n, #all, map); assert.equal(map, Endless.view(map, all[1]))
            for _, view in ipairs(all) do local text = view[1] .. "," .. view[2]; assert(not seen[text]); seen[text] = true end
        end
        local map = "?/ ?@NES . *YM>~\nW^ +WNR ?%E Bv\n?\\ # *W<! C>"
        assert.equal("*YM<~ . ?@NWS ?\\\nBv ?%W +ENR W^\nC< *W>! # ?/", Endless.view(map, { 2, 1 }))
        assert.equal("?/ # *W<! C>\nWv +WSR ?%E B^\n?\\ ?@SEN . *YM>~", Endless.view(map, { 3, 1 }))
        assert.equal("C< *W>! # ?\\\nB^ ?%W +ESR Wv\n*YM<~ . ?@SWN ?/", Endless.view(map, { 4, 1 }))
        assert.equal("?/ ?@NES . *CM>~\nW^ +WNB ?%E Rv\n?\\ # *W<! Y>", Endless.view(map, { 1, 2 }))
    end)

    it("every view of our boards is won by its answer, and not as it comes", function()
        local n = 0
        for name, list in pairs(BOARDS) do for i, map in ipairs(list) do n = n + prove((map:gsub("|", "\n")), name .. " " .. i) end end
        assert(n > 100)
    end)
end)

describe("Endless: the page", function()

    it("is behind the last chapter, by its mark or a finger that goes across", function()
        local s = page(ALL); assert.equal(#Levels.CHAPTERS + 1, s.view.dial.chapter); assert.is_true(s.view.dial.open)
        assert.equal(3, #s.view.layout.doors); assert(s.view.layout.endless.x > s.view.layout.chapters[#Levels.CHAPTERS].x)
        s:_turnTo(#Levels.CHAPTERS); assert(not s.view.dial.endless)
        s:touchpressed(1, 300, 640); for i = 1, 8 do s:touchmoved(1, 300 - i * 12, 640); frames(s) end; s:touchreleased(1, 204, 640)
        assert.is_not_nil(s.view.dial.endless); frames(s, 90)
        s:_turnTo(#Levels.CHAPTERS + 2); assert.equal(#Levels.CHAPTERS + 1, s.view.dial.chapter)
    end)

    it("a finger that goes round where the circle would be turns nothing, wherever it is", function()
        local s = page(ALL); local c = s.view.layout.dial
        for a = 0, 330, 30 do
            for _, r in ipairs({ 0.5, 1, 1.2 }) do
                local x, y = c.x + math.cos(math.rad(a)) * c.r * r, c.y + math.sin(math.rad(a)) * c.r * r
                s:touchpressed(1, x, y); s:touchmoved(1, x + 6, y + 9); frames(s, 2); s:touchcancelled(1); frames(s)
                assert.is_nil(s.spin); assert.equal("levels", s.view.screen)
            end
        end
    end)

    it("opens with the second chapter; before that there is a lock, which says no", function()
        for n, open in pairs({ [0] = false, [Levels.ENOUGH - 1] = false, [Levels.ENOUGH] = true }) do
            local s = page(n); assert.equal(open, s.view.dial.open)
            if not open then
                assert.is_nil(s.view.dial.mini); sounds = {}; tap(s, s.view.layout.waits); assert.same({ "reject" }, sounds); assert.is_not_nil(s.view.lock); assert.equal("levels", s.view.screen)
                for _, r in ipairs(s.view.layout.doors) do tap(s, r) end; assert.equal("levels", s.view.screen); assert.is_nil(settings.endless)
            end
        end
        Levels.allOpen = true
        local ok, err = pcall(function() local s = page(0); assert.is_true(s.view.dial.open); for i = 1, 3 do assert.is_true(s.view.dial.endless[Endless.IDS[i]]) end end)
        Levels.allOpen = nil; assert(ok, err)
        local s = start({ open = "level:endless_easy", solved = first(1) }); assert.is_nil(s.level.endless)          -- a save that is ahead of itself
    end)

    it("a difficulty with nothing for this player yet says no, and one with something goes there in a tap", function()
        local s = page(Levels.ENOUGH); local known = Sandbox.known(s.solved)
        for i, id in ipairs(Endless.IDS) do
            local open = Endless.get(id, known) ~= nil; assert.equal(open, s.view.dial.endless[id])
            if not open then tap(s, s.view.layout.doors[i]); assert.is_not_nil(s.view.lock); assert.equal("levels", s.view.screen) end
        end
        for i, id in ipairs(Endless.IDS) do s = playing(i); assert.is_nil(s.view.screen); assert.equal(id, s.level.id); assert.equal("enter", sounds[#sounds]) end
    end)

    it("the page has a board and the arrow also if the difficulty that was played last has nothing now", function()
        local kept = BOARDS.hard; local all = {}; for i, m in ipairs(kept) do all[i] = m end
        for i = #kept, 1, -1 do kept[i] = nil end
        local ok, e = pcall(function() local s = page(ALL, { endless = "endless_hard" }); assert.equal("endless_easy", s.view.dial.pick); assert.is_not_nil(s.view.dial.mini) end)
        for i, m in ipairs(all) do kept[i] = m end
        assert(ok, e)
    end)

    it("while it is closed there are no doors to touch, only the lock", function()
        local s = page(3); if not s.view.dial.endless then tap(s, s.view.layout.endless) end
        assert.is_false(s.view.dial.open)
        for _, r in ipairs(s.view.layout.doors) do local kind, b = s:hit(r.x + r.w / 2, r.y + r.h - 8); assert(kind ~= "button" or not b.id:find("^endless_"), b and b.id) end
        local kind, b = s:hit(centre(s.view.layout.middle)); assert.equal("button", kind); assert.equal("middle", b.id)
    end)
    it("the one that was played last is there, with its board as it was left, and a tap on that leads to it", function()
        local s = page(ALL); assert.equal("endless_easy", s.view.dial.pick); assert.is_not_nil(s.view.dial.mini)
        s = playing(2); put(s, 1, -1); tap(s, s.view.layout.home)
        assert.equal("levels", s.view.screen); assert.equal("endless_medium", s.view.dial.pick); assert.equal(1, mine(s.view.dial.mini))
        
        tap(s, s.view.layout.waits); assert.is_nil(s.view.screen); assert.is_not_nil(s.grid:get(1, -1))
        s = page(ALL, settings); assert.equal("endless_medium", s.view.dial.pick); assert.equal(1, mine(s.view.dial.mini))
    end)
end)

describe("Endless: playing", function()

    it("a solved one leads to the next in one tap, over and over, and never to a chapter or the levels", function()
        for i = 1, 3 do
            local s, last = playing(i), nil
            for _ = 1, 8 do
                last = s.level.map; solve(s)
                assert.is_nil(s.view.won.chapter); assert.is_nil(s.view.won.last); assert.is_not_nil(s.view.won.score)
                for _, e in ipairs(s.view.won.score.events) do assert.is_nil(e.chapter) end
                tap(s, s.view.layout.next); assert.is_nil(s.view.screen); assert.is_nil(s.view.won); assert.not_equal(last, s.level.map); assert.equal("next", sounds[#sounds])
                for key in pairs(s.grid.cells) do assert.is_not_nil(Levels.read(s.level).fixed[key]) end          -- nothing of the last one
            end
        end
    end)

    it("it has no number, and what is saved of it doesn't grow", function()
        local s, most = playing(1), nil; assert.is_nil(s.view.level.number)
        for k = 1, 40 do
            put(s, 1, 0); s:_button("skip")
            local n, long = 0, 0; for key, v in pairs(settings) do n, long = n + 1, long + (key:find("_map$") and 0 or #tostring(v)); assert(#tostring(v) < 400, key) end
            if k == 5 then most = { n, long } elseif k > 5 then assert(n <= most[1] and long <= most[2] + 4, n .. " keys, " .. long) end
        end
    end)

    it("one that isn't solved can be passed: one tap, no question, and it is gone; a solved one has the way on instead", function()
        local s = playing(1); local L = s.view.layout; frames(s, 2); assert.is_true(s.view.canSkip)
        put(s, 1, 0); frames(s, 2); local map = s.level.map
        s:touchpressed(1, centre(L.skip)); assert.equal("skip", s.view.pressed); assert.equal(map, s.level.map)
        local x, y = centre(L.skip); s:touchmoved(1, x, y + 160); s:touchreleased(1, x, y + 160); assert.equal(map, s.level.map)       -- called off
        tap(s, L.skip); assert.is_nil(s.view.modal); assert.not_equal(map, s.level.map); assert.is_nil(s.grid:get(1, 0)); assert.is_false(s:_canReset()); assert.equal("", settings.board_level_endless_easy)
        map = s.level.map; solve(s); frames(s, 2); assert.is_false(s.view.canSkip); local kind, r = s:hit(centre(s.view.layout.skip)); assert(not r or r.id ~= "skip")
        tap(s, s.view.layout.skip); assert.equal(map, s.level.map)
        -- Whoever has the finger on it as the last ring lights up hasn't meant this
        s = playing(1); map = s.level.map; x, y = centre(s.view.layout.skip); s:touchpressed(1, x, y); solve(s); s:touchreleased(1, x, y); assert.equal(map, s.level.map); assert.is_not_nil(s.view.won)
        -- Nor is it anywhere else
        s = start({ open = "level:" .. Levels.LIST[2].id, solved = first(1) }); s:_goto(nil); frames(s, 2); assert.is_false(s.view.canSkip)
        tap(s, s.view.layout.skip); s:_button("skip"); assert.equal(Levels.LIST[2].id, s.level.id)
    end)

    it("its sign is far from what one reaches for while playing", function()
        for _, w in ipairs({ 375, 390, 430 }) do
            local L = Layout.compute(w, 766, 7, 9, { "MIRROR" })
            for _, r in ipairs({ L.hint, L.reset }) do assert(math.abs(r.x - L.skip.x) >= 120) end
            assert(L.skip.x - L.home.x - L.home.w >= 40); assert(L.skip.w >= 44 and L.skip.h >= 44)
        end
    end)

    it("back goes to the page, and from there to the title; each difficulty keeps its own board", function()
        local s = playing(1); put(s, 1, 0); s:back(); assert.is_not_nil(s.view.dial.endless)
        tap(s, s.view.layout.doors[3]); assert.is_nil(s.grid:get(1, 0)); put(s, 2, -1); s:back()
        tap(s, s.view.layout.doors[1]); assert.is_not_nil(s.grid:get(1, 0)); assert.is_nil(s.grid:get(2, -1)); s:back()
        tap(s, s.view.layout.doors[3]); assert.is_not_nil(s.grid:get(2, -1)); s:back(); s:back(); assert.equal("title", s.view.screen)
        s = start(settings); tap(s, s.view.layout.levels); assert.is_not_nil(s.view.dial.endless); tap(s, s.view.layout.doors[1]); assert.is_not_nil(s.grid:get(1, 0))
    end)

    it("one that was left solved is solved when it is opened again, quietly, with the way on", function()
        local s = playing(3); solve(s); local map = s.level.map; s:back(); s = start(settings); tap(s, s.view.layout.levels); tap(s, s.view.layout.doors[3])
        assert.equal(map, s.level.map); frames(s, 300); assert.is_true(s.view.won.quiet); tap(s, s.view.layout.next); assert.not_equal(map, s.level.map)
    end)

    it("the title has the level the player was at, and leads there, also when the game was closed in the middle of an endless one", function()
        local at = Levels.LIST[ALL - 4]
        local s = page(ALL, { open = "level:" .. at.id, puzzle = at.id }); tap(s, s.view.layout.doors[2]); put(s, 1, 0); s:focus(false)
        for _ = 1, 2 do
            s = start(settings); assert.equal("title", s.view.screen); assert.equal(at, s.view.puzzle.def); assert.equal(Levels.number(at), s.view.puzzle.number)
            assert.equal(Levels.read(at).fixed, s.view.door.fixed); assert.equal(at.id, settings.puzzle); frames(s, 5)
        end
        tap(s, s.view.layout.resume); assert.equal(at, s.level); assert.is_nil(s.view.screen); assert.equal("level:" .. at.id, settings.open)
        s = page(ALL, settings); tap(s, s.view.layout.doors[2]); assert.is_not_nil(s.grid:get(1, 0)); s:_goto("title"); tap(s, s.view.layout.door); assert.equal(at, s.level)
        -- And the player's own board is where it always is
        s = playing(1); s:_goto("title"); tap(s, s.view.layout.other); assert.is_nil(s.level); tap(s, s.view.layout.home); assert.equal("title", s.view.screen)
    end)

    it("nothing of it gets into the chapters: what is solved, known, opened, shown, and where the player is", function()
        local n = Levels.ENOUGH; local at = Levels.LIST[n + 1]
        local s = page(n, { open = "level:" .. at.id, known = "place", unveiled = "MIRROR" }); local before = {}
        for _, key in ipairs({ "solved", "known", "opened", "unveiled", "puzzle", "board" }) do before[key] = settings[key] end
        local current, pieces = Levels.current(s.solved), #Sandbox.pieces(s.solved)
        for i, r in ipairs(s.view.layout.doors) do if s.view.dial.endless[r.id] then
            tap(s, r)
            for _ = 1, 3 do solve(s); frames(s, 60); for _, kind in ipairs(Layout.TRAY_TYPES) do s:_learn("place_" .. kind) end; tap(s, s.view.layout.next) end
            tap(s, s.view.layout.home)
        end end
        for _, key in ipairs({ "solved", "known", "opened", "unveiled", "puzzle", "board" }) do assert.equal(before[key], settings[key]) end
        assert.equal(current, Levels.current(s.solved)); assert.equal(pieces, #Sandbox.pieces(s.solved)); assert.equal(at, s.puzzle)
        assert.equal(ALL, #Levels.LIST); assert.is_nil(Levels.get("endless_easy")); assert.is_nil(Levels.number({ id = "endless_easy" })); assert.is_nil(Levels.chapterOf(nil))
    end)

    it("the bulb shows where light has to come in, then a square, then the piece, and leads all the way", function()
        for i = 1, 3 do
            local s = playing(i); frames(s, 2)
            for _ = 1, 5 do
                local l = s.view.level; assert.is_true(s:_canHint())
                s:_button("hint"); assert(l.ways and #l.ways == #s.grid.holes and not l.snippet); s:_button("hint"); assert(l.goal and l.goal.spot and not l.ways)
                for _ = 1, 6 do
                    if s.view.won or l.right then break end
                    if not l.goal or l.goal.spot then s:_button("hint") end
                    local p = l.goal; assert(p, "nothing more to show"); local here = s.grid:get(p.x, p.y)
                    if here then s:_configure(p.x, p.y, p.config) else s:_place(p.x, p.y, p.type, p.config) end; frames(s, 2)
                end
                for _ = 1, 300 do if s.view.won then break end frames(s) end; assert(s.view.won, s.level.map); tap(s, s.view.layout.next)
            end
        end
    end)

    it("a reset, a call and every screen in the middle of it go as in a level", function()
        local s = playing(3); put(s, 1, 0); frames(s, 3); tap(s, s.view.layout.reset); assert.is_not_nil(s.view.modal); frames(s, 3)
        tap(s, s.view.layout.ask[2]); assert.is_nil(s.grid:get(1, 0)); assert.is_true(s:_canSkip())
        for _, to in ipairs({ "title", "settings", "levels", "title" }) do s:_goto(to); frames(s, 20) end; s:focus(false); s:focus(true); s:onResize(390, 844); s:_goto(nil); frames(s, 5)
        s:crashed(); assert.equal("1 level:endless_hard", settings.crashed); s = start(settings); assert.equal("title", s.view.screen)
    end)
end)

if there then
    describe("Endless: the boards in the file", function()
        for _, name in ipairs({ "easy", "medium", "hard" }) do
            it(name .. ": every one is won by its answer and not as it comes, in every view", function()
                assert(#REAL[name] > 0)
                for i, map in ipairs(REAL[name]) do prove((map:gsub("[|;]", "\n")), name .. " " .. i) end
            end)
        end
    end)
end

Save.get, Save.set, Save.flush, Sounds.play = real.get, real.set, real.flush, real.play
for _, name in ipairs({ "game.renderer", "game.scene", "game.endless", "game.endless_data", "game.layout" }) do package.loaded[name] = saved[name] end

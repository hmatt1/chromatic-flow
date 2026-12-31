-- The endless puzzles: their order and their views, that every one of those can be solved, and that nothing of them gets into the chapters.

local saved = {}
for _, name in ipairs({ "game.renderer", "game.scene", "game.endless", "game.endless_data", "game.endless_expert", "game.layout" }) do saved[name] = package.loaded[name] end
local there, REAL = pcall(require, "game.endless_data")
local alsoThere, REAL_EXPERT = pcall(require, "game.endless_expert")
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
-- For Expert the levels that remember and beat, written down as in its file: with what stands in front of the map
local function textOf(id)
    local level, options, rows = require("game.level_book").get(id), {}, {}
    for _, name in ipairs({ "flashes", "within" }) do if level[name] then options[#options + 1] = name .. "=" .. level[name] end end
    if level.steps then
        for _, name in ipairs({ "keep", "pure" }) do if level.steps[name] then options[#options + 1] = name .. "=" .. level.steps[name] end end
        local steps = {}; for i, step in ipairs(level.steps) do steps[i] = step[1] .. "=" .. step[2] end; options[#options + 1] = "steps=" .. table.concat(steps, "&")
    end
    for line in level.map:gmatch("[^\n]+") do if line:find("%S") then rows[#rows + 1] = line:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ") end end
    return (options[1] and table.concat(options, ";") .. ":" or "") .. table.concat(rows, "|")
end
-- Steps, more than one, with a color that can be lost; a Block to be taken off again; beats, with a Light in the hand, in a hurry, in an order, all colors, a
-- Prism; what remembers and starts a machine; a beat beside a ring that stays
local EXPERT = { "g_remember", "both", "wheel", "winner", "heartbeat", "faster", "blink", "colors", "onebeam", "awake", "g_stays" }
BOARDS.expert = {}; for i, id in ipairs(EXPERT) do BOARDS.expert[i] = i .. ":" .. textOf(id) end
package.loaded["game.renderer"] = { update = function() end, draw = function() end }
package.loaded["game.scene"], package.loaded["game.endless"], package.loaded["game.layout"], package.loaded["game.endless_data"] = nil, nil, nil, BOARDS
package.loaded["game.endless_expert"] = BOARDS.expert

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
    for _, step in ipairs(s.level.steps or {}) do local p = Levels.pieces(step[1])[1]; s:_place(p.x, p.y, p.type, p.config); frames(s, 90); s:_delete(p.x, p.y) end
    Levels.solve(s.level, s.grid); s:_edited(); s.view.selected = nil
    local lift = Levels.read(s.level).lift; if lift then frames(s, 30); s:_place(lift.x, lift.y, lift.type, {}); frames(s, 70); s:_delete(lift.x, lift.y) end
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
local EVERY = { MIRROR = true, ORB = true, PRISM = true, BOOSTER = true, WALL = true, SOURCE = true, beats = true, remembers = true }

-- How long it takes to be won, nil if it isn't. Where no glass changes it is as it is after a moment. done: something else to wait for
local function run(g, seconds, done)
    local machine, goals = Solver.compile(g:toLayout()), Goals.new(g.holes)
    for i = 1, (machine.changes and seconds or 0.5) / STEP do
        machine:step(STEP)
        if goals:update(machine.beams, STEP, true, machine) then return i * STEP end
        if done and done() then return nil end
    end
end
local function add(g, p) assert(g:place(p.x, p.y, { type = p.type, config = p.config })) end
-- With the answer: first its steps, after each of which the glass has to hold what it says, and a Block is put there and taken off again
local function play(level, answer)
    local g, lift = Grid.new(), Levels.read(level).lift; Levels.lay(level, g)
    for i, step in ipairs(answer and level.steps or {}) do
        local p = Levels.pieces(step[1])[1]; add(g, p); assert(not run(g, 1)); g:remove(p.x, p.y)
        assert.equal(i + 1, Levels.step(level, g)); assert(not Levels.lost(level, g))
    end
    if answer then Levels.solve(level, g) end
    if answer and lift then assert(not run(g, 1)); add(g, lift); assert(not run(g, 1)); g:remove(lift.x, lift.y) end
    return run(g, 5)
end
-- Does what the bulb says, and nothing else, until it is won, and goes on the moment the glass has what a step is for
local function follow(level)
    local g, near = Grid.new(), nil; Levels.lay(level, g)
    for _ = 1, 30 do
        assert(not Levels.lost(level, g), "a color is lost"); near = Levels.closest(level, g, near); local p = near.next
        if p then
            if near.there then g:remove(p.x, p.y) elseif near.from then g:remove(near.from.x, near.from.y) end
            assert((Levels.left(level, g)[p.type] or 0) > 0, "there is no " .. p.type .. " left"); add(g, p); if run(g, 0.4, near.step and function() return Levels.step(level, g) ~= near.step end) then return true end
        elseif near.lift then run(g, 1); g:remove(near.lift.x, near.lift.y); if run(g, 5) then return true end
        elseif run(g, near.waits and 3 or 5, near.waits and function() return Levels.step(level, g) ~= near.step end) then return true
        elseif near.waits and Levels.step(level, g) == near.step or not near.waits then          -- something from before is in the way: the hand shows it
            local key = assert(next(near.extra), "nothing left to do"); local x, y = key:match("^(-?%d+),(-?%d+)$"); g:remove(tonumber(x), tonumber(y))
        end
    end
end
-- A text as the game reads it, from the save. Every time with another seed, so that it isn't the one before
local another = 1000
local function read(text)
    another = another + 1
    local was, now = { settings.endless_expert, settings.endless_expert_map, settings.endless_seed }, nil
    settings.endless_expert, settings.endless_expert_map, settings.endless_seed = 0, text:gsub("\n", "|"), another
    now = Endless.get("endless_expert", {}); settings.endless_expert, settings.endless_expert_map, settings.endless_seed = unpack(was, 1, 3)
    return now and now.kept and now or nil
end
local function prove(map, name, lead)
    local n = 0
    for _, view in ipairs(Endless.views(map)) do
        local level = assert(read(Endless.view(map, view)), name .. " can't be read")
        assert(not play(level), name .. " is won as it comes, view " .. view[1] .. "," .. view[2])
        assert(play(level, true), name .. " isn't won by its answer, view " .. view[1] .. "," .. view[2])
        if lead then local ok, how = pcall(follow, level); assert(ok and how, name .. ": the bulb leads nowhere, view " .. view[1] .. "," .. view[2] .. " " .. tostring(how)) end
        n = n + 1
    end
    return n
end

describe("Endless: the order", function()

    it("in every round all of them once, in the first as they are, and it hangs on nothing but the seed and the number", function()
        save()
        for _, id in ipairs(Endless.IDS) do
            local list, seen, rounds = {}, {}, {}; for i, text in ipairs(BOARDS[id:match("_(%a+)$")]) do list[i] = text:gsub("^%d+:", "") end
            for n = 0, 6 * #list - 1 do
                local level, round = Endless.level(id, n), math.floor(n / #list)
                assert.equal(id, level.id); assert.is_true(level.endless)
                seen[round] = seen[round] or {}; assert(not seen[round][level.board]); seen[round][level.board] = true
                rounds[round] = (rounds[round] or "") .. level.board .. " "
                if round == 0 then assert.equal(Endless.view(list[level.board]:gsub("|", "\n"), { 1, 1 }), level.text) end
                if round == 1 then assert.not_equal(Endless.view(list[level.board]:gsub("|", "\n"), { 1, 1 }), level.text) end
                seen[n .. "map"] = level.text
            end
            local other = false; for round = 1, 5 do other = other or rounds[round] ~= rounds[0] end; assert(other, "always the same order")
            for n = 6 * #list - 1, 0, -1 do assert.equal(seen[n .. "map"], Endless.level(id, n).text) end          -- whatever was asked for before
        end
        local function order(seed) settings.endless_seed = seed; local out = ""; for n = 0, 15 do out = out .. Endless.level("endless_easy", n).board end return out end
        assert.equal(order(11), order(11)); assert(order(11) ~= order(12) or order(11) ~= order(13))
    end)

    -- With a list of its own: 60 ideas with one to ten boards each, and then another lot behind a "---". n: how many ideas
    local function lot(from, n, out) for i = from, from + n - 1 do for k = 1, i % 10 + 1 do out[#out + 1] = ("%d:%s"):format(i, k % 2 == 0 and "R> ?/ *R>" or "G> ?@E *G>") end end return out end
    local function with(list, run)
        local kept = package.loaded["game.endless_data"]
        package.loaded["game.endless"], package.loaded["game.endless_data"], package.loaded["game.endless_expert"] = nil, { easy = list, medium = {}, hard = {} }, {}
        local ok, e = pcall(run, require "game.endless")
        package.loaded["game.endless"], package.loaded["game.endless_data"], package.loaded["game.endless_expert"] = Endless, kept, BOARDS.expert
        assert(ok, e)
    end
    it("an idea comes one to three times in a row, from easy to hard, and then not for a long while", function()
        local list = lot(1, 60, {}); local idea = {}; for i, entry in ipairs(list) do idea[i] = tonumber(entry:match("^%d+")) end
        with(list, function(E)
            for seed = 1, 25 do
                save({ endless_seed = seed }); local seen, last, before, run = {}, {}, nil, 0
                for n = 0, #list - 1 do
                    local at = E.level("endless_easy", n).board; assert(not seen[at]); seen[at] = true
                    if idea[at] == idea[before or 0] then run = run + 1; assert.equal(before + 1, at)
                    else assert(not last[idea[at]] or n - last[idea[at]] > 25, "again after " .. n - (last[idea[at]] or 0)); run = 1 end
                    assert(run <= 6, "two runs side by side at most"); last[idea[at]], before = n, at
                end
            end
        end)
    end)

    it("new boards behind the others change nothing about the order of those", function()
        local function order(list, count) local out = {}; with(list, function(E) save({ endless_seed = 5 }); for n = 0, count - 1 do local l = E.level("endless_easy", n); out[n + 1] = l.board .. l.map end end); return out end
        local first = lot(1, 30, {}); local n = #first; local more = lot(1, 30, {}); more[#more + 1] = "---"; lot(31, 30, more)
        local one, two = order(first, n), order(more, #more - 1)
        for i = 1, n do assert.equal(one[i], two[i]) end
        local seen = {}; for i = n + 1, #more - 1 do local at = tonumber(two[i]:match("^%d+")); assert(at > n and not seen[at]); seen[at] = true end
    end)

    it("a text in the save that makes no sense isn't read, or the bulb and the machine would stop at it", function()
        save(); local board = "R> ?@E *R>"
        assert(read("steps=1,1 @E=1,1 R:" .. board)); assert(read("within=1.5;flashes=2:R> ?@E *R>~"))
        for _, bad in ipairs({ "steps=1,1 @XYZ=1,1 R:" .. board, "steps=1,1 @=1,1 R:R> ?% *R>", "steps=1,1 @EE=1,1 R:" .. board, "steps=1,1 +XX=1,1 R:R> ?+WN *R>", "steps=1,1 +=1,1 R:R> ?+WN *R>",
            "steps=1,1 %X=1,1 R:R> ?%W *R>", "steps=1,1 W>=1,1 R:R> ?R> *R>", "within=0;flashes=2:R> ?@E *R>~", "within=-1:" .. board, "within=1e309:" .. board, "within=nan:" .. board,
            "pure=2;steps=1,1 @E=1,1 R:" .. board, "pure=-5;steps=1,1 @E=1,1 R:" .. board, "R> ?@EE *R>", "R> @NNNN *R>" }) do assert(not read(bad), "it was read: " .. bad) end
        local row = ("."):rep(10, " "); local rows = {}; for i = 1, 10 do rows[i] = row end; rows[1], rows[10] = "R> *R>" .. (" ."):rep(8), "?/" .. (" ."):rep(9)
        if #rows[1]:gsub("%S+", "x") > 0 then assert(not read(table.concat(rows, "|")), "larger than hints can say") end
    end)

    it("one that is dropped isn't the first of the next round, and none for this player is found out without making an order", function()
        with({ "1:R> ?/ *R>", "2:G> ?@E *G>", "3:B> ?/ *B>" }, function(E)
            for seed = 1, 40 do for at = 0, 8 do
                save({ endless_seed = seed, endless_easy = at }); local before = E.level("endless_easy", at).board
                E.drop("endless_easy"); assert(E.level("endless_easy", settings.endless_easy).board ~= before, "again")
            end end
            save(); local sorted, sort = 0, table.sort; table.sort = function(...) sorted = sorted + 1; return sort(...) end
            local ok, none = pcall(E.next, "endless_easy", {}); table.sort = sort
            assert(ok and none == nil); assert.equal(0, sorted)
        end)
    end)

    it("a Light of one's own beyond the edge: whoever still wants to be led is shown it", function()
        local level = { id = "endless_easy", endless = true, map = ". . . .\n. . . .\n?R> . . *R>\n. . . ." }
        local g = Grid.new(); Levels.lay(level, g); add(g, { x = 0, y = 2, type = "SOURCE", config = { color = "R", dir = "E" } })
        local near = Levels.closest(level, g); assert(near.own); assert.equal(1, near.next.x); assert.equal(0, near.from.x); assert.equal(2, near.from.y)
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
        BOARDS.easy[1], BOARDS.easy[2] = ". . Rv . .|R> . ?+WN . *R>", ". Gv . . .|. ?/ . . *G>|R> . +WNG . *R>"          -- in the hand, on the board
        Endless.load(true)
        local ok, problem = pcall(function()
            save()
            for _ = 1, 6 do local level = Endless.next("endless_easy", known); assert(not level.map:find("?+", 1, true), "gives a Boost"); there = there + (level.map:find("+", 1, true) and 1 or 0) end
            assert.equal(6, there); known.mine.BOOSTER = true
            local given = 0; for _ = 1, 6 do given = given + (Endless.next("endless_easy", known).map:find("?+", 1, true) and 1 or 0) end; assert(given > 0)
        end)
        for i, map in ipairs(real) do BOARDS.easy[i] = map end; Endless.load(true)
        assert(ok, problem)
    end)

    it("one that is there no more, or can't be read, or a number that makes no sense: on to another one", function()
        local list, hard = BOARDS.easy, BOARDS.hard
        for _, odd in ipairs({ -1, 1.5, "x", 1e300, 0 / 0, 999 }) do save({ endless_easy = odd }); assert.is_not_nil(Endless.get("endless_easy", EVERY)) end
        save(); Endless.get("endless_easy", EVERY); settings.endless_easy = 3
        local kept = { unpack(list) }; for i = #list, 2, -1 do list[i] = nil end; Endless.load(true)
        settings.endless_seed = 5; assert.is_not_nil(Endless.get("endless_easy", EVERY))
        list[1] = ". . what .\nR> . . *R>"; settings.endless_seed = 6; settings.endless_easy_map = "what . what"; Endless.load(true)
        local ok = pcall(function() assert.is_nil(Endless.get("endless_easy", EVERY)) end)
        for i, map in ipairs(kept) do list[i] = map end; Endless.load(true)
        assert(ok); BOARDS.hard = hard; assert.is_nil(Endless.get("endless_none", EVERY)); assert.is_nil(Endless.get(nil, EVERY))
    end)

    it("the one somebody is at stays, whatever an update does to the others, and to the pieces it takes", function()
        local list = BOARDS.easy; local all = { unpack(list) }
        save(); local map = Endless.next("endless_easy", EVERY).map
        settings.endless_seed = 77; for i = 1, #list do list[i] = "R> . *R>" end          -- so that the one before isn't remembered
        Endless.load(true)
        local ok, e = pcall(function() assert.equal((map:gsub("|", "\n")), Endless.get("endless_easy", {}).map); assert.not_equal(map, Endless.next("endless_easy", EVERY).map) end)
        for i, m in ipairs(all) do list[i] = m end; Endless.load(true)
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
        collectgarbage(); collectgarbage(); local n = 0; for _ in pairs(seen) do n = n + 1 end; assert(n <= #Endless.IDS, n .. " are still there")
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
        save(); for name, list in pairs(BOARDS) do for i, map in ipairs(list) do if name ~= "expert" then n = n + prove((map:gsub("|", "\n")), name .. " " .. i) end end end
        assert(n > 100)
    end)

    it("what is in front of the map is mirrored and recolored with it, and every sign of a board that beats or remembers", function()
        local text = "flashes=2;keep=RGB;pure=0.975;steps=2,1 \\=3,2 B&1,2 @NE=4,1 G  3,2 M:?R> . ?# +WSB *RB^~\n-# *CYM>~ ?+WN *R>! ."
        assert.equal(text, Endless.view(text, { 1, 1 }))
        assert.equal("flashes=2;keep=RGB;pure=0.975;steps=4,1 /=3,2 B&5,2 @NW=2,1 G  3,2 M:*RB^~ +ESB ?# . ?R<\n. *R<! ?+EN *CYM<~ -#", Endless.view(text, { 2, 1 }))
        assert.equal("flashes=2;keep=RGB;pure=0.975;steps=2,2 /=3,1 B&1,1 @SE=4,2 G  3,1 M:-# *CYM>~ ?+WS *R>! .\n?R> . ?# +WNB *RBv~", Endless.view(text, { 3, 1 }))
        assert.equal("flashes=2;keep=BGR;pure=0.975;steps=4,2 \\=3,1 R&5,1 @SW=2,2 G  3,1 M:. *B<! ?+ES *YCM<~ -#\n*BRv~ +ENR ?# . ?B<", Endless.view(text, { 4, 2 }))
        assert.equal(8, #Endless.views("steps=1,1 /=2,2 M:W> ?/ *M>|. +WN .")); assert.equal(24, #Endless.views("W> *C> *M>"))          -- V17: no cyan where white is, unless it was there
    end)
end)

describe("Endless: Expert", function()

    local MEMORY = 3 * Levels.PER_CHAPTER          -- so many levels come before that chapter
    local LAST = 4 * Levels.PER_CHAPTER            -- and before Machines
    local function text(i) return (BOARDS.expert[i]:gsub("^%d+:", "")) end
    -- In one board, as somebody who has solved everything
    local function at(i) another = another + 1; local s = start({ endless_seed = another, solved = first(ALL), endless_expert = 0, endless_expert_map = text(i), open = "level:endless_expert" }); s:_goto(nil); frames(s, 30); return s end

    it("a text says all that a level does, and a board in the save has it too", function()
        save()
        for i, id in ipairs(EXPERT) do
            local level, now = Levels.get(id), assert(read(text(i)), id)
            assert.equal(level.flashes, now.flashes); assert.equal(level.within, now.within); assert.equal(#(level.steps or {}), #(now.steps or {})); assert.equal(level.steps == nil, now.steps == nil)
            for k, step in pairs(level.steps or {}) do if type(step) == "table" then assert.same(step, now.steps[k]) else assert.equal(step, now.steps[k]) end end
            local l, m = Levels.read(level), Levels.read(now); assert.equal(#l.rings, #m.rings); assert.equal(#l.solution, #m.solution); assert.equal(l.lift ~= nil, m.lift ~= nil)
        end
    end)

    for i, id in ipairs(EXPERT) do
        it("every view of " .. id .. " is won by its answer after its steps, and the bulb leads there", function() save(); assert(prove(text(i), id, true) >= 4) end)
    end

    it("what makes no sense in front of a map is passed over, in the list as in the save", function()
        local map, good, list, all = ". ?/ .|R> . *R>", BOARDS.expert[1], BOARDS.expert, { unpack(BOARDS.expert) }
        local BAD = { "flashes=x", "flashes=99", "within=", "keep=X", "pure=p", "lift=1", "steps=2,1 /", "steps=2,1 /=R", "steps=/=2,1 R", "steps=2,1 /=2,1 X", "steps=9,9 /=2,1 R", "steps=2,1 @N=2,1 R", "steps=2,1 what=2,1 R", "steps", "R> ?W> *R>", "R> ?/ *RB>" }
        local ok, e = pcall(function()
            for _, bad in ipairs(BAD) do
                for i = #list, 1, -1 do list[i] = nil end; local text = bad:find(">") and bad or bad .. ":" .. map; list[1], list[2] = "1:" .. text, good; Endless.load(true)
                save(); for _ = 1, 3 do assert.equal(2, Endless.next("endless_expert", EVERY).board, bad) end
                another = another + 1; save({ endless_seed = another, endless_expert = 0, endless_expert_map = text }); assert.is_nil(Endless.get("endless_expert", EVERY).kept, bad)
            end
        end)
        for i, one in ipairs(all) do list[i] = one end; Endless.load(true)
        assert(ok, e)
    end)

    it("comes with Machines: before that a dot that says no; and what beats only once one has made something beat", function()
        for n, open in pairs({ [MEMORY] = false, [LAST - 3] = false, [LAST - 2] = true, [LAST] = true, [ALL] = true }) do
            local s = page(n); assert.equal(open, s.view.dial.endless.endless_expert, n); assert.is_true(s.view.dial.endless.endless_hard)
            sounds = {}; tap(s, s.view.layout.doors[4]); assert.equal(open and "enter" or "reject", sounds[#sounds])
            if not open then assert.is_not_nil(s.view.lock); assert.equal("levels", s.view.screen); assert.is_nil(settings.endless_expert_map)
            else
                local beats, seen = false, 0; for _ = 1, 2 * #EXPERT do assert.equal("endless_expert", s.level.id); beats = beats or s.level.text:find("~") ~= nil; seen = seen + (s.level.steps and 1 or 0); s:_button("skip") end
                assert.equal(n == ALL, beats); assert(seen > 0)
            end
        end
        -- A save that is ahead of itself; and one that is in the middle of a puzzle keeps it
        local s = start({ open = "level:endless_expert", solved = first(LAST - 3) }); assert.is_nil(s.level.endless)
        s = start({ open = "level:endless_expert", solved = first(LAST - 2), endless_expert = 0, endless_expert_map = text(5) }); assert.equal("endless_expert", s.level.id); assert.equal(2, s.level.flashes)
    end)

    it("a Light in the hand, a beat and a memory only for who has had them, by the levels that are solved", function()
        local list, all = BOARDS.expert, { unpack(BOARDS.expert) }
        local function gets(solved, text)
            for i = #list, 1, -1 do list[i] = nil end; list[1] = text; Endless.load(true); save()
            return Endless.next("endless_expert", Sandbox.known(solved)) ~= nil
        end
        local ok, e = pcall(function()
            local light, block, beat, steps = "?R> . *R>", "R> -# *R>", "flashes=2:R> ?/ *R>~", "steps=2,1 /=1,1 R:R> ?/ *R>"
            assert(not gets({ first = true, wash = true, mind = true }, light)); assert(gets({ company = true }, light))
            assert(not gets({ first = true, g_chain = false }, block)); assert(gets({ wash = true }, block))
            assert(not gets({ first = true, winner = true }, beat)); assert(gets({ first = true, faster = true }, beat))
            assert(not gets({ first = true, faster = true }, steps)); assert(gets({ first = true, wash = true }, steps))
        end)
        for i, one in ipairs(all) do list[i] = one end; Endless.load(true)
        assert(ok, e)
    end)

    -- Asks the bulb and does what it shows, until it is solved. Returns how often it asked for a reset
    local function lead(s)
        local resets = 0
        for _ = 1, 40 do
            local l = s.view.level
            for _ = 1, 4 do if not s.view.won and not s.view.modal and not (l.goal and not l.goal.spot) and not l.show then s:_button("hint") end end
            local p, show = l.goal, l.show
            if s.view.won then return resets
            elseif s.view.modal then resets = resets + 1; assert.is_true(Levels.lost(s.level, s.grid)); tap(s, s.view.layout.ask[2]); assert.is_false(Levels.lost(s.level, s.grid)); frames(s, 30)
            elseif p then
                if show and show.key == "bring" then local x, y = next(show.cells):match("^(-?%d+),(-?%d+)$"); s:_move({ x = tonumber(x), y = tonumber(y) }, { x = p.x, y = p.y })
                elseif not s.grid:get(p.x, p.y) then assert(s:_left(p.type) > 0); s:_place(p.x, p.y, p.type, p.config) end
                if not Levels.same(p, s.grid:get(p.x, p.y)) then s:_configure(p.x, p.y, p.config) end; frames(s, 60)
            elseif show and show.key == "back" then frames(s, 60); if s.view.won then return resets end; for key in pairs(show.cells) do local x, y = key:match("^(-?%d+),(-?%d+)$"); s:_delete(tonumber(x), tonumber(y)) end; frames(s, 60)
            else frames(s, 60) end
        end
        error(s.level.text .. ": the bulb leads nowhere")
    end
    it("in the game the bulb leads through each of them, in two views, and the way on leads to the next", function()
        local s = playing(4); for _ = 1, 2 * #EXPERT do assert.equal(0, lead(s)); tap(s, s.view.layout.next); frames(s, 2); assert.is_nil(s.view.won); assert.equal("endless_expert", s.level.id) end
    end)

    it("the bulb asks for a reset where a color is lost, after it all is as it came, glass too, and it leads on from there", function()
        local s = at(3)
        for _, k in ipairs({ 3, 1 }) do local p = Levels.pieces(s.level.steps[k][1])[1]; s:_place(p.x, p.y, p.type, p.config); frames(s, 90); s:_delete(p.x, p.y) end          -- the last one first
        assert.is_true(Levels.lost(s.level, s.grid)); tap(s, s.view.layout.hint); assert.equal("reset", s.view.modal.kind); tap(s, s.view.layout.ask[2])
        local n = 0; for key, p in pairs(Levels.read(s.level).fixed) do if p.glass then assert.same(p.glass, s.grid.cells[key].glass); n = n + 1 end end; assert.equal(3, n)
        assert.is_false(s:_canReset()); assert.is_true(s:_canSkip()); assert.equal(0, lead(s))
    end)

    it("one that is left in the middle, also when the app is closed and an update has other boards, goes on with the glass as it was", function()
        local list, all = BOARDS.expert, { unpack(BOARDS.expert) }
        local ok, e = pcall(function()
            for _, i in ipairs({ 1, 2, 3 }) do
                for i, one in ipairs(all) do list[i] = one end; Endless.load(true)
                local s = at(i); assert.equal(1, #s.view.layout.tray)
                local p = Levels.pieces(s.level.steps[1][1])[1]; s:_place(p.x, p.y, p.type, p.config); frames(s, 90); assert.equal(2, Levels.step(s.level, s.grid)); s:_delete(p.x, p.y); frames(s, 10)
                tap(s, s.view.layout.home); assert.equal("levels", s.view.screen); assert.equal("endless_expert", s.view.dial.pick); assert.is_not_nil(s.view.dial.mini); s:focus(false)
                for i = #list, 2, -1 do list[i] = nil end; list[1] = "flashes=3:R> ?/ *R>~"; Endless.load(true); another = another + 1; settings.endless_seed = another
                s = start(settings); tap(s, s.view.layout.levels); tap(s, s.view.layout.doors[4]); frames(s, 30)
                assert.equal(Endless.view((all[i]:gsub("^%d+:", "")), { 1, 1 }), Endless.view(s.level.text, { 1, 1 })); assert.equal(2, Levels.step(s.level, s.grid)); assert.is_nil(s.view.won); assert.equal(0, lead(s))
            end
        end)
        for i, one in ipairs(all) do list[i] = one end; Endless.load(true)
        assert(ok, e)
    end)
end)

describe("Endless: the page", function()

    it("is behind the last chapter, by its mark or a finger that goes across", function()
        local s = page(ALL); assert.equal(#Levels.CHAPTERS + 1, s.view.dial.chapter); assert.is_true(s.view.dial.open)
        assert.equal(4, #s.view.layout.doors); assert(s.view.layout.endless.x > s.view.layout.chapters[#Levels.CHAPTERS].x)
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

    -- Nothing of it can be found: not by its place, a finger that goes across, or its number
    local function isHidden(s)
        local L = s.view.layout; assert.is_false(L.endless.there); assert.is_nil(s.view.dial.endless)
        s:_turnTo(#Levels.CHAPTERS); assert.equal(#Levels.CHAPTERS, s.view.dial.chapter); s:_turnTo(#Levels.CHAPTERS + 1); assert.equal(#Levels.CHAPTERS, s.view.dial.chapter)
        s:touchpressed(1, 300, 640); for i = 1, 8 do s:touchmoved(1, 300 - i * 12, 640); frames(s) end; s:touchreleased(1, 204, 640); assert.equal(#Levels.CHAPTERS, s.view.dial.chapter)
        local last = L.chapters[#L.chapters]; for x = last.x + last.w + 14, L.sw - 1, 4 do local _, b = s:hit(x, last.y + last.h / 2); assert(not (b and b.id == L.endless.id), "found at " .. x) end
        assert.is_nil(settings.endless)
    end
    it("comes when the last level is solved, all four at once, and shows itself in the levels, once; before that nothing hints at it", function()
        for _, n in ipairs({ 0, Levels.ENOUGH, 40, ALL - 1 }) do local s = start({ endless_open = 0, solved = first(n), open = "level:" .. Levels.LIST[1].id }); s:_goto("levels"); isHidden(s) end
        -- With the levels left out that can be left out
        local solved = {}; for i, level in ipairs(Levels.LIST) do local at = (i - 1) % Levels.PER_CHAPTER + 1; if at ~= 3 and at ~= 6 and i < ALL then solved[#solved + 1] = level.id end end
        for _, had in ipairs({ first(ALL - 1), table.concat(solved, ",") }) do
            local s = start({ endless_open = 0, solved = had, open = "level:" .. Levels.LIST[ALL].id }); s:_goto(nil); assert.equal(Levels.LIST[ALL], s.level); solve(s)
            assert.equal(#Levels.CHAPTERS + 1, settings.opened); assert.equal(2, settings.endless_open)
            sounds = {}; frames(s, 30); tap(s, s.view.layout.next); assert.equal("levels", s.view.screen); assert.is_true(s.view.layout.endless.there); assert.equal(#Levels.CHAPTERS, s.view.dial.chapter)
            assert.equal(#Levels.CHAPTERS + 1, s.view.opened.chapter); frames(s, 60); assert.equal("opened", sounds[#sounds]); assert.is_nil(settings.opened)
            tap(s, s.view.layout.endless); for _, id in ipairs(Endless.IDS) do assert.is_true(s.view.dial.endless[id], id) end
            tap(s, s.view.layout.doors[4]); assert.equal("endless_expert", s.level.id)
            s = start(settings); s:_goto("levels"); assert.is_nil(s.view.opened); assert.is_true(s.view.layout.endless.there)          -- and it is there for good
        end
        -- Whichever level is the last one later: who has it keeps it
        save({ endless_open = 2 }); assert.is_true(Endless.isOpen({})); assert.is_true(Endless.isOpen({}, "endless_expert"))
    end)

    it("whoever had it with the second chapter, up to build 232, has it still; somebody new hasn't", function()
        for n, open in pairs({ [0] = false, [Levels.ENOUGH - 1] = false, [Levels.ENOUGH] = true, [ALL - 1] = true, [ALL] = true }) do
            local s = page(n); assert.equal(n == ALL and 2 or open and 1 or 0, settings.endless_open)
            if open then assert.is_not_nil(s.view.dial.endless) else isHidden(s) end
        end
        -- It is looked at once, and not again when more is solved
        local s = page(3); settings.solved = first(20); s = start(settings); s:_goto("levels"); isHidden(s)
        for _, bad in ipairs({ "x", 0 / 0, -1, 7 }) do s = start({ endless_open = bad, solved = first(20), open = "level:first" }); s:_goto("levels") end
        Levels.allOpen = true
        local ok, err = pcall(function() local s = page(0); assert.is_true(s.view.dial.open); for _, id in ipairs(Endless.IDS) do assert.is_true(s.view.dial.endless[id]) end end)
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
        for i = #kept, 1, -1 do kept[i] = nil end; Endless.load(true)
        local ok, e = pcall(function() local s = page(ALL, { endless = "endless_hard" }); assert.equal("endless_easy", s.view.dial.pick); assert.is_not_nil(s.view.dial.mini) end)
        for i, m in ipairs(all) do kept[i] = m end; Endless.load(true)
        assert(ok, e)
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
        for i = 1, #Endless.IDS do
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

    it("one that stops the game twice is gone, with its board: on to the next; and so are all of them if it is their small board in the menus", function()
        local s = playing(3); put(s, 1, 0); local map, n = s.level.map, settings.endless_hard
        s:crashed(); s = start(settings); assert.equal(map, Endless.get("endless_hard", EVERY).map)
        s:_door("endless_hard"); s:crashed(); assert.equal("2 level:endless_hard", settings.crashed); s = start(settings)
        assert.equal("", settings.crashed); s:_door("endless_hard"); assert(settings.endless_hard > n); assert.not_equal(map, s.level.map); assert.equal("", settings.board_level_endless_hard or "")
        s = page(ALL); s:_door("endless_easy"); s:_goto("levels"); local was = settings.endless_easy
        for _ = 1, 3 do s:crashed(); s = start(settings) end; assert(settings.endless_easy > was)
    end)
end)

if there then
    describe("Endless: the boards in the file", function()
        for _, name in ipairs({ "easy", "medium", "hard" }) do
            it(name .. ": every one is won by its answer and not as it comes, in every view", function()
                assert(#REAL[name] > 0)
                -- All of them are checked where they are made (tools/lab/main.lua endless check). Here only some, others every day
                local day, step = math.floor(os.time() / 86400), math.max(1, math.floor(#REAL[name] / 25))
                for i, entry in ipairs(REAL[name]) do if entry ~= "---" then
                    local idea, map = entry:match("^(%d+):(.+)$"); assert(idea and #map > 20, name .. " " .. i)
                    if (i + day) % step == 0 then save(); prove((map:gsub("|", "\n")), name .. " " .. i) end
                end end
            end)
        end
    end)
end
if alsoThere and #REAL_EXPERT > 0 then
    describe("Endless: the boards in the file for Expert", function()
        it("every one can be read, and is won by its answer after its steps, where the bulb leads, in every view", function()
            local day, step = math.floor(os.time() / 86400), math.max(1, math.floor(#REAL_EXPERT / 3)); save()          -- as above: only a few, they take long
            for i, entry in ipairs(REAL_EXPERT) do if entry ~= "---" then
                local idea, text = entry:match("^(%d+):(.+)$"); assert(idea and read(text), "expert " .. i .. " can't be read: " .. entry)
                if (i + day) % step == 0 then prove(text, "expert " .. i, true) end
            end end
        end)
    end)
end

Save.get, Save.set, Save.flush, Sounds.play = real.get, real.set, real.flush, real.play
for _, name in ipairs({ "game.renderer", "game.scene", "game.endless", "game.endless_data", "game.endless_expert", "game.layout" }) do package.loaded[name] = saved[name] end

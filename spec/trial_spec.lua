-- TRIAL: the ten levels of game/trial.lua can be solved, not by less than their answer, and stand behind the others without changing them.

local Levels = require "game.level_book"
local Goals  = require "game.goals"
local Grid   = require "game.grid"
local Solver = require "game.solver"
local Trial  = require "game.trial"
local STEP   = require("game.objects").Rules.STEP

local function board(level) local g = Grid.new(); Levels.lay(level, g); return g end
local function put(g, p) g:remove(p.x, p.y); assert(g:place(p.x, p.y, { type = p.type, config = p.config })) end
local function play(g, seconds)
    local machine, goals = Solver.compile(g:toLayout()), Goals.new(g.holes)
    for i = 1, seconds / STEP do machine:step(STEP); if goals:update(machine.beams, STEP, true, machine) then return i * STEP end end
end
-- Does the steps of a level, all or some of them
local function steps(level, g, skip)
    for i, s in ipairs(level.steps or {}) do if i ~= skip then
        local p = Levels.pieces(s[1])[1]
        put(g, p); assert.is_nil(play(g, 1.5)); g:remove(p.x, p.y); assert.is_nil(play(g, 1))
    end end
end

describe("Trial levels", function()

    it("are ten, each with an idea of its own, a first idea that fails, and a machine for the first hint", function()
        local Snippets, seen = require "game.snippets", {}
        assert.equal(Levels.PER_CHAPTER, #Trial.LEVELS)
        for _, level in ipairs(Trial.LEVELS) do
            assert(#level.learn > 15 and #level.first > 15 and not seen[level.id] and not seen[level.learn]); seen[level.id], seen[level.learn] = true, true
            assert.is_nil(Levels.get(level.id), "an id of its own"); assert(Trial.SNIPPETS[level.idea] or Snippets.LIST[level.idea], level.idea)
            local l, n = Levels.read(level), 0
            for _, count in pairs(l.give) do n = n + count end
            assert(n >= 2 or level.steps, level.id .. " is one piece on the right square")
        end
    end)

    for _, level in ipairs(Trial.LEVELS) do
        it(level.name .. ": not solved as it comes, solved by its answer within 5 s, and by nothing less", function()
            assert.is_nil(play(board(level), 12))
            local all = Levels.read(level).solution
            local g = board(level); steps(level, g); for _, p in ipairs(all) do put(g, p) end
            local t = play(g, 10); assert(t and t <= 5, tostring(t))
            for i = 1, #all do
                g = board(level); steps(level, g); for k, p in ipairs(all) do if k ~= i then put(g, p) end end
                assert.is_nil(play(g, 12), "without piece " .. i)
            end
            for i = 1, #(level.steps or {}) do
                g = board(level); steps(level, g, i); for _, p in ipairs(all) do put(g, p) end
                assert.is_nil(play(g, 12), "without step " .. i)
            end
        end)
    end

    it("their small machines show it: the ring is dark before, and lit at the end", function()
        for name, def in pairs(Trial.SNIPPETS) do
            def.id = name
            local g, goals = board(def), nil
            local function lit() local m = Solver.compile(g:toLayout()); for _ = 1, 1.3 / STEP do m:step(STEP) end; return Goals.state(g.holes[1], m.beams) == "lit" end
            assert(not lit(), name)
            for _, act in ipairs(def.acts) do
                local kind, x, y = act:match("^(%a+) (%d+),(%d+)"); x, y = tonumber(x), tonumber(y)
                if kind == "take" then g:remove(x, y) else for _, p in ipairs(Levels.read(def).solution) do if p.x == x and p.y == y then put(g, p) end end end
                assert(lit(), name .. ": " .. act)
            end
        end
    end)

    it("are a chapter behind the others, open from the start, and leave those as they are", function()
        -- As when the game starts, with modules of its own
        local kept = {}; for name, m in pairs(package.loaded) do if name:match("^game%.") then kept[name] = m; package.loaded[name] = nil end end
        local ok, e = pcall(function()
            require("game.trial").install(); require("game.trial").install()
            local Book, Layout = require "game.level_book", require "game.layout"
            assert.equal(60, #Book.LIST); assert.equal(10, Book.PER_CHAPTER); assert.equal("Glass", Book.CHAPTERS[6])
            assert.equal("first", Book.LIST[1].id); assert.equal("yours", Book.LIST[50].id); assert.equal("g_white", Book.LIST[51].id)
            assert.is_true(Book.chapterOpen(6, {})); assert.is_false(Book.chapterOpen(5, {}))
            for n = 51, 60 do assert.is_true(Book.isOpen(n, {})) end assert.is_false(Book.isOpen(4, {}))
            assert.equal("first", Book.current({}).id); assert.equal("g_culprit", Book.current({ g_white = true }).id)
            local L = Layout.compute(375, 647, 7, 7, nil)
            assert.equal(6, #L.chapters); assert(L.chapters[1].x >= 0 and L.chapters[6].x + L.chapters[6].w <= 375)
            assert(math.abs((L.chapters[1].x + L.chapters[6].x + L.chapters[6].w) / 2 - 375 / 2) < 1, "in the middle")
            require("game.style").setChapter(6); require("game.style").setChapter(nil)
        end)
        for name in pairs(package.loaded) do if name:match("^game%.") then package.loaded[name] = nil end end
        for name, m in pairs(kept) do package.loaded[name] = m end
        assert(ok, e)
    end)
end)

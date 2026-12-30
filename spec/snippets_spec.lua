-- What the game shows instead of saying it: small machines, the ladder of hints, and the hand on the board.

local saved = { renderer = package.loaded["game.renderer"], scene = package.loaded["game.scene"] }
local UI = require "game.ui"
-- Only what decides what is shown, without drawing any of it
package.loaded["game.renderer"] = { update = function(view, dt) UI.update(view, dt) end, draw = function() end }
package.loaded["game.scene"] = nil

local CF       = require "game.scene"
local Coach    = require "game.coach"
local Goals    = require "game.goals"
local Layout   = require "game.layout"
local Levels   = require "game.level_book"
local Save     = require "game.save"
local Screen   = require "game.screen"
local Snippets = require "game.snippets"
local Sounds   = require "game.sounds"

local SPEED = require("game.objects").Rules.SPEED          -- glass is this much faster than the times that are divided by it

local real = { get = Save.get, set = Save.set, flush = Save.flush, play = Sounds.play }
local settings, sounds

local ALL = "place,select,mirror,turn,flip,fill,color,arrow_on,arrow_off,"
    .. "place_MIRROR,place_ORB,place_BOOSTER,place_PRISM,place_SOURCE,place_WALL"
-- known: what the player has done before; everything unless told otherwise
local function open(id, known, calm)
    settings, sounds = { open = "level:" .. id, known = known or ALL, reduce_motion = calm and 1 or 0 }, {}
    Screen.w, Screen.h = 390, 766
    Save.get, Save.set, Save.flush = function(k) return settings[k] end, function(k, v) settings[k] = v end, function() end
    Sounds.play = function(n) sounds[#sounds + 1] = n end
    UI.reset()
    local s = setmetatable({}, { __index = CF })
    s:load()
    return s
end
local function frames(s, seconds) for _ = 1, math.floor(seconds * 60 + 0.5) do s:update(1 / 60) end end
local function centre(r) return r.x + r.w / 2, r.y + r.h / 2 end
local function tap(s, x, y) s:touchpressed(1, x, y); s:touchreleased(1, x, y) end
local function hint(s) tap(s, centre(s.view.layout.hint)); s:update(1 / 60) end
local function solution(s) return Levels.read(s.level).solution end
local function put(s, p) s:_place(p.x, p.y, p.type, p.config); s.view.selected = nil end

describe("Small machines", function()

    it("every level has a first step, and every machine is there for one", function()
        local used = {}
        for _, level in ipairs(Levels.LIST) do
            local name = Snippets.OF[level.id]
            assert(name == "back" or Snippets.LIST[name], level.id .. " has nothing to show")
            used[name] = true
            local s = open(level.id); frames(s, 0.1); hint(s)
            local l = s.view.level
            assert((l.snippet ~= nil) == (name ~= "back") and (l.ways ~= nil) == (name == "back"), level.id)
            if l.ways then for _, way in ipairs(l.ways) do assert(#way > 0, level.id .. ": no way to a ring") end end
        end
        for name in pairs(Snippets.LIST) do assert(used[name], name .. " is never shown") end
    end)

    -- What the rings say before the hand comes, and at the end, in the order they are on the map
    local STATES = {
        bend = "idle>lit", swap = "wrong_color wrong_color>lit lit",
        share = "idle lit idle>lit lit lit", mix = "wrong_color>lit", twice = "idle lit>lit lit",
        pass = "idle lit>lit lit", split = "idle wrong_color idle>lit lit lit",
        join = "lit idle>lit lit", trade = "idle wrong_color>lit lit", boost = "faint>lit",
        wash = "idle>lit", through = "wrong_color>lit", itself = "faint>lit", row = "faint>lit", chain = "idle>lit",
        opens = "idle>lit", behind = "lit lit wrong_color idle>lit lit lit lit", two = "wrong_color>lit", half = "idle wrong_color>lit lit", memory = "idle lit>lit idle", shorter = "faint>lit", tint = "wrong_color>lit", circle = ">", four = ">",
        sieve = "wrong_color>lit", dye = "wrong_color>lit", double = "wrong_color>lit", common = "wrong_color>lit", keep = "wrong_color>lit", lock = "idle>lit",
    }
    local function rings(p)
        local out = {}
        for i, ring in ipairs(p.mini.grid.holes) do out[i] = Goals.state(ring, p.mini.beams) end
        return table.concat(out, " ")
    end

    it("every one shows what it should, by the real rules, and then begins again", function()
        for name in pairs(Snippets.LIST) do
            local p = Snippets.new(name)
            local first = rings(p)
            while p.t < p.acts[1].t - 0.02 do p:update(1 / 60); assert.equal(first, rings(p)) end       -- it stands until the hand comes
            while p.t < p.acts.length - 0.05 do p:update(1 / 60) end
            assert.equal(STATES[name], first .. ">" .. rings(p))
            assert(p.acts.length <= 5.5, name .. " takes too long")
            for _ = 1, 6 do p:update(1 / 60) end
            assert(p.t < 0.2 and rings(p) == first, name .. " doesn't begin again")
        end
    end)

    it("in the circle three beams take turns once it is closed, and not before; four rest until one of them is gone", function()
      for name, keys in pairs({ circle = { "5,2,W", "3,3,S", "4,4,E" }, four = { "3,1,E", "6,2,E", "6,3,W" } }) do
        local p = Snippets.new(name)
        local changes, was = { before = 0, after = 0 }, {}
        while p.t < p.acts.length - 0.05 do
            p:update(1 / 60)
            for i, key in ipairs(keys) do
                local b = p.mini.beams[key]
                local on = b.r + b.g + b.b > (was[i] and 0.2 or 0.5)
                if was[i] ~= nil and on ~= was[i] then
                    local when = p.next == 1 and "before" or "after"
                    changes[when], changes[i] = changes[when] + 1, (changes[i] or 0) + 1
                end
                was[i] = on
            end
        end
        assert.equal(0, changes.before)
        for i = 1, 3 do assert((changes[i] or 0) >= 2, name .. ": beam " .. i .. " changes only " .. (changes[i] or 0) .. " times") end
      end
    end)
end)

describe("Hints", function()

    it("the idea, in Light the way to the rings, a square, then piece by piece: that solves every level", function()
        for i, level in ipairs(Levels.LIST) do
            local s = open(level.id)
            frames(s, 0.1)
            local l, before = s.view.level, next(s.grid.cells)
            hint(s); assert.is_nil(l.goal)
            if Snippets.OF[level.id] ~= "back" and i <= 10 then hint(s); assert(l.ways and not l.snippet, level.id) end
            hint(s); assert(l.goal and l.goal.spot and not l.snippet and not l.ways, level.id)       -- where, and not what
            assert.is_nil(l.show); assert.is_nil(l.picture)
            -- Where the order counts: each step does its work first, and what did it goes to where it is needed next
            for _, step in ipairs(level.steps or {}) do
                hint(s); assert.is_nil(l.goal.spot)
                local p, q = l.goal, Levels.pieces(step[1])[1]; assert(p.x == q.x and p.y == q.y and Levels.same(p, q), level.id)
                for key in pairs(s.grid.cells) do if not l.fixed[key] then local x, y = key:match("(%d+),(%d+)"); s:_delete(tonumber(x), tonumber(y)) end end
                put(s, p); assert.is_nil(l.goal); frames(s, 1.5); assert.is_nil(s.view.won)
            end
            if level.steps then for key in pairs(s.grid.cells) do if not l.fixed[key] then local x, y = key:match("(%d+),(%d+)"); s:_delete(tonumber(x), tonumber(y)) end end end
            for n = 1, #solution(s) do
                hint(s); assert.is_nil(l.goal.spot)
                local p = l.goal
                hint(s); assert.equal(p, l.goal)                      -- asking again shows nothing new until it is there
                put(s, p); assert.is_nil(l.goal)
                frames(s, 0.05)
            end
            if Levels.read(level).lift then          -- put there, and taken off again
                hint(s); hint(s); assert.is_nil(l.goal.spot)
                local p = l.goal; assert.equal("WALL", p.type); frames(s, 1)
                put(s, p); assert.is_nil(l.goal); assert.equal("back", l.show.key)
                frames(s, 1 / SPEED); assert.is_nil(s.view.hand)      -- there is the machine to look at
                frames(s, 8 / SPEED); assert.is_nil(s.view.won); assert.is_not_nil(s.view.hand)
                s:_delete(p.x, p.y); assert.is_nil(l.show)
            end
            for _ = 1, 35 do if not s.view.won then frames(s, 1) end end
            assert(s.view.won, level.id .. " isn't solved")
            assert(not l.snippet and not l.ways and not l.goal and not l.show)
        end
    end)

    it("the bulb rings once; what comes after that is a touch, and asking again for what is there is silent and moves nothing", function()
        local function heard(s) sounds = {}; hint(s); return table.concat(sounds, " ") end
        for _, id in ipairs({ "sides", "loop", "mix" }) do                -- the way back first, a machine and then the way, a machine
            local s = open(id); frames(s, 0.1); local l, stages = s.view.level, 0
            assert.equal("hint", heard(s))
            while not l.goal do assert.equal("step", heard(s)); stages = stages + 1 end
            assert(l.goal.spot and stages <= 2); assert.equal(s.view.time, l.goal.t + 1 / 60)
            local goal, t = l.goal, l.goal.t
            assert.equal("step", heard(s)); assert.is_nil(l.goal.spot)
            for _ = 1, 3 do frames(s, 0.3); assert.equal("", heard(s)); assert.equal(goal, l.goal); assert.equal(t, l.goal.t) end
            s:_reset(); frames(s, 0.1); assert.equal("hint", heard(s))                            -- from the start again
        end
        -- A machine that was sent away is something new to see
        local s = open("mix"); frames(s, 0.1); hint(s); tap(s, s.cam:cellCentre(2, 2)); assert.is_nil(s.view.level.snippet); assert.equal("step", heard(s)); assert.is_not_nil(s.view.level.snippet)
        -- The same hand about the same pieces goes on
        s = open("enough"); frames(s, 0.1); for _, p in ipairs(solution(s)) do put(s, p) end
        put(s, { x = 6, y = 2, type = "MIRROR", config = { orient = "NW" } }); put(s, { x = 7, y = 2, type = "MIRROR", config = { orient = "NW" } })
        s.goals.update = function() return false end; for _ = 1, 3 do hint(s) end
        local show = s.view.level.show; assert.equal("back", show.key); assert.equal("", heard(s)); assert.equal(show, s.view.level.show)
        -- Nothing left but the idea: the machine that plays it isn't begun again
        s = open("heartbeat"); s.goals.update = function() return false end; for _, p in ipairs(solution(s)) do put(s, p) end
        s.view.level.edited = -100; frames(s, 0.1); assert.equal("hint", heard(s)); local machine = s.view.level.snippet; frames(s, 0.5)
        assert.equal("", heard(s)); assert.equal(machine, s.view.level.snippet)
    end)

    it("a touch anywhere sends the small machine away at once, and the same tap still does what it does", function()
        local L
        for i, where in ipairs({ "board", "tray", "home" }) do
            local s = open("mix"); frames(s, 0.1); hint(s); L = s.view.layout
            assert.is_not_nil(s.view.level.snippet)
            local x, y
            if where == "board" then x, y = s.cam:cellCentre(2, 2) elseif where == "tray" then x, y = centre(L.tray[1]) else x, y = centre(L.home) end
            s:touchpressed(1, x, y); assert.is_nil(s.view.level.snippet)
            s:touchreleased(1, x, y); assert.is_nil(s.view.armed)      -- the tray wasn't there yet
            assert.equal(where == "home" and "levels" or nil, s.view.screen)
            if where == "tray" then
                tap(s, x, y); assert.equal("ORB", s.view.armed)        -- and now it is
                hint(s); assert.is_not_nil(s.view.level.snippet)       -- the machine comes back first
                assert.is_nil(s.view.level.goal)
            end
        end
    end)

    it("the same piece set wrong is shown beside how it should be; another one is taken out of the way", function()
        local s = open("share"); frames(s, 0.1)
        s:_place(4, 5, "ORB", { outputs = { "N", "E" } }); hint(s); hint(s); hint(s)
        local l = s.view.level
        assert.is_nil(l.picture); hint(s)                              -- not as long as only the square is shown
        assert.same({ "N", "E" }, l.picture.from.config.outputs); assert.same({ "N", "S" }, l.picture.to.config.outputs)
        s:_configure(4, 5, { outputs = { "S", "N" } }); assert.is_nil(l.picture); assert.is_nil(l.goal)

        s = open("g_orange"); frames(s, 0.1); l = s.view.level
        local p = solution(s)[1]
        s:_place(p.x, p.y, "MIRROR", { orient = "NW" }); hint(s); hint(s); assert.is_nil(l.show); hint(s)
        assert.equal("room", l.show.key); assert.is_true(l.show.cells[p.x .. "," .. p.y])
        frames(s, 1); assert.is_true(s.view.hand.lifted); assert.equal(p.x, s.view.hand.x)
        s:_delete(p.x, p.y); assert.is_nil(l.show); assert.is_not_nil(l.goal)
    end)

    it("what is too much goes back to the tray, one after the other", function()
        local s = open("enough"); frames(s, 0.1)
        for _, p in ipairs(solution(s)) do put(s, p) end
        put(s, { x = 6, y = 2, type = "MIRROR", config = { orient = "NW" } }); put(s, { x = 7, y = 2, type = "MIRROR", config = { orient = "NW" } })
        s.goals.update = function() return false end                    -- so that it isn't solved meanwhile
        for _ = 1, 3 do hint(s) end
        local l = s.view.level
        assert.equal("back", l.show.key); assert.is_true(l.show.cells["6,2"] and l.show.cells["7,2"])
        s:_delete(6, 2); assert.is_true(l.show.cells["7,2"]); assert.is_nil(l.show.cells["6,2"])
        s:_delete(7, 2); assert.is_nil(l.show); assert.is_false(s:_canHint())
    end)

    it("the bulb is gone while a board that is right only has to run, doesn't flicker, and comes back if that leads nowhere", function()
        local s = open("heartbeat"); frames(s, 0.1); assert.is_true(s.view.canHint)
        local function all() for _, p in ipairs(solution(s)) do put(s, p) end end
        all()
        while not s.view.won do frames(s, 1 / 60); assert(not s.view.canHint, "flickers") end
        frames(s, 0.1); assert.is_false(s.view.canHint)
        s:_delete(solution(s)[1].x, solution(s)[1].y); frames(s, 0.1); assert.is_true(s.view.canHint)       -- something to hint at again

        s = open("heartbeat"); s.goals.update = function() return false end
        all(); frames(s, 40 / SPEED - 1); assert.is_false(s.view.canHint)
        tap(s, centre(s.view.layout.hint)); assert.equal(0, s.view.level.asked)                              -- what isn't there can't be touched
        frames(s, 2); assert.is_true(s.view.canHint)
        for _ = 1, 4 do hint(s); assert.is_not_nil(s.view.level.snippet) end                                  -- the idea is all there is to say

        -- A machine of the player's own that runs and never gets there keeps its hints
        s = open("round"); s:_place(6, 3, "BOOSTER", { passFace = "N", feedFace = "W", exitFace = "S" })
        for _ = 1, 50 do frames(s, 1); assert.is_true(s.view.canHint) end
    end)

    it("where a Block is taken off again the bulb goes once it has done its work there, and not before", function()
        for _, id in ipairs({ "winner", "awake" }) do
            local s = open(id); local p = Levels.read(s.level).lift; frames(s, 1)
            local function all() for _, q in ipairs(solution(s)) do put(s, q) end; frames(s, 1) end
            put(s, p); frames(s, 1.2); s:_delete(p.x, p.y); assert.is_true(s:_canHint())                 -- the others aren't there yet
            all(); assert.is_true(s:_canHint())
            put(s, p); frames(s, 0.2); s:_delete(p.x, p.y); assert.is_true(s:_canHint()); frames(s, 1)       -- too soon
            -- Taken off its square, but put down on another one, so the board isn't right
            put(s, p); frames(s, 1.2); s:_move({ x = p.x, y = p.y }, { x = 1, y = 1 }); assert.is_true(s:_canHint())
            s:_reset(); frames(s, 1); all()
            put(s, p); frames(s, 1.2); assert.is_true(s:_canHint()); s:_delete(p.x, p.y)
            while not s.view.won do assert(not s:_canHint()); frames(s, 0.1) end
        end
    end)

    it("with a way of the player's own beyond the map there are the idea and the ways to the rings; who asks on is led, and nothing out there is ever carried away", function()
        local s = open("enough"); local l = s.view.level
        for _, p in ipairs(Levels.pieces("6,7 \\  6,10 \\")) do put(s, p) end; frames(s, 0.1)
        for n = 1, 2 do
            hint(s); frames(s, 6)
            assert((l.snippet ~= nil) == (n % 2 == 1) and (l.ways ~= nil) == (n % 2 == 0), n)
            assert.is_nil(l.goal); assert.is_nil(l.show); assert.is_nil(l.picture); assert.is_nil(s.view.hand)
        end
        for _ = 1, 6 do                                                                  -- asked again and again
            hint(s); frames(s, 6); assert(l.goal or l.show or l.snippet or l.ways, "a bulb that shows nothing")
            assert(not (l.show and l.show.cells["6,10"]), "takes it away")
        end
        s:_delete(6, 10); s:_endHints(); hint(s); hint(s); hint(s); assert.is_not_nil(l.goal)                    -- and without it as always
        hint(s); put(s, { x = 6, y = 10, type = "MIRROR", config = { orient = "NE" } }); assert.is_nil(l.goal); assert.is_nil(l.show); assert.is_nil(l.stage)
        s = open("company"); put(s, { x = 4, y = 7, type = "SOURCE", config = { color = "B", dir = "N" } }); frames(s, 0.1)
        assert.is_true(Levels.closest(s.level, s.grid).own)                               -- a Light needs none to come to it
    end)

    it("a Block that was put and lifted beside a piece that is one too many keeps the bulb", function()
        local s = open("winner"); local p = Levels.read(s.level).lift
        hint(s); hint(s); hint(s)
        for _, q in ipairs(solution(s)) do put(s, q) end; put(s, { x = 2, y = 3, type = "MIRROR", config = { orient = "NW" } }); frames(s, 1)
        put(s, p); frames(s, 1.2); s:_delete(p.x, p.y); frames(s, 0.1); assert(s.view.won or s:_canHint(), "no help, and it can't be won")
    end)

    -- A machine that ends as an answer does, turned, mirrored or stretched, gives it away. Alone the pieces say it: Lights and rings are always elsewhere
    it("no small machine is an answer of its level turned round", function()
        local Answers = require "game.answers"
        local function shape(list)
            local xs, ys, best = {}, {}, nil
            for _, p in ipairs(list) do xs[p.x], ys[p.y] = true, true end
            local function rank(set) local s, r = {}, {}; for k in pairs(set) do s[#s + 1] = k end; table.sort(s); for i, k in ipairs(s) do r[k] = i end return r, #s end
            local rx, w = rank(xs); local ry, h = rank(ys)
            for t = 0, 7 do
                local parts = {}
                for i, p in ipairs(list) do
                    local x, y = rx[p.x], ry[p.y]
                    if t % 2 == 1 then x = w + 1 - x end; if math.floor(t / 2) % 2 == 1 then y = h + 1 - y end; if t >= 4 then x, y = y, x end
                    parts[i] = x .. "," .. y .. p.type
                end
                table.sort(parts); local s = table.concat(parts, " "); if not best or s < best then best = s end
            end
            return best
        end
        for _, level in ipairs(Levels.LIST) do
            local name = Snippets.OF[level.id]
            if name ~= "back" then
                local p, mine = Snippets.new(name), {}
                while p.t < p.acts.length - 0.05 do p:update(1 / 60) end
                for key, cell in pairs(p.mini.grid.cells) do
                    local x, y = key:match("(%d+),(%d+)")
                    if cell.type ~= "SOURCE" then mine[#mine + 1] = { x = tonumber(x), y = tonumber(y), type = cell.type } end
                end
                local s = shape(mine)
                for _, answer in ipairs(Answers.of(level)) do
                    local pieces = Answers.pieces(level, answer)
                    assert(#pieces < 2 or #pieces ~= #mine or shape(pieces) ~= s, level.id .. ": " .. name .. " is its answer")
                end
            end
        end
    end)
end)

describe("The hand on the board", function()

    -- Runs until it does something. Returns what it is doing, or nil if it never came
    local function wait(s, seconds, field)
        for _ = 1, seconds * 60 do
            s:update(1 / 60)
            if s.view.hand and s.view.hand[field] then return s.view.hand end
        end
    end
    local function text(s) return require("game.board").encode(s.grid) end
    local function setting(s) return (text(s):gsub("(BOOSTER,%u+),[%d.,]+", "%1")) end          -- without what is in the glass, for that goes on by itself

    it("shows every control on the real one, changes nothing, and never comes again once that was done", function()
        for _, try in ipairs({
            { "sides", "MIRROR", 4, 5, { orient = "NW" }, "mirror" }, { "share", "ORB", 4, 5, { outputs = { "N", "E" } }, "arrow_off", "out_[NE]" },
            { "share", "ORB", 4, 5, { outputs = { "N", "E" } }, "arrow_on", "out_[SW]", "arrow_off" },
            { "behind", "PRISM", 4, 4, { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" }, "turn", "turn_c" },
            { "heartbeat", "SOURCE", 7, 6, { color = "R", dir = "E" }, "color", "color_[GB]" },
            { "ember", "BOOSTER", 3, 4, { passFace = "W", feedFace = "N", exitFace = "E" }, "flip", "bolt" },
        }) do
            local id, kind, x, y, config, lesson, control, also = unpack(try)
            local known = "," .. ALL .. ","
            known = known:gsub("," .. lesson .. ",", ","):gsub("arrow_on,", also and "" or "%0")
            local s = open(id, known)
            s:_place(x, y, kind, config); s:_select(x, y)
            local before = setting(s)
            -- Where the control is what the level is about, there is more time to find it out
            assert.is_nil(wait(s, id == "share" and 9.6 or id == "sides" and 7.9 or 4, control and "control" or "x"), lesson .. ": players find out themselves")
            local hand = wait(s, 3, control and "control" or "x")
            assert(hand, lesson .. " is never shown")
            if control then assert(hand.control:find(control), hand.control) else assert(hand.x == x and hand.y == y) end
            assert(not hand.lifted); assert.equal(before, setting(s))
            s:_learn(lesson); frames(s, 0.3)
            if id ~= "sides" then assert.is_nil(wait(s, 12, control and "control" or "x"), lesson .. " is shown again") end          -- in the first five it is, see below
        end
    end)

    it("the very first move comes after 3 s without a touch, out of the tray; and a touch sends the hand away", function()
        local s = open("first", "nothing")
        local x, y = s.cam:cellCentre(2, 4)
        local function touch() s:touchpressed(1, x, y); s:update(1 / 60); assert.is_nil(s.view.hand); s:touchreleased(1, x, y); s:update(1 / 60) end
        for _ = 1, 1 do assert.is_nil(wait(s, 2.8, "type"), "too soon"); touch() end       -- every touch starts the time again
        local hand = wait(s, 4, "lifted"); assert(hand and hand.out and hand.type == "MIRROR")
        touch(); frames(s, 0.5); assert.is_nil(s.view.hand)
    end)

    it("with a piece of the tray picked it comes after 3 s", function()
        local s, comes = open("sides", "nothing"), nil
        local show = Snippets.show; Snippets.show = function(view, what) comes = what.key; return show(view, what) end
        tap(s, centre(s.view.layout.tray[1])); frames(s, 2.9); assert.equal("MIRROR", s.view.armed); assert.is_nil(comes)
        s:touchpressed(1, 200, 2); frames(s, 0.1); s:touchreleased(1, 200, 2); frames(s, 2.9); assert.is_nil(comes)
        frames(s, 0.2); assert.equal("armed", comes); Snippets.show = show
        tap(s, s.cam:cellCentre(2, 4)); frames(s, 0.1); assert.is_true(s.known.place)
        s = open("sides", settings.known); assert.is_nil(wait(s, 8, "out"))
    end)

    it("in the first five levels whoever gets nowhere is shown it again, though they keep tapping and have done it before", function()
        -- Taps somewhere empty every 1.6 s. Returns what the hand did first, and when
        local function fumble(s, seconds)
            for i = 1, seconds * 60 do
                if i % 96 == 0 then local x, y = s.cam:cellCentre(1, 1); s:touchpressed(1, x, y); s:update(1 / 60); s:touchreleased(1, x, y) end
                s:update(1 / 60)
                local h = s.view.hand
                if h and (h.lifted or h.x) then return h.out and "bring" or h.x and "flip", i / 60 end
            end
        end
        local s = open("first"); local what, t = fumble(s, 20); assert.equal("bring", what); assert(t > 8 and t < 12, t)
        s = open("sides"); what = fumble(s, 20); assert.equal("bring", what)
        put(s, { x = 3, y = 4, type = "MIRROR", config = { orient = "NW" } }); assert.is_nil(fumble(s, 6), "right after something new")
        what = fumble(s, 14); assert.equal("flip", what); local before = text(s); local lean = 0
        for _ = 1, 60 do s:update(1 / 60); lean = math.max(lean, s.view.hand and s.view.hand.tilt or 0) end; assert(lean > 0.4, "it doesn't lean"); assert.equal(before, text(s))
        s:_select(3, 4); frames(s, 0.1); assert.is_not_nil(wait(s, 3, "x"), "selected is only half of it")
        s = open("friend"); assert.is_nil(fumble(s, 25), "later on they know")
        s = open("first"); s:_hint(); s:_endHints(); s.view.level.stage = "idea"; assert.is_nil(fumble(s, 15), "the bulb helps already")
    end)

    it("nothing on the board or in the tray is outlined for a lesson", function()
        for _, id in ipairs({ "first", "share", "ember" }) do
            local s = open(id, "nothing")
            for _ = 1, 60 * 6 do s:update(1 / 60); assert.is_nil(s.view.lesson); assert.is_nil(s.view.pulse) end
        end
    end)

    it("shows it three times and then leaves players alone for a while", function()
        local s, times, was = open("sides", "nothing"), 0, false
        for _ = 1, 60 * 15 do
            s:update(1 / 60)
            local now = s.view.hand ~= nil and s.view.hand.lifted == true
            if now and not was then times = times + 1 end
            was = now
        end
        assert.equal(3, times)
    end)

    it("with reduced motion it rests where it belongs", function()
        local s = open("ember", ALL:gsub("flip,", ""), true)
        s:_place(3, 4, "BOOSTER", { passFace = "W", feedFace = "N", exitFace = "E" }); s:_select(3, 4)
        frames(s, 10.5)
        for _ = 1, 200 do s:update(1 / 60); assert.equal("bolt", s.view.hand and s.view.hand.control) end
    end)
end)

describe("A hand that shows how, and never what", function()
    it("presses nothing that would lead to an answer, as long as there is something else to press", function()
        for _, calm in ipairs({ false, true }) do
            for _, try in ipairs({
                { "share", "ORB", 4, 5, { outputs = { "N", "E" } }, "arrow_on", "arrow_off", { out_W = true } },
                { "share", "ORB", 4, 5, { outputs = { "N", "E" } }, "arrow_off", nil, { out_N = true } },
                { "heartbeat", "SOURCE", 7, 6, { color = "R", dir = "W" }, "color", nil, { color_G = true } },
            }) do
                local id, kind, x, y, config, lesson, also, allowed = unpack(try)
                local known = ("," .. ALL .. ","):gsub("," .. lesson .. ",", ","):gsub("arrow_on,", (lesson == "arrow_on" or also) and "" or "%0")
                if also then known = known:gsub(also .. ",", "%0") end
                local s, n = open(id, known, calm), 0
                s:_place(x, y, kind, config); s:_select(x, y)
                for _ = 1, 60 * 30 do
                    s:update(1 / 60)
                    local c = s.view.hand and s.view.hand.control
                    if c then n = n + 1; assert(allowed[c], id .. ": presses " .. c) end
                end
                assert(n > 0, id .. " " .. lesson .. " is never shown")
            end
        end
    end)
end)

describe("Words", function()
    it("there are none left on the board side", function()
        for _, file in ipairs({ "ui", "coach", "scene", "snippets", "renderer", "grip", "layout" }) do
            local f = assert(io.open("game/" .. file .. ".lua")); local code = f:read("*a"); f:close()
            for line in code:gmatch("[^\n]+") do
                line = line:gsub("%-%-.*", "")
                for s in line:gmatch('"([^"]*)"') do
                    assert(not s:match("^%u%l+ .*[%.%?!]$"), file .. ".lua says: " .. s)
                end
            end
        end
    end)
end)

Save.get, Save.set, Save.flush, Sounds.play = real.get, real.set, real.flush, real.play
package.loaded["game.renderer"], package.loaded["game.scene"] = saved.renderer, saved.scene

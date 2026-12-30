-- What happens when a level is solved: the score the board plays, see finale.lua, the way on, and that nobody has to
-- wait for any of it.

local saved = { renderer = package.loaded["game.renderer"], scene = package.loaded["game.scene"] }
local opened = {}
package.loaded["game.renderer"] = { update = function() end, draw = function() end, open = function(view) opened[#opened + 1] = view end }
package.loaded["game.scene"] = nil

local CF      = require "game.scene"
local Answers = require "game.answers"
local Finale  = require "game.finale"
local Goals   = require "game.goals"
local Grid    = require "game.grid"
local Haptics = require "game.haptics"
local Layout  = require "game.layout"
local Levels  = require "game.level_book"
local Save    = require "game.save"
local Screen  = require "game.screen"
local Solver  = require "game.solver"
local Sounds  = require "game.sounds"

local HOME = { x = 187, y = 593 }
local KINDS = { light = true, mirror = true, orb = true, mix = true, prism = true, boost = true, block = true, cross = true, ring = true, home = true }

-- A level with an answer on it: ours, or one of the stored ones. Those that remember have only the pieces that stay
local function board(level, answer)
    local g = Grid.new(); Levels.lay(level, g)
    for _, p in ipairs(answer and Answers.pieces(level, answer) or Levels.read(level).solution) do
        g:place(p.x, p.y, { type = p.type, config = p.config })
    end
    return g
end
-- Where a Block has to be put there and taken off again, or the order counts: the machine as it is after that. The game has it by then, and without it no light gets through
local function after(level, g)
    local p = Levels.read(level).lift
    local function run(seconds) local m = Solver.compile(g:toLayout()); for _ = 1, seconds * 60 do m:step(1 / 60) end return m end
    if level.steps then
        local fixed, mine = Levels.read(level).fixed, {}
        for key, cell in pairs(g.cells) do if not fixed[key] then mine[key] = cell end end
        for key in pairs(mine) do g.cells[key] = nil end
        for _, step in ipairs(level.steps) do local q = Levels.pieces(step[1])[1]; g:place(q.x, q.y, { type = q.type, config = q.config }); run(1.5); g:remove(q.x, q.y); run(1) end
        for key, cell in pairs(mine) do g.cells[key] = cell end
        return run(2)
    end
    if not p then return nil end
    run(2); g:place(p.x, p.y, { type = p.type, config = {} }); run(1.2); g:remove(p.x, p.y)
    return run(2)
end
local function text(score)
    local out = {}
    for i, e in ipairs(score.events) do
        out[i] = ("%.3f %s %d,%d %.2f %.2f %.2f %.2f %d %d/%d"):format(e.t, e.kind, e.x, e.y, e.color[1], e.color[2], e.color[3], e.strength, e.ways, e.index, e.count)
    end
    return table.concat(out, "\n")
end
local function of(score, kind) local out = {} for _, e in ipairs(score.events) do if e.kind == kind then out[#out + 1] = e end end return out end

local function check(score, g, id)
    local last, count = 0, {}
    assert(#score.events <= Finale.MOST, id .. ": " .. #score.events .. " events"); assert(score.length >= 1.2 and score.length <= 2.4, id .. ": " .. score.length .. " s")
    for i, e in ipairs(score.events) do
        assert(KINDS[e.kind], id); assert(e.t >= last - 1e-9, id .. ": not in order"); last = e.t
        for k = 1, 3 do assert(e.color[k] >= 0 and e.color[k] <= 1, id) end; assert(math.max(unpack(e.color)) == 1, id)
        assert(e.strength > 0 and e.strength <= 1 and e.ways >= 1 and e.ways <= 3, id)
        count[e.kind] = (count[e.kind] or 0) + 1; assert.equal(count[e.kind], e.index); assert(e.index <= e.count)
        assert((e.kind == "home") == (i == #score.events), id .. ": home is the end")
        if e.kind ~= "home" then assert(g:isInBounds(e.x, e.y), id); assert(e.t < score.length - Finale.FALL, id) end
    end
    for _, e in ipairs(score.events) do assert.equal(count[e.kind], e.count) end
    local home = score.events[#score.events]
    assert.equal(score.length, home.t); assert.equal(HOME.x, home.x); assert.equal(HOME.y, home.y)
    -- Every ring has its light, once
    assert.equal(#g:getHoles(), count.ring); assert.equal(#g:getHoles(), #score.rings)
    for _, h in ipairs(g:getHoles()) do
        local n = 0; for _, e in ipairs(of(score, "ring")) do if e.x == h.x and e.y == h.y then n = n + 1 end end; assert.equal(1, n)
    end
end

describe("Finale: the score", function()

    it("the way on has every color of a ring that takes several, not only the one it has right now", function()
        for id, want in pairs({ blink = { "001", "100" }, first = { "100" } }) do
            local level = Levels.get(id); local g, seen, list = board(level), {}, {}
            for _, c in ipairs(Finale.compose(g, nil, HOME).colors) do seen[("%d%d%d"):format(c[1] + 0.5, c[2] + 0.5, c[3] + 0.5)] = true end
            for k in pairs(seen) do list[#list + 1] = k end; table.sort(list)
            assert.equal(table.concat(want, " "), table.concat(list, " "))
        end
    end)

    it("every level, with every answer we know: in order, within its limits, a ring for each ring, and home at the end", function()
        for _, level in ipairs(Levels.LIST) do
            local list = Answers.of(level)
            for i = 1, #list, math.max(1, math.floor(#list / 12)) do
                local g = board(level, list[i]); check(Finale.compose(g, nil, HOME, after(level, g)), g, level.id .. " " .. i)
            end
        end
    end)

    it("the same board is always the same score, whatever is in its glass and in whatever order it was built", function()
        for _, level in ipairs(Levels.LIST) do
            local g = board(level); if level.steps then after(level, g) end
            local was, full = text(Finale.compose(g, nil, HOME)), {}
            if level.steps then for key, cell in pairs(g.cells) do local c = cell.glass; full[key] = c and { r = c.r, g = c.g, b = c.b } end end          -- there it is what the board remembers
            local machine = Solver.compile(g:toLayout()); for _ = 1, 250 do machine:step(1 / 30) end
            local other, keys = Grid.new(), {}
            for key in pairs(g.cells) do keys[#keys + 1] = key end
            table.sort(keys, function(a, b) return a > b end)
            other.gridW, other.gridH, other.holes = g.gridW, g.gridH, g.holes
            for _, key in ipairs(keys) do local x, y = key:match("(%d+),(%d+)"); other:place(tonumber(x), tonumber(y), { type = g.cells[key].type, config = g.cells[key].config, glass = full[key] }) end
            local again = Solver.compile(other:toLayout()); for _ = 1, 400 do again:step(1 / 30) end
            local a, b = text(Finale.compose(g, nil, HOME, machine)), text(Finale.compose(other, nil, HOME, again))
            assert.equal(a, b, level.id); if Levels.flashes(level) then assert.equal(was, a) end
        end
    end)

    -- The light runs another way every time. It can still meet the same things in the same moments, where only light that
    -- nobody uses leaves the board on another side: then it sounds the same, but doesn't look it
    it("another answer is another piece of music", function()
        local compared, twins = 0, 0
        for _, level in ipairs(Levels.LIST) do
            local list, seen, heard = Answers.of(level), {}, {}
            for i = 1, math.min(#list, 40) do
                local g = board(level, list[i]); local s = Finale.compose(g, nil, HOME, after(level, g)); local tune, ways = text(s), {}
                for k, r in ipairs(s.rays) do ways[k] = ("%d,%d%s %.2f"):format(r.x, r.y, r.d, r.start) end
                local all = tune .. table.concat(ways, " ")
                assert(not seen[all], level.id .. ": answers " .. i .. " and " .. tostring(seen[all]) .. " are the same"); seen[all] = i
                compared, twins, heard[tune] = compared + 1, twins + (heard[tune] and 1 or 0), true
            end
        end
        assert(compared > 500 and twins < compared * 0.05, twins .. " of " .. compared)
    end)

    it("the way is the rhythm: whole squares, all lights at once, and a mix when the last of its beams is there", function()
        local s = Finale.compose(board(Levels.get("first")), nil, HOME)
        local mirror, ring = of(s, "mirror")[1], of(s, "ring")[1]
        assert(math.abs(ring.t / mirror.t - 7 / 3) < 1e-6); assert.equal(0, s.events[1].t); assert.equal("light", s.events[1].kind)
        s = Finale.compose(board(Levels.get("mix")), nil, HOME)          -- red is there after 3 squares, and so is green
        local mix = of(s, "mix")[1]; assert(math.abs(mix.t / s.square - 3) < 1e-6); assert.equal(1, mix.color[1]); assert(mix.color[2] > 0.9); assert.equal(0, mix.color[3])
        s = Finale.compose(board(Levels.get("g_orange")), nil, HOME); mix = of(s, "mix")[1]
        local far = 0; for _, r in ipairs(s.rays) do if r.target == s.answers[1].node or r.target and r.target.type == "ORB" then far = math.max(far, r.start + r.length * s.square) end end
        assert(math.abs(mix.t - far) < 1e-6, "it waits for the last one")
    end)

    it("says what happens: shared or mixed, taken apart, crossed, stopped", function()
        local function kinds(id)
            local g, out = board(Levels.get(id)), {}; local m = Solver.compile(g:toLayout()); for _ = 1, 180 do m:step(1 / 60) end          -- once its glass is as it stays
            for _, e in ipairs(Finale.compose(g, nil, HOME, m).events) do out[e.kind] = e end return out
        end
        local k = kinds("share"); assert.equal(2, k.orb.ways); assert.is_nil(k.mix)
        k = kinds("rainbow"); assert.equal(3, k.prism.ways); assert(kinds("apart").mix); assert.is_nil(k.orb); assert.same({ 1, 1, 1 }, k.home.color)
        assert(kinds("behind").cross); assert(kinds("wash").block); assert(kinds("brighter").boost)
    end)

    it("a machine goes round once, though most of its beams are dark when it is solved", function()
        local level = Levels.get("round"); local s = Finale.compose(board(level), nil, HOME)
        assert.equal(4, #of(s, "boost"))
        local boosts = of(s, "boost"); for i = 2, 4 do assert(boosts[i].t > boosts[i - 1].t, "one after the other") end
        for _, r in ipairs(s.rings) do assert(r.t > 0 and r.t <= s.leave) end
    end)

    it("squares can lie outside of where a level is", function()
        local function row(from) local g = Grid.new(); g.gridW, g.gridH, g.room = 9, 9, 3
            g.holes = { { x = from + 5, y = from, entryDir = "E", target = { r = 1, g = 0, b = 0 } } }
            assert(g:place(from, from, { type = "SOURCE", config = { color = "R", dir = "E" } })); return Finale.compose(g, nil, HOME) end
        local a, b = row(1), row(-2); assert.equal(#a.events, #b.events); assert.equal(a.length, b.length); assert.equal(-2, b.events[1].x)
    end)

    it("an Orb without points keeps its light, and answers with what is in it; one with four takes none", function()
        local function orb(outputs)
            local g = Grid.new(); g.holes = { { x = 9, y = 1, entryDir = "E", target = { r = 1, g = 0, b = 0 } } }
            g:place(1, 1, { type = "SOURCE", config = { color = "R", dir = "E" } }); g:place(5, 5, { type = "ORB", config = { outputs = outputs } })
            g:place(3, 5, { type = "SOURCE", config = { color = "R", dir = "E" } }); g:place(5, 8, { type = "SOURCE", config = { color = "B", dir = "N" } })
            local s = Finale.compose(g, nil, HOME); check(s, g, "orb"); return s
        end
        local s = orb({}); local mix = of(s, "mix")[1]
        assert.equal(5, mix.x); assert.equal(1, mix.ways); assert(mix.color[1] == 1 and mix.color[2] == 0 and mix.color[3] > 0.8 and mix.color[3] < 0.95, "blue has come further")
        s = orb({ "N", "E", "S", "W" }); assert.equal(0, #of(s, "mix")); assert.equal(0, #of(s, "orb"))
    end)

    it("the streams reach the lens in 0.54 s, right on the home event", function()
        for _, level in ipairs(Levels.LIST) do
            local s = Finale.compose(board(level), nil, HOME)
            assert.equal(s.leave + 0.54, s.arrive); assert.equal(s.events[#s.events].t, s.arrive)
            for _, e in ipairs(s.events) do assert(e.kind == "home" or e.t <= s.length - 0.5, level.id) end
        end
    end)

    it("a board nobody could solve breaks nothing", function()
        local g = Grid.new(); local s = Finale.compose(g, nil, HOME); assert.equal("home", s.events[#s.events].kind)
        g.holes = { { x = 3, y = 3, entryDir = "E", target = { r = 0, g = 1, b = 0 } } }; s = Finale.compose(g, nil, HOME); assert.equal(1, #s.rings)
        for x = 1, 9 do for y = 5, 9 do g:place(x, y, x % 3 == 0 and { type = "ORB", config = { outputs = { "N", "E" } } } or { type = "SOURCE", config = { color = "B", dir = x % 2 == 0 and "E" or "W" } }) end end
        s = Finale.compose(g, nil, HOME); assert(#s.events <= Finale.MOST); assert.equal("home", s.events[#s.events].kind); assert.equal(1, #of(s, "ring"))
    end)
end)

-- Draw just the rings of a real score. Record what reaches the card without allocating for each frame.
local function arrival(level, check)          -- level: its id, or one that is made up
    local Shaders, Style, Particles = require "game.shaders", require "game.style", require "game.particles"
    local graphics, get, glow, ring = love.graphics, Shaders.get, Style.glowDot, Particles.ring
    local old, ready = package.loaded["game.finale_view"], package.loaded["game.ready"]
    package.loaded["game.finale_view"], package.loaded["game.ready"] = nil, nil
    local g = board(type(level) == "table" and level or Levels.get(level))
    local score = Finale.compose(g, nil, HOME)
    local answers = {}
    for _, a in ipairs(score.answers) do if a.kind == "ring" then answers[#answers + 1] = a end end
    score.answers = answers
    local view = { grid = g, won = { t = 0, score = score }, cam = { x = 0, y = 0, cs = 48 }, layout = {}, prefs = {} }
    local seen, shader = { sparks = 0 }, {}
    function shader:send(name, v)
        if name == "glint" and seen.draws == 0 then seen.round, seen.strength, seen.pull, seen.tail = unpack(v) end
    end
    local function skip() end
    local mesh = { setVertexMap = skip }
    love.graphics = {
        newMesh = function() return mesh end, setBlendMode = skip, setShader = skip,
        setColor = function(r, g, b) seen.r, seen.g, seen.b = r, g, b end,
        draw = function(_, x, y, angle) seen.draws, seen.angle = seen.draws + 1, angle end,
    }
    Shaders.get = function(name) assert.equal("gather", name); return shader end
    Style.glowDot = function(_, _, radius) seen.radius = radius end
    Particles.ring = function() seen.sparks = seen.sparks + 1 end
    local ok, problem = pcall(function()
        local View = require "game.finale_view"
        local function frame(age)
            seen.draws, view.time = 0, answers[1].t + age
            View.update(view, 1 / 60)
            View.drawAnswers(view)
            return seen
        end
        check(frame, view, answers[1], View)
    end)
    love.graphics, Shaders.get, Style.glowDot, Particles.ring = graphics, get, glow, ring
    package.loaded["game.finale_view"], package.loaded["game.ready"] = old, ready
    if not ok then error(problem, 0) end
end

describe("Finale: the light on the rim", function()
    it("comes from the beam's side, in its color, with a longer reflection in stronger light", function()
        arrival("first", function(frame, view, a)
            local s = frame(0.08)
            assert(s.r > s.b)
            local angle, tail, power = s.angle, s.tail, s.strength
            a.from, a.color, a.strength = "E", { 0, 0, 1 }, a.strength / 2
            frame(0.08)
            assert(s.b > s.r); assert.not_equal(angle, s.angle); assert(s.tail < tail and s.strength < power)
        end)
    end)

    it("runs for a quarter second even on the last ring, once in each picture, then goes in and ends", function()
        arrival("first", function(frame, view, a, View)
            assert.equal("new", View.arrival); assert.equal(0, frame(-0.01).draws)
            local previous = 0
            for i = 0, 15 do
                local s = frame(i / 60)
                assert.equal(1, s.draws); assert(s.round > previous); previous = s.round
            end
            assert(frame(0.28).pull > 0); assert.equal(0, frame(0.35).draws); assert.equal(0, frame(0.4).sparks)
            View.arrival = "none"; assert.equal(0, frame(0.08).draws)
            View.arrival = "sparks"; assert.equal(0, frame(0.08).draws)
        end)
    end)

    it("the first waits with its light together, and all are gone when the light is home", function()
        arrival("stairs", function(frame, view, a)
            local s = frame(0.27)
            local there = s.round
            frame(0.33); assert.equal(there, s.round); assert.equal(0, s.pull)
            assert.equal(0, frame(view.won.score.length - a.t).draws)
        end)
    end)

    it("with reduced motion only brightness changes", function()
        arrival("first", function(frame, view)
            view.prefs.calm = true
            local s = frame(0.01)
            local function shape() return { s.angle, s.radius, s.round, s.pull, s.tail } end
            local first = shape()
            assert.equal(1, s.draws); assert.equal(1, frame(0.17).draws); assert.same(first, shape())
            assert.equal(0, frame(0.4).draws); assert.equal(0, s.sparks)
        end)
    end)

    it("draws four rings without making garbage", function()
        arrival({ id = "four_rings", map = [[
            R>   .    .    *R>
            G>   .    .    *G>
            B>   .    .    *B>
            Y>   .    .    *Y>
        ]] }, function(frame)
            assert.equal(4, frame(0.14).draws)
            collectgarbage(); collectgarbage("stop")
            local before = collectgarbage("count")
            for i = 1, 200 do frame(0.14 + i % 6 / 60) end
            local made = collectgarbage("count") - before
            collectgarbage("restart")
            assert(made < 1, made .. " KB")
        end)
    end)
end)

local real = { get = Save.get, set = Save.set, flush = Save.flush, play = Sounds.play, perform = Sounds.perform, feel = Haptics.perform }
local settings, sounds, heard, felt

local function start(id, solved)
    settings, sounds, heard, felt, opened = { open = "level:" .. id, solved = solved or "" }, {}, {}, {}, {}
    Screen.w, Screen.h = 375, 667
    Save.get, Save.set, Save.flush = function(k) return settings[k] end, function(k, v) settings[k] = v end, function() end
    Sounds.play = function(n) sounds[#sounds + 1] = n end
    Sounds.perform = function(e) heard[#heard + 1] = e end
    Haptics.perform = function(e) felt[#felt + 1] = e end
    local s = setmetatable({}, { __index = CF }); s:load()
    return s
end
local function names(from, to) local ids = {} for i = from, to do ids[#ids + 1] = Levels.LIST[i].id end return table.concat(ids, ",") end
local function frames(s, n) for _ = 1, n or 1 do s:update(1 / 60) end end
local function win(s)
    Levels.solve(s.level, s.grid); s:_edited()
    local p = Levels.read(s.level).lift
    if p then for _ = 1, 60 do s:update(1 / 60) end; s:_place(p.x, p.y, p.type, {}); for _ = 1, 72 do s:update(1 / 60) end; s:_delete(p.x, p.y) end
    for _ = 1, 60 * 40 do if s.view.won then return s.view.won end s:update(1 / 60) end
    error(s.level.id .. " isn't solved")
end
local function middle(r) return r.x + r.w / 2, r.y + r.h / 2 end
local function tap(s, x, y) s:touchpressed(1, x, y); s:touchreleased(1, x, y) end
local function playOn(s) frames(s, 60 * 3) end

describe("Finale: playing it", function()

    it("where colors take turns, the beam into the ring is the one it was solved with, never their mix", function()
        local s = start("blink", ""); win(s); local score, ring = s.view.won.score, s.grid:getHoles()[1]
        local to = 0
        for _, r in ipairs(score.rays) do if r.hole == ring then to = to + 1; assert.equal("0 0 1", table.concat(r.color, " ")) end end
        assert.equal(1, to); assert.equal("0 0 1", table.concat(score.rings[1].color, " "))
    end)

    it("every event is heard and felt once, in the frame its time comes", function()
        for _, id in ipairs({ "first", "rainbow", "round" }) do
            local s = start(id); local won = win(s); local n = #won.score.events
            local from = #heard; assert(from <= 3, "only the lights are there at once")
            for _ = 1, 180 do
                local before = #heard; frames(s)
                for i = before + 1, #heard do local late = s.view.time - won.t - heard[i].t; assert(late >= -1e-9 and late < 1 / 59, late) end
            end
            assert.equal(n, #heard); assert.equal(n, #felt); for i = 1, n do assert.equal(won.score.events[i], heard[i]); assert.equal(heard[i], felt[i]) end
        end
    end)

    it("home is where the way on is, and says when a chapter is finished with it", function()
        local s = start("first", ""); win(s); local e = s.view.won.score.events[#s.view.won.score.events]
        local x, y = middle(s.view.layout.next); assert.equal(x, e.x); assert.equal(y, e.y); assert.is_nil(e.chapter)
        s = start("friend", names(1, 9)); win(s); e = s.view.won.score.events[#s.view.won.score.events]; assert.is_true(e.chapter); assert(not s.view.won.last)
        -- The end of the game comes with whichever level is the last one that was missing, and only then
        for _, n in ipairs({ 50, 48, 13, 1 }) do
            local before = {}
            for i, level in ipairs(Levels.LIST) do if i ~= n then before[#before + 1] = level.id end end
            s = start(Levels.LIST[n].id, table.concat(before, ",")); win(s); assert.is_true(s.view.won.last); assert.equal(Levels.chapterOf(n), s.view.won.chapter)
        end
        local before = {}
        for i = 1, 49 do if i ~= 13 then before[#before + 1] = Levels.LIST[i].id end end
        s = start("stairs", table.concat(before, ",")); win(s); assert.is_nil(s.view.won.last); assert.equal(5, s.view.won.chapter)
    end)

    it("one that was solved before only shows the way on; solved again after a change it plays, another answer another tune", function()
        local s = start("enough"); win(s); playOn(s); local first = text(s.view.won.score); assert(#heard > 3)
        s:_open("level:enough"); heard = {}; frames(s, 180); assert.is_true(s.view.won.quiet); assert.is_nil(s.view.won.score); assert.equal(0, #heard); assert.equal(1, s.view.layout.aside)
        local list = Answers.of(s.level); s.grid.cells = {}; Levels.lay(s.level, s.grid)
        for _, p in ipairs(Answers.pieces(s.level, list[2])) do s.grid:place(p.x, p.y, { type = p.type, config = p.config }) end
        s:_edited(); for _ = 1, 200 do if s.view.won then break end frames(s) end
        assert(not s.view.won.quiet); assert.not_equal(first, text(s.view.won.score)); playOn(s); assert.equal(#s.view.won.score.events, #heard)
    end)

    it("nobody waits: the next level in the first frame, and nothing more is heard of this one", function()
        local s = start("first"); win(s); local n = #heard
        tap(s, middle(s.view.layout.next)); assert.equal("mix", s.level.id); assert.is_nil(s.view.won); assert.equal(1, #opened)
        assert.equal("next_down", sounds[#sounds - 1]); assert.equal("next", sounds[#sounds])
        local r = s.view.layout.tray[1]; tap(s, middle(r)); assert.equal("ORB", s.view.armed)                  -- before a single frame has passed
        frames(s, 200); assert.equal(n, #heard)
    end)

    it("sliding off the way on calls it off, and back on it counts", function()
        local s = start("first"); win(s); local x, y = middle(s.view.layout.next)
        s:touchpressed(1, x, y); assert.equal("next", s.view.pressed); s:touchmoved(1, x, y - 120); assert.is_nil(s.view.pressed)
        s:touchreleased(1, x, y - 120); assert.equal("first", s.level.id); assert.equal(0, #opened); assert.is_not_nil(s.view.won)
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 120); s:touchmoved(1, x, y + 3); assert.equal("next", s.view.pressed); s:touchreleased(1, x, y + 3)
        assert.equal("mix", s.level.id)
    end)

    it("going on building in the middle of it: a piece can be taken and called off, and a change ends it at once", function()
        local s = start("first"); local won = win(s); frames(s, 20); local n = #heard
        local x, y = s.cam:cellCentre(4, 6)
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 20); assert.is_not_nil(s.view.drag); assert.is_nil(Layout.nextOf(s.view))
        frames(s, 10); assert.equal(won, s.view.won); s:back(); assert.is_not_nil(Layout.nextOf(s.view))          -- it was solved all along
        frames(s, 60); assert(#heard > n); n = #heard
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 20); frames(s, 10); local x2, y2 = s.cam:cellCentre(5, 3); s:touchmoved(1, x2, y2 + 44); frames(s, 10); s:touchreleased(1, x2, y2 + 44)
        assert.is_nil(s.view.won); assert.is_not_nil(s.grid:get(5, 3)); n = #heard; frames(s, 120); assert.equal(n, #heard); assert.equal(0, s.view.layout.aside)
    end)

    it("on the board a tap still selects while it plays, and the board can be moved", function()
        local s = start("crossroads"); win(s); frames(s, 15)
        tap(s, s.cam:cellCentre(3, 7)); assert.equal(3, s.view.selected.x); assert.is_not_nil(s.view.won)
    end)

    it("leaving the board ends it: nothing goes on in a menu, or when coming back", function()
        local s = start("round"); win(s); frames(s, 10); local n = #heard
        s:_goto("levels"); frames(s, 200); s:_goto(nil); frames(s, 200); assert.equal(n, #heard); assert.is_true(s.view.won.quiet); assert.is_not_nil(Layout.nextOf(s.view))
    end)

    it("after a phone call nothing is made up for", function()
        local s = start("round"); win(s); frames(s, 6); local n = #heard
        s:update(30); assert.equal(n, #heard); frames(s, 200); assert.equal(n, #heard)
    end)

    it("the way on opens over the dark of the chapter that is left, whatever comes next", function()
        local graphics, Style, old = love.graphics, require "game.style", package.loaded["game.finale_view"]
        package.loaded["game.finale_view"] = nil
        local drawn, color
        love.graphics = setmetatable({ setColor = function(r, g, b) color = { r, g, b } end, circle = function() drawn = color end, rectangle = function() drawn = color end },
            { __index = function() return function() end end })
        local ok, problem = pcall(function()
            local View = require "game.finale_view"
            for _, n in ipairs({ 1, 12, 32, 45 }) do
                for _, calm in ipairs({ false, true }) do
                    local view = { level = { number = n }, layout = { next = { x = 100, y = 600, w = 96, h = 96 }, sw = 390, sh = 844 }, prefs = { calm = calm } }
                    View.open(view)
                    view.level = { number = 50 }                                   -- what comes is there already
                    View.drawOpening(view)
                    Style.setChapter(math.ceil(n / 10)); assert.same({ unpack(Style.bg) }, drawn); Style.setChapter(nil)
                end
            end
        end)
        love.graphics, package.loaded["game.finale_view"] = graphics, old
        Style.setChapter(nil)
        if not ok then error(problem, 0) end
    end)

    it("with nothing next it leads to the levels", function()
        local s = start("stairs", names(1, 49)); win(s); frames(s, 12); tap(s, middle(s.view.layout.next)); assert.equal("levels", s.view.screen); assert.equal(1, #opened)
    end)

    it("while the tray makes room, a finger that reaches for a piece gets the piece, and one beside it the way on", function()
        local s = start("faster", names(1, 41)); win(s); local r, on = s.view.layout.tray[1], s.view.layout.next
        assert(s:_left(r.type) > 0); tap(s, middle(on)); assert.equal("faster", s.level.id); assert.equal(r.type, s.view.armed); tap(s, middle(r))
        s:touchpressed(1, on.x + on.w - 3, on.y + 48); assert.equal("next", s.view.pressed); s:touchreleased(1, on.x + on.w - 3, on.y + 48); assert.equal("toomany", s.level.id)
        -- And it doesn't slip away under a finger that is on it already
        s = start("faster"); win(s); r = s.view.layout.tray[1]; local x, y, was = r.x + r.w / 2, r.y + r.h / 2, r.x; s:touchpressed(1, x, y); frames(s, 20); assert.equal(was, r.x)
        s:touchreleased(1, x, y); assert.equal(r.type, s.view.armed); frames(s, 12); assert.equal(1, s.view.layout.aside)
    end)

    it("with the sound off it is still felt", function()
        local s = start("first"); s:_togglePref("sound"); win(s); playOn(s); assert.equal(0, #heard); assert(#felt > 3); s:_togglePref("sound")
    end)
end)

Save.get, Save.set, Save.flush, Sounds.play, Sounds.perform, Haptics.perform = real.get, real.set, real.flush, real.play, real.perform, real.feel
package.loaded["game.renderer"], package.loaded["game.scene"] = saved.renderer, saved.scene

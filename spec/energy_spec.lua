-- The motes in the light: what can be tried without a graphics card. That is the table of the ways, and which motes belong
-- to which; how they move and look is up to the shaders.

local Energy = require "game.energy"
local Goals  = require "game.goals"
local Grid   = require "game.grid"
local Levels = require "game.level_book"
local Solver = require "game.solver"

local K, DT = Energy.KINDS, 1 / 60
local STEP = { N = { 0, -1 }, E = { 1, 0 }, S = { 0, 1 }, W = { -1, 0 } }

local function viewOf(grid)
    local machine = Solver.compile(grid:toLayout())
    return { grid = grid, machine = machine, beams = machine.beams, cam = { cs = 54 } }
end
local function board(pieces, rings)
    local grid = Grid.new()
    grid.gridW, grid.gridH, grid.holes = 8, 8, rings or {}
    for _, p in ipairs(pieces) do grid:place(p[1], p[2], { type = p[3], config = p[4] }) end
    return viewOf(grid)
end
local function solved(id)
    local grid = Grid.new()
    Levels.lay(Levels.get(id), grid); Levels.solve(Levels.get(id), grid)
    return viewOf(grid)
end
local function run(stage, view, n) for _ = 1, n or 1 do Energy.plan(stage, view, DT) end end
local function find(stage, kind, key)
    for _, w in ipairs(stage.ways) do if w.kind == kind and (not key or w.key == key) then return w end end
end
local function motes(stage)
    local n = 0
    for _, w in ipairs(stage.ways) do n = n + (w.lit and w.lit.count or 0) end
    return n
end
-- A sandbox with n pieces: rows of small machines, the same every time
local function crowd(n)
    local grid, count, seed = Grid.new(), 0, 7
    grid.room = 8
    local function some(k) seed = seed * 16807 % 2147483647; return seed % k + 1 end
    local function put(x, y, kind, config) if count < n and grid:place(x, y, { type = kind, config = config }) then count = count + 1 end end
    local OTHERS = { { "MIRROR", { orient = "NW" } }, { "ORB", { outputs = { "E", "S" } } }, { "WALL", {} }, { "PRISM", { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" } } }
    for from = 0, 1 do
        for y = from - 6, 27, 2 do
            for x = -6, 21, 4 do
                local other = OTHERS[some(#OTHERS)]
                put(x, y, "SOURCE", { color = ("RGB"):sub(some(3)):sub(1, 1), dir = "E" }); put(x + 2, y, other[1], other[2])
            end
        end
    end
    assert.equal(n, count)
    return viewOf(grid)
end
-- How many ways are lit, and how many of those have no motes, or too few
local function lacking(stage)
    local lit, none, few = 0, 0, 0
    for _, w in ipairs(stage.ways) do
        if w.lit then
            lit = lit + 1
            if w.lit.count < 1 or #w.lit.groups == 0 then none = none + 1 end
            if #w.lit.groups * 32 < w.lit.count then few = few + 1 end
        end
    end
    return lit, none, few
end

-- Every group is given to one way, or to one that is going, or to nobody
local function accounted(stage)
    local seen, n = {}, #stage.freeGroups
    for _, g in ipairs(stage.freeGroups) do assert.is_nil(seen[g]); seen[g] = true end
    local function take(lit) for _, g in ipairs(lit.groups) do assert.is_nil(seen[g]); seen[g] = true; n = n + 1 end end
    for _, w in ipairs(stage.ways) do if w.lit then take(w.lit) end end
    for _, lit in ipairs(stage.going) do take(lit) end
    return n
end

describe("Energy", function()
    it("follows the solver on every level: whatever is lit has motes, and nothing else does", function()
        for n, level in ipairs(Levels.LIST) do
            local view = solved(level.id)
            for _ = 1, 30 do view.machine:step(DT) end
            local stage = Energy.newStage(view.grid)
            run(stage, view)
            local bright = {}
            for _, w in ipairs(stage.ways) do
                if w.kind == K.BEAM then
                    local b = w.ray.beams[1]
                    local last = w.ray.beams[#w.ray.beams]
                    if b.r + b.g + b.b > 0.03 and last.r + last.g + last.b > 0.03 then assert.is_true(w.lit ~= nil, "level " .. n .. " " .. w.key) end
                    if b.r + b.g + b.b <= 0.012 then assert.is_nil(w.lit) end
                end
                if w.lit then bright[w.key] = true; assert.is_true(w.lit.count > 0) end
            end
        end
    end)

    it("goes on where the solver says: each beam ends where the next way begins", function()
        for _, n in ipairs({ "first", "mix", "rainbow", "brighter", "round", "onebeam" }) do
            local view = solved(n)
            for _, w in ipairs(Energy.waysOf(view.machine, view.grid)) do
                if w.kind == K.BEAM and w.ray.target then
                    local d, t = STEP[w.key:match("%u$")], w.ray.target
                    local far = #w.ray.beams
                    assert.equal(t.x, w.x + d[1] * far); assert.equal(t.y, w.y + d[2] * far)
                    assert.equal(t.type == "MIRROR" and far or far - Energy.RIM, w.to)          -- up to the glass, or onto the slash
                elseif w.kind == K.JOIN or w.kind == K.PART or w.kind == K.PASS then
                    assert.equal(w.node, w.ray.target)                                       -- fed by a beam that arrives there
                    local leaves = false
                    for _, ray in ipairs(w.node.rays) do leaves = leaves or ray.at / 3 + 1 == w.out end
                    assert.is_true(leaves)                                                   -- and there is a beam where it comes out
                end
            end
        end
    end)

    it("one color parts to three points side by side; three go to one, each from its own color to the mix, as wide as the beams at both ends", function()
        local Style = require "game.style"
        for _, split in ipairs({ false, true }) do
            local view = board({ { 3, 4, "SOURCE", { color = "R", dir = "E" } },
                { 4, 4, "ORB", { outputs = split and { "N", "E", "S" } or { "E" } } } })
            if not split then
                view.grid:place(4, 3, { type = "SOURCE", config = { color = "G", dir = "S" } })
                view.grid:place(4, 5, { type = "SOURCE", config = { color = "B", dir = "N" } })
                view = viewOf(view.grid)
            end
            local count = 0
            for _, way in ipairs(Energy.waysOf(view.machine, view.grid)) do
                if way.kind == K.JOIN then
                    local l = Energy.look(way)
                    if split then
                        local side = way.out - 2
                        assert.equal(K.JOIN, l.kind); assert.equal(side, l.bend)
                        assert(math.abs(l.start - side * 2 / 3) < 0.001 and math.abs(l.share - 1 / 3) < 0.001)
                    else
                        assert.equal(K.MIX, l.kind); assert.equal(1, l.share)
                        assert.equal(way.into == 4 and Style.light(1, 0, 0) or way.into == 1 and Style.light(0, 1, 0) or Style.light(0, 0, 1), l.c0)
                        assert(l.mid > 1.3 * Style.beamWidth(l.I0) / 2, "it opens"); assert(l.I1 > 2.5 * l.I0, "and all of it leaves")
                        assert(math.abs(l.len - (way.into == 4 and 0.76 or 0.24 + math.pi * 0.13)) < 0.001)
                    end
                    assert.equal(split and Style.light(1, 0, 0) or Style.light(1, 1, 1), l.c1)
                    assert.equal(Style.FLOW, l.speed)
                    count = count + 1
                end
            end
            assert.equal(3, count)
        end
    end)

    it("light that is turned away on the outside of a piece is as wide as its beam, and at the mouth of a Boost as narrow as that", function()
        local Style, Solver_ = require "game.style", Solver.LAMP
        Solver.LAMP = 6
        local ok, err = pcall(function()
            for _, mouth in ipairs({ false, true }) do
                local view = board({ { 2, 4, "SOURCE", { color = "R", dir = "E" } },
                    { 5, 4, "BOOSTER", mouth and { passFace = "W", feedFace = "N", exitFace = "E" } or { passFace = "E", feedFace = "N", exitFace = "W" } } })
                view.grid.cells["5,4"].glass = { r = 0, g = 1, b = 0 }
                view.machine = Solver.compile(view.grid:toLayout()); view.beams = view.machine.beams
                local rows, stage = {}, nil
                stage = Energy.newStage(view.grid, { linkData = { setFloat = function(_, at, ...) if select("#", ...) > 20 then rows[at / 128] = { ... } end end }, groupData = { setFloat = function() end } })
                run(stage, view)
                local way; for _, w in ipairs(stage.ways) do if w.kind == K.HOLD and w.lit then way = w end end
                local row = assert(rows[assert(way, "it is turned away").lit.link])
                assert.equal(K.HOLD, row[6]); assert.equal(mouth, way.out ~= nil)
                local wide = Style.beamWidth(Energy.look(way).I0)
                assert(wide > 0.4 and math.abs(row[7] - (mouth and wide - 2 * Style.throat(wide / 2, 0) or wide)) < 1e-6)
            end
        end)
        Solver.LAMP = Solver_; assert(ok, err)
        local f = assert(io.open("game/energy.lua")); local src = f:read("*a"); f:close()
        assert(src:find("if (kind < 6 || kind > 8) { w0 -=", 1, true), "and the card takes nothing more off")
        -- Tails: only what begins in the glass has none before it
        local cut = assert(src:match("w%.r%[1%]%.y < 0%.5 || (.-) %? max%(tail, 0%.0%)")):gsub("w%.r%[1%]%.y", "kind"):gsub("&&", "and")
        for name, kind in pairs(K) do if name ~= "BEAM" then assert.equal(name == "WELL" or name == "GIVE", loadstring("local kind = ... return " .. cut)(kind)) end end
    end)
    it("two colors both go to each of two points, and gather if nothing can leave", function()
        local view = board({ { 3, 4, "SOURCE", { color = "R", dir = "E" } },
            { 4, 3, "SOURCE", { color = "G", dir = "S" } }, { 4, 4, "ORB", { outputs = { "S", "E" } } } })
        local paths = {}
        for _, w in ipairs(Energy.waysOf(view.machine, view.grid)) do
            if w.kind == K.JOIN then
                local l = Energy.look(w)
                assert.equal(K.MIX, l.kind); assert.equal(0.5, l.share); paths[w.into .. ">" .. w.out] = true
            end
        end
        assert(paths["4>2"] and paths["4>3"] and paths["1>2"] and paths["1>3"])
        -- One faint light is visible on the way in, but not after the split.
        view.grid:remove(4, 3)
        local weak, pools = Solver.compile(view.grid:toLayout(), 0.02), 0
        for _, w in ipairs(Energy.waysOf(weak, view.grid)) do
            if w.kind == K.JOIN then
                local kept = Energy.look(w)
                if kept then assert.equal(K.KEEP, kept.kind); pools = pools + 1 end
            end
        end
        assert.equal(1, pools)
    end)

    it("at a Mirror each mote turns at its own place on the slash", function()
        for _, orient in ipairs({ "NW", "NE" }) do
            local view = board({ { 2, 4, "SOURCE", { color = "R", dir = "E" } }, { 5, 4, "MIRROR", { orient = orient } } })
            local stage = Energy.newStage(view.grid); run(stage, view)
            local comes, goes = find(stage, K.BEAM, "2,4,E"), find(stage, K.BEAM, orient == "NW" and "5,4,N" or "5,4,S")
            assert.equal(orient == "NW" and -1 or 1, comes.k1)
            assert.is_true(goes.lit ~= nil)
            assert.equal(1, math.abs(goes.k0))
        end
    end)

    it("takes a mix apart in a Prism, each color its own way and as much as there is of it", function()
        local view = solved("rainbow")
        local stage = Energy.newStage(view.grid); run(stage, view)
        local n = 0
        for _, w in ipairs(stage.ways) do
            if w.kind == K.PART and w.lit then
                n = n + 1
                local look = Energy.look(w)
                assert.is_true(math.abs(look.share - 1 / 3) < 0.05)
                assert.is_true(look.c1[w.c] == math.max(look.c1[1], look.c1[2], look.c1[3]))
            end
        end
        assert.equal(3, n)
    end)

    it("shows glass giving to a beam of its color, or turning away another one", function()
        local function boost(color)
            local view = board({ { 1, 4, "SOURCE", { color = "R", dir = "E" } }, { 4, 4, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" } }, { 4, 2, "SOURCE", { color = color, dir = "S" } } })
            for _ = 1, 200 do view.machine:step(DT) end
            local stage = Energy.newStage(view.grid); run(stage, view)
            assert.is_true(find(stage, K.FEED).lit ~= nil)                      -- down the neck, whatever the beam does
            return find(stage, K.GIVE).lit ~= nil, find(stage, K.HOLD).lit ~= nil
        end
        local feeds, holds = boost("R")
        assert.is_true(feeds); assert.is_false(holds)
        feeds, holds = boost("B")
        assert.is_false(feeds); assert.is_true(holds)
    end)

    it("parts white at red glass: the red stream makes room for the two thirds held back in cyan", function()
        local light = require("game.style").light
        local view = board({ { 1, 4, "SOURCE", { color = "W", dir = "E" } },
            { 4, 4, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" } },
            { 4, 2, "SOURCE", { color = "R", dir = "S" } } })
        for _ = 1, 200 do view.machine:step(DT) end
        local stage = Energy.newStage(view.grid); run(stage, view)
        local pass = Energy.look(find(stage, K.PASS))
        local held = pass.held
        assert(math.abs(held - 2 / 3) < 0.001)
        assert.equal(light(1, 0, 0), pass.c1)
        assert(math.abs(pass.len - 0.74) < 0.001)
        local rest = Energy.look(find(stage, K.HOLD))
        assert(math.abs(rest.share - held) < 0.001)
        assert.equal(light(0, 1, 1), rest.c1)
    end)

    it("gives only the common color to the beam, even when the pool contains others", function()
        local view = board({ { 1, 4, "SOURCE", { color = "Y", dir = "E" } },
            { 4, 4, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" } },
            { 4, 2, "SOURCE", { color = "C", dir = "S" } } })
        for _ = 1, 200 do view.machine:step(DT) end
        local stage = Energy.newStage(view.grid); run(stage, view)
        local give = Energy.look(find(stage, K.GIVE))
        assert.equal(require("game.style").light(0, 1, 0), give.c0)
        assert.equal(give.c0, give.c1)
    end)

    it("has more motes where there is more light", function()
        local view = solved("brighter")
        for _ = 1, 200 do view.machine:step(DT) end
        local stage = Energy.newStage(view.grid); run(stage, view)
        local before, after = find(stage, K.BEAM, "1,10,E"), find(stage, K.BEAM, "4,10,E")
        assert.is_true(after.lit.count / after.lit.hi > 1.15 * before.lit.count / before.lit.hi)
    end)

    it("fans out in each beam's own color and dissolves in their mix", function()
        local light = require("game.style").light
        for _, kind in ipairs({ "WALL", "ORB" }) do
            local view = board({ { 2, 4, "SOURCE", { color = "R", dir = "E" } },
                { 4, 2, "SOURCE", { color = "B", dir = "S" } },
                { 4, 4, kind, kind == "WALL" and { look = "glass" } or { outputs = {} } } })
            local stage = Energy.newStage(view.grid); run(stage, view)
            local n = 0
            for _, way in ipairs(stage.ways) do
                if way.kind == K.SPREAD or way.kind == K.KEEP then
                    local mote = Energy.look(way)
                    assert.equal(way.into == 4 and light(1, 0, 0) or light(0, 0, 1), mote.c0)
                    assert.equal(light(1, 0, 1), mote.c1)
                    n = n + 1
                end
            end
            assert.equal(2, n)
        end
    end)

    it("only pours into a ring that takes the light in, and only from the open side", function()
        for _, right in ipairs({ true, false }) do
            local ring = { x = 6, y = 4, entryDir = "E", target = right and { r = 1, g = 0, b = 0 } or { r = 0, g = 1, b = 0 } }
            local view = board({ { 2, 4, "SOURCE", { color = "R", dir = "E" } }, { 6, 2, "SOURCE", { color = "B", dir = "S" } } }, { ring })
            local stage = Energy.newStage(view.grid); run(stage, view)
            assert.equal(right, Goals.state(ring, view.beams) == "lit")
            assert.equal(right, find(stage, K.HEART).lit ~= nil)
            for _, w in ipairs(stage.ways) do if w.kind == K.HEART then assert.equal(4, w.into) end end
        end
    end)

    it("keeps what stays, lets go of what the player took away, and gives its motes back", function()
        local grid = solved("first").grid
        local view = viewOf(grid)
        local stage = Energy.newStage(grid)
        run(stage, view, 5)
        local p = Levels.read(Levels.LIST[1]).solution[1]
        local all, source = accounted(stage), nil
        for _, w in ipairs(stage.ways) do if w.kind == K.WELL then source = w.lit end end
        grid:remove(p.x, p.y)
        view.machine = Solver.compile(grid:toLayout()); view.beams = view.machine.beams
        run(stage, view)
        assert.equal(source, find(stage, K.WELL).lit)                      -- the same motes as before
        assert.is_true(#stage.going > 0)
        for _, lit in ipairs(stage.going) do assert.is_true(lit.long >= 0.3 and lit.long <= 0.5) end
        assert.equal(all, accounted(stage))
        run(stage, view, 60)
        assert.equal(0, #stage.going)
        assert.equal(all, accounted(stage))
    end)

    it("is gone at once where a machine goes dark by itself", function()
        local view, stage, quick = solved("round"), nil, false
        stage = Energy.newStage(view.grid)
        for _ = 1, 400 do
            view.machine:step(DT); run(stage, view)
            for _, lit in ipairs(stage.going) do quick = true; assert.is_true(lit.long <= 0.1) end
            accounted(stage)
        end
        assert.is_true(quick)
    end)

    it("never asks for more motes than there are, however full the board is", function()
        local pieces = {}
        for y = 1, 20 do for x = 1, 16, 2 do pieces[#pieces + 1] = { x, y, "SOURCE", { color = "R", dir = x % 4 == 1 and "E" or "W" } } end end
        local grid = Grid.new()
        for _, p in ipairs(pieces) do grid:place(p[1], p[2], { type = p[3], config = p[4] }) end
        for y = 1, 20 do for x = 2, 16, 2 do grid:place(x, y, { type = "ORB", config = { outputs = { "N", "S" } } }) end end
        local view = viewOf(grid)
        view.cam.cs = 80
        local stage = Energy.newStage(grid)
        run(stage, view, 90)
        assert.is_true(motes(stage) > 1000 and motes(stage) <= 2048 * 32)
        assert.equal(2048, accounted(stage))
    end)

    it("on a full sandbox all ways thin out evenly, and none has to do without", function()
        for _, n in ipairs({ 180, 400 }) do
            for _, cs in ipairs({ 24, 54, 80 }) do
                local view = crowd(n); view.cam.cs = cs
                local stage = Energy.newStage(view.grid)
                run(stage, view, 180)
                local lit, none, few = lacking(stage)
                assert.is_true(lit > n); assert.equal(0, none); assert.equal(0, few); assert.equal(2048, accounted(stage))
                for _, w in ipairs(stage.ways) do                          -- the same share for each, but for less than one mote
                    if w.lit then assert(math.abs(w.lit.count - w.lit.asks * stage.share) <= 1, n .. " at " .. cs .. ": " .. w.key) end
                end
            end
        end
    end)

    it("what the player builds on a full board has its motes in the same picture, and a board that gets emptier has more for all", function()
        local view = crowd(400); view.cam.cs = 80
        local stage = Energy.newStage(view.grid); run(stage, view, 60)
        local share = stage.share
        for i = 1, 12 do                                                   -- one change after the other, faster than what goes is gone
            view.grid:place(-7, i * 2 - 7, { type = "SOURCE", config = { color = "G", dir = "N" } })
            view.machine = Solver.compile(view.grid:toLayout()); view.beams = view.machine.beams
            run(stage, view)
            local _, none, few = lacking(stage)
            assert.equal(0, none); assert.equal(0, few); assert.equal(2048, accounted(stage))
        end
        local n = 0
        for key in pairs(view.grid.cells) do n = n + 1; if n % 3 > 0 then view.grid.cells[key] = nil end end
        view.machine = Solver.compile(view.grid:toLayout()); view.beams = view.machine.beams
        run(stage, view, 60)
        assert.is_true(stage.share > 1.5 * share); assert.equal(0, (select(2, lacking(stage))))
    end)

    -- A camera of a phone, looking at a square; and which stretch of a way it sees, nil if none
    local function camera(cs, x, y)
        local play = { x = 0, y = 56, w = 390, h = 692 }
        return { cs = cs, x = 195 - (x - 0.5) * cs, y = 402 - (y - 0.5) * cs, play = play }
    end
    local function onScreen(w, cam)
        local p, cs = cam.play, cam.cs
        local l, t = (p.x - cam.x) / cs + 0.5, (p.y - cam.y) / cs + 0.5
        local r, b = l + p.w / cs, t + p.h / cs
        if w.kind ~= K.BEAM then return w.x > l and w.x < r and w.y > t and w.y < b and 0 or nil, 0 end
        local d = STEP[w.key:match("%u$")]
        if d[1] == 0 and (w.x <= l or w.x >= r) or d[2] == 0 and (w.y <= t or w.y >= b) then return nil end
        local from, to = (d[1] ~= 0 and l - w.x or t - w.y) * (d[1] + d[2]), (d[1] ~= 0 and r - w.x or b - w.y) * (d[1] + d[2])
        from, to = math.max(w.from, math.min(from, to)), math.min(w.to, math.max(from, to))
        if to <= from then return nil end
        return from - w.from, to - w.from
    end

    it("on a board with 400 pieces whatever can be seen has as many motes as if it were alone, and nothing else has any", function()
        local view, all = crowd(400), {}
        local whole = Energy.newStage(view.grid); run(whole, view)                     -- without a screen every way asks for all of itself
        for _, w in ipairs(whole.ways) do if w.lit then all[w.key] = w.lit.asks / (w.lit.hi - w.lit.lo) end end
        view.cam = camera(44, 8, 10)
        local stage = Energy.newStage(view.grid); run(stage, view, 60)
        local seen, dark = 0, 0
        for _, w in ipairs(stage.ways) do
            local from, to = onScreen(w, view.cam)
            if from and all[w.key] then
                seen = seen + 1
                assert(w.lit and #w.lit.groups * 32 >= w.lit.count, w.key .. " has too few")
                assert(w.lit.lo <= from + 1e-6 and w.lit.hi >= to - 1e-6, w.key .. " ends on the screen")
                assert(w.lit.count + 1 >= 0.9 * all[w.key] * (w.lit.hi - w.lit.lo) * 44 / 54, w.key .. " is thinner than alone")
            elseif not w.lit and all[w.key] then dark = dark + 1 end
        end
        assert(seen > 100 and dark > 300, seen .. " and " .. dark); assert.equal(2048, accounted(stage))
    end)

    it("pushing the board never shows a way without motes, whatever stays in sight stays as it is, and it isn't work for every picture", function()
        local view = crowd(400); view.cam = camera(44, 2, 0)
        local stage = Energy.newStage(view.grid); run(stage, view, 30)
        local lit, worked = {}, 0
        for _, w in ipairs(stage.ways) do lit[w] = Energy.look(w, nil, view.beams) ~= nil end
        for i = 1, 120 do
            local left, at, before = stage.window.l, stage.window.t, {}
            for _, w in ipairs(stage.near) do if w.lit then before[w] = { w.lit, w.lit.lo, w.lit.hi } end end
            view.cam.x, view.cam.y = view.cam.x - 3, view.cam.y - (i <= 60 and 6 or -5)
            run(stage, view)
            if stage.window.l ~= left or stage.window.t ~= at then worked = worked + 1 end
            for _, w in ipairs(stage.ways) do
                local from, to = onScreen(w, view.cam)
                if from and lit[w] then
                    assert(w.lit and w.lit.count > 0 and #w.lit.groups * 32 >= w.lit.count, "picture " .. i .. ": " .. w.key)
                    assert(w.lit.lo <= from + 1e-6 and w.lit.hi >= to - 1e-6, "picture " .. i .. ": " .. w.key .. " ends on the screen")
                    local was = before[w]
                    if not was then assert.is_true(w.lit.news < 0)                            -- all of it there at once
                    elseif w.lit.moved == stage.now then                                      -- set down only where it has just come into sight
                        assert.equal(was[1], w.lit)
                        local new = (w.lit.hi - w.lit.lo) - math.max(0, math.min(was[3], w.lit.hi) - math.max(was[2], w.lit.lo))
                        assert(new < 1e-6 or math.abs(w.lit.fill1 - w.lit.fill0 - new) < 1e-6, w.key)
                    end
                end
            end
            assert.equal(2048, accounted(stage))
        end
        assert(worked > 5 and worked < 30, "new windows in 120 pictures: " .. worked)
    end)

    it("seen from far away beams swell instead of having motes, softly from one to the other, and a small board on the title keeps them", function()
        local view, shows = crowd(180), Energy.shows
        local stage = Energy.newStage(view.grid)
        local last
        Energy.shows = function() return true end
        for cs = 12, 60 do
            view.cam = camera(cs, 8, 10); run(stage, view, 2)
            local swell = Energy.swells(view)
            assert(cs > 20 or swell == 1 and motes(stage) == 0, cs); assert(cs < 32 or swell == 0 and motes(stage) > 5000, cs)
            assert(not last or swell <= last and last - swell < 0.2, "a jump at " .. cs)
            assert.equal(2048, accounted(stage))
            last = swell
        end
        local small, door = solved("mix"), nil
        small.cam.cs = 24; door = Energy.newStage(small.grid); run(door, small)
        assert.equal(0, Energy.swells(small)); assert.is_true(motes(door) > 500)
        Energy.shows = shows
    end)

    it("begins on a board without light, too", function()
        local grid = Grid.new()
        local view = viewOf(grid)
        local stage = Energy.newStage(grid); run(stage, view, 5)
        grid:place(3, 3, { type = "SOURCE", config = { color = "R", dir = "E" } })
        view.machine = Solver.compile(grid:toLayout()); view.beams = view.machine.beams
        run(stage, view)
        assert.is_true(motes(stage) > 100)
    end)

    it("light of another color is a new beam, and what is left of the old one is gone at once; only what is taken away lingers", function()
        local view = solved("mix")
        local stage = Energy.newStage(view.grid); run(stage, view, 60)
        local lamp
        for key, cell in pairs(view.grid.cells) do if cell.type == "SOURCE" and cell.config.color == "G" then lamp = key end end
        view.grid.cells[lamp] = nil
        view.machine = Solver.compile(view.grid:toLayout()); view.beams = view.machine.beams
        run(stage, view)
        local quick, slow = 0, 0
        for _, lit in ipairs(stage.going) do if lit.long <= 0.1 then quick = quick + 1 else slow = slow + 1 end end
        assert.is_true(quick > 0 and slow > 0)
        for _, w in ipairs(stage.ways) do if w.lit then assert.equal(w.kind == K.WELL and 0 or w.lit.news, math.max(0, w.lit.news)) end end
    end)

    it("only light that the player has brought is lighter as it comes: not a board that opens, nor what a machine does", function()
        local view = solved("round")
        local stage = Energy.newStage(view.grid); run(stage, view)
        for _, w in ipairs(stage.ways) do if w.lit then assert.equal(-1, w.lit.news) end end
        for _ = 1, 300 do
            view.machine:step(DT); run(stage, view)
            for _, w in ipairs(stage.ways) do if w.lit then assert.is_true(w.lit.news <= 0) end end
        end
        view.grid.room = 2
        assert.is_true(view.grid:place(0, view.grid.gridH, { type = "SOURCE", config = { color = "B", dir = "N" } }))
        view.machine = Solver.compile(view.grid:toLayout()); view.beams = view.machine.beams
        run(stage, view)
        assert.equal(1, find(stage, K.BEAM, "0," .. view.grid.gridH .. ",N").lit.news)
    end)

    it("a board that goes keeps its motes until the menu is there, and has them still when the player comes back", function()
        local graphics, data, loaded = love.graphics, love.data, package.loaded["game.energy"]
        local thing, dispatched = nil, 0
        thing = setmetatable({}, { __index = function() return function() return thing end end })
        local function make() return thing end
        love.graphics = setmetatable({ getSupported = function() return { glsl4 = true } end, newComputeShader = make, newShader = make, newBuffer = make, newMesh = make,
            dispatchThreadgroups = function() dispatched = dispatched + 1 end }, { __index = function() return function() end end })
        love.graphics.isActive = function() return true end
        love.data = { newByteData = make }
        package.loaded["game.energy"] = nil
        local ok, problem = pcall(function()
            local Own = require "game.energy"
            local view, door, next_ = solved("rainbow"), solved("rainbow"), solved("first")
            for _ = 1, 5 do Own.update(view, DT) end
            local stage = Own.stage()
            for _ = 1, 5 do Own.update(door, DT) end
            assert.is_true(Own.shows(view)); assert.is_true(Own.shows(door)); assert.is_true(Own.stage() ~= stage)
            Own.update(view, DT)
            assert.equal(stage, Own.stage()); assert.equal(11, dispatched)
            Own.update(next_, DT); assert.is_false(Own.shows(door)); assert.is_true(Own.shows(view))
            view.prefs = { calm = true }; Own.update(view, DT); assert.is_nil(Own.stage()); assert.is_false(Own.shows(next_))
        end)
        love.graphics, love.data, package.loaded["game.energy"] = graphics, data, loaded
        if not ok then error(problem, 0) end
    end)

    it("asks nothing of the graphics card while the app is put away", function()
        local g, asked = love.graphics, 0
        local active, dispatch = g.isActive, g.dispatchThreadgroups
        g.isActive = function() return false end; g.dispatchThreadgroups = function() asked = asked + 1 end
        local view = solved("mix"); for _ = 1, 5 do Energy.update(view, DT) end
        g.isActive, g.dispatchThreadgroups = active, dispatch
        assert.equal(0, asked)
    end)

    it("does nothing with reduced motion, or without a card that can", function()
        local view = solved("first")
        Energy.update(view, DT)
        assert.equal(0, (Energy.count()))
        view.prefs = { calm = true }
        Energy.update(view, DT)
        assert.is_nil(Energy.stage())
        Energy.draw(view, "beams"); Energy.draw(view, "glass")
    end)
end)

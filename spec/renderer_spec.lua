-- Headless tests for Chromatic Flow business logic and the new renderer.
-- Covers: the solver and its machines, boosters, saving, Grid, and
-- Renderer (no-crash + draw-call behavioural assertions via stubs).

-- ── LÖVE stubs ───────────────────────────────────────────────────────────────
_G.love = _G.love or {}
_G.love.graphics = _G.love.graphics or {}
_G.love.timer    = _G.love.timer or {}
_G.love.timer.getTime = function() return 0 end

-- Recording stub: tracks every draw call made during a test so we can assert
-- on behaviour without a GPU.
local _draws = {}
local function resetDraws() _draws = {} end
local function recorded(key) return _draws[key] or 0 end

local function stub()
    local _blendStack = {"alpha"}
    love.graphics.push          = function() end
    love.graphics.pop           = function() end
    love.graphics.setLineStyle  = function() end
    love.graphics.setLineWidth  = function() end
    love.graphics.getWidth      = function() return 390 end
    love.graphics.getHeight     = function() return 844 end

    love.graphics.setBlendMode  = function(mode)
        _blendStack[#_blendStack + 1] = mode
        _draws["blend_" .. mode] = (_draws["blend_" .. mode] or 0) + 1
    end
    love.graphics.setColor      = function(r, g, b, a)
        _draws["setColor"] = (_draws["setColor"] or 0) + 1
    end
    love.graphics.rectangle     = function(mode, ...)
        _draws["rect_" .. mode] = (_draws["rect_" .. mode] or 0) + 1
    end
    love.graphics.circle        = function(mode, ...)
        _draws["circle_" .. mode] = (_draws["circle_" .. mode] or 0) + 1
    end
    love.graphics.line          = function(...)
        _draws["line"] = (_draws["line"] or 0) + 1
    end
    love.graphics.polygon       = function(mode, ...)
        _draws["poly_" .. mode] = (_draws["poly_" .. mode] or 0) + 1
    end
end

stub()

package.path = package.path .. ";./?.lua;./game/?.lua"

local Objects  = require "game.objects"
local Goals    = require "game.goals"
local Grid     = require "game.grid"
local Solver   = require "game.solver"
local Board    = require "game.board"
local Boards   = require "spec.boards"
local Style    = require "game.style"
local Renderer = require "game.renderer"
-- What is made ahead of time comes in between whatever is counted here; it has a spec of its own
local Ready    = require "game.ready"
local getReady = Ready.update; Ready.update = function() end

-- ── Helpers ──────────────────────────────────────────────────────────────────

-- How long glass is given is written for a speed of 1, and is as much shorter as it is faster
local SPEED, STEP = Objects.Rules.SPEED, Objects.Rules.STEP

local function approx(a, b, eps)
    return math.abs(a - b) < (eps or 1e-6)
end

local function makeLayout(cells, sources, holes)
    return {
        cells   = cells or {},
        sources = sources or {},
        holes   = holes or {},
        gridW   = 16,
        gridH   = 20,
    }
end

describe("Lights and mirrors", function()

    it("a light shines its color, one way", function()
        for i, color in ipairs({ "R", "G", "B" }) do
            local out = Solver.through("SOURCE", { color = color, dir = "N" })
            local c = { out.N.r, out.N.g, out.N.b }
            for k = 1, 3 do assert(approx(c[k], k == i and Solver.LAMP or 0)) end
            assert(not (out.E or out.S or out.W))
        end
    end)

    it("a mirror turns light a quarter, from either side, two beams at once", function()
        local R, G = { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 }
        for orient, pairs_ in pairs({ NW = { "NW", "SE" }, SE = { "NW", "SE" }, NE = { "NE", "SW" }, SW = { "NE", "SW" } }) do
            for _, p in ipairs(pairs_) do
                local a, b = p:sub(1, 1), p:sub(2, 2)
                assert(approx(Solver.through("MIRROR", { orient = orient }, { [a] = R })[b].r, 1), orient .. a)
                assert(approx(Solver.through("MIRROR", { orient = orient }, { [b] = R })[a].r, 1), orient .. b)
            end
        end
        local out = Solver.through("MIRROR", { orient = "NW" }, { N = R, S = G })
        assert(approx(out.W.r, 1) and approx(out.E.g, 1) and not out.N and not out.S)
    end)

end)


describe("Orbs", function()

    local R, G, B = { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 }, { r = 0, g = 0, b = 1 }

    it("one in and two out shares the light equally", function()
        local out = Solver.through("ORB", { outputs = { "N", "E" } }, { W = R })
        assert(approx(out.N.r, 0.5) and approx(out.E.r, 0.5))
    end)

    it("three in and one out adds up to white, and nothing is lost", function()
        local out = Solver.through("ORB", { outputs = { "E" } }, { N = R, W = G, S = B })
        assert(approx(out.E.r, 1) and approx(out.E.g, 1) and approx(out.E.b, 1))
    end)

    it("two in and two out mixes and splits at once", function()
        local out = Solver.through("ORB", { outputs = { "N", "E" } }, { W = R, S = { r = 0, g = 0.4, b = 0 } })
        for _, f in ipairs({ "N", "E" }) do assert(approx(out[f].r, 0.5) and approx(out[f].g, 0.2), f) end
    end)

    it("takes light on every side without an arrow, and on no other", function()
        for _, outs in ipairs({ { "N" }, { "E", "W" }, { "N", "E", "S" }, { "S", "W" } }) do
            local isOut = {}
            for _, f in ipairs(outs) do isOut[f] = true end
            for _, f in ipairs({ "N", "E", "S", "W" }) do
                local lit = next((Solver.through("ORB", { outputs = outs }, { [f] = R }))) ~= nil
                assert(lit == not isOut[f], table.concat(outs) .. " with light from " .. f)
            end
        end
    end)

    it("without a point nothing comes out, with four nothing gets in, and both stop the light like a Block", function()
        for _, outs in ipairs({ {}, { "N", "E", "S", "W" } }) do
            assert.is_nil(next(Solver.through("ORB", { outputs = outs }, { N = R, E = G, S = B, W = R })))
            local function at(kind, config)
                local g = Grid.new(); g.holes = {}
                g:place(2, 5, { type = "SOURCE", config = { color = "R", dir = "E" } }); g:place(5, 2, { type = "SOURCE", config = { color = "B", dir = "S" } })
                g:place(5, 5, { type = kind, config = config })
                local m, text = Solver.compile(g:toLayout()), {}
                for _ = 1, 30 do m:step(1 / 30) end
                assert.is_true(m.settled)
                for key, b in pairs(m.beams) do if b.r + b.g + b.b > 0 then text[#text + 1] = ("%s %.4f %.4f"):format(key, b.r, b.b) end end
                table.sort(text); return table.concat(text, " ")
            end
            assert.equal(at("WALL", {}), at("ORB", { outputs = outs }))
        end
    end)

    it("the mix leans towards the stronger beam, and looks like it", function()
        local function mix(r, b)
            local out = Solver.through("ORB", { outputs = { "E" } }, { W = { r = r, g = 0, b = 0 }, S = { r = 0, g = 0, b = b } }).E
            return out, Style.light(out.r, out.g, out.b)
        end
        local out, reddish = mix(2, 0.5)
        assert(approx(out.r, 2) and approx(out.b, 0.5))
        local _, bluish = mix(0.5, 2)
        local _, even = mix(1, 1)
        assert(reddish[1] > even[1] - 0.01 and reddish[3] < even[3] - 0.25, "strong red with weak blue")
        assert(bluish[3] > even[3] - 0.01 and bluish[1] < even[1] - 0.25, "strong blue with weak red")
        -- Only the balance matters: twice as much of both is the same colour, brighter
        local _, double = mix(4, 1)
        for i = 1, 3 do assert(approx(double[i], reddish[i])) end
    end)

    it("works the same in the solver", function()
        local function solve(dir, x, y)
            local beams = Solver.solve({ cells = {
                [x .. "," .. y] = { type = "SOURCE", config = { color = "R", dir = dir } },
                ["5,5"] = { type = "ORB", config = { outputs = { "N", "E" } } } }, gridW = 16, gridH = 20 }, 2)
            return Solver.intensity(beams["5,5,E"]) > 0
        end
        assert(solve("N", 5, 8) and solve("E", 3, 5), "both flat sides")
        assert(not solve("S", 5, 3), "not against an arrow")
    end)

end)

describe("Boosters", function()

    local BOOST = { feedFace = "N", passFace = "W", exitFace = "E" }
    local function beam(r, g, b) return { r = r, g = g, b = b } end
    local function through(light, glass) return Solver.through("BOOSTER", BOOST, { W = light }, glass).E or beam(0, 0, 0) end
    -- Glass after `time` seconds of light at its neck, at a speed of 1
    local function filled(side, time, glass)
        glass = glass or beam(0, 0, 0)
        for _ = 1, time / SPEED / STEP do Objects.fillGlass(glass, side.r, side.g, side.b, STEP) end
        return glass
    end
    local CLEAR = beam(0, 0, 0)

    it("clear glass changes nothing, and white carries every color along", function()
        for k, glass in pairs({ CLEAR, [3] = beam(1 / 3, 1 / 3, 1 / 3) }) do
            local out = through(beam(0.5, 0.3, 0.1), glass)
            assert(approx(out.r, 0.5 * k) and approx(out.g, 0.3 * k) and approx(out.b, 0.1 * k))
        end
    end)

    it("of a mix every color in it goes on, each by its share, and what isn't in it stays", function()
        local out = through(beam(0.5, 0.5, 0.5), beam(0.5, 0.5, 0)); assert(approx(out.r, 1.5) and approx(out.g, 1.5) and approx(out.b, 0))
        out = through(beam(0.5, 0.5, 0.5), beam(2 / 3, 1 / 3, 0)); assert(approx(out.r, 1.5) and approx(out.g, 0.75) and approx(out.b, 0))
    end)

    it("its own color makes a beam up to 3 times brighter, another one weakens it to nothing", function()
        assert(approx(through(beam(1, 0, 0), beam(1, 0, 0)).r, 3))
        assert(approx(through(beam(1, 0, 0), beam(0, 1, 0)).r, 0))
        local more, less = 1, 1
        for i = 1, 10 do
            local up, down = through(beam(1, 0, 0), beam(i / 10, 0, 0)).r, through(beam(1, 0, 0), beam(0, 0, i / 10)).r
            assert(up > more and down < less, "each bit of fill should count")
            more, less = up, down
        end
    end)

    it("shifts the color of a mixed beam", function()
        local out = through(beam(1, 1, 0), beam(0.5, 0, 0))
        assert(out.r > 1.5 and out.g < 0.6, "red glass makes yellow redder")
    end)

    it("fills with side light, faster when it is brighter", function()
        local dim, bright = filled(beam(0.02, 0, 0), 1), filled(beam(0.08, 0, 0), 1)
        assert(dim.r > 0 and bright.r > dim.r * 3 and bright.g == 0)
        local full = filled(beam(5, 0, 0), 5)
        assert(approx(full.r, 1), "and no fuller than full")
    end)

    it("full glass takes on a new color", function()
        local g = filled(beam(0, 1.3, 0), 4, beam(1, 0, 0))
        assert(g.g > 0.9 and g.r < 0.05)
    end)

    it("light that rests fades by itself in half a second, whether a beam goes through, presses against it or isn't there", function()
        local left
        for _, color in ipairs({ "", "R", "G", "W" }) do for _, lamp in ipairs({ 0.5, 1.5, 8 }) do
            local cell = { type = "BOOSTER", config = BOOST, glass = beam(1, 0, 0) }
            local m = Solver.compile({ cells = { ["5,5"] = cell, ["3,5"] = color ~= "" and { type = "SOURCE", config = { color = color, dir = "E" } } or nil }, gridW = 9, gridH = 9 }, lamp)
            for _ = 1, 0.5 / STEP do m:step(STEP) end
            left = left or cell.glass.r; assert(approx(left, cell.glass.r), color .. lamp); assert(left > 0.3 and left < 0.5, "after half a second " .. left)
            for _ = 1, 2 / STEP do m:step(STEP) end; assert(cell.glass.r < 0.02)
        end end
    end)

    it("a fifth of one light's worth at the neck keeps it full for good", function()
        assert(approx(filled(beam(Objects.Rules.FADE / Objects.Rules.FILL, 0, 0), 60, beam(1, 0, 0)).r, 1)); assert(filled(beam(0.1, 0, 0), 60, beam(1, 0, 0)).r < 0.55)
    end)

    it("fills the same whatever the frame rate", function()
        local a, b = beam(0, 0, 0), beam(0, 0, 0)
        for _ = 1, 10 do Objects.fillGlass(a, 0.04, 0.02, 0, 0.1) end
        for _ = 1, 100 do Objects.fillGlass(b, 0.04, 0.02, 0, 0.01) end
        assert(approx(a.r, b.r) and approx(a.g, b.g))
    end)

    it("changes nothing below half the brightness limit, and never passes it", function()
        assert(approx(Objects.limit(Objects.BRIGHTEST / 2), 1))
        local last = 0
        for I = 1, 200 do
            local out = I * Objects.limit(I)
            assert(out <= Objects.BRIGHTEST + 1e-9 and out >= last - 1e-9)
            last = out
        end
    end)

end)

describe("Machines", function()

    local function src(color, dir) return { type = "SOURCE", config = { color = color, dir = dir } } end
    local function mirror(orient) return { type = "MIRROR", config = { orient = orient } } end
    local function boost(pass, feed, exit) return { type = "BOOSTER", config = { passFace = pass, feedFace = feed, exitFace = exit } } end
    local function compile(cells) return Solver.compile({ cells = cells, gridW = 16, gridH = 20 }) end
    local function run(m, seconds, step)
        step = step or STEP
        for _ = 1, seconds / SPEED / step do m:step(step) end
    end
    -- Two boosters whose beams each weaken the other
    local function memory()
        return { ["3,5"] = src("R", "E"), ["4,5"] = boost("W", "S", "E"), ["7,5"] = mirror("NE"),
                 ["8,8"] = src("G", "W"), ["7,8"] = boost("E", "N", "W"), ["4,8"] = mirror("SW") }
    end
    local function red(m) return Solver.intensity(m.beams["4,5,E"]) end
    local function green(m) return Solver.intensity(m.beams["7,8,W"]) end

    it("two colors weakening each other remember which one won, until nudged", function()
        local cells = memory()
        cells["4,5"].glass, cells["7,8"].glass = { r = 0, g = 0, b = 0 }, { r = 1, g = 0, b = 0 }
        local m = compile(cells)
        run(m, 120)
        assert(red(m) > 1 and green(m) < 0.05, "red should have stayed")
        -- Take the red light away for a moment
        local lamp = cells["3,5"]
        cells["3,5"] = nil
        run(compile(cells), 2)
        cells["3,5"] = lamp
        m = compile(cells)
        run(m, 120)
        assert(green(m) > 1 and red(m) < 0.05, "green should have taken over and stayed")
    end)

    -- Three in a circle, each weakening the next. `far` is how far away the lights are.
    local function beat(far, step)
        local m = compile({ [(5 - far) .. ",6"] = src("R", "E"), ["5,6"] = boost("W", "S", "E"),
            ["8," .. (6 - far)] = src("G", "S"), ["8,6"] = boost("N", "W", "S"),
            [(8 + far) .. ",9"] = src("B", "W"), ["8,9"] = boost("E", "N", "W"), ["5,9"] = mirror("SW") })
        step = step or STEP
        run(m, 60, step)
        local low, high, first, last, n, was = 9, 0, nil, nil, 0, nil
        for i = 1, 120 / SPEED / step do
            m:step(step)
            local now = Solver.intensity(m.beams["5,6,E"])
            low, high = math.min(low, now), math.max(high, now)
            if was and was < 0.4 and now >= 0.4 then
                n, last = n + 1, i * step
                first = first or last
            end
            was = now
        end
        return (last - first) / (n - 1), low, high
    end

    it("three colors chase each other for ever, faster when the lights are closer", function()
        local near, low, high = beat(1)
        assert(low < 0.1 and high > 0.7, "it should swing all the way")
        assert(near > 1.5 / SPEED and near < 8 / SPEED and near > 1 / 3, "a beat every " .. near .. " s")          -- never more than three flashes a second
        assert(beat(2) > near and beat(3) > beat(2) and beat(4) > near * 1.2)
        assert(math.abs(beat(1, STEP / 2) - near) < near * 0.04, "same beat at a finer step")
    end)

    it("a booster in a loop with its own light works, and can't grow for ever", function()
        local m = compile({ ["3,5"] = src("R", "E"), ["4,5"] = { type = "ORB", config = { outputs = { "E" } } },
            ["5,5"] = boost("W", "N", "E"), ["5,4"] = src("R", "S"),
            ["6,5"] = mirror("NE"), ["6,6"] = mirror("NW"), ["4,6"] = mirror("NE") })
        run(m, 30)
        local I = Solver.intensity(m.beams["5,5,E"])
        assert(I > 4 and I <= Objects.BRIGHTEST, "brightness " .. I)
        assert(m.settled)
    end)

    it("the circles of the levels don't flash more than twice a second, however strong their light is", function()
        local Goals, Grid, Levels = require "game.goals", require "game.grid", require "game.level_book"
        for _, lamp in ipairs({ 1.5, 4, Objects.BRIGHTEST }) do for _, id in ipairs({ "heartbeat", "toomany" }) do
            local g, level = Grid.new(), Levels.get(id); Levels.lay(level, g); Levels.solve(level, g)
            local m, step, was, n = Solver.compile(g:toLayout(), lamp), Objects.Rules.STEP, nil, 0
            for k = 1, 12 / step do
                m:step(step)
                local b = Goals.beamAt(g.holes[1], m.beams); local on = b.r + b.g + b.b > 0.3
                if k > 4 / step and on and was == false then n = n + 1 end
                was = on
            end
            assert(n / 8 < 2, n / 8)
        end end
    end)

    it("random boards stay within the limits and always settle", function()
        math.randomseed(11)
        local F, O, L = { "N", "E", "S", "W" }, { N = "S", S = "N", E = "W", W = "E" }, { N = "W", W = "S", S = "E", E = "N" }
        for _ = 1, 150 do
            local cells = {}
            for x = 1, 8 do for y = 1, 8 do
                local k, d = math.random(), F[math.random(4)]
                local side = math.random() < 0.5 and L[d] or O[L[d]]
                cells[x .. "," .. y] = k < 0.10 and src(({ "R", "G", "B" })[math.random(3)], d)
                    or k < 0.25 and { type = "ORB", config = { outputs = math.random() < 0.5 and { d } or { d, side } } }
                    or k < 0.42 and boost(O[d], side, d) or k < 0.55 and mirror(math.random() < 0.5 and "NW" or "NE") or nil
            end end
            local m = compile(cells)
            assert(m.settled)
            run(m, 2)
            assert(m.settled)
            for key, b in pairs(m.beams) do
                local I = Solver.intensity(b)
                assert(I == I and b.r >= 0 and b.g >= 0 and b.b >= 0 and I < 40, key)
            end
            for _, c in pairs(cells) do
                if c.glass then assert(c.glass.r + c.glass.g + c.glass.b <= 1 + 1e-9) end
            end
        end
    end)

    it("a step makes no garbage", function()
        local m = compile(memory())
        run(m, 1)
        collectgarbage(); collectgarbage("stop")
        local before = collectgarbage("count")
        run(m, 10)
        local made = collectgarbage("count") - before
        collectgarbage("restart")
        assert(made < 1, made .. " KB in 10 seconds")
    end)

end)

describe("Whole machines", function()

    local function open(id)
        local g = Grid.new()
        Board.decode(Boards[id], g)
        return g, Solver.compile(g:toLayout())
    end
    local function run(m, seconds) for _ = 1, seconds / SPEED / STEP do m:step(STEP) end end
    -- The light on the block at x,y
    local function on(m, x, y)
        local c = { r = 0, g = 0, b = 0 }
        for _, d in ipairs({ { 0, 1, "N" }, { 0, -1, "S" }, { 1, 0, "W" }, { -1, 0, "E" } }) do
            local b = m.beams[(x + d[1]) .. "," .. (y + d[2]) .. "," .. d[3]]
            if b then
                local fade = math.exp(-Solver.DECAY)
                c.r, c.g, c.b = c.r + b.r * fade, c.g + b.g * fade, c.b + b.b * fade
            end
        end
        return c, c.r + c.g + c.b
    end
    -- Seconds between flashes of the block at x,y, and its darkest and brightest
    local function flashes(m, x, y, seconds)
        local seen, low, high = {}, 99, 0
        for i = 1, seconds / SPEED / STEP do
            m:step(STEP)
            local _, I = on(m, x, y)
            seen[i], low, high = I, math.min(low, I), math.max(high, I)
        end
        local mid, first, last, n = (low + high) / 2, nil, nil, 0
        for i = 2, #seen do
            if seen[i - 1] < mid and seen[i] >= mid then first, last, n = first or i, i, n + 1 end
        end
        return n > 1 and (last - first) * STEP / (n - 1) or 0, low, high
    end
    local function turn(g, key, dir)
        g.cells[key].config = { color = g.cells[key].config.color, dir = dir }
        return Solver.compile(g:toLayout())
    end

    it("every one loads whole and fits the board", function()
        for id, board in pairs(Boards) do
            local g, n = Grid.new(), 0
            Board.decode(board, g)
            for _ in pairs(g.cells) do n = n + 1 end
            local _, entries = board:gsub(";", "")
            assert.equal(entries, n, id)
            assert.equal(board, Board.encode(g))
        end
    end)

    it("strong and weak, and color shift", function()
        local _, m = open("strong")
        run(m, 10)
        local plain, strong, weak = on(m, 12, 6).r, on(m, 12, 10).r, on(m, 12, 14).r
        assert(strong > plain * 2.5 and weak < plain * 0.05)
        _, m = open("shift")
        run(m, 10)
        local a, b, c = on(m, 12, 6), on(m, 12, 10), on(m, 12, 14)
        assert(approx(a.r, a.g) and b.r > b.g * 10 and c.g > c.r * 10)
    end)

    it("mix and split, and color by distance", function()
        local _, m = open("split")
        local r, g, b = on(m, 10, 7), on(m, 13, 10), on(m, 10, 13)
        assert(r.r > 0.2 and r.g == 0 and r.b == 0 and g.g > 0.2 and g.r == 0 and b.b > 0.2 and b.r == 0)
        _, m = open("distance")
        local last
        for y = 2, 18, 4 do
            local c = on(m, 8, y)
            local share = c.r / (c.r + c.b)
            assert(not last or share < last - 0.05, "each one should be bluer")
            last = share
        end
    end)

    it("memory stays red, and turning the red light away for a moment makes it green for good", function()
        local g, m = open("memory")
        run(m, 60)
        assert(on(m, 6, 7).r > 0.3 and on(m, 8, 13).g < 0.05)
        run(turn(g, "4,8", "W"), 3)
        m = turn(g, "4,8", "E")
        run(m, 60)
        assert(on(m, 8, 13).g > 0.3 and on(m, 6, 7).r < 0.05)
    end)

    it("the rhythm, the wheel and the chase go on for ever", function()
        for id, blocks in pairs({ rhythm = { { 7, 7 }, { 10, 9 }, { 8, 12 } }, chase = { { 7, 7 }, { 7, 9 }, { 9, 11 }, { 11, 11 }, { 9, 13 } } }) do
            for _, b in ipairs(blocks) do
                local _, m = open(id)
                run(m, 120)
                local every, low, high = flashes(m, b[1], b[2], 60)
                assert(every > 2 / SPEED and every < 12 / SPEED and high > 0.25 and low < high * 0.2, id .. " " .. b[1] .. "," .. b[2])
            end
        end
        local _, m = open("wheel")
        run(m, 60)
        local led = {}
        for _ = 1, 20 / SPEED / STEP do
            m:step(STEP)
            local c = on(m, 8, 10)
            for _, k in ipairs({ "r", "g", "b" }) do if c[k] > 0.8 * (c.r + c.g + c.b) then led[k] = true end end
        end
        assert(led.r and led.g and led.b, "every color should have its turn")
    end)

    it("fast and slow, and exactly half time", function()
        local _, m = open("tempo")
        run(m, 60)
        local fast = flashes(m, 8, 2, 90)
        assert(flashes(m, 8, 13, 90) > fast * 1.4)
        _, m = open("half")
        run(m, 90)
        local red, low, high = flashes(m, 8, 2, 120)
        assert(high > 0.4 and low < high * 0.03, "red should go dark between flashes")
        local green
        green, low, high = flashes(m, 7, 13, 120)
        assert(high > 0.25 and low < high * 0.03, "green should go dark between flashes")
        assert(math.abs(green / red - 2) < 0.01, "ratio " .. green / red)
    end)

    it("half time finds its beat from any start", function()
        math.randomseed(21)
        for _ = 1, 4 do
            local g = open("half")
            for _, c in pairs(g.cells) do
                if c.type == "BOOSTER" then
                    local r, gr, b = math.random(), math.random(), math.random()
                    local k = math.random() / (r + gr + b)
                    c.glass = { r = r * k, g = gr * k, b = b * k }
                end
            end
            local m = Solver.compile(g:toLayout())
            run(m, 90)
            local red = flashes(m, 8, 2, 60)
            assert(math.abs(flashes(m, 7, 13, 60) / red - 2) < 0.05)
        end
    end)

    it("stop and go stops and goes, and both needs both", function()
        local g, m = open("stop")
        run(m, 30)
        assert(select(3, flashes(m, 7, 7, 30)) > 0.25)
        m = turn(g, "7,14", "N")
        run(m, 20)
        assert(select(3, flashes(m, 7, 7, 30)) < 0.05, "it should be dark")
        m = turn(g, "7,14", "S")
        run(m, 20)
        assert(select(3, flashes(m, 7, 7, 30)) > 0.25)
        for _, c in ipairs({ { "N", "N", false }, { "S", "N", false }, { "N", "S", false }, { "S", "S", true } }) do
            g = open("both")
            turn(g, "5,7", c[1])
            m = turn(g, "9,7", c[2])
            run(m, 30)
            local _, I = on(m, 10, 13)
            assert((I > 0.3) == c[3] and (c[3] or I < 0.05), c[1] .. c[2] .. " gives " .. I)
        end
    end)

end)

describe("Saving a board", function()

    local function sample()
        local g = Grid.new()
        g:place(1, 1, { type = "SOURCE", config = { color = "B", dir = "S" } })
        g:place(2, 1, { type = "MIRROR", config = { orient = "NE" } })
        g:place(3, 1, { type = "ORB", config = { outputs = { "N", "E", "S" } } })
        g:place(16, 20, { type = "PRISM", config = { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" } })
        g:place(5, 1, { type = "BOOSTER", config = { passFace = "N", exitFace = "S", feedFace = "E" }, glass = { r = 0.25, g = 0, b = 0.5 } })
        g:place(6, 1, { type = "WALL", config = {} })
        g:place(7, 1, { type = "WALL", config = { look = "steel" } })
        g:place(8, 1, { type = "ORB", config = { outputs = {} } })
        g:place(9, 1, { type = "ORB", config = { outputs = { "N", "E", "S", "W" } } })
        return g
    end

    it("brings back every piece, and the light in the glass", function()
        local g, back = sample(), Grid.new()
        Board.decode(Board.encode(g), back)
        for key, cell in pairs(g.cells) do
            assert.equal(cell.type, back.cells[key].type)
            for k, was in pairs(cell.config) do
                local now = back.cells[key].config[k]
                assert.equal(type(was) == "table" and table.concat(was) or was, type(now) == "table" and table.concat(now) or now)
            end
        end
        assert.same({ r = 0.25, g = 0, b = 0.5 }, back.cells["5,1"].glass)
        assert.equal(Board.encode(g), Board.encode(back))
    end)

    it("leaves out whatever makes no sense", function()
        local good = Board.encode(sample())
        for _, bad in ipairs({ "", "2;1,1,WALL,steel", "1;99,1,WALL,steel", "1;1,1,WALL,wood", "1;1,1,ORB,NESWN", "1;1,1,ORB,nose", "1;1,1,ORB,", "1;1,1,ORB,NN",
                "1;1,1,BOOSTER,NES", "1;1,1,BOOSTER,NS", "1;1,1,SOURCE,XE", "1;1,1,PRISM,NNES", "1;1,1,ROCKET,N", "1;;;,,", "nonsense" }) do
            local g = Grid.new()
            Board.decode(bad, g)
            assert(next(g.cells) == nil, bad)
        end
        Board.decode(nil, Grid.new()); Board.decode(1, Grid.new())
        for i = 1, #good do Board.decode(good:sub(1, i), Grid.new()) end        -- cut short anywhere
        local g = Grid.new()
        Board.decode("1;1,1,BOOSTER,WEN,9,9,9", g)
        assert(g:get(1, 1) and not g:get(1, 1).glass, "impossible glass is ignored")
    end)

end)

describe("Prisms", function()

    it("white input splits to R, G, B outputs", function()
        local config = {
            inputFace = "W",
            outputR   = "N",
            outputG   = "E",
            outputB   = "S",
        }
        local inputs = { W = { r=1, g=1, b=1 } }
        local outs = Solver.through("PRISM", config, inputs)
        assert(approx(outs["N"].r, 1), "R→N")
        assert(approx(outs["N"].g, 0))
        assert(approx(outs["E"].g, 1), "G→E")
        assert(approx(outs["S"].b, 1), "B→S")
    end)

    it("pure red input: only outputR face gets beam", function()
        local config = { inputFace="W", outputR="N", outputG="E", outputB="S" }
        local outs = Solver.through("PRISM", config, { W = { r=2, g=0, b=0 } })
        assert(approx(outs["N"] and outs["N"].r or 0, 2), "red goes to N")
        assert(not outs["E"] or approx(outs["E"].g, 0), "no green out")
        assert(not outs["S"] or approx(outs["S"].b, 0), "no blue out")
    end)

    it("wrong input face: all output channels are zero", function()
        -- Prism creates output table entries for configured faces but intensity is zero.
        local config = { inputFace="W", outputR="N", outputG="E", outputB="S" }
        local outs = Solver.through("PRISM", config, { N = { r=1, g=1, b=1 } })
        for _, face in ipairs({"N","E","S"}) do
            if outs[face] then
                assert(approx(outs[face].r + outs[face].g + outs[face].b, 0),
                    face .. " should have zero intensity")
            end
        end
    end)

end)

-- ── Grid ──────────────────────────────────────────────────────────────────────

describe("Grid.place / Grid.get", function()

    it("placed object is retrievable", function()
        local g = Grid.new()
        local ok = g:place(1, 1, { type = "WALL", config = {} })
        assert(ok, "place should return true")
        local cell = g:get(1, 1)
        assert(cell, "cell should exist")
        assert.equal("WALL", cell.type)
    end)

    it("out-of-bounds place returns false", function()
        local g = Grid.new()
        local ok = g:place(0, 1, { type = "WALL", config = {} })
        assert(not ok)
    end)

    it("get on empty cell returns nil", function()
        local g = Grid.new()
        assert.is_nil(g:get(5, 5))
    end)

    it("remove clears the cell", function()
        local g = Grid.new()
        g:place(3, 3, { type = "SOURCE", config = { color="R", dir="E" } })
        g:remove(3, 3)
        assert.is_nil(g:get(3, 3))
    end)

    it("isInBounds rejects coords outside grid", function()
        local g = Grid.new()
        assert(not g:isInBounds(0, 1))
        assert(not g:isInBounds(17, 1))
        assert(not g:isInBounds(1, 21))
        assert(g:isInBounds(1, 1))
        assert(g:isInBounds(16, 20))
    end)

end)

-- ── Solver (integration) ──────────────────────────────────────────────────────

describe("Solver.solve basic layouts", function()

    it("single source produces a beam in emission direction", function()
        local layout = {
            cells = {
                ["5,5"] = { type = "SOURCE", config = { color="R", dir="E" } }
            },
            gridW = 16, gridH = 20,
        }
        local beams = Solver.solve(layout, 1.0)
        -- Expect a beam segment at (5,5) going East
        local key = "5,5,E"
        assert(beams[key], "should have east beam at source cell")
        assert(beams[key].r > 0, "beam should be red")
    end)

    it("beam decays over distance", function()
        local layout = {
            cells = {
                ["1,1"] = { type = "SOURCE", config = { color="R", dir="E" } }
            },
            gridW = 16, gridH = 20,
        }
        local beams = Solver.solve(layout, 1.0)
        local near = beams["1,1,E"]
        local far  = beams["8,1,E"]
        if near and far then
            assert(near.r > far.r, "beam should decay: near=" .. near.r .. " far=" .. far.r)
        end
        -- At minimum the near beam should exist
        assert(near, "near beam at source should exist")
    end)

    it("source + mirror: beam redirected", function()
        -- Source at (2,2) going East; NW mirror at (5,2) redirects E→N
        local layout = {
            cells = {
                ["2,2"] = { type="SOURCE", config={ color="G", dir="E" } },
                ["5,2"] = { type="MIRROR", config={ orient="NW" } },
            },
            gridW = 16, gridH = 20,
        }
        local beams = Solver.solve(layout, 1.0)
        -- Expect a northward beam leaving the mirror cell
        local northBeam = beams["5,1,N"] or beams["5,2,N"]
        assert(northBeam, "mirror should produce northward beam")
        assert(northBeam.g > 0, "northward beam should be green")
    end)

    it("converges in finite iterations for simple layout", function()
        local layout = {
            cells = {
                ["3,3"] = { type="SOURCE", config={ color="B", dir="S" } }
            },
            gridW = 16, gridH = 20,
        }
        -- solve() warns to stderr on non-convergence; for simple layouts it should converge
        local beams, _, settled = Solver.solve(layout, 0.5)
        assert(type(beams) == "table" and settled)
    end)

    it("a target absorbs its light: nothing reaches a piece right behind it", function()
        for _, d in ipairs({ { "E", 1, 0 }, { "W", -1, 0 }, { "S", 0, 1 }, { "N", 0, -1 } }) do
            local dir, dx, dy = d[1], d[2], d[3]
            local hole = { x = 8, y = 10, entryDir = dir, target = { r = 1, g = 0, b = 0 } }
            local side = dx ~= 0 and "N" or "E"
            local behind = (8 + dx) .. "," .. (10 + dy)
            local beams, delivered = Solver.solve({
                cells = {
                    [(8 - dx) .. "," .. (10 - dy)] = { type = "SOURCE", config = { color = "R", dir = dir } },
                    [behind] = { type = "ORB", config = { outputs = { side } } },
                },
                holes = { hole }, gridW = 16, gridH = 20,
            }, 2.0)
            assert(delivered[hole] and delivered[hole].r > 1, dir .. ": the target still gets its light")
            assert(Solver.intensity(beams[behind .. "," .. side]) == 0, dir .. ": light leaked through the target")
        end
    end)

    it("an orb fed by its own light settles down", function()
        -- The tightest loop there is: out of the orb, round three mirrors, back in
        local layout = {
            cells = {
                ["1,5"] = { type = "SOURCE", config = { color = "R", dir = "E" } },
                ["2,5"] = { type = "ORB", config = { outputs = { "E" } } },
                ["3,5"] = { type = "MIRROR", config = { orient = "NE" } },
                ["3,6"] = { type = "MIRROR", config = { orient = "NW" } },
                ["2,6"] = { type = "MIRROR", config = { orient = "NE" } },
            },
            holes = {}, gridW = 16, gridH = 20,
        }
        for _, gamma in ipairs({ 0.5, 4, 40 }) do
            local beams, _, converged = Solver.solve(layout, gamma)
            assert(converged, "gamma " .. gamma)
            assert(beams["2,6,N"], "the loop closes")
            for key, b in pairs(beams) do assert(Solver.intensity(b) < gamma * 2.3, key .. " ran away") end
        end
    end)

    it("light circling between mirrors settles down", function()
        -- An orb feeds a ring of three mirrors that leads back into it
        local layout = {
            cells = {
                ["1,3"] = { type = "SOURCE", config = { color = "R", dir = "E" } },
                ["3,3"] = { type = "ORB", config = { outputs = { "E", "N" } } },
                ["6,3"] = { type = "MIRROR", config = { orient = "NE" } },
                ["6,6"] = { type = "MIRROR", config = { orient = "NW" } },
                ["3,6"] = { type = "MIRROR", config = { orient = "NE" } },
            },
            holes = {}, gridW = 16, gridH = 20,
        }
        for _, gamma in ipairs({ 0.5, 4, 40 }) do
            local beams, _, converged = Solver.solve(layout, gamma)
            assert(converged, "gamma " .. gamma)
            assert(beams["3,6,N"], "the ring closes")
            for key, b in pairs(beams) do assert(Solver.intensity(b) <= gamma * 1.5, key .. " ran away") end
        end
    end)

    it("wall blocks beam propagation", function()
        local layout = {
            cells = {
                ["1,1"] = { type="SOURCE", config={ color="R", dir="E" } },
                ["3,1"] = { type="WALL",   config={} },
            },
            gridW = 16, gridH = 20,
        }
        local beams = Solver.solve(layout, 1.0)
        -- Beam should not pass through the wall to cell 4
        assert(not beams["4,1,E"], "beam should not cross wall")
    end)

end)

-- ── Visuals ──────────────────────────────────────────────────────────────────

local Layout    = require "game.layout"
local Pieces    = require "game.pieces"
local Glass     = require "game.glass"
local Particles = require "game.particles"
local Shaders   = require "game.shaders"

-- Records what the visuals draw. Installed per test because other specs replace
-- the love.graphics stubs with their own.
local log
local function record()
    log = { push = 0, pop = 0, polys = {}, colors = {}, texts = {}, scissor = false }
    local g = love.graphics
    local color = { 1, 1, 1, 1 }
    local font = {
        getWidth = function(_, s) return #s * 7 end, getHeight = function() return 14 end,
        getWrap = function(_, s, w)
            local lines = {}
            for i = 1, math.ceil(#s * 7 / w) do lines[i] = "" end
            return w, lines
        end,
    }
    g.push = function() log.push = log.push + 1 end
    g.pop  = function() log.pop = log.pop + 1 end
    for _, name in ipairs({ "translate", "scale", "rotate", "line", "circle", "rectangle", "arc", "draw",
                            "setLineWidth", "setLineStyle", "setBlendMode", "setFont" }) do
        g[name] = function() end
    end
    g.setColor = function(r, gr, b, a)
        color = { r, gr, b, a }
        log.colors[#log.colors + 1] = color
    end
    g.polygon = function(_, first, ...)
        local pts = type(first) == "table" and first or { first, ... }
        log.polys[#log.polys + 1] = { pts = pts, color = color }
    end
    g.print = function(s) log.texts[#log.texts + 1] = s end
    g.printf = function(s) log.texts[#log.texts + 1] = s end
    g.newFont = function() return font end
    g.setScissor = function(x) log.scissor = x ~= nil end
    g.clear = function(...) log.cleared = { ... } end
    g.transformPoint = function(x, y) return x, y end
end

local CONFIGS = {
    SOURCE   = { color = "R", dir = "E" },
    MIRROR   = { orient = "NW" },
    ORB      = { outputs = { "N", "E" } },
    PRISM    = { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" },
    BOOSTER  = { feedFace = "N", passFace = "W", exitFace = "E" },
    WALL     = {},
}

local function newView()
    local layout = Layout.compute(390, 766, 16, 20)
    local grid = Grid.new()
    grid.holes = { { x = 9, y = 5, entryDir = "E", target = { r = 1, g = 0, b = 0 } } }
    return {
        layout = layout, grid = grid, time = 1, configs = CONFIGS, anims = {},
        cam = { x = 0, y = layout.play.y, cs = 24 }, beams = {},
        puzzle = { def = require("game.level_book").LIST[2], number = 2 }, pieces = Layout.TRAY_TYPES,
    }
end

local function solve(view, gamma)
    view.beams = Solver.solve(view.grid:toLayout(), gamma or 1)
end

local function hasText(pattern)
    for _, s in ipairs(log.texts) do if s:find(pattern, 1, true) then return true end end
    return false
end

local function drawChecked(view)
    record()
    Renderer.update(view, 0.016)
    Renderer.draw(view)
    assert.equal(log.push, log.pop)
    assert(not log.scissor, "scissor must be cleared after drawing")
end

describe("Pieces: drawing", function()

    for _, objType in ipairs(Layout.TRAY_TYPES) do
        it(objType .. " draws", function()
            record()
            Pieces.draw(objType, CONFIGS[objType], 0, 0, 56)
            Pieces.draw(objType, CONFIGS[objType], 0, 0, 24, { glass = { r = 1, g = 0, b = 0 }, alpha = 0.5, scale = 0.9, angle = 0.3 })
            assert.equal(log.push, log.pop)
        end)
    end

    it("a mirror is one diagonal line, and its two positions lean opposite ways", function()
        local function slope(orient)
            record()
            local lines = {}
            love.graphics.line = function(x0, y0, x1, y1) lines[#lines + 1] = (y1 - y0) / (x1 - x0) end
            Pieces.draw("MIRROR", { orient = orient }, 0, 0, 56)
            assert.equal(1, #lines)
            assert.equal(0, #log.polys)
            return lines[1]
        end
        assert(approx(slope("NW"), -1) and approx(slope("NE"), 1))
        assert(approx(slope("SE"), slope("NW")) and approx(slope("SW"), slope("NE")))
    end)
    it("pieces that carry no colour of their own are drawn without one", function()
        for _, objType in ipairs({ "MIRROR", "ORB", "BOOSTER", "WALL" }) do
            record()
            Pieces.draw(objType, CONFIGS[objType], 0, 0, 56)
            for _, c in ipairs(log.colors) do
                assert(math.max(c[1], c[2], c[3]) - math.min(c[1], c[2], c[3]) < 0.25,
                    objType .. " uses a saturated colour, which should mean light")
            end
        end
    end)

end)

describe("The dark around everything", function()
    it("is the screen being cleared, in the color of the chapter, and nothing paints it once more", function()
        local Levels = require "game.level_book"
        for _, n in ipairs({ false, 1, 11, 21, 31, 41 }) do
            local view = newView()
            if n then
                view.level = { def = Levels.LIST[n], number = n, fixed = {}, left = {}, asked = 0 }
                view.layout = Layout.compute(390, 766, 16, 20, { "MIRROR" })
                view.goals = require("game.goals").new(view.grid.holes); view.solved, view.known = {}, {}
            end
            Style.setChapter(n and Levels.chapterOf(n))
            local want = Style.bg
            Style.setChapter(nil)
            record()
            Renderer.update(view, 0.016)
            local whole = 0
            love.graphics.rectangle = function(_, _, _, w, h) if w >= view.layout.sw and h >= view.layout.sh then whole = whole + 1 end end
            Renderer.draw(view)
            for i = 1, 3 do assert.equal(want[i], log.cleared[i]) end
            assert.equal(0, whole)
        end
    end)
end)

describe("Pieces carry the light that is really in them", function()

    -- Solves a small board and returns every colour used to draw it
    local function drawn(cells, gamma)
        local view = newView()
        view.grid.holes = {}
        for _, c in ipairs(cells) do view.grid:place(c[1], c[2], { type = c[3], config = c[4] or CONFIGS[c[3]] }) end
        solve(view, gamma or 2)
        record()
        Renderer.drawPieces(view)
        assert.equal(log.push, log.pop)
        return view
    end
    -- Was this colour drawn, at or above this alpha?
    local function used(c, alpha)
        for _, d in ipairs(log.colors) do
            if math.abs(d[1] - c[1]) + math.abs(d[2] - c[2]) + math.abs(d[3] - c[3]) < 0.02
                and (d[4] or 1) >= (alpha or 0.3) then return true end
        end
        return false
    end
    local RED, GREEN, BLUE = Style.light(1, 0, 0), Style.light(0, 1, 0), Style.light(0, 0, 1)
    local YELLOW = Style.light(1, 1, 0)

    it("unlit pieces are grey: no colour and no white", function()
        for _, objType in ipairs({ "MIRROR", "ORB", "BOOSTER" }) do
            drawn({ { 5, 5, objType } })
            assert(used(Style.asleep), objType .. " should look asleep")
            assert(not used(Style.glyph, 0.9), objType .. " should not be white")
            for _, c in ipairs(log.colors) do
                assert(math.max(c[1], c[2], c[3]) - math.min(c[1], c[2], c[3]) < 0.25, objType .. " shows a colour without light")
            end
        end
    end)

    it("an orb shows both colours going in and the blend coming out", function()
        drawn({ { 5, 5, "ORB", { outputs = { "E" } } }, { 4, 5, "SOURCE", { color = "G", dir = "E" } }, { 5, 4, "SOURCE", { color = "R", dir = "S" } } })
        assert(used(RED) and used(GREEN), "inputs")
        assert(used(YELLOW), "blend")
        drawn({ { 5, 5, "ORB", { outputs = { "E" } } }, { 4, 5, "SOURCE", { color = "G", dir = "E" } } })
        assert(used(GREEN) and not used(YELLOW), "half fed: no blend yet")
    end)

    it("an orb without a point glows in what it holds; one with four stays dark, with the light on its outside", function()
        local red, green = { 4, 5, "SOURCE", { color = "G", dir = "E" } }, { 5, 4, "SOURCE", { color = "R", dir = "S" } }
        for _, shapes in ipairs({ false, true }) do
            Pieces.shapes = shapes
            drawn({ { 5, 5, "ORB", { outputs = {} } }, red, green }); assert(used(YELLOW), "it holds both")
            drawn({ { 5, 5, "ORB", { outputs = { "N", "E", "S", "W" } } }, red, green }); assert(not used(YELLOW), "nothing gets in")
            for _, outputs in ipairs({ {}, { "N", "E", "S", "W" } }) do
                drawn({ { 5, 5, "ORB", { outputs = outputs } } })
                assert(used(Style.asleep)); for _, c in ipairs(log.colors) do assert(math.max(c[1], c[2], c[3]) - math.min(c[1], c[2], c[3]) < 0.25, "a color without light") end
                record(); Pieces.draw("ORB", { outputs = outputs }, 0, 0, 44); assert.equal(log.push, log.pop)
            end
        end
        Pieces.shapes = false
    end)

    it("light in a piece stays with the beam outside while the piece gives or turns", function()
        local inputs = { into = { W = { r = 1, g = 0, b = 0 } }, out = { E = { r = 1, g = 0, b = 0 } }, hit = {}, time = 0, effects = 1 }
        local beam, through, river = Style.beam, Style.beamThrough, Style.river
        for _, kind in ipairs({ { "ORB", { outputs = { "E" } } }, { "BOOSTER", CONFIGS.BOOSTER }, { "PRISM", CONFIGS.PRISM } }) do
            for _, scale in ipairs({ 1, 0.92, 1.12 }) do
                for _, angle in ipairs({ 0, -math.pi / 2, 0.3 }) do
                    record()
                    -- Which way things are turned, and how large they are, as they are drawn
                    local at, first, last, g = { { 0, 1 } }, math.huge, -math.huge, love.graphics
                    g.push = function() at[#at + 1] = { at[#at][1], at[#at][2] } end
                    g.pop = function() at[#at] = nil end
                    g.rotate = function(a) at[#at][1] = at[#at][1] + a end
                    g.scale = function(k, ky) at[#at][2] = at[#at][2] * ((ky or k) == k and k or 1) end
                    local function note(dx, _, t0, t1)
                        assert(approx(at[#at][1], 0), "the light turns with the piece")
                        if dx ~= 0 then first, last = math.min(first, t0 * dx * at[#at][2]), math.max(last, t1 * dx * at[#at][2]) end
                    end
                    Style.beam = function(_, _, dx, dy, t0, t1) note(dx, dy, t0, t1) end
                    Style.beamThrough, Style.river = note, note
                    local ok, err = pcall(Pieces.draw, kind[1], kind[2], 0, 0, 1, { light = inputs, scale = scale, angle = angle, glass = { r = 0, g = 0, b = 0 } })
                    Style.beam, Style.beamThrough, Style.river = beam, through, river
                    assert(ok, err); assert.equal(1, #at)
                    -- It comes in 0.38 cells before the middle, where the beam outside ends, and goes out as far as ever
                    assert(approx(first, -0.38), kind[1] .. " " .. scale .. ": a slit at " .. first)
                    assert(approx(last, 0.36), kind[1] .. " " .. scale .. ": ends at " .. last)
                end
            end
        end
    end)

    it("a prism lights only the colours that are there", function()
        drawn({ { 5, 5, "PRISM" }, { 4, 5, "SOURCE", { color = "R", dir = "E" } } })
        assert(used(Style.R, 0.99), "red is lit")
        assert(used(Style.G) and not used(Style.G, 0.99), "green is dimmed")
        assert(used(Style.B) and not used(Style.B, 0.99), "blue is dimmed")
    end)

    it("nothing light does is white unless the light is", function()
        -- Glows need textures, which aren't there in tests, so their colours are noted here
        local glows, real = {}, Style.glowSpot
        Style.glowSpot = function(x, y, r, c, a) glows[#glows + 1] = c; return real(x, y, r, c, a) end
        local function palest(cells, hole)
            local view = newView()
            view.grid.holes = hole and { hole } or {}
            for _, c in ipairs(cells) do view.grid:place(c[1], c[2], { type = c[3], config = c[4] or CONFIGS[c[3]] }) end
            solve(view, 2)
            glows = {}
            record()
            Renderer.drawBeams(view); Renderer.drawHoles(view); Renderer.drawPieces(view)
            local most = 0
            for _, list in ipairs({ glows, log.colors }) do
                for _, c in ipairs(list) do if (c[4] or 1) > 0.05 then most = math.max(most, math.min(c[1], c[2], c[3])) end end
            end
            return most
        end
        local red, blue = { 4, 5, "SOURCE", { color = "R", dir = "E" } }, { 5, 4, "SOURCE", { color = "B", dir = "S" } }
        -- The palest thing left is the grey of a side with no light on it
        for _, objType in ipairs({ "ORB", "PRISM" }) do
            local m = palest({ red, { 5, 5, objType, objType == "ORB" and { outputs = { "E" } } or nil } })
            assert(m < 0.66, objType .. " shows something nearly white: " .. m)
        end
        assert(palest({ red, blue, { 5, 5, "BOOSTER" } }) < 0.75, "booster")
        local target = { x = 8, y = 5, entryDir = "E", target = { r = 1, g = 0, b = 0 }, cos_min = 0.85, I_threshold = 1 }
        assert(palest({ red }, target) < 0.66, "target")
        Style.glowSpot = real
    end)

    it("a booster's glass shows what it is filled with, more solidly the fuller it is", function()
        local function fill(glass)
            local found, real = nil, Glass.drawBody
            local fade = 1
            local realFade, realUnfade = Style.fade, Style.unfade
            Style.fade = function(a) fade = a; return realFade(a) end
            Glass.drawBody = function(shape, s, tint, lit) if tint == GREEN then found = { tint, fade } end; return real(shape, s, tint, lit) end
            record(); Pieces.draw("BOOSTER", CONFIGS.BOOSTER, 0, 0, 50, { glass = glass })
            Glass.drawBody, Style.fade, Style.unfade = real, realFade, realUnfade
            return found
        end
        assert(not fill({ r = 0, g = 0, b = 0 }) and not fill(nil), "empty glass is clear")
        local half, full = fill({ r = 0, g = 0.5, b = 0 }), fill({ r = 0, g = 1, b = 0 })
        assert.equal(GREEN, half[1]); assert.equal(GREEN, full[1])
        assert(half[2] < full[2])
    end)

    it("a Boost shows what it does to the beam: what joins it, what it holds back, or nothing", function()
        local Glass = require "game.glass"
        local fill, through = Glass.drawFill, Style.beamThrough
        local function look(glass, color, flow)
            local out = {}
            Glass.drawFill = function(_, _, tint, full, exit) out.tint, out.full, out.exit = tint, full, exit end
            Style.beamThrough = function(_, _, _, _, _, I0, _, I1, c, _, hold) out.into, out.out, out.color, out.pressed = I0, I1, c, hold end
            local out_ = Solver.through("BOOSTER", CONFIGS.BOOSTER, { W = color }, glass)
            record()
            local ok, err = pcall(Pieces.draw, "BOOSTER", CONFIGS.BOOSTER, 0, 0, 50, { glass = glass, light = color and { into = { W = color }, out = out_, flow = flow } })
            Glass.drawFill, Style.beamThrough = fill, through
            assert(ok, err); assert.equal(log.push, log.pop)
            return out
        end
        local red = { r = 1, g = 0, b = 0 }
        local clear, half, full, other = look({ r = 0, g = 0, b = 0 }, red, 1), look({ r = 0.5, g = 0, b = 0 }, red, 1), look({ r = 1, g = 0, b = 0 }, red, 1), look({ r = 0, g = 0, b = 1 }, red, 1)
        assert(not clear.tint and clear.pressed == 0 and approx(clear.out, clear.into), "let through as it is")
        assert(half.out > half.into and half.out < full.out and full.pressed == 0, "it joins, more and more")
        assert(other.pressed == 1 and other.out == 0, "stopped, by a color that isn't its own")
        assert(other.tint == BLUE and full.tint == RED); assert.equal("E", full.exit)
        local white = look(red, { r = 1/3, g = 1/3, b = 1/3 }, 1)
        assert(approx(white.pressed, 2/3) and white.color == RED)
        local tray = look(nil, nil); assert(not tray.tint and not tray.into, "no fill or beam in the tray")
        assert(not look({ r = 0, g = 0, b = 0 }, { r = 0, g = 0, b = 0.5 }, 1).tint, "not on the board: there it is as it is")
    end)

    it("behind a Boost a beam is clearly wider than before it, in the thinnest moment of its swells as well", function()
        local least, most = math.huge, -math.huge
        for i = 0, 480 do local w = Style.swellAt(i / 10, 3); least, most = math.min(least, w), math.max(most, w) end
        for _, I in ipairs({ 0.5, 1, 1.5 }) do assert(Style.beamWidth(3 * I) > 1.45 * Style.beamWidth(I), "three times " .. I) end
        assert(Style.beamWidth(3) > 1.85 * Style.beamWidth(1)); assert(least > -0.5 and most < 1)
    end)

    it("new strength runs along the beam once, under it, and not with reduced motion", function()
        local view = newView(); view.grid.holes = {}
        Board.decode("1;2,5,SOURCE,RE;5,5,BOOSTER,WEN,1,0,0;5,2,SOURCE,RS;9,5,MIRROR,NE", view.grid); solve(view, 1.5)
        local way = { { x = 5, y = 5, dx = 1, dy = 0, n = 4 }, { x = 9, y = 5, dx = 0, dy = 1, n = 6 }, long = 10, key = "5,5,E" }
        local real, dots = Style.glowDot, 0
        local function count(age, prefs)
            view.powers, view.time, view.prefs = { { way = way, over = 1 } }, 1 + age, prefs or {}
            local with; Style.glowDot = function(...) dots = dots + 1; return real(...) end
            dots = 0; record(); Renderer.draw(view); with = dots
            view.powers = nil; dots = 0; record(); Renderer.draw(view)
            Style.glowDot = real
            return with - dots
        end
        assert(count(0.3) >= 6, "it can be seen"); assert(count(0.6) >= 3, "around the mirror too"); assert.equal(0, count(2))
        assert.equal(0, count(0.3, { calm = true })); assert.equal(0, count(0.3, { effects = 0 }))
    end)

    it("orbs, boosters and mirrors take the colour of their beam", function()
        for _, objType in ipairs({ "ORB", "BOOSTER", "MIRROR" }) do
            drawn({ { 5, 5, objType }, { 4, 5, "SOURCE", { color = "B", dir = "E" } } })
            assert(used(BLUE), objType)
        end
    end)

    it("a piece right behind a lit target stays dark", function()
        local view = newView()
        view.grid.holes = { { x = 5, y = 5, entryDir = "E", target = { r = 1, g = 0, b = 0 }, cos_min = 0.85, I_threshold = 1 } }
        view.grid:place(4, 5, { type = "SOURCE", config = { color = "R", dir = "E" } })
        view.grid:place(6, 5, { type = "ORB", config = { outputs = { "E" } } })
        solve(view, 2)
        view.grid:remove(4, 5)          -- leaves only the orb to look at
        record()
        Renderer.drawPieces(view)
        assert(not used(RED), "lit by light the target absorbed")
    end)

    it("light runs right up to a mirror from either side", function()
        for _, orient in ipairs({ "NW", "NE" }) do
            local view = newView()
            view.grid.holes = {}
            view.grid:place(4, 5, { type = "SOURCE", config = { color = "R", dir = "E" } })
            view.grid:place(8, 5, { type = "MIRROR", config = { orient = orient } })
            solve(view, 2)
            local furthest = 0
            record()
            love.graphics.line = function(x0, y0, x1, y1)
                if y0 == y1 then furthest = math.max(furthest, x0, x1) end
            end
            Renderer.drawBeams(view)
            local cells = (furthest - view.cam.x) / view.cam.cs     -- the mirror's centre is 7.5
            assert(math.abs(cells - 7.5) < 0.01, orient .. ": " .. cells)
        end
    end)

    it("a mirror hit on both sides shows each side in its own colour", function()
        local cores, real = {}, Style.core
        Style.core = function(x, y, r, c, a) cores[c] = true; return real(x, y, r, c, a) end
        drawn({ { 5, 5, "MIRROR", { orient = "NW" } }, { 5, 3, "SOURCE", { color = "R", dir = "S" } }, { 5, 7, "SOURCE", { color = "G", dir = "N" } } })
        Style.core = real
        assert(cores[RED] and cores[GREEN])
    end)
    it("the tray has no light in it, so pieces there are plain white", function()
        record()
        Pieces.draw("ORB", CONFIGS.ORB, 0, 0, 52)
        assert(used(Style.glyph, 0.99) and not used(Style.asleep))
    end)

end)
describe("Glass pieces", function()

    local GLASS = { "ORB", "PRISM", "BOOSTER" }

    -- The outline a piece is drawn with
    local function outline(objType, config)
        local shape
        local real = Glass.drawBody
        Glass.drawBody = function(sh, ...) shape = sh; return real(sh, ...) end
        record(); Pieces.draw(objType, config, 0, 0, 50)
        Glass.drawBody = real
        return shape.pts
    end
    -- How much of the outline lies along its furthest edge towards a face: long if flat
    local function flatness(pts, face)
        local dx, dy = Style.dir(face)
        local far = 0
        for i = 1, #pts, 2 do far = math.max(far, pts[i] * dx + pts[i + 1] * dy) end
        local lo, hi = 1, -1
        for i = 1, #pts, 2 do
            if pts[i] * dx + pts[i + 1] * dy > far - 0.006 then
                local across = pts[i] * dy - pts[i + 1] * dx
                lo, hi = math.min(lo, across), math.max(hi, across)
            end
        end
        return hi - lo
    end

    it("are flat exactly where light goes in, whichever way they are turned", function()
        local TURN = { N = "E", E = "S", S = "W", W = "N" }
        for _, objType in ipairs(GLASS) do
            local config = CONFIGS[objType]
            for _ = 1, 4 do
                local ins, outs = Pieces.ports(objType, config)
                local pts, isIn = outline(objType, config), {}
                for _, f in ipairs(ins) do
                    isIn[f] = true
                    assert(flatness(pts, f) > 0.2, objType .. " is not flat on its input " .. f)
                end
                for _, f in ipairs({ "N", "E", "S", "W" }) do
                    if not isIn[f] then assert(flatness(pts, f) < 0.15, objType .. " looks open on " .. f) end
                end
                for _, f in ipairs(outs) do
                    local dx, dy = Style.dir(f)
                    local far = 0
                    for i = 1, #pts, 2 do far = math.max(far, pts[i] * dx + pts[i + 1] * dy) end
                    assert(far > 0.46 and far < 0.515 and flatness(pts, f) < 0.04, objType .. " has no point on " .. f)
                end
                local turned = {}
                for k, v in pairs(config) do
                    if type(v) == "table" then
                        turned[k] = {}
                        for i, f in ipairs(v) do turned[k][i] = TURN[f] end
                    else turned[k] = TURN[v] end
                end
                config = turned
            end
        end
    end)

    it("a light narrows towards the one way it shines", function()
        for _, face in ipairs({ "N", "E", "S", "W" }) do
            local pts = outline("SOURCE", { color = "R", dir = face })
            local dx, dy = Style.dir(face)
            local ahead, behind = 0, 0          -- widest point in the front and back thirds
            for i = 1, #pts, 2 do
                local along, across = pts[i] * dx + pts[i + 1] * dy, math.abs(pts[i] * dy - pts[i + 1] * dx)
                if along > 0.18 then ahead = math.max(ahead, across)
                elseif along < -0.10 then behind = math.max(behind, across) end
            end
            assert(ahead > 0 and behind > ahead * 1.6, face .. " doesn't point: " .. ahead .. " to " .. behind)
        end
    end)

    it("a Boost has its neck on the side that dyes it, in every turn and mirror image, and no sign on it", function()
        local OPP = { N = "S", S = "N", E = "W", W = "E" }
        for _, exit in ipairs({ "N", "E", "S", "W" }) do
            for _, feed in ipairs({ "N", "E", "S", "W" }) do
                if feed ~= exit and feed ~= OPP[exit] then
                    local pts, far = outline("BOOSTER", { passFace = OPP[exit], exitFace = exit, feedFace = feed }), {}
                    for _, f in ipairs({ "N", "E", "S", "W" }) do
                        local dx, dy = Style.dir(f)
                        far[f] = 0
                        for i = 1, #pts, 2 do far[f] = math.max(far[f], pts[i] * dx + pts[i + 1] * dy) end
                    end
                    assert(far[feed] > 0.42 and far[OPP[exit]] < 0.28 and far[OPP[feed]] < 0.34, exit .. " fed from " .. feed)
                end
            end
        end
        assert.is_nil(Pieces.bolt)
    end)

    it("what a Boost turns away runs along its outside at the way in, in the color of that part alone", function()
        local config = CONFIGS.BOOSTER
        local function look(color, glass)
            local out = Solver.through("BOOSTER", config, { W = color }, glass)
            local stays, lose = nil, Pieces.lose
            Pieces.lose = function(_, face, _, beam) assert.equal("W", face); stays = Style.light(beam.r, beam.g, beam.b) end
            record()
            local ok, err = pcall(Pieces.draw, "BOOSTER", config, 0, 0, 1, { glass = glass, light = { into = { W = color }, out = out, flow = 0 } })
            Pieces.lose = lose
            assert(ok, err); assert.equal(log.push, log.pop)
            return stays
        end
        local red, green, white, yellow = { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 }, { r = 1 / 3, g = 1 / 3, b = 1 / 3 }, { r = 0.5, g = 0.5, b = 0 }
        assert.is_nil(look(red, red)); assert.is_nil(look(red, { r = 0, g = 0, b = 0 })); assert.is_nil(look(red, yellow))
        local light = Style.light
        assert.equal(light(1, 0, 0), look(red, green)); assert.equal(light(1, 0, 0), look(yellow, green)); assert.equal(light(0, 1, 0), look(yellow, red))
        assert.equal(light(0, 1, 1), look(white, red)); assert.equal(light(0, 0, 1), look(white, yellow))
    end)

    it("have shapes that are built once, not every frame", function()
        local built, real = 0, Glass.new
        for _, objType in ipairs(GLASS) do record(); Pieces.draw(objType, CONFIGS[objType], 0, 0, 50) end
        Glass.new = function(...) built = built + 1; return real(...) end
        for _ = 1, 3 do
            for _, objType in ipairs(GLASS) do Pieces.draw(objType, CONFIGS[objType], 0, 0, 50) end
        end
        Glass.new = real
        assert.equal(0, built)
    end)

end)
describe("Blocks", function()

    -- The joins each block is drawn with: "x,y" -> number
    local function joins(view)
        local out, real = {}, Pieces.draw
        Pieces.draw = function(objType, _, cx, cy, _, opts)
            if objType == "WALL" and opts.part == "body" then
                out[math.floor((cx - view.cam.x) / view.cam.cs) + 1 .. "," .. math.floor((cy - view.cam.y) / view.cam.cs) + 1] = opts.joins
            end
        end
        record(); Renderer.drawPieces(view)
        Pieces.draw = real
        return out
    end
    local function board(...)
        local view = newView()
        view.grid.holes = {}
        for _, c in ipairs({ ... }) do view.grid:place(c[1], c[2], { type = c[3] or "WALL", config = c[4] or { look = "steel" } }) end
        solve(view, 2)
        return view
    end

    it("side by side join into one wall, and nothing else does", function()
        local j = joins(board({ 5, 5 }, { 6, 5 }, { 5, 6 }, { 9, 9 }, { 10, 9, "MIRROR", CONFIGS.MIRROR }))
        assert.equal(2 + 4, j["5,5"]); assert.equal(8 + 64, j["6,5"]); assert.equal(1 + 16, j["5,6"])
        assert.equal(0, j["9,9"])
    end)

    it("come apart while one is lifted or bouncing", function()
        local view = board({ 5, 5 }, { 6, 5 })
        view.drag = { from = { x = 6, y = 5 }, type = "WALL", config = { look = "steel" }, x = 0, y = 0 }
        local j = joins(view)
        assert(j["5,5"] == 0 and j["6,5"] == 0, "lifted")
        view.drag = nil
        view.anims["6,5"] = { dx = 0, dy = 0, scale = 0.6, angle = 0 }
        assert.equal(0, joins(view)["5,5"])
        view.anims["6,5"].scale = 1
        assert.equal(2, joins(view)["5,5"])
    end)

    it("draw in every arrangement, lit or not, and while lifted out of the light", function()
        for mask = 0, 255 do
            record()
            Pieces.draw("WALL", { look = "steel" }, 0, 0, 50, { joins = mask })
            assert.equal(log.push, log.pop)
        end
        local view = board({ 5, 5 }, { 6, 5 }, { 3, 5, "SOURCE", CONFIGS.SOURCE })
        drawChecked(view)
        view.drag = { from = { x = 5, y = 5 }, type = "WALL", config = { look = "steel" }, x = 50, y = 50 }
        drawChecked(view)
    end)

    it("made of glass glow in the color of all the light hitting them, and join nothing", function()
        local GLASS = {}
        local view = board({ 5, 5, "WALL", GLASS }, { 6, 5 }, { 3, 5, "SOURCE", CONFIGS.SOURCE }, { 5, 3, "SOURCE", { color = "G", dir = "S" } })
        local shown = {}
        local real = Glass.drawFill
        Glass.drawFill = function(shape, s, tint, full) if full == 1 then shown[#shown + 1] = tint end; return real(shape, s, tint, full) end
        assert.equal(0, joins(view)["6,5"])
        shown = {}
        record(); Renderer.drawPieces(view)
        Glass.drawFill = real
        assert.equal(1, #shown)
        assert.equal(Style.light(1, 1, 0), shown[1])
        for face in pairs({ E = 1, S = 1 }) do assert(not view.beams["5,5," .. face], "it still stops light") end
    end)

    it("pass heat on to the block next door", function()
        local function heated(...)
            local view = board({ 5, 5 }, { 3, 5, "SOURCE", CONFIGS.SOURCE }, ...)
            local spots, real = {}, Pieces.draw
            Pieces.draw = function(objType, _, cx, _, _, opts)
                if objType == "WALL" and opts.part == "light" then spots[math.floor((cx - view.cam.x) / view.cam.cs) + 1] = opts.heat.n end
            end
            record(); Renderer.drawPieces(view)
            Pieces.draw = real
            return spots
        end
        assert.equal(1, heated({ 6, 5 })[6])
        assert.equal(0, heated({ 7, 5 })[7])
    end)

end)

describe("Pieces.ports matches the rules", function()

    it("light leaves through exactly the listed outputs", function()
        local lit = { r = 1, g = 1, b = 1 }
        for _, objType in ipairs({ "MIRROR", "ORB", "PRISM", "BOOSTER" }) do
            local ins, outs = Pieces.ports(objType, CONFIGS[objType])
            local inputs = {}
            for _, f in ipairs(ins) do inputs[f] = lit end
            local expected = Solver.through(objType, CONFIGS[objType], inputs)
            local n = 0
            for face in pairs(expected) do
                n = n + 1
                local listed = false
                for _, f in ipairs(outs) do if f == face then listed = true end end
                assert(listed, objType .. " emits from " .. face .. " but does not show it")
            end
            assert.equal(#outs, n)
        end
    end)

end)

describe("Targets", function()

    it("the arrow sits on the side light must come from, pointing in", function()
        for dir, v in pairs({ N = { 0, -1 }, E = { 1, 0 }, S = { 0, 1 }, W = { -1, 0 } }) do
            local view = newView()
            view.grid.holes[1].entryDir = dir
            record()
            Renderer.drawHoles(view)
            local tip = log.polys[#log.polys].pts   -- drawn last, after the recipe shapes
            local cx = view.cam.x + 8.5 * view.cam.cs
            local cy = view.cam.y + 4.5 * view.cam.cs
            local along = (tip[1] - cx) * v[1] + (tip[2] - cy) * v[2]
            local base = (tip[3] - cx) * v[1] + (tip[4] - cy) * v[2]
            assert(along < 0, dir .. ": arrow should be upstream of the target")
            assert(base < along, dir .. ": arrow should point at the target")
        end
    end)

end)

describe("Targets: the arrow", function()

    it("goes when light flows in, and stays while there is none", function()
        local real, arrows = Style.arrow, 0
        Style.arrow = function() arrows = arrows + 1 end
        local view = newView()
        record(); Renderer.drawHoles(view)
        local dark = arrows
        view.grid:place(7, 5, { type = "SOURCE", config = { color = "R", dir = "E" } })
        solve(view, 2); arrows = 0
        Renderer.drawHoles(view)
        Style.arrow = real
        assert.equal(1, dark); assert.equal(0, arrows)
        assert.equal(log.push, log.pop)
    end)

end)

describe("Renderer.draw states", function()

    it("a level shows its number and nothing to read", function()
        local Levels = require "game.level_book"
        for _, level in ipairs(Levels.LIST) do
            local view = newView()
            Levels.lay(level, view.grid); Levels.fill(level, view.grid)
            view.goals = Goals.new(view.grid.holes); view.known, view.solved = {}, {}
            view.level = { def = level, number = Levels.number(level), fixed = Levels.read(level).fixed,
                left = Levels.left(level, view.grid), asked = 0 }
            view.layout = Layout.compute(390, 766, view.grid.gridW, view.grid.gridH, { "MIRROR", "ORB" })
            view.cam.cellCentre = function(_, x, y) return x * 24, y * 24 end
            solve(view, 1.5); drawChecked(view)
            for _, s in ipairs(log.texts) do
                -- Icons aside, all there is: the number, how many pieces are left, "Hint", and "14s"
                assert(s:match("^%d+s?$") or s == "Hint" or s:byte() > 127 or s:match("^xe"), level.id .. " says " .. s)
            end
            assert(hasText(tostring(view.level.number)))
        end
    end)

    it("every piece on a solved board", function()
        local view = newView()
        local x = 1
        for _, objType in ipairs(Layout.TRAY_TYPES) do
            view.grid:place(x, 10, { type = objType, config = CONFIGS[objType] })
            x = x + 2
        end
        solve(view, 2)
        drawChecked(view)
    end)

    it("a lit target, then a second frame", function()
        local view = newView()
        view.grid:place(7, 5, { type = "SOURCE", config = { color = "R", dir = "E" } })
        solve(view, 2)
        Particles.clear()
        drawChecked(view)
        assert.equal(0, Particles.count())                   -- sparks mean solved
        drawChecked(view)
    end)

    it("a selected piece has its controls around it, wherever it is, and the tray stays", function()
        local at = {}
        for _, objType in ipairs(Layout.TRAY_TYPES) do
            for _, c in ipairs({ { 3, 3 }, { 1, 1 } }) do
                for _, calm in ipairs({ false, true }) do
                    local view = newView()
                    view.prefs = { calm = calm }
                    view.grid:place(c[1], c[2], { type = objType, config = CONFIGS[objType] })
                    view.selected, view.time = { x = c[1], y = c[2] }, 1
                    for _ = 1, 8 do drawChecked(view) end
                    local g = Layout.gripOf(view)
                    if g then
                        view.pressed = g.handles[1] and g.handles[1].id; drawChecked(view)
                        view.turn = { x = c[1], y = c[2], angle = 0.3, total = 0.3, way = 1, grip = g }; if g.cw then drawChecked(view) end
                        view.turn = nil
                        if g.handles[1] then view.adjust = { id = g.handles[1].id, grip = g }; drawChecked(view); if g.sides then view.adjust.id = nil; drawChecked(view) end; view.adjust = nil end
                    end
                    at[objType] = g and #g.handles or -1
                end
            end
        end
        assert.same({ SOURCE = 3, MIRROR = -1, ORB = 4, PRISM = 0, BOOSTER = 1, WALL = -1 }, at)
    end)

    -- A Prism in the middle with a Mirror beside it, a Light two squares away, one far away, and two rings
    local function crowd()
        local view = newView()
        view.grid.holes = { { x = 9, y = 10, entryDir = "S", target = { r = 0, g = 0, b = 1 } }, { x = 8, y = 7, entryDir = "N", target = { r = 1, g = 0, b = 0 } } }
        view.grid:place(8, 9, { type = "PRISM", config = CONFIGS.PRISM }); view.grid:place(9, 9, { type = "MIRROR", config = CONFIGS.MIRROR })
        view.grid:place(6, 9, { type = "SOURCE", config = { color = "R", dir = "E" } }); view.grid:place(2, 18, { type = "SOURCE", config = { color = "G", dir = "E" } })
        view.grid:place(9, 8, { type = "ORB", config = CONFIGS.ORB }); view.grid:place(9, 4, { type = "BOOSTER", config = CONFIGS.BOOSTER })
        solve(view, 2); view.prefs = {}
        return view
    end
    local Grip = require "game.grip"
    local function step(view, dt) view.time = view.time + dt; Renderer.update(view, dt) end

    it("the marks come with the corners, at full size from the first frame", function()
        for _, calm in ipairs({ false, true }) do
            local view = crowd(); view.prefs.calm = calm; step(view, 1 / 60)
            view.selected = { x = 9, y = 8 }
            local function marks(dt)
                step(view, dt); record()
                local scaled = false
                love.graphics.scale = function() scaled = true end
                Grip.draw(view)
                assert(not scaled); assert(#log.colors > 0)
                return log.colors[#log.colors][4]
            end
            assert(approx(marks(1 / 60), calm and 1 or 1 - (1 - 1 / 60 / 0.08) ^ 3))
            assert(approx(marks(0.04 - 1 / 60), calm and 1 or 0.875))
            assert.equal(1, marks(0.04))
        end
    end)

    it("what is around the selected piece steps back in 0.08 s, itself and what is far away doesn't, and comes back in 0.10 s", function()
        for _, calm in ipairs({ false, true }) do
            local view = crowd(); view.prefs.calm = calm; step(view, 0.02)
            for _, c in ipairs({ { 8, 9 }, { 9, 9 }, { 2, 18 } }) do assert.equal(1, Grip.dim(view, c[1], c[2])) end
            view.selected = { x = 8, y = 9 }; step(view, 1 / 60)
            local first = Grip.dim(view, 9, 9); assert(first < 0.75, "in the first frame it is " .. first)          -- most of it at once
            step(view, 0.035); if calm then assert(approx(Grip.dim(view, 9, 9), 0.28)) end; step(view, 0.03)
            assert(approx(Grip.dim(view, 9, 9), 0.28)); assert(approx(Grip.dim(view, 9, 10, true), 0.30)); assert.equal(1, Grip.dim(view, 8, 9)); assert.equal(1, Grip.dim(view, 2, 18))
            -- Softly back to normal within one more square
            local g, cs, last = Layout.gripOf(view), view.cam.cs, 0
            for d = 1, 6, 0.1 do
                local a = Grip.dim(view, 8 + d, 9); assert(a >= last - 1e-9); last = a
                if d * cs <= g.far then assert(approx(a, 0.28)) elseif d * cs >= g.far + 12 + cs then assert.equal(1, a) end
            end
            view.selected = nil; step(view, 1 / 60); assert(Grip.dim(view, 9, 9) > first - 0.35); step(view, 0.09); assert.equal(1, Grip.dim(view, 9, 9))
        end
    end)

    it("only the glass fades: beams, those inside of pieces too, and light in a ring are as bright as before", function()
        local view = crowd(); step(view, 0.02)
        local function look()
            local out, beam, through, body = {}, Style.beam, Style.beamThrough, Glass.drawBody
            local function note(what) local key = what; out[key] = out[key] or {}; table.insert(out[key], Style.faded()) end
            Style.beam = function(...) note("beam"); return beam(...) end; Style.beamThrough = function(...) note("beam"); return through(...) end
            Glass.drawBody = function(...) note("glass"); return body(...) end
            record(); Renderer.drawBeams(view); Renderer.drawHoles(view); Renderer.drawPieces(view)
            Style.beam, Style.beamThrough, Glass.drawBody = beam, through, body
            return out
        end
        local before = look(); view.selected = { x = 8, y = 9 }; step(view, 0.2); local after = look()
        assert.equal(#before.beam, #after.beam); assert(#after.beam > 10)
        for _, a in ipairs(after.beam) do assert.equal(1, a) end
        local least, most = 1, 0; for _, a in ipairs(after.glass) do least, most = math.min(least, a), math.max(most, a) end
        assert(least < 0.35 and most == 1)
        -- A ring without light fades, one that has it doesn't
        local function ring(lit)
            view.beams = lit and { ["9,10,S"] = { r = 0, g = 0, b = 1 } } or {}; record(); Renderer.drawHoles(view)
            local n = 0; for _, c in ipairs(log.colors) do if c[4] and c[4] > 0.85 then n = n + 1 end end; return n
        end
        view.grid.holes[2] = nil; assert.equal(0, ring(false)); assert(ring(true) >= 3)
    end)

    it("it glides from one selected piece to the next, and a new board starts without it", function()
        local view = crowd(); view.selected = { x = 8, y = 9 }; for _ = 1, 10 do step(view, 1 / 60) end
        assert.equal(1, Grip.dim(view, 8, 9)); local far = Grip.dim(view, 9, 4); assert.equal(1, far)
        view.selected = { x = 9, y = 4 }; local was, now = 1, Grip.dim(view, 9, 4)
        for _ = 1, 6 do
            step(view, 1 / 60)
            local a, b = Grip.dim(view, 8, 9), Grip.dim(view, 9, 4)
            assert(math.abs(a - was) < 0.75 and b >= 0.28); was, now = a, b
        end
        assert.equal(1, now); assert.equal(1, Grip.dim(view, 8, 9))                           -- out of its reach
        view.selected = { x = 9, y = 8 }; for _ = 1, 10 do step(view, 1 / 60) end; assert(approx(Grip.dim(view, 8, 9), 0.28))
        view.selected = { x = 8, y = 9 }; step(view, 0.01); local half = Grip.dim(view, 8, 9); assert(half > 0.28 and half < 1)
        view.selected = { x = 8, y = 9 }; step(view, 0.01); assert(Grip.dim(view, 8, 9) >= half)
        local other = newView(); step(other, 0.01); assert.equal(1, Grip.dim(other, 8, 9)); assert.equal(1, Grip.dim(view, 9, 9))
    end)

    it("a call in the middle of it, with no time or a lot of it before the next frame, leaves nothing half done", function()
        local view = crowd(); view.selected = { x = 8, y = 9 }; step(view, 0.02); local half = Grip.dim(view, 9, 9); assert(half > 0.28 and half < 1)
        step(view, 0); assert.equal(half, Grip.dim(view, 9, 9)); drawChecked(view)
        step(view, 30); assert(approx(Grip.dim(view, 9, 9), 0.28)); drawChecked(view)
        view.selected = { x = 9, y = 8 }; step(view, 0.02); view.selected = nil; step(view, 0); drawChecked(view); step(view, 30); assert.equal(1, Grip.dim(view, 9, 9))
        view.selected = { x = 8, y = 9 }; step(view, 0.02); view.grid.cells["8,9"] = nil; step(view, 30); drawChecked(view); assert.equal(1, Grip.dim(view, 9, 9))
    end)

    it("nothing steps back for a Mirror, a Block, a piece in hand, a hint or a level that is solved, or on a small board", function()
        local view = crowd()
        local function settled() for _ = 1, 12 do step(view, 1 / 60) end; return Grip.dim(view, 8, 9), Grip.dim(view, 9, 8) end
        view.selected = { x = 9, y = 9 }; assert.equal(1, (settled()))
        view.selected = { x = 9, y = 8 }; assert(settled() < 0.5)
        assert.equal(1, Grip.dim({ cam = view.cam, grid = view.grid }, 8, 9))                 -- the same board drawn by somebody else
        view.drag = { type = "ORB", config = CONFIGS.ORB, x = 100, y = 100, from = { x = 9, y = 8 } }; assert.equal(1, (settled())); view.drag = nil
        assert(settled() < 0.5)
        view.level = { fixed = {}, goal = { x = 3, y = 3 } }; assert.equal(1, (settled())); view.level.goal = nil; assert(settled() < 0.5)
        view.won = { quiet = true, t = 0 }; assert.equal(1, (settled())); view.won, view.level = nil, nil
    end)

    it("the lines of the board fade around it and nowhere else, and are all there", function()
        local view = crowd()
        local function lines()
            record(); local real, out = love.graphics.line, { long = 0, faint = 1 }
            love.graphics.line = function(x0, y0, x1, y1)
                out.long = out.long + math.abs(x1 - x0) + math.abs(y1 - y0); out.faint = math.min(out.faint, log.colors[#log.colors][4] / Style.grid[4])
                return real(x0, y0, x1, y1)
            end
            Renderer.drawBoard(view); love.graphics.line = real; return out
        end
        step(view, 0.02); local before = lines(); assert(approx(before.faint, 1))
        view.selected = { x = 8, y = 9 }; for _ = 1, 12 do step(view, 1 / 60) end
        local after = lines(); assert(approx(after.long, before.long, 0.01), after.long .. " " .. before.long); assert(approx(after.faint, 0.25, 0.001))
    end)

    it("a Boost has one mark at its bolt, and a seat on the other side only on the way there", function()
        for _, calm in ipairs({ false, true }) do
            local view = newView(); view.prefs = { calm = calm }
            view.grid:place(8, 10, { type = "BOOSTER", config = CONFIGS.BOOSTER }); view.selected = { x = 8, y = 10 }
            local marks, W, was = nil, require "game.widgets", nil
            was = W.marks
            W.marks = function(lines, ...) for _, l in ipairs(lines) do marks[#l] = (marks[#l] or 0) + 1 end; return was(lines, ...) end
            local function count() marks = {}; drawChecked(view); return marks end
            local ok, err = pcall(function()
                for _ = 1, 20 do count() end
                local g = Layout.gripOf(view)
                local rest = count()                      -- corners and the mark are lines of 3 points, the seat of 4
                local corners = 4
                assert.equal(corners + 1, rest[6]); assert.is_nil(rest[8])
                view.pressed = "bolt"; assert.equal(corners + 1, count()[6]); assert.is_nil(marks[8]); view.pressed = nil
                view.adjust = { id = "bolt", grip = g, at = g.mark / 2 }; assert.equal(1, count()[8]); assert.equal(corners + 1, marks[6])
                view.adjust.at = -g.mark; assert.is_nil(count()[8])
            end)
            W.marks = was
            assert(ok, err)
        end
    end)

    it("a mark that was used is a little nearer to its piece and settles in 0.08 s, the others stay, and none with reduced motion", function()
        local W = require "game.widgets"; local was = W.marks
        for _, case in ipairs({ { "ORB", "out_S", 0, -1 }, { "ORB", "out_W", 1, 0 }, { "BOOSTER", "bolt" }, { "SOURCE", "color_R" } }) do
            local kind, id = case[1], case[2]
            local view = newView(); view.prefs = {}; view.grid:place(8, 10, { type = kind, config = CONFIGS[kind] }); view.selected = { x = 8, y = 10 }
            for _ = 1, 20 do drawChecked(view) end
            local rects, rect = {}, love.graphics.rectangle
            local function look()
                local out = {}; rects = {}
                W.marks = function(lines, ...) for _, l in ipairs(lines) do out[#out + 1] = { l[1], l[2] } end; return was(lines, ...) end
                record(); love.graphics.rectangle = function(m, x, y, w, h) if m == "line" then rects[#rects + 1] = w end end
                Grip.draw(view); W.marks, love.graphics.rectangle = was, rect
                return out, rects[1]
            end
            local rest, frame = look()
            local function off(t)
                view.give = { x = 8, y = 10, id = id, t = view.time - t }
                local now, size = look(); local moved, most = 0, 0
                for i, m in ipairs(now) do local d = math.abs(m[1] - rest[i][1]) + math.abs(m[2] - rest[i][2]); if d > 1e-6 then moved, most = moved + 1, math.max(most, d) end end
                if frame then return size < frame - 1e-6 and 1 or 0, (frame - size) / 2 end
                return moved, most
            end
            local n, far = off(0); assert.equal(1, n); assert(far > 1 and far <= 3 + 1e-6, id .. " by " .. far)
            local _, later = off(0.03); assert(later > 0 and later < far * 0.5); assert.equal(0, (off(0.081)))
            view.give = { x = 7, y = 10, id = id, t = view.time }; local other = look(); if other[1] then assert(approx(other[1][2], rest[1][2])) end
            view.prefs = { calm = true }; assert.equal(0, (off(0)))
        end
    end)

    it("the square of a hint is wider and brighter as it comes and closes in within 0.16 s, and just stands there with reduced motion", function()
        for _, calm in ipairs({ false, true }) do
            local view = newView(); view.prefs = { calm = calm }
            local function dashes(t)
                view.level = { fixed = {}, goal = { x = 3, y = 3, type = "ORB", config = CONFIGS.ORB, spot = true, t = t and view.time - t } }
                record(); local line, left = love.graphics.line, math.huge
                love.graphics.line = function(x, ...) if type(x) == "number" then left = math.min(left, x) end; return line(x, ...) end
                Renderer.drawHints(view); love.graphics.line = line
                return log.colors[#log.colors][4], left
            end
            local _, first = dashes(0); local _, last = dashes(0.16)
            assert(approx(last - first, calm and 0 or 0.16 * view.cam.cs, 1e-6), last - first)
            assert(approx(dashes(0), calm and 0.78 or 0.95, 1e-6)); assert(approx(dashes(0.16), 0.78, 1e-6)); assert(approx(dashes(nil), 0.78, 1e-6))
            assert((dashes(0.03) > 0.79) == not calm)
        end
    end)

    it("while a color is dragged, the one under the finger is the bright one", function()
        for _, calm in ipairs({ false, true }) do
            local view = newView(); view.prefs = { calm = calm }
            view.grid:place(8, 10, { type = "SOURCE", config = { color = "B", dir = "E" } }); view.selected = { x = 8, y = 10 }
            for _ = 1, 20 do drawChecked(view) end
            view.adjust = { id = "color_R", color = "B", grip = Layout.gripOf(view) }        -- from red to blue
            for _ = 1, 20 do drawChecked(view) end
            local alpha, S = {}, require "game.style"
            local was = S.withAlpha
            S.withAlpha = function(a, fn) local n = #log.colors; was(a, fn); for i = n + 1, #log.colors do
                for _, ch in ipairs({ "R", "G", "B" }) do local c, s = log.colors[i], S[ch]
                    if c[1] == s[1] and c[2] == s[2] and c[3] == s[3] and a < 1 then alpha[ch] = a end end end end
            drawChecked(view); S.withAlpha = was
            assert.is_nil(alpha.B); assert(alpha.R and alpha.R < 0.5); assert(alpha.G and alpha.G < 0.5)
        end
    end)

    it("dots show where light will go from a piece in hand, in its color, only where no beam goes that way, and none without light", function()
        local view = newView(); view.grid.holes = {}
        local RED = { r = 1, g = 0, b = 0 }
        -- out: what will leave the square, { face = beam }; fades as light does
        local function dots(out, more)
            local f = { x = 5, y = 5, beams = {} }
            for face, b in pairs(out) do local dx, dy = Style.dir(face); for n = 0, 11 do
                local k = math.exp(-0.15 * n); f.beams[5 + n * dx .. "," .. 5 + n * dy .. "," .. face] = { r = b.r * k, g = b.g * k, b = b.b * k } end end
            for key, b in pairs(more or {}) do f.beams[key] = b end
            view.foreseen = f; view.drag = view.drag or { type = "ORB", config = {}, cell = { x = 5, y = 5 }, valid = true }
            record(); local n, was = 0, love.graphics.circle
            love.graphics.circle = function(...) n = n + 1; return was(...) end
            Renderer.drawGuides(view); love.graphics.circle = was
            return n
        end
        assert.equal(12, dots({ E = RED })); assert.equal(Style.light(1, 0, 0)[1], log.colors[1][1]); assert.equal(0, dots({}))
        assert.equal(12 + 8, dots({ E = RED, N = { r = 0, g = 0, b = 1 } }))                    -- as far as the edge
        for _, c in ipairs(log.colors) do assert(c[1] ~= Style.glyph[1], "no white without anything under it") end
        for i = 2, 6 do assert(log.colors[i][4] < log.colors[i - 1][4] or log.colors[i][1] ~= log.colors[i - 1][1]) end
        for x = 6, 16 do view.beams[x .. ",5,E"] = RED end; assert.equal(0, dots({ E = RED }))        -- the beam says so itself
        view.beams = {}; for x = 6, 16 do view.beams[x .. ",5,N"] = RED end
        assert.equal(12, dots({ E = RED })); assert.equal(Style.glyph[1], log.colors[1][1]); view.beams = {}          -- over one that crosses they are white
        -- Up to light that comes the other way, where both are as strong; a piece; or a ring
        local against = {}; for n = 1, 4 do against[5 + n .. ",5,W"] = { r = 0, g = math.exp(-0.15 * (4 - n)), b = 0 } end
        assert.equal(3, dots({ E = RED }, against))
        view.grid:place(8, 5, { type = "WALL", config = {} }); assert.equal(4, dots({ E = RED }))
        view.drag.from = { x = 8, y = 5 }; assert.equal(12, dots({ E = RED })); view.drag.from = nil; view.grid:remove(8, 5)          -- that is where it comes from
        view.grid.holes = { { x = 7, y = 5, entryDir = "E", target = RED } }; assert.equal(2, dots({ E = RED })); view.grid.holes = {}
        -- And only for a piece that can be let go of right there
        view.drag.valid = false; assert.equal(0, dots({ E = RED })); view.drag.valid = true; view.drag.cell = { x = 6, y = 5 }; assert.equal(0, dots({ E = RED }))
        view.drag.cell, view.drag.overTrash = { x = 5, y = 5 }, true; assert.equal(0, dots({ E = RED }))
    end)

    it("a piece that lies on the board has no dots: its light says it", function()
        local view = newView(); view.grid.holes = {}; view.grid:place(7, 5, { type = "SOURCE", config = CONFIGS.SOURCE }); view.grid:place(9, 5, { type = "MIRROR", config = CONFIGS.MIRROR })
        solve(view, 2); local real, n = Renderer.drawGuides, 0
        for _, x in ipairs({ 7, 9 }) do
            view.selected = { x = x, y = 5 }; record(); local was
            Renderer.drawGuides = function(v) was = love.graphics.circle; love.graphics.circle = function() n = n + 1 end; real(v); love.graphics.circle = was end
            Renderer.draw(view); Renderer.drawGuides = real; assert(was)
        end
        assert.equal(0, n)
    end)

    it("a tapped piece of the level shows its lock for a moment", function()
        local view = newView(); view.time = 1
        view.lockMark = { x = 3, y = 3, t = 1 }; drawChecked(view)
        local n = #log.texts; view.time = 3; drawChecked(view); assert.equal(n - 1, #log.texts)
    end)

    it("dragging: valid, invalid, over the dock, from the tray and from the board", function()
        for _, d in ipairs({
            { valid = true,  overTrash = false, from = { x = 3, y = 3 } },
            { valid = false, overTrash = false, from = { x = 3, y = 3 } },
            { valid = false, overTrash = true,  from = { x = 3, y = 3 } },
            { valid = true,  overTrash = false },
        }) do
            local view = newView()
            view.grid:place(3, 3, { type = "MIRROR", config = CONFIGS.MIRROR })
            view.selected = { x = 3, y = 3 }
            d.type, d.config, d.x, d.y = "MIRROR", CONFIGS.MIRROR, 100, 200
            if not d.overTrash then d.cell = { x = 4, y = 6 } end
            view.drag = d
            drawChecked(view)
            drawChecked(view)
        end
    end)

    it("a ring that takes in light swells once for every change of the player, and has a second ring around it only at the end", function()
        local function halos(view)
            local n, rad = 0, view.cam.cs * 0.38
            record()
            love.graphics.circle = function(mode, _, _, r) if mode == "line" and r > rad * 1.05 then n = n + 1 end end
            Renderer.drawHoles(view)
            return n
        end
        -- How far the light around it goes, in cells
        local function pool(view)
            local real, most = Style.glowSpot, 0
            Style.glowSpot = function(_, _, r) most = math.max(most, math.floor(r / view.cam.cs * 1e6 + 0.5) / 1e6) end
            record(); Renderer.drawHoles(view); Style.glowSpot = real
            return most
        end
        for _, calm in ipairs({ false, true }) do
            local view = newView()
            view.prefs = { calm = calm }
            drawChecked(view); assert.equal(0, pool(view))
            view.grid:place(7, 5, { type = "SOURCE", config = { color = "R", dir = "E" } })
            solve(view, 2); view.edits = 1
            -- While a piece is being turned or set it waits, as its note does
            for _, how in ipairs({ "turn", "adjust" }) do
                view[how] = { id = "out_N", at = 0, way = 1, angle = 0 }; record(); Renderer.update(view, 0.016); view.time = view.time + 0.05; assert.equal(0.95, pool(view)); view[how] = nil
            end
            drawChecked(view); local before = 0.95
            for _ = 1, 6 do view.time = view.time + 0.017; local now = pool(view); assert(calm and now == 0.95 or now > before); before = now; assert.equal(0, halos(view)) end
            view.time = view.time + 0.2; assert.equal(0.95, pool(view))
            -- A machine that lights it again says nothing new; the next change does
            local lit = view.beams
            for _ = 1, 3 do view.beams = {}; Renderer.update(view, 0.016); view.beams = lit; Renderer.update(view, 0.016); view.time = view.time + 0.05; assert.equal(0.95, pool(view)) end
            view.edits = 2; Renderer.update(view, 0.016); assert.equal(0.95, pool(view), "it stayed lit")
            view.beams = {}; Renderer.update(view, 0.016); view.beams = lit; Renderer.update(view, 0.016); view.time = view.time + 0.05; assert.equal(not calm, pool(view) > 1)
        end
        -- What counts one by one fills its part, and nothing else
        for _, more in ipairs({ { flashes = 3 }, { order = { { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 } } } }) do
            local view = newView(); for k, v in pairs(more) do view.grid.holes[1][k] = v end
            drawChecked(view); view.grid:place(7, 5, { type = "SOURCE", config = CONFIGS.SOURCE }); solve(view, 2); view.edits = 1; drawChecked(view); view.time = view.time + 0.05; assert.equal(0.95, pool(view))
        end
        -- What is lit when a board is opened is no news, and neither is that it is solved
        local again = newView(); again.grid:place(7, 5, { type = "SOURCE", config = { color = "R", dir = "E" } }); solve(again, 2)
        drawChecked(again); again.time = again.time + 0.05; assert.equal(0, halos(again))
        again.won = { quiet = true }; drawChecked(again); again.time = again.time + 0.05; assert.equal(0, halos(again))
        -- One with parts only once everything is solved and the light of the finale is there, dark or not, and not
        -- again with each beat after that
        for _, more in ipairs({ { flashes = 3 }, { order = { { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 } } } }) do
            local view = newView()
            for k, v in pairs(more) do view.grid.holes[1][k] = v end
            view.grid:place(7, 5, { type = "SOURCE", config = { color = "R", dir = "E" } }); solve(view, 2)
            local lit, score = view.beams, require("game.finale").compose(view.grid, nil, { x = 0, y = 0 })
            drawChecked(view); view.time = view.time + 0.1; assert.equal(0, halos(view))
            view.won = { t = view.time, score = score }; drawChecked(view); view.time = view.time + score.rings[1].t - 0.05; assert.equal(0, halos(view))
            view.time = view.time + 0.15; assert.equal(1, halos(view)); view.beams = {}; assert.equal(1, halos(view)); view.beams = lit
            view.time = view.time + 1; view.beams = {}; drawChecked(view); view.beams = lit; drawChecked(view); assert.equal(0, halos(view))
        end
    end)

    it("only a flashing ring that wants bright light shows how weak it is, and a bright one is drawn solid", function()
        for _, more in ipairs({ { flashes = 3 }, { flashes = 3, min = 2 }, { order = { { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 } } } }) do
            for _, I in ipairs({ 0.07, 4 }) do
                local view, inner = newView(), 0
                for k, v in pairs(more) do view.grid.holes[1][k] = v end
                view.beams = { ["9,5,E"] = { r = I, g = 0, b = 0 } }
                record(); love.graphics.arc = function(_, _, _, _, r) if r < view.cam.cs * 0.3 then inner = inner + 1 end end
                Renderer.drawHoles(view); assert.equal(I < 1 and more.min and 1 or 0, inner)
            end
        end
        local view, width = newView(), 0
        view.grid.holes[1].min = 2
        record(); love.graphics.setLineWidth = function(w) width = w end
        love.graphics.arc = function() if width > view.cam.cs * 0.1 then assert.equal(1, log.colors[#log.colors][4]) end end
        Renderer.drawHoles(view)
    end)

    it("a square that refuses a tap gets amber corners for a moment, with reduced motion too", function()
        for _, calm in ipairs({ false, true }) do
            local function amber(t)
                local view = newView(); view.prefs, view.refused = { calm = calm }, { x = 4, y = 6, t = view.time - t }
                drawChecked(view)
                for _, c in ipairs(log.colors) do if c[1] == Style.warn[1] and c[2] == Style.warn[2] then return c[4] end end
                return 0
            end
            assert(amber(0.01) > 0.8 and amber(0.2) > 0 and amber(0.26) == 0 and amber(-0.1) == 0)
            assert((amber(0.2) == amber(0.01)) == calm)
        end
    end)

    it("a piece on its way home goes over all the others, a steel block too", function()
        local view, real, order = newView(), Pieces.draw, nil
        for x = 2, 9 do view.grid:place(x, 3, { type = "WALL", config = { look = "steel" } }) end
        view.grid:place(5, 6, { type = "ORB", config = CONFIGS.ORB })
        view.anims["5,3"] = { dx = 0.5, dy = 1, scale = 1, angle = 0 }
        Pieces.draw = function(_, _, x, y, _, o) order[#order + 1] = { x = x, y = y, part = o.part } end
        order = {}; Renderer.drawPieces(view)
        assert.equal(17, #order)                                          -- nothing twice, nothing left out
        for i, part in ipairs({ "body", "light" }) do
            assert.equal(part, order[15 + i].part); assert(approx(order[15 + i].x, 5 * 24, 0.01), "at " .. order[15 + i].x)
        end
        view.prefs = { calm = true }; order = {}; Renderer.drawPieces(view); assert.equal(17, #order)
        Pieces.draw = real
    end)

    it("still draws when fonts and images are unavailable", function()
        -- Fonts are cached per module, so load a fresh copy of the visuals
        local names = { "style", "pieces", "ui", "renderer" }
        local saved = {}
        for _, n in ipairs(names) do
            saved[n] = package.loaded["game." .. n]
            package.loaded["game." .. n] = nil
        end
        record()
        love.graphics.newFont = function() error("no fonts") end
        local ok, err = pcall(function() require("game.renderer").draw(newView()) end)
        for _, n in ipairs(names) do package.loaded["game." .. n] = saved[n] end
        assert(ok, err)
        assert.equal(log.push, log.pop)
    end)

end)

describe("Feel: what is only there to feel good", function()

    -- With all of it, none of it, and with reduced motion
    local function modes(fn)
        fn({ effects = 1 }, 1); fn({ effects = 0.55 }, 0.55); fn({ effects = 0 }, 0); fn({ effects = 1, calm = true }, 0)
    end

    it("a piece that found no square flies back into the tray, in the sandbox too", function()
        modes(function(prefs, k)
            local view, real, seen = newView(), Pieces.draw, nil
            view.prefs, view.gone = prefs, { type = "MIRROR", config = CONFIGS.MIRROR, x = 90, y = 300, t = view.time, back = true }
            Pieces.draw = function(_, _, x, y) seen = { x = x, y = y } end
            local slot; for _, r in ipairs(view.layout.tray) do if r.type == "MIRROR" then slot = r end end
            local last = 299
            for i = 0, 7 do
                seen = nil; Renderer.drawHeld(view)
                if k == 0 or i == 7 then assert.is_nil(seen)
                else assert(seen.y > last and seen.y <= slot.y + slot.h / 2); last = seen.y end
                view.time = view.time + 0.0145
            end
            Pieces.draw = real
            if k > 0 then assert(last > slot.y + slot.h / 2 - 12) end
        end)
    end)

    it("a removed piece falls into the bin, and then the tray is there again", function()
        local W = require "game.widgets"
        modes(function(prefs, k)
            local view, real, can, seen, bins, tray = newView(), Pieces.draw, W.can, nil, 0, 0
            view.prefs, view.gone = prefs, { type = "MIRROR", config = CONFIGS.MIRROR, x = 90, y = 660, t = view.time }
            Pieces.draw = function(_, _, x, y, _, o) if o and o.scale then seen = { x = x, y = y, scale = o.scale, alpha = o.alpha } else tray = tray + 1 end end
            W.can = function(x, y, c, open, size, ...) if size then bins = bins + 1 end return can(x, y, c, open, size, ...) end
            local bx, by = Layout.bin(view.layout); local last = { x = 89, y = 659, scale = 0.59 }
            local ok, err = pcall(function()
                for i = 0, 12 do
                    seen, bins, tray = nil, 0, 0; drawChecked(view)
                    if k == 0 or i >= 11 then assert.is_nil(seen); assert.equal(0, bins); assert(tray >= 6)
                    elseif i >= 6 then assert.is_nil(seen); assert.equal(1, bins)
                    else
                        assert(seen.x > last.x and seen.y >= last.y and seen.scale < last.scale, "frame " .. i); assert(seen.x <= bx and seen.y <= by + 5)
                        assert.equal(1, bins); last = seen
                    end
                    view.time = view.time + 1 / 60
                end
            end)
            Pieces.draw, W.can = real, can; assert(ok, err)
        end)
    end)

    it("the bar is a bin as soon as a piece of the board is in the hand, and only then; it opens under it", function()
        local W = require "game.widgets"
        local real, open = W.can, nil
        W.can = function(x, y, c, o, size) if size then open = o end return real(x, y, c, o, size) end
        local function look(view) open = nil; drawChecked(view); return open end
        local ok, err = pcall(function()
            for _, level in ipairs({ false, true }) do
                local view = newView(); view.prefs, view.solved, view.goals = { effects = 1 }, {}, Goals.new({})
                if level then
                    view.level = { def = require("game.level_book").LIST[2], number = 2, fixed = {}, left = { MIRROR = 1 }, asked = 0 }
                    view.layout = Layout.compute(390, 766, 7, 9, { "MIRROR" })
                end
                assert.is_nil(look(view))
                local d = { type = "MIRROR", config = CONFIGS.MIRROR, from = { x = 1, y = 1 }, x = 200, y = 400 }
                view.drag = d; assert.equal(0, look(view), "in the first frame, closed")
                d.overTrash = true; local first = look(view); assert(first > 0 and first < 1); for _ = 1, 6 do look(view) end; assert.equal(1, look(view))
                d.overTrash = false; assert(look(view) < 1); for _ = 1, 6 do look(view) end; assert.equal(0, look(view))
                view.prefs.calm, d.overTrash = true, true; assert.equal(1, look(view))                  -- at once
                view.drag = nil; assert.is_nil(look(view)); assert.is_nil(view.bin)
                view.drag = { type = "MIRROR", config = CONFIGS.MIRROR, x = 200, y = 700 }; assert.is_nil(look(view), "one from the tray goes back there")
            end
        end)
        W.can = real; assert(ok, err)
    end)

    it("the two arrows of the reset are the same when they are turned by half, each with foot and tip on the circle", function()
        record(); local W, real, heads = require "game.widgets", love.graphics.polygon, {}
        love.graphics.polygon = function(_, ...) heads[#heads + 1] = { ... } end
        W.reload(0, 0, Style.white); love.graphics.polygon = real
        assert.equal(2, #heads); for i = 1, 6 do assert(approx(heads[1][i], -heads[2][i], 1e-9)) end
        local h = heads[1]; local bx, by = (h[3] + h[5]) / 2, (h[4] + h[6]) / 2
        assert(approx(math.sqrt(h[1] ^ 2 + h[2] ^ 2), math.sqrt(bx ^ 2 + by ^ 2), 1e-9))
    end)

    it("a new mix comes out in its own color where light leaves the glass, and of a Prism only the colors that are there", function()
        local function glows(prefs, kind, config, colors, t)
            local view, real, seen = newView(), Style.glowDot, {}
            view.prefs, view.grid.holes = prefs, {}
            view.grid:place(5, 5, { type = kind, config = config })
            for i, c in ipairs(colors) do view.grid:place(({ 3, 5 })[i], ({ 5, 8 })[i], { type = "SOURCE", config = { color = c, dir = ({ "E", "N" })[i] } }) end
            solve(view, 2); view.mixes = { t = view.time - t, ["5,5"] = true }
            record()
            local beams = Renderer.drawBeams                          -- all of it comes before the beams
            Style.glowDot = function(x, y, r, c, a) seen[#seen + 1] = { x = x, y = y, r = r, c = c, a = a } end
            Renderer.drawBeams = function() Style.glowDot = real end
            Renderer.draw(view); Renderer.drawBeams, Style.glowDot = beams, real
            return seen
        end
        modes(function(prefs, k)
            local yellow = glows(prefs, "ORB", { outputs = { "E", "N" } }, { "R", "G" }, 0.02)
            assert.equal(k > 0 and 2 or 0, #yellow)
            local red = glows(prefs, "PRISM", CONFIGS.PRISM, { "R" }, 0.02)
            assert.equal(k > 0 and 1 or 0, #red)
            assert.equal(0, #glows(prefs, "ORB", { outputs = { "E" } }, { "R" }, 0.17)); assert.equal(0, #glows(prefs, "ORB", { outputs = { "E" } }, {}, 0.02))
            if k == 0 then return end
            for _, g in ipairs(yellow) do assert(g.c[1] > 0.9 and g.c[2] > 0.8 and g.c[3] < 0.3 and g.a <= k) end
            local view = newView(); local x, y = view.cam.x + 4.5 * view.cam.cs, view.cam.y + 4.5 * view.cam.cs
            table.sort(yellow, function(a, b) return a.x < b.x end)
            assert(approx(yellow[1].x, x) and yellow[1].y < y - 6 and yellow[2].x > x + 6 and approx(yellow[2].y, y), "at both points, not in the middle")
            assert.equal(red[1].c, Style.light(1, 0, 0)); assert(approx(red[1].x, x) and red[1].y < y - 6, "at the point red leaves by")
        end)
    end)

    it("light never just ends: on every side of a piece it goes in or spreads along the glass", function()
        local real, lost = Pieces.lose, nil
        Pieces.lose = function(_, face, _, beam) lost[#lost + 1] = face .. (beam.b > 0 and "B" or "") end
        local ok, err = pcall(function()
            local AT = { N = { 5, 2, "S" }, E = { 8, 5, "W" }, S = { 5, 8, "N" }, W = { 2, 5, "E" } }
            local OUT = { SOURCE = { E = "beam" }, ORB = { N = true, E = true }, PRISM = { N = true, E = true, S = true }, BOOSTER = { E = true, S = true }, MIRROR = {}, WALL = {} }
            for kind, out in pairs(OUT) do for face, p in pairs(AT) do
                local view = newView(); view.grid.holes = {}
                view.grid:place(5, 5, { type = kind, config = CONFIGS[kind] })
                view.grid:place(p[1], p[2], { type = "SOURCE", config = { color = "B", dir = p[3] } })
                solve(view, 1.5); lost = {}; drawChecked(view)
                local want = kind == "SOURCE" and face ~= "E" or kind ~= "SOURCE" and out[face]     -- against its own beam it sprays
                assert.equal(want and face .. "B" or "", table.concat(lost), kind)
            end end
            -- A ring: its own light goes in, any other spreads along it. What gets the cross does most of all
            for _, from in ipairs({ "N", "E", "S" }) do for _, own in ipairs({ true, false }) do
                local view, p = newView(), ({ N = { 9, 2, "S" }, E = { 12, 5, "W" }, S = { 9, 8, "N" } })[from]
                if own then view.grid:place(7, 5, { type = "SOURCE", config = CONFIGS.SOURCE }) end
                view.grid:place(p[1], p[2], { type = "SOURCE", config = { color = "B", dir = p[3] } })
                solve(view, 1.5); lost = {}; drawChecked(view); assert.equal((from .. "B"):rep(own and 1 or 3), table.concat(lost))
            end end
        end)
        Pieces.lose = real
        assert(ok, err)
    end)

    it("a new way runs along the beam as far as it goes, never past what stops it, and gives way to a new mix", function()
        local function run(change, t, prefs)
            local view = newView(); view.grid.holes, view.prefs = {}, prefs
            view.grid:place(3, 9, { type = "SOURCE", config = { color = "R", dir = "E" } }); view.grid:place(6, 9, { type = "MIRROR", config = { orient = "NW" } })
            if change then change(view) end
            solve(view, 2); view.time = 5; view.flick = { x = 6, y = 9, t = 5 - t, exits = { N = view.beams["6,9,N"] } }
            record(); Renderer.update(view, 0); local real, top, n, beams = Style.glowLine, 0, 0, Renderer.drawBeams
            Style.glowLine = function(x1, y1, x2, y2, _, c) n = n + 1; assert.equal(c, Style.light(1, 0, 0)); top = math.max(top, 8.5 - (math.min(y1, y2) - view.cam.y) / view.cam.cs) end
            Renderer.drawBeams = function() Style.glowLine = real end
            Renderer.draw(view); Style.glowLine, Renderer.drawBeams = real, beams
            return n > 0 and top or 0
        end
        local last = 0
        for i = 0, 15 do local top = run(nil, i / 100); assert((top > last or top == 4.5) and top <= 4.5 + 1e-9, top); last = top end
        assert(last > 4.4); assert.equal(0, run(nil, 0.17))
        local function put(y, kind, config) return function(view) view.grid:place(6, y, { type = kind, config = config or {} }) end end
        assert(run(put(6, "WALL"), 0.15) <= 2.54); assert.equal(0, run(put(8, "WALL"), 0.05), "right next to it")
        local met = run(put(3, "SOURCE", { color = "B", dir = "S" }), 0.15); assert(met > 1.2 and met < 1.7, "over light that comes the other way: " .. met)
        assert(run(function(view) view.grid.holes = { { x = 6, y = 7, entryDir = "N", target = { r = 1, g = 0, b = 0 } } } end, 0.15) <= 1.54)
        assert.equal(0, run(function(view) view.mixes = { t = 0 } end, 0.05)); assert.equal(0, run(nil, 0.05, { calm = true }))
    end)

    it("a ring says why not: from the wrong side, of another color, or too weak, and has one cross at most", function()
        local function look(beam, dir, more, goals)
            local view, seen, real = newView(), { lost = 0, pools = {}, ends = nil, crosses = 0 }, { Pieces.lose, Style.glowSpot, Style.beamThrough }
            for k, v in pairs(more or {}) do view.grid.holes[1][k] = v end
            view.beams = { ["9,5," .. dir] = beam }; view.goals = goals or view.goals
            record(); local line = love.graphics.line
            Pieces.lose = function(_, _, _, b) assert.equal(beam, b); seen.lost = seen.lost + 1 end
            Style.glowSpot = function(_, _, _, c) seen.pools[#seen.pools + 1] = c end
            Style.beamThrough = function(_, _, _, t1) seen.ends = t1 end
            love.graphics.line = function(...) if log.colors[#log.colors][1] == Style.warn[1] and log.colors[#log.colors][3] == Style.warn[3] then seen.crosses = seen.crosses + 0.5 end; return line(...) end
            Renderer.drawHoles(view); Pieces.lose, Style.glowSpot, Style.beamThrough = real[1], real[2], real[3]
            return seen
        end
        local side = look({ r = 1, g = 0, b = 0 }, "S"); assert(side.lost > 0 and #side.pools == 0 and not side.ends); assert.equal(1, side.crosses)
        local color = look({ r = 0, g = 1, b = 0 }, "E"); assert(color.lost == 0 and not color.ends); assert.equal(Style.light(0, 1, 0), color.pools[1]); assert.equal(1, color.crosses)
        local weak = look({ r = 1, g = 0, b = 0 }, "E", { min = 2 }); assert(weak.lost == 0 and #weak.pools == 0 and weak.ends < 0); assert.equal(0, weak.crosses)
        local enough = look({ r = 2, g = 0, b = 0 }, "E", { min = 2 }); assert(enough.lost == 0 and #enough.pools > 0 and enough.ends > 0.2); assert.equal(0, enough.crosses)
        assert(look({ r = 0, g = 0.5, b = 0 }, "E", { passing = true }).ends > 0.2, "only passing")
        -- One that wants beats: another color is wrong until it has them all, and from then on it is only what comes in between
        local function counted(n) return { times = setmetatable({}, { __index = function() return {} end }), count = function() return n end, satisfied = function(_, ring) return n >= ring.flashes end } end
        assert.equal(1, look({ r = 0, g = 1, b = 0 }, "E", { flashes = 2 }, counted(1)).crosses)
        assert.equal(0, look({ r = 0, g = 1, b = 0 }, "E", { flashes = 2 }, counted(2)).crosses)
        assert.equal(1, look({ r = 0, g = 1, b = 0 }, "S", { flashes = 2 }, counted(2)).crosses)
    end)

    it("where the light of the room is on, the glow of a beam is only its own edge, and what runs into another one stays on its side", function()
        local Light, wide = require "game.light", {}
        local shows, line, dot = Light.shows, Style.glowLine, Style.glowDot
        for _, on in ipairs({ false, true }) do
            local view, w = newView(), { most = 0, over = 0 }
            view.grid.holes = {}
            view.grid:place(3, 9, { type = "SOURCE", config = { color = "R", dir = "E" } }); view.grid:place(10, 9, { type = "SOURCE", config = { color = "G", dir = "W" } })
            solve(view, 2); record()
            local met = view.cam.x + 6 * view.cam.cs
            Light.shows = function() return on end
            Style.glowLine = function(x1, _, x2, _, width) w.most = math.max(w.most, width / view.cam.cs) end
            Style.glowDot = function(x, _, r, c) if c == Style.light(1, 0, 0) then w.over = math.max(w.over, (x + r - met) / view.cam.cs) end end
            Renderer.drawBeams(view)
            Light.shows, Style.glowLine, Style.glowDot = shows, line, dot
            wide[on] = w
        end
        assert(wide[false].most > 1.1 and wide[true].most < 0.9 and wide[true].most > 0.5, wide[false].most .. " and " .. wide[true].most)
        assert(wide[false].over > 0.5 and wide[true].over < 0.3, wide[false].over .. " and " .. wide[true].over)
    end)

    it("a ring that wants beats is lit in the middle only by one, for as long as it lasts: light that stays lies at its gate", function()
        local Energy, Light = require "game.energy", require "game.light"
        local ring = { x = 6, y = 4, entryDir = "E", target = { r = 1, g = 0, b = 0 }, flashes = 3 }
        local view = newView(); view.grid.holes = { ring }; view.grid.cells = {}
        view.grid:place(2, 4, { type = "SOURCE", config = { color = "R", dir = "E" } })
        solve(view, 1.5); view.goals = Goals.new(view.grid.holes); view.machine = Solver.compile(view.grid:toLayout())
        local ON, OFF = view.beams, {}
        local Glass = require "game.glass"
        local pool, through, middle, ends = Glass.ringPool, Style.beamThrough, 0, nil
        local cx = view.cam.x + 5.5 * view.cam.cs
        local function look(beams, seconds)
            for _ = 1, math.max(1, math.floor(seconds * 60 + 0.5)) do
                view.beams = beams; view.goals:update(beams, 1 / 60)
                middle, ends = 0, nil
                Glass.ringPool = function(x, _, _, _, _, _, a) if approx(x, cx, 0.01) then middle = math.max(middle, a) end end
                Style.beamThrough = function(_, _, _, t1) ends = t1 end
                record(); Renderer.drawHoles(view)
                Glass.ringPool, Style.beamThrough = pool, through
            end
            return middle, ends, ring.heart
        end
        local function motes()
            for _, w in ipairs(Energy.waysOf(view.machine, view.grid)) do if w.kind == Energy.KINDS.HEART then w.beam = ON["6,4,E"]; return Energy.look(w, nil, ON) ~= nil end end
        end
        local function room() local m = { lights = {}, neutral = {}, pass = 0 }; view.beams = ON; Light.collect(m, view); return m.lights["6,4"] ~= nil end
        local a, t = look(ON, 1); assert(a == 0 and t <= -0.10, "as the board comes: " .. a); assert.is_false(motes()); assert.is_false(room())
        look(OFF, 0.5)
        a, t = look(ON, 0.02); assert(a > 0.9 and t > 0.2, "in the first picture of a beat: " .. a); assert.is_true(motes()); assert.is_true(room()); assert.equal(1, view.goals:count(ring))
        a = look(ON, 2.6); assert(a > 0.9, "the longest beat there is")
        a, t = look(ON, 1); assert(a == 0 and t <= -0.10, "it stays: " .. a)
        look(OFF, 0.5); look(ON, 0.3); view.goals:reset()                              -- the player changes something while it is lit
        a = look(ON, 0.5); assert.equal(0, a)
        for _ = 1, 3 do look(OFF, 0.5); a = look(ON, 0.5); assert(a > 0.9) end
        a = look(ON, 5); assert(a > 0.9, "it has all it wants")
        -- Colors that take turns: another one is a beat as well
        ring.order = { { r = 1, g = 0, b = 0 }, { r = 0, g = 0, b = 1 }, { r = 1, g = 0, b = 0 }, { r = 0, g = 0, b = 1 } }; ring.flashes = 4
        view.goals = Goals.new(view.grid.holes)
        a = look(ON, 0.5); assert.equal(0, a)
        a = look({ ["6,4,E"] = { r = 0, g = 0, b = 1 } }, 0.1); assert(a > 0.9, "blue after red")
        -- A ring that wants nothing but light has it at once, and for good
        ring.order, ring.flashes, ring.heart, ring.target = nil, nil, nil, { r = 1, g = 0, b = 0 }; view.goals = Goals.new(view.grid.holes)
        a = look(ON, 4); assert(a > 0.9)
    end)

    it("in a ring that counts the pool stays clear of the arcs that say how many are missing", function()
        local Glass, view = require "game.glass", newView()
        local ring, pool, size = view.grid.holes[1], Glass.ringPool, nil
        ring.target = { r = 1, g = 0, b = 0 }; view.beams = { [ring.x .. "," .. ring.y .. "," .. ring.entryDir] = { r = 1, g = 0, b = 0 } }
        Glass.ringPool = function(_, _, _, _, _, _, _, _, _, k) size = 0.33 * (k or 1) end
        local function look(more) for _, k in ipairs({ "order", "flashes", "heart" }) do ring[k] = more[k] end; size = nil; record(); Renderer.drawHoles(view); return size end
        local ok, err = pcall(function()
            local thin = 0.38 - 0.052 / 2                                          -- where they begin
            assert(look({}) > 0.32); assert(look({ flashes = 3, heart = 1 }) < thin - 0.04); assert(look({ order = { ring.target, { r = 0, g = 1, b = 0 } } }) < thin - 0.04)
            assert.is_nil(look({ flashes = 3, heart = 0 }))
        end)
        Glass.ringPool = pool; assert(ok, err)
    end)

    it("with shapes on, every part of a ring with an order shows the shape of its own color", function()
        local view, real, seen = newView(), Style.symbol, {}
        view.grid.holes[1].order = { { r = 1, g = 0, b = 0 }, { r = 0, g = 0, b = 1 }, { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 } }
        view.prefs = { shapes = true }
        local ring = view.grid.holes[1]
        local cx, cy, rad = view.cam.x + (ring.x - 0.5) * view.cam.cs, view.cam.y + (ring.y - 0.5) * view.cam.cs, 0.38 * view.cam.cs
        Style.symbol = function(ch, x, y) if approx(math.sqrt((x - cx) ^ 2 + (y - cy) ^ 2), rad, 0.01) then seen[#seen + 1] = ch end end
        record(); Renderer.drawHoles(view)
        assert.equal("RRBBRRGG", table.concat(seen))                      -- each with its dark edge
        view.prefs.shapes, seen = false, {}; Renderer.drawHoles(view); Style.symbol = real
        assert.equal(0, #seen)
    end)

    it("nothing on a board breathes: only beams move", function()
        local view = newView()
        for _, p in ipairs({ { 7, 5, "SOURCE" }, { 3, 9, "SOURCE" }, { 5, 9, "BOOSTER" }, { 5, 7, "SOURCE", { color = "G", dir = "S" } }, { 8, 9, "PRISM" },
            { 11, 9, "WALL" }, { 8, 12, "ORB" }, { 5, 12, "SOURCE" } }) do view.grid:place(p[1], p[2], { type = p[3], config = p[4] or CONFIGS[p[3]] }) end
        solve(view, 2)
        for _, c in pairs(view.grid.cells) do if c.glass then c.glass.r = 0.9 end end
        local names, real = { "glowSpot", "glowDot", "core", "pool" }, {}
        local Glass = require "game.glass"
        local body, fill = Glass.drawBody, Glass.drawFill
        for _, n in ipairs(names) do real[n] = Style[n] end
        local function look(time)
            local seen = {}
            for _, n in ipairs(names) do Style[n] = function(x, y, r, _, a) seen[#seen + 1] = ("%s %.3f %.3f %.3f %.4f"):format(n, x, y, r, a) end end
            Glass.drawBody = function(_, s, c, lit) seen[#seen + 1] = ("body %.3f %.3f %.3f %.3f %.4f"):format(s, c[1], c[2], c[3], lit or 0) end
            Glass.drawFill = function(_, s, c, full, _, pours) seen[#seen + 1] = ("pool %.3f %.3f %.3f %.3f %.4f "):format(s, c[1], c[2], c[3], full) .. table.concat(pours, ",") end
            view.time = time; record(); Renderer.drawHoles(view); Renderer.drawPieces(view)
            Glass.drawBody, Glass.drawFill = body, fill
            for _, n in ipairs(names) do Style[n] = real[n] end
            table.sort(seen); return table.concat(seen, "\n")
        end
        local first = look(3); assert(first:find("pool") and first:find("body") and first:find("glowSpot"))
        for i = 1, 9 do assert.equal(first, look(3 + i * 0.137)) end
    end)

    it("the arrow of a ring that waits and the square of a hint lie still", function()
        local view = newView(); view.level = { goal = { x = 3, y = 3, type = "MIRROR", config = CONFIGS.MIRROR } }
        local function look(time)
            view.time = time; record(); local seen = {}
            love.graphics.polygon = function(_, ...) seen[#seen + 1] = table.concat({ ... }, " ") end
            love.graphics.setColor = function(r, g, b, a) seen[#seen + 1] = ("%s %s %s %s"):format(tostring(r), tostring(g), tostring(b), tostring(a)) end
            Renderer.drawHoles(view); Renderer.drawHints(view); return table.concat(seen, "\n")
        end
        local first = look(3); assert(#first > 100)
        for i = 1, 9 do assert.equal(first, look(3 + i * 0.137)) end
    end)

    it("light on the outside of a source stays the same for as long as it lasts", function()
        -- With meshes, which the crescent is made of, so with a fresh copy of the pieces
        local names, saved = { "pieces", "renderer" }, {}
        for _, n in ipairs(names) do saved[n] = package.loaded["game." .. n]; package.loaded["game." .. n] = nil end
        local ok, err = pcall(function()
            record()
            love.graphics.newMesh = function(v) return { corners = v, setVertexMap = function() end } end
            local Renderer, blue = require "game.renderer", Style.light(0, 0, 1)
            modes(function(prefs)
                local view = newView(); view.prefs, view.grid.holes = prefs, {}
                view.grid:place(5, 5, { type = "SOURCE", config = { color = "R", dir = "E" } })
                local function alphas()
                    Renderer.update(view, 1 / 60)
                    local out, color = {}, nil
                    love.graphics.setColor = function(r, g, b, a) color = { r, g, b, a } end
                    love.graphics.draw = function(mesh) if mesh.corners and color[1] == blue[1] and color[3] == blue[3] then out[#out + 1] = color[4] end end
                    Renderer.drawPieces(view); return out
                end
                local n = 1
                assert.equal(0, #alphas())
                view.grid:place(5, 2, { type = "SOURCE", config = { color = "B", dir = "S" } }); solve(view, 1.5)
                local first = alphas(); assert.equal(n, #first)
                view.time = view.time + 1; assert(first[1] > 0.3 and approx(alphas()[1], first[1]))
                view.time = view.time + 9; assert.equal(n, #alphas())
                view.grid:get(5, 5).config.dir = "N"; solve(view, 1.5); assert.equal(0, #alphas())     -- into its point: as ever
                view.grid:get(5, 5).config.dir = "W"; solve(view, 1.5); assert.equal(n, #alphas())
                view.beams = {}; assert.equal(0, #alphas())
            end)
        end)
        love.graphics.newMesh = nil
        for _, n in ipairs(names) do package.loaded["game." .. n] = saved[n] end
        assert(ok, err)
    end)

    it("the stream is still entering the lens for the first 133 ms of its fill", function()
        local Finale, View = require "game.finale", require "game.finale_view"
        local view, dot, pool = newView(), Style.glowDot, Style.pool
        view.solved, view.level = {}, { def = require("game.level_book").LIST[1], number = 1 }
        view.layout = Layout.compute(390, 766, 7, 9, { "MIRROR" })
        local score = Finale.compose(view.grid)
        view.won = { t = 0, score = score }
        local front, fill
        Style.glowDot = function(x, _, radius) if radius == 18 then front = x end end
        Style.pool = function(_, _, _, _, a) fill = a / 0.9 end
        local function frame(age)
            view.time, front, fill = score.length + age, nil, 0
            record(); View.update(view, 1 / 60); View.drawWay(view)
        end
        local ok, err = pcall(function()
            local r = view.layout.next
            local endX = r.x + r.w / 2 - View.RADIUS * 0.80
            frame(-0.05); assert(front and front < endX); assert.equal(0, fill)
            frame(0); assert(approx(endX, front)); assert.equal(0, fill)
            frame(0.11); assert(approx(endX, front)); assert(approx(fill, 0.875))
            frame(0.132); assert(approx(endX, front))
            frame(0.134); assert.is_nil(front); assert(fill > 0.9)
            frame(0.22); assert(approx(fill, 1))
            view.prefs = { calm = true }
            frame(0.125); assert.is_nil(front); assert(approx(fill, 0.5))
        end)
        Style.glowDot, Style.pool = dot, pool
        assert(ok, err)
    end)

    it("the ten rings of a chapter wait dark around the way on, are lit once all light is home, and stay", function()
        local Levels, Finale, W = require "game.level_book", require "game.finale", require "game.widgets"
        for _, last in ipairs({ { 10, 10 }, { 50, 50 }, { 13, 50 }, { 3, 20 } }) do modes(function(prefs)            -- the level, and how many are solved: with and without something next
            local n, view, real, lit = last[1], newView(), W.ring, 0
            view.prefs, view.solved, view.level = prefs, {}, { def = Levels.LIST[n], number = n, fixed = {}, left = {}, asked = 0 }
            for i = 1, last[2] do view.solved[Levels.LIST[i].id] = true end
            view.layout, view.goals = Layout.compute(390, 766, 7, 9, { "MIRROR" }), Goals.new({})
            view.grid:place(7, 5, { type = "SOURCE", config = { color = "R", dir = "E" } })
            local start, score = view.time, Finale.compose(view.grid, nil, { x = 195, y = 690 })
            view.won = { chapter = Levels.chapterOf(n), t = start, score = score, last = n == 50 }
            W.ring = function(x, y, r, c) if r == 6 then lit = lit + 1 end; return real(x, y, r, c) end
            local was = 0
            for i = 0, 220 do
                view.time = start + i / 60
                lit = 0; drawChecked(view); assert.is_not_nil(Layout.nextOf(view))
                if i / 60 < score.length - 0.001 then assert.equal(0, lit)
                else assert(lit >= was); was = lit end
                if i / 60 > score.length + 0.5 then assert.equal(10, lit) end
            end
            W.ring = real
        end) end
    end)

    -- A lit ring, and what Particles is asked for in some seconds: { which, how many } each time
    local function sparks(prefs, ring, seconds, won)
        local view, asked = newView(), {}
        view.prefs = prefs
        for k, v in pairs(ring or {}) do view.grid.holes[1][k] = v end
        view.grid:place(7, 5, { type = "SOURCE", config = CONFIGS.SOURCE }); solve(view, 2)
        local real = {}
        if won and not won.quiet then won.score = require("game.finale").compose(view.grid, nil, { x = 0, y = 0 }) end
        for _, name in ipairs({ "ring" }) do
            real[name] = Particles[name]
            Particles[name] = function(...) asked[#asked + 1] = { name, select(4, ...), view.time }; return real[name](...) end
        end
        record(); Particles.clear()
        for _ = 1, seconds * 60 do view.time = view.time + 1 / 60; Renderer.update(view, 1 / 60); view.won = won; if won then won.t = won.t or view.time end end
        for name, f in pairs(real) do Particles[name] = f end
        return asked, view
    end

    local function withSparks(fn)
        local view = require "game.finale_view"
        local previous = view.arrival
        view.arrival = "sparks"
        local ok, problem = pcall(fn)
        view.arrival = previous
        if not ok then error(problem, 0) end
    end

    it("a ring throws no sparks until the level is solved, whatever it wants", function()
        withSparks(function() modes(function(prefs, k)
            for _, ring in ipairs({ {}, { flashes = 3 } }) do
                assert.equal(0, #sparks(prefs, ring, 2))
                local won = {}
                local asked = sparks(prefs, ring, 2, won)
                assert.equal(k > 0 and 1 or 0, #asked)
                if k > 0 then assert.equal("ring", asked[1][1]); assert(math.abs(asked[1][3] - won.t - won.score.rings[1].t) < 0.04, "when its light is there") end
            end
        end) end)
    end)

    it("solved: every ring throws them once, unless it was solved before", function()
        withSparks(function()
            for _, quiet in ipairs({ false, true }) do modes(function(prefs, k)
                assert.equal((quiet or k == 0) and 0 or 1, #sparks(prefs, nil, 3, { quiet = quiet }))
            end) end
        end)
    end)

    it("sparks leave a circle evenly, and end with the next change", function()
        Particles.clear(); record()
        local at = {}
        love.graphics.circle = function(_, x, y) at[#at + 1] = { x, y } end
        Particles.ring(5, 5, { 1, 0, 0 }, 12, { from = 0.38, slow = 1, fast = 1, short = 1, long = 1, small = 1, big = 1, alpha = 1 }, 1)
        Particles.draw({ x = 0, y = 0, cs = 1 })
        assert.equal(12, #at)
        table.sort(at, function(a, b) return math.atan2(a[2] - 5, a[1] - 5) < math.atan2(b[2] - 5, b[1] - 5) end)
        for i, p in ipairs(at) do
            local q = at[i % 12 + 1]
            assert(approx(math.sqrt((p[1] - 5) ^ 2 + (p[2] - 5) ^ 2), 0.38) and approx(math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2), 2 * 0.38 * math.sin(math.pi / 12)))
        end
        Renderer.endEffects({ prefs = { effects = 0 } }); assert.equal(12, Particles.count())
        Renderer.endEffects({}); assert.equal(0, Particles.count())
    end)

end)

describe("Renderer: cost and repeat effects", function()

    it("beam glows share one blend mode change", function()
        local function switches(beams)
            local view = newView()
            view.beams = beams
            record()
            local n = 0
            love.graphics.setBlendMode = function() n = n + 1 end
            Renderer.drawBeams(view)
            return n
        end
        local many = {}
        for x = 1, 16 do many[x .. ",3,E"] = { r = 1, g = 0, b = 0 } end
        assert.equal(switches({ ["1,3,E"] = { r = 1, g = 0, b = 0 } }), switches(many))
    end)

    it("a tiny window still has a usable play area", function()
        local L = Layout.compute(200, 100, 16, 20)
        assert(L.play.h > 0 and L.fitCell > 0)
    end)

end)
describe("Accessibility", function()

    local function lin(c) return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4 end
    local function lum(c) return 0.2126 * lin(c[1]) + 0.7152 * lin(c[2]) + 0.0722 * lin(c[3]) end
    local function over(f, b, a)
        local o = {}
        for i = 1, 3 do o[i] = f[i] * a + b[i] * (1 - a) end
        return o
    end
    local function contrast(f, b, a)
        local x, y = lum(over(f, b, a or 1)), lum(b)
        if x < y then x, y = y, x end
        return (x + 0.05) / (y + 0.05)
    end
    local function atLeast(ratio, name, f, b, a)
        local c = contrast(f, b, a)
        assert(c >= ratio, string.format("%s is %.2f:1, needs %.1f:1", name, c, ratio))
    end

    it("text has at least 4.5:1 contrast", function()
        for chapter = 0, 5 do
            Style.setChapter(chapter)
            for _, name in ipairs({ "mute", "silver", "glyph", "warn", "danger" }) do atLeast(4.5, name .. " in chapter " .. chapter, Style[name], Style.bg) end
            atLeast(4.5, "over a drop to delete", Style.danger, over(Style.danger, Style.bg, 0.22))
        end
        Style.setChapter(nil)
        -- The glass that asks, where it is lightest under words
        local tint = require("game.modal").TINT
        local glass = { tint[1] * 0.42, tint[2] * 0.42, tint[3] * 0.42 }
        for _, name in ipairs({ "glyph", "silver", "danger" }) do atLeast(4.5, name .. " on the glass", Style[name], glass) end
    end)

    it("shapes and outlines have at least 3:1 contrast", function()
        atLeast(3, "unlit piece", Style.asleep, Style.glass)
        atLeast(3, "open arrow", Style.silver, Style.glass)
        atLeast(3, "bricks", Style.backing, Style.board)
        local function middle(c) return { c[1] * Glass.TONE, c[2] * Glass.TONE, c[3] * Glass.TONE } end
        atLeast(3, "marks in unlit glass", Style.asleep, middle(Style.crystal_off))
        atLeast(3, "marks in tray glass", Style.glyph, middle(Style.crystal))
        atLeast(3, "piece in the tray", Style.glyph, Style.glass)
        for _, ch in ipairs({ "R", "G", "B" }) do
            for chapter = 0, 5 do
                Style.setChapter(chapter)
                atLeast(3, ch .. " unlit ring in chapter " .. chapter, Style[ch], Style.board, 0.85)
            end
            Style.setChapter(nil)
            atLeast(3, ch .. " shape on its light", Style.bg, Style[ch])
            atLeast(3, ch .. " swatch", Style[ch], Style.bg)
        end
    end)

    it("a chapter's dark is never lighter than the usual one, and only levels have it", function()
        local bg, board, grid = Style.bg, Style.board, Style.grid
        for chapter = 1, 5 do
            Style.setChapter(chapter)
            assert(lum(Style.bg) <= lum(bg) and lum(Style.board) <= lum(board), "chapter " .. chapter)
            assert(Style.bg ~= bg and Style.grid ~= grid)
        end
        Style.setChapter(nil); assert(Style.bg == bg and Style.board == board and Style.grid == grid)
    end)

    it("the number of a level is in the middle of its ring, open or closed", function()
        local W, real, at = require "game.widgets", Style.textC, {}
        Style.textC = function(str, x, y) at[#at + 1] = str .. " " .. x .. " " .. y end
        W.way("resume", 100, 200, 27, 12); W.way("resume", 100, 200, 27, 12, Style.white)
        Style.textC = real
        assert.same({ "12 100 200", "12 100 200" }, at)
    end)

    it("each colour of light has its own shape, on lights, prisms and targets", function()
        local calls
        local real = Style.symbol
        Style.symbol = function(ch, ...) calls[ch] = true; return real(ch, ...) end
        for _, ch in ipairs({ "R", "G", "B" }) do
            calls = {}; record()
            Pieces.shapes = false
            Pieces.draw("SOURCE", { color = ch, dir = "E" }, 0, 0, 56)
            assert(not next(calls), "a light is plain glass until shapes are switched on")
            Pieces.shapes = true
            Pieces.draw("SOURCE", { color = ch, dir = "E" }, 0, 0, 56)
            assert(calls[ch], "light " .. ch)
        end
        -- A mix has what its beam and its ring have. Every shape is drawn twice, first with a dark edge
        for color, want in pairs({ Y = "GR", O = "GRR", V = "BBR", W = "BGR", M = "BR", C = "BG" }) do
            local before, got, n = Style.symbol, {}, 0
            Style.symbol = function(ch) n = n + 1; if n % 2 == 0 then got[#got + 1] = ch end end
            Pieces.draw("SOURCE", { color = color, dir = "N" }, 0, 0, 56)
            Style.symbol = before
            table.sort(got); assert.equal(want, table.concat(got))
        end
        local view = newView()
        view.grid:place(5, 5, { type = "PRISM", config = CONFIGS.PRISM })
        calls = {}; Renderer.draw(view)
        assert(not calls.B, "a prism is plain glass until shapes are switched on")
        view.prefs = { shapes = true }
        calls = {}; Renderer.draw(view)
        assert(calls.R and calls.G and calls.B, "prism")
        view = newView()
        view.grid.holes[1].target = { r = 0, g = 1, b = 1 }
        calls = {}; Renderer.drawHoles(view)
        assert(not next(calls), "a target is a plain ring until shapes are switched on")
        view.prefs = { shapes = true }
        calls = {}; Renderer.drawHoles(view)
        assert(calls.G and calls.B and not calls.R, "target")
        -- The colour buttons of a selected light follow the setting too
        for _, shapes in ipairs({ false, true }) do
            local v = newView()
            v.grid.holes, v.prefs = {}, { shapes = shapes }
            v.grid:place(3, 3, { type = "SOURCE", config = CONFIGS.SOURCE })
            v.selected = { x = 3, y = 3 }
            drawChecked(v); calls = {}; Renderer.draw(v)
            assert((calls.G ~= nil) == shapes, "colour buttons")
        end
        view.prefs = { shapes = true }
        view.beams = {}
        for x = 1, 8 do view.beams[x .. ",3,E"] = { r = 1, g = 1, b = 0 } end
        calls = {}; Renderer.drawBeams(view)
        assert(calls.R and calls.G and not calls.B, "beam")
        -- They stay clear of pieces and targets, and triangles face the way light goes
        view.cam.cs = 48
        view.grid:place(1, 3, { type = "SOURCE", config = { color = "R", dir = "E" } })
        view.grid:place(8, 3, { type = "WALL", config = {} })
        for x = 1, 8 do view.beams[x .. ",3,E"] = x < 8 and { r = 1, g = 0, b = 0 } or nil end
        Style.symbol = function(_, x, _, r, _, dx, dy)
            local at = (x - view.cam.x) / view.cam.cs
            assert(at - r / 48 > 1 and at + r / 48 < 7, "a shape touches a piece at " .. at)
            assert(dx == 1 and dy == 0, "a shape faces the wrong way")
            calls.near = true
        end
        for i = 0, 40 do view.time = i / 40; Renderer.drawBeams(view) end
        assert(calls.near)
        Style.symbol = real
        Pieces.shapes = false
    end)

    it("reduced motion draws the same picture at any moment", function()
        local function trace(time)
            local view = newView()
            view.prefs = { calm = true }
            -- One of everything that can move: a settling piece, a selection, glass that
            -- strengthens a beam, a lit wall, an unlit and a shaken target
            view.grid:place(5, 5, { type = "SOURCE", config = CONFIGS.SOURCE })
            view.grid:place(3, 8, { type = "ORB", config = CONFIGS.ORB })
            view.grid:place(5, 8, { type = "ORB", config = CONFIGS.ORB })
            view.grid:place(3, 11, { type = "SOURCE", config = CONFIGS.SOURCE })
            view.grid:place(5, 11, { type = "BOOSTER", config = CONFIGS.BOOSTER, glass = { r = 0.7, g = 0, b = 0 } })
            view.grid:place(7, 11, { type = "WALL", config = {} })
            view.grid.holes[1].entryDir = "N"
            view.anims["5,5"] = { dx = 0.4, dy = 0, scale = 1.3, angle = 1 }
            view.anims["9,5"] = { dx = time / 10, dy = 0, scale = 1, angle = 0 }
            solve(view, 2)
            view.selected = { x = 5, y = 5 }
            view.time = time
            record()
            local out = {}
            for _, n in ipairs({ "line", "translate", "circle", "rotate", "polygon", "rectangle", "arc", "setColor", "print" }) do
                love.graphics[n] = function(...)
                    for _, v in ipairs({ ... }) do out[#out + 1] = tostring(v) end
                end
            end
            Renderer.draw(view)
            return table.concat(out, " "), #out
        end
        local a, n = trace(0.4)
        assert(n > 500, "traced too little to mean anything")
        assert(a == trace(1.37), "something still moves")
    end)

end)

describe("Goals: why a target isn't lit", function()

    local hole = { x = 5, y = 5, entryDir = "E", target = { r = 1, g = 1, b = 0 }, min = 1 }

    it("tells lit, faint, wrong colour, wrong side and idle apart", function()
        assert.equal("lit", (Goals.state(hole, { ["5,5,E"] = { r = 1, g = 1, b = 0 } })))
        assert.equal("faint", (Goals.state(hole, { ["5,5,E"] = { r = 0.3, g = 0.3, b = 0 } })))
        assert.equal("wrong_color", (Goals.state(hole, { ["5,5,E"] = { r = 1, g = 0, b = 0 } })))
        local state, dir = Goals.state(hole, { ["5,5,N"] = { r = 1, g = 1, b = 0 } })
        assert.equal("wrong_side", state); assert.equal("N", dir)
        assert.equal("idle", (Goals.state(hole, {})))
        assert.equal("idle", (Goals.state(hole, nil)))
    end)

end)

describe("Overlays", function()

    local Levels, Mini = require "game.level_book", require "game.miniature"

    -- What scene.lua hands over on the levels screen
    local function dialOf(chapter, open, turned)
        local n = (chapter - 1) * Levels.PER_CHAPTER + 1
        return { chapter = chapter, pick = n, at = 1, open = open, turned = turned, mini = open and Mini.ofLevel(Levels.LIST[n]) or nil }
    end

    it("the title, the levels, the settings and turn-your-phone draw cleanly, on the way there too", function()
        local view = newView()
        view.prefs = { sound = true, shapes = false, calm = false, effects = 1 }
        view.solved = { first = true }
        Renderer.enter(view); drawChecked(view)
        assert.equal(0, #log.texts)                              -- nothing to read around one's own board
        local function settle() for _ = 1, 20 do drawChecked(view) end end
        -- The words a screen shows. Numbers and icons aren't any
        local function words()
            local out, icon = {}, {}
            for _, s in pairs(Style.ICON) do icon[s] = true end
            for _, s in ipairs(log.texts) do if s:find("%a%a") and not icon[s] then out[#out + 1] = s end end
            return table.concat(out, " ")
        end
        view.screen, view.door, view.other = "title", Mini.ofLevel(Levels.LIST[26]), Mini.ofBoard(""); settle()
        assert.equal("Chromatic Flow puzzle game", words())
        -- The unveiling has one more, over any kind of board: light that leaves it, and none that does; and no garbage of it afterwards
        for _, n in ipairs({ 13, 17, 26, 33 }) do
            for _, board in ipairs({ "", "1;3,3,ORB,NE" }) do
                view.door, view.other = Mini.ofLevel(Levels.LIST[n]), Mini.ofBoard(board)
                view.unveil = { pieces = { "SOURCE", "MIRROR", "ORB", "WALL" }, whole = true, t = 0 }; view.pieces = view.unveil.pieces
                for _ = 1, 110 do view.unveil.t = view.unveil.t + 1 / 60; drawChecked(view) end
                assert.equal("Chromatic Flow puzzle game Sandbox", words())
                view.unveil = { pieces = { "PRISM" }, whole = false, t = 0 }; view.pieces = { "SOURCE", "MIRROR", "ORB", "PRISM", "WALL" }
                for _ = 1, 80 do view.unveil.t = view.unveil.t + 1 / 60; drawChecked(view) end; assert.equal("Chromatic Flow puzzle game", words())
            end
        end
        view.unveil = nil
        view.other = nil; settle(); view.level = nil          -- before there is one
        view.door, view.other = Mini.ofBoard("1;3,3,ORB,NE"), nil; settle(); assert.equal("Chromatic Flow puzzle game", words()); assert(hasText("2"))
        for _, id in ipairs({ "resume", "door", "levels", "other", "settings" }) do view.pressed = id; drawChecked(view) end; view.pressed = nil
        view.screen, view.dial = "levels", dialOf(1, true); settle()
        assert.equal("Light", words()); assert(hasText("1") and hasText("4") and not hasText("/"))
        view.lock = { t = 1 }; drawChecked(view); assert.equal("Light", words())
        view.dial = dialOf(2, false, 1); drawChecked(view); assert.equal("Color", words()); assert(not hasText("/"))
        view.lock = nil
        view.dial.drag = 30; settle(); view.dial.drag = nil; settle()
        -- The endless puzzles: the words one chooses by, and no number anywhere, on the page or in one of them
        for _, waits in ipairs({ true, false }) do
            view.dial = { chapter = #Levels.CHAPTERS + 1, endless = { endless_easy = true, endless_medium = true, endless_hard = false, endless_expert = false }, open = true, turned = 1, pick = "endless_medium",
                mini = waits and Mini.ofLevel(Levels.LIST[4]) or nil }
            settle(); assert.equal("Endless Easy Medium Hard Expert", words()); for n = 0, 9 do assert(not hasText(tostring(n))) end
            for _, id in ipairs({ "endless_easy", "endless_medium", "endless_expert", "middle", "chapter_" .. #Levels.CHAPTERS + 1 }) do view.pressed = id; drawChecked(view) end; view.pressed = nil
            view.lock = { t = 1 }; drawChecked(view); view.lock = nil
        end
        local def = { id = "endless_easy", endless = true, map = ". R> ?/\n. . *R^" }
        view.screen, view.level, view.layout = nil, { def = def, fixed = {}, left = { MIRROR = 1 }, asked = 0 }, Layout.compute(390, 766, 3, 2, { "MIRROR" }); view.canSkip = true; settle()
        for _, won in ipairs({ false, true }) do view.won = won and { quiet = true, t = 0 } or nil; settle(); assert.equal("", words()); for n = 0, 9 do assert(not hasText(tostring(n))) end end
        view.pressed = "skip"; drawChecked(view); view.pressed = nil
        view.level, view.won, view.canSkip, view.layout = nil, nil, nil, Layout.compute(390, 766, 16, 20)
        view.screen = "about"; settle(); assert.equal("Privacy Support Licenses", words()); for _, r in ipairs(view.layout.pages) do view.pressed = r.id; drawChecked(view) end; view.pressed = nil
        view.screen = "settings"; settle(); assert.equal("", words())
        view.screen = nil; drawChecked(view); view.screen = "settings"; drawChecked(view); view.screen = nil; settle()
        view.layout = Layout.compute(844, 370, 16, 20); drawChecked(view)
        assert.equal(0, #log.texts)                              -- a phone that gets up says it
        Renderer.enter(newView())
    end)

    it("a chapter comes in from its own side, however far the finger went, and with Reduce motion follows the finger too", function()
        local Home = require "game.home"
        for _, calm in ipairs({ false, true }) do
            local view = newView(); view.prefs, view.solved, view.screen = { calm = calm }, {}, "levels"
            local function dial(chapter, turned) return { chapter = chapter, pick = chapter * 10, open = false, turned = turned } end
            view.dial = dial(3); Renderer.enter(view)
            local function at()
                Home.update(view, 1 / 60); record(); local x
                love.graphics.translate = function(dx) x = x or dx end
                Home.draw(view, 1); return x
            end
            view.dial.drag = -100; assert(at() < -10); local last = at()
            view.dial = dial(4, 1); local x = at(); if calm then assert.equal(0, x) else assert(x > 5, "comes from " .. x) end
            for _ = 1, 30 do local now = at(); assert(now <= x + 1e-9 and now >= -1e-9); x = now end
            assert(last < 0 and x < 0.5)
        end
        Renderer.enter(newView())
    end)

    it("a screen shows in its first frame, comes in 0.12 s and goes in 0.10 s, fastest at the start", function()
        local Home = require "game.home"
        for _, calm in ipairs({ false, true }) do
            local view = newView(); view.prefs, view.solved = { calm = calm }, {}
            Renderer.enter(view); record()
            local function after(screen, seconds)
                view.screen = screen
                local seen = {}
                for i = 1, math.ceil(seconds * 60 - 1e-6) do Renderer.update(view, 1 / 60); seen[i] = Home.amount() end
                return seen
            end
            local come = after("title", calm and 0.08 or 0.12)
            assert(come[1] > 0.25, "first frame shows " .. come[1]); assert.equal(1, come[#come])
            local go = after(nil, calm and 0.08 or 0.10)
            assert(go[1] < 0.75, "first frame leaves " .. go[1]); assert.equal(0, go[#go])
            after("title", 1 / 60); local half = Home.amount(); after(nil, 1 / 60); assert(Home.amount() < half)      -- turned round halfway, without a jump
        end
        Renderer.enter(newView())
    end)

    it("the glass asks what it is about, and is gone when it is answered", function()
        local view = newView(); view.prefs, view.solved = { effects = 1 }, {}
        Renderer.enter(view)
        local paint, painted = Mini.paint, 0
        Mini.paint = function(mini) painted = painted + 1; return paint(mini) end
        for _, kind in ipairs({ "clear", "reset" }) do
            view.modal = { kind = kind, now = Mini.ofBoard("1;3,3,ORB,NE"), after = Mini.ofBoard("1;3,3,ORB,NE", true) }
            painted = 0; drawChecked(view); assert.equal(2, painted); assert(not hasText("Cancel") and not hasText("?"))
            for _, id in ipairs({ "cancel", "reset_yes" }) do view.pressed = id; drawChecked(view) end; view.pressed = nil
            view.modal = nil; for _ = 1, 8 do drawChecked(view) end
            painted = 0; drawChecked(view); assert.equal(0, painted)
        end
        Mini.paint = paint
        view.modal = nil; Renderer.enter(newView())
    end)

    it("the number of a level that was solved once stands in a closed ring, whatever is on its board now", function()
        local W = require "game.widgets"
        local ring, gate, seen = W.ring, W.gate, nil
        W.ring, W.gate = function() seen = "closed" end, function() seen = "open" end
        for _, done in ipairs({ false, true }) do
            local view, level = newView(), Levels.LIST[3]
            view.goals, view.solved, view.prefs = Goals.new(view.grid.holes), { [level.id] = done or nil }, { effects = 1 }
            view.level = { def = level, number = 3, fixed = {}, left = { MIRROR = 1 }, shown = {}, asked = 0 }
            view.layout = Layout.compute(320, 568, 7, 9, { "MIRROR" })
            seen = nil; drawChecked(view); assert.equal(done and "closed" or "open", seen)
        end
        W.ring, W.gate = ring, gate
    end)

    it("a solved level shows the way on, beside a tray that stays", function()
        local function won(n, done, extra)
            local view = newView()
            local level = Levels.LIST[n]
            view.grid = Grid.new(); Levels.lay(level, view.grid)
            view.goals, view.solved, view.prefs = Goals.new(view.grid.holes), {}, { effects = 1 }
            for i = 1, done do view.solved[Levels.LIST[i].id] = true end
            view.solved[level.id] = true
            view.level = { def = level, number = n, fixed = Levels.read(level).fixed, left = { MIRROR = 7 }, asked = 0 }
            view.layout, view.won = Layout.compute(320, 568, 7, 9, { "MIRROR" }), { quiet = true }
            for k, v in pairs(extra or {}) do view.won[k] = v end
            drawChecked(view); return view
        end
        local view = won(26, 25); assert(hasText("27") and hasText("7") and not hasText("Next") and not hasText("/"))
        won(10, 9, { chapter = 1, t = 0 }); assert(hasText("11") and not hasText("/"))
        -- Nothing next: the circle of the levels around it, and no number in it
        local W, real, all = require "game.widgets", nil, 0
        real = { W.ring, W.gate, W.closed }
        W.ring = function(x, y, r, c) if r == 6 then all = all + 1 end; return real[1](x, y, r, c) end
        W.gate = function(x, y, r, ...) if r == 6 then all = all + 1 end; return real[2](x, y, r, ...) end
        W.closed = function(x, y, r, c) if r == 2 then all = all + 1 end; return real[3](x, y, r, c) end
        won(50, 49, { chapter = 5, t = 0 }); assert.equal(10, all); assert(not hasText("/") and not hasText("51"))
        won(3, 0); assert.equal(10, all); assert(hasText("4"))
        won(20, 12); assert.equal(20, all)
        W.ring, W.gate, W.closed = unpack(real)
    end)

    it("the tray stays while a piece of it is in the hand, and says how many only where that can't be seen", function()
        local view = newView(); view.prefs, view.solved, view.goals = { effects = 1 }, {}, Goals.new({})
        view.level = { def = Levels.LIST[2], number = 2, fixed = {}, left = { MIRROR = 3, ORB = 1, PRISM = 0 }, asked = 0 }
        view.layout = Layout.compute(390, 766, 7, 9, { "MIRROR", "ORB", "PRISM" })
        local real, seen = Pieces.draw, nil
        Pieces.draw = function(kind) seen[#seen + 1] = kind end
        local function look() seen = {}; drawChecked(view); return table.concat(seen, " ") end
        local pieces = look(); assert(pieces:find("MIRROR ORB") and not pieces:find("PRISM"), "used up, so it isn't there"); assert(hasText("3"))
        for _, s in ipairs(log.texts) do assert(s ~= "1" and s ~= "0", "a number that says what can be seen") end
        view.drag = { type = "PRISM", config = CONFIGS.PRISM, x = 200, y = 700 }
        assert(look():find("MIRROR ORB"))
        Pieces.draw = real
    end)

    -- What is drawn of a switch: where its ring is, 0 at the lamp to 1, whether light runs into it, and how
    -- many arcs are thick, because a ring that is lit is filled up: that can be seen without any color
    local function switches(view, dt)
        local out, realBeam, realPaint = {}, Style.beam, Mini.paint
        Style.beam = function(cx, cy, dx, _, t0, t1, cs, _, _, moved) if t0 < -0.5 then out.beam = { from = cx + t0 * cs, moved = moved ~= nil, y = cy } end end
        Mini.paint = function(mini)
            local r = view.layout.toggles[#out + 1]
            local x0, x1 = r.x + r.w - 112, r.x + r.w - 36
            assert(approx(mini.cam.y + 17, r.y + r.h / 2))
            out[#out + 1] = { at = (mini.cam.x + 17 - x0) / (x1 - x0), lit = Goals.state(mini.grid.holes[1], mini.beams) == "lit", beam = out.beam and approx(out.beam.y, r.y + r.h / 2) or false, moved = out.beam and out.beam.moved }
            out.beam = nil
        end
        record(); Renderer.update(view, dt or 1 / 60); Renderer.draw(view)
        Style.beam, Mini.paint = realBeam, realPaint
        return out
    end

    it("a switch is on when its ring has gone over and light runs into it, and off when it waits at the lamp", function()
        local real = love.system
        love.system = { hasHaptics = function() return true end, playHaptic = function() end }
        local view = newView(); view.prefs, view.screen = { effects = 1, sound = true, haptics = true, shapes = false, calm = false }, "settings"
        Renderer.enter(view)
        local ok, err = pcall(function()
            assert.equal(4, #view.layout.toggles)
            local function check(...)
                local s = switches(view)
                for i, on in ipairs({ ... }) do
                    assert(approx(s[i].at, on and 1 or 0), "ring " .. i .. " is at " .. s[i].at)
                    assert.equal(on, s[i].lit); assert.equal(on, s[i].beam)
                end
                return s
            end
            assert.is_true(check(true, true, false, true)[1].moved)             -- the last one is motion: on is not reduced
            view.prefs.calm = true; assert.is_false(check(true, true, false, false)[1].moved)         -- every beam lies still
            view.prefs.sound = false; check(false, true, false, false)              -- at once
            view.prefs.shapes = true; assert.is_false(check(false, true, true, false)[2].moved)
        end)
        love.system = real; Renderer.enter(newView()); assert(ok, err)
    end)

    it("with shapes on the rings of the switches show them, and the shapes on the beams go on moving", function()
        local view, real, realPaint = newView(), Style.symbol, Mini.paint; view.prefs, view.screen = { effects = 1, sound = true, shapes = true, calm = false }, "settings"
        Renderer.enter(view)
        local r = view.layout.toggles[1]
        local x0, x1, y = r.x + r.w - 112, r.x + r.w - 36, r.y + r.h / 2
        local function look()
            local ring, beam, inside = {}, {}, false
            Mini.paint = function(mini) inside = true; realPaint(mini); inside = false end
            Style.symbol = function(ch, x, sy, size, mode, ...)
                if math.abs(sy - y) < 1 then
                    if inside then ring[#ring + 1] = ch .. mode elseif x > x0 and x < x1 then beam[#beam + 1] = x end
                end
                return real(ch, x, sy, size, mode, ...)
            end
            drawChecked(view); Style.symbol, Mini.paint = real, realPaint
            return table.concat(ring, " "), beam
        end
        look(); local ring, one = look(); local _, two = look()
        assert.equal("Rfill Gfill Bfill", ring); assert(#one > 2 and one[1] ~= two[1], "they stand still")
        view.prefs.sound = false; for _ = 1, 10 do look() end; assert.equal("Rline Gline Bline", (look()))
        view.prefs.sound, view.prefs.calm = true, true; look(); _, one = look(); _, two = look(); assert.equal(one[1], two[1])
        Renderer.enter(newView())
    end)

    it("white is what a tap does something with, gray what only says something, in the bar and in every menu", function()
        local W = require "game.widgets"
        local real, now, seen = Style.color, nil, {}
        local name = {}; for _, n in ipairs({ "glyph", "silver", "mute" }) do name[Style[n]] = n end
        Style.color = function(c, a) now = name[c] or "?"; return real(c, a) end
        local function look(view)
            seen = {}; Renderer.update(view, 0.2); record()
            local text, bulb, reload, icon = love.graphics.print, W.bulb, W.reload, Style.icon
            love.graphics.print = function(s) seen[s] = now end
            W.bulb = function(x, y, c, lit) seen.bulb, seen.lit = name[c], lit; return bulb(x, y, c, lit) end
            W.reload = function(x, y, c) seen.reload = name[c]; return reload(x, y, c) end
            Style.icon = function(n) seen[n] = now end
            local can = W.can; W.can = function(x, y, c, ...) seen.can = name[c]; return can(x, y, c, ...) end
            local ok, err = pcall(Renderer.draw, view)
            love.graphics.print, W.bulb, W.reload, Style.icon, W.can = text, bulb, reload, icon, can; assert(ok, err)
        end
        local ok, err = pcall(function()
            local view = newView(); view.prefs, view.solved, view.goals = { effects = 1 }, { first = true }, Goals.new({})
            view.level, view.canHint, view.canReset = { def = Levels.LIST[2], number = 2, fixed = {}, left = { MIRROR = 3 }, asked = 0 }, true, true
            view.layout = Layout.compute(390, 766, 7, 9, { "MIRROR" }); Renderer.enter(view); look(view)
            assert.equal("silver", seen["2"]); assert.equal("silver", seen["3"]); assert.equal("glyph", seen.bulb); assert.equal("glyph", seen.reload); assert.is_false(seen.lit)
            view.level.stage = "idea"; look(view); assert.is_true(seen.lit)
            view.level, view.canHint, view.layout = nil, false, Layout.compute(390, 766, 7, 9); look(view); assert.equal("glyph", seen.can)
            view.screen, view.door = "title", Mini.ofBoard("1;3,3,ORB,NE"); look(view)
            assert.equal("glyph", seen.settings); assert.equal("glyph", seen["2"]); assert.equal("silver", seen["puzzle game"])
            view.screen, view.dial = "levels", dialOf(1, true); look(view)
            assert.equal("silver", seen[Levels.CHAPTERS[1]]); assert.equal("mute", seen.lock); for n = 1, 4 do assert.equal("glyph", seen[tostring(n)]) end
            view.dial = dialOf(2, false); look(view); assert.equal("mute", seen.lock)
        end)
        Style.color = real; Renderer.enter(newView()); assert(ok, err)
    end)

    -- Everything drawn by fn: circles { mode, x, y, r } and arrows { tip x, tip y }
    local function shapes(fn)
        local g, circle, arrow = love.graphics, love.graphics.circle, Style.arrow
        local out = { circles = {}, arrows = {}, spots = 0 }
        local spot = Style.glowSpot
        g.circle = function(mode, x, y, r, ...) out.circles[#out.circles + 1] = { mode, x, y, r }; return circle(mode, x, y, r, ...) end
        Style.arrow = function(x, y, ...) out.arrows[#out.arrows + 1] = { x, y }; return arrow(x, y, ...) end
        Style.glowSpot = function(...) out.spots = out.spots + 1; return spot(...) end
        local ok, err = pcall(fn); g.circle, Style.arrow, Style.glowSpot = circle, arrow, spot; assert(ok, err)
        return out
    end

    it("a closed ring only ever means solved: what is closed is a filled dot, and what is open is an open ring", function()
        record()
        local W, solved = require "game.widgets", { first = true }
        local d = shapes(function() W.levels("levels", 100, 100, 27, 1, solved) end)
        local rings, dots = 0, 0
        for _, c in ipairs(d.circles) do if c[1] == "line" then rings = rings + 1 else dots = dots + 1 end end
        assert.equal(1, rings); assert.equal(6, dots)                       -- one solved, three open, six closed
        local view = newView(); view.prefs, view.solved, view.screen, view.dial = { effects = 1 }, solved, "levels", dialOf(2, false)
        Renderer.enter(view); local L = view.layout
        local function closed() return shapes(function() drawChecked(view) end) end
        for _, c in ipairs(closed().circles) do
            assert.equal("fill", c[1])
            for i = 1, 10 do local x, y = Layout.ring(L, 1, i); assert(math.abs(c[2] - x) > 1 or math.abs(c[3] - y) > 1, "a dot of a level nobody can get to") end
        end
        -- The levels that are missing light up themselves, and no ring comes around them
        local before = closed(); view.lock = { t = 1 }; local after = closed()
        assert.equal(#before.circles, #after.circles); assert.equal(before.spots + 7, after.spots); view.lock = nil
        Renderer.enter(newView())
    end)

    it("the arrow goes into an open ring and stops outside a closed one, with and without a number", function()
        record()
        local W = require "game.widgets"
        for _, number in ipairs({ 26, false }) do
            local open = shapes(function() W.way("x", 100, 100, 27, number or nil) end).arrows
            local done = shapes(function() W.way("x", 100, 100, 27, number or nil, Style.white) end).arrows
            assert.equal(1, #open); assert.equal(1, #done)
            assert(open[1][1] > 73 and open[1][1] < 100, "into the ring"); assert(done[1][1] < 73 - 2, "outside, clear of the rim")
        end
    end)

    it("a solved level has the light of its first ring that wants a mix, or else of its first", function()
        local W = require "game.widgets"
        local function is(id, r, g, b) assert.equal(Style.light(r, g, b), W.lightOf(Levels.get(id))) end
        is("first", 1, 0, 0); is("g_orange", 2, 1, 0); is("mix", 1, 1, 0); is("enough", 1, 1, 1); is("behind", 0, 0, 1)
    end)

    it("the sign for motion is a beam with a swell that runs along it, and a flat one when it is off", function()
        record()
        local W, real = require "game.widgets", love.graphics.line
        local function thick(on, time)                 -- its thickest place, and how thick it is there
            local at, most = nil, 0
            love.graphics.line = function(x, y0, x1, y1) if type(x) == "number" and x == x1 and y1 - y0 > most then at, most = x, y1 - y0 end end
            W.SIGNS.calm(50, 50, on, time); love.graphics.line = real
            return at, most
        end
        local x1, a = thick(true, 0.6); local x2, b = thick(true, 0.8)
        assert(a > 6.5 and b > 6.5 and x2 > x1 + 3); assert(select(2, thick(false, 0.6)) < 3.1)
        assert(select(2, thick(true, 0)) < 3.1, "it comes in from nothing")
    end)

    it("its ring goes over in 0.10 s, both ways, and not when the settings come up", function()
        local view = newView(); view.prefs, view.screen = { sound = true, effects = 1 }, "settings"
        Renderer.enter(view)
        assert(approx(switches(view)[1].at, 1)); view.prefs.sound = false
        local first = switches(view)[1]; assert(first.at < 0.7 and first.at > 0, "at " .. first.at); assert.is_false(first.lit)
        for _ = 1, 5 do switches(view) end; assert(approx(switches(view)[1].at, 0))
        view.prefs.sound = true
        first = switches(view)[1]; assert(first.at > 0.3 and first.at < 1, "at " .. first.at); assert.is_true(first.lit)
        for _ = 1, 5 do switches(view) end; assert(approx(switches(view)[1].at, 1))
        view.prefs.calm, view.prefs.sound = true, false; assert(approx(switches(view)[1].at, 0))
        Renderer.enter(newView())
    end)

    it("reversing a switch gives it 0.10 s from the position actually drawn", function()
        local view = newView(); view.prefs, view.screen = { sound = true }, "settings"
        Renderer.enter(view); switches(view)
        local at = 1
        for _, on in ipairs({ false, true, false, true }) do
            view.prefs.sound = on
            local to = on and 1 or 0
            local first = switches(view)[1]
            assert.equal(on, first.lit)
            assert(approx(first.at, to + (at - to) * (5 / 6) ^ 3))
            at = to + (at - to) / 8
            assert(approx(switches(view, 2 / 60)[1].at, at))
        end
        assert(approx(switches(view, 0.05)[1].at, 1))
        Renderer.enter(newView())
    end)

    it("a piece from the tray of a level that found no square goes back to its slot, which is empty until then", function()
        local view = newView(); view.prefs, view.solved, view.goals = { effects = 1 }, {}, Goals.new({})
        view.level = { def = Levels.LIST[2], number = 2, fixed = {}, left = { MIRROR = 1, ORB = 1 }, asked = 0 }
        view.layout = Layout.compute(390, 766, 7, 9, { "MIRROR", "ORB" })
        local slot, seen = view.layout.tray[1], nil
        local real = Pieces.draw
        Pieces.draw = function(kind, _, x, _, _, opts) if kind == "MIRROR" then seen[#seen + 1] = { x = x, alpha = opts and opts.alpha or 1 } end end
        local function look() seen = {}; drawChecked(view); return seen end
        view.time, view.gone = 2, { type = "MIRROR", config = CONFIGS.MIRROR, x = 40, y = 720, t = 2, back = true }
        assert.equal(1, #look()); assert.equal(40, seen[1].x)
        view.time = 2.05; look(); assert(#seen == 1 and seen[1].x > 120 and seen[1].x < slot.x + slot.w / 2)
        view.time = 2.11; look(); assert.equal(1, #seen); assert.equal(1, seen[1].alpha)
        view.time, view.prefs.calm = 2, true; look(); assert.equal(1, #seen); assert.equal(1, seen[1].alpha)
        view.time, view.level.left.MIRROR = 3, 0; assert.equal(0, #look())          -- all of them are on the board
        Pieces.draw = real
    end)

    it("what is drawn on the title and the levels screen makes no garbage to speak of", function()
        local view = newView(); view.prefs, view.solved, view.screen = { effects = 1 }, { first = true }, "title"
        Renderer.enter(view); drawChecked(view)
        for _, name in ipairs({ "setColor", "polygon", "print", "printf", "push", "pop" }) do love.graphics[name] = function() end end
        local mini = Mini.ofLevel(Levels.LIST[26])
        local r = { x = 0, y = 0, w = 148, h = 160 }
        for _ = 1, 20 do Mini.draw(mini, view.prefs, r) end
        collectgarbage(); collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 100 do Mini.draw(mini, view.prefs, r) end
        local each = (collectgarbage("count") - before) / 100
        collectgarbage("restart")
        assert(each < 1.5, "a small board makes " .. each .. " KB a frame")
        Renderer.enter(newView())
    end)

    it("a hand shows the first move until it is made, on one's own board too", function()
        local Snippets, shown = require "game.snippets", 0
        local real = Snippets.drawHand
        Snippets.drawHand = function(view, g) if g.name == "place" and view.hand and view.hand.lifted then shown = shown + 1 end return real(view, g) end
        local function plays(view)
            shown = 0
            for _ = 1, 60 do view.time = view.time + 0.05; Renderer.update(view, 0.05); drawChecked(view) end
            return shown > 0
        end
        local view = newView()
        view.known = {}
        local first = plays(view)
        view.known.place = true
        view.grid:place(3, 3, { type = "WALL", config = {} })
        local afterMove = plays(view)
        view.grid:remove(3, 3)
        local emptiedLater = plays(view)
        Snippets.drawHand = real
        assert(first, "never shown")
        assert(not afterMove and not emptiedLater, "shown again")
    end)

    -- A level with hints, as the scene has it, on this view
    local function levelView(id, calm)
        local view, level = newView(), Levels.get(id)
        view.grid = Grid.new(); Levels.lay(level, view.grid)
        view.goals, view.solved, view.known, view.prefs, view.canHint = Goals.new(view.grid.holes), {}, {}, { effects = 1, calm = calm }, true
        view.level = { def = level, number = Levels.number(level), fixed = Levels.read(level).fixed, left = Levels.left(level, view.grid), asked = 0 }
        view.layout = Layout.compute(375, 667, view.grid.gridW, view.grid.gridH, { "MIRROR", "ORB", "BOOSTER" })
        view.cam = require("game.camera").new(view.layout, view.grid.gridW, view.grid.gridH)
        solve(view); return view
    end

    it("small machines, ways and hands are drawn without a word, moving or still, and leave nothing behind", function()
        local Snippets = require "game.snippets"
        for _, calm in ipairs({ false, true }) do
            for name in pairs(Snippets.LIST) do
                local view = levelView("mix", calm)
                view.level.snippet = Snippets.new(name)
                for _ = 1, 45 do Renderer.update(view, 0.25); view.time = view.time + 0.25; drawChecked(view); assert.equal(1, #log.texts) end     -- the level's number
            end
            for _, id in ipairs({ "loop", "behind", "apart" }) do
                local view = levelView(id, calm)
                view.level.ways = Snippets.ways(view.level.def, view.grid, view.time)
                for _ = 1, 30 do view.time = view.time + 0.1; Renderer.update(view, 0.1); drawChecked(view) end
            end
            local view = levelView("mix", calm); view.grid:place(4, 5, { type = "MIRROR", config = CONFIGS.MIRROR })
            view.level.goal = { x = 4, y = 5, type = "ORB", config = CONFIGS.ORB }
            for _, show in ipairs({ { key = "room", cells = { ["4,5"] = true }, at = 0 }, { key = "back", cells = { ["4,5"] = true }, at = 0 },
                { key = "bring", cells = { ["4,5"] = true }, to = { x = 2, y = 2 }, at = 0 } }) do
                view.level.show = show
                for _ = 1, 40 do view.time = view.time + 0.1; Renderer.update(view, 0.1); drawChecked(view) end
                if calm then assert(view.hand and view.hand.lifted, "it should rest there") end
            end
        end
        Renderer.enter(newView())
    end)

    it("what is shown makes hardly any garbage while it plays", function()
        local Snippets = require "game.snippets"
        local function each(view, draw)
            for _ = 1, 30 do draw(view) end
            collectgarbage(); collectgarbage("stop")
            local before = collectgarbage("count")
            for _ = 1, 100 do draw(view) end
            local kb = (collectgarbage("count") - before) / 100
            collectgarbage("restart"); return kb
        end
        local view = levelView("mix")
        for _, name in ipairs({ "setColor", "polygon", "print", "printf", "push", "pop" }) do love.graphics[name] = function() end end
        local player, box = Snippets.new("memory"), { x = 8, y = 500, w = 359, h = 138 }
        player:update(1 / 60)
        local machine = each(view, function() player.t = 1.3; player:update(1 / 600); player:draw(view.prefs, box) end)
        local bare = each(view, function() Mini.paint(player.mini) end)          -- what any small board costs
        assert(each(view, function(v) v.junk = { 1, 2, 3 } end) > 0.05, "this can't measure anything")
        view.level.ways = Snippets.ways(view.level.def, view.grid, view.time)
        local ways = each(view, function() view.time = view.time + 1 / 60; Snippets.drawWays(view, view.level.ways) end)
        view.grid:place(4, 5, { type = "MIRROR", config = CONFIGS.MIRROR })
        local g = Snippets.show(view, { key = "back", cells = { ["4,5"] = true } })
        local hand = each(view, function() view.time = view.time + 1 / 60; Snippets.move(view, g); Snippets.drawHand(view, g) end)
        assert(machine - bare < 0.3 and ways < 0.1 and hand < 0.1, ("%.2f %.2f %.2f %.2f KB a frame"):format(machine, bare, ways, hand))
        assert(view.hand); Renderer.enter(newView())
    end)

    it("turning reduced motion off doesn't replay old sparks", function()
        local view = newView()
        view.prefs = { calm = true }
        view.grid:place(7, 5, { type = "SOURCE", config = CONFIGS.SOURCE })
        solve(view, 2)
        Renderer.update(view, 0.016)
        Particles.clear()
        view.prefs.calm = false
        Renderer.update(view, 0.016)
        assert.equal(0, Particles.count())
    end)

end)

describe("Beams", function()

    it("have a different width at every brightness", function()
        local I, last = Solver.EPSILON, 0.065
        while I < 60 do
            local w = Style.beamWidth(I)
            assert(w > last, "no wider at " .. I)
            if I > 0.1 then assert(Style.beamWidth(I * 2) > w * 1.07, "twice as bright should show at " .. I) end          -- fainter ones by their dimness
            I, last = I * 1.05, w
        end
        assert(Style.beamWidth(Solver.EPSILON) < 0.09)
    end)

    it("narrow smoothly from cell to cell as they fade", function()
        -- The width a beam ends one cell with is the width the next cell starts with
        for _, I in ipairs({ 0.05, 0.7, 1.5, 7 }) do
            local widths = {}
            record()
            love.graphics.setLineWidth = function(w) widths[#widths + 1] = w end
            Style.beam(0, 0, 1, 0, -0.5, 0.5, 200, I, { 1, 1, 1 })
            local first = #widths
            Style.beam(200, 0, 1, 0, -0.5, 0.5, 200, I * math.exp(-Solver.DECAY), { 1, 1, 1 })
            for i = 2, #widths do assert(widths[i] < widths[i - 1], "should narrow all along") end
            local step = widths[1] - widths[2]
            assert(widths[first] - widths[first + 1] < step * 1.5, "a jump between cells at " .. I)
        end
    end)

    it("the shader knows the same light as the rest of the game", function()
        local f = assert(io.open("game/shaders.lua")); local src = f:read("*a"); f:close()
        local widthOf, solidOf, solidTo = src:match("vec4%(([%d.]+) %* I, ([%d.]+) %* pow%(I, vec2%(([%d.]+)%)%)%)")
        local widthTo = 1                       -- in proportion
        local fadeWidth, fadeSolid = src:match("exp%(vec2%(%-([%d.]+), %-([%d.]+)%) %* t%)")
        local least = src:match("float width = ([%d.]+) %+")
        for _, I in ipairs({ 0.02, 0.3, 1.5, 7 }) do
            assert(approx(Style.beamWidth(I), least + widthOf * I ^ widthTo, 1e-6), "width at " .. I)
            assert(approx(Style.beamAlpha(I), math.min(1, solidOf * I ^ solidTo), 1e-6), "dimness at " .. I)
        end
        assert(approx(fadeWidth, Solver.DECAY * widthTo, 1e-6) and approx(fadeSolid, Solver.DECAY * solidTo, 1e-6), "fading")
    end)

    it("look different at every brightness, faint ones too", function()
        local last = 0
        for _, I in ipairs({ 0.012, 0.03, 0.06, 0.12, 0.25, 0.5, 1, 2, 4 }) do
            local shown = Style.beamWidth(I) * Style.beamAlpha(I)
            assert(shown > last * 1.2, "brightness " .. I .. " looks like the one before")
            last = shown
        end
        -- Faint ones by their dimness more than their width
        assert(Style.beamWidth(Solver.EPSILON) > 0.064 and Style.beamAlpha(Solver.EPSILON) < 0.1)
    end)


    it("handles nil and faint beams", function()
        local view = newView()
        view.beams = nil
        record()
        Renderer.drawBeams(view)
        view.beams = { ["2,2,E"] = { r = 0.0005, g = 0, b = 0 } }
        Renderer.drawBeams(view)
        assert.equal(0, #log.colors)
    end)

    it("are drawn only in their own colour, with no white highlight", function()
        local view = newView()
        view.beams = { ["3,3,E"] = { r = 0, g = 0, b = 2 }, ["4,3,E"] = { r = 0, g = 0, b = 1.7 } }
        record()
        Renderer.drawBeams(view)
        local blue = Style.light(0, 0, 1)
        assert(#log.colors > 0)
        for _, c in ipairs(log.colors) do
            assert(approx(c[1], blue[1]) and approx(c[2], blue[2]) and approx(c[3], blue[3]), "another colour in the beam")
        end
    end)

    -- Every stretch of beam on a board, inside pieces and rings too: { x, y (its cell's middle), dx, dy,
    -- t0, t1, flow, where = "board", "piece" or "ring" }
    local PERIOD = 48
    local function everyStretch(view)
        local all, where, at, beam, through, river = {}, nil, { { 0, 0 } }, Style.beam, Style.beamThrough, Style.river
        local function add(cx, cy, dx, dy, t0, t1, flow)
            local cam, o = view.cam, at[#at]
            all[#all + 1] = { x = (cx + o[1] - cam.x) / cam.cs + 0.5, y = (cy + o[2] - cam.y) / cam.cs + 0.5,
                dx = dx, dy = dy, t0 = t0, t1 = t1, flow = flow, where = where }
        end
        record()
        local g = love.graphics
        g.push = function() at[#at + 1] = { at[#at][1], at[#at][2] } end
        g.pop = function() at[#at] = nil end
        g.translate = function(x, y) local o = at[#at]; o[1], o[2] = o[1] + x, o[2] + y end
        Style.beam = function(cx, cy, dx, dy, t0, t1, _, _, _, flow) add(cx, cy, dx, dy, t0, t1, flow) end
        Style.beamThrough = function(dx, dy, t0, t1, _, _, _, _, _, flow) add(0, 0, dx, dy, t0, t1, flow) end
        Style.river = function(dx, dy, t0, t1, _, _, _, _, _, flow, leaving, bend)
            local ix, iy = dx, dy
            if bend ~= 0 then ix, iy = bend * dy, -bend * dx end
            add(0, 0, ix, iy, t0, 0, flow)
            add(0, 0, dx, dy, 0, t1, leaving)
        end
        local ok, err = pcall(function()
            where = "board"; Renderer.drawBeams(view)
            where = "ring"; Renderer.drawHoles(view)
            where = "piece"; Renderer.drawPieces(view)
        end)
        Style.beam, Style.beamThrough, Style.river = beam, through, river
        assert(ok, err)
        return all
    end
    local function apart(a, b) return math.abs((a - b + PERIOD / 2) % PERIOD - PERIOD / 2) end
    -- A Light, a booster, a mirror, an Orb, a Prism, a mirror the other way, and a ring at the end
    local function longWay()
        local view = newView()
        view.grid.holes = { { x = 14, y = 3, entryDir = "E", target = { r = 1, g = 0, b = 0 } } }
        Board.decode("1;2,2,SOURCE,RE;5,2,BOOSTER,WEN,1,0,0;8,2,MIRROR,NE;8,5,ORB,E;11,5,PRISM,WNES;11,3,MIRROR,NW", view.grid)
        solve(view, Solver.LAMP)
        return view
    end

    it("swells run on without a jump: from cell to cell, around mirrors, through pieces and into rings", function()
        local view = longWay()
        for _, time in ipairs({ 1, 7.3, 3600, 36001.7 }) do
            view.time = time
            local edges, middles, count = {}, {}, { board = 0, piece = 0, ring = 0 }
            for _, p in ipairs(everyStretch(view)) do
                count[p.where] = count[p.where] + 1
                local cell = ("%.0f,%.0f"):format(p.x, p.y)
                -- Where in the pattern both edges of its cell and the middle are, for this stretch
                for t = -0.5, 0.5, 0.5 do
                    local place = t == 0 and cell or ("%.1f,%.1f,%d,%d"):format(p.x + p.dx * t, p.y + p.dy * t, p.dx, p.dy)
                    local at, seen = t - p.flow, t == 0 and middles or edges
                    if t ~= 0 or view.grid.cells[cell] then
                        assert(not seen[place] or apart(seen[place], at) < 1e-6, time .. " s: a jump at " .. place .. " in the " .. p.where)
                        seen[place] = at
                    end
                end
            end
            assert(count.board >= 18 and count.piece >= 6 and count.ring == 1, "not everything was looked at")
            for cell in pairs(view.grid.cells) do assert(middles[cell], "no light in " .. cell) end
        end
    end)

    it("swells move on as evenly after an hour as at the start, and are where they would be", function()
        local view = longWay()
        local function at(time) view.time = time; return everyStretch(view) end
        local first, later = at(2), at(3602)                -- 9360 cells: 195 times the pattern
        for i, p in ipairs(first) do assert(apart(p.flow, later[i].flow) < 1e-6, "somewhere else after an hour") end
        local a, b = at(3600), at(3600 + 1 / 60)
        for i, p in ipairs(a) do assert(approx(b[i].flow - p.flow, Style.FLOW / 60, 1e-6), "a step of another size") end
    end)

    it("swells don't notice what changes elsewhere, nor a machine that blinks", function()
        local function along(board)
            local view = newView(); view.grid.holes = {}
            Board.decode(board, view.grid); solve(view, Solver.LAMP)
            return view.beams
        end
        local pair = "1;2,5,SOURCE,RE;9,5,MIRROR,NE;4,12,SOURCE,GE;7,12,BOOSTER,WEN"
        local one, two = along(pair .. ",1,0,0"), along(pair .. ",0,1,0;14,2,SOURCE,BS;12,16,ORB,E")
        assert(Solver.intensity(one["8,12,E"]) < 0.012 and Solver.intensity(two["8,12,E"]) > 1, "red glass should stop green light")
        for key, b in pairs(one) do if b.along and two[key] then assert.equal(b.along, two[key].along, key) end end
        assert(approx(one["8,12,E"].along - one["4,12,E"].along, 4) and approx(one["9,6,S"].along - one["2,5,E"].along, 8))
    end)

    it("swells follow the shortest way where light comes together, and always the same one", function()
        for _ = 1, 5 do
            local view = newView(); view.grid.holes = {}
            Board.decode("1;2,5,SOURCE,RE;8,5,ORB,E;8,3,SOURCE,GS;8,7,SOURCE,BN", view.grid); solve(view, Solver.LAMP)
            assert.equal(2, view.beams["8,5,E"].along - view.beams["8,3,S"].along)       -- 8,7 is as near
        end
        -- Light in a ring of Orbs comes back to where it was
        local view = newView(); view.grid.holes = {}
        Board.decode("1;2,5,SOURCE,RE;5,5,ORB,E;9,5,MIRROR,NE;9,9,MIRROR,NW;5,9,MIRROR,NE", view.grid); solve(view, Solver.LAMP)
        assert.equal(3, view.beams["5,5,E"].along - view.beams["2,5,E"].along)
        assert.equal(15, view.beams["5,9,N"].along - view.beams["2,5,E"].along)
    end)

    it("swells leave a beam about as wide as its light is strong, rise slowly and fall off in front, and start over without a jump", function()
        local sum, count, steep, gentle = 0, 0, 0, 0
        for flow = 0, 383, 7.3 do
            local was
            for s = 0, 47.95, 0.05 do
                local w = Style.swellAt(s, flow)
                assert(w > -0.25 and w < 0.75, "too thin or too thick: " .. w); sum, count = sum + w, count + 1
                if was then steep, gentle = math.max(steep, was - w), math.max(gentle, w - was) end
                was = w
            end
        end
        assert(math.abs(sum / count) < 0.1, "wider than its light on average: " .. sum / count)
        assert(steep > 1.3 * gentle, "steep " .. steep .. ", gentle " .. gentle)
        assert(approx(Style.swellAt(7, 100), Style.swellAt(7 + PERIOD, 100 + 384), 1e-6), "a jump where it starts again")
    end)

    it("swells are the same in the shader as without it", function()
        local f = assert(io.open("game/shaders.lua")); local src = f:read("*a"):gsub("\r", ""); f:close()
        local body = assert(src:match("float swellAt%(float s, float clock%)%s*{(.-)\n}"))
        body = body:gsub("float front = (.-), q = (.-), up = (.-);", "local front = %1; local q = %2; local up = %3;"):gsub("float ", "local ")
        local env = { sin = math.sin, min = math.min, fract = function(x) return x % 1 end, swells = 1,
            smoothstep = function(a, b, x) x = math.max(0, math.min(1, (x - a) / (b - a))); return x * x * (3 - 2 * x) end }
        local inShader = setfenv(assert(loadstring("return function(s, clock) " .. body .. " end")), env)()
        for _, flow in ipairs({ 0, 17.3, 200, 383 }) do
            for s = 0, 2 * PERIOD, 0.07 do assert(approx(inShader(s, flow), Style.swellAt(s, flow), 1e-4), "different at " .. s) end
        end
    end)

    it("a beam of motes is even: its width is its strength. Without motes it swells gently", function()
        local Energy = require "game.energy"
        local real = Energy.shows
        for _, motes in ipairs({ true, false }) do
            Energy.shows = function() return motes end
            local least, most = 9, -9
            Style.swells(Energy.swells({}))
            for s = 0, 47.9, 0.1 do local w = Style.swellAt(s, 11); least, most = math.min(least, w), math.max(most, w) end
            if motes then assert(approx(least, 0) and approx(most, 0)) else assert(most - least > 0.3) end
        end
        Energy.shows = real; Style.swells(1)
    end)

    it("what is far outside the screen isn't drawn, and all that can be seen is", function()
        local view, drawn, real, beam = newView(), {}, Pieces.draw, Style.beam
        view.grid.holes, view.grid.room = {}, 8
        for x = -6, 22, 4 do for y = -6, 26, 4 do view.grid:place(x, y, { type = "SOURCE", config = { color = "R", dir = "E" } }) end end
        solve(view, Solver.LAMP)
        view.cam.play = { x = 0, y = 0, w = 200, h = 300 }; view.cam.x, view.cam.y, view.cam.cs = -40, -40, 40
        Pieces.draw = function(_, _, cx, cy) drawn[#drawn + 1] = { cx, cy } end
        local beams = 0; Style.beam = function(cx, cy) beams = beams + 1; assert(cx > -140 and cx < 340 and cy > -140 and cy < 440) end
        record(); local ok, err = pcall(function() Renderer.drawBeams(view); Renderer.drawPieces(view) end)
        Pieces.draw, Style.beam = real, beam; assert(ok, err)
        local seen = 0
        for _, p in ipairs(drawn) do if p[1] > -20 and p[1] < 220 and p[2] > -20 and p[2] < 320 then seen = seen + 1 end end
        local want = 0
        for key in pairs(view.grid.cells) do
            local x, y = key:match("(-?%d+),(-?%d+)"); local cx, cy = -40 + (x - 0.5) * 40, -40 + (y - 0.5) * 40
            if cx > -20 and cx < 220 and cy > -20 and cy < 320 then want = want + 1 end
        end
        assert.equal(want, seen); assert(want >= 2 and #drawn < 25 and beams > 5, want .. " " .. #drawn .. " " .. beams)
    end)

    it("the light around a beam ends softly where a piece, a mirror or a ring takes it in", function()
        local view, real, ends = longWay(), Style.beam, {}
        Style.beam = function(cx, cy, _, _, _, _, cs, _, _, _, _, _, to)
            local x, y = math.floor((cx - view.cam.x) / cs) + 1, math.floor((cy - view.cam.y) / cs) + 1
            if to < 9 then ends[#ends + 1] = x .. "," .. y .. " " .. to end
        end
        record()
        local ok, err = pcall(Renderer.drawBeams, view)
        Style.beam = real
        assert(ok, err)
        table.sort(ends)
        -- The Prism, a mirror, the ring from the square before it on, the booster, another mirror, the Orb
        assert.equal("10,5 0.62, 11,4 1, 13,3 0.64, 14,3 -0.36, 4,2 0.62, 7,2 1, 8,4 0.62", table.concat(ends, ", "))
    end)

    it("light in a ring is flat with reduced motion too", function()
        local view = longWay()
        view.prefs = { calm = true }
        for _, p in ipairs(everyStretch(view)) do assert(not p.flow, "a swell in the " .. p.where) end
    end)

    -- What is drawn of the beams of a board: key -> its stretches, each { t0, t1, stop }, and the view
    local function stretches(board, shapes, holes)
        local view, found, real = newView(), {}, Style.beam
        view.grid.holes = holes or {}
        view.prefs = { shapes = shapes }
        Board.decode(board, view.grid)
        solve(view, Solver.LAMP)
        Style.beam = function(cx, cy, dx, dy, t0, t1, cs, _, _, _, _, stop)
            if t1 <= t0 then return end
            local x, y = math.floor((cx - view.cam.x) / cs) + 1, math.floor((cy - view.cam.y) / cs) + 1
            local key = x .. "," .. y .. "," .. (dx == 1 and "E" or dx == -1 and "W" or dy == 1 and "S" or "N")
            found[key] = found[key] or {}
            table.insert(found[key], { t0 = t0, t1 = t1, stop = stop })
        end
        record()
        local ok, err = pcall(Renderer.drawBeams, view)
        Style.beam = real
        assert(ok, err)
        return found, view
    end
    -- Where the one stretch is that ends in a collision, for beams going this way in row 5
    local function stopIn(s, d)
        local at
        for key, list in pairs(s) do
            local x, y, way = key:match("(%d+),(%d+),(%a)")
            if way == d and y == "5" then
                for _, p in ipairs(list) do
                    if p.stop and approx(p.t1, p.stop) then
                        assert(not at, "two collisions")
                        assert(p.t1 <= p.stop + 1e-6, "goes on past where they meet")
                        at = tonumber(x) + (d == "E" and 1 or -1) * p.stop
                    end
                end
            end
        end
        return at
    end

    it("that run into each other stop in the middle, without a gap and without overlapping", function()
        for x = 3, 16 do                -- the light on the right, 0 to 13 cells between them
            local s, view = stretches("1;2,5,SOURCE,RE;" .. x .. ",5,SOURCE,GW")
            local red, green = stopIn(s, "E"), stopIn(s, "W")
            assert(red and approx(red, (2 + x) / 2) and approx(green, red), x .. ": not in the middle")
            local all = {}
            for key, list in pairs(s) do
                local cell, _, d = key:match("(%d+),(%d+),(%a)")
                local way = d == "E" and 1 or -1
                for _, p in ipairs(list) do
                    local a, b = cell + way * p.t0, cell + way * p.t1
                    all[#all + 1] = { math.min(a, b), math.max(a, b), d }
                end
            end
            table.sort(all, function(a, b) return a[1] < b[1] end)
            -- From point to point: what is before that is drawn with the piece
            assert(approx(all[1][1], 2 + Pieces.LEAVE) and approx(all[#all][2], x - Pieces.LEAVE), x .. ": doesn't reach from one to the other")
            for i, p in ipairs(all) do
                assert(i == 1 or approx(all[i - 1][2], p[1]), x .. ": a gap or an overlap at " .. p[1])
                assert(p[3] == (p[1] < red - 1e-6 and "E" or "W"), x .. ": the wrong color at " .. p[1])
            end
            assert.equal(1, view.contacts.n)
            assert(approx(view.contacts[1].x, red - 0.5) and approx(view.contacts[1].y, 4.5), x .. ": sparks somewhere else")
            assert(view.contacts[1].one ~= view.contacts[1].two, "both sparks in one color")
        end
    end)

    it("that run into each other reach there, however faint", function()
        -- Three Orbs in a row leave so little that it is hardly there before they meet
        local s, view = stretches("1;1,5,SOURCE,RE;2,5,ORB,NES;3,5,ORB,NES;4,5,ORB,NES;11,5,ORB,E;13,5,SOURCE,GW")
        assert.equal(1, view.contacts.n)
        local red, green = stopIn(s, "E"), stopIn(s, "W")
        assert(red and approx(red, green), "one of them runs into nothing")
    end)

    it("that run into each other do so in the same place, whichever is looked at first", function()
        local boards = { "1;2,2,SOURCE,RE;7,2,MIRROR,NE;7,7,SOURCE,BN", "1;2,5,SOURCE,GE;12,5,ORB,NSW;13,5,SOURCE,BW" }
        for _, board in ipairs(boards) do
            local _, view = stretches(board)
            local c = view.contacts[1]
            local was = { c.x, c.y, c.strongOne, c.strongTwo }
            local all = {}
            for key, b in pairs(view.beams) do all[#all + 1] = { key, b } end
            for turn = 1, 6 do
                table.sort(all, function(a, b) return (turn % 2 == 0) == (a[1]:reverse() < b[1]:reverse()) and a[1] ~= b[1] end)
                view.beams = {}
                for i = 1, #all do local e = all[(i * (2 * turn - 1)) % #all + 1]; view.beams[e[1]] = e[2] end
                for _, e in ipairs(all) do view.beams[e[1]] = e[2] end
                record(); Renderer.drawBeams(view)
                assert.equal(1, view.contacts.n)
                c = view.contacts[1]
                for i, v in ipairs({ c.x, c.y, c.strongOne, c.strongTwo }) do assert(approx(was[i], v), board .. ": moved") end
            end
        end
    end)

    it("where beams run into each other is worked out once for a frame, and again when anything is new", function()
        local _, view = stretches("1;2,5,SOURCE,RE;6,5,SOURCE,GW")
        local looked, real = 0, view.grid.getHole
        view.grid.getHole = function(...) looked = looked + 1; return real(...) end
        local function cost(fn) looked = 0; fn(); return looked end
        record()
        local fresh = cost(function() Renderer.drawBeams(view) end)
        Renderer.update(view, 0.016)
        local after = cost(function() Renderer.drawBeams(view) end)
        local again = cost(function() Renderer.drawBeams(view) end)
        assert(after < fresh, "worked out twice"); assert.equal(fresh, again)
        -- Another board drawn in between has places of its own
        local _, other = stretches("1;2,9,SOURCE,RE;8,9,SOURCE,GW")
        Renderer.update(view, 0.016); Renderer.drawBeams(other); Renderer.drawBeams(view)
        assert.equal(1, other.contacts.n); assert(approx(other.contacts[1].y, 8.5))
        assert.equal(1, view.contacts.n); assert(approx(view.contacts[1].y, 4.5))
    end)

    -- With a shader that notes what it is sent: every draw as { n, one = is it for a single stretch, the numbers }
    local data = {}
    local function sent(fn)
        local g, real, module = love.graphics, Shaders.get, love.data
        local draws, using, from = {}, nil, nil
        local saved = { g.newMesh, g.drawInstanced, g.getShader, g.setShader }
        Shaders.get = function(name)
            if not name:find("^beam") then return nil end
            return { name = name, send = function(_, what, d, at, size)
                if what == "swells" then return end
                assert.equal("stretches", what); assert.equal(0, at); assert.equal(0, size % 80)
                from = { d = d, size = size }
            end }
        end
        love.data = { newByteData = function() return { setFloat = function(_, at, ...)
            for i, v in ipairs({ ... }) do data[at / 4 + i] = v end
        end } end }
        g.newMesh = function() return { setVertexMap = function() end, setVertex = function() error("a mesh is written to") end } end
        g.getShader = function() return using end
        g.setShader = function(s) using = s end
        g.drawInstanced = function(_, n)
            assert.equal(from.size, n * 80)
            local e = { n = n, one = using.name == "beam_one" }
            for i = 1, n * 20 do e[i] = data[i] end
            draws[#draws + 1] = e
        end
        Style.beginFrame()
        local ok, err = pcall(fn, draws)
        g.newMesh, g.drawInstanced, g.getShader, g.setShader = saved[1], saved[2], saved[3], saved[4]
        Shaders.get, love.data = real, module
        Style.beginFrame()
        assert(ok, err)
        return draws
    end

    it("colors that come together in an Orb are one fill: each has a way to every point, and leaves as the mix, as wide as the beam", function()
        local r, g = { r = 2, g = 0, b = 0, along = 1 }, { r = 0, g = 1, b = 0, along = 1 }
        local way, combine, combines, river = Style.way, Style.combine, Style.combines, Style.river
        for _, outs in ipairs({ { "E" }, { "E", "S" } }) do
            local ways, fills, out = {}, {}, { r = 2 / #outs, g = 1 / #outs, b = 0, along = 2 }
            Style.way = function(...) ways[#ways + 1] = { ... } end
            Style.combine = function(...) fills[#fills + 1] = { ... } end
            Style.combines = function() return true end
            Style.river = function() error("that is for one color") end
            record()
            local ok, err = pcall(Pieces.draw, "ORB", { outputs = outs }, 0, 0, 44, { light = { into = { N = g, W = r }, out = { E = out, S = outs[2] and out } } })
            Style.way, Style.combine, Style.combines, Style.river = way, combine, combines, river
            assert(ok, err); assert.equal(1, #fills); assert.equal(2 * #outs, #ways)
            local reach, s, c, I, flats = unpack(fills[1])
            assert(approx(reach, 0.38) and s == 44 and c == Style.light(2, 1, 0))
            assert(flats[2] > flats[1] and flats[1] == flats[4] and (flats[3] == flats[2]) == (outs[2] ~= nil), "the glass is further in where it has a point")
            for i, w in ipairs(ways) do
                local from = i <= #outs and g or r
                assert.equal(from, w[8]); assert.equal(i % #outs == 0, w[9])                   -- a color is there once, however many ways it has
                local into, leaves = Style.beamWidth(Solver.intensity(from) * math.exp(-0.15 * 0.62)) / 2, Style.beamWidth(I) / 2
                assert(approx(w[5], into - Style.throat(into, 0)) and approx(w[6], leaves - Style.throat(leaves, 0, true)))
                assert(approx(I, 3 / #outs * math.exp(-0.15 * 0.36)))
            end
        end
    end)

    it("light in a mixer opens in the glass and is as wide as the beam at both ends, and a stronger one takes more of the glass", function()
        local f = assert(io.open("game/shaders.lua")); local src = f:read("*a"):gsub("\r", ""); f:close()
        local body = assert(src:match("float plume%(float along, vec3 wide%)%s*{(.-)\n}"))
        local plume = setfenv(assert(loadstring("return function(along, wide) " .. body .. " end")), { min = math.min, mix = function(a, b, k) return a + (b - a) * k end,
            smoothstep = function(a, b, x) x = math.max(0, math.min(1, (x - a) / (b - a))); return x * x * (3 - 2 * x) end })()
        local was = 0
        for _, I in ipairs({ 0.05, 0.3, 1, 2, 8 }) do
            local wide = { x = Style.beamWidth(I) / 2, y = Style.plume(I), z = Style.beamWidth(2 * I) / 2 }
            assert(approx(plume(-0.38, wide), wide.x, 1e-6) and approx(plume(0.36, wide), wide.z, 1e-6))
            if I <= 1 then assert(wide.y > 1.3 * wide.x) end
            assert(wide.y >= was and 2 * wide.y < 0.45, "stays in the glass"); was = wide.y
            local before = plume(-0.38, wide)
            for t = -0.38, 0.36, 0.005 do local w = plume(t, wide); assert(math.abs(w - before) < 0.05, "a step at " .. t); before = w end
        end
    end)

    it("a beam gets as narrow as a piece where it goes in and comes out, by the same rule in the shader, in the piece and without a shader", function()
        local f = assert(io.open("game/shaders.lua")); local src = f:read("*a"):gsub("\r", ""); f:close()
        local body = assert(src:match("float throat%(float w, float off, float out_, float long_%)%s*{(.-)\n}"))
        local inShader = setfenv(assert(loadstring("return function(w, off, out_, long_) " .. body .. " end")), { max = math.max, mix = function(a, b, k) return a + (b - a) * k end,
            smoothstep = function(a, b, x) x = math.max(0, math.min(1, (x - a) / (b - a))); return x * x * (3 - 2 * x) end })()
        for _, I in ipairs({ 0.05, 0.3, 1, 1.5, 3, 8 }) do
            local w = Style.beamWidth(I) / 2
            for off = 0, 1.2, 0.01 do for _, long in ipairs({ Style.SHORT, Style.FUNNEL }) do
                assert(approx(inShader(w, off, 0, long), Style.throat(w, off, false, long), 1e-6) and approx(inShader(w, off, 1, long), Style.throat(w, off, true, long), 1e-6))
            end end
            assert(w - Style.throat(w, 0, true) < 0.165 and w - Style.throat(w, 0) < 0.205, "wider than a point or a flat side at " .. I)
            if I <= 1 then assert.equal(0, Style.throat(w, 0, true)); assert.equal(0, Style.throat(w, 0)) end
            assert(approx(Style.throat(w, 0.62, true, Style.SHORT), 0) and approx(Style.throat(w, 0.88, true), 0), "as wide as its light again")
            -- Between two pieces side by side it goes over from one to the other without a bulge
            local was
            for t = 0.38, 0.62, 0.01 do
                local now = w - Style.throat(w, t, true, Style.SHORT) - Style.throat(w, 1 - t, false, Style.SHORT)
                assert(not was or now >= was - 1e-9, "a bulge"); was = now
            end
        end
    end)

    it("a beam starts at the point of a piece and in the middle of a Mirror, and knows which pieces take it in", function()
        local view, real, seen = newView(), Style.beam, {}
        view.grid.holes = { { x = 13, y = 5, entryDir = "E", target = { r = 1, g = 0, b = 0 } } }
        Board.decode("1;2,5,SOURCE,RE;5,5,MIRROR,NE;5,8,ORB,E;6,8,BOOSTER,WEN;9,8,SOURCE,GE;12,5,SOURCE,RE;2,12,SOURCE,BE;4,12,WALL,glass", view.grid); solve(view, Solver.LAMP)
        Style.beam = function(cx, cy, dx, dy, t0, t1, cs, _, _, _, _, _, _, _, _, out, into, long)
            local x, y = math.floor((cx - view.cam.x) / cs) + 1, math.floor((cy - view.cam.y) / cs) + 1
            seen[x .. "," .. y] = ("%.2f %s %s %s"):format(t0, tostring(out), tostring(into), long == Style.SHORT and "short" or "long")
        end
        record(); local ok, err = pcall(Renderer.drawBeams, view); Style.beam = real; assert(ok, err)
        assert.equal("0.36 0 nil long", seen["2,5"]); assert.equal("-0.50 1 nil long", seen["3,5"]); assert.equal("-0.50 nil nil long", seen["4,5"])
        assert.equal("0.00 nil nil long", seen["5,5"]); assert.equal("-0.50 nil 1 long", seen["5,7"])
        assert.equal("0.36 0 1 short", seen["5,8"]); assert.equal("-0.50 nil nil long", seen["8,8"])                -- a Light takes nothing in
        assert.equal("0.36 0 nil short", seen["12,5"]); assert.equal("-0.50 1 nil short", seen["13,5"]); assert.equal("-0.50 1 nil long", seen["3,12"])
    end)

    it("without shaders colors come together in an Orb too: each at its side, and the mix over them", function()
        local red, green, both = Style.light(1, 0, 0), Style.light(0, 1, 0), Style.light(1, 1, 0)
        record()
        assert(not Style.combines())
        Pieces.draw("ORB", { outputs = { "E" } }, 0, 0, 44, { light = { into = { N = { r = 0, g = 1, b = 0 }, W = { r = 1, g = 0, b = 0 } }, out = { E = { r = 1, g = 1, b = 0 } } } })
        local first, last = {}, {}
        for i, c in ipairs(log.colors) do
            for name, want in pairs({ red = red, green = green, both = both }) do
                if approx(c[1], want[1]) and approx(c[2], want[2]) and approx(c[3], want[3]) then first[name], last[name] = first[name] or i, i end
            end
        end
        assert(first.red and first.green and last.both > last.red and last.both > last.green)
    end)
    -- A function of a shader that is a single return, as one of Lua
    local function ofShader(name, args)
        local f = assert(io.open("game/shaders.lua")); local src = f:read("*a"):gsub("\r", ""); f:close()
        local body = assert(src:match("float " .. name .. "%b()%s*(%b{})"), name):sub(2, -2):gsub("//[^\n]*", "")
        return setfenv(assert(loadstring("return function(" .. args .. ") " .. body .. " end")), { max = math.max, min = math.min, mix = function(a, b, k) return a + (b - a) * k end,
            smoothstep = function(a, b, x) x = math.max(0, math.min(1, (x - a) / (b - a))); return x * x * (3 - 2 * x) end })()
    end
    local RED_IN, GREEN_IN = { r = 4, g = 0, b = 0, along = 1 }, { r = 0, g = 0.02, b = 0, along = 1 }

    it("however large a mixer is drawn, its light reaches the beams outside, is as wide as they are there, and none of it is there twice", function()
        local way, combine, combines = Style.way, Style.combine, Style.combines
        local least, most
        for _, scale in ipairs({ 0.5, 0.8, 1, 1.12, 1.2 }) do
            local ways, fill = {}, nil
            Style.way = function(...) ways[#ways + 1] = { ... } end
            Style.combine = function(...) fill = { ... } end
            Style.combines = function() return true end
            record()
            local ok, err = pcall(Pieces.draw, "ORB", { outputs = { "E" } }, 0, 0, 44, { scale = scale, light = { into = { N = GREEN_IN, W = RED_IN }, out = { E = { r = 4, g = 0.02, b = 0, along = 2 } } } })
            Style.way, Style.combine, Style.combines = way, combine, combines
            assert(ok, err)
            local reach, leave = fill[1], fill[7]
            assert(reach * scale >= 0.38 - 1e-9 and leave * scale >= Pieces.LEAVE - 1e-9, "a gap at " .. scale)
            assert(reach >= 0.36 and leave >= 0.36, "it ends in the glass at " .. scale)
            if scale <= 1 then assert(approx(reach * scale, 0.38) and approx(leave * scale, Pieces.LEAVE), "twice at " .. scale) end
            least, most = least or ways[1][5] * scale, most or ways[2][6] * scale
            assert(approx(ways[1][5] * scale, least) and approx(ways[2][6] * scale, most), "another width at " .. scale)
            -- The faintest light is sent as 1: a phone keeps its color
            assert(approx(ways[1][10] * GREEN_IN.g, 1) and approx(ways[2][10] * RED_IN.r, 200))
        end
    end)

    it("the powers that make the glass of a mixer are never too large for a phone", function()
        local f = assert(io.open("game/shaders.lua")); local src = f:read("*a"); f:close()
        local side, round = tonumber(src:match("%* flats, 0%.0, ([%d.]+)%), q2")), tonumber(src:match("float r2 = min%(dot%(at, at%) %* 5%.536, ([%d.]+)%)"))
        assert(side ^ 14 > 1.05 and round ^ 7 > 1.05, "that is still outside of the glass"); assert(2 * side ^ 14 + round ^ 7 < 65504)
    end)

    it("light in a mixer gets narrower to the point without a notch and without a step to the beam outside, however strong", function()
        local plume, inPoint, inMouth = ofShader("plume", "along, wide"), ofShader("inPoint", "u, aside, w"), ofShader("inMouth", "v, aside, w")
        local function half(there) for a = 0, 0.5, 0.0005 do if there(a) < 0.5 then return a end end end
        for _, O in ipairs({ 0.05, 0.5, 1, 2, 3, 5, 6, 8, 16, 24 }) do
            local wide = { x = Style.edgeOf(O / 2, nil, -0.38), y = Style.plume(O / 2), z = Style.edgeOf(O, nil, 0.36) }
            local was
            for u = 0.24, 0.3601, 0.005 do
                local w = plume(u, wide)
                local now = half(function(a) return a > w and 0 or inPoint(u, a, w) end)
                assert(not was or math.abs(now - was) < 0.013, ("a step of %.3f at %.3f with %g"):format(now - (was or 0), u, O))
                assert(not was or wide.z > wide.y or now <= was + 1e-6, ("a notch at %.3f with %g"):format(u, O)); was = now
            end
            assert(approx(was, wide.z, 0.002), ("%.3f isn't as wide as the beam, %.3f, with %g"):format(was, wide.z, O))
            assert(inMouth(0.35, wide.x, wide.x) > 0.99, "all of it comes in"); assert.equal(0, inMouth(0.35, wide.x + 0.05, wide.x))
        end
    end)

    it("nothing narrows a beam at a Block, outside or in it; at a mixer without points both sides do", function()
        local real = Style.beam
        for kind, narrow in pairs({ WALL = false, ORB = true }) do
            local got
            Style.beam = function(...) got = { ... } end
            record(); local ok, err = pcall(Pieces.draw, kind, { outputs = {} }, 0, 0, 44, { light = { into = { W = RED_IN }, out = {} } }); Style.beam = real; assert(ok, err)
            assert.equal(narrow and 0 or nil, got[17]); assert.is_nil(got[16])
            -- Without shaders by that, with them by its lens
            local f = assert(io.open("game/shaders.lua")); local src = f:read("*a"); f:close()
            local exceptions = assert(src:match("if %((lens != 900%.0.-)%) radius %-= throat"))
            assert.equal(narrow, not exceptions:find("lens != " .. got[14] .. ".0", 1, true))
        end
    end)

    it("where two beams meet right in front of a point nothing opens at the point yet, and nothing changes further away", function()
        local opened = ofShader("opened", "off")
        assert.equal(0, opened(Pieces.LEAVE)); assert.equal(1, opened(0.5)); assert(opened(0.44) > 0.85)
        -- Without shaders: the trumpet begins as wide as the beam is there
        record()
        local polygon, seen = love.graphics.polygon, nil
        love.graphics.polygon = function(_, x0, y0, _, _, _, _, x3, y3) seen = math.abs(y0 - y3) / 100 end
        for _, I in ipairs({ 0.05, 1, 4, 8 }) do
            for _, stop in ipairs({ 0.44, 0.5 }) do
                Style.beam(0, 0, 1, 0, Pieces.LEAVE, stop, 100, I, Style.white, nil, 0, stop, 9, nil, nil, 0, nil, Style.SHORT)
                local w = Style.beamWidth(I * math.exp(-0.15 * Pieces.LEAVE)) / 2
                assert(seen <= 2 * (w - Style.throat(w, Pieces.LEAVE, true, Style.SHORT)) + 1e-6, "wider than the neck at " .. I)
            end
            Style.beam(0, 0, 1, 0, -0.5, 0.3, 100, I, Style.white, nil, 0, 0.3, 9); assert(approx(seen, 0.9 * Style.beamWidth(I)), "away from pieces as ever")
        end
        love.graphics.polygon = polygon
    end)

    it("without shaders the light in a mixer steps back as little as the beams, and is as faint as they are", function()
        local both = Style.light(1, 1, 0)
        for _, much in ipairs({ 1, 0.05 }) do
            record()
            Pieces.draw("ORB", { outputs = { "E" } }, 0, 0, 44, { dim = 0.3, light = { into = { N = { r = 0, g = much, b = 0 }, W = { r = much, g = 0, b = 0 } }, out = { E = { r = much, g = much, b = 0 } } } })
            local a = {}
            for _, c in ipairs(log.colors) do if approx(c[1], both[1]) and approx(c[2], both[2]) and approx(c[3], both[3]) then a[#a + 1] = c[4] end end
            local want, n = Style.beamAlpha(2 * much), 0
            for _, v in ipairs(a) do if approx(v, want) then n = n + 1 end end
            assert(n >= 2, "the light in the glass and the end of it at " .. much)
        end
    end)

    it("the light that runs when a level is solved is as narrow at a piece as the beam under it", function()
        local FinaleView = require "game.finale_view"
        local function ray(from, to, length, seen, hole)
            return { node = { type = from }, target = to and { type = to, into = 4, pass = 4, feed = 1, ins = { 4 } }, into = 4, length = length, seen = seen or length, hole = hole }
        end
        assert.equal(3, FinaleView.openings(ray("SOURCE", "ORB", 3))); assert.equal(7, FinaleView.openings(ray("SOURCE", "PRISM", 1)))
        assert.equal(1, FinaleView.openings(ray("SOURCE", "WALL", 3))); assert.equal(0, FinaleView.openings(ray("MIRROR", "MIRROR", 2)))
        assert.equal(1, FinaleView.openings(ray("ORB", "ORB", 3, 1.5)), "it ends where it meets another one")
        assert.equal(5, FinaleView.openings(ray("ORB", nil, 1, 1, {}))); assert.equal(1, FinaleView.openings(ray("ORB", nil, 4.5)))
        assert.equal(2, FinaleView.openings(ray("MIRROR", "BOOSTER", 3)))
        local f = assert(io.open("game/finale_view.lua")); local src = f:read("*a"):gsub("\r", ""); f:close()
        local line = assert(src:match("float r = (tint.-);\n")); local less = assert(src:match("    r %-= (.-);"))
        local at = assert(loadstring("local tint, s, kept, power, wake, crest, place, exp, throat = ... local r = " .. line .. " return r - (" .. less .. ")"))
        for _, I in ipairs({ 1, 3, 8 }) do
            local w = Style.beamWidth(I) / 2
            local function half(s, wake, out, into)
                return at({ a = w }, s, { x = 1 }, { x = 1, y = out, z = into, w = 0.5 }, wake, 0, { w = 3 }, math.exp, function(v, off, o, long) return Style.throat(v, off, o == 1, long) end)
            end
            local neck = w - Style.throat(w, 0.36, true)
            assert(half(0.36, 0, 1, 1) < neck + 0.06 and half(0.36, 1, 1, 1) < neck + 0.08, "a bar over the point with " .. I)
            assert(approx(half(1.5, 0.5, 1, 1), half(1.5, 0.5, 0, 0)), "as ever between them"); assert(half(2.64, 0, 1, 1) < half(2.64, 0, 1, 0) or I <= 1)
        end
    end)
    it("several boards in one frame: each is drawn by itself, in its own place, and no mesh is written to", function()
        local _, a = stretches("1;2,5,SOURCE,RE;6,5,ORB,E;9,5,SOURCE,GN")
        local _, b = stretches("1;2,3,SOURCE,BE")
        b.cam = { x = 1000, y = 0, cs = 10 }
        record()
        sent(function(draws)
            Renderer.drawBeams(a)
            assert.equal(1, #draws)
            local first = draws[1].n
            assert(first > 5 and not draws[1].one)
            for i = 0, first - 1 do assert(draws[1][i * 20 + 1] < 1000, "from another board") end
            Renderer.drawPieces(a)
            local singles = #draws - 1
            assert(singles > 1)
            for i = 2, #draws do assert(draws[i].one and draws[i].n == 1) end
            Renderer.drawBeams(b)
            local last = draws[#draws]
            assert.equal(singles + 2, #draws); assert(not last.one and last.n > 5)
            for i = 0, last.n - 1 do assert(last[i * 20 + 1] >= 1000 and approx(last[i * 20 + 3], 10), "from another board") end
            Renderer.drawBeams(a)
            assert.equal(first, draws[#draws].n)
        end)
    end)

    it("the front between two beams gives way to the waves that arrive, a little, and both stay together", function()
        local _, view = stretches("1;2,5,SOURCE,RE;9,5,SOURCE,GW")
        local least, most = 1, -1
        for i = 0, 200 do
            view.time = i * 0.13
            record()
            sent(function(draws)
                Renderer.drawBeams(view)
                local ends = {}
                for _, d in ipairs(draws) do
                    for k = 0, d.n - 1 do
                        local at = function(n) return d[k * 20 + n] end
                        local cs, way = view.cam.cs, at(3) > 0 and 1 or -1
                        if at(6) == at(12) then ends[way] = (at(1) - view.cam.x) / cs + 0.5 + way * at(12) end
                    end
                end
                assert(ends[1] and approx(ends[1], ends[-1], 1e-6), "not in the same place")
                least, most = math.min(least, ends[1] - 5.5), math.max(most, ends[1] - 5.5)
            end)
            assert(approx(view.contacts[1].x, 5), "for the rest of the game it stays where it is")
        end
        assert(least < -0.03 and most > 0.03 and least > -0.13 and most < 0.13, least .. " to " .. most)
        view.prefs.calm = true
        record(); sent(function() Renderer.drawBeams(view) end)
        assert.equal(0, view.contacts[1].push)
    end)

    it("more stretches than fit in one draw are all drawn, once each", function()
        local view, count = newView(), 0
        view.grid.holes = {}
        for y = 1, 20 do for x = 1, 16 do view.beams[x .. "," .. y .. ",E"] = { r = 1, g = 0, b = 0, along = x } end end
        record()
        local draws = sent(function() Renderer.drawBeams(view) end)
        local seen = {}
        for _, d in ipairs(draws) do
            count = count + d.n
            assert(d.n <= Shaders.MANY)
            for i = 0, d.n - 1 do seen[d[i * 20 + 1] .. "," .. d[i * 20 + 2]] = true end
        end
        local different = 0
        for _ in pairs(seen) do different = different + 1 end
        assert.equal(320, count); assert.equal(320, different); assert.equal(5, #draws)
    end)

    it("that run into each other open out without the shader too", function()
        local real, shapes = Shaders.get, 0
        Shaders.get = function() return nil end
        Style.beginFrame()
        local polygon = love.graphics.polygon
        love.graphics.polygon = function(...) shapes = shapes + 1; return polygon(...) end
        local view = newView(); view.grid.holes = {}
        Board.decode("1;2,5,SOURCE,RE;9,5,SOURCE,GW", view.grid); solve(view, Solver.LAMP)
        local ok, err = pcall(Renderer.drawBeams, view)
        love.graphics.polygon, Shaders.get = polygon, real
        Style.beginFrame()
        assert(ok, err); assert.equal(2, shapes)
    end)

    it("that run into each other: the brighter one pushes the other back", function()
        local s = stretches("1;2,5,SOURCE,GE;12,5,ORB,NSW;13,5,SOURCE,BW")
        local at = stopIn(s, "E")
        assert(at > 8 and at < 11.5, "stops at " .. at)
        assert(approx(stopIn(s, "W"), at))
    end)

    it("that run into each other do so around mirrors too, and not on one", function()
        -- 5 cells across, 7 down, 4 back: they meet 8 along, 3 cells below the first mirror
        local s = stretches("1;2,2,SOURCE,RE;7,2,MIRROR,NE;7,9,MIRROR,NW;3,9,SOURCE,BE")
        assert(s["6,2,E"] and s["7,2,S"] and approx(s["7,5,S"][#s["7,5,S"]].stop, 0))
        assert(s["7,9,N"] and s["6,9,E"] and approx(s["7,5,N"][#s["7,5,N"]].stop, 0))
        assert(not s["7,6,S"] and not s["7,9,W"] and not s["7,4,N"] and not s["7,2,W"], "goes on past the other one")
        local view
        s, view = stretches("1;2,2,SOURCE,RE;7,2,MIRROR,NE;7,7,SOURCE,BN")      -- halfway is the mirror
        assert.equal(1, view.contacts.n)
        local c = view.contacts[1]
        assert(approx(math.abs(c.x - 6.5) + math.abs(c.y - 1.5), 0.35), "on the mirror, or too far from it")
    end)

    it("that run into each other: no piece takes light in where it sends light out", function()
        -- The rules know nothing of collisions, so this has to stay true
        for kind, config in pairs({ SOURCE = { color = "R", dir = "E" }, ORB = { outputs = { "E", "S" } },
            PRISM = { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" }, BOOSTER = { passFace = "W", feedFace = "N", exitFace = "E" } }) do
            local inputs = { W = { r = 1, g = 1, b = 1 }, N = { r = 0, g = 1, b = 0 } }
            local before = Solver.through(kind, config, inputs, { r = 0.5, g = 0.5, b = 0.5 })
            assert(before.E, kind)
            inputs.E = { r = 0, g = 0, b = 5 }
            local after = Solver.through(kind, config, inputs, { r = 0.5, g = 0.5, b = 0.5 })
            for f, b in pairs(before) do assert(approx(b.r, after[f].r) and approx(b.g, after[f].g) and approx(b.b, after[f].b), kind .. " " .. f) end
        end
    end)

    it("that end in a ring between them don't run into each other", function()
        local s, view = stretches("1;4,5,SOURCE,RE;6,5,SOURCE,GW", nil, { { x = 5, y = 5, entryDir = "E", target = { r = 1, g = 0, b = 0 } } })
        assert(not stopIn(s, "E") and not stopIn(s, "W")); assert.equal(0, view.contacts.n)
    end)

    it("alone, or crossing another one, just go on", function()
        local s, view = stretches("1;2,5,SOURCE,RE;9,9,SOURCE,GN;12,2,SOURCE,BS")
        assert(not stopIn(s, "E") and s["12,5,E"] and s["9,5,N"]); assert.equal(0, view.contacts.n)
    end)

    it("stop with shapes on as well, and so do the shapes", function()
        local at, real = {}, Style.symbol
        Style.symbol = function(ch, x, ...) at[#at + 1] = { ch, x }; return real(ch, x, ...) end
        local ok, s, view = pcall(stretches, "1;2,5,SOURCE,RE;9,5,SOURCE,GW", true)
        Style.symbol = real
        assert(ok, s); assert(#at > 4)
        for _, e in ipairs(at) do
            local x = (e[2] - view.cam.x) / view.cam.cs + 0.5
            assert(e[1] == "R" and x < 5.5 or e[1] == "G" and x > 5.5, e[1] .. " at " .. x)
        end
        assert(approx(stopIn(s, "E"), 5.5) and approx(stopIn(s, "W"), 5.5))
    end)

    it("are flat with reduced motion, on the board and inside pieces", function()
        for _, calm in ipairs({ false, true }) do
            local view, real, drawn, even = newView(), Style.beam, 0, 0
            view.prefs = { calm = calm }
            Board.decode("1;2,5,SOURCE,RE;7,5,MIRROR,NE;7,9,ORB,E", view.grid)
            solve(view, Solver.LAMP)
            Style.beam = function(_, _, _, _, _, _, _, _, _, flow) drawn = drawn + 1; if not flow then even = even + 1 end end
            record()
            local ok, err = pcall(function() Renderer.drawBeams(view); Renderer.drawPieces(view) end)
            Style.beam = real
            assert(ok, err)
            assert(drawn > 8 and even == (calm and drawn or 0), even .. " of " .. drawn .. " are flat")
        end
    end)

    it("beam colours stay distinguishable", function()
        local set = { Style.light(1,0,0), Style.light(0,1,0), Style.light(0,0,1),
                      Style.light(1,1,0), Style.light(1,0,1), Style.light(0,1,1) }
        for i = 1, #set do
            for j = i + 1, #set do
                local d = 0
                for k = 1, 3 do d = d + math.abs(set[i][k] - set[j][k]) end
                assert(d > 0.45, "colours " .. i .. " and " .. j .. " are too close")
            end
        end
    end)

end)

describe("Particles", function()

    it("never exceed the pool and all expire", function()
        Particles.clear()
        local how = { from = 0.5, slow = 1, fast = 2, short = 0.3, long = 0.6, small = 0.05, big = 0.05, alpha = 1 }
        for _ = 1, 100 do Particles.ring(1, 1, { 1, 1, 1 }, 20, how, 1) end
        assert(Particles.count() <= 240)
        for _ = 1, 60 do Particles.update(0.05) end
        assert.equal(0, Particles.count())
        Particles.ring(1, 1, { 1, 1, 1 }, 5, how, 1)
        assert.equal(5, Particles.count())
        Particles.clear()
    end)

end)

describe("Layout", function()

    local function inside(a, b)
        return a.x >= b.x - 0.01 and a.y >= b.y - 0.01
           and a.x + a.w <= b.x + b.w + 0.01 and a.y + a.h <= b.y + b.h + 0.01
    end

    it("controls fit, are at least 44pt and don't overlap, from small phones to iPads", function()
        -- With what a notch and the line at the bottom take away
        for _, size in ipairs({ { 320, 568 }, { 375, 667 }, { 390, 766 }, { 430, 850 }, { 768, 1024 }, { 1024, 1366 } }) do
            local w, h = size[1], size[2]
            local L = Layout.compute(w, h, 16, 20)
            local screen, groups = { x = 0, y = 0, w = w, h = h }, { L.tray, { L.home, L.reset } }
            groups[#groups + 1] = { L.resume, L.levels, L.other, L.gear, L.door }
            groups[#groups + 1] = { L.back, L.info, unpack(L.toggles) }; groups[#groups + 1] = { L.back, unpack(L.pages) }
            local dial = { L.back, L.middle }
            for i = 1, 10 do local x, y = Layout.ring(L, 1, i); dial[#dial + 1] = Layout.ringAt(L, 1, x, y); assert.equal("ring_" .. i, dial[#dial].id) end
            local doors = { L.back, L.waits, unpack(L.doors) }
            for _, page in ipairs({ dial, doors }) do
                for _, r in ipairs(L.chapters) do page[#page + 1] = r end
                page[#page + 1] = L.endless
                groups[#groups + 1] = page
            end
            assert.equal(5, #L.chapters); assert.equal(3, #L.toggles)
            -- The chapters are in the middle, with the endless puzzles behind them and before those are there
            local function middle(a, b) return (a.x + b.x + b.w) / 2 end
            assert(L.endless.there and math.abs(middle(L.chapters[1], L.endless) - w / 2) < 0.01)
            Layout.pages(L, false); assert(not L.endless.there and math.abs(middle(L.chapters[1], L.chapters[5]) - w / 2) < 0.01)
            Layout.pages(L, true); assert(math.abs(middle(L.chapters[1], L.endless) - w / 2) < 0.01)
            -- Everything that asks is on its glass, and the glass on the screen
            assert(inside(L.ask.panel, screen)); groups[#groups + 1] = L.ask
            for _, r in ipairs(L.ask) do assert(inside(r, L.ask.panel), r.id) end
            for _, types in ipairs({ { "MIRROR" }, { "MIRROR", "ORB", "PRISM", "BOOSTER" }, Layout.TRAY_TYPES }) do
                local level = Layout.compute(w, h, 7, 9, types)
                assert.equal(#types, #level.tray)
                groups[#groups + 1] = { level.hint, level.home, level.reset, level.skip, unpack(level.tray) }
                assert(level.play.y + level.play.h <= level.strip.y + 0.01 and level.strip.y + level.strip.h <= level.dock.y + 0.01)
                -- Solved: the way on in the middle, large, below the board, and the tray on both sides of it. No level has more than four
                if #types <= 4 then
                    local won = Layout.compute(w, h, 7, 9, types)
                    for _ = 1, 9 do Layout.makeRoom({ layout = won, won = {} }, 1 / 60) end
                    groups[#groups + 1] = { won.hint, won.home, won.reset, won.next, unpack(won.tray) }
                    assert(won.next.w >= 76 and won.next.h >= 76 and won.next.x + won.next.w / 2 == w / 2 and won.next.y >= won.strip.y)
                    local back = Layout.compute(w, h, 7, 9, types)
                    for i = 1, 18 do Layout.makeRoom({ layout = back, won = i <= 9 and {} or nil }, 1 / 60) end
                    for i, r in ipairs(back.tray) do assert.equal(level.tray[i].x, r.x); assert.equal(level.tray[i].w, r.w) end
                end
            end
            for _, group in ipairs(groups) do
                for i, r in ipairs(group) do
                    assert(inside(r, screen), r.id .. " is off screen at width " .. w)
                    assert(r.w >= 43.9 and r.h >= 43.9, r.id .. " is too small at width " .. w)
                    for j = i + 1, #group do
                        local o = group[j]
                        assert(o.x >= r.x + r.w - 0.01 or r.x >= o.x + o.w - 0.01
                            or o.y >= r.y + r.h - 0.01 or r.y >= o.y + o.h - 0.01, r.id .. " overlaps " .. o.id .. " at width " .. w)
                    end
                end
            end
        end
    end)

    it("the whole board fits the play area", function()
        local L = Layout.compute(390, 766, 16, 20)
        assert(L.fitCell * 16 <= L.play.w + 0.01)
        assert(L.fitCell * 20 <= L.play.h + 0.01)
    end)

end)

Ready.update = getReady

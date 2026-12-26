-- Headless tests for Chromatic Flow business logic and the new renderer.
-- Covers: Objects, Scoring, Session, Grid, Solver (core math), and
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

local Objects  = require "game.chromatic.objects"
local Scoring  = require "game.chromatic.scoring"
local Session  = require "game.chromatic.session"
local Grid     = require "game.chromatic.grid"
local Solver   = require "game.chromatic.solver"
local Style    = require "game.chromatic.style"
local Renderer = require "game.chromatic.renderer"

-- ── Helpers ──────────────────────────────────────────────────────────────────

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

-- ── Objects.applySource ───────────────────────────────────────────────────────

describe("Objects.applySource", function()

    it("R source emits red beam in emission direction", function()
        local outs, rho = Objects.applySource({ color = "R", dir = "E" }, 1.0)
        assert.equal(0, rho)
        assert(outs["E"], "expected east output")
        assert(approx(outs["E"].r, 1.0), "r=1")
        assert(approx(outs["E"].g, 0),   "g=0")
        assert(approx(outs["E"].b, 0),   "b=0")
    end)

    it("G source emits green beam", function()
        local outs = Objects.applySource({ color = "G", dir = "N" }, 0.5)
        assert(outs["N"])
        assert(approx(outs["N"].r, 0))
        assert(approx(outs["N"].g, 0.5))
        assert(approx(outs["N"].b, 0))
    end)

    it("B source emits blue beam", function()
        local outs = Objects.applySource({ color = "B", dir = "W" }, 2.0)
        assert(outs["W"])
        assert(approx(outs["W"].r, 0))
        assert(approx(outs["W"].g, 0))
        assert(approx(outs["W"].b, 2.0))
    end)

    it("zero gamma produces zero-intensity beam", function()
        local outs = Objects.applySource({ color = "R", dir = "E" }, 0)
        assert(outs["E"])
        assert(approx(outs["E"].r, 0))
    end)

    it("nil config returns empty outputs", function()
        local outs = Objects.applySource(nil, 1.0)
        local count = 0
        for _ in pairs(outs) do count = count + 1 end
        assert.equal(0, count)
    end)

end)

-- ── Objects.applyMirror ───────────────────────────────────────────────────────

describe("Objects.applyMirror", function()

    it("NW mirror: N→W redirect", function()
        local outs = Objects.applyMirror({ orient = "NW" }, { N = { r=1, g=0, b=0 } })
        assert(outs["W"], "should redirect to W")
        assert(approx(outs["W"].r, 1))
    end)

    it("NW mirror: W→N redirect", function()
        local outs = Objects.applyMirror({ orient = "NW" }, { W = { r=0, g=1, b=0 } })
        assert(outs["N"])
        assert(approx(outs["N"].g, 1))
    end)

    it("NE mirror: N→E redirect", function()
        local outs = Objects.applyMirror({ orient = "NE" }, { N = { r=0, g=0, b=1 } })
        assert(outs["E"])
        assert(approx(outs["E"].b, 1))
    end)

    it("SE mirror: S→E redirect", function()
        local outs = Objects.applyMirror({ orient = "SE" }, { S = { r=1, g=1, b=0 } })
        assert(outs["E"])
        assert(approx(outs["E"].r, 1))
        assert(approx(outs["E"].g, 1))
    end)

    it("reflects on both sides, two beams at once", function()
        local red, green = { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 }
        local outs = Objects.applyMirror({ orient = "NW" }, { N = red, S = green })
        assert(outs.W and outs.W.r == 1 and outs.W.g == 0, "red leaves west")
        assert(outs.E and outs.E.g == 1 and outs.E.r == 0, "green leaves east")
        assert(not outs.N and not outs.S)
        outs = Objects.applyMirror({ orient = "NE" }, { N = red, S = green })
        assert(outs.E and outs.E.r == 1 and outs.W and outs.W.g == 1, "the other diagonal swaps them")
    end)

    it("no side of a mirror is dead", function()
        for _, o in ipairs({ "NW", "NE", "SE", "SW" }) do
            for _, f in ipairs({ "N", "E", "S", "W" }) do
                local outs = Objects.applyMirror({ orient = o }, { [f] = { r = 1, g = 0, b = 0 } })
                assert(next(outs), o .. " from " .. f)
            end
        end
    end)
    it("nil inputs returns empty", function()
        local outs, rho = Objects.applyMirror({ orient = "NW" }, nil)
        assert.equal(0, rho)
        local count = 0
        for _ in pairs(outs) do count = count + 1 end
        assert.equal(0, count)
    end)

end)

-- ── Objects.applyOrb ──────────────────────────────────────────────────────────

describe("Objects.applyOrb", function()

    local R, G, B = { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 }, { r = 0, g = 0, b = 1 }

    it("one in and two out shares the light equally", function()
        local out, rho = Objects.applyOrb({ outputs = { "N", "E" } }, { W = R })
        assert(approx(out.N.r, 0.5) and approx(out.E.r, 0.5))
        assert(approx(rho, 1 / 5))
    end)

    it("three in and one out adds up to white, and nothing is lost", function()
        local out, rho = Objects.applyOrb({ outputs = { "E" } }, { N = R, W = G, S = B })
        assert(approx(out.E.r, 1) and approx(out.E.g, 1) and approx(out.E.b, 1))
        assert(approx(rho, 3 / 5))
    end)

    it("two in and two out mixes and splits at once", function()
        local out = Objects.applyOrb({ outputs = { "N", "E" } }, { W = R, S = { r = 0, g = 0.4, b = 0 } })
        for _, f in ipairs({ "N", "E" }) do assert(approx(out[f].r, 0.5) and approx(out[f].g, 0.2), f) end
    end)

    it("takes light on every side without an arrow, and on no other", function()
        for _, outs in ipairs({ { "N" }, { "E", "W" }, { "N", "E", "S" }, { "S", "W" } }) do
            local isOut = {}
            for _, f in ipairs(outs) do isOut[f] = true end
            for _, f in ipairs({ "N", "E", "S", "W" }) do
                local lit = next((Objects.applyOrb({ outputs = outs }, { [f] = R }))) ~= nil
                assert(lit == not isOut[f], table.concat(outs) .. " with light from " .. f)
            end
        end
    end)

    it("the mix leans towards the stronger beam, and looks like it", function()
        local function mix(r, b)
            local out = Objects.applyOrb({ outputs = { "E" } }, { W = { r = r, g = 0, b = 0 }, S = { r = 0, g = 0, b = b } }).E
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
            return (Solver.solve({ cells = {
                [x .. "," .. y] = { type = "SOURCE", config = { color = "R", dir = dir } },
                ["5,5"] = { type = "ORB", config = { outputs = { "N", "E" } } } }, gridW = 16, gridH = 20, minX = 1, minY = 1 }, 2))
        end
        assert(solve("N", 5, 8)["5,5,E"] and solve("E", 3, 5)["5,5,E"], "both flat sides")
        assert(not solve("S", 5, 3)["5,5,E"], "not against an arrow")
    end)

    it("reports its load, and survives having no arrows", function()
        local _, rho = Objects.applyOrb({ outputs = { "N" } }, { W = { r = 6, g = 0, b = 0 } })
        assert(rho > 1)
        assert(not next((Objects.applyOrb({ outputs = {} }, { W = R }))))
    end)

end)

-- ── Objects.applyBooster ──────────────────────────────────────────────────────

describe("Objects.applyBooster", function()

    local BOOST = { feedFace = "N", passFace = "W", exitFace = "E" }
    local function boost(beam, power) return Objects.applyBooster(BOOST, { W = { r = beam, g = 0, b = 0 }, N = { r = 0, g = 0, b = power } }) end

    it("power as bright as the beam doubles it, at any brightness", function()
        for _, I in ipairs({ 0.1, 1, 8 }) do
            local out, _, share = boost(I, I)
            assert(approx(out.E.r, 2 * I) and approx(out.E.b, 0) and approx(share, 1), "at " .. I)
        end
    end)

    it("adds weaker power as it is, and never more than doubles", function()
        assert(approx(boost(1, 0.25).E.r, 1.25))
        assert(approx(boost(1, 5).E.r, 2))
        assert(approx(boost(1, 0).E.r, 1))
        assert(approx(boost(0, 1).E.r, 0), "power alone makes no beam")
    end)

    it("shows in the width of the beam at every power level of a run", function()
        for _, gamma in ipairs({ 0.5, 1, 2, 3, 4 }) do
            local beams = Solver.solve({ cells = {
                ["1,5"] = { type = "SOURCE", config = { color = "G", dir = "E" } },
                ["3,5"] = { type = "BOOSTER", config = BOOST },
                ["3,3"] = { type = "SOURCE", config = { color = "R", dir = "S" } } }, gridW = 16, gridH = 20, minX = 1, minY = 1 }, gamma)
            local before, after = Style.beamWidth(Solver.intensity(beams["2,5,E"])), Style.beamWidth(Solver.intensity(beams["3,5,E"]))
            assert(after > before * 1.3, "power " .. gamma .. ": " .. before .. " to " .. after)
        end
    end)

end)

-- ── Objects.applyPrism ────────────────────────────────────────────────────────

describe("Objects.applyPrism", function()

    it("white input splits to R, G, B outputs", function()
        local config = {
            inputFace = "W",
            outputR   = "N",
            outputG   = "E",
            outputB   = "S",
        }
        local inputs = { W = { r=1, g=1, b=1 } }
        local outs, _ = Objects.applyPrism(config, inputs)
        assert(approx(outs["N"].r, 1), "R→N")
        assert(approx(outs["N"].g, 0))
        assert(approx(outs["E"].g, 1), "G→E")
        assert(approx(outs["S"].b, 1), "B→S")
    end)

    it("pure red input: only outputR face gets beam", function()
        local config = { inputFace="W", outputR="N", outputG="E", outputB="S" }
        local outs, _ = Objects.applyPrism(config, { W = { r=2, g=0, b=0 } })
        assert(approx(outs["N"] and outs["N"].r or 0, 2), "red goes to N")
        assert(not outs["E"] or approx(outs["E"].g, 0), "no green out")
        assert(not outs["S"] or approx(outs["S"].b, 0), "no blue out")
    end)

    it("wrong input face: all output channels are zero", function()
        -- Prism creates output table entries for configured faces but intensity is zero.
        local config = { inputFace="W", outputR="N", outputG="E", outputB="S" }
        local outs, _ = Objects.applyPrism(config, { N = { r=1, g=1, b=1 } })
        for _, face in ipairs({"N","E","S"}) do
            if outs[face] then
                assert(approx(outs[face].r + outs[face].g + outs[face].b, 0),
                    face .. " should have zero intensity")
            end
        end
    end)

end)

-- ── Scoring ───────────────────────────────────────────────────────────────────

describe("Scoring.match", function()

    it("perfect match returns 1", function()
        local beam   = { r=1, g=0, b=0 }
        local target = { r=1, g=0, b=0 }
        local score  = Scoring.match(beam, target)
        assert(approx(score, 1.0), "expected 1.0, got " .. tostring(score))
    end)

    it("orthogonal colors return 0", function()
        local beam   = { r=1, g=0, b=0 }
        local target = { r=0, g=1, b=0 }
        local score  = Scoring.match(beam, target)
        assert(approx(score, 0), "orthogonal should be 0, got " .. tostring(score))
    end)

    it("zero beam returns 0", function()
        assert.equal(0, Scoring.match({r=0,g=0,b=0}, {r=1,g=0,b=0}))
    end)

    it("nil beam returns 0", function()
        assert.equal(0, Scoring.match(nil, {r=1,g=0,b=0}))
    end)

    it("partial match is between 0 and 1", function()
        local beam   = { r=1, g=0.5, b=0 }
        local target = { r=1, g=0,   b=0 }
        local score  = Scoring.match(beam, target)
        assert(score > 0 and score < 1, "expected 0<score<1, got " .. tostring(score))
    end)

    it("custom cos_min threshold filters out weak matches", function()
        local beam   = { r=1, g=0, b=0 }
        local target = { r=0.5, g=0.5, b=0 }
        local strict = Scoring.match(beam, target, 0.99)
        assert(approx(strict, 0), "should fail strict threshold")
    end)

end)

describe("Scoring.strength", function()

    it("beam at threshold returns 1", function()
        -- default I_threshold = 1.0; I = 1+0+0 = 1 → strength = 1
        assert(approx(Scoring.strength({r=1,g=0,b=0}), 1.0))
    end)

    it("beam at 2x threshold is capped at CAP", function()
        -- I = 3, threshold = 1 → would be 3 but CAP = 3.0
        local s = Scoring.strength({r=3,g=0,b=0})
        assert(s <= 3.0, "should not exceed CAP")
    end)

    it("nil beam returns 0", function()
        assert.equal(0, Scoring.strength(nil))
    end)

end)

describe("Scoring.matchInfo", function()

    it("returns match and cosSim fields", function()
        local hole = { target={r=1,g=0,b=0}, cos_min=0.85, I_threshold=1.0 }
        local info = Scoring.matchInfo({r=1,g=0,b=0}, hole)
        assert(info.match ~= nil, "match field present")
        assert(info.cosSim ~= nil, "cosSim field present")
        assert(approx(info.cosSim, 1.0, 1e-4), "cosSim=1 for perfect match")
    end)

    it("no beam at hole returns match=0", function()
        local hole = { target={r=0,g=1,b=0} }
        local info = Scoring.matchInfo(nil, hole)
        assert.equal(0, info.match)
    end)

end)

-- ── Session ───────────────────────────────────────────────────────────────────

describe("Session.new", function()

    it("starts with gamma=0.5 and elapsed=0", function()
        local s = Session.new()
        assert(approx(s.gamma, 0.5))
        assert(approx(s.elapsed, 0))
        assert(approx(s.totalScore, 0))
        assert(not s.isOver)
    end)

end)

describe("Session.update gamma ramp", function()

    it("gamma increases linearly with time", function()
        local s = Session.new()
        Session.update(s, 10.0, 0, {})   -- advance 10 seconds, zero score
        -- gamma = 0.5 + 0.02 * 10 = 0.70
        assert(approx(s.gamma, 0.70, 1e-4),
            "expected 0.70, got " .. tostring(s.gamma))
    end)

    it("elapsed accumulates correctly", function()
        local s = Session.new()
        Session.update(s, 1.0, 0, {})
        Session.update(s, 2.5, 0, {})
        assert(approx(s.elapsed, 3.5, 1e-4))
    end)

end)

describe("Session.update score accumulation", function()

    it("totalScore integrates rate over time", function()
        local s = Session.new()
        Session.update(s, 2.0, 5.0, {})  -- 5.0 rate × 2.0 dt = 10.0
        assert(approx(s.totalScore, 10.0, 1e-4))
    end)

    it("peak score is tracked correctly", function()
        local s = Session.new()
        Session.update(s, 1.0, 3.0, {})
        Session.update(s, 1.0, 7.0, {})
        Session.update(s, 1.0, 5.0, {})
        assert(approx(s.peakScore, 7.0, 1e-4), "peak should be 7")
    end)

end)

describe("Session end detection", function()

    it("does not end within 30-second grace period", function()
        local s = Session.new()
        -- Build a peak, then drop to zero before 30s
        Session.update(s, 10.0, 10.0, {})
        Session.update(s, 5.0, 0, {})
        assert(not s.isOver, "should not end within grace period")
    end)

    it("isOver stays false when score is healthy after grace period", function()
        local s = Session.new()
        -- Advance past 30 second grace with healthy score
        Session.update(s, 35.0, 10.0, {})
        assert(not s.isOver)
    end)

end)

describe("Session: runs really end", function()

    -- Scores for a while, drops to `after`, and reports how long the run then lasts
    local function lastsAfterDrop(goodFor, after, step)
        local s = Session.new()
        while s.elapsed < goodFor do Session.update(s, step(), 2, {}) end
        local dropped = s.elapsed
        while not s.isOver and s.elapsed < dropped + 60 do Session.update(s, step(), after, {}) end
        return s.isOver and s.elapsed - dropped or nil
    end

    it("ten seconds after the light goes, at any frame rate", function()
        math.randomseed(5)
        local steps = {
            function() return 1 / 60 end,
            function() return 1 / 120 end,
            function() return 1 / 60 + (math.random() - 0.5) * 0.006 end,
            function() return 0.05 end,
        }
        for i, step in ipairs(steps) do
            local t = lastsAfterDrop(40, 0, step)
            assert(t and math.abs(t - 10) < 0.2, "frame pattern " .. i .. ": " .. tostring(t))
        end
    end)

    it("also when a trickle of score is left", function()
        assert(lastsAfterDrop(40, 0.1, function() return 1 / 60 end))
        assert.is_nil(lastsAfterDrop(40, 0.5, function() return 1 / 60 end))
    end)

    it("also when the light went out during the first 30 seconds", function()
        local t = lastsAfterDrop(12, 0, function() return 1 / 60 end)
        assert(t and math.abs(t - 28) < 0.2, tostring(t))   -- 18s of grace left, then 10
    end)

    it("scoring again calls off the countdown", function()
        local s = Session.new()
        for _ = 1, 40 do Session.update(s, 1, 2, {}) end
        assert.is_nil(Session.timeLeft(s))
        for _ = 1, 9 do Session.update(s, 1, 0, {}) end
        assert(approx(Session.timeLeft(s), 1, 1e-6))
        Session.update(s, 1, 2, {})
        assert.is_nil(Session.timeLeft(s))
        assert(not s.isOver)
    end)

    it("never before anything has scored", function()
        local s = Session.new()
        for _ = 1, 300 do Session.update(s, 1, 0, {}) end
        assert(not s.isOver)
    end)

end)

describe("Session.isCollapsed", function()

    it("returns false for vertex with no overload data", function()
        local s = Session.new()
        assert(not Session.isCollapsed(s, 1, 1))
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

describe("Grid.generateHoles", function()

    it("generates the requested number of holes", function()
        math.randomseed(42)
        local g = Grid.new()
        g:generateHoles(3)
        local holes = g:getHoles()
        assert.equal(3, #holes)
    end)

    it("holes have x, y, target, and entryDir fields", function()
        math.randomseed(99)
        local g = Grid.new()
        g:generateHoles(1)
        local h = g:getHoles()[1]
        assert(h.x and h.y, "hole has coords")
        assert(h.target, "hole has target color")
        assert(h.entryDir, "hole has entry direction")
    end)

end)

describe("Grid.generateHoles: every target can be scored", function()

    local V   = { N = { 0, -1 }, E = { 1, 0 }, S = { 0, 1 }, W = { -1, 0 } }
    local OPP = { N = "S", S = "N", E = "W", W = "E" }
    local MIX = { E = { "N", "W" }, N = { "W", "S" }, W = { "S", "E" }, S = { "E", "N" } }   -- as the game rotates them
    local ORIENT = { NE = "NE", EN = "NE", NW = "NW", WN = "NW", SE = "SE", ES = "SE", SW = "SW", WS = "SW" }

    local function free(g, x, y) return g:isInBounds(x, y) and not g:getHole(x, y) end

    local function scores(g, hole, cells)
        local _, _, delivered = Solver.solve({ cells = cells, holes = g.holes, gridW = 16, gridH = 20, minX = 1, minY = 1 }, 2)
        return Scoring.scoreRate(delivered[hole], hole) > 0
    end

    -- Lights feeding a piece that sends the target's colour out of (x, y) towards dir
    local function emitter(g, x, y, dir, need)
        if not free(g, x, y) then return nil end
        if #need == 1 then return { [x .. "," .. y] = { type = "SOURCE", config = { color = need[1], dir = dir } } } end
        local cells = { [x .. "," .. y] = { type = "ORB", config = { outputs = { dir } } } }
        for i, face in ipairs(MIX[dir]) do
            local sx, sy = x + V[face][1], y + V[face][2]
            if not free(g, sx, sy) then return nil end
            cells[sx .. "," .. sy] = { type = "SOURCE", config = { color = need[i], dir = OPP[face] } }
        end
        return cells
    end

    local function solvable(g, hole)
        local need = {}
        for _, c in ipairs({ { "r", "R" }, { "g", "G" }, { "b", "B" } }) do
            if hole.target[c[1]] > 0 then need[#need + 1] = c[2] end
        end
        local d = hole.entryDir
        local bx, by = hole.x - V[d][1], hole.y - V[d][2]
        if not free(g, bx, by) then return false end
        local cells = emitter(g, bx, by, d, need)
        if cells and scores(g, hole, cells) then return true end
        -- Otherwise bring it round a corner with a mirror
        for face, v in pairs(V) do
            if face ~= d and face ~= OPP[d] then
                for dist = 1, 4 do
                    cells = emitter(g, bx + v[1] * dist, by + v[2] * dist, OPP[face], need)
                    if cells and not cells[bx .. "," .. by] then
                        cells[bx .. "," .. by] = { type = "MIRROR", config = { orient = ORIENT[face .. d] } }
                        if scores(g, hole, cells) then return true end
                    end
                end
            end
        end
        return false
    end

    it("on 500 random boards, by building a working solution for each", function()
        math.randomseed(2024)
        local dirs = {}
        for board = 1, 500 do
            local g = Grid.new()
            g:generateHoles(4)
            for _, hole in ipairs(g.holes) do
                dirs[hole.entryDir] = true
                assert(solvable(g, hole), string.format("board %d: target at %d,%d entered going %s",
                    board, hole.x, hole.y, hole.entryDir))
            end
        end
        assert(dirs.N and dirs.E and dirs.S and dirs.W, "all four directions should still appear")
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
        local beams, rhoMap = Solver.solve(layout, 1.0)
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
        local beams, rhoMap = Solver.solve(layout, 0.5)
        assert(type(beams) == "table")
        assert(type(rhoMap) == "table")
    end)

    it("a target absorbs its light: nothing reaches a piece right behind it", function()
        for _, d in ipairs({ { "E", 1, 0 }, { "W", -1, 0 }, { "S", 0, 1 }, { "N", 0, -1 } }) do
            local dir, dx, dy = d[1], d[2], d[3]
            local hole = { x = 8, y = 10, entryDir = dir, target = { r = 1, g = 0, b = 0 } }
            local side = dx ~= 0 and "N" or "E"
            local behind = (8 + dx) .. "," .. (10 + dy)
            local beams, _, delivered = Solver.solve({
                cells = {
                    [(8 - dx) .. "," .. (10 - dy)] = { type = "SOURCE", config = { color = "R", dir = dir } },
                    [behind] = { type = "ORB", config = { outputs = { side } } },
                },
                holes = { hole }, gridW = 16, gridH = 20, minX = 1, minY = 1,
            }, 2.0)
            assert(delivered[hole] and delivered[hole].r > 1, dir .. ": the target still gets its light")
            assert(not beams[behind .. "," .. side], dir .. ": light leaked through the target")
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
            holes = {}, gridW = 16, gridH = 20, minX = 1, minY = 1,
        }
        for _, gamma in ipairs({ 0.5, 4, 40 }) do
            local beams, _, _, converged = Solver.solve(layout, gamma)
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
            holes = {}, gridW = 16, gridH = 20, minX = 1, minY = 1,
        }
        for _, gamma in ipairs({ 0.5, 4, 40 }) do
            local beams, _, _, converged = Solver.solve(layout, gamma)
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

local Layout    = require "game.chromatic.layout"
local Pieces    = require "game.chromatic.pieces"
local Glass     = require "game.chromatic.glass"
local Particles = require "game.chromatic.particles"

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
    grid.holes = { { x = 9, y = 5, entryDir = "E", target = { r = 1, g = 0, b = 0 }, cos_min = 0.85, I_threshold = 1 } }
    return {
        layout = layout, grid = grid, session = Session.new(), time = 1, configs = CONFIGS, anims = {},
        cam = { x = 0, y = layout.play.y, cs = 24 }, beams = {}, rhoMap = {}, delivered = {},
        rate = 0, best = 10, gameOver = false, gameOverTime = 0,
    }
end

local function solve(view, gamma)
    view.beams, view.rhoMap, view.delivered = Solver.solve(view.grid:toLayout(), gamma or 1)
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
        it(objType .. " draws and has a name and description", function()
            record()
            Pieces.draw(objType, CONFIGS[objType], 0, 0, 56)
            Pieces.draw(objType, CONFIGS[objType], 0, 0, 24, { broken = true, alpha = 0.5, scale = 0.9, angle = 0.3 })
            assert.equal(log.push, log.pop)
            local info = Pieces.INFO[objType]
            assert(info.label and info.name and info.text)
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
        assert(palest({ red, blue, { 5, 5, "BOOSTER" } }) < 0.75, "booster")       -- its cap is steel
        local target = { x = 8, y = 5, entryDir = "E", target = { r = 1, g = 0, b = 0 }, cos_min = 0.85, I_threshold = 1 }
        assert(palest({ red }, target) < 0.66, "target")
        Style.glowSpot = real
    end)

    it("orbs, boosters and mirrors take the colour of their beam", function()
        for _, objType in ipairs({ "ORB", "BOOSTER", "MIRROR" }) do
            drawn({ { 5, 5, objType }, { 4, 5, "SOURCE", { color = "B", dir = "E" } } })
            assert(used(BLUE), objType)
        end
    end)

    it("a piece right behind a lit target stays dark and doesn't wait for more light", function()
        local view = newView()
        view.grid.holes = { { x = 5, y = 5, entryDir = "E", target = { r = 1, g = 0, b = 0 }, cos_min = 0.85, I_threshold = 1 } }
        view.grid:place(4, 5, { type = "SOURCE", config = { color = "R", dir = "E" } })
        view.grid:place(6, 5, { type = "ORB", config = { outputs = { "E" } } })
        solve(view, 2)
        view.grid:remove(4, 5)          -- leaves only the orb to look at
        record()
        Renderer.drawPieces(view)
        assert(not used(RED), "lit by light the target absorbed")
        assert(not used(Style.warn, 0.3), "asking for a second beam")
    end)

    it("a broken piece goes dark", function()
        local view = drawn({ { 5, 5, "ORB" }, { 4, 5, "SOURCE", { color = "B", dir = "E" } } })
        view.grid:remove(4, 5)
        view.session.vertexStates["5,5"] = { overloadTime = 5, collapsed = true }
        record()
        Renderer.drawPieces(view)
        assert(not used(BLUE), "no light inside")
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
        drawn({ { 5, 5, "MIRROR", { orient = "NW" } }, { 5, 3, "SOURCE", { color = "R", dir = "S" } }, { 5, 7, "SOURCE", { color = "G", dir = "N" } } })
        local function tinted(c) return Style.hot(c) end
        assert(used(tinted(RED)) and used(tinted(GREEN)))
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
                    assert(far > 0.46 and flatness(pts, f) < 0.03, objType .. " has no point on " .. f)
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

    it("a booster's bolt is on its power side in every turn and mirror image", function()
        local OPP = { N = "S", S = "N", E = "W", W = "E" }
        for _, exit in ipairs({ "N", "E", "S", "W" }) do
            for _, feed in ipairs({ "N", "E", "S", "W" }) do
                if feed ~= exit and feed ~= OPP[exit] then
                    record()
                    Pieces.draw("BOOSTER", { passFace = OPP[exit], exitFace = exit, feedFace = feed }, 0, 0, 100)
                    local dx, dy = Style.dir(feed)
                    local pts, along, across = log.polys[#log.polys].pts, 0, 0      -- the bolt is drawn last
                    for i = 1, #pts, 2 do
                        along, across = along + pts[i] * dx + pts[i + 1] * dy, across + math.abs(pts[i] * dy - pts[i + 1] * dx)
                    end
                    assert(along / 3 > 25 and across / 3 < 12, exit .. " fed from " .. feed)
                end
            end
        end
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
        for _, c in ipairs({ ... }) do view.grid:place(c[1], c[2], { type = c[3] or "WALL", config = c[4] or {} }) end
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
        view.drag = { from = { x = 6, y = 5 }, type = "WALL", config = {}, x = 0, y = 0 }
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
            Pieces.draw("WALL", {}, 0, 0, 50, { joins = mask })
            assert.equal(log.push, log.pop)
        end
        local view = board({ 5, 5 }, { 6, 5 }, { 3, 5, "SOURCE", CONFIGS.SOURCE })
        drawChecked(view)
        view.drag = { from = { x = 5, y = 5 }, type = "WALL", config = {}, x = 50, y = 50 }
        drawChecked(view)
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
        for objType, apply in pairs({ MIRROR = Objects.applyMirror, ORB = Objects.applyOrb,
                PRISM = Objects.applyPrism, BOOSTER = Objects.applyBooster }) do
            local ins, outs = Pieces.ports(objType, CONFIGS[objType])
            local inputs = {}
            for _, f in ipairs(ins) do inputs[f] = lit end
            local expected = apply(CONFIGS[objType], inputs)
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

describe("Renderer.draw states", function()

    it("empty board shows the first hint", function()
        drawChecked(newView())
        assert(hasText("Drag a Light"))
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
        assert(Particles.count() > 0, "lighting a target throws sparks")
        drawChecked(view)
    end)

    it("selected piece shows its inspector", function()
        for _, objType in ipairs(Layout.TRAY_TYPES) do
            local view = newView()
            view.grid:place(3, 3, { type = objType, config = CONFIGS[objType] })
            view.selected = { x = 3, y = 3 }
            view.pressed = "delete"
            drawChecked(view)
            drawChecked(view)
            assert(hasText(Pieces.INFO[objType].text), objType .. " description missing")
        end
    end)

    it("a stale selection falls back to the tray", function()
        local view = newView()
        view.selected = { x = 3, y = 3 }
        drawChecked(view)
        assert(hasText("Mirror"))
    end)

    it("dragging: valid, invalid, over the dock, from the tray and from the board", function()
        for _, d in ipairs({
            { valid = true,  overTrash = false, from = { x = 3, y = 3 } },
            { valid = false, overTrash = false, from = { x = 3, y = 3 } },
            { valid = false, overTrash = true,  from = { x = 3, y = 3 } },
            { valid = true,  overTrash = false },
            { valid = false, overTrash = true },
        }) do
            local view = newView()
            view.grid:place(3, 3, { type = "MIRROR", config = CONFIGS.MIRROR })
            view.selected = { x = 3, y = 3 }
            d.type, d.config, d.x, d.y = "MIRROR", CONFIGS.MIRROR, 100, 200
            if not d.overTrash then d.cell = { x = 4, y = 6 } end
            view.drag = d
            drawChecked(view)
            drawChecked(view)
            assert(hasText(d.from and "delete" or "cancel"))
        end
    end)

    it("overload and broken pieces tell the player what to do", function()
        local view = newView()
        view.grid:place(5, 5, { type = "ORB", config = CONFIGS.ORB })
        view.rhoMap = { ["5,5"] = { rho = 1.2, S = 10 } }
        view.session.vertexStates["5,5"] = { overloadTime = 2, collapsed = false }
        drawChecked(view)
        assert(hasText("Overload"))
        view.session.vertexStates["5,5"].collapsed = true
        drawChecked(view)
        assert(hasText("fix it"))
    end)

    it("shows one message at a time: hints wait while something is broken", function()
        local view = newView()
        view.grid:place(5, 5, { type = "ORB", config = CONFIGS.ORB })
        drawChecked(view)
        assert(hasText("Aim light"))
        view.session.vertexStates["5,5"] = { overloadTime = 5, collapsed = true }
        drawChecked(view)
        assert(hasText("fix it") and not hasText("Aim light"))
    end)

    it("a target sends out one halo when it lights up, unless motion is reduced", function()
        local function halos(view)
            local n, rad = 0, view.cam.cs * 0.38
            record()
            love.graphics.circle = function(mode, _, _, r) if mode == "line" and r > rad * 1.05 then n = n + 1 end end
            Renderer.drawHoles(view)
            return n
        end
        for _, calm in ipairs({ false, true }) do
            local view = newView()
            view.prefs = { calm = calm }
            view.grid:place(7, 5, { type = "SOURCE", config = { color = "R", dir = "E" } })
            solve(view, 2)
            drawChecked(view)
            view.time = view.time + 0.1
            assert.equal(calm and 0 or 1, halos(view))
            view.time = view.time + 1
            Renderer.update(view, 0.016)
            assert.equal(0, halos(view))
        end
    end)

    it("warns with a countdown before the run ends", function()
        local view = newView()
        view.session.belowThresholdTime = 1
        drawChecked(view)
        assert(not hasText("Going dark"))
        view.session.belowThresholdTime = 6.5
        drawChecked(view)
        assert(hasText("Going dark! 4 seconds left"))
    end)

    it("game over", function()
        local view = newView()
        view.gameOver, view.gameOverTime = true, 2
        drawChecked(view)
        assert(hasText("Play again"))
    end)

    it("still draws when fonts and images are unavailable", function()
        -- Fonts are cached per module, so load a fresh copy of the visuals
        local names = { "style", "pieces", "ui", "renderer" }
        local saved = {}
        for _, n in ipairs(names) do
            saved[n] = package.loaded["game.chromatic." .. n]
            package.loaded["game.chromatic." .. n] = nil
        end
        record()
        love.graphics.newFont = function() error("no fonts") end
        local ok, err = pcall(function() require("game.chromatic.renderer").draw(newView()) end)
        for _, n in ipairs(names) do package.loaded["game.chromatic." .. n] = saved[n] end
        assert(ok, err)
        assert.equal(log.push, log.pop)
    end)

end)

describe("Renderer: cost and repeat effects", function()

    it("zooming over a broken piece doesn't load a font per size", function()
        local view = newView()
        view.grid:place(5, 5, { type = "ORB", config = CONFIGS.ORB })
        view.session.vertexStates["5,5"] = { overloadTime = 5, collapsed = true }
        drawChecked(view)
        local loads = 0
        local font = love.graphics.newFont()
        love.graphics.newFont = function() loads = loads + 1; return font end
        for cs = 24, 90 do view.cam.cs = cs; Renderer.draw(view) end
        assert.equal(0, loads)
    end)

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

    it("a repaired piece throws sparks again if it breaks again", function()
        local view = newView()
        view.grid:place(5, 5, { type = "ORB", config = CONFIGS.ORB })
        Renderer.update(view, 0.016)
        for _ = 1, 2 do
            Particles.clear()
            view.session.vertexStates["5,5"] = { overloadTime = 5, collapsed = true }
            Renderer.update(view, 0.016)
            assert(Particles.count() > 0)
            view.session.vertexStates["5,5"] = nil
            Renderer.update(view, 0.016)
        end
        Particles.clear()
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
        atLeast(4.5, "HUD text", Style.mute, Style.bg)
        atLeast(4.5, "dock text", Style.mute, Style.dock)
        atLeast(4.5, "warning text", Style.warn, Style.bg)
        atLeast(4.5, "button text", Style.glyph, Style.button)
        atLeast(4.5, "delete text", Style.danger, over(Style.danger, Style.dock, 0.22))
    end)

    it("shapes and outlines have at least 3:1 contrast", function()
        atLeast(3, "unlit piece", Style.asleep, Style.glass)
        atLeast(3, "open arrow", Style.silver, Style.glass)
        atLeast(3, "bricks", Style.backing, Style.board)
        local function middle(c) return { c[1] * Glass.TONE, c[2] * Glass.TONE, c[3] * Glass.TONE } end
        atLeast(3, "marks in unlit glass", Style.asleep, middle(Style.crystal_off))
        atLeast(3, "marks in tray glass", Style.glyph, middle(Style.crystal))
        atLeast(3, "button outline", Style.button_edge, Style.dock)
        atLeast(3, "piece in the tray", Style.glyph, Style.glass)
        atLeast(3, "mirror backing", Style.backing, Style.tile)
        for _, ch in ipairs({ "R", "G", "B" }) do
            atLeast(3, ch .. " unlit ring", Style[ch], Style.board, 0.85)
            atLeast(3, ch .. " shape on its light", Style.bg, Style[ch])
            atLeast(3, ch .. " swatch", Style[ch], Style.button)
        end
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

    it("text never goes below 11pt, however little room there is", function()
        record()
        assert(Style.fitSize(string.rep("w", 200), 17, 50) >= 11)
    end)

    it("reduced motion draws the same picture at any moment", function()
        local function trace(time)
            local view = newView()
            view.prefs = { calm = true }
            -- One of everything that can move: a settling piece, a selection, an
            -- overload, a broken piece, a waiting port, an unlit and a shaken target
            view.grid:place(5, 5, { type = "SOURCE", config = CONFIGS.SOURCE })
            view.grid:place(3, 8, { type = "ORB", config = CONFIGS.ORB })
            view.grid:place(5, 8, { type = "ORB", config = CONFIGS.ORB })
            view.grid:place(3, 11, { type = "SOURCE", config = CONFIGS.SOURCE })
            view.grid:place(5, 11, { type = "BOOSTER", config = CONFIGS.BOOSTER })
            view.grid.holes[1].entryDir = "N"
            view.anims["5,5"] = { dx = 0.4, dy = 0, scale = 1.3, angle = 1 }
            view.anims["9,5"] = { dx = time / 10, dy = 0, scale = 1, angle = 0 }
            solve(view, 2)
            view.rhoMap["3,8"] = { rho = 1.3 }
            view.session.vertexStates["3,8"] = { overloadTime = 2, collapsed = false }
            view.session.vertexStates["5,8"] = { overloadTime = 5, collapsed = true }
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

describe("Status: why a target isn't scoring", function()

    local Status = require "game.chromatic.status"
    local hole = { x = 5, y = 5, entryDir = "E", target = { r = 1, g = 1, b = 0 }, cos_min = 0.85, I_threshold = 1 }

    it("tells lit, wrong colour, wrong side and idle apart", function()
        assert.equal("lit", (Status.target(hole, { ["5,5,E"] = { r = 1, g = 1, b = 0 } })))
        assert.equal("wrong_color", (Status.target(hole, { ["5,5,E"] = { r = 1, g = 0, b = 0 } })))
        local state, dir = Status.target(hole, { ["5,5,N"] = { r = 1, g = 1, b = 0 } })
        assert.equal("wrong_side", state); assert.equal("N", dir)
        assert.equal("idle", (Status.target(hole, {})))
        assert.equal("idle", (Status.target(hole, nil)))
        assert.equal("red + green", Status.recipe(hole.target))
    end)

    it("explains it after a moment, then stops repeating itself", function()
        local view = newView()
        view.grid:place(7, 5, { type = "SOURCE", config = { color = "G", dir = "E" } })
        solve(view, 2)
        local function shows()
            record(); Renderer.draw(view)
            return hasText("needs red")
        end
        Renderer.update(view, 0.05)
        assert(not shows(), "too early")
        for _ = 1, 30 do Renderer.update(view, 0.05) end
        assert(shows())
        for _ = 1, 200 do Renderer.update(view, 0.05) end
        assert(not shows(), "should stop after a while")
    end)

end)

describe("Overlays", function()

    it("pause, help and turn-your-phone draw cleanly", function()
        local view = newView()
        view.prefs = { sound = true, shapes = false, calm = false, textScale = 1 }
        view.paused = "menu"
        for _ = 1, 12 do drawChecked(view) end
        assert(hasText("Paused") and hasText("Reduce motion") and hasText("Resume"))
        view.paused = "help"
        drawChecked(view)
        assert(hasText("How to play") and hasText("arrow side") and hasText("Pinch"))
        view.paused, view.layout = nil, Layout.compute(844, 370, 16, 20)
        drawChecked(view)
        assert(hasText("Turn your phone"))
    end)

    it("the opening demo plays until the first move", function()
        local real, demos = Pieces.draw, 0
        Pieces.draw = function(objType, config, x, y, size, opts)
            if size == 46 then demos = demos + 1 end
            return real(objType, config, x, y, size, opts)
        end
        local function plays(view)
            demos = 0
            record()
            for _ = 1, 40 do Renderer.update(view, 0.05); Renderer.draw(view) end
            return demos > 0
        end
        local view = newView()
        local first = plays(view)
        view.grid:place(3, 3, { type = "WALL", config = {} })
        local afterMove = plays(view)
        view.grid:remove(3, 3); view.session.elapsed = 100
        local emptiedLater = plays(view)
        Pieces.draw = real
        assert(first, "never played")
        assert(not afterMove and not emptiedLater, "played again")
    end)

    it("time behind the turn-your-phone screen doesn't use up hints", function()
        local view = newView()
        view.grid:place(7, 5, { type = "SOURCE", config = { color = "G", dir = "E" } })
        solve(view, 2)
        local upright = view.layout
        view.layout = Layout.compute(844, 370, 16, 20)
        for _ = 1, 400 do Renderer.update(view, 0.05) end
        view.layout = upright
        for _ = 1, 30 do Renderer.update(view, 0.05) end
        record(); Renderer.draw(view)
        assert(hasText("needs red"))
    end)

    it("turning reduced motion off doesn't replay old sparks", function()
        local view = newView()
        view.prefs = { calm = true }
        view.grid:place(5, 5, { type = "ORB", config = CONFIGS.ORB })
        view.session.vertexStates["5,5"] = { overloadTime = 5, collapsed = true }
        Renderer.update(view, 0.016)
        Particles.clear()
        view.prefs.calm = false
        Renderer.update(view, 0.016)
        assert.equal(0, Particles.count())
    end)

end)

describe("Beams", function()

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

    it("pulses carry on evenly from cell to cell, whichever way the light turns", function()
        -- Where the end of one cell and the start of the next sit in the two-cell pattern
        for _, step in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            for x = 5, 6 do
                for y = 5, 6 do
                    local leaving  = 1 - Style.flowAt(7.3, x, y)
                    local entering = 0 - Style.flowAt(7.3, x + step[1], y + step[2])
                    local gap = (leaving - entering) % 2
                    assert(gap < 1e-6 or gap > 2 - 1e-6, "a pulse would jump by " .. gap)
                end
            end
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
        for _ = 1, 100 do Particles.burst(1, 1, { 1, 1, 1 }, 20) end
        assert(Particles.count() <= 240)
        for _ = 1, 60 do Particles.update(0.05) end
        assert.equal(0, Particles.count())
        Particles.burst(1, 1, { 1, 1, 1 }, 5)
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
        for _, size in ipairs({ { 320, 568 }, { 375, 667 }, { 390, 766 }, { 430, 850 }, { 768, 1024 }, { 1024, 1366 } }) do
            local w, h = size[1], size[2]
            local L = Layout.compute(w, h, 16, 20)
            local groups = { L.tray, { L.pause }, { L.again, L.exit }, { L.helpClose }, L.pauseMenu }
            for _, objType in ipairs(Layout.TRAY_TYPES) do
                groups[#groups + 1] = Layout.inspectorButtons(L, objType)
            end
            local screen = { x = 0, y = 0, w = w, h = h }
            for _, r in ipairs(L.pauseMenu) do assert(inside(r, L.pausePanel), r.id .. " leaves its panel") end
            assert(inside(L.pausePanel, screen) and inside(L.helpPanel, screen) and inside(L.panel, screen))
            assert(inside(L.helpClose, L.helpPanel))
            for _, group in ipairs(groups) do
                for i, r in ipairs(group) do
                    assert(inside(r, screen), r.id .. " is off screen at width " .. w)
                    assert(r.w >= 43.9 and r.h >= 43.9, r.id .. " is too small at width " .. w)
                    for j = i + 1, #group do
                        local o = group[j]
                        assert(o.x >= r.x + r.w - 0.01 or r.x >= o.x + o.w - 0.01
                            or o.y >= r.y + r.h - 0.01 or r.y >= o.y + o.h - 0.01, r.id .. " overlaps " .. o.id)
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

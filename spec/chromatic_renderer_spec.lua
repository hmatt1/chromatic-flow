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

    it("unmatched face produces no output", function()
        local outs = Objects.applyMirror({ orient = "NW" }, { S = { r=1, g=0, b=0 } })
        local count = 0
        for _ in pairs(outs) do count = count + 1 end
        assert.equal(0, count)
    end)

    it("nil inputs returns empty", function()
        local outs, rho = Objects.applyMirror({ orient = "NW" }, nil)
        assert.equal(0, rho)
        local count = 0
        for _ in pairs(outs) do count = count + 1 end
        assert.equal(0, count)
    end)

end)

-- ── Objects.applySplitter ─────────────────────────────────────────────────────

describe("Objects.applySplitter", function()

    it("two outputs: input power split equally", function()
        local config = { outputs = {"N", "E"} }
        local inputs = { W = { r=1, g=0, b=0 } }
        local outs, rho = Objects.applySplitter(config, inputs)
        assert(outs["N"] and outs["E"])
        -- each output gets 1/2 the input (below overload)
        assert(approx(outs["N"].r, 0.5, 1e-4), "N should be 0.5")
        assert(approx(outs["E"].r, 0.5, 1e-4), "E should be 0.5")
    end)

    it("rho reflects load ratio", function()
        local config = { outputs = {"N", "E"} }
        local inputs = { W = { r=4.5, g=0, b=0 } }  -- MU.SPLITTER = 4.0, so rho=1.125
        local _, rho = Objects.applySplitter(config, inputs)
        assert(rho > 1.0, "should be overloaded: rho=" .. tostring(rho))
    end)

    it("zero outputs config returns empty", function()
        local config = { outputs = {} }
        local inputs = { W = { r=1, g=0, b=0 } }
        local outs, _ = Objects.applySplitter(config, inputs)
        local count = 0
        for _ in pairs(outs) do count = count + 1 end
        assert.equal(0, count)
    end)

    it("input beam on output face is excluded (not fed back)", function()
        -- beam entering from N, outputs are N and E — N-face input is ignored
        local config = { outputs = {"N", "E"} }
        local inputs = { N = { r=1, g=0, b=0 }, W = { r=1, g=0, b=0 } }
        local outs = Objects.applySplitter(config, inputs)
        -- only W contributes (N is an output face, excluded from sum)
        assert(outs["N"])
        assert(approx(outs["N"].r, 0.5, 1e-4))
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

-- ── Objects.applyCombiner ─────────────────────────────────────────────────────

describe("Objects.applyCombiner", function()

    it("merges two input beams onto output face", function()
        local config = { inputFaces={"N","W"}, outputFace="E" }
        local inputs = {
            N = { r=1, g=0, b=0 },
            W = { r=0, g=1, b=0 },
        }
        local outs, _ = Objects.applyCombiner(config, inputs)
        assert(outs["E"], "east output should exist")
        -- combined should contain both channels (may be scaled by MU)
        assert(outs["E"].r > 0, "red present")
        assert(outs["E"].g > 0, "green present")
    end)

    it("single input face produces output", function()
        local config = { inputFaces={"W"}, outputFace="E" }
        local inputs = { W = { r=0, g=0, b=1 } }
        local outs, _ = Objects.applyCombiner(config, inputs)
        assert(outs["E"])
        assert(outs["E"].b > 0)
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

-- ── Renderer: no-crash with stubs ─────────────────────────────────────────────

describe("Renderer.drawGrid no-crash", function()

    it("draws without error for standard 16x20 grid", function()
        resetDraws()
        local ok, err = pcall(Renderer.drawGrid, 0, 0, 56, 16, 20)
        assert(ok, tostring(err))
    end)

    it("draws cell fill rectangles for each cell (16×20 = 320)", function()
        resetDraws()
        Renderer.drawGrid(0, 0, 56, 16, 20)
        -- Each cell draws 1 fill rect (at minimum)
        assert(recorded("rect_fill") >= 320,
            "expected >=320 fill rects, got " .. recorded("rect_fill"))
    end)

    it("draws bevel lines for each cell", function()
        resetDraws()
        Renderer.drawGrid(0, 0, 56, 16, 20)
        -- 4 bevel lines per cell = 1280 minimum
        assert(recorded("line") >= 1280,
            "expected >=1280 bevel lines, got " .. recorded("line"))
    end)

end)

describe("Renderer.drawBeams no-crash", function()

    it("handles nil beams gracefully", function()
        local ok, err = pcall(Renderer.drawBeams, nil, 0, 0, 56)
        assert(ok, tostring(err))
    end)

    it("handles empty beams table gracefully", function()
        local ok, err = pcall(Renderer.drawBeams, {}, 0, 0, 56)
        assert(ok, tostring(err))
    end)

    it("draws a red beam without error", function()
        local beams = { ["5,5,E"] = { r=1, g=0, b=0 } }
        local ok, err = pcall(Renderer.drawBeams, beams, 0, 0, 56)
        assert(ok, tostring(err))
    end)

    it("draws all four cardinal directions without error", function()
        local beams = {
            ["3,3,E"] = { r=1, g=0, b=0 },
            ["3,3,W"] = { r=0, g=1, b=0 },
            ["4,4,N"] = { r=0, g=0, b=1 },
            ["4,4,S"] = { r=1, g=1, b=0 },
        }
        local ok, err = pcall(Renderer.drawBeams, beams, 0, 0, 56)
        assert(ok, tostring(err))
    end)

    it("skips beams with intensity below threshold", function()
        resetDraws()
        local beams = { ["2,2,E"] = { r=0.0005, g=0, b=0 } }
        Renderer.drawBeams(beams, 0, 0, 56)
        -- No body/bloom rectangles should be drawn for sub-threshold beam
        assert(recorded("rect_fill") == 0,
            "no rects should be drawn for I < 0.001")
    end)

    it("uses additive blend mode for bloom layers", function()
        resetDraws()
        local beams = { ["5,5,E"] = { r=1, g=0, b=0 } }
        Renderer.drawBeams(beams, 0, 0, 56)
        assert(recorded("blend_add") > 0,
            "bloom should use additive blend mode")
    end)

    it("switches back to alpha blend for body layer", function()
        resetDraws()
        local beams = { ["5,5,E"] = { r=1, g=0, b=0 } }
        Renderer.drawBeams(beams, 0, 0, 56)
        assert(recorded("blend_alpha") > 0,
            "body/core should use alpha blend mode")
    end)

    it("white beam (near-white RGB) does not error", function()
        local beams = { ["6,6,E"] = { r=1, g=0.95, b=0.92 } }
        local ok, err = pcall(Renderer.drawBeams, beams, 0, 0, 56)
        assert(ok, tostring(err))
    end)

    it("high-intensity beam (boosted) does not error", function()
        local beams = { ["7,7,N"] = { r=4.5, g=0, b=0 } }
        local ok, err = pcall(Renderer.drawBeams, beams, 0, 0, 56)
        assert(ok, tostring(err))
    end)

end)

describe("Renderer.drawBeamJunctions is a no-op", function()

    it("exists and does not error", function()
        local ok, err = pcall(Renderer.drawBeamJunctions, {}, 0, 0, 56)
        assert(ok, tostring(err))
    end)

    it("makes no draw calls at all", function()
        resetDraws()
        Renderer.drawBeamJunctions({ ["3,3,E"]={r=1,g=0,b=0}, ["3,3,N"]={r=0,g=1,b=0} }, 0, 0, 56)
        local total = 0
        for k, v in pairs(_draws) do total = total + v end
        assert.equal(0, total, "junction function should make zero draw calls")
    end)

end)

describe("Renderer.drawObjects no-crash", function()

    local function makeGrid(cells)
        local g = Grid.new()
        for key, cell in pairs(cells) do
            local x, y = key:match("^(%d+),(%d+)$")
            g:place(tonumber(x), tonumber(y), cell)
        end
        return g
    end

    local function drawObjects(cells)
        local g = makeGrid(cells)
        local session = Session.new()
        return pcall(Renderer.drawObjects, g, {}, 0, 0, 56, session)
    end

    it("SOURCE R draws without error", function()
        local ok, e = drawObjects({ ["2,2"]={ type="SOURCE", config={ color="R", dir="E" } } })
        assert(ok, tostring(e))
    end)

    it("SOURCE G draws without error", function()
        local ok, e = drawObjects({ ["2,2"]={ type="SOURCE", config={ color="G", dir="N" } } })
        assert(ok, tostring(e))
    end)

    it("SOURCE B draws without error", function()
        local ok, e = drawObjects({ ["2,2"]={ type="SOURCE", config={ color="B", dir="W" } } })
        assert(ok, tostring(e))
    end)

    it("MIRROR NW draws without error", function()
        local ok, e = drawObjects({ ["3,3"]={ type="MIRROR", config={ orient="NW" } } })
        assert(ok, tostring(e))
    end)

    it("MIRROR NE draws without error", function()
        local ok, e = drawObjects({ ["3,3"]={ type="MIRROR", config={ orient="NE" } } })
        assert(ok, tostring(e))
    end)

    it("MIRROR SE draws without error", function()
        local ok, e = drawObjects({ ["3,3"]={ type="MIRROR", config={ orient="SE" } } })
        assert(ok, tostring(e))
    end)

    it("MIRROR SW draws without error", function()
        local ok, e = drawObjects({ ["3,3"]={ type="MIRROR", config={ orient="SW" } } })
        assert(ok, tostring(e))
    end)

    it("SPLITTER draws without error", function()
        local ok, e = drawObjects({ ["4,4"]={ type="SPLITTER", config={ outputs={"N","E"} } } })
        assert(ok, tostring(e))
    end)

    it("PRISM draws without error", function()
        local ok, e = drawObjects({ ["5,5"]={ type="PRISM",
            config={ inputFace="W", outputR="N", outputG="E", outputB="S" } } })
        assert(ok, tostring(e))
    end)

    it("COMBINER draws without error", function()
        local ok, e = drawObjects({ ["6,6"]={ type="COMBINER",
            config={ inputFaces={"N","W"}, outputFace="E" } } })
        assert(ok, tostring(e))
    end)

    it("BOOSTER draws without error", function()
        local ok, e = drawObjects({ ["7,7"]={ type="BOOSTER",
            config={ passFace="W", exitFace="E", feedFace="N" } } })
        assert(ok, tostring(e))
    end)

    it("WALL draws without error", function()
        local ok, e = drawObjects({ ["8,8"]={ type="WALL", config={} } })
        assert(ok, tostring(e))
    end)

    it("collapsed cell draws without error", function()
        local g = makeGrid({ ["2,2"]={ type="SOURCE", config={ color="R", dir="E" } } })
        local session = Session.new()
        -- Force-collapse vertex 2,2
        session.vertexStates["2,2"] = { overloadTime = 999, collapsed = true }
        local ok, e = pcall(Renderer.drawObjects, g, {}, 0, 0, 56, session)
        assert(ok, tostring(e))
    end)

    it("nil grid does not error", function()
        local ok, e = pcall(Renderer.drawObjects, nil, {}, 0, 0, 56, Session.new())
        assert(ok, tostring(e))
    end)

end)

describe("Renderer.drawHoles no-crash", function()

    it("nil holes does not error", function()
        local ok, e = pcall(Renderer.drawHoles, nil, 0, 0, 56, {})
        assert(ok, tostring(e))
    end)

    it("R target hole draws without error", function()
        local holes = {{ x=5, y=5, target={r=1,g=0,b=0}, entryDir="W" }}
        local ok, e = pcall(Renderer.drawHoles, holes, 0, 0, 56, {})
        assert(ok, tostring(e))
    end)

    it("matched hole (deliveredBeams) draws without error", function()
        local hole = { x=5, y=5, target={r=1,g=0,b=0}, entryDir="E",
                       cos_min=0.85, I_threshold=1.0 }
        local delivered = { [hole] = { r=1, g=0, b=0 } }
        local ok, e = pcall(Renderer.drawHoles, {hole}, 0, 0, 56, delivered)
        assert(ok, tostring(e))
    end)

    it("matched hole uses additive blend for glow", function()
        resetDraws()
        local hole = { x=3, y=3, target={r=1,g=0,b=0}, entryDir="E",
                       cos_min=0.85, I_threshold=1.0 }
        local delivered = { [hole] = { r=1, g=0, b=0 } }
        Renderer.drawHoles({hole}, 0, 0, 56, delivered)
        assert(recorded("blend_add") > 0,
            "matched hole glow should use additive blend")
    end)

end)

describe("Renderer.drawTray no-crash", function()

    it("draws without error with all 8 slot types", function()
        local configs = {
            SOURCE   = { color="R", dir="E" },
            MIRROR   = { orient="NW" },
            SPLITTER = { outputs={"N","E"} },
            PRISM    = { inputFace="W", outputR="N", outputG="E", outputB="S" },
            COMBINER = { inputFaces={"N","W"}, outputFace="E" },
            BOOSTER  = { passFace="W", exitFace="E", feedFace="N" },
            WALL     = {},
            ERASER   = {},
        }
        local ok, e = pcall(Renderer.drawTray, 390, 844, 120, 56, "SOURCE", configs)
        assert(ok, tostring(e))
    end)

    it("selected tray slot does not error", function()
        local ok, e = pcall(Renderer.drawTray, 390, 844, 120, 56, "MIRROR", {
            MIRROR = { orient="NE" }
        })
        assert(ok, tostring(e))
    end)

end)

describe("Renderer.drawSelectionRing no-crash", function()

    it("draws ring without error", function()
        local ok, e = pcall(Renderer.drawSelectionRing, {x=3,y=3}, 0, 0, 56)
        assert(ok, tostring(e))
    end)

    it("nil selectedCell does not error", function()
        local ok, e = pcall(Renderer.drawSelectionRing, nil, 0, 0, 56)
        assert(ok, tostring(e))
    end)

end)

-- ── Renderer: MIRROR triangle geometry ───────────────────────────────────────
-- The mirror is now a right triangle. We verify the correct vertex set
-- is chosen per orientation by watching polygon fill calls.

describe("Renderer mirror triangle orientation", function()

    local function mirrorPolyCount(orient)
        resetDraws()
        local g = Grid.new()
        g:place(5, 5, { type="MIRROR", config={ orient=orient } })
        Renderer.drawObjects(g, {}, 0, 0, 56, Session.new())
        return recorded("poly_fill")
    end

    it("NW mirror draws a filled polygon (triangle)", function()
        assert(mirrorPolyCount("NW") > 0, "NW should draw polygon fill")
    end)

    it("NE mirror draws a filled polygon (triangle)", function()
        assert(mirrorPolyCount("NE") > 0)
    end)

    it("SE mirror draws a filled polygon (triangle)", function()
        assert(mirrorPolyCount("SE") > 0)
    end)

    it("SW mirror draws a filled polygon (triangle)", function()
        assert(mirrorPolyCount("SW") > 0)
    end)

    it("WALL draws no polygon fill (flat rect only)", function()
        resetDraws()
        local g = Grid.new()
        g:place(5, 5, { type="WALL", config={} })
        Renderer.drawObjects(g, {}, 0, 0, 56, Session.new())
        assert.equal(0, recorded("poly_fill"),
            "wall should draw no polygons, only rectangles")
    end)

end)

-- ── Renderer: WALL emits no glow ─────────────────────────────────────────────

describe("Renderer WALL has no glow", function()

    it("drawing a wall makes zero additive blend calls", function()
        resetDraws()
        local g = Grid.new()
        g:place(4, 4, { type="WALL", config={} })
        Renderer.drawObjects(g, {}, 0, 0, 56, Session.new())
        assert.equal(0, recorded("blend_add"),
            "wall should not use additive blend (no glow)")
    end)

    it("non-wall object uses additive blend for glow", function()
        resetDraws()
        local g = Grid.new()
        g:place(4, 4, { type="SOURCE", config={ color="R", dir="E" } })
        Renderer.drawObjects(g, {}, 0, 0, 56, Session.new())
        assert(recorded("blend_add") > 0,
            "source should emit glow via additive blend")
    end)

end)

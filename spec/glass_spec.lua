-- One law for all glass: light flows to a way out, rests where there is none, and is turned away where it can't get in or go on. What
-- of that can be tried without a graphics card. How it looks is up to eyes, see .opencode/work/glass2/law.ps1

local Board    = require "game.board"
local Energy   = require "game.energy"
local Grid     = require "game.grid"
local Objects  = require "game.objects"
local Renderer = require "game.renderer"
local Pieces   = require "game.pieces"
local Shaders  = require "game.shaders"
local Solver   = require "game.solver"
local Style    = require "game.style"

local STEP, K = 1 / 60, Energy.KINDS
local function near(a, b, by) return math.abs(a - b) < (by or 1e-6) end

local function quiet()
    local g = love.graphics
    for _, name in ipairs({ "push", "pop", "translate", "scale", "rotate", "line", "circle", "rectangle", "arc", "draw", "polygon", "setLineWidth", "setLineStyle",
        "setBlendMode", "setColor", "setFont" }) do g[name] = function() end end
end
-- What is shown of a board: pieces only, picture by picture
local function open(text)
    local grid = Grid.new(); grid.holes = {}
    local view = { grid = grid, time = 5, anims = {}, cam = { x = 0, y = 0, cs = 44 } }
    function view.lay(what) grid:clear(); Board.decode("1;" .. what, grid); view.solve() end
    function view.solve() view.beams = Solver.solve(grid:toLayout(), 1.5) end
    -- The light at rest in the piece on 5, 5 in the next picture
    function view.look(dt)
        view.time = view.time + (dt or STEP)
        local draw, rest = Pieces.draw, nil
        Pieces.draw = function(_, _, cx, cy, _, o) if near(cx, 4.5 * 44) and near(cy, 4.5 * 44) then rest = o.rest end end
        quiet()
        local ok, err = pcall(Renderer.drawPieces, view)
        Pieces.draw = draw
        assert(ok, err)
        return rest and rest.r + rest.g + rest.b or 0, rest
    end
    if text then view.lay(text) end
    return view
end

describe("Light that rests", function()
    local BLOCK, MIXER = "5,5,WALL,glass;2,5,SOURCE,RE;5,2,SOURCE,GS", "5,5,ORB,none;2,5,SOURCE,RE;5,2,SOURCE,GS"

    it("is in a Block and in a mixer without a way out, at once when a board comes up, and in nothing else", function()
        for _, text in ipairs({ BLOCK, MIXER }) do
            local full, rest = open(text).look()
            assert(near(full, 1)); assert(near(rest.r, rest.g, 1e-3) and rest.b == 0, "all that comes in, mixed")
        end
        for _, text in ipairs({ "5,5,ORB,E;2,5,SOURCE,RE", "5,5,WALL,steel;2,5,SOURCE,RE", "5,5,WALL,glass", "5,5,PRISM,WNES;2,5,SOURCE,RE", "5,5,ORB,WNES;2,5,SOURCE,RE" }) do
            assert.equal(0, (open(text).look()))
        end
    end)

    it("fades by the numbers of a Boost when nothing more comes in, a little in every picture, and then is gone", function()
        for _, text in ipairs({ BLOCK, MIXER }) do
            local view, glass = open(text), { r = 0.5, g = 0.5, b = 0 }
            local last = view.look()
            view.grid:remove(2, 5); view.grid:remove(5, 2); view.solve()
            for _ = 1, 30 do
                local now = view.look()
                Objects.fillGlass(glass, 0, 0, 0, STEP)
                assert(now < last and near(now, glass.r + glass.g, 1e-3)); last = now
            end
            assert(near(last, math.exp(-Objects.Rules.FADE * 0.5), 1e-3), "half a second")
            for _ = 1, 240 do last = view.look() end
            assert.equal(0, last)
            assert(near(open(text).look(), 1))
        end
    end)

    it("fades as fast however many pictures there are, and stays with a piece that wasn't touched", function()
        local one, many = open(BLOCK), open(BLOCK)
        for _, view in ipairs({ one, many }) do view.look(); view.grid:remove(2, 5); view.grid:remove(5, 2); view.solve() end
        local a, b = one.look(0.4), nil
        for _ = 1, 40 do b = many.look(0.01) end
        assert(near(a, b, 1e-6))
        many.grid:place(9, 9, { type = "MIRROR", config = { orient = "NW" } }); many.solve()
        local after = many.look(0); assert(near(after, b))
    end)

    it("comes softly when the player brings it, and is quickly there", function()
        local view = open("5,5,WALL,glass"); view.look()
        view.grid:place(2, 5, { type = "SOURCE", config = { color = "R", dir = "E" } }); view.solve()
        local first, last = view.look(), 0
        assert(first > 0 and first < 0.5)
        for _ = 1, 10 do last = view.look() end
        assert(near(last, 1))
        -- A machine that lights it again and again: never dark in between, and back at once
        local beams = view.beams
        for _ = 1, 5 do
            view.beams = {}; for _ = 1, 12 do last = view.look() end; assert(last > 0.6 and last < 0.8)
            view.beams = beams; for _ = 1, 10 do last = view.look() end; assert(near(last, 1))
        end
    end)

    it("is forgotten when a board is reset or opened, and when light finds a way out after all", function()
        local view = open(BLOCK); view.look()
        view.lay("5,5,WALL,glass"); assert.equal(0, (view.look()))
        view = open(MIXER); view.look()
        view.grid:get(5, 5).config.outputs = { "E" }; view.solve(); assert.equal(0, (view.look()))
        view.grid:remove(2, 5); view.grid:remove(5, 2); view.solve(); assert.equal(0, (view.look()))
    end)

    it("isn't there any more in glass that was steel for a while, nor in a mixer that has got a point", function()
        for _, case in ipairs({ { BLOCK, "WALL", { look = "steel" } }, { MIXER, "ORB", { outputs = { "E" } } } }) do
            local view = open(case[1]); assert(view.look() > 0.9)
            local cell = view.grid:get(5, 5); assert.equal(case[2], cell.type)
            local was = cell.config
            view.grid:remove(2, 5); view.grid:remove(5, 2); view.solve(); assert(view.look() > 0.9)
            local other = {}; for k, v in pairs(was) do other[k] = v end
            for k, v in pairs(case[3]) do other[k] = v end
            cell.config = other; view.solve(); assert.equal(0, (view.look()))
            cell.config = was; view.solve(); assert.equal(0, (view.look()))
        end
    end)

    it("comes and goes softly in faint light too", function()
        local view = open("5,5,WALL,glass"); view.look()
        view.grid:place(4, 5, { type = "SOURCE", config = { color = "R", dir = "E" } }); view.beams = Solver.solve(view.grid:toLayout(), 0.05)
        local first = view.look(); assert(first > 0 and first < 0.01)
        local last = first; for _ = 1, 60 do local now = view.look(); assert(now > last); last = now end
        view.beams = {}; local after = view.look(); assert(after > 0.9 * last and after < last)
    end)

    it("comes softly to the first piece that is put on an empty board as well", function()
        local view = open("2,5,SOURCE,RE"); view.look()
        view.grid:place(5, 5, { type = "WALL", config = { glass = true } }); view.solve()
        local first = view.look(); assert(first > 0 and first < 0.5, first)
    end)

    it("is only a picture: the machine is the same", function()
        local view = open(BLOCK); view.look()
        for _, cell in pairs(view.grid.cells) do assert.is_nil(cell.rest); assert.is_nil(cell.glass) end
    end)

    it("makes no garbage from picture to picture", function()
        local view = open(BLOCK); view.look(); view.beams = {}
        quiet(); local draw = Pieces.draw; Pieces.draw = function() end
        for _ = 1, 20 do view.time = view.time + STEP; Renderer.drawPieces(view) end
        collectgarbage(); collectgarbage("stop"); local before = collectgarbage("count")
        for _ = 1, 100 do view.time = view.time + STEP / 10; Renderer.drawPieces(view) end
        local made = collectgarbage("count") - before; collectgarbage("restart"); Pieces.draw = draw
        assert(made < 60, made .. " KB in 100 pictures")
    end)

    it("pours from every inlet, only the neck in a flask, and nowhere after the beams go", function()
        local Glass = require "game.glass"
        local fill, directions = Glass.drawFill, {}
        local red = { r = 1, g = 0, b = 0 }
        local opts = { glass = red, rest = red, light = { into = { N = red, W = red }, out = {} } }
        Glass.drawFill = function(_, _, _, _, _, pours) directions[#directions + 1] = { unpack(pours) } end
        quiet()
        local ok, err = pcall(function()
            for i = 1, 2 do
                Pieces.draw("WALL", { look = "glass" }, 0, 0, 44, opts)
                Pieces.draw("ORB", { outputs = {} }, 0, 0, 44, opts)
                Pieces.draw("BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" }, 0, 0, 44, opts)
                opts.light.into = {}
            end
        end)
        Glass.drawFill = fill
        assert(ok, err)
        assert.equal(6, #directions)
        for i = 1, 2 do assert.same({ 1, 0, 0, 1 }, directions[i]) end
        assert.same({ 1, 0, 0, 0 }, directions[3])
        for i = 4, 6 do assert.same({ 0, 0, 0, 0 }, directions[i]) end
    end)

    it("knows how much of each color there is, however strong or faint all of it is", function()
        local Glass = require "game.glass"
        local fill, seen = Glass.drawFill, nil
        Glass.drawFill = function(_, _, _, _, _, _, sources) seen = {}; for i = 1, 4 do seen[i] = { unpack(sources[i]) } end end
        quiet()
        for _, k in ipairs({ 0.02, 1, 8, 300 }) do
            local ok, err = pcall(Pieces.draw, "WALL", { look = "glass" }, 0, 0, 44, { rest = { r = 0.7, g = 0.3, b = 0 }, light = { into = { N = { r = 0, g = k / 4, b = 0 }, W = { r = k, g = 0, b = 0 } }, out = {} } })
            if not ok then Glass.drawFill = fill end
            assert(ok, err)
            for i, want in ipairs({ { 0, 0.25, 0 }, { 0, 0, 0 }, { 0, 0, 0 }, { 1, 0, 0 } }) do for c = 1, 3 do assert(math.abs(seen[i][c] - want[c]) < 1e-9, k .. ": " .. i .. ", " .. c) end end
            assert(seen[4][4] > seen[1][4] and seen[2][4] == 0, "and the faint one has the smaller mouth")
        end
        Glass.drawFill = fill
    end)

    it("meets the beam outside at every size a piece has as it bounces: no gap, and no dark edge of glass between them", function()
        local beam, begins = Style.beam, nil
        Style.beam = function(_, _, _, _, t0) begins = t0 end
        quiet()
        local light = { into = { W = { r = 1, g = 0, b = 0 } }, out = {} }
        local ok, err = pcall(function()
            for _, scale in ipairs({ 0.5, 0.8, 1, 1.12, 1.2 }) do
                for kind, flat in pairs({ WALL = 0.375, ORB = 0.360 }) do
                    Pieces.draw(kind, kind == "ORB" and { outputs = {} } or { look = "glass" }, 0, 0, 44, { scale = scale, rest = { r = 1, g = 0, b = 0 }, light = light })
                    assert(begins <= -0.38 and begins < -flat * scale, kind .. " at " .. scale .. ": " .. begins)
                    assert(begins > -math.max(0.38, flat * scale) - 0.02, "and hardly lies over it")
                end
            end
        end)
        Style.beam = beam; assert(ok, err)
    end)

    it("doesn't move: nothing of the flow gets to its shader", function()
        local g, sent = love.graphics, {}
        local real, shader, mesh = Shaders.get, { send = function(_, name) sent[name] = true end }, g.newMesh
        quiet(); g.newMesh = function() return { setVertexMap = function() end } end
        g.setShader, g.getShader = function() end, function() end
        Shaders.get = function(name) return name == "fill" and shader or nil end
        local Glass = require "game.glass"
        local pts = {}; for i = 0, 11 do pts[i * 2 + 1], pts[i * 2 + 2] = math.cos(i * math.pi / 6), math.sin(i * math.pi / 6) end
        local ok, err = pcall(Glass.drawFill, Glass.new(pts, 0, 0), 44, { 1, 0, 0 }, 1, "E", { 1, 0, 0, 0 })
        Shaders.get, g.newMesh, g.setShader, g.getShader = real, mesh, nil, nil
        assert(ok, err); assert.same({ pours = true, level = true, sources = true }, sent)
    end)

    it("fills a flask across the belly but not the point, in every orientation and without shaders too", function()
        local Glass = require "game.glass"
        for _, exit in ipairs({ "N", "E", "S", "W" }) do
            for _, feed in ipairs({ Style.left(exit), Style.opposite(Style.left(exit)) }) do
                local shape = Pieces.shape("BOOSTER", { passFace = Style.opposite(exit), feedFace = feed, exitFace = exit })
                local real, vertices = love.graphics.newMesh
                love.graphics.newMesh = function(v) vertices = v; return { setVertexMap = function() end } end
                local ok, err = pcall(Glass.belly, { pts = shape.pts }, exit)
                love.graphics.newMesh = real
                assert(ok, err)
                local dx, dy = Style.dir(exit)
                for _, v in ipairs(vertices) do
                    if v[1] * dx + v[2] * dy > 0.34 then assert.equal(0, v[8]) end
                    if v[1]^2 + v[2]^2 < 0.20^2 then assert(v[8] > 0.5) end
                    local r = math.sqrt(v[3]^2 + v[4]^2)
                    if v[1] * dx + v[2] * dy < 0.24 and r < 0.999 then assert(v[8] > 0.9, "full up to the edge, the neck too") end
                end
            end
        end
    end)
end)

describe("Light that is turned away", function()
    local function shape(kind, config) return Pieces.shape(kind, config) end
    local FLASK = { passFace = "W", exitFace = "E", feedFace = "N" }

    it("is brightest where it lands and thins out to both sides until it is gone, and isn't a solid thing", function()
        local g, real = love.graphics, love.graphics.newMesh
        for _, p in ipairs({ { "BOOSTER", FLASK, "W" }, { "SOURCE", { dir = "E" }, "W" }, { "SOURCE", { dir = "E" }, "N" }, { "ORB", { outputs = { "E" } }, "E" } }) do
            local corners
            g.newMesh = function(v) corners = v; return { setVertexMap = function() end } end
            local ok, err = pcall(Pieces.outside, { pts = shape(p[1], p[2]).pts }, p[3])
            g.newMesh = real
            assert(ok, err)
            local dx, dy = Style.dir(p[3])
            local most, rows = 0, {}
            for i = 1, #corners, 6 do
                local a = 0
                for k = 0, 5 do local c = corners[i + k]; a = math.max(a, c[8]) end
                assert.equal(0, corners[i][8]); assert.equal(0, corners[i + 5][8])          -- soft on the inside and the outside
                rows[#rows + 1], most = a, math.max(most, a)
            end
            assert(rows[1] < 0.02 and rows[#rows] < 0.02, "gone at both ends")
            assert(most > (p[1] == "BOOSTER" and 0.9 or 0.6) and most <= 1)
            -- It stands off the glass where it lands, and never far
            for _, c in ipairs(corners) do assert(c[1] * dx + c[2] * dy < 0.90, "far too wide") end
        end
    end)

    it("is less on a Light, and gone before a quarter of the way round: that never looks as if it shone in another color", function()
        local g, real = love.graphics, love.graphics.newMesh
        local function look(kind, config)
            local made, far, wide = shape(kind, config), -1, 0
            local corners
            g.newMesh = function(v) corners = v; return { setVertexMap = function() end } end
            Pieces.outside({ pts = made.pts, turned = made.turned }, "W")
            g.newMesh = real
            for i = 1, #corners, 6 do
                local a, b = corners[i + 2], corners[i + 5]
                if a[8] > 0.02 then far = math.max(far, a[1]) end
                wide = math.max(wide, math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2))
            end
            return far, wide, made
        end
        local far, wide, light = look("SOURCE", { dir = "E" })
        local _, flask = look("BOOSTER", FLASK)
        assert(far < -0.13, "the middle of its round side is at -0.13"); assert(wide < 0.9 * flask); assert(light.turned.much < 0.8)
    end)

    it("doesn't run up the neck of a Boost, whichever way that is set", function()
        for _, feed in ipairs({ "N", "S" }) do
            local real, corners = love.graphics.newMesh, nil
            love.graphics.newMesh = function(v) corners = v; return { setVertexMap = function() end } end
            Pieces.outside({ pts = shape("BOOSTER", { passFace = "W", exitFace = "E", feedFace = feed }).pts }, "W")
            love.graphics.newMesh = real
            local up, down = 0, 0
            for _, c in ipairs(corners) do
                if c[8] > 0.3 then if c[2] * (feed == "N" and -1 or 1) > 0 then up = math.max(up, c[1]) else down = math.max(down, c[1]) end end
            end
            assert(up < 0.01 and down > -0.10, "further on the side without it")
        end
    end)

    it("has motes that keep to the outline of the glass, on both sides", function()
        for _, p in ipairs({ { "BOOSTER", FLASK, "W" }, { "BOOSTER", { passFace = "N", exitFace = "S", feedFace = "E" }, "N" }, { "SOURCE", { dir = "E" }, "W" }, { "SOURCE", { dir = "E" }, "N" }, { "PRISM", { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" }, "E" } }) do
            local s = shape(p[1], p[2])
            local e, ax, ay = Pieces.along(s, p[3]), Style.dir(p[3])
            for side = -1, 1, 2 do
                local go, bend = e[side < 0 and 3 or 5], e[side < 0 and 4 or 6]
                for aside = 0.05, 0.40, 0.05 do                    -- as in the shader in energy.lua
                    local over = math.max(0, aside - e[2])
                    local half = 0.5 * bend * over
                    local far, off = e[1] - math.sin(go + half) * over * (1 - half * half / 6), math.min(aside, e[2]) + math.cos(go + half) * over * (1 - half * half / 6)
                    local x, y, best = ax * far - ay * side * off, ay * far + ax * side * off, math.huge
                    for i = 1, #s.pts, 2 do best = math.min(best, (s.pts[i] - x) ^ 2 + (s.pts[i + 1] - y) ^ 2) end
                    assert(math.sqrt(best) < 0.05, p[1] .. " " .. p[3] .. " " .. side .. " at " .. aside .. ": " .. math.sqrt(best))
                end
            end
        end
    end)

    it("is a way of its own on every piece of glass, and none where light goes in or comes out", function()
        local function ways(text)
            local grid = Grid.new(); grid.holes = {}; Board.decode("1;" .. text, grid)
            local machine, n = Solver.compile(grid:toLayout()), 0
            for _, w in ipairs(Energy.waysOf(machine, grid)) do if w.kind == K.HOLD and w.x == 5 and w.y == 5 and Energy.look(w) then n = n + 1 end end
            return n
        end
        assert.equal(1, ways("5,5,SOURCE,RE;2,5,SOURCE,GE")); assert.equal(1, ways("5,5,ORB,W;2,5,SOURCE,GE")); assert.equal(1, ways("5,5,PRISM,ENWS;2,5,SOURCE,GE"))
        assert.equal(1, ways("5,5,BOOSTER,WEN;5,8,SOURCE,GN")); assert.equal(1, ways("5,5,BOOSTER,WEN,1,0,0;2,5,SOURCE,GE"))
        assert.equal(0, ways("5,5,BOOSTER,WEN,1,0,0;2,5,SOURCE,RE")); assert.equal(0, ways("5,5,ORB,E;2,5,SOURCE,GE")); assert.equal(0, ways("5,5,WALL,glass;2,5,SOURCE,GE"))
        assert.equal(0, ways("5,5,ORB,W;2,5,SOURCE,GE;8,5,SOURCE,RW"))              -- against light that comes out it sprays, outside
    end)
end)

describe("What the shader is told about light in a piece", function()
    it("puts it in the middle of the piece, whether it swells or not; only in a Boost the place is taken by its scale and the way out", function()
        local graphics, data, get, style = love.graphics, love.data, Shaders.get, package.loaded["game.style"]
        local sent, thing = nil, nil
        thing = setmetatable({}, { __index = function() return function() return thing end end })
        love.graphics = setmetatable({}, { __index = function() return function() return thing end end, })
        love.graphics.getDPIScale = function() return 2 end
        love.data = { newByteData = function() return { setFloat = function(_, _, x, y) sent = { x, y } end } end }
        Shaders.get = function() return thing end
        package.loaded["game.style"] = nil
        local ok, problem = pcall(function()
            local S = require "game.style"; S.beginFrame()
            local c = { 0, 1, 0 }
            for _, flow in ipairs({ false, 0, 3.7, 47.9, 100 }) do flow = flow or nil
                S.beamThrough(1, 0, -0.38, -0.02, 44, 1, c, 0, nil, flow); assert.same({ 0, 0 }, sent)          -- too weak for a ring
                S.beamThrough(1, 0, -0.38, 0.32, 44, 1, c, 0, c, flow); assert.same({ 0, 0 }, sent)             -- in a ring
                S.beam(0, 0, 1, 0, -0.38, 0.3, 44, 1, c, flow, 0, nil, nil, 9); assert.same({ 0, 0 }, sent)
                S.beamThrough(1, 0, -0.38, 0.36, 44, 1, c, 1, c, flow, 0.5, 0.8, 5); assert.same({ 0.8, 5 }, sent)
                S.beamThrough(1, 0, -0.38, 0.36, 44, 1, c, 0, nil, flow, 1, 0.8); assert.same({ 0.8, (flow or 0) % 48 }, sent)          -- stopped: its own swell to the end
            end
        end)
        love.graphics, love.data, Shaders.get, package.loaded["game.style"] = graphics, data, get, style
        if not ok then error(problem, 0) end
    end)
end)

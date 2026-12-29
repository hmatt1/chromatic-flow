-- The light in the room, game/light.lua: what can be tested without a graphics card. That is what gives light, and when there
-- is a new map. What it looks like is in tools/light.

package.path = package.path .. ";./?.lua"
local Solver   = require "game.solver"
local Grid     = require "game.grid"
local Board    = require "game.board"
local Goals    = require "game.goals"
local Levels   = require "game.level_book"
local Style    = require "game.style"
local Boards   = require "spec.boards"
local Renderer = require "game.renderer"

local FAINT = 0.012
local function sum(b) return b and b.r + b.g + b.b or 0 end
local function near(a, b, e) return math.abs(a - b) < (e or 1e-6) end

local function board(code, w, h)
    local grid = Grid.new()
    if w then grid.gridW, grid.gridH = w, h end
    Board.decode(code, grid)
    local machine = Solver.compile(grid:toLayout())
    return { grid = grid, beams = machine.beams, machine = machine, goals = Goals.new(grid.holes), anims = {}, time = 0, prefs = {}, cam = { x = 0, y = 0, cs = 48 } }
end
local function level(n)
    local grid = Grid.new()
    Levels.lay(Levels.LIST[n], grid); Levels.solve(Levels.LIST[n], grid)
    local machine = Solver.compile(grid:toLayout())
    return { grid = grid, beams = machine.beams, machine = machine, goals = Goals.new(grid.holes), anims = {}, time = 0, prefs = {}, cam = { x = 0, y = 0, cs = 48 } }
end
local function run(view, dt)
    view.time = view.time + dt
    view.machine:step(dt); view.goals:update(view.beams, dt)
end

-- A card that can do everything and does nothing, but counts the maps. The game's own Light stays as it is
local function with(able, fn)
    local graphics, data, light = love.graphics, love.data, package.loaded["game.light"]
    local maps, thing = { n = 0 }, nil
    thing = setmetatable({}, { __index = function() return function() return thing end end })
    love.graphics = setmetatable({
        getSupported = function() return { glsl4 = able } end, getDPIScale = function() return 1 end,
        dispatchThreadgroups = function() maps.n = maps.n + 1 end,
        newComputeShader = function() if able == "broken" then error("no") end; return thing end,
        newShader = function() return thing end, newMesh = function() return thing end, newCanvas = function() return thing end, newBuffer = function() return thing end,
    }, { __index = function() return function() end end })
    love.data = { newByteData = function() return thing end }
    package.loaded["game.light"] = nil
    local ok, problem = pcall(function() fn(require "game.light", maps) end)
    love.graphics, love.data, package.loaded["game.light"] = graphics, data, light
    if not ok then error(problem, 0) end
end
local function lights(Light, view)
    local m = { lights = {}, neutral = {}, pass = 0 }
    Light.collect(m, view)
    return m.lights, m
end

describe("The light in the room", function()

    it("is where the solver has a beam, in its color and as strong, in every level, and nowhere else", function() with(true, function(Light)
        for n = 1, #Levels.LIST do
            local view = level(n)
            for step = 1, 4 do
                local all, seen = lights(Light, view), 0
                for key, beam in pairs(view.beams) do
                    local x, y, d = key:match("^(%-?%d+),(%-?%d+),(%u)$")
                    x, y = tonumber(x), tonumber(y)
                    local s, I = all[key], sum(beam)
                    if s then
                        seen = seen + 1
                        assert(I > FAINT, n .. ": light without a beam at " .. key)
                        local dx, dy = Style.dir(d)
                        local color = Style.light(beam.r, beam.g, beam.b)
                        for k = 1, 3 do assert(near(s.color[k], color[k]), n .. ": another color at " .. key) end
                        assert(near(s.ax * dy, (x - 0.5) * dy) and near(s.bx * dy, (x - 0.5) * dy) and near(s.ay * dx, (y - 0.5) * dx) and near(s.by * dx, (y - 0.5) * dx), n .. ": beside its beam at " .. key)
                        local from, to = (s.ax - x + 0.5) * dx + (s.ay - y + 0.5) * dy, (s.bx - x + 0.5) * dx + (s.by - y + 0.5) * dy
                        assert(from < to and from >= -0.51 and to <= 1.01, n .. ": too far along at " .. key)
                        local white = math.min(color[1], color[2], color[3]) > 0.6 and 0.8 or 1
                        assert(s.goal >= Style.beamAlpha(I) * white - 1e-6 and s.goal <= 1.2 * Style.beamAlpha(I) * white + 1e-6, n .. ": as strong as something else at " .. key)
                    elseif I > FAINT and not view.grid:getHole(x, y) and not view.grid:get(x, y) then
                        local dx, dy = Style.dir(d)
                        local against = view.beams[x .. "," .. y .. "," .. ({ N = "S", S = "N", E = "W", W = "E" })[d]]
                        assert(sum(against) > FAINT, n .. ": a beam without light at " .. key .. " " .. dx .. dy)
                    end
                end
                for key, s in pairs(all) do
                    if s.round == 1 then                          -- a piece or a ring that is full of light
                        local x, y = key:match("^(%-?%d+),(%-?%d+)$")
                        x, y = tonumber(x), tonumber(y)
                        local cell, any = view.grid:get(x, y), 0
                        for _, d in ipairs({ "N", "E", "S", "W" }) do
                            local dx, dy = Style.dir(d)
                            any = math.max(any, sum(view.beams[key .. "," .. d]), sum(view.beams[(x + dx) .. "," .. (y + dy) .. "," .. ({ N = "S", S = "N", E = "W", W = "E" })[d]]))
                        end
                        if cell and cell.type == "BOOSTER" then assert(sum(cell.glass) > 0.02, n .. ": an empty Boost shines at " .. key)
                        else assert(any > FAINT, n .. ": it shines without light at " .. key) end
                    else assert(view.beams[key], n .. ": light from nowhere at " .. key) end
                end
                assert(seen > 0)
                for _ = 1, 40 do run(view, 1 / 60) end
            end
        end
    end) end)

    it("isn't given by a ring that waits, a hint, a piece without light, steel or a Mirror", function() with(true, function(Light)
        local view = board("1;3,3,MIRROR,NE;5,5,ORB,E;7,7,WALL,steel;7,9,WALL,glass;9,9,PRISM,WNES;4,9,BOOSTER,WEN")
        view.grid.holes = { { x = 6, y = 6, entryDir = "E", target = { r = 1, g = 0, b = 0 } } }
        view.hint = { x = 2, y = 2, type = "MIRROR", config = { orient = "NW" } }
        view.selected = { x = 5, y = 5 }
        local all, m = lights(Light, view)
        assert.is_nil(next(all))
        assert.equal(6, #m.neutral)               -- but all of them catch it on their edges
    end) end)

    it("is not caught by glass that has light of its own, whose color is what counts", function() with(true, function(Light)
        local view = board("1;2,5,SOURCE,RE;6,5,WALL,glass;6,7,WALL,glass")
        local all, m = lights(Light, view)
        assert(all["2,5"] and all["6,5"] and not all["6,7"])
        assert.equal(1, #m.neutral); assert.equal("6,7", m.neutral[1])
    end) end)

    it("ends where two beams run into each other, each on its side", function() with(true, function(Light)
        local view = board("1;2,5,SOURCE,RE;9,5,SOURCE,GW")
        Renderer.drawBeams(view)                  -- finds where that is
        assert.equal(1, view.contacts.n)
        local at, red, green = view.contacts[1].x, -math.huge, math.huge
        for key, s in pairs((lights(Light, view))) do
            if s.round == 0 then
                if s.color[1] > s.color[2] then red = math.max(red, s.ax, s.bx) else green = math.min(green, s.ax, s.bx) end
            end
        end
        assert(near(red, green, 0.02), red .. " and " .. green)
        assert(near(red, at, 0.51) or near(red, at + 1, 0.51), "not where they meet")
    end) end)

    it("has no beam's light behind what stops it", function() with(true, function(Light)
        local view = board("1;2,5,SOURCE,RE;6,5,WALL,steel")
        for key, s in pairs((lights(Light, view))) do assert(math.max(s.ax, s.bx) <= 5.5 - 0.30, key .. " goes into the steel") end
    end) end)

    it("needs no new map while nothing changes, and one at once for what the player does", function() with(true, function(Light, maps)
        local view = board("1;2,5,SOURCE,RE;6,5,WALL,glass")
        Light.prepare(view)
        local first, made = maps.n, Light.made
        assert.equal(1, made)
        for _ = 1, 300 do run(view, 1 / 60); Light.prepare(view) end
        assert.equal(first, maps.n); assert.equal(made, Light.made)
        view.grid:remove(6, 5)
        view.machine = Solver.compile(view.grid:toLayout()); view.beams = view.machine.beams
        Light.prepare(view)
        assert.equal(first + 1, maps.n)
        for _ = 1, 60 do run(view, 1 / 60); Light.prepare(view) end
        assert.equal(first + 1, maps.n)           -- and that was all of it, nothing follows
    end) end)

    it("goes with what a Boost holds, also when no beam is left that could change, and nothing gets quieter for that", function() with(true, function(Light, maps)
        local view = board("1;5,5,BOOSTER,WEN;5,3,SOURCE,BS")
        for _ = 1, 120 do run(view, 1 / 60); Light.prepare(view) end
        view.grid:remove(5, 3)
        view.machine = Solver.compile(view.grid:toLayout()); view.beams = view.machine.beams
        Light.prepare(view)
        local before, strong = maps.n, Light.state()[4]
        for _ = 1, 60 do run(view, 1 / 60); Light.prepare(view); assert(Light.state()[4] >= strong - 1e-6, "quieter") end
        assert(maps.n > before + 10, "it is looked at while it fades")
        for _ = 1, 300 do run(view, 1 / 60); Light.prepare(view) end
        local after = maps.n
        assert.equal(nil, (next((lights(Light, view)))))
        for _ = 1, 120 do run(view, 1 / 60); Light.prepare(view) end
        assert.equal(after, maps.n)                -- and once it is dark nobody looks any more
    end) end)
    it("has a new map for every second picture at most while a machine runs, and at 120 a second for every third", function() with(true, function(Light)
        for _, rate in ipairs({ 60, 120 }) do
            local view = board(Boards.chase)
            Light.prepare(view)
            local from = Light.made
            for _ = 1, rate * 4 do run(view, 1 / rate); Light.prepare(view) end
            assert(Light.made > from + 60 and Light.made - from <= rate * 4 / (rate / 60 + 1) + 2, rate .. ": " .. Light.made - from .. " maps in 4 seconds")
        end
    end) end)

    it("never makes more than one map in a picture, also with three boards", function() with(true, function(Light)
        local view = board(Boards.chase)
        view.modal = { now = board(Boards.rhythm), after = board("1;2,5,SOURCE,RE") }
        local before = Light.made
        for i = 1, 60 do
            run(view, 1 / 60); run(view.modal.now, 1 / 60); run(view.modal.after, 1 / 60)
            Light.prepare(view)
            assert(Light.made <= before + 1, "picture " .. i)
            before = Light.made
        end
    end) end)

    it("is quieter while a machine runs and comes back when all is still, slowly", function() with(true, function(Light)
        local view = board(Boards.chase)
        for _ = 1, 240 do run(view, 1 / 60); Light.prepare(view) end
        assert(near(Light.state()[4], 0.60, 0.001))
        local last = Light.state()[4]
        for _ = 1, 240 do                          -- time goes on, and nothing changes any more
            view.time = view.time + 1 / 60
            Light.prepare(view)
            local now = Light.state()[4]
            assert(now >= last and now - last < 0.004, "a jump")
            last = now
        end
        assert(near(last, 0.85, 0.001))
    end) end)

    it("has every light and every piece on a full sandbox, each once and in its own block, and the same on a small board", function() with(true, function(Light)
        for _, big in ipairs({ true, false }) do
            local view = big and board("1") or level(44)
            if big then
                view.grid.room = 8
                local seed = 7
                for y = -7, 28 do
                    for x = -7, 23, 4 do
                        seed = seed * 16807 % 2147483647
                        view.grid:place(x, y, { type = "SOURCE", config = { color = ("RGB"):sub(seed % 3 + 1, seed % 3 + 1), dir = "E" } })
                        view.grid:place(x + 2, y, { type = seed % 2 == 0 and "WALL" or "ORB", config = seed % 2 == 0 and {} or { outputs = { "E" } } })
                    end
                end
                view.machine = Solver.compile(view.grid:toLayout()); view.beams = view.machine.beams
            end
            -- What goes to the card, by where it is written
            local written, make = {}, love.data.newByteData
            love.data.newByteData = function(size)
                local d = {}
                written[#written + 1] = d
                return { setFloat = function(_, at, ...) d[at / 16] = { ... } end, size = size }
            end
            package.loaded["game.light"] = nil
            local Own = require "game.light"
            Own.prepare(view)
            love.data.newByteData = make
            local lights_, blocks, things = written[1], written[2], written[3]          -- those of the first map, the board's
            local pieces, n, m = 0, Own.state()[2], 0
            for _ in pairs(view.grid.cells) do pieces = pieces + 1 end
            for _ in pairs(things) do m = m + 1 end
            assert.equal(pieces, m); if big then assert(pieces > 500 and n > 500, pieces .. " pieces, " .. n .. " lights") end
            local light, thing, i = 0, 0, 0
            while blocks[i] do
                local b = blocks[i]
                assert.equal(light, b[1]); assert.equal(thing, b[3])                       -- one after the other, without a gap
                for k = thing, thing + b[4] - 1 do assert(things[k], "a piece is missing") end
                light, thing, i = light + b[2], thing + b[4], i + 1
            end
            assert.equal(n, light); assert.equal(pieces, thing)
            for k = 0, n - 1 do assert(lights_[2 * k], "a light is missing") end
            assert(big and i > 50 or i == 1, i .. " blocks")
            assert(#written >= 3)
        end
    end) end)

    it("on edges is away only while a piece flies, and comes back softly", function() with(true, function(Light)
        local view = board("1;2,5,SOURCE,RE;9,5,WALL,glass;5,6,MIRROR,NW")
        local strong = {}
        local thing = setmetatable({}, { __index = function() return function() end end })
        thing.send = function(_, name, v) if name == "piece" then strong[#strong + 1] = v[3] end end
        love.graphics.newShader = function() return thing end
        package.loaded["game.light"] = nil
        local Own = require "game.light"
        local function look() Own.prepare(view); strong = {}; Own.edges(view); return strong[1] or 0 end
        local full = look()
        assert(full > 5)
        view.anims["5,6"] = { dx = 0.5, dy = 0, scale = 1, angle = 0 }
        assert.equal(0, look())
        view.anims["5,6"].dx = 0.01                                        -- it lies there, though its spring still counts
        local last = 0
        for i = 1, 12 do
            view.time = view.time + 1 / 60
            local now = look()
            assert(now >= last and now - last < 0.35 * full, "picture " .. i .. ": from " .. last .. " to " .. now)
            if i <= 4 then assert(now < full) end
            last = now
        end
        assert(near(last, full, 0.01))
        view.anims["5,6"].dx, view.prefs.calm = 0.5, true
        assert(near(look(), full, 0.01), "with reduced motion nothing flies")
    end) end)

    it("runs along the outside of joined steel in one line", function() with(true, function(Light)
        local meshes, drawn = {}, {}
        local thing = setmetatable({}, { __index = function() return function() end end })
        love.graphics.newShader = function() return thing end
        love.graphics.newMesh = function(v) return { v = v, setVertexMap = function(self, map) self.map = map end } end
        love.graphics.draw = function(mesh, x, y) if x then drawn[#drawn + 1] = { mesh, x, y } end end
        package.loaded["game.light"] = nil
        local Own = require "game.light"
        -- A T of steel: every bit of its outside once, nothing inside
        local view = board("1;2,1,SOURCE,RE;4,5,WALL,steel;5,5,WALL,steel;6,5,WALL,steel;5,6,WALL,steel")
        Own.prepare(view); drawn = {}; Own.edges(view)
        assert.equal(4, #drawn)
        local length = 0
        for _, d in ipairs(drawn) do
            local v, map = d[1].v, d[1].map
            for i = 1, #map, 18 do                      -- from one point of the line to the next: four corners across, three strips
                local q = map[i]
                local ax, ay, bx, by = (v[q + 1][1] + v[q + 2][1]) / 2, (v[q + 1][2] + v[q + 2][2]) / 2, (v[q + 5][1] + v[q + 6][1]) / 2, (v[q + 5][2] + v[q + 6][2]) / 2
                local x, y = d[2] + (ax + bx) / 2, d[3] + (ay + by) / 2
                assert(math.abs(y - 4.5) > 0.3 or x < 3.2 or x > 5.8, "inside, at " .. x .. "," .. y)
                length = length + math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
            end
        end
        -- The way around: 2.73 above, 0.73 at each end, 1 below on each side, 1 + 0.73 + 1 for the leg; six round corners take 0.25 off
        assert(near(length, 8.67, 0.03), "all around it is " .. length)
    end) end)

    it("leaves a card that can't do it alone, and the game is as it was", function()
        for _, able in ipairs({ false, "broken" }) do with(able, function(Light, maps)
            local said = print
            print = function() end
            local view = board("1;2,5,SOURCE,RE")
            local ok, problem = pcall(function() for _ = 1, 3 do Light.prepare(view); Light.draw(view); Light.edges(view) end end)
            print = said
            assert(ok, problem)
            assert.equal(0, maps.n); assert.is_false(Light.ready())
        end) end
    end)

    it("can be switched off", function() with(true, function(Light, maps)
        Light.on = false
        local view = board("1;2,5,SOURCE,RE")
        Light.prepare(view); Light.draw(view); Light.edges(view)
        assert.equal(0, maps.n)
    end) end)

end)

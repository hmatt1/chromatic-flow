-- What a Boost does to a beam, and what of it is the player's doing. No drawing here, see renderer_spec for that

local Power   = require "game.power"
local Solver  = require "game.solver"
local Grid    = require "game.grid"
local Board   = require "game.board"
local Objects = require "game.objects"
local Levels  = require "game.level_book"
local Haptics = require "game.haptics"
local STEP = Objects.Rules.STEP

local function board(text)
    local g = Grid.new()
    Board.decode(text, g)
    return g
end
local function compile(g) return Solver.compile(g:toLayout()) end
local function run(m, seconds) for _ = 1, seconds / STEP do m:step(STEP) end end

-- A red beam from the left through a Boost at 6,5 with its bolt up, and what comes from above
local BEAM = "1;2,5,SOURCE,RE;6,5,BOOSTER,WEN"
local function change(g, before, what)
    local old = compile(g)
    run(old, before)
    what(g)
    local new = compile(g)
    return Power.begin(old, new, 0), new
end
local function light(color) return function(g) g:place(6, 2, { type = "SOURCE", config = { color = color, dir = "S" } }) end end

-- Lets it go on until it is over. Returns when that was
local function finish(powers, m, g)
    local t = 0
    while not powers.lead.over and t < 5 do
        m:step(STEP); t = t + STEP
        local p = powers.lead.p
        Power.follow(powers, g, t)
        assert(powers.lead.p >= p and powers.lead.p <= 1, "it goes back")
    end
    return t
end

describe("Power", function()

    it("tells what joins a beam from what holds it back", function()
        local function work(r, g, b, ...) return Power.work({ r = r, g = g, b = b }, ...) end
        local more, less = work(1, 0, 0, 1, 0, 0); assert(math.abs(more - 2) < 1e-9 and less == 0, "three times as strong")
        more, less = work(0, 0, 1, 1, 0, 0); assert(more == 0 and less == 1, "stopped")
        more, less = work(0, 0, 0, 1, 1, 0); assert(more == 0 and less == 0, "let through")
        more, less = work(1 / 3, 1 / 3, 1 / 3, 1, 0, 0); assert(math.abs(more - 2) < 1e-9 and less < 1e-9, "white carries all there is")
        more, less = work(1, 0, 0, 1, 1, 0); assert(math.abs(more - 1) < 1e-9 and less == 0.5, "red joins yellow, and green is held back")
        more, less = work(1, 0, 0, 0, 0, 0); assert(more == 0 and less == 0, "no beam")
    end)

    it("knows beforehand what will come of a change, and how long it takes", function()
        for _, c in ipairs({ { "R", "strong", BEAM }, { "B", "held", BEAM }, { "R", "full", "1;6,5,BOOSTER,WEN" } }) do
            local g = board(c[3])
            local powers, m = change(g, 1, light(c[1]))
            assert.equal(1, #powers); assert.equal(c[2], powers.lead.kind)
            local took = finish(powers, m, g)
            assert.equal(c[2], powers.lead.kind); assert.equal(1, powers.lead.p)
            assert(took <= powers.lead.long + 0.03 and took > powers.lead.long * 0.3, c[2] .. " took " .. took .. ", not " .. powers.lead.long)
        end
        -- And when that light is gone, what rests in the glass fades
        local g = board(BEAM); light("R")(g)
        local powers, m = change(g, 2, function() g:remove(6, 2) end)
        assert.equal("empty", powers.lead.kind); finish(powers, m, g); assert.equal("empty", powers.lead.kind)
    end)

    it("is only about Boosts whose bolt got other light from the change itself", function()
        local g = board(BEAM); light("R")(g)
        assert.is_nil((change(g, 2, function() g:place(12, 12, { type = "MIRROR", config = { orient = "NW" } }) end)))
        assert.is_nil((change(g, 2, function() g:remove(2, 5) end)), "the beam, not the bolt")
        -- One that is carried elsewhere full doesn't fill
        assert.is_nil((change(board("1;6,5,BOOSTER,WEN,1,0,0"), 0, function(b) local c = b:get(6, 5); b:remove(6, 5); b:place(9, 9, c) end)))
        -- The first of two Boosts in a row changes because of the player, the second because of the first
        g = board("1;2,5,SOURCE,GE;4,5,BOOSTER,WES;6,5,MIRROR,NE;2,8,SOURCE,BE;6,8,BOOSTER,WEN")
        local powers = change(g, 3, function() g:place(4, 7, { type = "SOURCE", config = { color = "R", dir = "N" } }) end)
        assert.equal(1, #powers); assert.equal(4, powers.lead.node.x); assert.equal("held", powers.lead.kind)
    end)

    it("the new strength runs on around mirrors, as far as the light goes", function()
        local g = board(BEAM .. ";9,5,MIRROR,NE;9,9,WALL,glass")
        local powers, m = change(g, 1, light("R")); finish(powers, m, g)
        local way = powers.lead.way
        assert.equal(2, #way); assert.equal(3 + 4, way.long); assert.equal("6,5,E", way.key)
        assert(way[2].dx == 0 and way[2].dy == 1 and way[2].n == 4)
        g = board(BEAM .. ";6,9,MIRROR,NW"); g.holes = { { x = 10, y = 5, entryDir = "E", target = { r = 1, g = 0, b = 0 } } }
        powers, m = change(g, 1, light("R")); finish(powers, m, g); assert.equal(4, powers.lead.way.long)          -- into a ring
        g = board(BEAM); powers, m = change(g, 1, light("B")); finish(powers, m, g); assert.is_nil(powers.lead.way)          -- nothing goes out
        -- Mirrors that lead in a circle don't lead it there for ever
        g = board("1;6,8,SOURCE,RN;6,5,BOOSTER,WEN;9,5,MIRROR,NE;9,8,MIRROR,NW;3,8,MIRROR,SW;3,5,MIRROR,NW,1,0,0")
        powers = change(g, 1, light("R")); assert(powers and powers.lead)
    end)

    it("is over after a while, also where a machine comes in between", function()
        for _, id in ipairs({ "heartbeat", "round", "stairs" }) do
            local level, g = Levels.get(id), Grid.new()
            Levels.lay(level, g)
            local old = compile(g); run(old, 1)
            Levels.solve(level, g)
            local m = compile(g)
            local powers, t = Power.begin(old, m, 0), 0
            for _ = 1, 3 / STEP do m:step(STEP); t = t + STEP; if powers then Power.follow(powers, g, t) end end
            for _, e in ipairs(powers or {}) do assert(e.over and e.over <= e.long + 0.2, id) end
        end
    end)
end)

describe("Haptics: a Boost", function()
    it("winds up or leans for about as long as the glass takes, and nothing else does", function()
        local system, felt = love.system, {}
        love.system = { playHaptic = function(style) felt[#felt + 1] = style end, stopHaptics = function() end,
            newHaptic = function(p) return { play = function() felt[#felt + 1] = p end } end }
        local ok, err = pcall(function()
            Haptics.setOn(true)
            local last = 0
            for _, long in ipairs({ 0.13, 0.22, 0.29, 0.38, 0.50, 0.67, 0.93, 1.4 }) do
                felt = {}; assert(Haptics.charge("strong", long)); assert(Haptics.charge("held", long))
                local wind, lean = felt[1], felt[2]
                assert(wind ~= lean and wind[1].duration > last, "longer"); last = wind[1].duration
                assert(long > 1 or math.abs(last - long) < 0.05, "not as long as the glass takes: " .. long)
                local up, down = wind.curves[1], lean.curves[1]
                assert(up[1][2] < up[2][2] and up[2][2] < up[3][2] and down[1][2] > down[2][2] and down[2][2] > down[3][2], "one grows, the other comes to rest")
                assert(lean[1].sharpness < wind[1].sharpness, "dull")
            end
            felt = {}
            for _, kind in ipairs({ "full", "empty", "none" }) do assert(not Haptics.charge(kind, 1)) end
            assert(not Haptics.charge("strong", 0.02), "too short to grow")
            Haptics.setOn(false); assert(not Haptics.charge("strong", 1)); assert.equal(0, #felt)
            love.system = nil; Haptics.setOn(true); assert(not Haptics.charge("strong", 1))
        end)
        love.system = system; Haptics.setOn(true)
        assert(ok, err)
    end)
end)

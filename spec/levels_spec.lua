-- Levels: every one can be solved and says so, and playing them works from first tap to last.

local saved = {
    renderer = package.loaded["game.renderer"],
    scene    = package.loaded["game.scene"],
}
package.loaded["game.renderer"] = { update = function() end, draw = function() end }
package.loaded["game.scene"] = nil

local CF     = require "game.scene"
local Levels = require "game.level_book"
local Goals  = require "game.goals"
local Grid   = require "game.grid"
local Solver = require "game.solver"
local Layout = require "game.layout"
local Save   = require "game.save"
local Screen = require "game.screen"
local Sounds = require "game.sounds"

local Coach  = require "game.coach"
local Dir    = require("game.objects").Dir

local Rules = require("game.objects").Rules
local STEP = Rules.STEP
-- How long a machine is given is written for glass at a speed of 1, and is as much shorter as that is faster
local SPEED = Rules.SPEED
local LONGEST = 32 / SPEED             -- an answer has won by then: the bulb comes back soon after, see PATIENCE in scene.lua

local function board(level)
    local g = Grid.new()
    Levels.lay(level, g); Levels.fill(level, g)
    return g
end

-- Runs a board for some time. Returns when it was solved, or nil. goals: what was reached before
local function play(level, g, seconds, goals)
    local machine = Solver.compile(g:toLayout())
    if goals then goals:reset() else goals = Goals.new(g.holes) end
    for i = 1, seconds / STEP do
        machine:step(STEP)
        if goals:update(machine.beams, STEP, true, machine) then return i * STEP end
    end
end

local function put(level, g)
    for key in pairs(g.cells) do g.cells[key] = nil end
    Levels.lay(level, g); Levels.solve(level, g)
end

-- In a level where the order counts (level.steps): does them, all or without one, each until the glass has what it needs, and off again
local function steps(level, g, skip)
    for i, s in ipairs(level.steps or {}) do if i ~= skip then
        local p = Levels.pieces(s[1])[1]
        assert(g:place(p.x, p.y, { type = p.type, config = p.config })); assert.is_nil(play(level, g, 1.5)); g:remove(p.x, p.y); assert.is_nil(play(level, g, 1))
    end end
end

-- The same, and where a Block has to be put there and taken off again, or something has to be done first, that comes before it: the player's
-- pieces wait in the tray for the steps. skip: a step that is left out. Returns when it was solved after that
local function finish(level, g, seconds, skip)
    if level.steps then
        local fixed, mine = Levels.read(level).fixed, {}
        for key, cell in pairs(g.cells) do if not fixed[key] then mine[key] = cell end end
        for key in pairs(mine) do g.cells[key] = nil end
        steps(level, g, skip)
        for key, cell in pairs(mine) do g.cells[key] = cell end
    end
    local p = Levels.read(level).lift
    if p then
        assert.is_nil(play(level, g, 7.5 / SPEED))
        assert(g:place(p.x, p.y, { type = p.type, config = {} })); assert.is_nil(play(level, g, 3 / SPEED)); g:remove(p.x, p.y)
    end
    return play(level, g, seconds)
end

describe("Levels", function()

    it("are 50, in chapters of equal size, and every one has something to discover", function()
        assert.equal(50, #Levels.LIST); assert.equal(10, Levels.PER_CHAPTER)
        local ids, lessons = {}, {}
        for i, level in ipairs(Levels.LIST) do
            assert(not ids[level.id] and not lessons[level.learn], level.id .. " is there twice")
            assert(level.id:match("^[%w_]+$"), "saving needs a plain id")
            ids[level.id], lessons[level.learn] = true, true
            assert(#level.learn > 15, level.id .. " has nothing to learn")
            assert(not level.goal and not level.tip, "the board says what it wants")
            assert.equal(i, Levels.number(level)); assert.equal(level, Levels.get(level.id))
        end
    end)

    it("have a name each", function()
        local names = {}
        for _, level in ipairs(Levels.LIST) do assert(not names[level.name], level.id .. " has the name of " .. tostring(names[level.name]) .. ": " .. level.name); names[level.name] = level.id end
    end)

    it("bring in one new piece at a time", function()
        local met, n = {}, 0
        for _, level in ipairs(Levels.LIST) do
            local l, new = Levels.read(level), 0
            for kind, count in pairs(l.give) do
                assert(count > 0)
                if not met[kind] then met[kind], n, new = true, n + 1, new + 1 end
            end
            assert(new <= 1, level.id .. " brings " .. new .. " new pieces")
            assert(#l.rings > 0 and l.w <= 11 and l.h <= 13, level.id)
        end
        assert.equal(#Layout.TRAY_TYPES, n)
    end)

    -- Which Lights a level may have, besides red, green and blue: those are what everything is made of, and what a Prism makes.
    -- The others in Light are what players find out how to make. After that only where one says more than what it is made of would, or where
    -- glass has something to pick out of it. In the order they are on the map
    local OTHERS = { sides = "M", dye = "Y",
        enough = "Y", rainbow = "W", snow = "MY", behind = "M", everything = "W", g_culprit = "Y", g_common = "CY", standin = "MW", key = "Y", evenmore = "W",
        mind = "W", g_remember = "W", both = "W", copy = "W", g_lock = "W", stack = "W", wheel = "W", g_stays = "W", stairs = "W" }
    -- Next to each other on a small screen these are too much alike
    local ALIKE = { { "Y", "O" }, { "B", "V" }, { "M", "V" }, { "W", "C" } }

    it("have no two colors that look alike, and only the Lights they are meant to have", function()
        local first
        for i, level in ipairs(Levels.LIST) do
            local colors, others, n = {}, "", 0
            for token in level.map:gmatch("%S+") do
                local light, ring = token:match("^%??([RGBYMCWOV])[%^>v<]$"), token:match("^%*(%u+)[%^>v<][!~]*$")
                for c in (light or ring or ""):gmatch(".") do colors[c] = true end
                if light and not ("RGB"):find(light) then
                    assert(token:sub(1, 1) ~= "?", level.id .. ": a player's own Light is red, green or blue")
                    if not others:find(light) then others = others .. light end
                end
            end
            assert.equal(OTHERS[level.id] or "", others)
            -- In the last one white is only in the Lights beside the glass, and no ring wants it
            for _, pair in ipairs(ALIKE) do assert(level.id == "stairs" and pair[1] == "W" or not (colors[pair[1]] and colors[pair[2]]), level.id .. " has " .. pair[1] .. " and " .. pair[2]) end
            for _ in pairs(colors) do n = n + 1 end
            if i <= 10 then assert(n <= 3, level.id .. " has " .. n .. " colors") end
            if colors.W then first = first or i end
        end
        assert.equal("enough", Levels.LIST[first].id)            -- it is made there, and nobody has seen it before
    end)

    -- One the player has made already is no promise any more: yellow is made in level 2
    it("keep what the colors of Light promise: each is made by the player, out of others, in a level that has no such Light", function()
        local first = {}
        local function makes(n, color)
            local level = Levels.LIST[n]
            return level.map:find("%*" .. color .. "[%^>v<]") and not level.map:find("[^%*%a]" .. color .. "[%^>v<]") and (Levels.read(level).give.ORB or 0) > 0
        end
        for i = 1, 10 do
            for color in (OTHERS[Levels.LIST[i].id] or ""):gmatch(".") do
                for n = 1, #Levels.LIST do if makes(n, color) then first[color] = first[color] or n end end
                assert(first[color], "nobody ever makes the color of " .. Levels.LIST[i].id)
            end
        end
        assert.equal(2, first.Y); assert(first.M > Levels.number(Levels.get("sides")), "a promise comes first")
    end)

    for _, level in ipairs(Levels.LIST) do
        it(level.name .. ": not solved yet, and the solution solves it", function()
            assert.is_nil(play(level, board(level), 30 / SPEED))
            local g, lift = board(level), Levels.read(level).lift
            put(level, g)
            local l, extra = Levels.read(level), 0
            for kind, left in pairs(Levels.left(level, g)) do
                local over = left - (level.spare and level.spare[kind] or 0) - (lift and lift.type == kind and 1 or 0)
                if level.give then assert(over >= 0, "there is no " .. kind .. " for it"); extra = extra + over else assert.equal(0, over) end
            end
            for _, p in ipairs(l.solution) do assert(l.give[p.type], "there is no " .. p.type .. " for it") end
            assert.equal(level.give ~= nil, extra > 0, "give is there to have a trap in the tray")
            local t = finish(level, g, 60 / SPEED)
            assert(t, "the solution doesn't work")
            assert(t < LONGEST, "takes " .. t .. " seconds")
        end)

        it(level.name .. ": every piece of the solution is needed", function()
            for _, p in ipairs(Levels.read(level).solution) do
                local g = board(level)
                put(level, g); g:remove(p.x, p.y)
                assert(not finish(level, g, 30 / SPEED), "works without the " .. p.type .. " at " .. p.x .. "," .. p.y)
            end
        end)

        if level.steps then it(level.name .. ": every step is needed, and the answer alone does nothing", function()
            for i = 1, #level.steps do
                local g = board(level); put(level, g)
                assert(not finish(level, g, 30 / SPEED, i), "works without step " .. i)
            end
            local g = board(level); put(level, g); assert.is_nil(play(level, g, 30 / SPEED))
        end) end
    end

    -- In these, a Block changes what the board remembers. The board itself has to see to it that the Block can't stay, and that
    -- nothing but its own square will do
    for _, level in ipairs(Levels.LIST) do
        local l = Levels.read(level)
        if l.lift then
            it(level.name .. ": is solved by taking the Block off again, and only from its own square", function()
                local g = board(level); put(level, g)
                assert.is_nil(play(level, g, 20 / SPEED)); g:place(l.lift.x, l.lift.y, { type = "WALL", config = {} })
                assert.is_nil(play(level, g, 20 / SPEED)); g:remove(l.lift.x, l.lift.y)
                assert(play(level, g, 20 / SPEED), "it doesn't work"); assert(play(level, g, 20 / SPEED), "it doesn't last")
                for y = 1 - g.room, l.h + g.room do for x = 1 - g.room, l.w + g.room do          -- and none beyond the map
                    if (x ~= l.lift.x or y ~= l.lift.y) and not g:get(x, y) and not g:getHole(x, y) then
                        local other = board(level); put(level, other); play(level, other, 3 / SPEED)
                        other:place(x, y, { type = "WALL", config = {} }); assert.is_nil(play(level, other, 9 / SPEED), "a Block may stay at " .. x .. "," .. y)
                        other:remove(x, y); assert.is_nil(play(level, other, 9 / SPEED), "a Block at " .. x .. "," .. y .. " does it too")
                    end
                end end
            end)
        end
    end

    -- docs/rules.md: V4, V5, V8 and E3
    it("have more than one answer, but for those that are here", function()
        local Answers, ONE = require "game.answers", {
            first = "the first touch", mix = "the first Orb, where the two meet", held = "light that holds light back is met", sides = "one Mirror, both sides",
            g_orange = "how much of each is met: the second red has only one way in", rainbow = "a new piece, alone", brighter = "a new piece, alone",
            g_chain = "holding back what holds back is met: nothing gets in between",
            mind = "light that feeds its own glass is met", g_remember = "the end of it is one Mirror: what comes before is the level",
            g_lock = "the end of it is one Mirror: what comes before is the level",
            -- A hard level may have one answer, the lead has decided. For these all there is has been searched, by tools/lab/main.lua answers or moves
            snow = "hard: what is missing in one mix can come only out of the other", more = "hard: the color that is taken out has one way back in",
            standin = "hard: which beam stands in for which is all of it", key = "hard: two Boosts, and only one way round does one open the other",
            both = "hard: one Orb writes the mix and then reads it", copy = "hard: three moves in this order, and the end of it is one Mirror",
            stack = "hard: six moves in this order, and the end of it is one Mirror", wheel = "hard: four moves in this order, and the end of it is one Mirror" }
        for _, level in ipairs(Levels.LIST) do assert.equal(ONE[level.id] ~= nil, #Answers.of(level) == 1, level.id .. ": " .. #Answers.of(level) .. " answers") end
    end)

    it("let players build a real part: at least two pieces, but where something is met for the first time", function()
        local FIRST = { first = "a Mirror", mix = "an Orb", held = "that a color holds back", sides = "the other side of a Mirror", share = "that an Orb shares, and can be set",
            rainbow = "a Prism", brighter = "a Boost", wash = "that glass forgets", mind = "that light can keep its own glass full" }
        for i, level in ipairs(Levels.LIST) do
            local l = Levels.read(level); local n = #l.solution + (l.lift and 1 or 0) + #(level.steps or {})
            assert.equal(FIRST[level.id] ~= nil, n < 2, level.id .. ": " .. n)
            if i > 40 then assert(n >= 4, level.id .. ": in Machines it is a machine, not its last piece") end
        end
    end)

    it("are won at most 5 seconds after the last piece, whichever it is", function()
        for _, level in ipairs(Levels.LIST) do
            local l = Levels.read(level)
            local boosts = false; for _, p in pairs(l.fixed) do boosts = boosts or p.type == "BOOSTER" end; for _, p in ipairs(l.solution) do boosts = boosts or p.type == "BOOSTER" end
            for k, p in ipairs(l.lift and { l.lift } or boosts and l.solution or {}) do
                local g = board(level); put(level, g)
                local t
                if l.lift or level.steps then t = finish(level, g, 20)
                else
                    g:remove(p.x, p.y); assert.is_nil(play(level, g, 15 / SPEED)); g:place(p.x, p.y, { type = p.type, config = p.config })
                    t = play(level, g, 20)
                end
                assert(t and t <= 5.05, level.id .. ": " .. tostring(t) .. " s after piece " .. k)
            end
            local g = board(level); put(level, g); local t = finish(level, g, 20)          -- all at once, as it is for the first time
            assert(t and t <= 5.05, level.id .. ": " .. tostring(t) .. " s")
        end
    end)

    it("no ring and no glass flashes more than three times a second, whatever is in the glass", function()
        for _, level in ipairs(Levels.LIST) do if Levels.flashes(level) then
            for glass = 0, 3 do
                local g = board(level); put(level, g)
                for _, c in pairs(g.cells) do if c.type == "BOOSTER" then c.glass = { r = glass == 1 and 1 or 0, g = glass == 2 and 1 or 0, b = glass == 3 and 1 or 0 } end end
                local machine, on, ups = Solver.compile(g:toLayout()), {}, {}
                local function see(key, v, high, low, now)
                    if on[key] == nil then on[key], ups[key] = v > high, {}
                    elseif on[key] and v < low then on[key] = false
                    elseif not on[key] and v > high then
                        on[key] = true; table.insert(ups[key], now)
                        assert(#ups[key] < 4 or now - ups[key][#ups[key] - 3] >= 1, level.id .. ": " .. key .. " flashes too fast")
                    end
                end
                for i = 1, 12 / STEP do
                    machine:step(STEP)
                    for h, ring in ipairs(g.holes) do local b = Goals.beamAt(ring, machine.beams); if b then see("ring " .. h, b.r + b.g + b.b, 0.1, 0.06, i * STEP) end end
                    for k, node in ipairs(machine.nodes) do if node.type == "BOOSTER" then for _, c in ipairs({ "r", "g", "b" }) do see("glass " .. k .. c, node.cell.glass[c], 0.5, 0.3, i * STEP) end end end
                end
            end
        end end
    end)

    it("the beam that changes between two colors does so evenly, quickly and without a gap, whatever is in the glass", function()
        local measure, level = require("tools.lab.blink").measure, Levels.get("blink")
        for _, glass in ipairs({ "clear", "R", "G", "B" }) do
            local m = assert(measure(level, Levels.read(level).solution, glass), "comes to rest")
            assert(math.abs(m.first - m.second) < 0.05 / SPEED, m.first .. " s and " .. m.second .. " s")
            assert(m.first > 2.2 / SPEED and m.change < 0.45 / SPEED and m.mixed < 0.3 / SPEED, m.first .. " " .. m.change .. " " .. m.mixed)
            assert(m.low >= Goals.FAINT, "goes dark: " .. m.low)
        end
    end)

    it("use a Prism only to split light, with at least two of its colors needed", function()
        local found = 0
        for _, level in ipairs(Levels.LIST) do
            local g = board(level)
            put(level, g)
            for key, cell in pairs(g.cells) do
                if cell.type == "PRISM" then
                    found = found + 1
                    local c, used = cell.config, 0
                    for _, side in ipairs({ "outputR", "outputG", "outputB" }) do
                        local was = c[side]
                        c[side] = c.inputFace                  -- sent back to where it came from, so it is lost
                        if not play(level, g, 40 / SPEED) then used = used + 1 end
                        c[side] = was
                    end
                    assert(used >= 2, level.name .. " needs only " .. used .. " color of the Prism at " .. key)
                end
            end
        end
        assert.equal(7, found)
    end)

    it("a hard one can wait: three are open in a chapter, and eight solved open the next", function()
        local solved = {}
        local function open()
            local out = {}
            for i = 1, 50 do if Levels.isOpen(i, solved) and not solved[Levels.LIST[i].id] then out[#out + 1] = i end end
            return table.concat(out, " ")
        end
        local function solve(...) for _, i in ipairs({ ... }) do solved[Levels.LIST[i].id] = true end end
        assert.equal("1 2 3", open())
        solve(2); assert.equal("1 3 4", open())
        solve(1, 4, 5, 6, 7, 8); assert.equal("3 9 10", open())
        solve(9); assert.equal("3 10 11 12 13", open())
        assert.equal(Levels.LIST[11], Levels.after(10, solved)); assert.equal(Levels.LIST[10], Levels.after(9, solved))
        solve(11, 12, 13, 14, 15, 16, 17); assert.equal("3 10 18 19 20", open())
        assert.is_nil(Levels.after(20, solved))                 -- the next chapter is still closed
        -- Somebody who was further on under older rules stays there
        solved = {}; solve(34); assert.equal("1 2 3 11 12 13 21 22 23 31 32 33", open())
        for i = 1, 50 do solve(i) end
        assert.is_nil(Levels.after(50, solved)); assert.equal("", open())
    end)
end)

describe("Goals", function()
    local function ring(t) t.x, t.y, t.entryDir, t.target = 1, 1, "E", { r = 1, g = 0, b = 0 }; return t end
    local ON, OFF = { ["1,1,E"] = { r = 1, g = 0, b = 0 } }, { ["1,1,E"] = { r = 0.02, g = 0, b = 0 } }
    local function run(goals, beams, seconds)
        local won = false
        for _ = 1, seconds / STEP do won = goals:update(beams, STEP) or won end
        return won
    end

    it("a steady ring must stay lit for a moment, and is won once", function()
        local g = Goals.new({ ring({}) })
        assert.is_false(run(g, ON, 0.3)); run(g, OFF, 0.1)
        assert.is_false(run(g, ON, 0.3)); assert.is_true(run(g, ON, 0.1))
        assert.is_false(run(g, ON, 5))
        g:reset(); assert.is_true(run(g, ON, 2))
    end)

    it("a flashing ring counts how often it lights up, and starts over after an edit", function()
        local r = ring({ flashes = 3 })
        local g = Goals.new({ r })
        run(g, ON, 1); assert.equal(0, g:count(r))        -- lit from the start is no flash
        for i = 1, 2 do run(g, OFF, 1); run(g, ON, 1); assert.equal(i, g:count(r)) end
        g:reset(); assert.equal(0, g:count(r))
        local won = false
        for _ = 1, 4 do won = run(g, OFF, 1) or won; won = run(g, ON, 1) or won end
        assert.is_true(won)
    end)

    it("another bright color ends a flash as the dark does", function()
        local r = ring({ flashes = 3 }); local g = Goals.new({ r }); run(g, OFF, 1); run(g, ON, 1); assert.equal(1, g:count(r))
        local other = {}; for key in pairs(ON) do other[key] = { r = 0, g = 0, b = 2 } end
        run(g, other, 1); run(g, ON, 1); assert.equal(2, g:count(r))
    end)

    it("a ring in a hurry is content once it had its flashes, even if the win comes later", function()
        local g = Goals.new({ ring({ flashes = 3, within = 7 }) })
        run(g, OFF, 1); run(g, ON, 0.1)
        run(g, OFF, 3); run(g, ON, 0.1)
        run(g, OFF, 3.5)                           -- the third flash comes just before time is up
        assert.is_true(run(g, ON, 1.5))
    end)

    it("a ring with an order keeps its colors when something is changed, but they are no news", function()
        local r = ring({}); r.order = { r.target, { r = 0, g = 1, b = 0 } }
        local g = Goals.new({ r }); run(g, OFF, 1); run(g, ON, 3); assert.equal(1, g:count(r))
        g:reset(); assert.equal(1, g:count(r)); assert(g.clock - g.times[r][1] > 0.2)
        run(g, ON, 1); assert.equal(1, g:count(r)); assert.equal(r.order[2], g:wants(r))
        run(g, { ["1,1,E"] = r.order[2] }, 0.5); assert.equal(2, g:count(r)); assert(g.times[r][2] > 0.9)
        g:reset(true); assert.equal(0, g:count(r)); assert.equal(r.order[1], r.target)
    end)

    it("a ring whose colors take turns fills with them one after the other, and by itself: a change on the board starts it over", function()
        local red, blue = { r = 1, g = 0, b = 0 }, { r = 0, g = 0, b = 1 }
        local r = ring({ flashes = 4 }); r.order = { red, blue, red, blue }
        local RED, BLUE, MIX = { ["1,1,E"] = red }, { ["1,1,E"] = blue }, { ["1,1,E"] = { r = 1, g = 0, b = 1 } }
        local g = Goals.new({ r }); run(g, MIX, 1); assert.equal(0, g:count(r)); assert.equal("wrong_color", Goals.state(r, MIX))
        run(g, BLUE, 1); assert.equal(0, g:count(r)); assert.is_true(g.on[r]); assert.equal(blue, r.target)     -- the red one comes first
        run(g, RED, 1); assert.equal(1, g:count(r)); run(g, RED, 5); assert.equal(1, g:count(r))
        run(g, MIX, 0.4 / SPEED); assert.equal("faint", Goals.state(r, MIX))                    -- a glimpse on the way is not wrong
        run(g, MIX, 0.5 / SPEED); assert.equal("wrong_color", Goals.state(r, MIX))              -- but one that stays is
        run(g, BLUE, 1); assert.equal(2, g:count(r))
        g:reset(); assert.equal(0, g:count(r)); assert.equal(red, g:wants(r))           -- nobody can fill it by hand
        run(g, RED, 1); run(g, BLUE, 1); run(g, RED, 1); assert.is_false(run(g, RED, 5)); assert.is_true(run(g, BLUE, 1))
        run(g, RED, 1); assert.is_true(g.on[r]); assert.equal(red, r.target)            -- solved, it goes on in both
    end)

    it("a ring in a hurry forgets flashes that are too long ago", function()
        for gap, wins in pairs({ [1] = true, [4] = false }) do
            local g = Goals.new({ ring({ flashes = 3, within = 7 }) })
            local won = false
            for _ = 1, 8 do won = run(g, OFF, gap) or won; won = run(g, ON, gap) or won end
            assert.equal(wins, won)
        end
    end)

end)

-- ── Playing ──────────────────────────────────────────────────────────────────

local settings, sounds
local function load()
    local s = setmetatable({}, { __index = CF })
    s:load()
    return s
end
local function new_scene(open)
    settings, sounds = { open = open }, {}
    Screen.w, Screen.h = 390, 766
    Save.get, Save.set, Save.flush = function(k) return settings[k] end, function(k, v) settings[k] = v end, function() end
    Sounds.play = function(n) sounds[#sounds + 1] = n end
    return load()
end
local function frames(s, seconds) for _ = 1, seconds * 60 do s:update(1 / 60) end end
local function tap(s, x, y) s:touchpressed(1, x, y); s:touchreleased(1, x, y) end
local function centre(r) return r.x + r.w / 2, r.y + r.h / 2 end
local function press(s, list, id)
    for _, r in ipairs(list) do if r.id == id then return tap(s, centre(r)) end end
    error("no button " .. id)
end
local function tapCell(s, x, y) tap(s, s.cam:cellCentre(x, y)); frames(s, 0.5) end
local function place(s, kind, x, y) press(s, s.view.layout.tray, "tray_" .. kind); tapCell(s, x, y) end
local function cells(s) local n = 0; for _ in pairs(s.grid.cells) do n = n + 1 end; return n end
-- "again": a tap on the selected piece. Or a handle around it
local function change(s, id)
    if id == "again" then return tapCell(s, s.view.selected.x, s.view.selected.y) end
    for _, h in ipairs(Layout.gripOf(s.view).handles) do if h.id == id then tap(s, h.x, h.y); return frames(s, 0.5) end end
    error("no handle " .. id)
end

describe("Playing levels", function()

    it("someone new is in level 1 at once, solves it and goes on", function()
        local s = new_scene()
        assert.equal("first", s.level.id); assert.is_nil(s.view.screen)
        assert.equal(1, #s.view.layout.tray)
        place(s, "MIRROR", 4, 6)
        assert.equal(0, s.view.level.left.MIRROR); assert.is_nil(s.view.armed)
        frames(s, 1); assert.is_not_nil(s.view.won); assert.equal("first", settings.solved)
        tap(s, centre(s.view.layout.next)); assert.equal("next", sounds[#sounds])
        assert.equal("mix", s.level.id); assert.is_nil(s.view.screen); assert.is_nil(s.view.won)
        -- Back to the first one: it is as it was left, and there is no fanfare again
        s:_open("level:first"); sounds = {}
        frames(s, 2)
        assert.is_not_nil(s.view.won); assert.is_true(s.view.won.quiet); assert.equal(0, #sounds)
    end)

    it("a level's own pieces show a lock, and can't be moved, turned or deleted", function()
        local s = new_scene("level:first")
        tapCell(s, 1, 6)
        assert.is_nil(s.view.selected); assert.equal(1, s.view.lockMark.x); assert.equal("reject", sounds[#sounds])
        tapCell(s, 1, 6); assert.equal("E", s.grid:get(1, 6).config.dir)
        assert.same({ color = "R", dir = "E" }, s.grid:get(1, 6).config)
        local x, y = s.cam:cellCentre(1, 6)
        s:touchpressed(1, x, y); s:touchmoved(1, x + 60, y - 60); assert.is_nil(s.view.drag); s:touchreleased(1, x + 60, y - 60)
        assert.equal(1, cells(s))
    end)

    it("a Block in a level is not selected, whichever way it comes to its square, but it can be dragged", function()
        local s = new_scene("level:wash"); local kind = "WALL"
        place(s, kind, 2, 2); assert.is_nil(s.view.selected); assert.equal("drop", sounds[#sounds])
        local n = #sounds; tapCell(s, 2, 2); tapCell(s, 2, 2); assert.is_nil(s.view.selected); assert.equal(n, #sounds)
        assert.is_nil(s.known.select); assert.is_nil(s.grid:get(2, 2).config.look)
        local x, y = s.cam:cellCentre(2, 2); s:touchpressed(1, x, y); assert.is_nil(s.view.pressedCell)                -- there is nothing to change about it, so it doesn't give
        s:touchmoved(1, x, y - 12); frames(s, 0.7); local tx, ty = s.cam:cellCentre(5, 6); s:touchmoved(1, tx, ty + 44); frames(s, 0.1); s:touchreleased(1, tx, ty + 44)
        assert.equal(kind, s.grid:get(5, 6).type); assert.is_nil(s.view.selected)
        -- Something else that is selected is let go of
        s.grid:place(6, 2, { type = "MIRROR", config = { orient = "NW" } }); s:_select(6, 2); tapCell(s, 5, 6); assert.is_nil(s.view.selected); assert.equal("deselect", sounds[#sounds])
    end)

    it("a piece of a level that is let go over the bin goes in, and is in the tray again", function()
        local s = new_scene("level:first"); place(s, "MIRROR", 2, 2)
        local x, y = s.cam:cellCentre(2, 2); local down = s.view.layout.dock.y + 40
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 12); frames(s, 0.5); s:touchmoved(1, x, down); s:touchreleased(1, x, down)
        assert.equal(1, s.view.level.left.MIRROR); assert.equal("delete", sounds[#sounds])
        place(s, "MIRROR", 2, 2); s:_reset(); assert.equal("reset", sounds[#sounds])
        s:_open("mine"); s:_place(5, 5, "MIRROR", { orient = "NW" }); s:_delete(5, 5); assert.equal("delete", sounds[#sounds])
    end)

    it("the tray runs out, and gets a piece back when it is deleted", function()
        local s = new_scene("level:first")
        place(s, "MIRROR", 2, 2)
        s.view.selected = nil
        local x, y = centre(s.view.layout.tray[1])
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 200); assert.is_nil(s.view.drag); s:touchreleased(1, x, y - 200)
        tap(s, x, y); assert.is_nil(s.view.armed); assert.equal(2, cells(s))
        s:_delete(2, 2)
        assert.equal(1, s.view.level.left.MIRROR)
    end)

    it("a level is solved a moment after its last ring has its light, whatever it is made of", function()
        for _, level in ipairs(Levels.LIST) do
            local s, lift = new_scene("level:" .. level.id), Levels.read(level).lift
            for _, step in ipairs(level.steps or {}) do
                local p = Levels.pieces(step[1])[1]
                s:_place(p.x, p.y, p.type, p.config); frames(s, 1.5); assert.is_nil(s.view.won); s:_delete(p.x, p.y); frames(s, 1); assert.is_nil(s.view.won)
            end
            if level.steps then Levels.solve(level, s.grid)
            else s.grid.cells = {}; Levels.lay(level, s.grid); Levels.solve(level, s.grid) end
            s:_edited()
            if lift then frames(s, 1); s:_place(lift.x, lift.y, lift.type, {}); frames(s, 1.2); assert.is_nil(s.view.won); s:_delete(lift.x, lift.y) end
            local n, since = 0, nil                    -- since when all rings have been lit, or counted enough
            while not s.view.won and n < 60 * LONGEST do
                s:update(1 / 60); n = n + 1
                local all = true
                for _, ring in ipairs(s.goals.rings) do all = all and s.goals:satisfied(ring) end
                since = all and (since or n) or nil
            end
            assert(s.view.won, level.id); assert(n - since <= 24, level.id .. ": took " .. n - since .. " frames")
        end
    end)

    -- Where the light of a Boost has to stay: whatever is in the glass to begin with, of the player's or the level's
    local GLASS = { { 0, 0, 0 }, { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }
    local function withGlass(level, pieces, glass)
        local g = Grid.new(); Levels.lay(level, g)
        for _, p in ipairs(pieces) do assert(g:place(p.x, p.y, { type = p.type, config = p.config })) end
        local boost = false
        for _, c in pairs(g.cells) do
            if c.type == "BOOSTER" then boost, c.glass = true, { r = glass[1], g = glass[2], b = glass[3] } end
        end
        return g, boost
    end
    local function steady(level)
        if Levels.read(level).lift or level.steps then return false end          -- what is in the glass is what such a board remembers
        for _, ring in ipairs(Levels.read(level).rings) do if ring.flashes or ring.order then return false end end
        return (Levels.read(level).give.BOOSTER or 0) > 0 or withGlass(level, {}, GLASS[1]) and select(2, withGlass(level, {}, GLASS[1]))
    end
    -- Runs a board: when it was solved, and for how long all rings had been lit by then
    local function watch(level, g, seconds)
        local machine, goals, since = Solver.compile(g:toLayout()), Goals.new(g.holes), nil
        for i = 1, seconds / STEP do
            machine:step(STEP)
            local won, all = goals:update(machine.beams, STEP, true, machine), true
            for _, ring in ipairs(g.holes) do all = all and goals.on[ring] end
            since = all and (since or i) or nil
            if won then return i * STEP, (i - since) * STEP end
        end
    end

    it("nobody waits for a Boost: answers of every kind win at once when their rings are lit", function()
        local Answers, own = require "game.answers", require "spec.own_ways"
        local levels, n = 0, 0
        for _, level in ipairs(Levels.LIST) do if steady(level) then
            levels = levels + 1
            local list = Answers.of(level)
            local some = { own[level.id] and Levels.pieces(own[level.id]) }
            for i = 0, 5 do some[#some + 1] = Answers.pieces(level, list[1 + math.floor(i * (#list - 1) / 5)]) end
            for _, pieces in ipairs(some) do for _, glass in ipairs(GLASS) do
                local t, waited = watch(level, (withGlass(level, pieces, glass)), LONGEST)
                assert(t, level.id .. ": " .. Answers.write(level, pieces) .. " doesn't win")
                assert(waited <= 0.4, level.id .. ": waited for " .. waited)
                n = n + 1
            end end
        end end
        assert.equal(17, levels); assert(n > 200, n)
    end)

    it("looking ahead changes nothing: the machine goes on as if nobody had", function()
        local level, ahead = Levels.get("key"), 0
        local function run(look)
            local g = withGlass(level, Levels.read(level).solution, GLASS[2])
            local m, light = Solver.compile(g:toLayout()), {}
            for i = 1, 400 do
                m:step(STEP)
                if look and i % 7 == 0 then
                    if i % 14 == 0 then m:remember() end
                    if m.other then ahead = ahead + 1; m:swap(); for _ = 1, 9 do m:step(STEP) end; m:swap() end
                end
                for key, beam in pairs(m.beams) do light[i .. key] = beam.r + 2 * beam.g + 4 * beam.b end
            end
            return light
        end
        assert.same(run(false), run(true)); assert(ahead > 20)
    end)

    it("a board from an older map of a level isn't used, and strange ones do no harm", function()
        local level = Levels.get("copy")
        local function fill(text) local g = Grid.new(); Levels.lay(level, g); return Levels.fill(level, g, text), g end
        local g = Grid.new(); Levels.lay(level, g); Levels.solve(level, g)
        local Board = require "game.board"
        local text = Board.encode(g)
        assert.is_true((fill(text)))
        local turned = text:gsub("SOURCE,W(%a)", function(d) return "SOURCE,W" .. (d == "N" and "S" or "N") end)
        assert(turned ~= text); assert.is_false((fill(turned)))
        assert.is_false((fill(text:gsub(";[^;]*WALL[^;]*", "", 1))))
        local ok, err = pcall(fill, text .. ";999999999999999999999999,1,MIRROR,NW;0,0,MIRROR,NW"); assert(ok, err)
    end)

    it("a tap on a ring opens nothing, it only lets go of what is selected", function()
        local s = new_scene("level:first")
        place(s, "MIRROR", 2, 2); s:_select(2, 2)
        tapCell(s, 4, 2); assert.is_nil(s.view.selected); assert.is_nil(s.view.lockMark)
    end)

    it("no level asks or explains anything before it can be played, whoever opens it", function()
        for _, level in ipairs(Levels.LIST) do
            local s = new_scene("level:" .. level.id)
            assert.is_nil(s.view.modal); assert.is_nil(s.view.screen)
            s:touchpressed(1, centre(s.view.layout.hint)); assert.equal("hint", s.view.pressed)
        end
    end)

    it("holding a piece doesn't stop the clock, so a slow machine stays too slow", function()
        local s = new_scene("level:faster"); place(s, "MIRROR", 2, 2); s.view.selected = nil
        local ring = s.grid.holes[1]
        local x, y = s.cam:cellCentre(2, 2)
        for _ = 1, 12 do
            s:touchpressed(1, x, y); s:touchmoved(1, x + 30, y); frames(s, 2.5)
            s:touchmoved(1, x + 1, y); s:gestureCancel(); s.gestures:cancel()
            frames(s, 1)
        end
        assert(s.goals.clock > 40, "the clock stood still"); assert.is_nil(s.view.won)
        assert(s.goals:count(ring) < ring.flashes)
    end)

    it("faster beats too slowly as it comes, whatever is in its glass; one way made shorter isn't enough, but never slower, and two are", function()
        local level = Levels.get("faster")
        local function beat(text, glass)
            local g = Grid.new(); Levels.lay(level, g)
            for _, p in ipairs(Levels.pieces(text)) do assert(g:place(p.x, p.y, { type = p.type, config = p.config })) end
            for _, c in pairs(g.cells) do if c.type == "BOOSTER" then c.glass = { r = glass == 1 and 1 or 0, g = glass == 2 and 1 or 0, b = glass == 3 and 1 or 0 } end end
            local machine, goals, won, last, first, n = Solver.compile(g:toLayout()), Goals.new(g.holes), nil, false, nil, 0
            for i = 1, 40 / STEP do
                machine:step(STEP); won = goals:update(machine.beams, STEP, true, machine) or won
                local lit = Goals.state(g.holes[1], machine.beams) == "lit"
                if lit and not last and i * STEP > 10 then first, n = first or i, n + 1; last = lit; first = first else last = lit end
                if n == 9 then return won, (i - first) * STEP / 8 end
            end
            error("comes to rest with " .. text)
        end
        for glass = 0, 3 do
            local won, slow = beat("", glass); assert(not won, "solved as it comes")
            -- by: how much faster at least. Close to where it comes to rest a round is nearly as long as it can be, so a little shorter changes little
            for one, by in pairs({ ["5,6 \\  4,6 /"] = 0.3, ["5,4 \\  4,4 /"] = 0.1, ["5,3 \\  4,3 /"] = 0.1, ["5,2 \\  4,2 /"] = 0, ["5,9 /  5,8 \\"] = 0.1, ["7,9 /  7,8 \\"] = 0 }) do
                local w, t = beat(one, glass); assert(not w, one .. " is enough"); assert(t < slow - by, one .. " isn't faster")
            end
            local w, fast = beat("5,6 \\  4,6 /  5,9 /  5,8 \\", glass); assert(w); assert(fast < 0.7 * slow, fast .. " s after " .. slow)
        end
    end)

    it("toomany rests with four, whichever way round they stand and whatever is in them, and has two answers with three", function()
        local level, wins = Levels.get("toomany"), {}
        local function solved(set, glass)
            local g = Grid.new(); Levels.lay(level, g)
            for _, p in ipairs(Levels.pieces(set)) do assert(g:place(p.x, p.y, { type = p.type, config = p.config })) end
            for _, c in pairs(g.cells) do if c.type == "BOOSTER" then c.glass = { r = glass == 1 and 1 or 0, g = glass == 2 and 1 or 0, b = glass == 3 and 1 or 0 } end end
            return play(level, g, 8) ~= nil
        end
        -- Where beams cross there are two ways for each: which one goes through, which one is on the bolt
        local WAYS = { { "2,3 +WS  ", "2,3 +SW  " }, { "4,3 +NW  ", "4,3 +WN  " }, { "4,5 +EN  ", "4,5 +NE  " }, { "2,5 +SE  ", "2,5 +ES  " } }
        for n = 0, 15 do
            local four = {}
            for i = 1, 4 do four[i] = WAYS[i][math.floor(n / 2 ^ (i - 1)) % 2 + 1] end
            for glass = 0, 3 do assert(not solved(table.concat(four), glass), table.concat(four)) end
            for i = 1, 4 do for _, mirror in ipairs({ " /  ", " \\  " }) do
                local boost = four[i]; four[i] = boost:sub(1, 3) .. mirror
                if solved(table.concat(four), 0) then wins[table.concat(four)] = true end
                four[i] = boost
            end end
        end
        local count = 0; for _ in pairs(wins) do count = count + 1 end
        assert.equal(2, count)
    end)

    it("winning with a finger on a button lets go of it", function()
        local s = new_scene("level:first"); s.goals.hold = 1.2
        place(s, "MIRROR", 4, 6); s.view.selected = nil; s.view.level.right = false       -- as if it was an answer nobody knows
        local x, y = centre(s.view.layout.hint)
        s:touchpressed(1, x, y); assert.equal("hint", s.view.pressed)
        assert.is_nil(s.view.won); frames(s, 2); assert.is_not_nil(s.view.won)
        s:touchreleased(1, x, y)
        assert.is_nil(s.view.pressed); assert.equal(0, s.view.level.asked)
    end)

    it("the edge of the hint button belongs to it, and tapping a fixed piece twice doesn't zoom", function()
        local s = new_scene("level:first")
        local r = s.view.layout.hint
        tap(s, r.x + 3, r.y + 30); assert.equal(1, s.view.level.asked); assert.is_nil(s.view.armed)
        local cs = s.cam.cs
        local x, y = s.cam:cellCentre(1, 6)
        tap(s, x, y); tap(s, x, y); frames(s, 1)
        assert.equal(cs, s.cam.cs); assert.is_not_nil(s.view.lockMark)
        assert.is_nil(next(s.view.anims), "what belongs to the level stands still")
    end)

    it("work is kept per level, and Reset brings it back as it came", function()
        local s = new_scene("level:crossroads")
        assert.equal(1, s.view.level.left.ORB); assert.equal(4, cells(s))
        place(s, "ORB", 2, 2); place(s, "MIRROR", 5, 7)
        assert.equal(0, s.view.level.left.ORB)
        s = load()
        assert.equal(0, s.view.level.left.ORB); assert.equal(4, s.view.level.left.MIRROR); assert.equal(6, cells(s))
        s:_open("mine"); assert.is_nil(s.level); assert.equal(0, cells(s)); assert.equal(6, #s.view.layout.tray)
        s:_open("level:crossroads"); assert.equal(6, cells(s))
        s:_reset(); assert.equal(4, cells(s)); assert.equal(1, s.view.level.left.ORB); assert.equal(5, s.view.level.left.MIRROR)
        s = load(); assert.equal(4, cells(s))
    end)

    it("what is on the board as a level comes belongs to the board, and what is the player's is in the tray: all of it", function()
        for _, level in ipairs(Levels.LIST) do
            local s, l, n = new_scene("level:" .. level.id), Levels.read(level), 0
            for key, cell in pairs(s.grid.cells) do n = n + 1; assert(l.fixed[key] and Levels.same(l.fixed[key], cell), level.id .. " comes with a " .. cell.type .. " at " .. key) end
            for _ in pairs(l.fixed) do n = n - 1 end
            assert.equal(0, n)
            for kind, count in pairs(l.give) do assert.equal(count, s.view.level.left[kind]) end
            frames(s, 0.1); assert.is_false(s.view.canReset)
        end
    end)

    -- Until build 189 (company: 214) these came with pieces of the player's on the board. What was saved then would bring them back
    it("boards of company, faster and toomany from the time when some pieces were there already start fresh, and what was solved stays solved", function()
        for id, texts in pairs({
            company = { "1;1,4,SOURCE,RE;3,3,SOURCE,GE;4,3,ORB,S;4,4,BOOSTER,WEN,0,1,0;6,7,SOURCE,BN;7,7,SOURCE,RN;6,3,MIRROR,NE",
                "1;1,4,SOURCE,RE;3,3,SOURCE,GE;4,3,ORB,S;4,4,BOOSTER,WEN;6,7,SOURCE,BN;7,7,SOURCE,RN;7,3,MIRROR,NE" },
            faster = { "1;1,4,SOURCE,RE;10,8,SOURCE,BW;4,4,BOOSTER,WES,0,0,0.5;4,8,MIRROR,NE;5,4,ORB,EN;7,1,SOURCE,GS;7,4,BOOSTER,NSW;7,8,BOOSTER,EWN",
                "1;3,4,SOURCE,RE;8,8,SOURCE,BW;4,4,BOOSTER,WES;4,8,MIRROR,NE;5,4,ORB,EN;7,3,SOURCE,GS;7,4,BOOSTER,NSW;7,8,BOOSTER,EWN" },
            toomany = { "1;2,3,SOURCE,RE;3,6,SOURCE,BN;5,2,SOURCE,GS;6,5,SOURCE,RW;5,4,ORB,SW;3,3,BOOSTER,WES;5,3,BOOSTER,NSW;5,5,BOOSTER,EWN;3,5,BOOSTER,SNE",
                "1;2,3,SOURCE,RE;3,6,SOURCE,BN;5,2,SOURCE,GS;6,5,SOURCE,RW;5,4,ORB,SW;3,3,BOOSTER,WES;5,3,BOOSTER,NSW;5,5,MIRROR,NW;3,5,BOOSTER,SNE" },
        }) do
            local own = 0; for _ in pairs(Levels.read(Levels.get(id)).fixed) do own = own + 1 end
            for _, text in ipairs(texts) do
                local s = new_scene("level:" .. id); settings["board_level_" .. id] = text; settings.solved = "first," .. id; settings.known = "place,move_start"
                s = load(); frames(s, 0.1)
                assert.equal(own, cells(s)); assert.is_false(s.view.canReset); assert.is_true(s.solved[id])
                for kind, count in pairs(Levels.read(s.level).give) do assert.equal(count, s.view.level.left[kind]) end
            end
        end
    end)

    it("boards of round, onebeam and blink from the time when more of them was there begin anew, once, and nothing else does", function()
        local s = new_scene("level:blink")
        local g = Grid.new(); Levels.lay(s.level, g); Levels.solve(s.level, g)
        local text = require("game.board").encode(g)
        settings.board_level_blink, settings.board_level_shared, settings.solved, settings.maps = text, "1;1,1,MIRROR,NE", "first", nil
        s:start(); assert.equal("", settings.board_level_blink); assert.equal("1;1,1,MIRROR,NE", settings.board_level_shared)
        settings.board_level_blink = text; s:start(); assert.equal(text, settings.board_level_blink)          -- from now on it is theirs
        settings.maps, settings.solved = nil, "blink"; s:start(); assert.equal(text, settings.board_level_blink)
    end)

    it("a level that was open stays open, though those before it have made room for new ones", function()
        local solved = { memory = true, wake = true }
        for n = 1, 46 do solved[Levels.LIST[n].id] = true end
        assert.is_true(Levels.isOpen(50, solved)); solved.wake = nil; solved.memory = nil; assert.is_false(Levels.isOpen(50, solved))
    end)

    it("a saved board can't bring pieces a level doesn't give", function()
        settings = nil
        local s = new_scene("level:first")
        settings.board_level_first = "1;1,6,SOURCE,RE;5,5,SOURCE,BN;2,2,PRISM,WNES;3,3,MIRROR,NW;4,4,MIRROR,NW;9,9,MIRROR,NW;4,2,MIRROR,NW"
        s = load()
        assert.equal(2, cells(s)); assert.equal(0, s.view.level.left.MIRROR)
        assert.same({ color = "R", dir = "E" }, s.grid:get(1, 6).config)
    end)

    it("a board saved on an older map of a level starts fresh", function()
        local s = new_scene("level:heartbeat")
        settings.board_level_heartbeat = "1;2,3,SOURCE,RE;4,3,ORB,NE;6,3,BOOSTER,NSW;6,4,ORB,SE;3,6,MIRROR,NE;1,8,SOURCE,GN;7,6,SOURCE,BW"     -- one that is at 1,8 here is at 6,2
        s = load()
        assert.is_nil(s.grid:get(1, 8)); assert.is_nil(s.grid:get(7, 6)); assert.is_not_nil(s.grid:get(6, 2)); assert.equal(1, s.view.level.left.SOURCE)
        frames(s, 0.1); assert.is_false(s.view.canReset)
    end)

    it("spare pieces make room for ways of one's own, in which every piece counts", function()
        local own = require "spec.own_ways"
        for _, level in ipairs(Levels.LIST) do
            assert.equal(level.spare ~= nil, own[level.id] ~= nil, level.id)
            local pieces = own[level.id] and Levels.pieces(own[level.id]) or {}
            local function wins(without)
                local g = Grid.new(); Levels.lay(level, g)
                for i, p in ipairs(pieces) do if i ~= without then assert(g:place(p.x, p.y, { type = p.type, config = p.config }), level.id) end end
                for kind, left in pairs(Levels.left(level, g)) do assert(left >= 0, level.id .. " doesn't give that many " .. kind) end
                return finish(level, g, 40 / SPEED)
            end
            if #pieces > 0 then assert(wins(), level.id .. " takes only one answer") end
            for i, p in ipairs(pieces) do assert(not wins(i), level.id .. " works without " .. p.type .. " at " .. p.x .. "," .. p.y) end
        end
    end)

    -- A Boost that is moved or turned keeps the color in its glass, and that lights a ring for a while
    it("can't be solved by what is left in a Boost", function()
        for _, try in ipairs({
            { "itself", "R", "3,5 +WS" }, { "itself", "R", "1,1 /  1,2 \\  6,2 @NES  6,5 +WN" },
            { "ember", "R", "3,4 +WN  5,4 @E" }, { "ember", "R", "4,4 +WS  5,4 @E" }, { "company", "R", "1,2 R>" }, { "company", "R", "2,2 R>  3,5 B^" },
            { "evenmore", "B", "2,6 +WN  3,6 +WN" }, { "evenmore", "B", "3,2 @E  6,2 \\  5,6 +WN  6,6 +WN" },
            { "key", "G", "3,5 +WN  4,5 +SW" }, { "key", "G", "4,5 +SE" },
        }) do
            local level, full = Levels.get(try[1]), try[2]
            local g = board(level)
            for _, p in ipairs(Levels.pieces(try[3])) do
                local glass = p.type == "BOOSTER" and { r = full == "R" and 1 or 0, g = full == "G" and 1 or 0, b = full == "B" and 1 or 0 } or nil
                assert(g:place(p.x, p.y, { type = p.type, config = p.config, glass = glass }), try[3])
            end
            assert(not play(level, g, 20 / SPEED), level.id .. " is solved for a moment by " .. try[3])
        end
    end)

    -- And whatever else may light all rings for a while: answers with a piece taken off or a Boost turned, and full glass
    it("nor by any answer that isn't one any more while its glass is still full", function()
        local Answers = require "game.answers"
        local tries, tricks, longest = 0, 0, 0
        -- What mind is about: light that has filled its glass itself keeps it. Full of red it is solved, as somebody who has shown it red finds out
        local KEEPS, kept = { mind = "R" }, {}
        local function try(level, pieces, what)
            if watch(level, (withGlass(level, pieces, GLASS[1])), LONGEST) then return end          -- it is one all the same
            for i = 2, #GLASS do
                local g = withGlass(level, pieces, GLASS[i])
                local machine, lit = Solver.compile(g:toLayout()), 0
                if KEEPS[level.id] == (" RGB"):sub(i, i) then
                    assert(watch(level, g, 5), level.id .. " doesn't keep what it was shown"); kept[level.id] = true
                else for _ = 1, 8 / SPEED / STEP do
                    machine:step(STEP)
                    local all = true
                    for _, ring in ipairs(g.holes) do all = all and Goals.state(ring, machine.beams) == "lit" end
                    lit = all and lit + STEP or 0
                    longest = math.max(longest, lit)
                    if lit > 0 and lit <= STEP then tricks = tricks + 1 end
                end
                assert(not watch(level, (withGlass(level, pieces, GLASS[i])), 12 / SPEED), level.id .. " is solved for a moment by " .. what) end
                tries = tries + 1
            end
        end
        for _, level in ipairs(Levels.LIST) do if steady(level) then
            local list = Answers.of(level)
            for i = 0, math.min(2, #list - 1) do
                local pieces = Answers.pieces(level, list[1 + math.floor(i * (#list - 1) / 2)])
                for k, p in ipairs(pieces) do
                    local rest = {}
                    for q, other in ipairs(pieces) do if q ~= k then rest[#rest + 1] = other end end
                    try(level, rest, Answers.write(level, rest))
                    if p.type == "BOOSTER" then
                        local c = p.config
                        for _, config in ipairs({ { passFace = c.passFace, exitFace = c.exitFace, feedFace = Dir.opposite(c.feedFace) },
                            { passFace = c.exitFace, exitFace = c.passFace, feedFace = c.feedFace } }) do
                            rest[#pieces] = { x = p.x, y = p.y, type = "BOOSTER", config = config }
                            try(level, rest, Answers.write(level, rest))
                        end
                    end
                end
            end
        end end
        for id in pairs(KEEPS) do assert(kept[id], id) end
        -- The old rule would have taken some of them, and none lasts nearly as long as the machine looks ahead
        assert(tries > 200 and tricks > 40 and longest > 2 / SPEED, tries .. " " .. tricks .. " " .. longest)
        assert(longest < Goals.AHEAD / 2, longest)
    end)

    it("spare pieces may be left over", function()
        local s = new_scene("level:enough"); put(s.level, s.grid); s:_edited(); frames(s, 3)
        assert.is_not_nil(s.view.won); assert.equal(2, s.view.level.left.MIRROR)
    end)

    it("a level is put back to how it came, and only when there is something to put back", function()
        local s = new_scene("level:first"); frames(s, 0.1); assert.is_false(s.view.canReset)
        place(s, "MIRROR", 2, 2); s.view.armed = nil; frames(s, 0.3); assert.is_true(s.view.canReset)
        tap(s, centre(s.view.layout.reset)); frames(s, 0.3); press(s, s.view.layout.ask, "reset_yes")
        assert.equal(1, s.view.level.left.MIRROR); assert.equal(1, cells(s)); frames(s, 0.1); assert.is_false(s.view.canReset)
    end)

    it("after the last level the list opens; before that, the next unsolved one", function()
        local s = new_scene("level:stairs")
        for _, level in ipairs(Levels.LIST) do s.solved[level.id] = true end
        s:_button("next"); assert.equal("levels", s.view.screen)
    end)

    it("placing quickly, tapping and dragging mixed, never uses more pieces than there are", function()
        local s = new_scene("level:crossroads"); assert.equal(5, s.view.level.left.MIRROR)
        local x, y = centre(s.view.layout.tray[1])
        for _, cx in ipairs({ 1, 2, 3, 4, 5 }) do tap(s, x, y); tapCell(s, cx, 3) end
        tap(s, x, y); tapCell(s, 7, 3)
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 60); s:update(1 / 60)
        local px, py = s.cam:cellCentre(6, 4)
        for _ = 1, 20 do s:touchmoved(1, px, py + 44); s:update(1 / 60) end
        s:touchreleased(1, px, py + 44)
        assert.equal(0, s.view.level.left.MIRROR); assert.is_nil(s.view.armed)
        tapCell(s, 2, 4); assert.equal(0, s.view.level.left.MIRROR)
    end)

    it("the tray and the board stay after a win; a change takes the way on away until it is solved again", function()
        local s = new_scene("level:first")
        place(s, "MIRROR", 4, 6); frames(s, 2); assert.is_not_nil(s.view.won)
        s:touchpressed(1, centre(s.view.layout.tray[1])); assert.is_nil(s.view.pressed); s:touchreleased(1, centre(s.view.layout.tray[1]))
        assert.is_nil(s.view.armed); assert.is_not_nil(Layout.nextOf(s.view))        -- there is nothing
        tapCell(s, 4, 6); assert.is_not_nil(s.view.won); change(s, "again"); frames(s, 2)
        assert.is_nil(s.view.won); assert.is_nil(Layout.nextOf(s.view)); assert.is_true(s.solved.first)
        change(s, "again"); frames(s, 2); assert.is_not_nil(s.view.won)
    end)
end)

describe("The coach", function()
    local NONE = {}
    local function now(s) return Coach.next(s.view) or NONE end

    it("walks through changing the arrows of an Orb, without giving the answer", function()
        local s = new_scene("level:share"); frames(s, 0.1)
        assert.is_true(now(s).buttons.tray_ORB)
        place(s, "ORB", 4, 5)
        assert.equal("arrow_on", now(s).key)                   -- it is selected already
        tapCell(s, 2, 2); assert.equal("select_ORB", now(s).key); assert.is_true(now(s).cells["4,5"])
        tapCell(s, 4, 5); assert.equal("arrow_on", now(s).key)
        local b = now(s).buttons; assert(not b.out_N and not b.out_E and b.out_S and b.out_W)
        for _ = 1, 4 do change(s, "again") end
        assert.equal("arrow_on", now(s).key); assert.is_nil(s.known.turn)          -- a tap in its middle isn't it
        assert.same({ "N", "E" }, s.grid:get(4, 5).config.outputs)
        change(s, "out_W")
        assert.equal("arrow_off", now(s).key)                  -- the light can't get in any more
        b = now(s).buttons; assert(b.out_N and b.out_E and not b.out_S and b.out_W)
        change(s, "out_W")
        assert.equal(NONE, now(s))
        change(s, "out_S"); frames(s, 2); assert.is_not_nil(s.view.won)
        s = load(); s:_reset(); assert.equal(NONE, now(s))  -- learned once is learned for good
    end)

    it("share is solved by opening the side it shows, or by any other way there, and never gets stuck", function()
        for _, order in ipairs({ { "out_S" }, { "out_W", "out_W", "out_S" }, { "out_E", "out_S" }, { "out_W", "out_E", "out_S", "out_W" }, { "out_N", "out_S", "out_N" } }) do
            local s = new_scene("level:share"); place(s, "ORB", 4, 5)
            for i, id in ipairs(order) do
                assert.is_nil(s.view.won)
                local l, n = now(s), 0
                for _, on in pairs(l.buttons or {}) do n = n + (on and 1 or 0) end
                assert(not l.buttons or n > 0, "nothing to tap"); if i == 1 then assert.equal("arrow_on", l.key) end
                change(s, id)
            end
            frames(s, 2); assert(s.view.won, table.concat(order, " "))
        end
        -- Whoever never closed one there is shown it in the first level that needs it
        local s = new_scene("level:share"); place(s, "ORB", 4, 5); change(s, "out_S"); frames(s, 1)
        s:_open("level:friend"); s:_learn("place_MIRROR"); place(s, "ORB", 6, 5); assert.equal("arrow_off", now(s).key)
    end)

    it("only asks for what the level needs: one arrow needs none opened, two next to each other on another side both", function()
        local s = new_scene("level:mix"); s:_place(4, 5, "ORB", { outputs = { "N", "E" } }); s:_select(4, 5)
        assert.equal(NONE, now(s))                                   -- the first Orb is right as it comes out of the tray
        s = new_scene("level:g_orange"); s:_learn("place_MIRROR"); s:_place(4, 4, "ORB", { outputs = { "N", "E" } }); s:_select(4, 4)
        assert.equal("arrow_off", now(s).key)
        -- Two next to each other can't be had by turning it any more: both have to be known
        s = new_scene("level:friend"); s:_learn("place_MIRROR"); s:_place(6, 5, "ORB", { outputs = { "N", "E" } }); s:_select(6, 5)
        assert.equal("arrow_on", now(s).key); change(s, "out_S"); assert.equal("arrow_off", now(s).key)
    end)

    it("no hand shows how to turn an Orb, and none is lost when it has no point left or all four", function()
        for _, level in ipairs(Levels.LIST) do
            if (Levels.read(level).give.ORB or 0) > 0 then
                local s = new_scene("level:" .. level.id)
                for kind in pairs(Levels.read(level).give) do if kind ~= "ORB" then s:_learn("place_" .. kind) end end
                local x, y = 1, 1
                while s.grid:get(x, y) or s.grid:getHole(x, y) do x = x + 1 end
                for _, outputs in ipairs({ { "N", "E" }, {}, { "N", "E", "S", "W" } }) do
                    s.grid:remove(x, y); s:_place(x, y, "ORB", outputs and { outputs = outputs }); s:_select(x, y)
                    local l = now(s); assert(l.key ~= "turn", level.id)
                    if l.buttons and l.key and l.key:find("^arrow") then assert(l.buttons.out_N ~= nil) end
                end
            end
        end
    end)

    it("teaches flipping a mirror, turning, colors and moving the bolt", function()
        local s = new_scene("level:first")
        place(s, "MIRROR", 2, 6); assert.equal(NONE, now(s))         -- the first level needs no flipping
        s:_open("level:dye")
        place(s, "MIRROR", 4, 3)
        assert.equal("mirror", now(s).key); assert.is_true(now(s).cells["4,3"]); change(s, "again")
        assert.equal(NONE, now(s))
        s:_open("level:heartbeat"); s:_learn("place_ORB")
        assert.is_true(now(s).buttons.tray_SOURCE); place(s, "SOURCE", 7, 6)
        assert.is_true(now(s).buttons.color_B); change(s, "color_G"); assert.is_nil(now(s).buttons and now(s).buttons.color_B)
        s:_open("level:ember"); place(s, "BOOSTER", 3, 4)
        assert.is_true(now(s).buttons.bolt); change(s, "bolt")
        assert.equal("fill", now(s).key)                             -- nothing is on the bolt yet
    end)

    it("a chapter that was open stays open for whoever solved levels that are gone now", function()
        local function set(ids) local t = {}; for id in ids:gmatch("%S+") do t[id] = true end; return t end
        local glass = set("brighter g_culprit company twocolors sum strongred cyan tight")
        assert.equal(3, Levels.solvedIn(3, glass)); assert.equal(5, Levels.goneIn(3, glass)); assert(Levels.chapterOpen(4, glass)); assert(Levels.isOpen(31, glass)); glass.tight = nil; assert(not Levels.chapterOpen(4, glass))
        local light = set("first turns sides crossing wall shared detour corner"); assert(Levels.chapterOpen(2, light)); light.detour = nil; assert(not Levels.chapterOpen(2, light))
        for _, id in ipairs({ "detour", "threeways", "strongred", "tight", "cyan", "loud", "stuck", "memory", "wake", "turns", "crossing", "wall", "corner", "tangle",
            "firstcome", "white", "twice", "keepout", "middle", "pair", "orange", "takeout",
            "shared", "either", "recipe", "order", "nogreen", "twocolors", "sum", "g_white", "below", "letblue", "yourlight" }) do
            assert.is_nil(Levels.get(id)); local n = 0; for chapter = 1, 5 do n = n + Levels.goneIn(chapter, { [id] = true }) end; assert.equal(1, n)
        end
        assert.equal(2, Levels.goneIn(2, { sieve = true, twomix = true, rainbow = true })); assert.equal(0, Levels.goneIn(1, { sieve = true }))
    end)

    -- V13. Until build 228 the chapters were these, and the next one opened with eight of ten, as now. Levels may change places, but nobody
    -- finds a chapter closed that was open
    it("an update takes nothing away: with every save from before the chapters were cut anew, those that were open are open still", function()
        local OLD, lost = {}, {}
        for id in ([[first turns sides crossing wall shared again corner either tangle share mix firstcome white twice keepout middle enough common crossroads
            rainbow pair recipe behind order yourlight orange nogreen takeout everything brighter below sum wash company twocolors itself ember letblue evenmore
            heartbeat faster toomany five blink round onebeam winner awake yours]]):gmatch("%S+") do OLD[#OLD + 1] = id end
        assert.equal(50, #OLD)
        local function wasOpen(chapter, solved)
            local n = 0; for i = chapter * 10 - 19, chapter * 10 - 10 do if solved[OLD[i]] then n = n + 1 end end
            for i = chapter * 10 - 9, 50 do if solved[OLD[i]] then return true end end
            return n >= 8
        end
        -- Solved in order; and with the same two left out in every chapter
        local saves = {}
        for n = 0, 50 do local s = {}; for i = 1, n do s[OLD[i]] = true end; saves[#saves + 1] = { "the first " .. n, s } end
        for a = 1, 9 do for b = a + 1, 10 do for chapters = 1, 5 do
            local s = {}; for i = 1, chapters * 10 do local k = (i - 1) % 10 + 1; if k ~= a and k ~= b then s[OLD[i]] = true end end
            saves[#saves + 1] = { ("%d chapters without %d and %d"):format(chapters, a, b), s }
        end end end
        for _, save in ipairs(saves) do for chapter = 2, 5 do
            if wasOpen(chapter, save[2]) and not Levels.chapterOpen(chapter, save[2]) then lost[#lost + 1] = save[1] .. ": chapter " .. chapter end
        end end
        assert(#lost == 0, #lost .. " of " .. #saves .. " saves lose a chapter: " .. table.concat(lost, "; ", 1, math.min(5, #lost)))
    end)

    -- V13. The levels as they were in build 229, with the pieces there were to meet in each: S a Light, M Mirror, O Orb, P Prism, B Boost, W Block.
    -- Whatever was open then or had been earned is still
    local THEN, KINDS = {}, {}
    for id, what in ([[first:SM mix:SO held:SMB sides:SM again:SM dye:SMB share:SO shared:SM either:SMW friend:SMOB
        g_orange:SMO enough:SMO common:SMO crossroads:SMO rainbow:SP recipe:SMOP behind:SMP order:SMOPW nogreen:SMOP everything:SMOP
        brighter:SB g_culprit:SMBW company:SMOB g_chain:SMBW g_common:SMOB twocolors:SMOB sum:SOB g_word:SMOB ember:SMOB evenmore:SMOB
        wash:SMBW g_white:SMB below:SMB letblue:SMOB yourlight:SMOP itself:SMOB mind:SMOB g_remember:SMOB winner:SMOBW g_lock:SMOBW
        heartbeat:SMOB faster:SMOB toomany:SMOB five:SMOB round:SMOB onebeam:SMOPB blink:SMOB awake:SMOBW g_stays:SMOB yours:SMOB]]):gmatch("([%w_]+):(%u+)") do
        THEN[#THEN + 1], KINDS[id] = id, what
    end
    local function chapterThen(chapter, solved)
        if chapter == 1 then return true end
        local n = 0; for i = chapter * 10 - 19, chapter * 10 - 10 do if solved[THEN[i]] then n = n + 1 end end
        for i = chapter * 10 - 9, 50 do if solved[THEN[i]] then return true end end
        return n >= 8
    end
    local function levelThen(n, solved)
        local chapter, before = math.ceil(n / 10), 0
        if solved[THEN[n]] then return true elseif not chapterThen(chapter, solved) then return false end
        for i = chapter * 10 - 9, n - 1 do if not solved[THEN[i]] then before = before + 1 end end
        return before < 3
    end
    local function sandboxThen(solved) for i = 7, 50 do if solved[THEN[i]] then return true end end return false end
    -- Every save of somebody who went on in order and left out up to two in each chapter. lost(solved): a list of what is gone
    local function savesOf229(lost)
        local all, bad, by, some = 0, 0, {}, {}
        for n = 0, 50 do for a = 0, 9 do for b = a == 0 and 0 or a + 1, a == 0 and 0 or 10 do
            local solved = {}
            for i = 1, n do local at = (i - 1) % 10 + 1; if at ~= a and at ~= b then solved[THEN[i]] = true end end
            -- Whoever left out just the two that are gone since can't be told from somebody new, and has to solve one more: 4 saves
            local gone = Levels.goneIn(1, solved) + Levels.goneIn(2, solved) == 0 and {} or lost(solved); all = all + 1
            if #gone > 0 then
                bad = bad + 1; if #some < 5 then some[#some + 1] = ("the first %d without %d and %d: %s"):format(n, a, b, table.concat(gone, ", ")) end
                for _, what in ipairs(gone) do by[what] = (by[what] or 0) + 1 end
            end
        end end end
        local sums = {}; for what, count in pairs(by) do sums[#sums + 1] = what .. " " .. count end; table.sort(sums)
        assert(all > 2000 and #THEN == 50, all)
        assert(bad == 0, bad .. " of " .. all .. " saves lose something. How often what: " .. table.concat(sums, ", ") .. ". For example " .. table.concat(some, "; "))
    end

    it("with every save of build 229 the chapters and the endless puzzles that were open are open, and the pieces of the sandbox are there", function()
        local Sandbox, Endless = require "game.sandbox", require "game.endless"
        local TYPES = { S = "SOURCE", M = "MIRROR", O = "ORB", P = "PRISM", B = "BOOSTER", W = "WALL" }
        savesOf229(function(solved)
            local gone = {}
            for chapter = 2, 5 do if chapterThen(chapter, solved) and not Levels.chapterOpen(chapter, solved) then gone[#gone + 1] = "chapter " .. chapter end end
            if chapterThen(2, solved) and not Endless.isOpen(solved) then gone[#gone + 1] = "endless" end
            local known = Sandbox.known(solved)
            for id in pairs(solved) do for sign in KINDS[id]:gmatch(".") do if sandboxThen(solved) and not known[TYPES[sign]] then gone[#gone + 1] = TYPES[sign] end end end
            return gone
        end)
    end)

    it("with every save of build 229 whoever had the sandbox has it", function()
        local Sandbox = require "game.sandbox"
        savesOf229(function(solved) return { sandboxThen(solved) and not Sandbox.isOpen(solved) and "the sandbox" or nil } end)
    end)

    it("with every save of build 229 each level that was open is open, wherever it is now", function()
        savesOf229(function(solved)
            local gone = {}
            for n, id in ipairs(THEN) do
                local level = Levels.get(id)
                if level and levelThen(n, solved) and not Levels.isOpen(Levels.number(level), solved) then gone[#gone + 1] = id end
            end
            return gone
        end)
    end)

    it("whoever had solved everything meets what is new in the last chapter before its last level", function()
        local all = {}; for _, level in ipairs(Levels.LIST) do all[level.id] = true end
        all.yours, all.five, all.colors, all.stairs = true, true, nil, nil
        assert.equal("colors", Levels.current(all).id); all.colors = true; assert.equal("stairs", Levels.current(all).id); all.stairs = true; assert.equal("stairs", Levels.current(all).id)
        assert.equal("first", Levels.current({}).id)
    end)

    it("keeps to the levels", function() assert.equal(NONE, now(new_scene("mine"))) end)
end)

-- What hints lead to. answers_data.lua has to be made again (tools/lab/main.lua answers) when these fail after a change
describe("Answers for hints", function()
    local Answers = require "game.answers"

    -- Does what Levels.closest says until nothing is left to do, with some light in between. Returns when it is solved
    local function follow(level, g, name)
        local near, first, goals
        local function run(seconds)
            goals = goals or Goals.new(g.holes)
            return play(level, g, seconds, goals)
        end
        for step = 1, 30 do
            near = Levels.closest(level, g, near)
            first = first or near.answer
            assert(not near.answer or first == near.answer)          -- it doesn't change its mind. A step has no answer yet
            local p, there = near.next, near.there
            if p then
                if there and there.type ~= p.type then
                    assert.is_true(near.extra[p.x .. "," .. p.y]); g:remove(p.x, p.y)
                elseif there then there.config = p.config
                else
                    if near.from then g:remove(near.from.x, near.from.y)
                    else assert(Levels.left(level, g)[p.type] > 0, name .. ": the tray has no " .. p.type) end
                    assert(g:place(p.x, p.y, { type = p.type, config = p.config }), name)
                end
                if run(0.5) then return step end
            elseif near.lift then                                    -- until the board has turned over, and then off again
                assert.is_nil(run(3 / SPEED)); g:remove(near.lift.x, near.lift.y)
                if run(20 / SPEED) then return step end
            else
                if run(near.waits and 1.5 or 40 / SPEED) then return step end          -- a step does its work, and then there is a next one
                assert(near.waits or next(near.extra), name .. ": all is there, and it isn't solved")
                if not near.waits then for key in pairs(near.extra) do local x, y = key:match("(%d+),(%d+)"); g:remove(tonumber(x), tonumber(y)) end end
            end
        end
        error(name .. ": goes on for ever")
    end

    it("every one of them wins, with the pieces the tray has", function()
        local n = 0
        for _, level in ipairs(Levels.LIST) do
            local seen = {}
            for i, answer in ipairs(Answers.of(level)) do
                local g = Grid.new(); Levels.lay(level, g)
                local pieces = Answers.pieces(level, answer)
                for _, p in ipairs(pieces) do assert(not g:get(p.x, p.y)); assert(g:place(p.x, p.y, { type = p.type, config = p.config })) end
                for kind, left in pairs(Levels.left(level, g)) do assert(left >= 0, level.id .. " doesn't give that many " .. kind) end
                assert(finish(level, g, LONGEST), level.id .. ": answer " .. i .. " doesn't win: " .. Answers.write(level, pieces))
                local text = Answers.write(level, pieces); assert(not seen[text]); seen[text] = true
                n = n + 1
            end
        end
        assert(n > 1100, n)
    end)

    it("from any board one or two pieces short, also with others in the way or set wrong, hints lead to the end", function()
        math.randomseed(11)
        local levels = {}
        for _, level in ipairs(Levels.LIST) do levels[#levels + 1] = level end
        local kept, all = 0, 0
        for n = 1, 400 do
            local level = levels[(n - 1) % #levels + 1]
            local l, list = Levels.read(level), Answers.of(level)
            local g = Grid.new(); Levels.lay(level, g)
            local pieces = {}
            for i, p in ipairs(Answers.pieces(level, list[math.random(#list)])) do pieces[i] = p end
            for _ = 1, math.random(math.min(2, #pieces)) do table.remove(pieces, math.random(#pieces)) end
            for _, p in ipairs(pieces) do g:place(p.x, p.y, { type = p.type, config = p.config }) end
            if n % 2 == 0 then                         -- and something the player tried
                local kinds = {}
                for kind, left in pairs(Levels.left(level, g)) do if left > 0 then kinds[#kinds + 1] = kind end end
                table.sort(kinds)
                local kind, x, y = kinds[math.random(#kinds)], math.random(l.w), math.random(l.h)
                local config = ({ MIRROR = { orient = "NE" }, ORB = { outputs = { "N", "E" } }, PRISM = { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" },
                    SOURCE = { color = "R", dir = "E" }, BOOSTER = { passFace = "W", exitFace = "E", feedFace = "N" }, WALL = {} })[kind]
                if not g:get(x, y) then g:place(x, y, { type = kind, config = config }) end
            end
            local near = Levels.closest(level, g)
            for _, p in ipairs(pieces) do
                all = all + 1
                for _, q in ipairs(near.pieces) do if q.x == p.x and q.y == p.y and Levels.same(p, q) then kept = kept + 1 end end
            end
            follow(level, g, level.id .. " " .. n)
        end
        assert(kept / all > 0.8, "takes too much of the player's away: " .. kept .. " of " .. all)
    end)

    it("ours for an empty board, and the player's own as soon as there is something of it", function()
        local own = require "spec.own_ways"
        for _, level in ipairs(Levels.LIST) do
            local near = Levels.closest(level, board(level))
            assert.is_true(near.ours); assert.equal((level.steps and Levels.pieces(level.steps[1][1]) or Levels.read(level).solution)[1].type, near.pieces[1].type)
            assert.is_not_nil(near.next); assert.is_nil(next(near.extra))
        end
        local level = Levels.get("enough")
        local g, pieces = board(level), Levels.pieces(own.enough)
        for i = 1, #pieces - 1 do g:place(pieces[i].x, pieces[i].y, { type = pieces[i].type, config = pieces[i].config }) end
        local near = Levels.closest(level, g)
        local p = pieces[#pieces]
        assert.is_false(near.ours); assert.is_nil(next(near.extra))
        assert.equal(p.x, near.next.x); assert.equal(p.y, near.next.y); assert.is_true(Levels.same(p, near.next))
    end)

    it("takes a piece from the board if the tray has none, and stays with an answer while a piece is being set", function()
        local level = Levels.get("faster")
        local g = board(level)
        for i, at in ipairs({ { 1, 1 }, { 9, 1 }, { 1, 10 }, { 9, 10 }, { 9, 5 }, { 1, 5 } }) do g:place(at[1], at[2], { type = "MIRROR", config = { orient = i % 2 == 0 and "NE" or "NW" } }) end
        local near = Levels.closest(level, g)
        assert.is_true(near.extra[near.from.x .. "," .. near.from.y]); assert.is_true(Levels.same(near.next, g:get(near.from.x, near.from.y)))
        level = Levels.get("enough")
        for _, outputs in ipairs({ { "S" }, { "E" }, { "N" }, { "E", "S" }, { "N", "S", "W" } }) do
            g = board(level); g:place(5, 5, { type = "ORB", config = { outputs = { "N", "E" } } })
            near = Levels.closest(level, g)
            g:get(5, 5).config = { outputs = outputs }
            local again = Levels.closest(level, g, near)
            assert.equal(near.answer, again.answer)
            if near.there then assert.is_true(near.next == again.next or Levels.same(near.next, g:get(5, 5))) end
        end
    end)

    it("where a Block has to be put there and taken off again, that comes last, wherever the Block is meanwhile", function()
        for _, level in ipairs(Levels.LIST) do local p = Levels.read(level).lift; if p then
            local g = board(level); g:place(1, 3, { type = "WALL", config = {} })
            local near = Levels.closest(level, g)
            assert.is_not_nil(near.next); assert.not_equal(p, near.next); assert.is_nil(next(near.extra))
            put(level, g); near = Levels.closest(level, g); assert.is_true(near.all); assert.equal(p, near.next); assert.is_nil(near.from)
            g:place(1, 3, { type = "WALL", config = {} })            -- it is somewhere else
            near = Levels.closest(level, g, near); assert.equal(p, near.next); assert.equal(1, near.from.x); assert.equal(3, near.from.y); g:remove(1, 3)
            play(level, g, 3 / SPEED); g:place(p.x, p.y, { type = "WALL", config = {} }); play(level, g, 3 / SPEED)
            near = Levels.closest(level, g, near)
            assert.is_nil(near.next); assert.equal(p, near.lift); assert.is_nil(next(near.extra))
            g:remove(p.x, p.y); assert.is_not_nil(play(level, g, 30 / SPEED))
        end end
    end)

    -- Somebody who does what the bulb says and goes on the moment it says so, after a wrong piece that was there for a moment of any length: that leaves a little
    -- of another color in the glass, and nothing may hang on that
    it("where the order counts the bulb never gets stuck: it leads to the end, or asks for a new beginning where a color is gone", function()
        local tries, resets = 0, 0
        for _, level in ipairs(Levels.LIST) do if level.steps then
            local l, kind = Levels.read(level), nil; for k in pairs(l.give) do kind = k end
            local function take(g) for key in pairs(g.cells) do if not l.fixed[key] then local x, y = key:match("^(-?%d+),(-?%d+)$"); g:remove(tonumber(x), tonumber(y)) end end end
            local function follow(g)
                local goals = Goals.new(g.holes)
                for _ = 1, 40 do
                    if Levels.lost(level, g) then return "lost" end
                    local p = Levels.closest(level, g).next
                    if p then take(g); assert(g:place(p.x, p.y, { type = p.type, config = p.config })); goals:reset() end
                    local machine, step = Solver.compile(g:toLayout()), Levels.step(level, g)
                    for _ = 1, 6 / STEP do
                        machine:step(STEP)
                        if goals:update(machine.beams, STEP, true, machine) then return "won" end
                        if step <= #level.steps and Levels.step(level, g) ~= step then break end
                    end
                end
            end
            assert.equal("won", follow(board(level)), level.id)
            local n = 0
            for y = 1, l.h do for x = 1, l.w do for _, token in ipairs(kind == "MIRROR" and { "/", "\\" } or { "@NE", "@S", "@NES" }) do for _, moment in ipairs({ 0.1, 0.25, 0.5, 0.9 }) do
                n = n + 1
                local g = board(level)
                if n % 11 == 0 and not g:get(x, y) and not g:getHole(x, y) then
                    local p = Levels.pieces("1,1 " .. token)[1]; g:place(x, y, { type = p.type, config = p.config })
                    local machine = Solver.compile(g:toLayout()); for _ = 1, moment / STEP do machine:step(STEP) end; take(g)
                    local how = follow(g); tries = tries + 1; if how == "lost" then resets = resets + 1 end
                    assert(how == "won" or how == "lost" and level.steps.keep, ("%s: %s at %d,%d for %.2f s: stuck"):format(level.id, token, x, y, moment))
                end
            end end end end
        end end
        assert(tries > 100, tries .. " " .. resets)
    end)

    it("are loaded for the first hint and not before, and are small", function()
        package.loaded["game.answers"], package.loaded["game.answers_data"] = nil, nil
        local s = new_scene("level:enough"); frames(s, 1)
        assert.is_nil(package.loaded["game.answers"]); assert.is_nil(package.loaded["game.answers_data"])
        Levels.closest(s.level, s.grid); assert.is_not_nil(package.loaded["game.answers_data"])
        local f = assert(io.open("game/answers_data.lua", "rb")); local size = #f:read("*a"); f:close()
        assert(size < 200 * 1024, size)
    end)
end)

describe("Room around a puzzle", function()
    local Mini, Board, Answers = require "game.miniature", require "game.board", require "game.answers"

    it("is there in every level, and light runs on over it to the new edge", function()
        for _, level in ipairs(Levels.LIST) do
            local l, g = Levels.read(level), Grid.new(); Levels.lay(level, g)
            assert.equal(l.w, g.gridW); assert.equal(l.h, g.gridH)
            assert.equal(Levels.ROOM, g.room, level.id)
            assert.is_true(g:isInBounds(1 - g.room, l.h + g.room)); assert.is_false(g:isInBounds(-g.room, 1)); assert.is_false(g:isInBounds(1, l.h + g.room + 1))
        end
        local g = board(Levels.get("dye"))
        local beams = Solver.solve(g:toLayout())
        for x = 1, 7 + g.room do assert.is_not_nil(beams[x .. ",1,E"], x) end
        assert.is_nil(beams[8 + g.room .. ",1,E"])
        assert.equal(0, Grid.new().room)                                        -- the sandbox is as large as it was
    end)

    it("a level opens on its map, as large as it fits. A push moves the board and it stays there, a pinch shows all of it", function()
        for _, id in ipairs({ "first", "crossroads", "faster", "evenmore" }) do
            local s = new_scene("level:" .. id); local c, p, g = s.cam, s.view.layout.play, s.grid
            assert.equal(s.view.layout.fitCell, c.cs)
            local cx, cy = (c.x + g.gridW * c.cs / 2), (c.y + g.gridH * c.cs / 2)
            assert(math.abs(cx - p.x - p.w / 2) < 0.01 and math.abs(cy - p.y - p.h / 2) < 0.01, "not in the middle")
            local x = c.x
            c:panStart(200, 300); for _ = 1, 10 do c:panMove(5, 0, 200, 300); c:update(1 / 60) end
            frames(s, 0.3); c:panEnd(); frames(s, 1); assert(math.abs(c.x - x - 50) < 0.5, id .. " doesn't stay: " .. c.x - x)
            c:panStart(200, 300); for _ = 1, 60 do c:panMove(20, 0, 200, 300) end; frames(s, 0.3); c:panEnd(); frames(s, 1.5)
            assert(math.abs(c.x - g.room * c.cs) < 0.5, "springs back to the new edge")
            c:pinchStart(100, 300, 300, 300); c:pinchMove(190, 300, 210, 300); c:release(); frames(s, 2)
            assert(c.x - g.room * c.cs >= p.x - 0.01 and c.x + (g.gridW + g.room) * c.cs <= p.x + p.w + 0.01, "not all across")
            assert(c.y - g.room * c.cs >= p.y - 0.01 and c.y + (g.gridH + g.room) * c.cs <= p.y + p.h + 0.01, "not all down")
            s:doubleTap(p.x + p.w / 2, p.y + 3); frames(s, 0.5); assert.equal(x, c.x); assert.equal(c.homeCs, c.cs)
        end
    end)

    it("aiming at the last square on the screen doesn't push the board away; going on to the very edge does", function()
        local s = new_scene("level:again"); local c = s.cam
        local x, y = centre(s.view.layout.tray[1])
        local home, tx, ty = c.x, c:cellCentre(6, 4)
        s:touchpressed(1, x, y); s:touchmoved(1, x, y - 60)
        for _ = 1, 60 do s:touchmoved(1, tx, ty + 44); s:update(1 / 60) end
        assert.equal(home, c.x); assert.equal(6, s.view.drag.cell.x)
        for _ = 1, 90 do s:touchmoved(1, Screen.w - 2, ty + 44); s:update(1 / 60) end
        assert(c.x < home - c.cs, "stays"); assert.equal(8, s.view.drag.cell.x)
        s:touchreleased(1, Screen.w - 2, ty + 44)
        assert.equal("MIRROR", s.grid:get(8, 4).type)
        frames(s, 1); s:_flush(); s = load()
        assert.equal("MIRROR", s.grid:get(8, 4).type); assert.equal(2, s.view.level.left.MIRROR)
    end)

    it("a piece out there is kept, and is one too many for the hints: it never stands for a square of the map", function()
        local level = Levels.get("dye"); local g = board(level)
        local l = Levels.read(level)
        for _, at in ipairs({ { 0, 3 }, { -1, 2 }, { l.w + 2, 3 }, { 4, 0 }, { 4, l.h + 2 } }) do
            g = board(level); assert.is_true(g:place(at[1], at[2], { type = "MIRROR", config = { orient = "NE" } }))
            local again = Grid.new(); Levels.lay(level, again); assert.is_true(Levels.fill(level, again, Board.encode(g)))
            assert.equal("NE", again:get(at[1], at[2]).config.orient)
            local near = Levels.closest(level, g)
            assert.is_true(near.ours); assert.is_true(near.extra[at[1] .. "," .. at[2]]); assert.is_not_nil(near.next); assert.is_nil(near.own)
            -- With the answer beside it, it is the only thing left to do. But not where light comes to it now: then it is a way of the player's
            g:place(7, 2, { type = "MIRROR", config = { orient = "NE" } }); near = Levels.closest(level, g)
            assert.is_nil(near.there)
            if at[1] == -1 then assert.is_true(near.own); assert.is_nil(near.extra[at[1] .. "," .. at[2]]) else assert.is_nil(near.own) end
            assert.equal(at[1], near.from.x); assert.equal(at[2], near.from.y)          -- whoever wants to be led all the same has to know which one to take
        end
        -- An answer of the player's own that goes around out there wins like any other
        level = { id = "made_up", spare = { MIRROR = 2 }, map = [[
            .    .    .    Bv   .    .    .
            .    .    Y>   ?\   .    .    *B>
            .    .    .    .    .    .    .
            .    .    .    .    .    .    .
            .    .    .    .    .    .    .
            .    .    .    .    .    .    .
            .    .    .    .    .    .    .
            .    .    .    ?\   .    .    *Y>
            .    .    .    .    .    .    .
        ]] }; g = board(level)
        for _, p in ipairs(Levels.pieces("4,2 \\  4,10 \\  5,10 /  5,8 /")) do
            assert.is_nil(play(level, g, 2)); assert.is_true(g:place(p.x, p.y, { type = p.type, config = p.config }))
        end
        assert.is_not_nil(play(level, g, 2)); assert.equal(0, Levels.left(level, g).MIRROR)
    end)

    it("where the order counts, hints follow what the glass holds: the step, then the next one, and the answer last", function()
        local level = Levels.get("g_remember")
        local g = Grid.new(); Levels.lay(level, g)
        local function at() local n = Levels.closest(level, g); return n.next and n.next.x .. "," .. n.next.y or "nothing", n end
        assert.is_nil(play(level, g, 2)); assert.equal(1, Levels.step(level, g)); assert.equal("3,5", (at()))
        -- The Mirror in the corner looks like the answer, and is only the end of it: it has to come from there
        g:place(6, 2, { type = "MIRROR", config = { orient = "NE" } }); assert.is_nil(play(level, g, 4))
        local next, near = at(); assert.equal("3,5", next); assert.same({ x = 6, y = 2 }, near.from); assert(near.extra["6,2"]); assert(not near.all)
        g:remove(6, 2); g:place(3, 5, { type = "MIRROR", config = { orient = "NE" } }); assert.equal("MIRROR", select(2, at()).there.type)          -- there, but set wrong
        g:remove(3, 5); g:place(3, 5, { type = "MIRROR", config = { orient = "NW" } })
        next, near = at(); assert.equal("nothing", next); assert.is_true(near.waits)
        assert.is_nil(play(level, g, 1)); assert.equal(2, Levels.step(level, g))
        next, near = at(); assert.equal("6,2", next); assert.same({ x = 3, y = 5 }, near.from)
        assert.equal("6,2", Levels.closest(level, g, near).next.x .. "," .. Levels.closest(level, g, near).next.y)
        g:remove(3, 5); assert.is_nil(play(level, g, 20)); assert.equal(2, Levels.step(level, g))          -- it remembers
        g:place(6, 2, { type = "MIRROR", config = { orient = "NE" } }); assert(play(level, g, 5)); assert(Levels.closest(level, g).all)
    end)
    it("a level where the order counts keeps its bulb until the glass is right, leads through it, and can be left and reset", function()
        local s = new_scene("level:g_lock"); s.view.known = { place = true, select = true, mirror = true }; frames(s, 1)
        local l = s.view.level
        local function goal() return l.goal and l.goal.x .. "," .. l.goal.y or l.stage end
        local function set(x, y, orient) for key in pairs(s.grid.cells) do if not l.fixed[key] then local a, b = key:match("(%d+),(%d+)"); s:_delete(tonumber(a), tonumber(b)) end end; s:_place(x, y, "MIRROR", { orient = orient }) end
        set(9, 3, "NE"); frames(s, 3); assert.is_nil(s.view.won); assert.is_true(s.view.canHint)          -- it looks like the answer
        for _ = 1, 3 do s:_hint() end assert.equal("3,6", goal())
        set(2, 4, "NW"); frames(s, 1.5); assert.equal(1, l.step); assert.equal("3,6", goal())          -- blue first opens nothing
        set(3, 6, "NW"); frames(s, 1.5); assert.equal(2, l.step); s:_hint(); assert.equal("2,4", goal())
        s:_reset(); l = s.view.level; frames(s, 0.5); assert.equal(1, l.step); assert.is_true(s.view.canHint)
        set(3, 6, "NW"); frames(s, 1.5); set(2, 4, "NW"); frames(s, 1.5); assert.equal(3, l.step)
        -- Left and opened again: the glass still has it, and only the end is missing
        s:_open("level:mix"); s:_open("level:g_lock"); l = s.view.level; frames(s, 0.5); assert.equal(3, l.step); assert.is_nil(s.view.won)
        for _ = 1, 3 do s:_hint() end assert.equal("9,3", goal())
        set(9, 3, "NE"); frames(s, 3); assert.is_not_nil(s.view.won); frames(s, 1)
    end)

    -- Asks the bulb and does what it shows, and nothing else, until the level is solved. Returns how often it asked for a reset
    local function lead(s, name)
        local resets = 0
        for _ = 1, 40 do
            local l = s.view.level
            for _ = 1, 4 do if not s.view.won and not s.view.modal and not (l.goal and not l.goal.spot) and not l.show then s:_hint() end end
            local p, show = l.goal, l.show
            if s.view.won then return resets
            elseif s.view.modal then
                assert.equal("reset", s.view.modal.kind); assert.is_true(Levels.lost(s.level, s.grid), name .. ": asks for a reset, and nothing is lost")
                resets = resets + 1; press(s, s.view.layout.ask, "reset_yes"); assert.is_false(Levels.lost(s.level, s.grid)); frames(s, 0.5)
            elseif p then
                assert(not Levels.lost(s.level, s.grid), name .. ": leads on, and there is nothing to lead to")
                local there = s.grid:get(p.x, p.y)
                if there then assert.equal(p.type, there.type)
                elseif show and show.key == "bring" then local x, y = next(show.cells):match("^(-?%d+),(-?%d+)$"); s:_move({ x = tonumber(x), y = tonumber(y) }, { x = p.x, y = p.y })
                else assert(s:_left(p.type) > 0, name .. ": there is none left"); s:_place(p.x, p.y, p.type, p.config) end
                if not Levels.same(p, s.grid:get(p.x, p.y)) then s:_configure(p.x, p.y, p.config) end
                frames(s, 1.5)
            else frames(s, 1) end
        end
        error(name .. ": the bulb leads nowhere")
    end
    -- The first steps of a level done by somebody who knows how, with one piece that is moved from place to place
    local function put_to(s, text)
        local p = Levels.pieces(text)[1]
        for key in pairs(s.grid.cells) do if not s.view.level.fixed[key] then local x, y = key:match("^(-?%d+),(-?%d+)$"); s:_delete(tonumber(x), tonumber(y)) end end
        s:_place(p.x, p.y, p.type, p.config); frames(s, 1.5)
    end
    local function ours(level) local p = Levels.read(level).solution[1]; return ("%d,%d %s"):format(p.x, p.y, p.type == "ORB" and "@" .. table.concat(p.config.outputs) or p.config.orient == "NE" and "\\" or "/") end

    for _, id in ipairs({ "both", "copy", "stack", "wheel" }) do
        it("the bulb leads all the way through " .. id .. ", from any step, also when somebody has done a wrong one in between", function()
            local level = Levels.get(id); local places = { ours(level) }
            for _, step in ipairs(level.steps) do places[#places + 1] = step[1] end
            local s = new_scene("level:" .. id); frames(s, 0.5); assert.equal(0, lead(s, id)); assert.is_true(s.solved[id])
            for done = 0, #level.steps do for _, wrong in ipairs(places) do
                s = new_scene("level:" .. id); frames(s, 0.5)
                for i = 1, done do put_to(s, level.steps[i][1]) end
                assert(Levels.step(level, s.grid) == done + 1, id .. " isn't at step " .. done + 1)
                put_to(s, wrong)
                local name = ("%s, %d steps and then %s"):format(id, done, wrong)
                local lost, resets = Levels.lost(level, s.grid), lead(s, name)
                assert.equal(lost and 1 or 0, resets)
            end end
        end)
    end

    it("in wheel a color that is only in the glass can be lost: then the bulb asks for the reset, and after it hints lead through the steps to the end", function()
        local level = Levels.get("wheel"); local s = new_scene("level:wheel"); frames(s, 1)
        assert.is_false(Levels.lost(level, s.grid)); assert.is_true(s.view.canHint)
        put_to(s, level.steps[3][1]); put_to(s, level.steps[1][1]); assert.is_true(Levels.lost(level, s.grid))          -- the last one first
        assert.is_nil(s.view.won); assert.is_true(s.view.canHint); s:_delete(level.steps[1][1]:match("(%d+)") + 0, level.steps[1][1]:match(",(%d+)") + 0); frames(s, 2)
        assert.is_true(Levels.lost(level, s.grid), "taking it off brings nothing back")
        tap(s, centre(s.view.layout.hint)); assert.equal("reset", s.view.modal.kind); assert.is_nil(s.view.level.snippet); assert.is_nil(s.view.level.goal)
        press(s, s.view.layout.ask, "reset_yes"); assert.is_nil(s.view.modal); assert.is_false(Levels.lost(level, s.grid)); assert.equal(1, Levels.step(level, s.grid))
        assert.equal(0, lead(s, "wheel")); assert.is_true(s.solved.wheel)
        -- No other level has anything to lose
        for _, other in ipairs(Levels.LIST) do if other.id ~= "wheel" then assert.is_false(Levels.lost(other, board(other)), other.id) end end
    end)

    it("a board that was left in the middle of stack goes on where it was, also after the app was closed", function()
        local level = Levels.get("stack")
        for done = 1, #level.steps do
            local s = new_scene("level:stack"); frames(s, 0.5)
            for i = 1, done do put_to(s, level.steps[i][1]) end
            s:_open("level:mix"); s:_flush(); settings.open = "level:stack"; s = load(); frames(s, 1)
            assert.equal("stack", s.level.id); assert.equal(done + 1, Levels.step(level, s.grid)); assert.is_nil(s.view.won); assert.is_true(s.view.canHint)
            -- Only what is left is still to do
            for i = done + 1, #level.steps do put_to(s, level.steps[i][1]) end
            put_to(s, ours(level)); frames(s, 2); assert(s.view.won, "after " .. done)
        end
    end)

    it("small boards show the map, and more only if something stands out there; their light is the same", function()
        local level = Levels.get("crossroads"); local l = Levels.read(level)
        local mini = Mini.ofLevel(level)
        assert.equal(l.w, mini.w); assert.equal(l.h, mini.h); assert.equal(l.fixed, mini.fixed); assert.equal(0, mini.grid.room)
        for key in pairs(mini.beams) do local x, y = key:match("^(-?%d+),(-?%d+)"); assert(mini.grid:isInBounds(tonumber(x), tonumber(y)), "light at " .. key) end
        local g = board(level); g:place(8, 6, { type = "MIRROR", config = { orient = "NW" } }); g:place(6, 6, { type = "MIRROR", config = { orient = "NW" } })
        mini = Mini.ofLevel(level, Board.encode(g))
        assert.equal(l.w + 2, mini.w); assert.equal(l.h + 2, mini.h); assert.equal("MIRROR", mini.grid:get(9, 7).type)
        local n = 0
        for key, p in pairs(mini.fixed) do n = n + 1; assert.equal(key, p.x .. "," .. p.y); assert.equal(l.fixed[p.x - 1 .. "," .. p.y - 1].type, mini.grid:get(p.x, p.y).type) end
        for _ in pairs(l.fixed) do n = n - 1 end
        assert.equal(0, n); assert.equal(l.rings[1].x + 1, mini.grid.holes[1].x); assert.equal(4, l.rings[1].x)
        local real = Solver.solve(g:toLayout())
        for key, b in pairs(mini.beams) do
            local x, y, d = key:match("^(-?%d+),(-?%d+),(%a)$")
            local r = real[x - 1 .. "," .. y - 1 .. "," .. d]
            assert(math.abs(r.r - b.r) + math.abs(r.g - b.g) + math.abs(r.b - b.b) < 1e-9, key)
        end
    end)
end)

package.loaded["game.renderer"] = saved.renderer
package.loaded["game.scene"] = saved.scene

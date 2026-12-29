-- What is seen of a machine that beats too quickly, see game/steady.lua
local Solver = require "game.solver"
local Steady = require "game.steady"
local Grid   = require "game.grid"
local Goals  = require "game.goals"
local Levels = require "game.level_book"
local STEP = require("game.objects").Rules.STEP

describe("Light that beats too quickly", function()

    -- Three Boosts in a circle, each stopped by the one before. In between, the beam goes through Boosts that make it stronger: `post` of
    -- them, and `pre` before it gets there. The ends are joined by hand, so that no board has to be found for it
    local COLORS, GLASS = { "R", "G", "B" }, { "r", "g", "b" }
    local function chain(pre, post, lamp)
        local cells, stage, last = {}, {}, {}
        for s = 1, 3 do
            local x, y = 2, 10 * s
            local function boost(fed)
                cells[x .. "," .. y] = { type = "BOOSTER", config = { passFace = "W", exitFace = "E", feedFace = "N" }, glass = { r = 0, g = 0, b = 0 } }
                if fed then cells[x .. "," .. y - 1] = { type = "SOURCE", config = { color = COLORS[s], dir = "S" } } end
                x = x + 1
            end
            cells["1," .. y] = { type = "SOURCE", config = { color = COLORS[s], dir = "E" } }
            for _ = 1, pre do boost(true) end
            stage[s] = x .. "," .. y; boost()
            for _ = 1, post do boost(true) end
            last[s] = x - 1 .. "," .. y
        end
        cells[stage[1]].glass[GLASS[3]] = 1          -- not all three alike
        local m, by = Solver.compile({ cells = cells, gridW = 30, gridH = 30 }, lamp), {}
        for _, node in ipairs(m.nodes) do by[node.x .. "," .. node.y] = node end
        local ends = {}
        for _, ray in ipairs(m.rays) do for s = 1, 3 do if ray.node == by[last[s]] then
            ray.target = by[stage[s % 3 + 1]]; ray.into = (ray.target.feed - 1) * 3; ray.factor = ray.factor or 1; ends[s] = ray
        end end end
        return m, ends, by[stage[1]]
    end

    -- The most flashes within one second, up and down again by at least a tenth of what can be seen
    local function counter()
        local last, up, ups, most = nil, false, {}, 0
        return function(x, now)
            local v = x / (x + 0.4)
            if not last then last = v
            elseif up == (v > last) then last = v
            elseif math.abs(v - last) > 0.1 then
                up, last = not up, v
                if up then
                    ups[#ups + 1] = now
                    local n = 0; for i = #ups, 1, -1 do if now - ups[i] < 1 then n = n + 1 end end
                    most = math.max(most, n)
                end
            end
            return most
        end
    end

    it("is never seen to flash more than three times a second, however it is built, and goes on beating", function()
        local fastest = 0
        for _, lamp in ipairs({ 1.5, 4, 8, 24 }) do for pre = 0, 2 do for post = 0, 5 do
            local m, ends, boost = chain(pre, post, lamp)
            local steady, is, seen, away = Steady.new(), {}, {}, {}
            for i = 1, 6 do is[i], seen[i], away[i] = counter(), counter(), {} end
            for k = 1, 8 / STEP do
                m:step(STEP)
                local now = k * STEP
                for s = 1, 3 do local b = ends[s].beams[1]; fastest = math.max(fastest, is[s](b.r + b.g + b.b, now)) end
                steady:show(m, STEP)
                local what = lamp .. " " .. pre .. " " .. post
                for s = 1, 3 do for at, b in ipairs(ends[s].beams) do          -- on every square of its way
                    away[s][at] = away[s][at] or counter(); assert(away[s][at](b.r + b.g + b.b, now) <= 3, "light: " .. what .. ", square " .. at)
                end end
                local i, o = Steady.light(boost); local at = boost.exit * 3; assert(seen[1](o[at - 2] + o[at - 1] + o[at], now) <= 3, "out of a Boost: " .. what)
                at = boost.feed * 3; assert(seen[2](i[at - 2] + i[at - 1] + i[at], now) <= 3, "at the neck: " .. what)
                local g = Steady.glass(boost.cell.glass)
                for i, c in ipairs(GLASS) do assert(seen[3 + i](g[c], now) <= 3, "glass: " .. what) end
            end
        end end end
        assert(fastest > 8, "the test has machines that need it: " .. fastest)
    end)

    -- One piece that sends what we want along a way of 20 squares, beside a Boost, as only a board with one is looked at
    local function lamp(at)
        local m = Solver.compile({ cells = { [(at or 1) .. ",5"] = { type = "SOURCE", config = { color = "W", dir = "E" } },
            ["1,9"] = { type = "BOOSTER", config = { passFace = "W", exitFace = "E", feedFace = "N" } } }, gridW = 20, gridH = 9 })
        local ray; for _, r in ipairs(m.rays) do if r.node.type == "SOURCE" then ray = r end end
        return m, ray, function(r, g, b) local o = ray.node.o; o[ray.at + 1], o[ray.at + 2], o[ray.at + 3] = r, g, b; m:shine() end
    end

    it("doesn't flash further on either, where less light is left and a change is plainer", function()
        for _, c in ipairs({ { 3, 7.9 }, { 2.5, 6 }, { 4, 8 }, { 0, 8 }, { 0.2, 0.5 } }) do for _, hz in ipairs({ 1.9, 2.5, 3.5, 5, 10, 30 }) do for _, fps in ipairs({ 30, 60, 120 }) do
            local m, ray, send = lamp(); local steady, count = Steady.new(), {}
            for k = 1, 6 * fps do
                local v = (k / fps * hz) % 1 < 0.5 and c[1] or c[2]
                send(v, 0, 0); steady:show(m, 1 / fps)
                for at, b in ipairs(ray.beams) do count[at] = count[at] or counter(); assert(count[at](b.r, k / fps) <= 3, table.concat({ c[1], c[2], hz, fps, at }, " ")) end
            end
        end end end
    end)

    it("takes no edit for a flash: light that the player leads here and there is shown as it is", function()
        local steady = Steady.new()
        for n = 1, 40 do
            local m, ray, send = lamp(); local v = n % 2 * 1.5
            for _ = 1, 6 do send(v, v, v); steady:show(m, STEP); assert.equal(v, ray.beams[1].r) end
        end
        -- but a machine that beats is held even through an edit
        local m, ray, send = lamp(); local k = 0
        local function beat(time) for _ = 1, time / STEP do k = k + 1; local v = k % 10 < 5 and 2 or 0; send(v, 0, 0); steady:show(m, STEP) end end
        beat(3); m, ray, send = lamp(); beat(0.1); assert(steady.rays[ray.key].k == 1); assert(ray.beams[1].r > 0.5 and ray.beams[1].r < 1.5)
    end)

    it("forgets it when the last Boost is gone", function()
        local m, ray, send = lamp(); local steady = Steady.new()
        for k = 1, 180 do send(k % 10 < 5 and 2 or 0, 0, 0); steady:show(m, STEP) end
        assert.equal(1, steady.rays[ray.key].k)
        steady:show(Solver.compile({ cells = {}, gridW = 9, gridH = 9 }), STEP)
        m, ray, send = lamp(); send(1, 1, 1); steady:show(m, STEP); assert.equal(1, ray.beams[1].r)
    end)

    it("changes no light of any level, whatever is in the glass", function()
        for _, level in ipairs(Levels.LIST) do for start = 0, 3 do
            local g = Grid.new(); Levels.lay(level, g); Levels.solve(level, g)
            for _, c in pairs(g.cells) do if c.type == "BOOSTER" then c.glass = { r = start == 1 and 1 or 0, g = start == 2 and 1 or 0, b = start == 3 and 1 or 0 } end end
            local m, steady = Solver.compile(g:toLayout()), Steady.new()
            for _ = 1, 8 / STEP do
                m:step(STEP); steady:show(m, STEP)
                for _, ray in ipairs(m.rays) do local t = steady.rays[ray.key]; assert(not t or t.k == 0, level.id .. ": " .. ray.key) end
                for _, node in ipairs(m.nodes) do local glass = node.cell.glass; assert(glass == nil or Steady.glass(glass) == glass, level.id) end
            end
        end end
    end)

    it("is seen as it is again once it has slowed down, and the machine never knows", function()
        local a, ends = chain(2, 5, 8); local b = chain(2, 5, 8)
        local steady = Steady.new()
        for _ = 1, 4 / STEP do a:step(STEP); steady:show(a, STEP); b:step(STEP) end
        assert(steady.rays[ends[1].key].k > 0, "it is held even")
        for n = 1, #a.nodes do for f = 1, 12 do assert.equal(b.nodes[n].o[f], a.nodes[n].o[f]) end end
        for _, node in ipairs(a.nodes) do if node.type == "SOURCE" then node.color = "R" end end          -- now nothing holds anything back
        for _ = 1, 4 / STEP do a:step(STEP); steady:show(a, STEP) end
        assert.equal(0, steady.rays[ends[1].key].k)
        local o, beam = ends[1].node.o, ends[1].beams[1]
        assert.equal(o[ends[1].at + 1], beam.r)
    end)
end)
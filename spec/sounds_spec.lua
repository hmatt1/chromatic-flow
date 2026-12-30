-- The game's own sounds: which notes, how many at once, and when they keep quiet.

local saved = {
    renderer = package.loaded["game.renderer"], scene = package.loaded["game.scene"],
    sounds = package.loaded["game.sounds"], audio = love.audio, sound = love.sound,
}
package.loaded["game.renderer"] = { update = function() end, draw = function() end }
package.loaded["game.scene"], package.loaded["game.sounds"] = nil, nil

local Sounds = require "game.sounds"
local CF     = require "game.scene"
local Levels = require "game.level_book"
local Layout = require "game.layout"
local Save   = require "game.save"
local Screen = require "game.screen"

-- Sources that only take notes
local heard, sounding, settings, copies = {}, 0, {}, 0          -- copies: of sources, not released yet
local LENGTH = { bloom = 0.6, rim = 0.36, home = 1.41, homeBass = 1.41, hall = 2.2, hallBass = 2.2, unlock = 1.77, charge = 2.45, press = 3.7 }
local now, names = 0, {}
local leaving = false
local MOST = 0
for _, n in pairs(Sounds.MAX_AT_ONCE) do MOST = MOST + n end
local function newSource(name, take, copy)
    local s = { name = name, take = take, till = 0, pitch = 1, volume = 1 }
    function s:isPlaying() assert(not self.gone, "used after its release"); return self.till > now end
    function s:setPitch(p) self.pitch = p end
    function s:setVolume(v) self.volume = v end
    function s:setRelative(on) self.relative = on end
    function s:setPosition(x, y, z) self.side = x; assert(y == 0 and (x == 0 and z == 0 or math.abs(x * x + z * z - 1) < 1e-9), "nearer or further away") end
    function s:stop()
        assert(self.till <= now or self.volume == 0 or leaving, self.name .. " clicks")
        self.till = 0
    end
    function s:clone() copies = copies + 1; return newSource(self.name, take, true) end
    function s:release() assert(copy and not self.gone, "not to be released"); self.gone, copies = true, copies - 1 end
    function s:play()
        self.till = now + (LENGTH[self.name] or 0.12)
        heard[#heard + 1] = { name = self.name, take = take, pitch = self.pitch, volume = self.volume, source = self, t = now, side = self.side }
        local seen, sum = {}, 0
        sounding = 0
        for _, h in ipairs(heard) do
            if not h.source.gone and h.source:isPlaying() and h.source.volume > 0 and not seen[h.source] then
                seen[h.source], sounding = true, sounding + 1
                sum = sum + h.source.volume
            end
        end
        assert(sounding <= MOST, "too much at once")
        assert(sum * Sounds.PEAK <= .9, "not enough headroom: " .. sum)
    end
    return s
end
love.sound = {}
love.audio = { newSource = function(made) return newSource(names[made.spec], made.take) end }
for name, spec in pairs(Sounds.SPECS) do names[spec] = name end
local Synth = require "game.synth"
local render = Synth.render
Synth.render = function(spec, _, take) return { spec = spec, take = take } end
-- The samples that are really made
local function samples(spec, take)
    local out
    love.sound.newSoundData = function(n, rate) out = { n = n, rate = rate }; return { setSample = function(_, i, v) out[i + 1] = v end } end
    render(spec, Sounds.PEAK, take)
    return out
end

local stop = Sounds.stop
Sounds.stop = function() leaving = true; stop(); leaving = false end          -- only then may it click
local function scene(open, more)
    now = now + 5                                    -- whatever was sounding has died away
    settings = { open = open }
    for k, v in pairs(more or {}) do settings[k] = v end
    Screen.w, Screen.h = 390, 766
    Save.get, Save.set, Save.flush = function(k) return settings[k] end, function(k, v) settings[k] = v end, function() end
    local s = setmetatable({}, { __index = CF })
    s:load()
    heard = {}
    return s
end
local function run(s, seconds) for _ = 1, seconds * 60 do now = now + 1 / 60; s:update(1 / 60) end end
local function notes(from) local out = {} for i = (from or 0) + 1, #heard do if heard[i].name == "bloom" then out[#out + 1] = heard[i].pitch end end table.sort(out) return out end
local function count(name) local n = 0 for _, h in ipairs(heard) do if h.name == name then n = n + 1 end end return n end
local function put(s, x, y, kind, config) s.grid:place(x, y, { type = kind, config = config }); s:_edited() end
local function solve(s) for _, p in ipairs(Levels.read(s.level).solution) do s:_place(p.x, p.y, p.type, p.config) end end

describe("Sounds", function()

    it("a ring sings the note of its color only once, even when it wins the level", function()
        local s = scene("level:first"); run(s, 0.2)
        assert.equal(0, #heard)
        solve(s); run(s, 0.3)
        assert.same({ 1 }, notes()); assert.is_nil(s.view.won)
        run(s, 1.5); assert(s.view.won); assert.same({ 1 }, notes())
    end)

    it("mixes are chords, white is all three notes, and one color twice is one note", function()
        for id, want in pairs({ mix = { 1, 1.25 }, enough = { 1, 1.25, 1.5 }, apart = { 1.25, 1.5 }, share = { 1 } }) do
            local s = scene("level:" .. id); run(s, 0.2); solve(s); run(s, 0.3)
            assert.same(want, notes())
        end
    end)

    it("a new ring is joined softly by those lit before, and an edit elsewhere repeats nothing", function()
        local s = scene("level:common"); run(s, 0.2); local p = Levels.read(s.level).solution          -- a ring for each end, and the Orb in the middle serves both
        s:_place(p[2].x, p[2].y, p[2].type, p[2].config); s:_place(p[1].x, p[1].y, p[1].type, p[1].config); run(s, 1)
        assert.same({ 1.25, 1.5 }, notes())
        s:_place(p[3].x, p[3].y, p[3].type, p[3].config); run(s, 0.2)
        assert.same({ 1, 1.25, 1.25, 1.5, 1.5 }, notes())
        local red, green
        for _, h in ipairs(heard) do if h.pitch == 1 then red = h.volume elseif h.pitch == 1.25 then green = h.volume end end          -- the last of each; green is only in the old ring
        assert(green < red * 0.5, "the old note should be softer")
        s = scene("level:common"); run(s, 0.2); for i = 1, 2 do s:_place(p[i].x, p[i].y, p[i].type, p[i].config) end; run(s, 1); assert(#heard > 0)
        local n = #heard; s:_place(1, 1, "MIRROR", { orient = "NW" }); run(s, 1); assert.equal(n, #heard)
    end)

    -- What a machine is heard with: how often each, and how loud it is at most
    local function work(from, to)
        local n, loud, by = 0, 0, {}
        for _, h in ipairs(heard) do
            local kind = h.name:match("^soak") or h.name:match("^clear") or h.name == "bloom" and "bloom"
            if kind and h.t > from and h.t <= to then n, loud, by[kind] = n + 1, math.max(loud, h.volume), (by[kind] or 0) + 1 end
        end
        return n, loud, by
    end

    -- As a finger does it that only taps a piece
    local function touch(s, x, y) x, y = s.cam:cellCentre(x, y); s:touchpressed(1, x, y); run(s, 0.05); s:touchreleased(1, x, y) end

    it("a machine that was touched is heard for a few rounds, more and more softly, and then it is silent, however long it runs", function()
        for _, id in ipairs({ "heartbeat", "toomany", "round", "stairs" }) do
            local s = scene("level:" .. id); run(s, 0.2); s.goals.hold = 1e9; solve(s); local t = now; run(s, 120)
            local n, near, by = work(t, t + 4); assert(n >= 4 and near >= 0.29 and near <= 0.54 + 1e-9, id .. " near: " .. near); assert(by.soak and by.bloom, "glass and light")
            assert((work(t, now)) <= (id == "stairs" and 40 or 30), id .. ": " .. (work(t, now)) .. " in all")
            assert.equal(0, (work(t + 12, now)), id .. " goes on")
            for _, node in ipairs(s.machine.nodes) do if node.type == "BOOSTER" then touch(s, node.x, node.y); break end end          -- any part of it
            t = now; run(s, 4); local again, loud = work(t, now); assert(again >= 4 and loud > 0.29, id .. " again: " .. again .. ", " .. loud)
            run(s, 60); assert.equal(0, (work(t + 12, now)), id)
        end
    end)

    it("only the machine that was touched answers, and not another one beside it", function()
        local s, l = scene("mine"), Levels.read(Levels.get("heartbeat"))
        for col = 0, 1 do
            for _, set in ipairs({ l.fixed, l.solution }) do for _, p in pairs(set) do s:_place(p.x + col * 12, p.y, p.type, p.config) end end
        end
        local function sides(from) local left, right = 0, 0; for _, h in ipairs(heard) do if h.t > from and h.name:match("^soak") then if h.side < 0 then left = left + 1 else right = right + 1 end end end return left, right end
        for y = 1, 12 do s:_place(10, y, "WALL", {}) end
        s.cam:place(10.5, 5, s.cam.play.w / 22); run(s, 30); local t = now; run(s, 10); assert.equal(0, (work(t, now)))
        touch(s, 6, 6); t = now; run(s, 6); local left, right = sides(t); assert(left >= 4 and right == 0, left .. " and " .. right)
        run(s, 20); s:_place(6 + 12, 9, "MIRROR", { orient = "NW" }); t = now; run(s, 6)          -- lies in no light, and changes nothing
        assert.equal(0, (work(t, now)))
        s:_delete(4 + 12, 3); run(s, 1); s:_place(4 + 12, 3, "ORB", { outputs = { "E", "N" } }); t = now; run(s, 8); left, right = sides(t)
        assert(left == 0 and right >= 3, left .. " and " .. right)
    end)

    it("and is silent when its level is solved and the board has played, until somebody touches it", function()
        local s = scene("level:heartbeat"); run(s, 0.2); solve(s)
        while not s.view.won do run(s, 1 / 60 + 1e-9) end
        local t = now; run(s, 30); assert.equal(0, (work(t, now)))
        touch(s, 6, 6); t = now; run(s, 5); assert((work(t, now)) >= 4)
        s:_button("home"); t = now; run(s, 20); assert.equal(0, (work(t, now)))                    -- the title has a small one that runs
    end)
    it("is silent under a glass that asks, under a hint, and with the sound off", function()
        local s = scene("level:heartbeat"); run(s, 0.2); s.goals.hold = 1e9; solve(s); run(s, 8)
        s.view.modal = {}; local t = now; local update = s._simulate; for _ = 1, 300 do now = now + 1 / 60; Sounds.update(1 / 60); update(s, 1 / 60) end
        assert.equal(0, (work(t, now))); s.view.modal = nil
        s.view.level.snippet = {}; t = now; for _ = 1, 300 do now = now + 1 / 60; Sounds.update(1 / 60); update(s, 1 / 60) end
        assert.equal(0, (work(t, now))); s.view.level.snippet = nil; touch(s, 6, 6); t = now; run(s, 3); assert(work(t, now) > 3)
        s:_togglePref("sound"); touch(s, 6, 6); t = now; run(s, 5); assert.equal(0, (work(t, now))); s:_togglePref("sound")
    end)

    it("a board at rest is silent, also one with Boosts and glass that only leaks", function()
        for _, id in ipairs({ "brighter", "winner", "g_chain" }) do
            local s = scene("level:" .. id); run(s, 0.2); s.goals.hold = 1e9; solve(s); run(s, 12); heard = {}; run(s, 60); assert.equal(0, #heard, id)
        end
        local s = scene("mine"); put(s, 5, 5, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" })
        put(s, 5, 3, "SOURCE", { color = "R", dir = "S" }); run(s, 5); s:_delete(5, 3); run(s, 3); heard = {}
        run(s, 120); assert(s.grid:get(5, 5).glass.r < 0.1); assert.equal(0, #heard)
    end)

    it("a machine that runs when a board is opened is silent until somebody touches it, and nobody feels it", function()
        local s = scene("level:faster"); local t = now
        local Haptics = require "game.haptics"; local play, felt = Haptics.play, 0
        Haptics.play = function() felt = felt + 1 end; run(s, 20); Haptics.play = play
        assert.equal(0, (work(t, now))); assert.equal(0, felt)
        for _, node in ipairs(s.machine.nodes) do if node.type == "BOOSTER" then touch(s, node.x, node.y); break end end
        t = now; run(s, 5); assert(work(t, now) >= 3)
    end)

    it("the first time that a machine of the player's goes on by itself is stronger, once in a level, and never as loud as the hand", function()
        for _, id in ipairs({ "heartbeat", "toomany", "stairs" }) do
            local s = scene("level:" .. id); run(s, 0.7); s.goals.hold = 1e9; solve(s); local t = now
            local function strong() local n, at = 0, nil; for _, h in ipairs(heard) do if h.name:match("^soak") or h.name:match("^clear") then if h.volume > 0.37 then n, at = n + 1, at or h end end end; return n, at end
            run(s, 15); local n, at = strong(); assert.equal(1, n, id); assert(at.t - t >= 0.6 - 1e-6 and at.volume < Sounds.EVENTS.drop[3])
            s:_edited(); run(s, 15); assert.equal(1, (strong()), id)
        end
    end)

    it("is silent as long as another app is in front, whatever runs on, and there again after that", function()
        local s = scene("level:heartbeat"); run(s, 0.2); s.goals.hold = 1e9; solve(s); run(s, 5); assert(#heard > 5)
        s:focus(false); heard = {}; run(s, 10); assert.equal(0, #heard)
        put(s, 1, 1, "MIRROR", { orient = "NW" }); Sounds.play("drop", "MIRROR"); run(s, 5); assert.equal(0, #heard)
        s:focus(true); touch(s, 6, 6); run(s, 5); assert(#heard > 4)
    end)

    it("the first time isn't used up while nobody can hear it, nor by a beam that the player has moved", function()
        local s = scene("level:heartbeat"); run(s, 0.7); s.goals.hold = 1e9; solve(s); s:focus(false); run(s, 2); s:focus(true); heard = {}; run(s, 10)
        local n = 0; for _, h in ipairs(heard) do if (h.name:match("^soak") or h.name:match("^clear")) and h.volume > 0.37 then n = n + 1 end end
        assert.equal(1, n)
        -- Red glass is put into a faint green beam, and is washed clear after a while: that was the player
        s = scene("level:first"); run(s, 1); s.grid:clear(); s.grid.holes = {}
        put(s, 1, 6, "SOURCE", { color = "G", dir = "E" }); run(s, 1); heard = {}
        s.grid:place(6, 6, { type = "BOOSTER", config = { passFace = "W", exitFace = "E", feedFace = "N" }, glass = { r = 1, g = 0, b = 0 } }); s:_edited(); run(s, 6)
        for _, h in ipairs(heard) do assert(h.volume <= 0.37 or not (h.name:match("^soak") or h.name:match("^clear")), h.name .. " at " .. h.volume) end
    end)
    it("each glass of a machine has a voice of its own, from where it is, in the color it holds", function()
        for _, id in ipairs({ "heartbeat", "toomany" }) do
            local s = scene("level:" .. id); run(s, 0.2); s.goals.hold = 1e9; solve(s); run(s, 30)
            local voice, side, seen = {}, {}, 0
            for _, h in ipairs(heard) do
                local color = h.name:match("^soak_(%u+)$")
                if color then
                    assert(voice[color] == nil or voice[color] == h.pitch, "always the same"); voice[color], side[color] = h.pitch, h.side
                    assert(math.abs(h.pitch - 1) <= 0.013 and math.abs(h.side) <= 0.3)
                end
            end
            local pitches = {}; for _, p in pairs(voice) do assert.is_nil(pitches[p]); pitches[p] = true; seen = seen + 1 end
            assert.equal(3, seen, id)
            for _, node in ipairs(s.machine.nodes) do if node.type == "BOOSTER" then
                local x = s.cam:cellCentre(node.x, node.y) - s.cam.play.x - s.cam.play.w / 2
                assert(math.abs(x) < 1 or x * side[Sounds.held(node.cell.glass)] > 0, "on its side")
            end end
        end
    end)

    it("glass speaks once for each change: not while it trembles, not for the mix on the way, and not for what the hand did", function()
        scene("mine"); Sounds.board(); Sounds.edited(); Sounds.forward()
        local g = { r = 0, g = 0, b = 0 }
        local node = { type = "BOOSTER", x = 3, y = 3, cell = { glass = g } }
        local machine = { nodes = { node } }
        local function step(r, gr, b, seconds, powers)
            Sounds.forward()
            for _ = 1, math.max(1, math.floor((seconds or 0) * 60 + 0.5)) do
                now = now + 1 / 60; Sounds.update(1 / 60); g.r, g.g, g.b = r, gr, b; Sounds.work(machine, powers, true)
            end
        end
        local function said() local out = {}; for i, h in ipairs(heard) do out[i] = h.name end; heard = {}; return table.concat(out, " ") end
        step(0, 0, 0, 1); step(0.55, 0, 0, 1); assert.equal("", said())
        step(0.65, 0, 0, 0.5); assert.equal("soak_R", said())
        for _ = 1, 20 do step(0.58, 0, 0, 0.1); step(0.62, 0, 0, 0.1) end; assert.equal("", said())
        step(0.6, 0.4, 0, 0.1); step(0.1, 0.9, 0, 0.5); assert.equal("soak_G", said())                       -- purple or yellow for a moment
        step(0.5, 0.5, 0, 0.5); assert.equal("soak_RG", said())                                                -- but one that stays is a color
        for _ = 1, 20 do step(0.75, 0.25, 0, 0.1); step(0.74, 0.26, 0, 0.1) end; assert.equal("", said())
        step(0.1, 0.1, 0, 0.5); assert.equal("", said())                                                       -- what runs out is not heard
        local e = { { node = node, long = 0.5 } }; step(0, 0, 1, 0.3, e); assert.equal("", said())              -- the player's
        step(0, 0, 0, 0.3, e); step(1, 0, 0, 0.3, e); assert.equal("soak_R", said())                                                   -- and then the machine's
    end)

    it("in a full sandbox there is a handful of it, the nearest first, and never a rattle", function()
        local s, l = scene("mine"), Levels.read(Levels.get("heartbeat"))
        for row = 0, 3 do for col = 0, 3 do
            local function lay(p) s.grid:place(p.x + col * 8 - 7, p.y + row * 8 - 7, { type = p.type, config = p.config }) end
            for _, p in pairs(l.fixed) do lay(p) end; for _, p in ipairs(l.solution) do lay(p) end
            s:_edited(); run(s, 0.31)
        end end
        local t = now; run(s, 30)
        local n = work(t, now); assert(n > 20 and n <= 5 * 30 + 5, n .. " in 30 s"); assert.equal(0, (work(t + 20, now)))
        for from = t, now - 1, 0.25 do assert((work(from, from + 1)) <= 10, "a rattle") end
    end)

    it("says nothing about a board that was already so when it was opened", function()
        local s = scene("level:first"); solve(s); run(s, 2)
        s:_open("level:first"); heard = {}; run(s, 3); assert.equal(0, #heard)
    end)

    it("materials sound different, and dragging across the board is not a racket", function()
        local s = scene("mine")
        local function drag(kind)
            local r; for _, t in ipairs(s.view.layout.tray) do if t.type == kind then r = t end end
            local x, y = r.x + r.w / 2, r.y + r.h / 2
            local from = #heard
            s:touchpressed(1, x, y)
            for i = 1, 24 do s:touchmoved(1, 40 + i * 12, 400); run(s, 1 / 60) end
            s:touchreleased(1, 328, 400); run(s, 0.3)
            return from
        end
        for kind, cue in pairs({ MIRROR = "mirror", ORB = "glass", BOOSTER = "steel", SOURCE = "light" }) do
            s.grid:clear(); s:_edited(); run(s, 0.2)
            local from = drag(kind)
            assert.equal(cue .. "_up", heard[from + 1].name)                  -- as from the board
            for i = from + 2, #heard do assert.equal(cue, heard[i].name) end
            assert(#heard - from >= 3 and #heard - from <= 7, kind .. " made " .. #heard - from .. " sounds")
        end
    end)

    it("a Block is glass, unless the player has found steel", function()
        local s = scene("mine")
        Sounds.play("drop", "WALL", {}); run(s, .2)
        Sounds.play("drop", "WALL", { look = "steel" })
        assert.equal("glass", heard[1].name); assert.equal("steel", heard[2].name)
    end)

    it("turning clicks once per quarter, opening and closing an Orb differ, and colors have their note", function()
        local s = scene("mine")
        put(s, 5, 5, "ORB", { outputs = { "N", "E" } }); s:_select(5, 5); run(s, 0.2); heard = {}
        s:_handle("out_E"); run(s, 0.2); s:_handle("out_S"); run(s, 0.2)
        assert.equal("close", heard[1].name); assert.equal("open", heard[2].name)
        put(s, 8, 8, "SOURCE", { color = "R", dir = "E" }); s:_select(8, 8); heard = {}
        for _, c in ipairs({ "G", "B", "R" }) do s:_handle("color_" .. c); run(s, 0.2) end
        assert.same({ 1.25, 1.5, 1 }, { heard[1].pitch, heard[2].pitch, heard[3].pitch })
        heard = {}; for _ = 1, 4 do s:_rotate(8, 8); run(s, 0.1) end
        assert.equal(4, count("pawl"))
    end)

    it("a Boost that fills says so once", function()
        local s = scene("mine")
        put(s, 5, 5, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" })
        put(s, 5, 3, "SOURCE", { color = "R", dir = "S" }); run(s, 10)
        assert.equal(1, count("full_R"))
    end)

    it("a Boost at work is one voice that rises to its note with the glass; held back it is a dull one that sinks", function()
        for color, want in pairs({ G = { "charge", "full_G", 1.25 }, B = { "press", "held", 1.5 } }) do
            local s = scene("mine")
            put(s, 2, 5, "SOURCE", { color = "G", dir = "E" }); put(s, 7, 5, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" }); run(s, 1); heard = {}
            put(s, 1, 1, "MIRROR", { orient = "NW" }); run(s, 0.2); assert.equal(0, #heard)          -- nothing to do with it
            put(s, 7, 3, "ORB", { outputs = { "S" } }); put(s, 7, 1, "ORB", { outputs = { "S" } }); put(s, 3, 1, "SOURCE", { color = color, dir = "E" })
            local pitch, volume, steps = nil, nil, 0
            for _ = 1, 120 do
                run(s, 1 / 60 + 1e-9)
                local h = heard[1]
                if h and #heard == 1 then
                    assert.equal(want[1], h.name)
                    local up = want[1] == "charge" and 1 or -1
                    if pitch then assert((h.source.pitch - pitch) * up >= 0 and (h.source.volume - volume) * up >= 0, "with the glass"); steps = steps + 1 end
                    pitch, volume = h.source.pitch, h.source.volume
                end
            end
            assert(steps >= 3 and math.abs(pitch - want[3]) < 0.12, color .. ": " .. steps .. " steps to " .. pitch)
            assert.equal(2, #heard); assert.equal(want[2], heard[2].name); assert.equal(0, heard[1].source.volume)          -- and it is over
            run(s, 20); assert.equal(2, #heard)
        end
    end)

    it("a board that is solved has its own music", function()
        local s = scene("level:brighter"); run(s, 0.2); solve(s); run(s, 0.05); assert.equal("charge", heard[#heard].name)
        local voice = heard[#heard].source
        for _ = 1, 60 do if s.view.won then break end run(s, 1 / 60 + 1e-9) end
        assert(s.view.won); assert.equal(1, count("full_R")); assert.equal(0, voice.volume); run(s, 3); assert.equal(1, count("charge")); assert.equal(1, count("full_R"))
        -- Won before the glass is full: not a sound of it any more
        s = scene("level:itself"); run(s, 0.2); solve(s); run(s, 0.3); voice = heard[#heard].source; assert.equal("charge", heard[#heard].name)
        s.view.won = { t = s.view.time, quiet = true }; run(s, 2); assert.equal(0, voice.volume); assert.equal(0, count("full_R") + count("full_B"))
    end)

    it("a voice that is gone is never touched again: rung out, replaced, put away or left alone", function()
        for _, what in ipairs({ "hint", "ends", "stop", "leave", "open" }) do
            local s = scene("mine"); run(s, 0.2)
            local glass = { r = 1, g = 0, b = 0 }
            Sounds.charge("strong", glass, 0.1); local voice = heard[#heard].source
            if what == "hint" then Sounds.play("hint") elseif what == "ends" then now = now + 3; Sounds.update(1 / 60)
            elseif what == "stop" then Sounds.stop() elseif what == "leave" then s:_goto("title") else s:_open("mine") end
            local real = voice.setVolume
            voice.setVolume = function(_, v) assert(v == 0 or what == "leave" or what == "open", what .. ": touched") end
            local n = #heard
            if what == "hint" or what == "ends" then Sounds.charge("strong", glass, 0.5); assert.equal(n, #heard) end          -- nor begun again
            Sounds.charge(nil); for _ = 1, 20 do now = now + 1 / 60; Sounds.update(1 / 60) end
            voice.setVolume = real; Sounds.charge("strong", glass, 0.5); assert.equal(n + 1, #heard); Sounds.charge(nil); run(s, 0.3)
        end
    end)

    it("and in the color it holds, as it does when that runs out", function()
        for colors, name in pairs({ R = "R", G = "G", B = "B", RB = "RB", GB = "GB", RGB = "RGB" }) do
            local s = scene("mine"); run(s, 0.2)
            put(s, 5, 5, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" }); put(s, 5, 3, "ORB", { outputs = { "S" } })
            for i = 1, #colors do put(s, ({ 4, 6, 5 })[i], ({ 3, 3, 2 })[i], "SOURCE", { color = colors:sub(i, i), dir = ({ "E", "W", "S" })[i] }) end
            run(s, 5); assert.equal(1, count("full_" .. name), colors)
            put(s, 2, 5, "SOURCE", { color = "G", dir = "E" }); put(s, 5, 4, "WALL", {}); run(s, 20); assert.equal(1, count("empty_" .. name), colors)
        end
        for name, spec in pairs(Sounds.SPECS) do                 -- nothing in it that isn't in the glass
            local colors = name:match("^full_(%a+)$") or name:match("^empty_(%a+)$")
            for _, l in ipairs(colors and spec or {}) do if l.kind == "tone" then
                local r = l.f / Sounds.ROOT
                while r >= 2 - 1e-9 do r = r / 2 end
                if r < 1 then r = r * 2 end
                local primary = math.abs(r - 1) < 1e-9 and "R" or math.abs(r - 1.25) < 1e-9 and "G" or math.abs(r - 1.5) < 1e-9 and "B"
                assert(primary and colors:find(primary), name)
            end end
        end
    end)

    it("follows the switch", function()
        local s = scene("mine")
        s:_button("home"); assert.equal("back", heard[1].name); assert.equal(Sounds.EVENTS.back[3], heard[1].volume)
        s:_togglePref("sound"); heard = {}
        s:_button("resume"); assert.equal(0, #heard)
        s:_togglePref("sound"); run(s, 1); s:_button("home"); assert.equal(1, #heard)
    end)

    it("never more at once than there may be, whatever happens, and no copy is kept", function()
        local s = scene("level:onebeam"); solve(s)
        local events = {}
        for name in pairs(Sounds.EVENTS) do events[#events + 1] = name end
        table.sort(events); math.randomseed(5)
        for _ = 1, 2000 do                           -- the sources themselves complain if it is too much
            run(s, 1 / 60)
            Sounds.play(events[math.random(#events)], "ORB")
        end
        assert(copies < 12, copies .. " copies"); run(s, 5); assert.equal(0, copies)
    end)

    it("quick taps are all heard: three hands at once, and then the oldest dies away for the next", function()
        local s = scene("mine"); put(s, 5, 5, "ORB", { outputs = { "N" } }); s:_select(5, 5); run(s, 0.2); heard = {}
        for i, id in ipairs({ "out_E", "out_S", "out_E", "out_S" }) do s:_handle(id); assert.equal(i, #heard); if i < 4 then run(s, 0.07) end end
        put(s, 8, 8, "SOURCE", { color = "R", dir = "E" }); s:_select(8, 8); run(s, 1); heard = {}
        local real = LENGTH.light; LENGTH.light = 0.5
        for i, c in ipairs({ "G", "B", "R", "G" }) do s:_handle("color_" .. c); assert.equal(i, #heard); if i < 4 then run(s, 0.07) end end
        assert.equal(0, heard[1].source.volume); assert.is_true(heard[1].source:isPlaying())      -- silent first, and stopped after that
        for i = 2, 4 do assert(heard[i].source.volume > 0 and heard[i].source:isPlaying()) end
        run(s, 0.05); assert.is_false(heard[1].source.gone ~= true and heard[1].source:isPlaying())
        LENGTH.light = real
        -- A lesser one doesn't take the place of any of them
        run(s, 1); heard = {}; for _, e in ipairs({ "drop", "delete", "rotate", "snap" }) do Sounds.play(e, "ORB") end
        assert.equal(3, #heard)
    end)

    it("a hint takes no hand's place, and gives way to the sandbox opening", function()
        local s = scene("mine"); run(s, 0.2)
        LENGTH.hint = 0.5
        for _, e in ipairs({ "drop", "delete", "rotate" }) do Sounds.play(e, "ORB") end
        assert.is_true(Sounds.play("hint")); for i = 1, 3 do assert(heard[i].source.volume > 0) end
        assert.is_true(Sounds.play("unlock")); assert.equal(0, heard[4].source.volume)
        now = now + 0.5; Sounds.update(0.5); assert.is_false(Sounds.play("hint"))
        LENGTH.hint = nil
    end)

    it("what lights up while a piece is turned or adjusted is heard once it is let go of, and once only", function()
        for _, how in ipairs({ "turn", "adjust" }) do
            local s = scene("level:first"); run(s, 0.2)
            local busy = s._updateTurn; s._updateTurn, s._updateDrag = function() end, function() end
            s.view[how] = {}; local p = Levels.read(s.level).solution[1]
            s.grid:place(p.x, p.y, { type = p.type, config = p.config }); s:_edited()
            run(s, 0.5); assert.same({}, notes()); assert.is_nil(s.view.won); assert(next(s.view.beams), "but it is seen")
            s.view[how] = nil; run(s, 0.1); assert.same({ 1 }, notes()); run(s, 0.2); assert.same({ 1 }, notes())
            -- And what was lit all along, or went out again, is no news
            s.view[how] = {}; s.goals.solved = true; s.view.won = nil; s.grid:remove(p.x, p.y); s:_edited(); run(s, 0.2)
            s.grid:place(p.x, p.y, { type = p.type, config = p.config }); s:_edited(); run(s, 0.2); s.view[how] = nil; run(s, 0.2)
            assert.same({ 1 }, notes()); s._updateTurn, s._updateDrag = nil, nil; assert(busy)
        end
    end)

    it("a part of a ring is heard when it fills, and light that fills none is not", function()
        scene("mine"); Sounds.board()
        local red, green = { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 }
        local ring, blink = { order = { red, green }, target = red }, { flashes = 3, target = green }
        local goals = { rings = { ring, blink }, on = {}, marks = {} }
        Sounds.edited(); Sounds.forward()
        local function step(on, setting) now = now + 1; Sounds.update(1); goals.on[ring], goals.on[blink] = on, on; return Sounds.observe({ cells = {} }, goals, true, setting) end
        local function mark(r, target) local m = goals.marks[r] or { n = 0 }; goals.marks[r] = m; m.n, m.target = m.n + 1, target end
        step(false); assert.is_nil(step(true)); step(false); assert.is_nil(step(true)); assert.equal(0, #notes())          -- only bright
        mark(ring, red); assert.equal("mark", step(true)); assert.same({ 1 }, notes()); assert(math.abs(heard[1].volume - 0.8 * 0.42) < 1e-9)
        mark(ring, green); assert.equal("mark", step(true, true)); assert.same({ 1, 1.25 }, notes())                           -- at once, with the hand still on it
        assert.is_nil(step(true)); step(false); assert.equal(2, #notes())
        mark(blink, green); assert.is_nil(step(true)); assert.equal(3, #notes())                                               -- a machine's own is only heard
        mark(blink, green); mark(ring, red); step(true); assert.equal(5, #notes())                                             -- both at once, a chord
    end)

    it("every counted flash and color of a real machine is one attack, on the step in which its part fills, and nothing else is", function()
        for _, id in ipairs({ "heartbeat", "blink", "faster", "round", "onebeam" }) do
            local s = scene("level:" .. id); run(s, 0.2); s.goals.hold = 1e9
            local Haptics = require "game.haptics"; local play, felt = Haptics.play, {}
            Haptics.play = function(name) felt[#felt + 1] = name end
            solve(s)
            local parts, attacks, wrong, before, full = 0, 0, 0, {}, false
            for ring, m in pairs(s.goals.marks) do before[ring] = m.n end          -- of the board as it came
            local function follow(seconds)
                for _ = 1, seconds * 60 do
                    local n, new = #heard, 0
                    run(s, 1 / 60)
                    for ring, m in pairs(s.goals.marks) do if m.n ~= (before[ring] or 0) then new, before[ring] = new + 1, m.n end end
                    local blooms = 0
                    for i = n + 1, #heard do if heard[i].name == "bloom" then blooms = blooms + 1 end end
                    parts, attacks = parts + new, attacks + (blooms > 0 and 1 or 0)
                    local steady; for _, name in ipairs(felt) do steady = steady or name == "ring" end; felt = {}
                    if blooms > 0 and new == 0 and not steady and not full then wrong = wrong + 1 end
                    for ring in pairs(s.goals.marks) do full = full or ring.flashes and s.goals:count(ring) >= ring.flashes end          -- it lights up again, and is heard
                    if new > 0 and blooms == 0 then wrong = wrong + 1 end
                end
            end
            follow(12)
            Haptics.play = play
            assert(parts >= 2 and attacks >= 2, id .. " counted " .. parts); assert.equal(0, wrong, id)
        end
    end)

    it("a ring that a machine lights again and again is one arrival, and for the hand no more than that; the ear has a few more, softer and softer", function()
        local s = scene("mine"); s.level = nil; run(s, 0.2)
        local Haptics = require "game.haptics"; local play, felt = Haptics.play, 0
        local ring = { target = { r = 1, g = 0, b = 0 } }; local two = { target = { r = 0, g = 1, b = 0 } }
        local goals = { rings = { ring, two }, on = { [ring] = false, [two] = false } }
        Haptics.play = play; Sounds.board(); Sounds.observe(s.grid, goals, true); Sounds.edited(); Sounds.forward()
        for i = 1, 60 do
            now = now + 1; Sounds.update(1); goals.on[ring] = i % 2 == 1; goals.on[two] = i > 20 or i == 1
            if Sounds.observe(s.grid, goals, true) == "ring" then felt = felt + 1 end
        end
        assert.equal(1, felt); assert.equal(1.25, heard[2].pitch); assert.equal(1, heard[1].pitch)          -- both came at the same time
        assert(#heard >= 5 and #heard <= 8, #heard .. " times"); assert(math.abs(heard[#heard - 1].volume - 0.8 * 0.42 * 0.2) < 1e-9); assert(heard[1].volume > 1.8 * heard[3].volume)
        Sounds.edited(); goals.on[ring] = false; Sounds.observe(s.grid, goals, true); goals.on[ring] = true
        now = now + 1; Sounds.update(1); assert.equal("ring", Sounds.observe(s.grid, goals, true))
    end)

    it("the hand gets the piece and then the light once, and nothing more from a board that goes on by itself", function()
        local Haptics, system, timer, felt = require "game.haptics", love.system, love.timer, {}
        local zero = now; love.timer = { getTime = function() return now - zero end }          -- the hand remembers it, also for other specs
        love.system = { playHaptic = function(style) felt[#felt + 1] = style end, prepareHaptics = function() end, stopHaptics = function() end }
        local pattern = Haptics._pattern; Haptics._pattern = function(name) felt[#felt + 1] = name; return true end
        local function names() local out = table.concat(felt, " "); felt = {}; return out end
        local ok, err = pcall(function()
            for _, x in ipairs({ 4, 3 }) do                  -- the right square, and the one beside it
                local s = scene("level:first"); run(s, 0.2); names()
                local r = s.view.layout.tray[1]; local x0, y0 = r.x + r.w / 2, r.y + r.h / 2; local x1, y1 = s.cam:cellCentre(x, 6)
                s:touchpressed(1, x0, y0); s:touchmoved(1, x0, y0 - 30); run(s, 0.3); names()
                s:touchmoved(1, x1, y1 + 44); run(s, 0.3); names(); s:touchreleased(1, x1, y1 + 44); run(s, 0.3)
                assert.equal(x == 4 and "seat_mirror ring" or "seat_mirror", names())
            end
            -- Three rings at once are one arrival
            local s = scene("level:rainbow"); run(s, 0.2); s.goals.hold = 1e9; names(); solve(s); run(s, 0.3); assert.equal("ring", names()); assert.same({ 1, 1.25, 1.5 }, notes())
            -- And whatever a rhythm does for a minute isn't the hand's
            for _, id in ipairs({ "round", "stairs" }) do
                s = scene("level:" .. id); run(s, 0.2); s.goals.hold = 1e9; solve(s); run(s, 0.5); names(); run(s, 60); assert.equal("", names(), id)
            end
        end)
        love.system, love.timer, Haptics._pattern = system, timer, pattern; Haptics.cancel(); assert(ok, err)
    end)

    it("a tap that slips is heard once: as a pick-up, and as what it changes", function()
        local s = scene("mine"); put(s, 5, 5, "MIRROR", { orient = "NW" }); run(s, 0.5); heard = {}
        local felt, Haptics = {}, require "game.haptics"
        local real = Haptics.play; Haptics.play = function(name) if name ~= "snap" then felt[#felt + 1] = name end end
        local function slip(x, y)
            run(s, 0.5); heard, felt = {}, {}
            s:touchpressed(1, x, y); s:touchmoved(1, x, y - 10); run(s, 1 / 60); s:touchreleased(1, x, y - 10)
            local out = {}; for i, h in ipairs(heard) do out[i] = h.name end
            return table.concat(out, " "), table.concat(felt, " ")
        end
        local x, y = s.cam:cellCentre(5, 5)
        local r; for _, t in ipairs(s.view.layout.tray) do if t.type == "ORB" then r = t end end
        local a, b = slip(x, y); assert.equal(5, s.view.selected.x); assert.equal("mirror_up pawl", a); assert.equal("lift", b); assert.equal("NE", s.grid:get(5, 5).config.orient)
        a, b = slip(r.x + r.w / 2, r.y + r.h / 2); assert.equal("glass_up", a); assert.equal("lift", b); assert.equal("ORB", s.view.armed)
        s:tap("tray", { type = "ORB" }, 0, 0); assert.equal(2, #heard)                    -- the next one is heard again
        Haptics.play = real
    end)

    it("every take of every cue begins and ends in silence, is as loud as it should be, and hand cues are short", function()
        for name, spec in pairs(Sounds.SPECS) do
            local long = name == "unlock" or name:match("^home") or name:match("^hall") or name == "charge" or name == "press"          -- those two are let go of early
            for take = 1, Sounds.TAKES[name] or 1 do
                local x, top = samples(spec, take), 0
                for i = 1, x.n do top = math.max(top, math.abs(x[i])) end       -- not a number would fail, too
                assert(math.abs(x[1]) < 1e-9 and x[x.n] == 0, name .. " clicks")
                assert(math.abs(top - Sounds.PEAK) < 1e-6, name .. " peaks at " .. top)
                assert(x.n / x.rate <= (long and 3 or 0.62), name .. " takes " .. x.n / x.rate)
                -- No tail cut off: the last tenth is next to nothing
                for i = math.floor(x.n * 0.9), x.n do assert(math.abs(x[i]) < Sounds.PEAK / 50, name .. " is cut off") end
            end
        end
    end)

    it("a reset is lower than the bin and than a no, goes on for longer, and stops when the hand has it stop", function()
        local function look(name)
            local x, n, power, loud, at = samples(Sounds.SPECS[name], 1), 0, 0, 0, 0
            for i = 2, x.n do n, power = n + (x[i] - x[i - 1]) ^ 2, power + x[i] ^ 2 end          -- how fast it moves for its size: how high it is
            local w = math.floor(x.rate / 100)
            for i = 1, x.n - w, w do local e = 0; for k = i, i + w do e = e + x[k] ^ 2 end; if e > loud then loud, at = e, i / x.rate end end
            return math.sqrt(n / power) * x.rate / (2 * math.pi), x.n / x.rate, at
        end
        local low, long, at = look("reset")
        for _, name in ipairs({ "gone", "felt" }) do local f, t = look(name); assert(low < 0.85 * f and long > 1.4 * t, name .. " " .. f .. " " .. low) end
        assert(math.abs(at - 0.070) <= 0.011, "it stops at " .. at)
    end)

    it("makes the same sound every time, and takes that differ", function()
        for name, takes in pairs(Sounds.TAKES) do
            local a, b, other = samples(Sounds.SPECS[name], 1), samples(Sounds.SPECS[name], 1), samples(Sounds.SPECS[name], takes)
            local differs = 0
            for i = 1, math.min(a.n, other.n) do
                assert(a[i] == b[i], name .. " isn't always the same"); differs = math.max(differs, math.abs(a[i] - other[i]))
            end
            assert(differs > Sounds.PEAK * 0.05, name .. " sounds stamped")
        end
    end)

    it("plays even 24 white events in 1.3 seconds, with room for hands and the next level", function()
        local s = scene("mine")
        local kinds = { "mirror", "orb", "prism", "mix", "ring", "boost", "cross", "block" }
        local ring = { target = { r = 1, g = 1, b = 1 } }
        local goals = { rings = { ring }, on = {} }
        Sounds.observe(s.grid, goals, false)
        for i = 1, 24 do
            run(s, 3/60)
            goals.on[ring] = i == 18 or i == 24
            if i == 24 then Sounds.edited() end
            Sounds.observe(s.grid, goals, true)
            local kind = i == 24 and "home" or kinds[(i-1) % #kinds + 1]
            local n = #heard
            assert(Sounds.perform({ kind = kind, color = {1,1,1}, strength = 1, ways = 2, index = i, chapter = true }))
            assert.equal(n + 3, #heard)
        end
        for _, e in ipairs({ "drop", "next_down", "next", "unlock" }) do assert(Sounds.play(e)) end
        assert.equal(1, count("hallBass")); assert.equal(2, count("hall"))
        assert.equal(MOST - Sounds.MAX_AT_ONCE.work, sounding)          -- a machine is silent meanwhile
        run(s, 3); assert.equal(0, copies)
    end)

    it("what light plays is in tune", function()
        for _, name in ipairs({ "light", "light_up", "bloom", "full_R", "full_RGB", "empty_G", "empty_RB", "hint", "unlock",
                "spark", "edge", "returnEdge", "bowl", "braid", "comb", "coil", "stop", "pass", "rim", "home", "homeBass", "hall", "hallBass" }) do
            for _, l in ipairs(Sounds.SPECS[name]) do
                for _, f in ipairs(l.kind == "tone" and { l.f } or l.notes or {}) do
                    local r = f / Sounds.ROOT
                    while r >= 2 - 1e-9 do r = r / 2 end
                    if r < 1 then r = r * 2 end
                    local inChord = math.abs(r - 1) < 1e-9 or math.abs(r - 1.25) < 1e-9 or math.abs(r - 1.5) < 1e-9
                    assert(inChord, name .. " has " .. f)
                end
            end
        end
        -- And it comes out at the pitch that is asked for
        local x = samples(Sounds.SPECS.bloom, 1)
        local function much(f)
            local c, s, w = 0, 0, 2 * math.pi * f / x.rate
            for i = 1, x.n do c, s = c + x[i] * math.cos(w * i), s + x[i] * math.sin(w * i) end
            return c * c + s * s
        end
        assert(much(Sounds.ROOT) > 4 * much(Sounds.ROOT * 0.985) and much(Sounds.ROOT) > 4 * much(Sounds.ROOT * 1.015), "bloom is out of tune")
    end)

    it("ticks are played and not stamped, but a note keeps its pitch and a source sings its color", function()
        scene("mine")
        local before
        for _ = 1, 12 do
            now = now + 1; Sounds.update(1); Sounds.play("rotate")
            local h = heard[#heard]
            assert(not before or before.take ~= h.take and before.volume ~= h.volume, "twice the same")
            assert(math.abs(h.pitch - 1) < 0.01); before = h
        end
        for _, e in ipairs({ { "color", "G" }, { "drop", "SOURCE", { color = "G" } }, { "lift", "SOURCE", { color = "G" } } }) do
            for _ = 1, 8 do now = now + 1; Sounds.update(1); Sounds.play(unpack(e)); assert.equal(1.25, heard[#heard].pitch) end
        end
        now = now + 1; Sounds.update(1); Sounds.play("snap", "SOURCE", { color = "B" }); assert.equal(3, heard[#heard].pitch)
    end)

    it("off the board sounds different from out of the tray, and the tray answers a tap", function()
        local s = scene("mine"); put(s, 5, 5, "MIRROR", { orient = "NW" }); run(s, 0.2); heard = {}
        local x, y = s.cam:cellCentre(5, 5)
        s:touchpressed(1, x, y); for i = 1, 20 do s:touchmoved(1, x + i * 4, y); run(s, 1 / 60) end
        s:touchreleased(1, x + 80, y)
        assert.equal("mirror_up", heard[1].name)
        for i = 2, #heard do assert.equal("mirror", heard[i].name) end
        run(s, 0.5); heard = {}
        s:tap("tray", { type = "BOOSTER" }, 0, 0); run(s, 0.3); s:tap("tray", { type = "BOOSTER" }, 0, 0)
        assert.equal("steel", heard[1].name); assert.equal("touch", heard[2].name)
    end)

    it("screens open and go back, and switches go on and off", function()
        local s = scene("mine")
        s:_button("home"); run(s, 0.5); s:_button("settings"); run(s, 0.5)
        s:_button("toggle_calm"); run(s, 0.5); s:_button("toggle_calm"); run(s, 0.5)
        s:_button("toggle_sound"); run(s, 0.5); s:_button("toggle_sound")
        local names = {}; for i, h in ipairs(heard) do names[i] = h.name end
        assert.same({ "back", "enter", "off", "on", "on" }, names)          -- the first is for motion, which was on
    end)

    it("the glass that asks opens with a touch, and Cancel goes back", function()
        local s = scene("mine"); put(s, 5, 5, "MIRROR", { orient = "NW" }); run(s, 0.5); heard = {}
        s:_button("reset"); run(s, 0.5); s:_button("cancel"); run(s, 0.5)
        assert.equal("touch", heard[1].name); assert.equal("back", heard[2].name); assert.equal(2, #heard)
        s:_button("reset"); run(s, 0.5); s:_button("reset_yes"); assert.equal("reset", heard[4].name)
        s = scene("level:first"); s:_goto("title"); run(s, 0.5); heard = {}; s:_button("resume"); assert.equal(1, #heard); assert.equal("enter", heard[1].name)
    end)

    it("plays a board's voices on the given frame, at its pitches and strengths", function()
        local s = scene("mine")
        local red = { 1, 0, 0 }
        local voices = { light = "spark", mirror = "edge", orb = "bowl", mix = "braid", prism = "comb",
                         boost = "coil", block = "stop", cross = "pass", ring = "rim", home = "homeBass" }
        for kind, cue in pairs(voices) do
            local e = { kind = kind, color = red, index = 1, strength = 1, ways = 1 }
            assert(Sounds.perform(e)); assert.equal(cue, heard[#heard].name)
            assert.equal(now, heard[#heard].t); assert.equal(1, heard[#heard].pitch)
            assert.is_false(Sounds.perform(e))       -- one unison
            local loud = heard[#heard].volume
            run(s, .1); e.strength = .1
            assert(Sounds.perform(e)); assert(heard[#heard].volume < loud)
        end
        run(s, 2)
        assert(Sounds.perform({ kind = "mirror", index = 2, color = { 0, 1, 0 }, strength = 1 }))
        assert.equal("returnEdge", heard[#heard].name); assert.equal(1.25, heard[#heard].pitch)
        assert(Sounds.perform({ kind = "orb", ways = 2, color = { 0, 0, 1 }, strength = 1 }))
        assert.equal(3, heard[#heard].pitch)
        assert(Sounds.perform({ kind = "home", color = { 0, .5, 1 }, strength = 1 }))
        local a, b = heard[#heard-1], heard[#heard]
        assert.equal("homeBass", a.name); assert.equal("home", b.name)
        assert.equal(1.25, a.pitch); assert.equal(1.5, b.pitch); assert.equal(2*a.volume, b.volume)
        Sounds.setVolume(0)
        assert.is_false(Sounds.perform({ kind = "home", color = red, strength = 1, chapter = true }))
        Sounds.setVolume(1)
    end)

    it("a flash that counts is its note, and the rest is glass", function()
        local s = scene("level:heartbeat"); run(s, 0.2); solve(s); run(s, 0.5); heard = {}
        s._win = function() end                          -- nobody looks up, it just runs on
        run(s, 20); assert(#notes() >= 6)
        for _, h in ipairs(heard) do assert(h.name == "bloom" or h.name:match("^full_") or h.name:match("^empty_") or h.name == "held" or h.name:match("^soak_") or h.name:match("^clear_"), h.name) end
    end)

    it("glass that runs out says so once", function()
        local s = scene("mine")
        put(s, 5, 5, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" })
        put(s, 5, 3, "SOURCE", { color = "R", dir = "S" }); run(s, 10)
        assert.equal(0, count("empty_R"))
        put(s, 2, 5, "SOURCE", { color = "G", dir = "E" }); s:_delete(5, 3); run(s, 20)
        assert.equal(1, count("empty_R"))
    end)
end)

package.loaded["game.renderer"], package.loaded["game.scene"] = saved.renderer, saved.scene
package.loaded["game.sounds"] = saved.sounds
love.audio, love.sound = saved.audio, saved.sound

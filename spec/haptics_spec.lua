-- What the finger feels: stands in for the love.system of our own LÖVE

local Haptics = require "game.haptics"
local Sounds  = require "game.sounds"

describe("Haptics", function()
    local felt, clock, system, timer
    before_each(function()
        felt, clock = {}, (clock or 0) + 1000
        system, timer = love.system, love.timer
        love.timer = { getTime = function() return clock end }
        love.system = {
            hasHaptics = function() return true end,
            prepareHaptics = function() felt[#felt + 1] = "prepare" end,
            stopHaptics = function() felt[#felt + 1] = "stop" end,
            playHaptic = function(style, strength)
                assert(({ light = 1, medium = 1, heavy = 1, soft = 1, rigid = 1, selection = 1 })[style], "no such style: " .. tostring(style))
                assert(strength > 0 and strength <= 1)
                felt[#felt + 1] = style
            end,
            newHaptic = function(pattern)
                for _, e in ipairs(pattern) do
                    assert(e.type == "transient" or e.type == "continuous" and e.duration > 0)
                    assert(e.time >= 0 and e.intensity > 0 and e.intensity <= 1 and e.sharpness >= 0 and e.sharpness <= 1)
                end
                for _, curve in ipairs(pattern.curves or {}) do
                    for i, p in ipairs(curve) do assert(#p == 2 and (i == 1 or p[1] > curve[i - 1][1])) end
                end
                return { play = function() felt[#felt + 1] = pattern end }
            end,
        }
        Haptics.setOn(true)
    end)
    local function after(fn) return function() local ok, err = pcall(fn); love.system, love.timer = system, timer; Haptics.setOn(true); assert(ok, err) end end

    it("every event can be felt, and is a sound as well", after(function()
        for name in pairs(Haptics.EVENTS) do
            for _, kind in ipairs({ "MIRROR", "ORB", "PRISM", "BOOSTER", "WALL", "SOURCE" }) do
                clock = clock + 10
                assert(Haptics.play(name, kind), name)
            end
            assert(name == "ring" or Sounds.EVENTS[name], name .. " is no sound")
        end
        for name, pattern in pairs(Haptics.PATTERNS) do assert(#pattern > 1, name) end
    end))

    it("each material feels different where that matters", after(function()
        Haptics.play("drop", "MIRROR"); clock = clock + 1
        Haptics.play("drop", "ORB"); clock = clock + 1
        Haptics.play("drop", "WALL"); clock = clock + 1
        Haptics.play("drop", "WALL", { look = "steel" })
        assert.same({ "rigid", "light", "light", "medium" }, felt)
    end))

    it("buttons, and what the game doesn't know, are not felt", after(function()
        for _, name in ipairs({ "button", "enter", "back", "hint", "full", "nonsense" }) do assert(not Haptics.play(name)) end
        assert.equal(0, #felt)
    end))

    it("never becomes a buzz: repeats have to wait, and squares stay quiet around a pick-up", after(function()
        assert(Haptics.play("ratchet")); assert(not Haptics.play("ratchet"))
        clock = clock + 0.04; assert(Haptics.play("ratchet"))
        Haptics.play("pickup", "ORB"); clock = clock + 0.06; assert(not Haptics.play("snap"))
        clock = clock + 0.06; assert(Haptics.play("snap"))
    end))

    it("plays the score of a solved board: quiet taps in its rhythm, never a buzz, and strongest at the end", after(function()
        local strengths, real = {}, love.system.playHaptic
        love.system.playHaptic = function(style, strength) strengths[#strengths + 1] = strength; return real(style, strength) end
        local function e(kind, more) local out = { kind = kind, strength = 1, index = 1, count = 1 }; for k, v in pairs(more or {}) do out[k] = v end return out end
        for _, kind in ipairs({ "light", "mirror", "orb", "mix", "prism", "boost", "block", "ring" }) do clock = clock + 0.2; assert(Haptics.perform(e(kind)), kind) end
        clock = clock + 0.2; assert(not Haptics.perform(e("cross")), "that is only seen")
        clock = clock + 0.2; assert(Haptics.perform(e("ring", { index = 1, count = 3 }))); local first = strengths[#strengths]
        clock = clock + 0.03; assert(not Haptics.perform(e("mirror")), "too close")
        clock = clock + 0.2; assert(Haptics.perform(e("ring", { index = 3, count = 3 }))); assert(strengths[#strengths] > first)
        clock = clock + 0.01; assert(Haptics.perform(e("home"))); assert.equal(Haptics.PATTERNS.home, felt[#felt])          -- that one always
        clock = clock + 1; assert(Haptics.perform(e("home", { chapter = true }))); assert.equal(Haptics.PATTERNS.chapter, felt[#felt])
        for _, name in ipairs({ "home", "chapter" }) do assert.equal(1, Haptics.PATTERNS[name][1].intensity) end
        for _, s in ipairs(strengths) do assert(s < 0.85, "nothing before it is as strong") end
        Haptics.setOn(false); clock = clock + 1; local n = #felt; assert(not Haptics.perform(e("ring")) and not Haptics.perform(e("home"))); assert.equal(n, #felt)
        Haptics.setOn(true); love.system.playHaptic = function() error("the motor is gone") end; assert(not Haptics.perform(e("ring")))
        love.system = {}; assert(not Haptics.perform(e("home")))
    end))

    it("switched off nothing is felt, and what plays stops", after(function()
        Haptics.setOn(false); assert.same({ "stop" }, felt)
        Haptics.prepare(); assert(not Haptics.play("drop", "ORB")); assert.equal(1, #felt)
    end))

    it("has a switch in the settings, only where there are any", after(function()
        local Layout = require "game.layout"
        local function switches()
            local ids
            for _, size in ipairs({ { 320, 568 }, { 375, 667 }, { 390, 766 }, { 430, 850 } }) do
                local L = Layout.compute(size[1], size[2], 16, 20)
                ids = {}
                for _, r in ipairs(L.toggles) do
                    ids[#ids + 1] = r.id
                    assert(r.h >= 44 and r.y >= L.back.y + L.back.h and r.y + r.h <= size[2], r.id .. " at width " .. size[1])
                end
            end
            return table.concat(ids, " ")
        end
        assert(switches():find("toggle_haptics"))
        love.system = {}; assert(not switches():find("toggle_haptics"))
    end))

    it("when the app loses focus it stops, and an error in it stops nothing", after(function()
        Haptics.stop(); assert.same({ "stop" }, felt)
        local broken = function() error("the motor is gone") end
        local make, hold = love.system.newHaptic, love.system.playHaptic
        for name in pairs(love.system) do love.system[name] = broken end
        Haptics.stop(); Haptics.prepare(); Haptics.setOn(false); Haptics.setOn(true); assert(not Haptics.available())
        for name in pairs(Haptics.EVENTS) do Haptics.play(name, "ORB") end; clock = clock + 10; assert(Haptics.play("drop", "ORB") == false)
        -- Made, but it can't be played: a new one the next time
        clock = clock + 10; Haptics.PATTERNS.broken, Haptics.EVENTS.broken = {}, { "broken", 1, 0 }
        love.system.newHaptic = function() return { play = broken } end; assert(Haptics.play("broken") == false)
        clock = clock + 10; love.system.newHaptic, love.system.playHaptic = make, hold; assert(Haptics.play("broken") and Haptics.play("drop", "ORB"))
        Haptics.PATTERNS.broken, Haptics.EVENTS.broken = nil, nil
        local CF, Save, Haptic = require "game.scene", require "game.save", Haptics.stop
        local n, flush = 0, Save.flush
        Haptics.stop, Save.flush = function() n = n + 1 end, function() end
        local s = setmetatable({ gestures = { cancel = function() end }, view = {}, _flush = function() end }, { __index = CF }); s:focus(true); s:focus(false)
        Haptics.stop, Save.flush = Haptic, flush; assert.equal(1, n)
    end))

    it("does nothing where LÖVE has no haptics", after(function()
        love.system = {}
        assert(not Haptics.available() and not Haptics.play("drop", "ORB")); Haptics.prepare(); Haptics.setOn(false)
        love.system = nil
        assert(not Haptics.available() and not Haptics.play("solved")); Haptics.setOn(true)
    end))
end)

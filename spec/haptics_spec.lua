-- What the finger feels: stands in for the love.system of our own LÖVE

local Haptics = require "game.haptics"
local Sounds  = require "game.sounds"

describe("Haptics", function()
    local felt, clock, system, timer, dead
    before_each(function()
        felt, clock, dead = {}, (clock or 0) + 1000, false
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
                return { play = function() assert(not dead); felt[#felt + 1] = pattern end, stop = function() assert(not dead); felt[#felt + 1] = "stopped" end }
            end,
        }
        Haptics.setOn(true)
    end)
    local function after(fn) return function() local ok, err = pcall(fn); love.system, love.timer = system, timer; Haptics.setOn(true); assert(ok, err) end end

    -- The name of the last one felt
    local function last()
        for name, p in pairs(Haptics.PATTERNS) do if p == felt[#felt] then return name end end
        return felt[#felt]
    end

    it("every event can be felt, and is a sound as well", after(function()
        -- What goes by another name there, or belongs to a ring
        local OTHER = { notch = true, pick = true, gone = true, seat = true, reset = true, ring = true, mark = true }
        for name in pairs(Haptics.EVENTS) do
            for _, kind in ipairs({ "MIRROR", "ORB", "PRISM", "BOOSTER", "WALL", "SOURCE" }) do
                clock = clock + 10; Haptics.edited()
                assert(Haptics.play(name, kind), name)
            end
            assert(OTHER[name] or Sounds.EVENTS[name], name .. " is no sound")
        end
        for _, name in ipairs({ "lift", "snap", "notch", "drop", "rotate", "open", "close", "flip", "color", "look", "reject", "gone", "seat", "reset", "ring", "mark", "pick", "next_down", "next" }) do
            assert(Haptics.EVENTS[name], name)
        end
    end))

    it("each material feels different where that matters", after(function()
        local function of(event, kind, config) clock = clock + 1; Haptics.play(event, kind, config); return last() end
        for kind, name in pairs({ MIRROR = "mirror", ORB = "bowl", PRISM = "cut", SOURCE = "light", WALL = "bowl", BOOSTER = "steel" }) do assert.equal("seat_" .. name, of("drop", kind)) end
        assert.equal("seat_steel", of("drop", "WALL", { look = "steel" })); assert.equal("look_steel", of("look", "WALL", { look = "steel" })); assert.equal("look_bowl", of("look", "WALL", {}))
        for kind, name in pairs({ MIRROR = "glass", ORB = "glass", PRISM = "glass", SOURCE = "light", WALL = "glass", BOOSTER = "steel" }) do assert.equal("lift_" .. name, of("lift", kind)) end
    end))

    it("a lift goes from soft to sharp and a landing from sharp to soft, and nothing before the end of a level is as strong as that", after(function()
        for name, p in pairs(Haptics.PATTERNS) do
            local most, first, final = 0, p[1], p[1]
            for _, e in ipairs(p) do
                most = math.max(most, e.intensity)
                if e.time < first.time then first = e end; if e.time >= final.time then final = e end
            end
            if name:match("^lift") then assert(first.type == "continuous" and final.type == "transient" and final.sharpness > first.sharpness, name) end
            if name:match("^seat") or name:match("^look") then assert(first.type == "transient" and most == first.intensity, name) end
            assert(name == "home" or name == "chapter" or most < 0.6, name)
            -- A body that nothing ends dies away
            if final.type == "continuous" then
                local c = p.curves[1]; assert.equal(0, c[#c][2]); assert(math.abs(c.time + c[#c][1] - final.time - final.duration) < 1e-9, name)
            end
        end
        for _, name in ipairs({ "snap", "notch", "mark" }) do assert.equal(1, #Haptics.PATTERNS[name]) end
    end))

    it("buttons, and what the game doesn't know, are not felt", after(function()
        for _, name in ipairs({ "button", "enter", "back", "hint", "full", "on", "off", "unlock", "tray", "select", "pickup", "nonsense" }) do assert(not Haptics.play(name), name) end
        assert.equal(0, #felt)
    end))

    it("never becomes a buzz: repeats have to wait, and squares stay quiet around a pick-up", after(function()
        assert(Haptics.play("notch")); assert(not Haptics.play("notch"))
        clock = clock + 0.05; assert(not Haptics.play("notch")); clock = clock + 0.01; assert(Haptics.play("notch"))
        Haptics.play("lift", "ORB"); clock = clock + 0.06; assert(not Haptics.play("snap"))
        clock = clock + 0.06; assert(Haptics.play("snap")); clock = clock + 0.09; assert(not Haptics.play("snap")); clock = clock + 0.01; assert(Haptics.play("snap"))
        clock = clock + 1; Haptics.play("rotate"); assert(not Haptics.play("notch"), "a quarter that has been felt")
    end))

    it("light answers a change once, soon, and not over the next one", after(function()
        assert(not Haptics.play("ring"), "nobody did anything")
        Haptics.edited(); Haptics.play("drop", "MIRROR"); assert(Haptics.play("ring"), "together with the landing"); assert.equal("ring", last())
        clock = clock + 0.2; assert(not Haptics.play("ring")); assert(not Haptics.play("mark"))                  -- three rings, one arrival
        for _ = 1, 60 do clock = clock + 1; assert(not Haptics.play("ring")) end                                    -- a machine that goes on by itself
        Haptics.edited(); clock = clock + 0.44; assert(Haptics.play("ring"))
        clock = clock + 1; Haptics.edited(); clock = clock + 0.46; assert(not Haptics.play("ring"), "too late")
        -- While a finger still turns it, it isn't over
        Haptics.edited(); for _ = 1, 20 do clock = clock + 0.1; Haptics.waiting() end; assert(Haptics.play("ring"))
        clock = clock + 1; Haptics.edited(); clock = clock + 0.5; Haptics.cancel(); Haptics.waiting(); assert(not Haptics.play("ring"))
        -- A part that fills for good is only felt if the piece hasn't just said it
        Haptics.edited(); Haptics.play("drop", "WALL"); assert(not Haptics.play("mark"))
        clock = clock + 1; Haptics.edited(); clock = clock + 0.2; assert(Haptics.play("mark"))
    end))

    it("another change, or leaving, ends what still answers the last one, and never what the hand does itself", after(function()
        Haptics.edited(); Haptics.play("ring"); clock = clock + 0.05; Haptics.edited(); assert.equal("stopped", felt[#felt])
        local n = #felt; clock = clock + 0.05; Haptics.edited(); assert.equal(n, #felt)
        Haptics.play("ring"); clock = clock + 0.3; n = #felt; Haptics.edited(); assert.equal(n, #felt, "that was over")
        clock = clock + 1; Haptics.play("reset"); n = #felt; Haptics.edited(); Haptics.cancel(); assert.equal(n, #felt)
        Haptics.perform({ kind = "home", strength = 1, index = 1, count = 1 }); clock = clock + 0.1; Haptics.cancel(); assert.equal("stopped", felt[#felt])
        -- One of any length, for whoever fills a glass
        Haptics.PATTERNS.fills = { { type = "continuous", time = 0, duration = 0.8, intensity = 0.3, sharpness = 0.2 } }
        assert(Haptics.respond("fills")); clock = clock + 0.7; Haptics.edited(); assert.equal("stopped", felt[#felt]); Haptics.PATTERNS.fills = nil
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
        for name in pairs(love.system) do love.system[name] = broken end; dead = true
        Haptics.stop(); Haptics.prepare(); Haptics.setOn(false); Haptics.setOn(true); assert(not Haptics.available())
        for name in pairs(Haptics.EVENTS) do Haptics.edited(); Haptics.play(name, "ORB") end; Haptics.respond("home"); clock = clock + 10; assert(Haptics.play("drop", "ORB") == false)
        -- Made, but it can't be played: a new one the next time
        clock = clock + 10; Haptics.PATTERNS.broken, Haptics.EVENTS.broken = {}, { "broken", 1, 0 }          -- as short as that
        love.system.newHaptic = function() return { play = broken } end; assert(Haptics.play("broken") == false)
        clock = clock + 10; love.system.newHaptic, love.system.playHaptic, dead = make, hold, false; assert(Haptics.play("broken") and Haptics.play("drop", "ORB"))
        Haptics.PATTERNS.broken, Haptics.EVENTS.broken = nil, nil
        local CF, Save, Haptic = require "game.scene", require "game.save", Haptics.stop
        local n, flush = 0, Save.flush
        Haptics.stop, Save.flush = function() n = n + 1 end, function() end
        local s = setmetatable({ gestures = { cancel = function() end }, view = {}, _flush = function() end }, { __index = CF }); s:focus(true); s:focus(false)
        Haptics.stop, Save.flush = Haptic, flush; assert.equal(1, n)
    end))

    it("does nothing where LÖVE has no haptics", after(function()
        love.system = {}
        assert(not Haptics.available() and not Haptics.play("drop", "ORB")); Haptics.prepare(); Haptics.edited(); assert(not Haptics.play("ring") and not Haptics.respond("home")); Haptics.setOn(false)
        love.system = nil
        assert(not Haptics.available() and not Haptics.play("solved")); Haptics.setOn(true)
    end))
end)

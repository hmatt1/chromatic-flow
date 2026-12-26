-- The game's own sounds: which notes, how many at once, and when they keep quiet.

local saved = {
    renderer = package.loaded["game.chromatic.renderer"], scene = package.loaded["game.scenes.chromatic_flow"],
    sounds = package.loaded["game.chromatic.sounds"], Settings = _G.Settings, Foley = _G.Foley,
    audio = love.audio, sound = love.sound, w = _G.windowWidth, h = _G.windowHeight,
}
package.loaded["game.chromatic.renderer"] = { update = function() end, draw = function() end }
package.loaded["game.scenes.chromatic_flow"], package.loaded["game.chromatic.sounds"] = nil, nil

local Sounds = require "game.chromatic.sounds"
local CF     = require "game.scenes.chromatic_flow"
local Levels = require "game.chromatic.level_book"
local Layout = require "game.chromatic.layout"

-- Sources that only take notes
local heard, sounding, settings = {}, 0, {}
local LENGTH = { bloom = 0.5, solved = 0.85 }
local now, names = 0, {}
local function newSource(name)
    local s = { name = name, till = 0, pitch = 1, volume = 1 }
    function s:isPlaying() return self.till > now end
    function s:setPitch(p) self.pitch = p end
    function s:setVolume(v) self.volume = v end
    function s:stop() self.till = 0 end
    function s:clone() return newSource(self.name) end
    function s:play()
        self.till = now + (LENGTH[self.name] or 0.12)
        heard[#heard + 1] = { name = self.name, pitch = self.pitch, volume = self.volume, source = self, t = now }
        local seen = {}
        sounding = 0
        for _, h in ipairs(heard) do
            if h.source:isPlaying() and not seen[h.source] then seen[h.source], sounding = true, sounding + 1 end
        end
        assert(sounding <= 8, "too much at once")
    end
    return s
end
love.sound = {}
love.audio = { newSource = function(spec) return newSource(names[spec]) end }
for name, spec in pairs(Sounds.SPECS) do names[spec] = name end
_G.Foley = { renderCompact = function(spec) return spec end, play = function() error("the plain sounds") end }

local function scene(open, more)
    now = now + 5                                    -- whatever was sounding has died away
    settings = { cf_open = open, cf_seen = "MIRROR,ORB,WALL,PRISM,SOURCE,BOOSTER,FLASH" }
    for k, v in pairs(more or {}) do settings[k] = v end
    _G.windowWidth, _G.windowHeight = 390, 766
    _G.Settings = { get = function(k) return settings[k] end, set = function(k, v) settings[k] = v end }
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

    it("a ring sings the note of its color, and solving comes after", function()
        local s = scene("level:first"); run(s, 0.2)
        assert.equal(0, #heard)
        solve(s); run(s, 0.3)
        assert.same({ 1 }, notes()); assert.equal(0, count("solved"))
        run(s, 1.5); assert.equal(1, count("solved")); assert.same({ 1 }, notes())
    end)

    it("mixes are chords, white is all three notes, and one color twice is one note", function()
        for id, want in pairs({ mix = { 1, 1.25 }, white = { 1, 1.25, 1.5 }, twice = { 1, 1.5 }, share = { 1 } }) do
            local s = scene("level:" .. id); run(s, 0.2); solve(s); run(s, 0.3)
            assert.same(want, notes())
        end
    end)

    it("a new ring is joined softly by those lit before, and an edit elsewhere repeats nothing", function()
        local s = scene("level:crossing"); run(s, 0.2)
        s:_place(4, 3, "MIRROR", { orient = "NE" }); run(s, 1)
        assert.same({ 1 }, notes())
        s:_place(6, 7, "MIRROR", { orient = "NW" }); run(s, 0.2)
        assert.same({ 1, 1, 1.5 }, notes())
        local red, blue
        for _, h in ipairs(heard) do if h.pitch == 1 then red = h.volume elseif h.pitch == 1.5 then blue = h.volume end end
        assert(red < blue * 0.5, "the old note should be softer")
        s = scene("level:crossing"); s:_place(4, 3, "MIRROR", { orient = "NE" }); run(s, 1)
        local n = #heard; s:_place(1, 1, "MIRROR", { orient = "NW" }); run(s, 1); assert.equal(n, #heard)
    end)

    it("a machine plays its rhythm, more and more softly, and then goes quiet", function()
        local s = scene("level:heartbeat"); run(s, 0.2); solve(s); run(s, 14)
        assert(#notes() >= 6, "should be heard"); s:_button("stay")
        s.view.won = nil; run(s, 60)
        local n = #heard; run(s, 30); assert.equal(n, #heard)
        for _, h in ipairs(heard) do if h.name == "bloom" then assert(h.volume <= 0.42, "too loud for a machine") end end
    end)

    it("says nothing about a board that was already so when it was opened, or while the card runs", function()
        local s = scene("level:first"); solve(s); run(s, 2)
        s:_open("level:first"); heard = {}; run(s, 3); assert.equal(0, #heard)
        s = scene("level:heartbeat", { cf_seen = "" }); heard = {}; run(s, 10); assert.equal(0, #heard)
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
            local from = drag(kind)
            for i = from + 1, #heard do assert.equal(cue, heard[i].name) end
            assert(#heard - from >= 3 and #heard - from <= 7, kind .. " made " .. #heard - from .. " sounds")
        end
    end)

    it("turning clicks once per quarter, opening and closing an Orb differ, and colors have their note", function()
        local s = scene("mine")
        put(s, 5, 5, "ORB", { outputs = { "N", "E" } }); s:_select(5, 5); run(s, 0.2); heard = {}
        s:_button("out_E"); run(s, 0.2); s:_button("out_S"); run(s, 0.2)
        assert.equal("close", heard[1].name); assert.equal("open", heard[2].name)
        put(s, 8, 8, "SOURCE", { color = "R", dir = "E" }); s:_select(8, 8); heard = {}
        for _, c in ipairs({ "G", "B", "R" }) do s:_button("color_" .. c); run(s, 0.2) end
        assert.same({ 1.25, 1.5, 1 }, { heard[1].pitch, heard[2].pitch, heard[3].pitch })
        heard = {}; for _ = 1, 4 do s:_rotate(8, 8); run(s, 0.1) end
        assert.equal(4, count("pawl"))
    end)

    it("a Boost that fills says so once", function()
        local s = scene("mine")
        put(s, 5, 5, "BOOSTER", { passFace = "W", exitFace = "E", feedFace = "N" })
        put(s, 5, 3, "SOURCE", { color = "R", dir = "S" }); run(s, 10)
        assert.equal(1, count("full"))
    end)

    it("follows the volume and the switch", function()
        local s = scene("mine", { sfxVolume = 0.25 })
        s:_button("home"); assert(math.abs(heard[1].volume / 0.25 - 0.34) < 0.02, "volume " .. heard[1].volume)
        s:_togglePref("sound"); heard = {}
        s:_button("open_mine"); assert.equal(0, #heard)
        s:_togglePref("sound"); run(s, 1); s:_button("home"); assert.equal(1, #heard)
    end)

    it("never more than eight at once, whatever happens", function()
        local s = scene("level:onebeam"); solve(s)
        local events = {}
        for name in pairs(Sounds.EVENTS) do events[#events + 1] = name end
        table.sort(events); math.randomseed(5)
        for _ = 1, 2000 do                           -- the sources themselves complain if it is too much
            run(s, 1 / 60)
            Sounds.play(events[math.random(#events)], "ORB")
        end
    end)
end)

package.loaded["game.chromatic.renderer"], package.loaded["game.scenes.chromatic_flow"] = saved.renderer, saved.scene
package.loaded["game.chromatic.sounds"] = saved.sounds
_G.Settings, _G.Foley, love.audio, love.sound = saved.Settings, saved.Foley, saved.audio, saved.sound
_G.windowWidth, _G.windowHeight = saved.w, saved.h
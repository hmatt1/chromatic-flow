-- The sounds of Chromatic Flow: "glass and current". Hands make percussion, light makes music.
--
-- Handling pieces gives short, dry sounds, each material its own: glass, mirror, steel. Light
-- arriving gives notes, and every color has one. Red, green and blue are the root, third and
-- fifth of one major chord, so mixes are intervals, white is the whole chord, and whatever a
-- player builds is in tune. A machine that flashes plays its rhythm for a while and then goes
-- quiet: nothing ever hums on just because it is there.
--
-- Rendered once by synth.lua, played here with limits on how many sound
-- at once, so dragging a piece about never becomes a racket.

local Synth = require "game.synth"

local Sounds = {}

Sounds.PEAK = 0.16                              -- loudest sample of every cue
local MAX_AT_ONCE = { hand = 3, note = 5, reward = 1 }      -- quick taps; a chord, and most of the one before
Sounds.MAX_AT_ONCE = MAX_AT_ONCE

-- ── What they are made of ────────────────────────────────────────────────────

local F = 349.228                               -- red. High enough for a phone's speaker
local A, C = F * 1.25, F * 1.5                  -- green and blue, tuned pure
Sounds.ROOT = F

-- Times in milliseconds. more: f2 and glide, or send and room, see synth.lua
local function with(layer, more)
    for k, v in pairs(more or {}) do layer[k] = (k == "glide" or k == "room") and v / 1000 or v end
    return layer
end
local function tone(f, attack, decay, peak, at, more)
    return with({ kind = "tone", f = f, a = attack / 1000, d = decay / 1000, peak = peak, at = (at or 0) / 1000 }, more)
end
local function noise(f, q, attack, decay, peak, seed, at, more)
    return with({ kind = "noise", f = f, q = q, a = attack / 1000, d = decay / 1000, peak = peak, seed = seed, at = (at or 0) / 1000 }, more)
end
local function grains(notes, n, step, decay, peak, seed, at)
    return { kind = "cluster", notes = notes, n = n, step = step / 1000, a = 0.003, d = decay / 1000, peak = peak, seed = seed, at = at / 1000 }
end
-- What light plays needs no more than this, and is made in half the time. In a room: only light
-- has one, hands are close and dry. A long one only where nothing has to follow soon
local function music(layers) layers.rate = 22050; return layers end
local function room(send, long) return { send = send, room = long } end

Sounds.SPECS = {
    -- Materials. The partials that aren't whole multiples are what makes them objects, not notes:
    -- 2.76, 5.40 and 8.93 are a bar's. The strike is over at once, and a little of it rings on.
    -- Mirror: a thin plate, and its edge finding the frame
    mirror = { tone(2 * F, 1, 80, 0.130), tone(2 * F * 1.004, 2, 190, 0.026), tone(F * 5.52, 0.7, 58, 0.056), tone(F * 10.8, 0.5, 26, 0.024), noise(3100, 2.2, 1, 13, 0.080, 17), noise(2300, 2.5, 1, 12, 0.060, 18, 17) },
    -- Thick and round
    glass  = { tone(F, 1.5, 118, 0.150), tone(F * 1.005, 3, 250, 0.034), tone(F * 2.76, 1, 88, 0.062), tone(F * 5.40, 0.7, 46, 0.026), tone(F * 8.93, 0.5, 20, 0.010), noise(1800, 1.6, 1, 14, 0.056, 13) },
    -- Heavy: it gives a little as it lands
    steel  = { tone(F * 1.14, 1, 82, 0.125, 0, { f2 = F, glide = 18 }), tone(F * 1.87, 1, 52, 0.066), tone(F * 3.41, 0.6, 28, 0.036), tone(F * 4.72, 0.5, 17, 0.018), noise(1150, 1.0, 1, 28, 0.150, 23), noise(620, 1.2, 1.5, 40, 0.110, 24) },
    -- No contact at all, only a note
    light  = { tone(2 * F, 5, 130, 0.140), tone(4 * F, 4, 60, 0.024, 3), tone(F * 5.98, 3, 46, 0.010) },
    -- A fingertip on glass
    touch  = { tone(2 * F, 1, 40, 0.115), tone(F * 5.52, 0.6, 18, 0.032), noise(2500, 1.6, 1, 11, 0.085, 19) },
    -- A tooth of a ratchet, and its small second contact
    pawl   = { tone(2 * F, 1, 42, 0.140), noise(1480, 1.7, 0.8, 19, 0.150, 31), noise(2350, 2.2, 0.8, 13, 0.115, 37, 9.5), tone(F * 3.74, 0.6, 22, 0.030, 9.5) },
    -- A steel cap coming off and seating on the other side
    flip   = { tone(C, 1, 52, 0.105), noise(1300, 1.3, 1, 22, 0.150, 41), tone(F * 1.10, 1, 92, 0.155, 33, { f2 = F, glide = 16 }), tone(F * 1.87, 1, 40, 0.048, 33), noise(1720, 1.7, 1, 17, 0.150, 43, 33) },
    open   = { noise(2100, 2, 1, 9, 0.060, 45), tone(C, 2, 62, 0.115), tone(2 * F, 3, 108, 0.130, 29), tone(F * 5.52, 1, 34, 0.012, 29) },
    close  = { tone(2 * F, 2, 58, 0.110), tone(C, 2, 84, 0.130, 29), noise(1500, 1.8, 1, 13, 0.085, 47, 29) },
    -- Something meeting a cushion: no, but kindly
    felt   = { tone(C, 3, 71, 0.090), tone(F, 4, 118, 0.140, 26), tone(2 * F, 3, 48, 0.026, 26), noise(880, 0.9, 2, 42, 0.095, 53, 0, { f2 = 520, glide = 40 }) },
    -- Falling away from the board into the dark
    gone   = { tone(2 * F, 2, 58, 0.090), tone(C, 3, 72, 0.090, 34), tone(F, 4, 125, 0.110, 70), noise(2600, 1.2, 8, 125, 0.110, 59, 0, { f2 = 700, glide = 110 }) },
    -- A switch snaps, up to the octave or down to the root
    on     = { noise(2650, 2.6, 0.8, 11, 0.160, 61), tone(2 * F, 2, 88, 0.130, 11), tone(4 * F, 2, 36, 0.020, 11) },
    off    = { noise(1750, 2.2, 0.8, 12, 0.150, 67), tone(F, 2, 84, 0.140, 11), tone(2 * F, 2, 34, 0.026, 11) },
    -- A screen comes and goes: a little air, and a fifth up or down
    enter  = { noise(750, 1.2, 28, 115, 0.075, 71, 0, { f2 = 2500, glide = 115 }), tone(F, 5, 88, 0.095), tone(C, 6, 135, 0.115, 50) },
    back   = { noise(2300, 1.2, 14, 120, 0.075, 73, 0, { f2 = 680, glide = 115 }), tone(C, 5, 80, 0.095), tone(F, 6, 135, 0.120, 50) },
    -- Light reaching a ring: the glass speaks for a moment and leaves the pure note. No longer than
    -- it was, or the notes after it would find no room
    bloom  = music { tone(F, 8, 480, 0.160, 0, room(0.24, 480)), tone(2 * F, 6, 235, 0.044, 0, room(0.20, 380)), tone(F * 2.76, 2, 78, 0.022), tone(4 * F, 9, 160, 0.012, 14), grains({ 4 * F, 8 * F }, 4, 48, 95, 0.010, 7, 45) },
    hint   = music { tone(A, 6, 205, 0.120, 0, room(0.22, 330)), tone(C, 7, 270, 0.130, 81, room(0.22, 330)), tone(2 * C, 4, 105, 0.028, 81), tone(C * 2.76, 2, 56, 0.012, 81) },
    -- The chord comes to rest on its root, and the octave opens above it
    solved = music { tone(C, 7, 306, 0.126, 0, room(0.26)), tone(A, 8, 401, 0.110, 76, room(0.26)), tone(F, 8, 700, 0.153, 156, room(0.30)), tone(2 * F, 11, 602, 0.083, 166, room(0.26)), tone(2 * C, 7, 332, 0.034, 194),
        tone(F * 2.76, 2, 110, 0.020, 156), grains({ 4 * F, 4 * A, 4 * C, 8 * F }, 7, 58, 150, 0.016, 11, 270) },
    -- The same, and then the whole chord once more, opening upwards: ten rings
    chapter = music { tone(C, 7, 300, 0.112), tone(A, 8, 360, 0.100, 76), tone(F, 8, 620, 0.132, 156, room(0.28)), tone(2 * F, 11, 420, 0.060, 166),
        tone(F, 14, 1150, 0.112, 560, room(0.30, 1300)), tone(A, 14, 1050, 0.074, 584, room(0.26, 1300)), tone(C, 14, 1000, 0.074, 608, room(0.26, 1300)),
        tone(2 * F, 10, 760, 0.066, 700, room(0.30, 1200)), tone(2 * A, 10, 640, 0.048, 800), tone(2 * C, 10, 620, 0.042, 900), tone(4 * F, 10, 620, 0.032, 1000),
        grains({ 4 * F, 4 * A, 4 * C, 8 * F, 8 * A }, 11, 62, 170, 0.015, 3, 1010) },
}

-- The glass of a Boost is full: the color it holds rises to the brim, up to its octave. And it runs out, the
-- same way down. A cue for every mix, full_R to full_RGB
local HELD = { R = { F }, G = { A }, B = { C }, RG = { F, A }, RB = { F, C }, GB = { A, C }, RGB = { F, A, C } }
for name, notes in pairs(HELD) do
    local full, empty = {}, {}
    local last, share = #notes, 1 / math.sqrt(#notes)
    for i, f in ipairs(notes) do
        full[i] = tone(f, 13, 212, 0.130 * share, (i - 1) * 14)
        empty[i] = tone(f, 18, 235, 0.122 * share, 82 - (last - i) * 14)
    end
    full[last + 1] = tone(2 * notes[1], 12, 190, 0.080, 46)
    full[last + 2] = noise(520, 1.1, 60, 90, 0.045, 97, 0, { f2 = 1500, glide = 110 })
    empty[last + 1] = tone(2 * notes[1], 14, 130, 0.076)
    empty[last + 2] = noise(1600, 1.1, 30, 190, 0.060, 101, 0, { f2 = 460, glide = 190 })
    Sounds.SPECS["full_" .. name], Sounds.SPECS["empty_" .. name] = music(full), music(empty)
end

-- Lifted off the board: the seat lets go with a small breath, then the material, cut shorter by the fingers
local MATERIALS = { "mirror", "glass", "steel", "light" }
for _, name in ipairs(MATERIALS) do
    local up = {}
    local breath = name ~= "light"
    for i, l in ipairs(Sounds.SPECS[name]) do
        if l.kind == "tone" then
            up[#up + 1] = with({ kind = "tone", f = l.f, f2 = l.f2, glide = l.glide, a = l.a + 0.004, d = l.d * 0.72, at = l.at + (breath and 0.018 or 0) }, { peak = l.peak * (i == 1 and 1 or 0.6) })
        end
    end
    if breath then up[#up + 1] = noise(900, 1.4, 13, 16, 0.110, 103, 0, { f2 = 2600, glide = 26 }) end
    Sounds.SPECS[name .. "_up"] = up
end

-- What hands do often is struck in several ways, so that it sounds played and not stamped
Sounds.TAKES = { mirror = 3, glass = 3, steel = 3, touch = 3, pawl = 4, mirror_up = 2, glass_up = 2, steel_up = 2 }

-- event = cue (false: by material), pitch, volume, seconds before it may sound again,
-- importance (a sound takes the place of a lesser one, or of the oldest like it), whether it varies a little
local EVENTS = {
    pickup   = { false,     1.50, 0.46, 0.065, 2, true },       -- out of the tray
    lift     = { false,     1.25, 0.46, 0.065, 2, true },       -- off the board
    snap     = { false,     2.00, 0.15, 0.095, 1, true },
    drop     = { false,     1.00, 0.77, 0.038, 4, true },
    tray     = { false,     1.50, 0.34, 0.060, 2, true },
    select   = { "touch",   1.00, 0.42, 0.060, 2, true },
    deselect = { "touch",   0.80, 0.27, 0.060, 2, true },
    rotate   = { "pawl",    1.00, 0.77, 0.035, 3, true },
    ratchet  = { "pawl",    1.25, 0.52, 0.055, 2, true },
    flip     = { "flip",    1.00, 0.74, 0.065, 3, true },
    open     = { "open",    1.00, 0.60, 0.055, 3, true },
    close    = { "close",   1.00, 0.60, 0.055, 3, true },
    color    = { "light",   1.00, 0.55, 0.055, 3, false },
    look     = { false,     1.00, 0.63, 0.080, 3, true },
    reject   = { "felt",    1.00, 0.53, 0.250, 3, false },
    delete   = { "gone",    1.00, 0.63, 0.100, 4, false },
    button   = { "touch",   1.25, 0.36, 0.065, 2, true },
    enter    = { "enter",   1.00, 0.24, 0.065, 3, false },
    back     = { "back",    1.00, 0.28, 0.065, 3, false },
    on       = { "on",      1.00, 0.28, 0.065, 3, false },
    off      = { "off",     1.00, 0.36, 0.065, 3, false },
    hint     = { "hint",    1.00, 0.57, 0.400, 4, false },
    full     = { "full",    1.00, 0.46, 1.200, 1, false },
    empty    = { "empty",   1.00, 0.38, 4.000, 1, false },       -- of several, the first
    solved   = { "solved",  1.00, 0.96, 1.000, 5, false },
    chapter  = { "chapter", 1.00, 0.96, 1.000, 5, false },
}
Sounds.EVENTS = EVENTS

local REWARD = { solved = true, chapter = true, hint = true }      -- light plays these, not the hands
local NOTE = { R = 1, G = 1.25, B = 1.5 }       -- a color's pitch
local VARY = { 1.00, 0.962, 0.986, 0.946, 0.994, 0.971, 0.953 }    -- how loud
local BEND = { 1.000, 1.006, 0.995, 1.003, 0.992 }                 -- and how high, but never a note: there pitch means color

local function material(kind, config)
    if kind == "SOURCE" then return "light"
    elseif kind == "MIRROR" then return "mirror"
    elseif kind == "BOOSTER" then return "steel"
    elseif kind == "WALL" then return config and config.look == "steel" and "steel" or "glass" end
    return "glass"
end

-- ── Playing ──────────────────────────────────────────────────────────────────

local bank, ready = {}, false                   -- cue = its takes, and .turn: the one that was heard last
local playing, last = {}, {}                    -- what sounds now; when each event last did
local ending = {}                               -- what another sound has taken the place of: silent, and stopped soon
local volume, clock, turn = 1, 0, 0

-- Renders everything, once. Without sound on this device the game just stays quiet.
function Sounds.init()
    if ready then return true end
    if not (love.audio and love.audio.newSource and love.sound) then return false end
    local made = {}
    for name, spec in pairs(Sounds.SPECS) do
        made[name] = { turn = 0 }
        for take = 1, Sounds.TAKES[name] or 1 do
            local ok, source = pcall(function() return love.audio.newSource(Synth.render(spec, Sounds.PEAK, take)) end)
            if not ok then
                print("no sound: " .. name .. ": " .. tostring(source))
                return false
            end
            made[name][take] = source
        end
    end
    bank, ready = made, true
    return true
end

-- A copy is only good for one time
local function over(p) if p.copy then p.source:release() end end
local function tidy(list)
    for i = #list, 1, -1 do
        if not list[i].source:isPlaying() then over(table.remove(list, i)) end
    end
end

function Sounds.stop()
    for _, list in ipairs({ playing, ending }) do
        for i = #list, 1, -1 do
            list[i].source:stop()
            over(list[i])
            list[i] = nil
        end
    end
end

-- 0 to 1; 0 is off
function Sounds.setVolume(v)
    volume = math.max(0, math.min(1, v))
    if volume == 0 then return Sounds.stop() end
    for _, p in ipairs(playing) do p.source:setVolume(p.gain * volume) end
end

function Sounds.update(dt)
    clock = clock + dt
    tidy(playing)
    for i = #ending, 1, -1 do
        local p = ending[i]
        if p.waited then
            p.source:stop()
            over(table.remove(ending, i))
        end
        p.waited = true
    end
end

local function fire(group, key, cue, pitch, gain, gap, importance)
    if not ready or volume == 0 or gain <= 0 or clock - (last[key] or -100) < gap then return false end
    local count, least = 0, nil
    tidy(playing)
    tidy(ending)                                                   -- or a source that is used again would be stopped
    for i, p in ipairs(playing) do                                 -- the oldest first
        if p.group == group then
            count = count + 1
            if p.importance <= importance and (not least or p.importance < playing[least].importance) then least = i end
        end
    end
    if count >= MAX_AT_ONCE[group] then
        if group == "note" or not least then return false end      -- a ringing note is never cut off
        -- Stopped at once it would click. Without a volume it dies away within some milliseconds, and the
        -- next frame stops it
        local old = table.remove(playing, least)
        old.source:setVolume(0)
        ending[#ending + 1] = old
    end
    local takes = bank[cue]
    takes.turn = takes.turn % #takes + 1
    local source = takes[takes.turn]
    local copy = source:isPlaying()
    if copy then source = source:clone() end
    for i = #ending, 1, -1 do if ending[i].source == source then table.remove(ending, i) end end         -- it begins again
    source:setPitch(pitch)
    source:setVolume(math.min(1, gain) * volume)
    source:play()
    last[key] = clock
    playing[#playing + 1] = { source = source, group = group, gain = math.min(1, gain), importance = importance, copy = copy }
    return true
end

-- event: see EVENTS. kind, config: the piece it is about; for "color", kind is the color, and for "full" and
-- "empty" the colors in the glass, as in "RB"
function Sounds.play(event, kind, config)
    local e = EVENTS[event]
    if not e then return false end
    -- The ticks of squares passed under a piece mustn't blur into picking it up or putting it down
    if event == "snap" and (clock - math.max(last.pickup or -100, last.lift or -100) < 0.10 or clock - (last.drop or -100) < 0.09) then return false end
    local cue, pitch, gain = e[1] or material(kind, config), e[2], e[3]
    if event == "color" then pitch = NOTE[kind]
    elseif event == "full" or event == "empty" then cue = cue .. "_" .. (HELD[kind] and kind or "R")
    elseif cue == "light" then           -- a source in the hand sings its own color
        pitch, gain = (NOTE[config and config.color] or 1) * (event == "snap" and 2 or 1), gain * 0.85
    elseif e[6] then pitch = pitch * BEND[turn % #BEND + 1] end
    if event == "lift" then cue = cue .. "_up" end
    if e[6] then
        turn = (turn + 1) % (#VARY * #BEND)
        gain = gain * VARY[turn % #VARY + 1]
    end
    local key = (event == "open" or event == "close") and "orb" or event
    return fire(REWARD[event] and "reward" or "hand", key, cue, pitch, gain, e[4], e[5])
end

-- ── Listening to the machine ─────────────────────────────────────────────────

local RATIO, CHANNELS = { 1, 1.25, 1.5 }, { "r", "g", "b" }
local JOIN = 0.30                               -- how loud rings that are lit already join a new one
local FLASH = 0.42                              -- how loud a flash is, compared to a ring lighting up

local wasLit, flashes = {}, {}                  -- wasLit: by which target, since a ring with an order has several
local wasFull = setmetatable({}, { __mode = "k" })       -- by the glass of a booster, which moves with it: of which colors, or false
local toldFull, toldEmpty = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local first, edited = true, false
local steady, brief = { 0, 0, 0 }, { 0, 0, 0 }

-- A flashing ring steps back once its rhythm is clear
local function flashGain(n) return n <= 3 and 1 or n <= 5 and 0.60 or n <= 8 and 0.30 or 0 end

-- Adds the notes of a color to a chord: equally much sound for one color as for a mix
local function add(chord, t, gain)
    local length = math.sqrt(t.r ^ 2 + t.g ^ 2 + t.b ^ 2)
    for i = 1, 3 do chord[i] = math.max(chord[i], gain * t[CHANNELS[i]] / length) end
end

local function sing(chord, limit, gap)
    local sum = chord[1] ^ 2 + chord[2] ^ 2 + chord[3] ^ 2
    if sum == 0 then return false end
    local k = math.min(1, limit / math.sqrt(sum))        -- more rings sound richer, not louder
    for i = 1, 3 do
        if chord[i] > 0 then fire("note", "note" .. i, "bloom", RATIO[i], chord[i] * k, gap, 3) end
        chord[i] = 0
    end
    return true
end

-- Another board is open, or this one was reset: what is lit now is not news. What still sounds
-- may ring out, like the chord of a level that was solved.
function Sounds.board()
    last, wasLit, flashes = {}, {}, {}
    wasFull = setmetatable({}, { __mode = "k" })
    toldFull, toldEmpty = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
    first, edited = true, false
end

-- After every change by the player: a rhythm may be heard from the start again
function Sounds.edited()
    flashes, edited = {}, true
    toldFull, toldEmpty = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
end

-- The colors that glass is full of, as in "RB". One there is little of doesn't count, as on the glass itself
local BITS = { "R", "G", "RG", "B", "RB", "GB", "RGB" }
local function held(g)
    local top = math.max(g.r, g.g, g.b) * 0.3
    return BITS[(g.r > top and 1 or 0) + (g.g > top and 2 or 0) + (g.b > top and 4 or 0)]
end

-- After every step of the machine. goals: of a level, or nil. hear: false to only keep up.
-- Returns whether a ring has just lit up to stay.
function Sounds.observe(grid, goals, hear)
    hear = hear and not first
    local sang, news = false, false
    if goals then
        for _, ring in ipairs(goals.rings) do
            local on = goals.on[ring] == true
            local was = wasLit[ring]
            if hear and on and was ~= nil and was ~= ring.target then
                if not ring.flashes then
                    news = true
                    add(steady, ring.target, 0.80)
                elseif not edited then                   -- the light just after a change is no flash
                    flashes[ring] = (flashes[ring] or 0) + 1
                    add(brief, ring.target, 0.80 * FLASH * flashGain(flashes[ring]))
                end
            end
            wasLit[ring] = on and ring.target
        end
        if news then
            for _, ring in ipairs(goals.rings) do
                if not ring.flashes and wasLit[ring] then add(steady, ring.target, 0.80 * JOIN) end
            end
        end
        sang = sing(steady, 0.90, 0.22)
        sang = sing(brief, 0.42, 0.30) or sang
    end
    for _, cell in pairs(grid.cells) do
        local g = cell.type == "BOOSTER" and cell.glass
        if g then
            local was, much = wasFull[g], g.r + g.g + g.b
            local full = (much >= 0.98 or (was or false) and much >= 0.72) and held(g)
            wasFull[g] = full
            if hear and full and was == false and not toldFull[g] then
                toldFull[g] = true
                if not sang then Sounds.play("full", full) end
            elseif hear and was and not full and not toldEmpty[g] then
                toldEmpty[g] = true
                if not sang then Sounds.play("empty", was) end
            end
        end
    end
    first, edited = false, false
    return news
end

return Sounds
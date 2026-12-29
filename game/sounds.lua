-- A thread under the glass. A hand sounds the edge of a piece, then its weight.
-- Light plucks the thread; as the edge dies away, the body of the note swells up
-- under it. Only light has a room. On a win the board plays the whole instrument.

local Synth = require "game.synth"
local SPEED = require("game.objects").Rules.SPEED
local Sounds = {}

Sounds.PEAK = 0.16
local MAX_AT_ONCE = { hand = 3, note = 5, run = 9, home = 3, reward = 1, work = 5 }
Sounds.MAX_AT_ONCE = MAX_AT_ONCE

-- A flat, C, E flat. Pure 4:5:6, with the octave below kept for the box itself.
local R = 415.305
local G, B = R * 1.25, R * 1.5
Sounds.ROOT = R
local RATIO, CHANNELS = { 1, 1.25, 1.5 }, { "r", "g", "b" }
local NOTE = { R = 1, G = 1.25, B = 1.5 }

-- Milliseconds. The levels are relative inside one sound; each is then set to PEAK.
local function tone(f, a, d, peak, at, bow)
    return { kind = "tone", f = f, a = a / 1000, d = d / 1000, peak = peak,
             at = (at or 0) / 1000, bow = bow and bow / 1000 }
end
local function room(l, send, ms)
    l.send, l.room = send, ms / 1000
    return l
end
local function bend(f, to, ms, a, d, peak, at)
    local l = tone(f, a, d, peak, at)
    l.f2, l.glide = to, ms / 1000
    return l
end
local function rub(f, q, a, d, peak, seed, at, to, ms)
    local l = tone(f, a, d, peak, at)
    l.kind, l.q, l.seed, l.f2, l.glide = "noise", q, seed, to, ms and ms / 1000
    return l
end
local function flecks(notes, n, step, d, peak, seed, at)
    return { kind = "cluster", notes = notes, n = n, step = step / 1000, a = 0.004,
             d = d / 1000, peak = peak, seed = seed, at = at / 1000 }
end
local function silk(layers) layers.rate = 16000; return layers end

-- ── What the board plays ────────────────────────────────────────────────────

-- One string per primary. Changing its speed also shortens it: when the Prism
-- combs a chord apart its blue tip comes through first and red trails behind.
local AGAIN = 170 * 1000 / R     -- the second bow comes in exactly in phase, about 410 ms later
local cues = {
    spark = silk {
        tone(R, 3, 170, .16), tone(2*R, 2, 96, .058), rub(690, 2, 8, 83, .15, 21),
        tone(R/2, 22, 305, .052, 0, 92), tone(R, 56, 310, .083, 0, 67),
    },
    edge = silk {
        tone(2*R, 1, 150, .115), tone(4*R, 1, 63, .049), rub(1730, 4, 1, 30, .13, 8),
        tone(R, 3, 310, .15, 12, 64), tone(2*R, 15, 190, .065, 26),
    },
    returnEdge = silk {
        tone(4*R, 1, 103, .085), rub(1530, 4, 1, 24, .103, 8),
        tone(2*R, 3, 224, .143, 9, 38), tone(4*R, 11, 130, .032, 19),
    },
    bowl = silk {
        tone(R, 3, 168, .145), rub(1050, 3, 3, 95, .17, 39, 0, 510, 35),
        tone(2*R, 37, 245, .08, 0, 54), tone(R, 68, 310, .14, 0, 85),
    },
    braid = silk {
        tone(2*R, 5, 220, .079), tone(R, 4, 156, .14),
        room(tone(R, 93, 335, .135, 0, 115), .22, 360),
        tone(2*R, 23, 245, .082, 82), rub(1250, 5, 52, 115, .09, 90),
    },
    comb = silk {
        tone(R, 2, 260, .14), tone(2*R, 2, 145, .11, 38),
        tone(4*R, 3, 140, .064, 92), tone(2*R, 14, 250, .093, 137, 62),
        flecks({ 2*R, 4*R }, 4, 35, 92, .035, 7, 119),
    },
    coil = silk {
        rub(1370, 2, 1, 23, .24, 60), tone(R, 2, 115, .11),
        tone(R/2, 6, 202, .115, 21), tone(R, 13, 335, .16, 21, 80),
        tone(2*R, 4, 141, .081, 47),
    },
    stop = silk { tone(R, 3, 133, .17), tone(2*R, 2, 47, .067), rub(780, 2, 12, 66, .19, 96) },
    pass = silk { tone(2*R, 5, 141, .14), tone(4*R, 3, 95, .058, 24), tone(R, 15, 176, .078, 30) },
    rim = silk {
        tone(4*R, 3, 129, .055), tone(2*R, 2, 195, .155),
        room(tone(2*R, 62, 282, .115, 0, 70), .30, 245),
        tone(R, 24, 218, .079), flecks({ 2*R, 4*R }, 3, 35, 71, .032, 33, 52),
    },
    -- Home: open downwards first. Let the same note hang above the soundboard
    -- after the bass has gone. On the last level of a chapter, a second bow.
    home = silk {
        tone(R, 4, 265, .16), tone(2*R, 3, 212, .074), rub(710, 3, 21, 135, .12, 88),
        room(tone(R, 95, 1120, .139, 0, 210), .32, 1290),
        tone(2*R, 73, 735, .07, 76, 180),
        flecks({ 2*R, 4*R }, 5, 66, 185, .043, 11, 171),
    },
    hall = silk {
        tone(R, 4, 360, .17), tone(2*R, 2, 205, .068), rub(590, 3, 23, 211, .18, 87),
        room(tone(R, 112, 1380, .15, 0, 430), .38, 2080),
        tone(2*R, 73, 880, .075, 76, 260),
        room(tone(2*R, 180, 1170, .081, AGAIN, 220), .50, 1480),
        tone(R, 230, 1490, .104, AGAIN, 315),
        flecks({ 2*R, 4*R }, 10, 93, 275, .056, 93, 280),
    },
}
-- Let only the bottom voice carry the box. Otherwise a white chord packs
-- three strong notes just 52 Hz apart into the lowest octave.
local function withBass(voices, bass)
    local layers = silk { bass }
    for _, layer in ipairs(voices) do layers[#layers + 1] = layer end
    return layers
end
cues.homeBass = withBass(cues.home, tone(R/2, 13, 890, .146, 0, 195))
cues.hallBass = withBass(cues.hall, tone(R/2, 15, 1560, .155, 0, 310))
Sounds.SPECS = cues

-- Cue, weight. The ring caps the run in the upper octave; the first mirror
-- answers in the middle register, the next up an octave, and so on.
local VOICE = {
    light = { "spark", .48 }, mirror = { "edge", .73 }, orb = { "bowl", .63 },
    mix = { "braid", .71 }, prism = { "comb", .72 }, boost = { "coil", .74 },
    block = { "stop", .46 }, cross = { "pass", .43 }, ring = { "rim", .78 },
    home = { "home", .96 },
}

-- ── The hand ────────────────────────────────────────────────────────────────

-- The strike and the seat have separate clocks. Short, inharmonic modes say
-- what the object is; the same lined bed under all of them.
local function seat(at, weight) return bend(447, 296, 11, 1.3, 74, weight, at) end
cues.mirror = {
    rub(1860, 2.9, .7, 21, .24, 15), tone(1221, .8, 78, .104), tone(2160, .9, 40, .035),
    tone(782, 1, 93, .12, 10), rub(1140, 2, 1, 18, .16, 16, 10), seat(11, .104),
}
cues.glass = {
    tone(1034, 1.1, 71, .114), tone(1736, 1, 34, .047), rub(815, 2, 1, 40, .145, 25),
    tone(482, 1.8, 145, .155, 5), seat(9, .092), tone(1034, 1, 41, .041, 18),
}
cues.steel = {
    rub(920, 1, .8, 28, .28, 65), tone(1544, .7, 63, .07), tone(927, 1, 88, .092),
    rub(1630, 2, 1, 23, .23, 66, 13), tone(538, 1, 108, .113, 13), seat(14, .16),
    tone(1176, 1, 38, .048, 24),
}
cues.light = { tone(2*R, 2, 76, .101), tone(R, 12, 165, .14, 0, 40), rub(1190, 4, 11, 60, .09, 72) }

-- Lifting: velvet first, a little pull, the lip released into a finger.
for name, f in pairs({ mirror = 1221, glass = 1034, steel = 927 }) do
    cues[name .. "_up"] = {
        rub(430, 1.7, 5, 70, .26, 36, 0, 1370, 27), bend(341, 493, 21, 2, 82, .112),
        tone(f, 1, 57, .096, 22), rub(f*1.4, 2.4, 1, 23, .155, 47, 21),
    }
end
cues.light_up = { tone(R, 4, 121, .11), tone(2*R, 17, 95, .132, 13), flecks({ 2*R, 4*R }, 2, 15, 64, .042, 8, 29) }
cues.touch = { rub(1060, 1.6, .8, 27, .2, 23), tone(917, 1, 38, .075), seat(3, .14) }
cues.pawl = {
    tone(1390, .6, 27, .078), rub(1120, 2, .7, 27, .21, 75),
    rub(1860, 3, .7, 17, .136, 76, 7), tone(554, .9, 65, .14, 12), tone(944, .7, 39, .058, 12),
}
cues.flip = {
    rub(950, 1, 1, 27, .26, 92), tone(884, 1, 53, .09),
    rub(1580, 3, 15, 37, .19, 91, 4, 680, 24), seat(31, .152),
    tone(927, 1, 89, .099, 32), tone(1544, .7, 29, .066, 37),
}
cues.open = {
    tone(482, 1.5, 65, .133), rub(520, 2.3, 10, 48, .21, 52, 0, 1420, 28),
    tone(1034, 2, 99, .115, 21), tone(1736, 1, 55, .036, 22),
}
cues.close = { tone(1034, 1, 55, .089), rub(1350, 2, 2, 28, .175, 48), seat(13, .11), tone(482, 1, 86, .13, 13) }
cues.felt = {
    rub(520, 1.1, 4, 81, .32, 4), bend(518, 321, 25, 2, 111, .148),
    rub(419, 2, 2, 54, .22, 5, 52), seat(54, .076),
}
cues.gone = {
    tone(1034, 2, 76, .095), rub(1570, 2, 24, 90, .206, 32, 0, 500, 71),
    bend(725, 274, 54, 5, 132, .114, 19), seat(88, .09), rub(447, 1, 4, 68, .148, 87, 87),
}
-- Nothing comes back from this one: the cloth gives further than in the bin, and what it stops on is wide and low.
-- No glass in it
cues.reset = {
    rub(480, 1.2, 10, 98, .22, 41, 0, 280, 70), bend(372, 261, 60, 6, 128, .08, 8),
    seat(70, .17), bend(333, 221, 34, 2, 190, .12, 70), rub(390, 1.2, 2, 104, .22, 42, 70),
}
cues.on = { seat(0, .09), rub(1540, 2, 1, 25, .189, 3, 12), tone(B, 2, 86, .131, 15), tone(2*B, 2, 61, .052, 15) }
cues.off = { tone(B, 2, 72, .108), rub(1120, 2, 1, 28, .205, 5, 14), seat(15, .135) }
cues.enter = { tone(R, 5, 132, .123), rub(770, 3, 39, 86, .18, 62), tone(2*R, 31, 165, .087, 15), flecks({ 2*R, 2*B }, 3, 19, 83, .038, 9, 39) }
cues.back = { tone(2*R, 4, 116, .086), rub(760, 2, 12, 95, .16, 63), tone(R, 26, 174, .122, 9), seat(52, .052) }
cues.next_down = { tone(2*R, 1, 87, .092), tone(R, 21, 142, .126), rub(1150, 3, 19, 73, .18, 18, 0, 480, 42), seat(37, .097) }
cues.next = silk {
    tone(R, 3, 133, .15), tone(2*R, 4, 140, .09, 29), tone(2*B, 5, 109, .045, 51),
    room(tone(B, 54, 207, .107, 19, 42), .22, 265), rub(640, 2, 28, 120, .16, 54, 0, 1850, 91),
}

-- ── Discovery ───────────────────────────────────────────────────────────────

cues.bloom = silk {
    tone(2*R, 3, 149, .098), tone(4*R, 2, 81, .042), rub(1150, 4, 5, 69, .096, 80),
    room(tone(R, 16, 457, .16, 0, 125), .27, 473), tone(2*R, 31, 189, .055, 60),
}
cues.hint = silk {
    rub(1320, 2.5, 1, 21, .175, 17), tone(B, 3, 225, .132),
    tone(2*B, 2, 146, .056, 39), room(tone(2*G, 32, 310, .115, 107, 82), .28, 326),
    tone(G, 46, 330, .085, 107),
}
-- A way opens at .40; after its ride the first piece lands at .74, the
-- others .15 apart. The mirror lets go last (unveil.lua).
cues.unlock = silk {
    tone(2*R, 5, 395, .12), tone(R, 44, 520, .135, 0, 105),
    tone(2*B, 3, 260, .067, 120), tone(B, 23, 526, .118, 120, 141),
    tone(G, 3, 450, .113, 400), tone(2*G, 33, 522, .076, 400, 72),
    room(tone(2*R, 6, 780, .114, 740, 147), .39, 905),
    tone(R, 102, 835, .125, 740, 213), tone(2*B, 4, 329, .073, 890),
    tone(2*G, 4, 362, .081, 1040), tone(4*R, 4, 270, .045, 1260),
    flecks({ 2*G, 2*B, 4*R }, 5, 78, 156, .027, 59, 990),
}

local HELD = { R = { R }, G = { G }, B = { B }, RG = { R, G }, RB = { R, B }, GB = { G, B }, RGB = { R, G, B } }
for name, notes in pairs(HELD) do
    local full = silk { rub(810, 3, 54, 85, .139, 12) }
    local empty = silk { rub(660, 1.7, 22, 110, .18, 79) }
    local k = 1 / math.sqrt(#notes)
    for i, f in ipairs(notes) do
        local at = (i - 1) * 12
        full[#full + 1] = tone(f, 48, 184, .14*k, at, 41)
        full[#full + 1] = tone(2*f, 3, 132, .086*k, 62 + at)
        empty[#empty + 1] = tone(f, 4, 117, .13*k, at)
        empty[#empty + 1] = tone(f/2, 23, 185, .107*k, 20 + at)
    end
    cues["full_" .. name], cues["empty_" .. name] = full, empty
end

-- What a machine does to its glass, see Sounds.work. Color has soaked in: a fingernail on a small glass, dry, in the notes of what
-- it holds
for name, notes in pairs(HELD) do
    local soak = silk { rub(2900, 3, .7, 15, .07, 27) }
    local k = 1 / math.sqrt(#notes)
    for i, f in ipairs(notes) do
        local at = (i - 1) * 9
        soak[#soak + 1] = tone(2*f, 1.2, 165, .13*k, at)
        soak[#soak + 1] = tone(5.4*f, .8, 42, .035*k, at)
        soak[#soak + 1] = tone(f, 4, 215, .075*k, at + 3)
    end
    cues["soak_" .. name] = soak
end

-- A Boost at work, while its glass changes: see Sounds.charge, which bends them and makes them louder. What joins the
-- beam is a string that is wound up; what holds it back leans on it, low and dull, and then lies there. Long enough for the slowest
-- glass of a level, also when they are bent up to blue, which makes them shorter
cues.charge = silk {
    tone(R, 9, 2400, .13, 0, 1700), tone(2*R, 30, 2000, .075, 0, 1400), tone(4*R, 120, 900, .022, 40, 500), rub(1180, 6, 40, 460, .10, 31, 0, 2400, 420),
}
cues.press = silk { tone(R/2, 12, 2940, .16, 0, 2200), tone(R, 16, 420, .045, 0, 120), rub(330, 1.6, 14, 420, .19, 44, 0, 190, 380) }
cues.held = silk { tone(R/2, 3, 190, .16), tone(R, 2, 58, .05), rub(300, 1.3, 2, 88, .24, 71) }

Sounds.TAKES = { mirror = 3, glass = 3, steel = 3, touch = 3, pawl = 4, mirror_up = 2, glass_up = 2, steel_up = 2,
    soak_R = 3, soak_G = 3, soak_B = 3 }

-- event = cue (false: by material), pitch, volume, seconds before it may sound again,
-- importance (a sound takes the place of a lesser one, or of the oldest like it), whether it varies a little
local EVENTS = {
    lift     = { false,       1.00, .52, .065, 2, true },
    snap     = { false,       1.32, .15, .095, 1, true },
    drop     = { false,       1.00, .79, .038, 4, true },
    tray     = { false,       1.14, .38, .060, 2, true },
    select   = { "touch",     1.00, .45, .060, 2, true },
    deselect = { "touch",      .78, .31, .060, 2, true },
    rotate   = { "pawl",      1.00, .75, .035, 3, true },
    ratchet  = { "pawl",      1.17, .48, .055, 2, true },
    flip     = { "flip",      1.00, .72, .065, 3, true },
    open     = { "open",      1.00, .61, .055, 3, true },
    close    = { "close",     1.00, .63, .055, 3, true },
    color    = { "light",     1.00, .64, .055, 3 },
    look     = { false,       1.00, .62, .080, 3, true },
    reject   = { "felt",      1.00, .56, .250, 3 },
    delete   = { "gone",      1.00, .59, .100, 4 },
    seat     = { false,       1.00, .40, .060, 3, true },       -- back in the tray
    reset    = { "reset",     1.00, .66, .100, 4 },
    button   = { "touch",     1.19, .42, .065, 2, true },
    enter    = { "enter",     1.00, .36, .065, 3 },
    back     = { "back",      1.00, .38, .065, 3 },
    on       = { "on",        1.00, .43, .065, 3 },
    opened   = { "on",        1.00, .28, .200, 2 },          -- the ring of a new chapter, as it lights up
    off      = { "off",       1.00, .46, .065, 3 },
    hint     = { "hint",      1.00, .59, .400, 4 },
    step     = { "touch",     1.00, .32, .100, 2, true },       -- the next hint
    full     = { "full",      1.00, .40, .200, 1 },
    strong   = { "full",      1.00, .78, .200, 3 },          -- the same, and it goes out with the beam
    held     = { "held",      1.00, .62, .200, 3 },
    empty    = { "empty",     1.00, .42, .200, 1 },
    next_down = { "next_down", 1.00, .69, .065, 4 },
    next     = { "next",      1.00, .76, .065, 5 },
    unlock   = { "unlock",    1.00, .78, 1.50, 5 },
}
Sounds.EVENTS = EVENTS

local REWARD = { unlock = true, hint = true }
local VARY = { 1.00, 0.962, 0.986, 0.946, 0.994, 0.971, 0.953 }
local BEND = { 1.000, 1.006, 0.995, 1.003, 0.992 }

local function material(kind, config)
    if kind == "SOURCE" then return "light"
    elseif kind == "MIRROR" then return "mirror"
    elseif kind == "BOOSTER" then return "steel"
    elseif kind == "WALL" then return config and config.look == "steel" and "steel" or "glass" end
    return "glass"
end

-- ── Playing ──────────────────────────────────────────────────────────────────

local bank, ready = {}, false
local playing, last = {}, {}
local ending = {}                               -- replaced: silent now, stopped next frame
local volume, clock, turn = 1, 0, 0
local paused = false                            -- another app is in front: a machine may run on for a moment, but nobody hears it

function Sounds.init()
    if ready then return true end
    if not (love.audio and love.audio.newSource and love.sound) then return false end
    local made = {}
    for name, spec in pairs(cues) do
        made[name] = { turn = 0 }
        for take = 1, Sounds.TAKES[name] or 1 do
            local ok, source = pcall(function() return love.audio.newSource(Synth.render(spec, Sounds.PEAK, take)) end)
            if not ok then
                print("no sound: " .. name .. ": " .. tostring(source))
                return false
            end
            source:setRelative(true)
            made[name][take] = source
        end
    end
    bank, ready = made, true
    return true
end

-- spent: nobody may touch its source any more, it may be gone or somebody else's
local function over(p)
    p.spent = true
    if p.copy then p.source:release() end
end
local function tidy(list)
    for i = #list, 1, -1 do
        if not list[i].source:isPlaying() then over(table.remove(list, i)) end
    end
end

function Sounds.stop()
    Sounds.charge(nil)
    for _, list in ipairs({ playing, ending }) do
        for i = #list, 1, -1 do
            list[i].source:stop()
            over(list[i])
            list[i] = nil
        end
    end
end

-- on: until it is taken back nothing begins to sound, and what does is over
function Sounds.pause(on)
    if on and not paused then Sounds.stop() end
    paused = on
end

function Sounds.setVolume(v)
    volume = math.max(0, math.min(1, v))
    if volume == 0 then return Sounds.stop() end
    for _, p in ipairs(playing) do p.source:setVolume(p.gain * volume) end
end

-- What the player has just started in a Boost, for as long as the glass changes: one voice. kind: see power.lua; glass: what is
-- in it; p: how far it is, 0 to 1. nil: over, and it dies away at once. It is on its note when the glass is there
local charging = nil
local CHARGE = { strong = { "charge", 0.70, 0.12, 0.62 }, full = { "charge", 0.80, 0.06, 0.26 }, held = { "press", 1.26, 0.55, 0.30 } }     -- cue, pitch it comes from, volume from and to
local function dieAway(dt)
    local p = charging
    if not p or not p.leaving then return end
    if p.spent then charging = nil; return end
    p.gain = p.gain * math.exp(-36 * dt)          -- as quickly on every screen
    if p.gain < 0.02 then p.gain, charging = 0, nil end
    p.source:setVolume(p.gain * volume)
end

function Sounds.update(dt)
    clock = clock + dt
    dieAway(dt)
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

-- side: how far to the left or right, 0 or nil: in the middle. take: which one, or else they take turns
local function fire(group, key, cue, pitch, gain, gap, importance, side, take)
    if not ready or paused or volume == 0 or gain <= 0 or clock - (last[key] or -100) < gap then return false end
    local count, least, sum = 0, nil, 0
    tidy(playing)
    tidy(ending)
    for i, p in ipairs(playing) do
        sum = sum + p.gain
        if p.group == group then
            count = count + 1
            if p.importance <= importance and (not least or p.importance < playing[least].importance) then least = i end
        end
    end
    if count >= MAX_AT_ONCE[group] then
        if group == "note" or not least then return false end
        local old = table.remove(playing, least)
        old.spent = true
        old.source:setVolume(0)
        ending[#ending + 1] = old
        sum = sum - old.gain
    end
    -- Budget for the impossible case where every peak lines up. Give the new
    -- attack its weight; the tails give way, never swelling back up afterwards.
    gain = math.min(1, gain)
    if sum + gain > 5.5 then
        local k = (5.5 - gain) / sum
        for _, p in ipairs(playing) do
            p.gain = p.gain * k
            p.source:setVolume(p.gain * volume)
        end
    end
    local takes = bank[cue]
    if not take then takes.turn = takes.turn % #takes + 1 end
    local source = takes[take and (take - 1) % #takes + 1 or takes.turn]
    local copy = source:isPlaying()
    if copy then source = source:clone() end
    for i = #ending, 1, -1 do if ending[i].source == source then table.remove(ending, i) end end
    side = side or 0
    source:setPosition(side, 0, side == 0 and 0 or -math.sqrt(1 - side * side))        -- always as near, so never softer
    source:setPitch(pitch)
    source:setVolume(gain * volume)
    source:play()
    last[key] = clock
    playing[#playing + 1] = { source = source, group = group, gain = gain, importance = importance, copy = copy }
    return true
end

-- kind and config: the piece; for "color", kind is the color, and for "full", "strong", "held" and "empty" the colors in
-- the glass, as in "RB".
function Sounds.play(event, kind, config)
    local e = EVENTS[event]
    if not e then return false end
    if event == "snap" and (clock - (last.lift or -100) < 0.10 or clock - (last.drop or -100) < 0.09) then return false end
    local cue, pitch, gain = e[1] or material(kind, config), e[2], e[3]
    if event == "color" then pitch = NOTE[kind] or 1
    elseif cue == "full" or cue == "empty" then cue = cue .. "_" .. (HELD[kind] and kind or "R")
    elseif event == "held" then pitch = NOTE[(kind or "R"):sub(1, 1)] or 1
    elseif cue == "light" then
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

function Sounds.charge(kind, glass, p)
    local c = kind and CHARGE[kind]
    if not c then
        if charging then charging.leaving = true end
        return
    end
    local gain = c[3] + (c[4] - c[3]) * p
    if charging and (charging.leaving or charging.kind ~= kind) then
        charging.gain = 0
        if not charging.spent then charging.source:setVolume(0) end
        charging = nil
    end
    if charging and charging.spent then return end          -- it has rung out, or something else took its place: not again
    local top = glass.r >= glass.g and glass.r >= glass.b and "R" or glass.g >= glass.b and "G" or "B"
    if not charging then
        if not fire("reward", "charge", c[1], NOTE[top] * c[2], gain, 0.05, 1) then return end
        charging = playing[#playing]
        charging.kind = kind
    end
    charging.gain = gain
    charging.source:setPitch(NOTE[top] * c[2] ^ (1 - p))
    charging.source:setVolume(gain * volume)
end

-- One event of the board's score, on the frame the light gets there. A chord
-- has the energy of a single note. Sound exact unisons just once per frame.
function Sounds.perform(e)
    local v, c = VOICE[e.kind], e.color
    if not v or not c then return false end
    local norm = math.sqrt(c[1]^2 + c[2]^2 + c[3]^2)
    if norm == 0 then return false end
    local home = e.kind == "home"
    local cue = home and e.chapter and "hall" or v[1]
    if e.kind == "mirror" and e.index % 2 == 0 then cue = "returnEdge" end
    local high = e.kind == "orb" and e.ways > 1
    local gain = (home and e.chapter and 1 or v[2]) * (.65 + .35 * e.strength) / norm
    local heard, bass = false, home
    for i = 1, 3 do
        local value = c[i]
        if value > 0 then
            local pitch = RATIO[i] * (high and 2 or 1)
            local voice = bass and cue .. "Bass" or cue
            heard = fire(home and "home" or "run", voice .. pitch, voice, pitch, gain * value, .001, 5) or heard
            bass = false
        end
    end
    return heard
end

-- ── Listening to the machine ─────────────────────────────────────────────────

local JOIN = 0.30                               -- how loud rings that are lit already join a new one
local FLASH = 0.42                              -- how loud a flash is, compared to a ring lighting up

local wasLit, sung, counted, marked = {}, {}, {}, {}      -- by ring. sung: since the last change; counted: Goals.marks, as far as they were heard, and when
local litTill, hadTarget = {}, {}                -- and when it was lit last, and in which color
local first = true
local steady, brief = { 0, 0, 0, side = 0, n = 0 }, { 0, 0, 0, side = 0, n = 0 }

-- Sound comes from a change, and not from going on: a machine that is touched answers, is heard for a few rounds, and then it is silent,
-- however long it runs. Whoever wants to hear it touches it again. A board that has just been opened or solved is silent from the start
local NEAR = { 1, 1, 0.50, 0.20 }                -- how loud, round by round
local WEAK = { __mode = "k" }
local rounds, everyone = setmetatable({}, WEAK), false               -- how many each ring and each glass has had since the last touch. everyone: also those that aren't there
local function another(what)
    local n = rounds[what] or everyone and 0
    if n then rounds[what] = n + 1 end
end
local function nearness(what) return NEAR[rounds[what] or everyone and 1 or 0] or 0 end

-- A touch: cells, a list of { x, y }: only what light can get to or from there, over any number of pieces, or that sends light over it. A
-- way counts also while it is dark, but not one where light never comes (ray.distance, see solver.lua). Without cells it is everything
local reached = {}
function Sounds.forward(machine, cells)
    local at = cells and cells[1] and cells[1].x and cells
    if not (machine and at) then rounds, everyone = setmetatable({}, WEAK), true; return end
    for key in pairs(reached) do reached[key] = nil end
    for _, node in ipairs(machine.nodes) do
        for _, c in ipairs(at) do
            if node.x == c.x and node.y == c.y then reached[node] = true end
            for _, ray in ipairs(node.rays) do
                local face = ray.at / 3
                local dx, dy = face == 1 and 1 or face == 3 and -1 or 0, face == 0 and -1 or face == 2 and 1 or 0
                local far = (c.x - node.x) * dx + (c.y - node.y) * dy
                if ray.distance and far > 0 and far <= #ray.beams and node.x + far * dx == c.x and node.y + far * dy == c.y then reached[node] = true end
            end
        end
    end
    local more = true
    while more do                                -- and on, both ways
        more = false
        for _, ray in ipairs(machine.rays) do
            if ray.distance and ray.target and reached[ray.node] ~= reached[ray.target] then reached[ray.node], reached[ray.target], more = true, true, true end
        end
    end
    for node in pairs(reached) do
        if node.cell.glass then rounds[node.cell.glass] = 0 end
        for _, ray in ipairs(node.rays) do
            if not ray.target then
                local face, far = ray.at / 3, #ray.beams - 1
                local x, y = node.x + (face == 1 and far or face == 3 and -far or 0), node.y + (face == 0 and -far or face == 2 and far or 0)
                for _, ring in ipairs(machine.holes) do if ring.x == x and ring.y == y then rounds[ring] = 0 end end
            end
        end
    end
end
function Sounds.stepBack() rounds, everyone = setmetatable({}, WEAK), false end

-- Where one looks from. Gently to the left and right as on the screen: at most as far as SIDE. Also returns how far it is from the
-- middle: up to 1 is in sight
local SIDE = 0.30
local cam
function Sounds.from(camera) cam = camera end
local function whereIs(x, y)
    if not cam or not x then return 0, 0 end
    local p, sx, sy = cam.play, cam:cellCentre(x, y)
    local dx, dy = (sx - p.x) / p.w * 2 - 1, (sy - p.y) / p.h * 2 - 1
    return math.max(-1, math.min(1, dx)) * SIDE, math.max(math.abs(dx), math.abs(dy))
end

-- Adds the notes of a color to a chord: equally much sound for one color as for a mix
-- chord.side, chord.n: where its rings are, added up, and how many
local function add(chord, ring, gain, target)
    local t = target or ring.target
    chord.side, chord.n = chord.side + whereIs(ring.x, ring.y), chord.n + 1
    local length = math.sqrt(t.r ^ 2 + t.g ^ 2 + t.b ^ 2)
    for i = 1, 3 do chord[i] = math.max(chord[i], gain * t[CHANNELS[i]] / length) end
end

local function sing(chord, limit, gap)
    local sum = chord[1] ^ 2 + chord[2] ^ 2 + chord[3] ^ 2
    if sum == 0 then return end
    local k = math.min(1, limit / math.sqrt(sum))        -- more rings sound richer, not louder
    local side = chord.side / chord.n                    -- and from the middle of them
    chord.side, chord.n = 0, 0
    for i = 1, 3 do
        if chord[i] > 0 then fire("note", "note" .. i, "bloom", RATIO[i], chord[i] * k, gap, 3, side) end
        chord[i] = 0
    end
end

-- Another board is open, or this one was reset: what is lit now is not news. What still sounds
-- may ring out, like the chord of a level that was solved.
local known, hands, alive, opened, edited        -- see Sounds.work
function Sounds.board()
    Sounds.charge(nil)
    last, wasLit, sung, counted, marked, litTill, hadTarget = {}, {}, {}, {}, {}, {}, {}
    first = true
    rounds, everyone = setmetatable({}, WEAK), false
    known, hands, alive, opened, edited = setmetatable({}, { __mode = "k" }), nil, false, clock, nil
end

-- After every change by the player: a ring that takes in light may be heard again. What runs is, if the change has to do with it: see
-- Sounds.forward
function Sounds.edited() sung, edited = {}, clock end

-- The colors that glass is full of, as in "RB". One there is little of doesn't count, as on the glass itself
local BITS = { "R", "G", "RG", "B", "RB", "GB", "RGB" }
function Sounds.held(g)
    local top = math.max(g.r, g.g, g.b) * 0.3
    return BITS[(g.r > top and 1 or 0) + (g.g > top and 2 or 0) + (g.b > top and 4 or 0)]
end

-- What counts one by one is heard as it fills its part of the ring, and only then: not whatever else is bright for a moment.
-- Returns "mark" if that part is there to stay
local function count(goals, hear, work)
    local kept
    for ring, m in pairs(goals.marks or {}) do
        if m.n ~= (counted[ring] or 0) then
            if hear and not ring.flashes or work and ring.flashes then
                another(ring)
                local near = ring.flashes and nearness(ring) or 1          -- a part that stays is the player's doing
                if near > 0 then add(brief, ring, 0.80 * FLASH * near, m.target) end
                kept = kept or not ring.flashes and "mark" or nil
            end
            marked[ring] = clock
        end
        counted[ring] = m.n
    end
    return kept
end

-- Light lands on a ring because the machine sent it there: again on one that is lit from time to time, and on one that wants
-- beats and has them all, so it doesn't count them any more
local DARK = 0.10                                -- seconds without light, or it only flickered
local SETTLES = 0.6                              -- after a board has been opened, and after a change: what it does until then isn't its own doing
local function lands(goals, ring, on)
    if not on or marked[ring] == clock or clock - (opened or -100) < SETTLES then return false end
    local dark = wasLit[ring] == false and clock - (litTill[ring] or -100) >= DARK
    if not ring.flashes then return dark end
    local times = goals.times and goals.times[ring]
    if not times or #times < ring.flashes then return false end
    return dark or ring.order ~= nil and hadTarget[ring] ~= nil and hadTarget[ring] ~= ring.target
end

-- After every step of the machine. goals: of a level, or nil. hear: false to only keep up. setting: a piece is still being
-- turned, so what it lights up is heard later; what counts is there to be seen, and heard with it. work: may the machine be
-- heard that goes on by itself? As hear, if it isn't said.
-- Returns what of it can be felt: "ring" if one has just lit up to stay, or "mark"
function Sounds.observe(_, goals, hear, setting, work)
    if work == nil then work = hear end
    hear, work = hear and not first, work and not first
    local news = false
    local kept = goals and count(goals, hear, work)
    if setting then
        sing(brief, 0.42, 0.10)
        return kept
    end
    if goals then
        for _, ring in ipairs(goals.rings) do
            local on = goals.on[ring] == true
            local arrives = not ring.flashes and not ring.order and hear and on and wasLit[ring] == false and not sung[ring]
            if arrives then                                  -- once for every change by the player
                news, sung[ring] = true, true
                add(steady, ring, 0.80)
            elseif work and (ring.flashes or not ring.order) and lands(goals, ring, on) then
                another(ring)
                if nearness(ring) > 0 then add(brief, ring, 0.80 * FLASH * nearness(ring)) end
            end
            wasLit[ring] = on
            if on then litTill[ring], hadTarget[ring] = clock, ring.target end
        end
        if news then
            for _, ring in ipairs(goals.rings) do
                if not ring.flashes and wasLit[ring] then add(steady, ring, 0.80 * JOIN) end
            end
        end
        sing(steady, 0.90, 0.22)
        sing(brief, 0.42, 0.10)
    end
    first = false
    return news and "ring" or kept
end

-- ── Glass that changes by itself ─────────────────────────────────────────────

-- Hardly any glass in a machine that beats runs quite dry: in the levels it goes from full down to 0.3 or 0.4 and fills again
local FULL, CLEAR = 0.6, 0.45
local PASSING = 0.15            -- seconds: on the way from one color to another there is a mix for a moment. That is no color of its own
local AGAINST = 0.20            -- one glass doesn't speak twice within this
local SOAK, MOMENT = 0.36, 1.5  -- how loud, near; and how much more the first time
local A_SECOND, IN_STORE, TOGETHER = 5, 5, 2     -- so many at most, in the long run, in a burst, and in one picture
local BY_HAND = 2.5             -- seconds it takes at most until glass has done what a change of its beam makes it do
local store, storedAt, looked = IN_STORE, 0, nil          -- looked: the last edit that was seen here

-- The colors in it, as Sounds.held, but one that is there has to go further before it doesn't count, and a new one has to come further
local function colorsOf(g, old)
    local top, key = math.max(g.r, g.g, g.b), 0
    if g.r > top * (old:find("R", 1, true) and 0.22 or 0.38) then key = key + 1 end
    if g.g > top * (old:find("G", 1, true) and 0.22 or 0.38) then key = key + 2 end
    if g.b > top * (old:find("B", 1, true) and 0.22 or 0.38) then key = key + 4 end
    return BITS[key]
end
local function share(a, b)
    for i = 1, #a do if b:find(a:sub(i, i), 1, true) then return true end end
    return false
end

-- What is known of a glass: key: the colors it is full of, "" if clear; hand: until when what it does is the
-- player's doing; mine: the same for a beam through it that an edit has changed: that is heard, but it is no machine that goes on by itself
local function meet(node)
    local g = node.cell.glass
    local k = { key = "", times = 0, hand = -100, spoke = -100, mine = -100, side = 0, far = 0 }
    if g.r + g.g + g.b > FULL then k.key = colorsOf(g, "") end
    known[g] = k
    return k
end

-- "soak" if a color has just come to fill it, "clear" if it has run out. Only the first is heard: it is what the machine has done
local function turned(k, g)
    local much = g.r + g.g + g.b
    if much > FULL then
        local key = colorsOf(g, k.key)
        if key == k.key then k.next = nil; return end
        if k.next ~= key then
            k.next, k.since = key, clock
            k.wait = share(k.key, key) and PASSING or 0
        end
        if clock - k.since < k.wait then return end
        k.key, k.next = key, nil
        return "soak"
    end
    k.next = nil
    if much < CLEAR and k.key ~= "" then
        k.key = ""
        return "clear"
    end
end

-- Once in every picture, after the machine has run. powers: what the player has just done to its Boosts, see power.lua: that is
-- heard already. hear: false to only keep up. own: is it a level, and has the player changed something in it?
local due = {}
function Sounds.work(machine, powers, hear, own)
    if not known then Sounds.board() end
    if powers ~= hands then
        hands = powers
        for _, e in ipairs(powers or {}) do
            local k = known[e.node.cell.glass] or meet(e.node)
            k.hand = clock + e.long + 0.15
        end
    end
    local n = 0
    for _, node in ipairs(machine.nodes) do
        if node.type == "BOOSTER" then
            local g = node.cell.glass
            local k = known[g] or meet(node)
            if node.i then
                local at = node.pass * 3
                local beam = node.i[at - 2] + node.i[at - 1] + node.i[at]
                if edited ~= looked and math.abs(beam - (k.beam or 0)) > 0.02 then k.mine = clock + BY_HAND end
                k.beam = beam
            end
            local what = turned(k, g)
            if what and clock < k.hand then
                if #k.key < 2 then k.hand = -100 end          -- it is there. What comes next is the machine's
            elseif what == "clear" then k.mine = -100          -- a beam that was moved has done its work
            elseif what and clock - opened >= SETTLES then
                k.byHand, k.mine = clock < k.mine, -100          -- only the first thing it does after that
                another(g)
                k.glass, k.x, k.y = g, node.x, node.y
                k.side, k.far = whereIs(node.x, node.y)
                n = n + 1
                local at = n                                  -- the nearest first
                while at > 1 and due[at - 1].far > k.far do due[at] = due[at - 1]; at = at - 1 end
                due[at] = k
            end
        end
    end
    looked = edited
    store = math.min(IN_STORE, store + (clock - storedAt) * A_SECOND)
    storedAt = clock
    local moment = n > 0 and own and not alive and edited and clock - edited >= SETTLES
    local together = 1 / math.sqrt(math.max(1, math.min(n, TOGETHER)))
    for i = 1, n do
        local k = due[i]
        due[i] = nil
        local away = math.max(0, k.far - 1)                   -- out of sight
        local cost = 1 + 2 * math.min(1, away)
        local near = nearness(k.glass)
        local strong = moment and i == 1 and not k.byHand and near > 0
        k.glass = nil                                         -- or it would never be let go of
        if hear and near > 0 and i <= TOGETHER and (strong or store >= cost and clock - k.spoke >= AGAINST) then
            local voice = (k.x * 3 + k.y * 5) % 7             -- the same square always has the same one, and those of a small machine differ
            k.times = k.times + 1                             -- and is struck a little differently every time, as real glass is
            local gain = strong and SOAK * MOMENT or SOAK * together / (1 + away) * near * VARY[(k.times * 2 + voice) % #VARY + 1]
            if fire("work", k, "soak_" .. k.key, 1 + (voice - 3) * 0.004, gain, 0, 2, k.side, (voice + k.times) % 3 + 1) then
                store, k.spoke, alive = math.max(0, store - cost), clock, alive or strong
            end
        end
    end
end

return Sounds

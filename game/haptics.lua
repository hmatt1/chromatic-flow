-- What the hand feels, on an iPhone: a change of resistance, not a notification. Lifting goes from soft to sharp, landing
-- from sharp to soft, a notch has no tail and a no has no edge. It goes with sounds.lua: the same events and the same clocks, and
-- every material is the same one for the ear and for the finger. Only what the player does or brings about can
-- be felt, never what a machine goes on doing by itself, and never a mere tap on a button, but for one: the way on,
-- which is a thing of glass.
--
-- Needs the LÖVE of our own app, which has love.system.playHaptic; anywhere else nothing happens.

local Haptics = {}

-- ── Patterns ─────────────────────────────────────────────────────────────────

-- Milliseconds, as in sounds.lua
local function tap(at, intensity, sharpness) return { type = "transient", time = at / 1000, intensity = intensity, sharpness = sharpness } end
local function hum(at, long, intensity, sharpness)
    return { type = "continuous", time = at / 1000, duration = long / 1000, intensity = intensity, sharpness = sharpness }
end
-- How strong all of it is, from `at` on, in straight lines through the points { ms, factor }
local function curve(pattern, at, ...)
    local c = { parameter = "intensity", time = at / 1000 }
    for i, p in ipairs({ ... }) do c[i] = { p[1] / 1000, p[2] } end
    pattern.curves = { c }
    return pattern
end
-- A body that is the last thing in a pattern comes to rest. One before a click ends with that
local function rest(first, at, long, intensity, sharpness) return curve({ first, hum(at, long, intensity, sharpness) }, at, { 0, 1 }, { long, 0 }) end

local PATTERNS = {
    -- Glass comes off its bed: a rub, and then its lip
    lift_glass  = { hum(0, 28, 0.15, 0.20), tap(21, 0.32, 0.72) },
    lift_steel  = { hum(0, 28, 0.15, 0.20), tap(21, 0.39, 0.53) },
    lift_light  = { hum(0, 28, 0.15, 0.20), tap(21, 0.23, 0.35) },
    -- And lands: a mirror's edge, a bowl, a cut edge, a drop of light, steel
    seat_mirror = rest(tap(0, 0.51, 0.88), 11, 37, 0.23, 0.23),
    seat_bowl   = rest(tap(0, 0.44, 0.55), 9, 52, 0.22, 0.12),
    seat_cut    = { tap(0, 0.44, 0.72), tap(18, 0.23, 0.84) },
    seat_light  = rest(tap(0, 0.34, 0.31), 12, 38, 0.16, 0.12),
    seat_steel  = rest(tap(0, 0.56, 0.52), 14, 46, 0.30, 0.18),
    -- A Block becomes the other thing where it stands: that landing, 0.7 times as strong
    look_bowl   = rest(tap(0, 0.31, 0.55), 9, 52, 0.15, 0.12),
    look_steel  = rest(tap(0, 0.39, 0.52), 14, 46, 0.21, 0.18),
    snap    = { tap(0, 0.18, 0.60) },
    notch   = { tap(0, 0.24, 0.73) },
    rotate  = { tap(0, 0.37, 0.82), tap(12, 0.26, 0.26) },
    open    = { hum(0, 21, 0.16, 0.14), tap(21, 0.32, 0.69) },
    close   = { tap(0, 0.29, 0.58), tap(13, 0.25, 0.21) },
    flip    = { tap(0, 0.28, 0.62), tap(31, 0.43, 0.48) },
    -- Back in the tray, only set down. No: a cushion, twice. Into the bin: it slides, and lands when it is seen and heard to, 88 ms
    -- after the finger let go. A whole board that is lost: lower and wider
    seat    = { tap(0, 0.30, 0.24) },
    reject  = { tap(0, 0.35, 0.10), tap(54, 0.42, 0.06) },
    gone    = { hum(0, 88, 0.16, 0.17), tap(88, 0.30, 0.24) },
    reset   = { hum(0, 70, 0.23, 0.15), tap(70, 0.39, 0.10) },
    -- Light is received. It has no strike of its own at the start: the piece has just struck
    ring    = curve({ hum(12, 155, 0.26, 0.13), tap(105, 0.43, 0.45) }, 0, { 0, 0.45 }, { 105, 1 }, { 167, 0 }),
    mark    = { tap(0, 0.28, 0.46) },
    -- All light has come home: it lands, and comes to rest
    home    = rest(tap(0, 1.00, 0.35), 10, 400, 0.45, 0.10),
    -- The same, and the ten rings of a chapter around it, one after the other
    chapter = curve({ tap(0, 1.00, 0.30), hum(10, 750, 0.48, 0.10), tap(100, 0.35, 0.60), tap(170, 0.38, 0.64), tap(240, 0.41, 0.68), tap(310, 0.46, 0.74), tap(380, 0.60, 0.80) },
        10, { 0, 1 }, { 390, 0.88 }, { 750, 0 }),          -- the curve is for the taps as well, and they have to rise
}
Haptics.PATTERNS = PATTERNS

local LIFT = { SOURCE = "lift_light", BOOSTER = "lift_steel", steel = "lift_steel" }
local SEAT = { MIRROR = "seat_mirror", PRISM = "seat_cut", SOURCE = "seat_light", BOOSTER = "seat_steel", steel = "seat_steel" }
local LOOK = { steel = "look_steel" }

-- ── Events ───────────────────────────────────────────────────────────────────

-- event = { what: a pattern, a style of iOS, or a table by material; strength, for a style; seconds before it may come again; rank }
-- Of what comes at the same time only the most important can be felt: a hand's work first, then a notch
local HAND, NOTCH = 2, 1
local EVENTS = {
    lift    = { LIFT,        1, 0.060, HAND },
    drop    = { SEAT,        1, 0.040, HAND },
    look    = { LOOK,        1, 0.080, HAND },
    rotate  = { "rotate",    1, 0.040, HAND },
    open    = { "open",      1, 0.050, HAND },
    close   = { "close",     1, 0.050, HAND },
    flip    = { "flip",      1, 0.060, HAND },
    seat    = { "seat",      1, 0.060, HAND },          -- a piece is back in the tray
    reject  = { "reject",    1, 0.250, HAND },
    gone    = { "gone",      1, 0.100, HAND },          -- a piece is in the bin
    reset   = { "reset",     1, 0.250, HAND },          -- a board is
    snap    = { "snap",      1, 0.095, NOTCH },         -- another square under a piece in hand
    notch   = { "notch",     1, 0.055, NOTCH },         -- a quarter under the finger, or a level on the dial
    color   = { "notch",     1, 0.055, NOTCH },
    pick    = { "notch",     1, 0.055, NOTCH },         -- a level that was tapped
    ring    = { "ring",      1, 0 },                    -- these two answer a change, see Haptics.edited
    mark    = { "mark",      1, 0 },
    strong  = { "medium",    0.60, 0.100, HAND },       -- a Boost: its strength goes out with the beam,
    held    = { "soft",      0.55, 0.100, HAND },       -- or the beam is stopped in it
    next_down = { "soft",    0.60, 0.050, HAND },       -- the way on gives under the finger,
    next    = { "rigid",     0.75, 0.100, HAND },       -- and lets go of its light
}
Haptics.EVENTS = EVENTS
local ANSWERS = { ring = true, mark = true }

local QUIET  = 0.10      -- seconds around a lift or a landing in which no square ticks, and no mark is felt
local ANSWER = 0.45      -- and after a change in which the light may still answer it

-- A Boost at work: a string that is wound up, or something heavy that leans on the beam and comes to rest. How long that takes is
-- known when it begins, see power.lua, and there is one for about every length. No strike at the start: the piece has just struck
local LONG = { 130, 210, 300, 400, 510, 660, 900, 1250 }
for i, ms in ipairs(LONG) do
    PATTERNS["wind" .. i] = curve({ hum(12, ms - 12, 0.58, 0.40) }, 0, { 0, 0.12 }, { 0.6 * ms, 0.45 }, { ms - 15, 1 }, { ms, 0 })
    PATTERNS["lean" .. i] = curve({ hum(12, ms - 12, 0.50, 0.05) }, 0, { 0, 1 }, { 0.6 * ms, 0.55 }, { ms, 0 })
end

local on, made, last = true, {}, {}
local struck = -100      -- the last work of a hand
local open               -- until when light may answer, nil once it has
local answer, over       -- the pattern that does, and when it ends

local function system() return love.system and love.system.playHaptic and love.system or nil end

-- Can this phone do it? Then the settings have a switch for it
function Haptics.available()
    local s = system()
    if not s or not s.hasHaptics then return false end
    local ok, has = pcall(s.hasHaptics)
    return ok and has == true
end

-- None of this may stop the game, whatever is the matter with the phone's motor: hence pcall
function Haptics.stop()
    local s = system()
    open, answer = nil, nil
    if s and s.stopHaptics then pcall(s.stopHaptics) end
end

function Haptics.setOn(yes)
    on = yes and true or false
    if not on then Haptics.stop() end
end

-- A finger has come down: whatever it does next should be felt without delay
function Haptics.prepare()
    local s = system()
    if on and s and s.prepareHaptics then pcall(s.prepareHaptics) end
end

-- ── Playing ──────────────────────────────────────────────────────────────────

-- One of our own patterns. Each is made once; a broken one is made anew the next time
function Haptics._pattern(name)
    local s, ok, haptic = system(), true, made[name]
    if not haptic then ok, haptic = pcall(s.newHaptic, PATTERNS[name]) end
    ok = ok and haptic and pcall(haptic.play, haptic) or false
    made[name] = ok and haptic or nil
    return ok
end

-- One that belongs to what the player did last. Whatever is left of it when something else is done is never felt
function Haptics.respond(name)
    if not on or not system() then return false end
    Haptics.cancel()
    if not Haptics._pattern(name) then return false end
    local long = 0
    for _, e in ipairs(PATTERNS[name]) do long = math.max(long, e.time + (e.duration or 0)) end
    answer, over = made[name], love.timer.getTime() + long
    return true
end

-- The board that was to answer is gone, or something else is done
function Haptics.cancel()
    if answer and love.timer.getTime() < over then pcall(function() answer:stop() end) end
    open, answer = nil, nil
end

-- After every change by the player. Light may answer that once, however many rings it reaches, and only while the hand still knows
-- what it did: later it is the machine
function Haptics.edited()
    Haptics.cancel()
    open = love.timer.getTime() + ANSWER
end

-- The finger is still turning it, so the change isn't over
function Haptics.waiting() if open then open = love.timer.getTime() + ANSWER end end

-- What the board plays when it is solved, see finale.lua: a quiet run of taps in its rhythm, stronger towards the
-- end. The first two are its style and its strength. How far apart they are at least, or it would only buzz
local GAP = 0.085
local TAPS = {
    light = { "soft", 0.45 }, mirror = { "rigid", 0.34 }, orb = { "light", 0.42 }, mix = { "medium", 0.50 }, prism = { "light", 0.55 },
    boost = { "medium", 0.45 }, block = { "soft", 0.35 }, ring = { "medium", 0.62 },
}
local tapped = -100
-- event: one of the score. Returns whether it could be felt
function Haptics.perform(event)
    local s, now = system(), love.timer.getTime()
    if not on or not s then return false end
    if event.kind == "home" then
        tapped = now
        return Haptics.respond(event.chapter and "chapter" or "home")
    end
    local t = TAPS[event.kind]
    if not t or now - tapped < GAP then return false end
    tapped = now
    return (pcall(s.playHaptic, t[1], math.min(1, t[2] * (0.75 + 0.25 * event.strength) * (event.kind == "ring" and 0.8 + 0.4 * event.index / event.count or 1))))
end

-- As Sounds.charge, once, when it begins. long: seconds until the glass is there. It takes the place of the ring behind the Boost: that
-- gets its light when the string is wound up
function Haptics.charge(kind, long)
    if long < 0.08 or kind ~= "strong" and kind ~= "held" then return false end
    local best = 1
    for i, ms in ipairs(LONG) do if math.abs(ms / 1000 - long) < math.abs(LONG[best] / 1000 - long) then best = i end end
    return Haptics.respond((kind == "held" and "lean" or "wind") .. best)
end

-- As Sounds.play. Returns whether there was something to feel
function Haptics.play(event, kind, config)
    local e, s = EVENTS[event], system()
    if not on or not e or not s then return false end
    local now, what = love.timer.getTime(), e[1]
    if now - (last[event] or -100) < e[3] then return false end
    if ANSWERS[event] then
        if not open or now > open then return false end
        open = nil
        if event == "mark" and now - struck < QUIET then return false end          -- the piece has just said it
        last[event] = now
        return Haptics.respond(what)
    end
    -- The squares passed under a piece mustn't blur into picking it up or putting it down
    if e[4] == NOTCH and now - struck < (event == "snap" and QUIET or 0.02) then return false end
    last[event] = now
    if e[4] == HAND then struck = now end
    if type(what) == "table" then
        if kind == "WALL" and config and config.look == "steel" then kind = "steel" end
        what = what[kind] or what == LIFT and "lift_glass" or what == SEAT and "seat_bowl" or "look_bowl"          -- glass, like an Orb
    end
    if PATTERNS[what] then return Haptics._pattern(what) end
    return (pcall(s.playHaptic, what, e[2]))
end

return Haptics

-- What the hand feels, on an iPhone. It goes with sounds.lua: the same events, and every material
-- is the same one for the ear and for the finger. Only what the player does or brings about can
-- be felt, never what a machine goes on doing by itself, and never a mere tap on a button, but for one: the way on,
-- which is a thing of glass.
--
-- Needs the LÖVE of our own app, which has love.system.playHaptic; anywhere else nothing happens.

local Haptics = {}

-- How each material lands: the crisper, the harder
local MATERIAL = {
    MIRROR  = { "rigid",  0.60 },
    ORB     = { "light",  0.85 },
    PRISM   = { "light",  0.85 },
    BOOSTER = { "medium", 0.80 },
    WALL    = { "medium", 0.90 },
    SOURCE  = { "soft",   0.70 },
}
local function material(kind, config)
    if kind == "WALL" and not (config and config.look == "steel") then kind = "ORB" end          -- glass like that one
    return MATERIAL[kind] or MATERIAL.ORB
end

-- event = style (false: by material), strength (a factor with a material), seconds before it may come again
local EVENTS = {
    pickup  = { "light",     0.45, 0.06 },
    lift    = { false,       0.60, 0.06 },
    snap    = { "selection", 1.00, 0.05 },
    drop    = { false,       1.00, 0.04 },
    rotate  = { "rigid",     0.50, 0.04 },
    ratchet = { "selection", 1.00, 0.03 },
    flip    = { "medium",    0.60, 0.06 },
    open    = { "light",     0.60, 0.05 },
    close   = { "soft",      0.60, 0.05 },
    color   = { "selection", 1.00, 0.05 },
    look    = { false,       0.70, 0.08 },
    delete  = { "soft",      0.80, 0.10 },
    reject  = { "reject",    1.00, 0.25 },
    ring    = { "ring",      1.00, 0.15 },
    strong  = { "medium",    0.85, 0.10 },        -- a Boost: its strength goes out with the beam,
    held    = { "soft",      0.75, 0.10 },        -- or the beam is stopped in it
    next_down = { "soft",    0.60, 0.05 },        -- the way on gives under the finger,
    next    = { "rigid",     0.75, 0.10 },        -- and lets go of its light
}
Haptics.EVENTS = EVENTS

-- Patterns of our own. Their beats are those of the sounds they go with.
local function tap(time, intensity, sharpness) return { type = "transient", time = time, intensity = intensity, sharpness = sharpness } end
local function hum(time, duration, intensity, sharpness) return { type = "continuous", time = time, duration = duration, intensity = intensity, sharpness = sharpness } end
Haptics.PATTERNS = {
    -- A cushion: twice, and dull
    reject  = { tap(0, 0.45, 0.10), tap(0.07, 0.60, 0.05) },
    -- Light wells up in the ring
    ring    = { tap(0, 0.55, 0.35), hum(0.02, 0.18, 0.28, 0.10), curves = { { parameter = "intensity", time = 0.02, { 0, 1 }, { 0.18, 0 } } } },
    -- All light has come home: it lands, and comes to rest
    home    = { tap(0, 1.00, 0.35), hum(0.01, 0.40, 0.45, 0.10), curves = { { parameter = "intensity", time = 0.01, { 0, 1 }, { 0.40, 0 } } } },
    -- The same, and the ten rings of a chapter around it, one after the other
    chapter = { tap(0, 1.00, 0.30), hum(0.01, 0.75, 0.55, 0.10), tap(0.10, 0.35, 0.60), tap(0.17, 0.38, 0.64), tap(0.24, 0.41, 0.68), tap(0.31, 0.46, 0.74), tap(0.38, 0.60, 0.80),
        curves = { { parameter = "intensity", time = 0.01, { 0, 1 }, { 0.75, 0 } } } },
}

-- A Boost at work: a string that is wound up, or something heavy that leans on the beam and comes to rest. How long that takes is
-- known when it begins, see power.lua, and there is one for about every length
local LONG = { 0.13, 0.26, 0.50, 0.95 }
for i, d in ipairs(LONG) do
    Haptics.PATTERNS["wind" .. i] = { tap(0, 0.30, 0.45), hum(0, d, 0.80, 0.40), curves = { { parameter = "intensity", time = 0, { 0, 0.12 }, { 0.6 * d, 0.45 }, { d, 1 } } } }
    Haptics.PATTERNS["lean" .. i] = { tap(0, 0.55, 0.05), hum(0, d, 0.60, 0.05), curves = { { parameter = "intensity", time = 0, { 0, 1 }, { 0.6 * d, 0.55 }, { d, 0.15 } } } }
end

local on, made, last = true, {}, {}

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
        return Haptics._pattern(event.chapter and "chapter" or "home")
    end
    local t = TAPS[event.kind]
    if not t or now - tapped < GAP then return false end
    tapped = now
    return (pcall(s.playHaptic, t[1], math.min(1, t[2] * (0.75 + 0.25 * event.strength) * (event.kind == "ring" and 0.8 + 0.4 * event.index / event.count or 1))))
end

-- One of our own patterns. Each is made once; a broken one is made anew the next time
function Haptics._pattern(name)
    local s, ok, haptic = system(), true, made[name]
    if not haptic then ok, haptic = pcall(s.newHaptic, Haptics.PATTERNS[name]) end
    ok = ok and haptic and pcall(haptic.play, haptic) or false
    made[name] = ok and haptic or nil
    return ok
end

-- As Sounds.charge, once, when it begins. long: seconds until the glass is there
function Haptics.charge(kind, long)
    if not on or not system() or long < 0.08 or kind ~= "strong" and kind ~= "held" then return false end
    local best = 1
    for i, d in ipairs(LONG) do if math.abs(d - long) < math.abs(LONG[best] - long) then best = i end end
    return Haptics._pattern((kind == "held" and "lean" or "wind") .. best)
end

-- As Sounds.play. Returns whether there was something to feel
function Haptics.play(event, kind, config)
    local e, s = EVENTS[event], system()
    if not on or not e or not s then return false end
    local now = love.timer.getTime()
    if now - (last[event] or -100) < e[3] then return false end
    -- The squares passed under a piece mustn't blur into picking it up or putting it down
    if event == "snap" and now - math.max(last.pickup or -100, last.lift or -100, last.drop or -100) < 0.10 then return false end
    last[event] = now
    if Haptics.PATTERNS[e[1]] then return Haptics._pattern(e[1]) end
    local style, strength = e[1], e[2]
    if not style then
        local m = material(kind, config)
        style, strength = m[1], m[2] * strength
    end
    return (pcall(s.playHaptic, style, strength))
end

return Haptics

-- What the hand feels, on an iPhone. It goes with sounds.lua: the same events, and every material
-- is the same one for the ear and for the finger. Only what the player does or brings about can
-- be felt, never what a machine goes on doing by itself, and never a mere tap on a button.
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
    solved  = { "solved",    1.00, 1.00 },
    chapter = { "chapter",   1.00, 1.00 },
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
    -- The chord comes to rest on its root
    solved  = { tap(0, 0.45, 0.60), tap(0.076, 0.55, 0.50), tap(0.156, 0.90, 0.35), hum(0.17, 0.35, 0.35, 0.10),
        curves = { { parameter = "intensity", time = 0.17, { 0, 1 }, { 0.35, 0 } } } },
    -- The same, and then once more, opening upwards
    chapter = { tap(0, 0.45, 0.60), tap(0.076, 0.55, 0.50), tap(0.156, 0.80, 0.35), tap(0.56, 1.00, 0.30), hum(0.57, 0.70, 0.45, 0.10),
        tap(0.80, 0.40, 0.70), tap(0.90, 0.35, 0.80), tap(1.00, 0.30, 0.90),
        curves = { { parameter = "intensity", time = 0.57, { 0, 1 }, { 0.70, 0 } } } },
}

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

-- As Sounds.play. Returns whether there was something to feel
function Haptics.play(event, kind, config)
    local e, s = EVENTS[event], system()
    if not on or not e or not s then return false end
    local now = love.timer.getTime()
    if now - (last[event] or -100) < e[3] then return false end
    -- The squares passed under a piece mustn't blur into picking it up or putting it down
    if event == "snap" and now - math.max(last.pickup or -100, last.lift or -100, last.drop or -100) < 0.10 then return false end
    last[event] = now
    local pattern = Haptics.PATTERNS[e[1]]
    if pattern then
        local ok, haptic = true, made[e[1]]
        if not haptic then ok, haptic = pcall(s.newHaptic, pattern) end
        ok = ok and haptic and pcall(haptic.play, haptic) or false
        made[e[1]] = ok and haptic or nil            -- a broken one is made anew the next time
        return ok
    end
    local style, strength = e[1], e[2]
    if not style then
        local m = material(kind, config)
        style, strength = m[1], m[2] * strength
    end
    return (pcall(s.playHaptic, style, strength))
end

return Haptics

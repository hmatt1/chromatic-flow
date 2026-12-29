local Objects = {}

local Dir = {
    N = "N",  -- up (decreasing y)
    E = "E",  -- right (increasing x)
    S = "S",  -- down (increasing y)
    W = "W",  -- left (decreasing x)
}

function Dir.opposite(d)
    if d == "N" then return "S"
    elseif d == "S" then return "N"
    elseif d == "E" then return "W"
    elseif d == "W" then return "E"
    end
    return nil
end

function Dir.rotateRight(d)
    if d == "N" then return "E"
    elseif d == "E" then return "S"
    elseif d == "S" then return "W"
    elseif d == "W" then return "N"
    end
    return nil
end

function Dir.rotateLeft(d)
    if d == "N" then return "W"
    elseif d == "W" then return "S"
    elseif d == "S" then return "E"
    elseif d == "E" then return "N"
    end
    return nil
end

function Dir.toVector(d)
    if d == "N" then return 0, -1
    elseif d == "E" then return 1, 0
    elseif d == "S" then return 0, 1
    elseif d == "W" then return -1, 0
    end
    return 0, 0
end

-- A mirror is a diagonal line that reflects on both sides, so there are only two:
-- "/" pairs N with W and S with E, "\\" pairs N with E and S with W. Each is named
-- after one of its corners; the opposite corner's name means the same mirror.
local SLASH     = { N = "W", W = "N", S = "E", E = "S" }   -- enter N face, exit W face
local BACKSLASH = { N = "E", E = "N", S = "W", W = "S" }
local MIRROR_REDIRECT = { NW = SLASH, SE = SLASH, NE = BACKSLASH, SW = BACKSLASH }

-- What a Light can give. All are equally strong, so a mix has less of each color in it: a white one a third of all three
Objects.LIGHTS = {
    R = { 1, 0, 0 }, G = { 0, 1, 0 }, B = { 0, 0, 1 },
    Y = { 1/2, 1/2, 0 }, M = { 1/2, 0, 1/2 }, C = { 0, 1/2, 1/2 }, W = { 1/3, 1/3, 1/3 }, O = { 2/3, 1/3, 0 }, V = { 1/3, 0, 2/3 },
}

-- The sides of an orb that take light: every side without an arrow. The lists are
-- shared, so callers must not change them.
local BIT = { N = 1, E = 2, S = 4, W = 8 }
local orbInputs = {}
function Objects.orbInputs(config)
    local mask = 0
    for _, f in ipairs(config and config.outputs or {}) do mask = mask + BIT[f] end
    local ins = orbInputs[mask]
    if not ins then
        ins = {}
        for _, f in ipairs({ "N", "E", "S", "W" }) do
            if math.floor(mask / BIT[f]) % 2 == 0 then ins[#ins + 1] = f end
        end
        orbInputs[mask] = ins
    end
    return ins
end

-- ── Boosters ─────────────────────────────────────────────────────────────────

-- Light that comes in at the neck has no way out: it rests, and the glass is full of it. Light that rests fades by itself, unless more
-- comes in. Nothing else takes it away: whether a beam goes through, or presses against it, makes no difference. So a Boost alone
-- forgets in half a second, and what remembers is light that feeds itself.
-- FILL is this much stronger than FADE, so a fifth of one light's worth is enough to keep the glass full. That leaves machines room for
-- longer beams and for light tapped off along the way. Much more would make a Boost just on or off. Per second, for light of brightness 1.
-- SPEED: glass is the only thing that takes time, so this alone says how fast everything happens. All that has to do
-- with it is in real seconds and follows from here
-- FADE can be from 0.66 to 0.78 of SPEED. Slower, and some machines stand still or 42 is solved as it comes; quicker, and 45 breaks: see
-- .opencode/work/lab-ideas/fade.lua
Objects.SPEED = 2.5
Objects.FADE = 0.72 * Objects.SPEED
Objects.FILL = 3.6 * Objects.SPEED
-- A machine built for it can beat faster than an eye should see: steady.lua keeps that out of the picture
-- A step of the glass: one for each picture, so nothing jumps
Objects.STEP = 1 / 60

-- glass: how full it is of each colour, 1 in all being full. r, g, b: the light at its neck. Exact for any dt while that stays the same.
function Objects.fillGlass(glass, r, g, b, dt)
    local keep = math.exp(-Objects.FADE * dt)
    local add = Objects.FILL * (1 - keep) / Objects.FADE
    r = glass.r * keep + r * add
    g = glass.g * keep + g * add
    b = glass.b * keep + b * add
    -- Full glass has no room left, so new light pushes out what was there
    local total = r + g + b
    local k = total > 1 and 1 / total or 1
    glass.r, glass.g, glass.b = r * k, g * k, b * k
end

local function smooth(x)
    if x >= 1 then return 1 end
    return x * x * (3 - 2 * x)
end

-- How much each colour of the beam is multiplied by. Light that rests in the glass carries its own colours along, up to 3 times as strong, and
-- stops the others. Of a mix the colour there is most of counts in full and the others by their share of it: white carries all three.
-- The fuller the glass, the more; clear glass does nothing
function Objects.boostGains(glass)
    local r, g, b = glass.r, glass.g, glass.b
    local top = math.max(r, g, b)
    if top <= 0 then return 1, 1, 1 end
    local full = smooth(r + g + b)
    local k = 3 * full / top
    return 1 - full + k * r, 1 - full + k * g, 1 - full + k * b
end

-- Glass can only carry so much light. Up to half the limit nothing changes; above that
-- it levels off, so light going round and round can't grow for ever.
Objects.BRIGHTEST = 8
function Objects.limit(brightness)
    local half = Objects.BRIGHTEST / 2
    if brightness <= half then return 1 end
    return (half + half * (1 - math.exp(-(brightness - half) / half))) / brightness
end

return {
    Dir  = Dir,
    orbInputs   = Objects.orbInputs,
    LIGHTS      = Objects.LIGHTS,
    fillGlass   = Objects.fillGlass,
    boostGains  = Objects.boostGains,
    limit       = Objects.limit,
    BRIGHTEST   = Objects.BRIGHTEST,
    MIRROR_REDIRECT = MIRROR_REDIRECT,
    Rules = Objects,        -- FILL, FADE and the like
}

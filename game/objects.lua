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

-- Side light fills the glass, the beam washes it clear, and it leaks very slowly.
-- FILL is this much stronger than WASH, so a side light a sixth as bright as the beam is
-- enough to keep the glass full. That leaves machines room for longer beams and for
-- light tapped off along the way: at 4 times, a rhythm stopped with three bulbs on it.
-- Much more would make a booster just on or off. Per second, for light of brightness 1.
-- SPEED: glass is the only thing that takes time, so this alone says how fast everything happens. All that has to do
-- with it is in real seconds and follows from here
Objects.SPEED = 2.5
Objects.WASH = 0.60 * Objects.SPEED
Objects.FILL = 6 * Objects.WASH
Objects.LEAK = 0.02 * Objects.SPEED
-- Stronger light than this changes glass no faster. No level gets there, but in the sandbox a small circle of very
-- strong beams would flash more than three times a second, and that is dangerous for some people
Objects.ENOUGH = 3
-- A step of the glass: one for each picture, so nothing jumps
Objects.STEP = 1 / 60

-- glass: how full it is of each colour, 1 in all being full. r, g, b: side light.
-- beam: brightness of the beam coming in. Exact for any dt while those stay the same.
function Objects.fillGlass(glass, r, g, b, beam, dt)
    local most = math.max(beam, r + g + b)
    if most > Objects.ENOUGH then
        local k = Objects.ENOUGH / most
        r, g, b, beam = r * k, g * k, b * k, beam * k
    end
    local out = Objects.WASH * beam + Objects.LEAK
    local keep = math.exp(-out * dt)
    local add = Objects.FILL * (1 - keep) / out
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

-- How much one colour of the beam is multiplied by: its own colour in the glass
-- strengthens it, up to 3 times, and the others weaken it, down to nothing. Equal
-- amounts of all three cancel out, so white does neither.
local function gain(own, other1, other2)
    local x = own - (other1 + other2) / 2
    if x >= 0 then return 1 + 2 * smooth(x) end
    return 1 - smooth(-2 * x)
end

function Objects.boostGains(glass)
    local r, g, b = glass.r, glass.g, glass.b
    return gain(r, g, b), gain(g, b, r), gain(b, r, g)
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
    Rules = Objects,        -- FILL, WASH and LEAK
}

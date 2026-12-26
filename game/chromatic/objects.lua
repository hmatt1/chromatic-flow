-- FILE: ~/love2d-iphone/game/chromatic/objects.lua

local Objects = {}

local ObjType = {
    SOURCE   = "SOURCE",
    MIRROR   = "MIRROR",
    ORB      = "ORB",
    PRISM    = "PRISM",
    BOOSTER  = "BOOSTER",
    WALL     = "WALL",
}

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

local MU = {
    ORB      = 5.0,
    PRISM    = 3.0,
    BOOSTER  = 4.0,
}

function Objects.applySource(config, gamma)
    gamma = gamma or 0
    local beam = { r = 0, g = 0, b = 0 }
    if config and config.color == "R" then beam.r = gamma
    elseif config and config.color == "G" then beam.g = gamma
    elseif config and config.color == "B" then beam.b = gamma
    end
    local outputs = {}
    if config and config.dir then
        outputs[config.dir] = beam
    end
    return outputs, 0
end

function Objects.applyMirror(config, inputs)
    inputs = inputs or {}
    local outputs = {}
    local redirect = config and config.orient and MIRROR_REDIRECT[config.orient]
    if redirect then
        for face, beam in pairs(inputs) do
            if beam then
                local exitFace = redirect[face]
                if exitFace then
                    outputs[exitFace] = {
                        r = beam.r or 0,
                        g = beam.g or 0,
                        b = beam.b or 0
                    }
                end
            end
        end
    end
    return outputs, 0
end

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

-- An orb adds up the light coming in and shares it equally between its arrows, so one
-- piece mixes, splits, or does both. Nothing is lost, and uneven beams just give an
-- uneven colour, which targets already score lower.
function Objects.applyOrb(config, inputs)
    inputs = inputs or {}
    local r, g, b = 0, 0, 0
    for _, face in ipairs(Objects.orbInputs(config)) do
        local beam = inputs[face]
        if beam then
            r, g, b = r + (beam.r or 0), g + (beam.g or 0), b + (beam.b or 0)
        end
    end
    local total, outputs = r + g + b, {}
    local arrows = config and config.outputs or {}
    if total > 0 then
        for _, face in ipairs(arrows) do
            outputs[face] = { r = r / #arrows, g = g / #arrows, b = b / #arrows }
        end
    end
    return outputs, total / MU.ORB
end

function Objects.applyPrism(config, inputs)
    inputs = inputs or {}
    local inputFace = config and config.inputFace
    local inBeam = inputFace and inputs[inputFace]
    local r = inBeam and (inBeam.r or 0) or 0
    local g = inBeam and (inBeam.g or 0) or 0
    local b = inBeam and (inBeam.b or 0) or 0

    local lambda_in = r + g + b
    local rho = lambda_in / MU.PRISM

    local outputs = {}
    local function addOutput(dir, cr, cg, cb)
        if not dir then return end
        if not outputs[dir] then
            outputs[dir] = { r = 0, g = 0, b = 0 }
        end
        outputs[dir].r = outputs[dir].r + cr
        outputs[dir].g = outputs[dir].g + cg
        outputs[dir].b = outputs[dir].b + cb
    end

    addOutput(config.outputR, r, 0, 0)
    addOutput(config.outputG, 0, g, 0)
    addOutput(config.outputB, 0, 0, b)

    return outputs, rho
end

-- Adds the power's brightness to the beam, in the beam's own colour whatever colour the
-- power is, up to twice the beam. Returns the power as a share of that, 0 to 1.
function Objects.applyBooster(config, inputs, boosterInCycle)
    inputs = inputs or {}
    local feedBeam = config and config.feedFace and inputs[config.feedFace]
    local I_feed = feedBeam and ((feedBeam.r or 0) + (feedBeam.g or 0) + (feedBeam.b or 0)) or 0

    local passBeam = config and config.passFace and inputs[config.passFace]
    local r_in = passBeam and (passBeam.r or 0) or 0
    local g_in = passBeam and (passBeam.g or 0) or 0
    local b_in = passBeam and (passBeam.b or 0) or 0
    local I_in = r_in + g_in + b_in
    local rho_feed = I_in > 0 and math.min(I_feed / I_in, 1.0) or 0

    -- A booster in a loop with its own light would never settle
    local inCycle = boosterInCycle or (config and config.boosterInCycle)
    if inCycle then rho_feed = 0 end
    local boost_factor = 1.0 + rho_feed

    local out = {
        r = r_in * boost_factor,
        g = g_in * boost_factor,
        b = b_in * boost_factor
    }

    local rho_booster = (I_in * boost_factor) / MU.BOOSTER

    local outputs = {}
    if config and config.exitFace then
        outputs[config.exitFace] = out
    end

    return outputs, rho_booster, rho_feed
end

function Objects.applyWall(inputs)
    return {}, 0
end

return {
    Type = ObjType,
    Dir  = Dir,
    MU   = MU,
    applySource   = Objects.applySource,
    applyMirror   = Objects.applyMirror,
    applyOrb      = Objects.applyOrb,
    orbInputs     = Objects.orbInputs,
    applyPrism    = Objects.applyPrism,
    applyBooster  = Objects.applyBooster,
    applyWall     = Objects.applyWall,
    MIRROR_REDIRECT = MIRROR_REDIRECT,
}

-- FILE: ~/love2d-iphone/game/chromatic/objects.lua

local Objects = {}

local ObjType = {
    SOURCE   = "SOURCE",
    MIRROR   = "MIRROR",
    SPLITTER = "SPLITTER",
    PRISM    = "PRISM",
    COMBINER = "COMBINER",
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
    SPLITTER = 4.0,
    PRISM    = 3.0,
    COMBINER = 5.0,
    BOOSTER  = 4.0,
    FEED     = 2.0,   -- booster feed capacity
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

local FACES = { "W", "S", "E", "N" }

-- A splitter has one input. A config that doesn't name it gets the first face that
-- isn't an output.
function Objects.splitterInput(config)
    if not config then return nil end
    if config.inputFace then return config.inputFace end
    for _, f in ipairs(FACES) do
        local isOut = false
        for _, o in ipairs(config.outputs or {}) do if o == f then isOut = true end end
        if not isOut then return f end
    end
    return nil
end

-- The other three faces, as light coming in at `face` sees them
function Objects.splitterFaces(face)
    local forward = Dir.opposite(face)
    return { L = Dir.rotateLeft(forward), F = forward, R = Dir.rotateRight(forward) }
end

function Objects.applySplitter(config, inputs)
    inputs = inputs or {}
    local outputsConfig = (config and config.outputs) or {}
    local face = Objects.splitterInput(config)
    local beam = face and inputs[face]
    local sum_r = beam and beam.r or 0
    local sum_g = beam and beam.g or 0
    local sum_b = beam and beam.b or 0

    local lambda_in = sum_r + sum_g + sum_b
    local rho = lambda_in / MU.SPLITTER
    local N = #outputsConfig

    if N == 0 or lambda_in == 0 then
        return {}, rho
    end

    local scale = (rho > 1.0) and (1.0 / (N * rho)) or (1.0 / N)
    local outputs = {}
    for _, outDir in ipairs(outputsConfig) do
        outputs[outDir] = {
            r = sum_r * scale,
            g = sum_g * scale,
            b = sum_b * scale
        }
    end
    return outputs, rho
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

-- Adds up whatever light arrives on its inputs, one beam or several. Nothing is lost
-- to uneven beams: they give an uneven colour, which targets already score lower.
function Objects.applyCombiner(config, inputs)
    inputs = inputs or {}
    local r, g, b = 0, 0, 0
    for _, face in ipairs((config and config.inputFaces) or {}) do
        local beam = inputs[face]
        if beam then
            r, g, b = r + (beam.r or 0), g + (beam.g or 0), b + (beam.b or 0)
        end
    end
    local outputs = {}
    if config and config.outputFace then
        outputs[config.outputFace] = { r = r, g = g, b = b }
    end
    return outputs, (r + g + b) / MU.COMBINER
end

function Objects.applyBooster(config, inputs, boosterInCycle)
    inputs = inputs or {}
    local feedBeam = config and config.feedFace and inputs[config.feedFace]
    local I_feed = feedBeam and ((feedBeam.r or 0) + (feedBeam.g or 0) + (feedBeam.b or 0)) or 0
    local rho_feed = math.min(I_feed / MU.FEED, 1.0)

    local passBeam = config and config.passFace and inputs[config.passFace]
    local r_in = passBeam and (passBeam.r or 0) or 0
    local g_in = passBeam and (passBeam.g or 0) or 0
    local b_in = passBeam and (passBeam.b or 0) or 0
    local I_in = r_in + g_in + b_in

    local inCycle = boosterInCycle or (config and config.boosterInCycle)
    local boost_factor = 1.0
    if not inCycle then
        boost_factor = math.min(1.0 + 1.0 * rho_feed, 2.0)
    end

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
    applySplitter = Objects.applySplitter,
    splitterInput = Objects.splitterInput,
    splitterFaces = Objects.splitterFaces,
    applyPrism    = Objects.applyPrism,
    applyCombiner = Objects.applyCombiner,
    applyBooster  = Objects.applyBooster,
    applyWall     = Objects.applyWall,
    MIRROR_REDIRECT = MIRROR_REDIRECT,
}

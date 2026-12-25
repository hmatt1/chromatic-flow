-- What is going on at a target, in terms a player can act on. Shared by the
-- board markers, the hints and the sounds so they always agree.

local Scoring = require "game.chromatic.scoring"

local Status = {}

local VISIBLE = 0.05
local DIRS = { "N", "E", "S", "W" }

local function intensity(b)
    return b and ((b.r or 0) + (b.g or 0) + (b.b or 0)) or 0
end

-- Beam keys per target, since this runs several times a frame
local keys = setmetatable({}, { __mode = "k" })
local function keysFor(hole)
    local k = keys[hole]
    if not k or k.x ~= hole.x or k.y ~= hole.y then
        k = { x = hole.x, y = hole.y }
        for _, d in ipairs(DIRS) do k[d] = hole.x .. "," .. hole.y .. "," .. d end
        keys[hole] = k
    end
    return k
end

-- Returns state, dir:
--   "lit"          scoring
--   "wrong_color"  light comes in the right way but doesn't match
--   "wrong_side"   light only arrives from another side; dir is its direction of travel
--   "idle"         no light
function Status.target(hole, beams)
    if not beams then return "idle" end
    local k = keysFor(hole)
    local beam = beams[k[hole.entryDir]]
    if beam and Scoring.scoreRate(beam, hole) > 0 then return "lit", hole.entryDir end
    if intensity(beam) > VISIBLE then return "wrong_color", hole.entryDir end
    for _, d in ipairs(DIRS) do
        if d ~= hole.entryDir and intensity(beams[k[d]]) > VISIBLE then return "wrong_side", d end
    end
    return "idle"
end

local NAMES = { { "r", "red" }, { "g", "green" }, { "b", "blue" } }

-- "red", or "red + green"
function Status.recipe(target)
    local out = {}
    for _, n in ipairs(NAMES) do
        if (target[n[1]] or 0) > 0 then out[#out + 1] = n[2] end
    end
    return table.concat(out, " + ")
end

return Status

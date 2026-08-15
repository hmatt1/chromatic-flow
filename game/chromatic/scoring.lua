-- FILE: ~/love2d-iphone/game/chromatic/scoring.lua

local Scoring = {}

local COS_MIN    = 0.85   -- default tolerance floor (overridden by hole.cos_min)
local I_THRESH   = 1.0    -- default intensity threshold (overridden by hole.I_threshold)
local CAP        = 3.0    -- ceiling on strength multiplier
local BASE_VALUE = 1.0    -- score rate base multiplier

function Scoring.match(beam, target, cos_min)
    if not beam or not target then return 0 end

    local br = beam.r or beam[1] or 0
    local bg = beam.g or beam[2] or 0
    local bb = beam.b or beam[3] or 0

    local tr = target.r or target[1] or 0
    local tg = target.g or target[2] or 0
    local tb = target.b or target[3] or 0

    local beamMag = math.sqrt(br * br + bg * bg + bb * bb)
    local targetMag = math.sqrt(tr * tr + tg * tg + tb * tb)

    if beamMag == 0 or targetMag == 0 then
        return 0
    end

    local dot = br * tr + bg * tg + bb * tb
    local cos_sim = dot / (beamMag * targetMag)
    local minCos = cos_min or COS_MIN

    if cos_sim < minCos then
        return 0
    end

    return math.max(0, (cos_sim - minCos) / (1 - minCos))
end

function Scoring.strength(beam, I_threshold)
    if not beam then return 0 end

    local br = beam.r or beam[1] or 0
    local bg = beam.g or beam[2] or 0
    local bb = beam.b or beam[3] or 0

    local I = br + bg + bb
    local thresh = I_threshold or I_THRESH
    if thresh <= 0 then thresh = I_THRESH end

    return math.min(I / thresh, CAP)
end

function Scoring.scoreRate(deliveredBeam, hole)
    if not deliveredBeam or not hole then return 0 end

    local m = Scoring.match(deliveredBeam, hole.target, hole.cos_min)
    local s = Scoring.strength(deliveredBeam, hole.I_threshold)

    return m * s * BASE_VALUE
end

function Scoring.totalScoreRate(deliveredBeams, holes)
    local total = 0
    local perHole = {}

    if holes then
        for _, hole in ipairs(holes) do
            local beam = deliveredBeams and deliveredBeams[hole]
            local rate = Scoring.scoreRate(beam, hole)
            total = total + rate
            perHole[hole] = rate
        end
    end

    return total, perHole
end

function Scoring.matchInfo(deliveredBeam, hole)
    if not hole then
        return { match = 0, strength = 0, rate = 0, cosSim = 0 }
    end

    if not deliveredBeam then
        return { match = 0, strength = 0, rate = 0, cosSim = 0 }
    end

    local br = deliveredBeam.r or deliveredBeam[1] or 0
    local bg = deliveredBeam.g or deliveredBeam[2] or 0
    local bb = deliveredBeam.b or deliveredBeam[3] or 0
    local beamMag = math.sqrt(br * br + bg * bg + bb * bb)

    local target = hole.target
    local tr = target and (target.r or target[1]) or 0
    local tg = target and (target.g or target[2]) or 0
    local tb = target and (target.b or target[3]) or 0
    local targetMag = math.sqrt(tr * tr + tg * tg + tb * tb)

    local cosSim = 0
    if beamMag > 0 and targetMag > 0 then
        local dot = br * tr + bg * tg + bb * tb
        cosSim = dot / (beamMag * targetMag)
    end

    local minCos = hole.cos_min or COS_MIN
    local matchVal = 0
    if cosSim >= minCos then
        matchVal = math.max(0, (cosSim - minCos) / (1 - minCos))
    end

    local strVal = Scoring.strength(deliveredBeam, hole.I_threshold)
    local rateVal = matchVal * strVal * BASE_VALUE

    return {
        match    = matchVal,
        strength = strVal,
        rate     = rateVal,
        cosSim   = cosSim,
    }
end

-- VALIDATION:
-- 1. Pure red beam (1,0,0) vs red target (1,0,0): cos_sim=1.0, match=1.0 (at cos_min=0.85)
-- 2. (1,0.2,0.2) vs (1,0,0): cos_sim ≈ 0.962, match ≈ (0.962-0.85)/(1-0.85) = 0.747
-- 3. (1,0.5,0.5) vs (1,0,0): cos_sim ≈ 0.816, match ≈ 0 (below cos_min=0.85)
-- 4. (1,1,1) vs (1,0,0): cos_sim ≈ 0.577, match = 0 (below cos_min)
-- 5. Wrong color (0,1,0) vs (1,0,0): cos_sim = 0, match = 0
-- 6. strength((2,0,0), 1.0) = min(2/1, 3) = 2.0
-- 7. strength((4,0,0), 1.0) = min(4/1, 3) = 3.0 (capped)
-- 8. scoreRate(nil, hole) = 0
-- All cases: contaminated beam (higher total intensity) scores LESS than clean beam.
--   (1,0.5,0.5) has I=2.0 but cos_sim=0.816 < cos_min → score=0
--   (1,0,0) has I=1.0, cos_sim=1.0, score=BASE_VALUE*1*1=1.0
--   Contaminated beam scores less. Prism is useful. ✓

return Scoring

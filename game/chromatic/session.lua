-- FILE: ~/love2d-iphone/game/chromatic/session.lua

local GAMMA_START      = 0.5    -- initial γ at session start
local GAMMA_RAMP       = 0.02   -- γ increase per second (linear ramp)
local T_COLLAPSE       = 5.0    -- seconds at ρ>=1 before vertex collapses
local SESSION_END_FRAC = 0.1    -- end when score_rate < this fraction of peak
local SESSION_END_HOLD = 10.0   -- seconds score must stay below threshold to end session
local PEAK_WINDOW      = 10.0   -- seconds over which rolling peak score is tracked

local Session = {}

function Session.new()
    return {
        gamma              = GAMMA_START,   -- current emission intensity
        elapsed            = 0,             -- total seconds elapsed
        totalScore         = 0,             -- running integral of score_rate * dt

        -- Rolling peak tracking (circular buffer of (time, rate) pairs)
        peakScore          = 0,             -- maximum total score_rate seen in last PEAK_WINDOW seconds
        scoreHistory       = {},            -- list of { t=elapsed, rate=totalScoreRate }

        -- Session end detection
        belowThresholdTime = 0,            -- seconds spent below SESSION_END_FRAC * peakScore
        heldPeak           = nil,          -- peak being compared against while below
        isOver             = false,

        -- Vertex collapse tracking
        -- Key: "x,y" string
        -- Value: { overloadTime=number, collapsed=false }
        vertexStates       = {},
    }
end

function Session.update(state, dt, totalScoreRate, rhoMap)
    -- 1. Advance time and gamma
    state.elapsed = state.elapsed + dt
    state.gamma = GAMMA_START + GAMMA_RAMP * state.elapsed

    -- 2. Accumulate total score
    state.totalScore = state.totalScore + totalScoreRate * dt

    -- 3. Update rolling peak score
    --    Add current reading to scoreHistory
    table.insert(state.scoreHistory, { t = state.elapsed, rate = totalScoreRate })
    --    Prune entries older than PEAK_WINDOW seconds
    local cutoff = state.elapsed - PEAK_WINDOW
    while #state.scoreHistory > 0 and state.scoreHistory[1].t < cutoff do
        table.remove(state.scoreHistory, 1)
    end
    --    Compute peak from remaining window
    local maxRate = 0
    for _, entry in ipairs(state.scoreHistory) do
        if entry.rate > maxRate then maxRate = entry.rate end
    end
    state.peakScore = maxRate

    -- 4. Session end detection
    --    End condition: score_rate < SESSION_END_FRAC * peakScore sustained for SESSION_END_HOLD seconds
    --    Only start counting after elapsed > 30 seconds (grace period to let player build network)
    --    The peak is held from the moment the score drops. Otherwise it would leave the
    --    window just as the countdown finished, and the session would never end.
    if not state.isOver then
        local peak = state.heldPeak or state.peakScore
        if peak > 0 and totalScoreRate < SESSION_END_FRAC * peak then
            state.heldPeak = peak
            if state.elapsed > 30 then
                state.belowThresholdTime = state.belowThresholdTime + dt
                if state.belowThresholdTime >= SESSION_END_HOLD then
                    state.isOver = true
                end
            end
        else
            state.heldPeak = nil
            state.belowThresholdTime = 0
        end
    end

    -- 5. Update vertex collapse tracking
    if rhoMap then
        for cellKey, data in pairs(rhoMap) do
            if not state.vertexStates[cellKey] then
                state.vertexStates[cellKey] = { overloadTime = 0, collapsed = false }
            end
            local vs = state.vertexStates[cellKey]
            if not vs.collapsed then
                if data.rho >= 1.0 then
                    vs.overloadTime = vs.overloadTime + dt
                    if vs.overloadTime >= T_COLLAPSE - 1e-9 then
                        vs.collapsed = true
                    end
                else
                    -- Reset timer if load drops below 1
                    vs.overloadTime = 0
                end
            end
        end
        -- Remove vertex states for cells no longer in rhoMap (object deleted)
        for cellKey in pairs(state.vertexStates) do
            if not rhoMap[cellKey] then
                state.vertexStates[cellKey] = nil
            end
        end
    end
end

-- Seconds until the session ends unless light scores again, or nil if it isn't
-- counting down.
function Session.timeLeft(state)
    if state.belowThresholdTime <= 0 then return nil end
    return math.max(0, SESSION_END_HOLD - state.belowThresholdTime)
end

function Session.getGamma(state)
    return state.gamma
end

function Session.isCollapsed(state, x, y)
    local key = x .. "," .. y
    local vs = state.vertexStates[key]
    return vs ~= nil and vs.collapsed
end

function Session.collapseProgress(state, x, y)
    local key = x .. "," .. y
    local vs = state.vertexStates[key]
    if not vs then
        return 0.0
    end
    if vs.collapsed then
        return 1.0
    end
    return math.min(vs.overloadTime / T_COLLAPSE, 1.0)
end

function Session.restoreVertex(state, x, y)
    local key = x .. "," .. y
    state.vertexStates[key] = nil
end

function Session.isVertexEffectivelyCollapsed(state, x, y, layout)
    return Session.isCollapsed(state, x, y)
end

return Session

-- VALIDATION:
-- 1. Gamma rises: after 10 seconds, gamma = 0.5 + 0.02*10 = 0.7
-- 2. After 100 seconds, gamma = 0.5 + 0.02*100 = 2.5
-- 3. Vertex at (3,5) with rho=1.2 for 5 seconds: collapseProgress reaches 1.0, collapsed=true
-- 4. Vertex at (3,5) with rho=0.8: overloadTime stays at 0 (never advances)
-- 5. Session with peakScore=10, current rate=0.5: threshold=1.0, rate < threshold -> counting
-- 6. Session never ends before elapsed > 30 seconds, even if rate=0
-- 7. restoreVertex: after calling, isCollapsed returns false, collapseProgress returns 0

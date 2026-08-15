-- FILE: ~/love2d-iphone/game/chromatic/particles.lua

local MAX_PARTICLES      = 500   -- hard cap on pool size
local OVERLOAD_RATE      = 8     -- overload burst particles per second per S_i unit
local OVERLOAD_LIFE      = 0.35  -- seconds per overload particle
local OVERLOAD_SPEED_BASE = 40   -- px/s base outward speed
local OVERLOAD_SPEED_S   = 20    -- extra px/s per S_i unit
local STARVATION_LIFE    = 0.6   -- seconds per starvation particle
local STARVATION_SPEED   = 30    -- px/s inward radial speed
local STARVATION_RADIUS  = 24    -- starting radius for starvation ring
local TRAIL_LIFE         = 0.25  -- seconds per beam trail particle
local TRAIL_SPEED        = 15    -- px/s along beam direction
local TRAIL_RATE         = 4     -- trail particles per cell per frame (before I scaling)

local Particles = {}
local _pool = {}    -- flat array of particle tables, reused

local function _rnd(lo, hi)
    if love and love.math and love.math.random then
        return lo + love.math.random() * (hi - lo)
    end
    return (lo + hi) / 2
end

local function _getSlot()
    for i = 1, #_pool do
        if not _pool[i].alive then return _pool[i] end
    end
    if #_pool < MAX_PARTICLES then
        local p = {}
        _pool[#_pool + 1] = p
        return p
    end
    return nil   -- pool full, drop particle
end

function Particles.update(dt)
    for i = 1, #_pool do
        local p = _pool[i]
        if p.alive then
            p.t = p.t + dt
            p.x = p.x + p.vx * dt
            p.y = p.y + p.vy * dt
            if p.t >= p.maxLife then
                p.alive = false
            end
        end
    end
end

function Particles.addOverloadBurst(cx, cy, S_i, dt)
    local count = math.floor(OVERLOAD_RATE * S_i * dt + 0.5)
    count = math.max(0, math.min(count, 4))
    for _ = 1, count do
        local p = _getSlot()
        if not p then break end

        local theta = _rnd(0, math.pi * 2)
        local speed = OVERLOAD_SPEED_BASE + OVERLOAD_SPEED_S * math.min(S_i, 10)
        local t_color = math.min(S_i / 10, 1)

        p.x = cx
        p.y = cy
        p.vx = math.cos(theta) * speed
        p.vy = math.sin(theta) * speed
        p.maxLife = OVERLOAD_LIFE
        p.t = 0
        p.alive = true
        p.kind = "overload"
        p.r = 1.0
        p.g = 0.7 + (0.1 - 0.7) * t_color
        p.b = 0.1 + (0.0 - 0.1) * t_color
        p.alpha0 = 0.85
        p.size = _rnd(2, 4)
    end
end

function Particles.addStarvationRing(cx, cy, starve_level, dt)
    local count = math.floor(starve_level * 3 * dt + 0.5)
    count = math.max(0, math.min(count, 2))
    for _ = 1, count do
        local p = _getSlot()
        if not p then break end

        local theta = _rnd(0, math.pi * 2)
        p.x = cx + math.cos(theta) * STARVATION_RADIUS
        p.y = cy + math.sin(theta) * STARVATION_RADIUS
        p.vx = -math.cos(theta) * STARVATION_SPEED
        p.vy = -math.sin(theta) * STARVATION_SPEED
        p.maxLife = STARVATION_LIFE
        p.t = 0
        p.alive = true
        p.kind = "starvation"
        p.r = 0.2 + starve_level * 0.2
        p.g = 0.1
        p.b = 0.3 + starve_level * 0.2
        p.alpha0 = 0.7 * starve_level
        p.size = _rnd(2, 3)
    end
end

function Particles.addBeamTrail(x1, y1, x2, y2, beam_r, beam_g, beam_b, I, dt)
    local count = math.floor(TRAIL_RATE * math.min(I, 3) * dt + 0.5)
    count = math.max(0, math.min(count, 3))
    for _ = 1, count do
        local p = _getSlot()
        if not p then break end

        local t = _rnd(0, 1)
        local px = x1 + (x2 - x1) * t
        local py = y1 + (y2 - y1) * t
        local dx = x2 - x1
        local dy = y2 - y1
        local len = math.sqrt(dx * dx + dy * dy)
        local dx_n, dy_n = 0, 0
        if len > 0 then
            dx_n = dx / len
            dy_n = dy / len
        end
        local perpX, perpY = -dy_n, dx_n
        local rnd_perp = _rnd(-0.3, 0.3)

        p.x = px
        p.y = py
        p.vx = (dx_n + rnd_perp * perpX) * TRAIL_SPEED
        p.vy = (dy_n + rnd_perp * perpY) * TRAIL_SPEED
        p.maxLife = TRAIL_LIFE
        p.t = 0
        p.alive = true
        p.kind = "trail"
        p.r = math.min(beam_r, 1)
        p.g = math.min(beam_g, 1)
        p.b = math.min(beam_b, 1)
        p.alpha0 = math.min(I * 0.4 + 0.2, 0.8)
        p.size = _rnd(1.5, 3)
    end
end

function Particles.draw()
    love.graphics.push("all")
    for i = 1, #_pool do
        local p = _pool[i]
        if p.alive then
            local life_frac = 1 - (p.t / p.maxLife)
            if life_frac > 0 then
                local alpha = p.alpha0 * life_frac
                love.graphics.setColor(p.r, p.g, p.b, alpha)
                love.graphics.circle("fill", p.x, p.y, p.size * life_frac)
            end
        end
    end
    love.graphics.pop()
end

function Particles.clear()
    for i = 1, #_pool do
        _pool[i].alive = false
    end
end

function Particles.count()
    local n = 0
    for i = 1, #_pool do
        if _pool[i].alive then
            n = n + 1
        end
    end
    return n
end

return Particles

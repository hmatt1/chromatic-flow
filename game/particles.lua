-- Sparks for Chromatic Flow. Positions are in cells, not pixels, so they stay
-- put on the board while it pans and zooms.

local MAX = 240

local Particles = {}
local pool, free = {}, {}

local function rnd(lo, hi)
    local r = (love and love.math and love.math.random) and love.math.random() or math.random()
    return lo + r * (hi - lo)
end

local function spawn(x, y, vx, vy, life, size, c, alpha)
    local p = table.remove(free)
    if not p then
        if #pool >= MAX then return end
        p = {}
        pool[#pool + 1] = p
    end
    p.x, p.y, p.vx, p.vy = x, y, vx, vy
    p.life, p.t, p.size, p.c, p.a = life, 0, size, c, alpha or 1
    p.alive = true
end

-- Sparks thrown out in every direction
function Particles.burst(x, y, c, n, speed)
    speed = speed or 2.2
    for _ = 1, n or 10 do
        local a, v = rnd(0, math.pi * 2), rnd(speed * 0.4, speed)
        spawn(x, y, math.cos(a) * v, math.sin(a) * v, rnd(0.35, 0.7), rnd(0.04, 0.08), c)
    end
end

-- Sparks that leave a circle in every direction, one in each of n equal parts of it.
-- how: { from, slow, fast, short, long, small, big, alpha, even }: the circle's radius in cells;
-- speed, life and size between these; even: exactly the same distance apart
function Particles.ring(x, y, c, n, how, strength)
    for i = 1, n do
        local a, v = (i - (how.even and 0.5 or rnd(0, 1))) / n * math.pi * 2, rnd(how.slow, how.fast)
        spawn(x + math.cos(a) * how.from, y + math.sin(a) * how.from, math.cos(a) * v, math.sin(a) * v,
            rnd(how.short, how.long), rnd(how.small, how.big), c, how.alpha * strength)
    end
end

-- A steady trickle; rate is sparks per second
function Particles.trickle(x, y, c, rate, dt, strength)
    if rnd(0, 1) < rate * dt then
        local a = rnd(0, math.pi * 2)
        local v = rnd(0.4, 1.0)
        spawn(x + math.cos(a) * 0.36, y + math.sin(a) * 0.36,
            math.cos(a) * v, math.sin(a) * v, rnd(0.4, 0.8), rnd(0.025, 0.05), c, 0.8 * (strength or 1))
    end
end

-- Drops of light from where a beam, coming along (dx, dy), runs into another one: out to both sides
-- and a little back to where it came from. rate as above
function Particles.spray(x, y, dx, dy, c, rate, dt, strength)
    if rnd(0, 1) < rate * dt then
        local side, out, back = rnd(0, 1) < 0.5 and -1 or 1, rnd(0.9, 2.1), rnd(0.25, 0.9)
        spawn(x - dx * 0.06 - dy * side * 0.16, y - dy * 0.06 + dx * side * 0.16,
            -dx * back - dy * side * out, -dy * back + dx * side * out,
            rnd(0.30, 0.60), rnd(0.035, 0.065), c, 0.9 * (strength or 1))
    end
end

function Particles.update(dt)
    local drag = math.exp(-2.5 * dt)
    for i = 1, #pool do
        local p = pool[i]
        if p.alive then
            p.t = p.t + dt
            p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
            p.vx, p.vy = p.vx * drag, p.vy * drag
            if p.t >= p.life then
                p.alive = false
                free[#free + 1] = p
            end
        end
    end
end

-- cam: { x, y, cs }
function Particles.draw(cam)
    love.graphics.push("all")
    love.graphics.setBlendMode("add")
    for i = 1, #pool do
        local p = pool[i]
        if p.alive then
            local k = 1 - p.t / p.life
            love.graphics.setColor(p.c[1], p.c[2], p.c[3], p.a * k * k)
            love.graphics.circle("fill", cam.x + p.x * cam.cs, cam.y + p.y * cam.cs, p.size * k * cam.cs)
        end
    end
    love.graphics.pop()
end

function Particles.clear()
    for i = 1, #pool do
        if pool[i].alive then
            pool[i].alive = false
            free[#free + 1] = pool[i]
        end
    end
end

function Particles.count()
    local n = 0
    for i = 1, #pool do if pool[i].alive then n = n + 1 end end
    return n
end

return Particles

-- Sparks for Chromatic Flow. Positions are in cells, not pixels, so they stay
-- put on the board while it pans and zooms.

local MAX = 240

local Particles = {}
local pool, free = {}, {}

local function rnd(lo, hi)
    local r = (love and love.math and love.math.random) and love.math.random() or math.random()
    return lo + r * (hi - lo)
end

-- drag: how quickly it slows down
local function spawn(x, y, vx, vy, life, size, c, alpha, drag)
    local p = table.remove(free)
    if not p then
        if #pool >= MAX then return end
        p = {}
        pool[#pool + 1] = p
    end
    p.x, p.y, p.vx, p.vy = x, y, vx, vy
    p.life, p.t, p.size, p.c, p.a = life, 0, size, c, alpha or 1
    p.drag, p.alive = drag or 2.5, true
end

-- Sparks that leave a circle in every direction, one in each of n equal parts of it.
-- how: { from, slow, fast, short, long, small, big, alpha }: the circle's radius in cells;
-- speed, life and size between these
function Particles.ring(x, y, c, n, how, strength)
    for i = 1, n do
        local a, v = (i - 0.5) / n * math.pi * 2, rnd(how.slow, how.fast)
        spawn(x + math.cos(a) * how.from, y + math.sin(a) * how.from, math.cos(a) * v, math.sin(a) * v,
            rnd(how.short, how.long), rnd(how.small, how.big), c, how.alpha * strength)
    end
end

-- Drops of light from where a beam, coming along (dx, dy), runs into another one: out to both sides
-- and a little back to where it came from. They slow down soon, hang there and go out. chance: of one in
-- this frame
function Particles.spray(x, y, dx, dy, c, chance, strength)
    if chance > 0 and rnd(0, 1) < chance then
        local side, out = rnd(0, 1) < 0.5 and -1 or 1, rnd(1.2, 2.6)
        local back, from = out * rnd(0.15, 0.55), rnd(0.14, 0.38)
        spawn(x - dx * 0.06 - dy * side * from, y - dy * 0.06 + dx * side * from,
            -dx * back - dy * side * out, -dy * back + dx * side * out,
            rnd(0.50, 0.95), rnd(0.020, 0.045), c, 0.9 * (strength or 1), 6)
    end
end

function Particles.update(dt)
    for i = 1, #pool do
        local p = pool[i]
        if p.alive then
            p.t = p.t + dt
            p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
            local slower = math.exp(-p.drag * dt)
            p.vx, p.vy = p.vx * slower, p.vy * slower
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

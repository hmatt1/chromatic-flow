-- How the circle of the levels turns under a finger, like the dial of an old phone: one to one with it, into
-- place when it lets go, some levels on after a flick. The arrow stays where it is.
--
-- A dial has at, the place in the circle that is at the arrow, 1 to 10 and anything between. While it turns it
-- may run past either end; at rest it is a whole number again. to: where it comes to rest. notch: the level
-- that is at the arrow. No drawing here, and nothing about levels.

local Dial = {}

local N = require("game.level_book").PER_CHAPTER
Dial.STEP = 2 * math.pi / N                 -- from one level to the next

local NOTCH = 0.56                          -- a little past halfway, so that it doesn't flicker between two
local FLICK, CARRY, FURTHEST = 3, 0.24, 6   -- levels a second that count as a flick; how many seconds of it go on; levels at most
local TRAIL = 0.07                          -- how long back a flick is measured, in seconds
local SWING = 0.42                          -- it comes to rest from this far when the screen opens: that is how one sees that it turns
-- How it comes to rest: how stiff, and how little it swings, 1 being not at all
local HOW = { settle = { 24, 0.55 }, go = { 20, 0.78 }, flick = { 11, 0.82 }, open = { 13, 0.55 }, calm = { 45, 1 } }

function Dial.wrap(i) return (math.floor(i + 0.5) - 1) % N + 1 end

-- swing: it has just been opened, and shows that it turns
function Dial.start(d, i, swing)
    d.at, d.to, d.notch, d.v, d.how, d.held = i + (swing and SWING or 0), i, i, 0, "open", false
end

function Dial.hold(d)
    d.held, d.v, d.from, d.age, d.trail = true, 0, d.at, 0, {}
end

-- angle: how far around the finger has gone since then, clockwise
function Dial.turn(d, angle) d.at = d.from - angle / Dial.STEP end

-- still: without a flick
function Dial.release(d, still)
    if not d.held then return end
    d.held, d.how, d.to = false, "settle", math.floor(d.at + 0.5)
    local first = d.trail[1]
    local v = first and (d.at - first.at) / math.max(1 / 60, d.age - first.age) or 0
    if still or math.abs(v) < FLICK then return end
    local way = v > 0 and 1 or -1
    local far = math.max(-FURTHEST, math.min(FURTHEST, v * CARRY))
    local to = math.floor(d.at + far + 0.5)
    if (to - d.notch) * way < 1 then to = d.notch + way end
    d.v, d.to, d.how = v, to, "flick"
end

-- To another place, the short way
function Dial.go(d, i)
    d.held, d.how = false, "go"
    d.to = i + N * math.floor((d.at - i) / N + 0.5)
end

function Dial.coasts(d) return d.how == "flick" and not d.held and d.at ~= d.to end

-- How many notches it has passed since this was asked the last time
function Dial.notches(d)
    local n = 0
    while d.at - d.notch > NOTCH do d.notch = d.notch + 1; n = n + 1 end
    while d.at - d.notch < -NOTCH do d.notch = d.notch - 1; n = n + 1 end
    return n
end

-- Returns whether it has just come to rest
function Dial.update(d, dt, calm)
    if d.held then
        d.age = d.age + dt
        d.trail[#d.trail + 1] = { age = d.age, at = d.at }
        while #d.trail > 2 and d.age - d.trail[2].age >= TRAIL do table.remove(d.trail, 1) end
        return false
    elseif d.at == d.to then return false end
    local how = HOW[calm and "calm" or d.how]
    local steps = math.ceil(dt * 240)
    for _ = 1, steps do
        d.v = d.v + (-how[1] ^ 2 * (d.at - d.to) - 2 * how[2] * how[1] * d.v) * dt / steps
        d.at = d.at + d.v * dt / steps
    end
    if math.abs(d.at - d.to) > 0.004 or math.abs(d.v) > 0.05 then return false end
    local i = Dial.wrap(d.to)                -- at rest it counts from 1 to 10 again
    d.at, d.to, d.notch, d.v = i, i, i, 0
    return true
end

return Dial

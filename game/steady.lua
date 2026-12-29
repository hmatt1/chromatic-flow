-- Light that changes too quickly for the eye is seen as one even glow, as real light is. A machine of the player's own can beat as fast
-- as it likes, and goes on doing so; what is shown of it never flashes more than three times a second, which is dangerous for some
-- people (rule E3). Only for the picture: the rules, the rings and the sounds know the light as it is.
-- No level gets there; in the sandbox it takes a chain of Boosts built for it.

local Steady = {}
Steady.__index = Steady

local TURNS, WITHIN = 4, 0.75       -- so many times up or down within so many seconds is too quick: two flashes, and the third may be the change to the glow
local CALM = 1.1                    -- seconds: with fewer than that in here it may be seen as it is again
local STEP = 0.10                   -- of what can be seen: less is no change
local EVEN, BACK = 0.8, 0.5         -- seconds the glow is the middle of, and that it takes until the light is seen as it is again

local seen = setmetatable({}, { __mode = "k" })          -- glass -> as it is shown, while that is something else
function Steady.glass(glass) return glass and seen[glass] or glass end

-- The light at the sides of a piece as it is shown: what comes in, what goes out, as in solver.lua
function Steady.light(node)
    local s = node.steady
    if s and s.stamp == node.shownAt then return node.shownIn, node.shownOut end
    return node.i, node.o
end

function Steady.new() return setmetatable({ rays = {}, glass = setmetatable({}, { __mode = "k" }), time = 0, stamp = 0 }, Steady) end

local function new(r, g, b)
    local t = { r = r, g = g, b = b, lr = r, lg = g, lb = b, k = 0, still = true }
    for i = 1, 4 do t[i] = { turns = {}, n = 0 } end
    return t
end

-- How much of it one sees: the second light as bright as the first adds less
local function sight(x) return x / (x + 0.4) end
-- Is that a change one can see, anywhere on its way? Strong light hides a change that is plain further on, where less of it is left.
-- least: how much of it is left at the end. It is plainest where the middle of the two is 0.4
local function differ(a, b, least)
    local f = 0.4 / math.sqrt(a * b + 1e-12)
    f = f > 1 and 1 or f < least and least or f
    return math.abs(sight(a * f) - sight(b * f)) > STEP
end

-- One thing one can see of a light, over time. Returns when the oldest of the latest TURNS turns was, or nil
local function follow(s, v, now, least, edit)
    if not s.far then s.far, s.up = v, true
    elseif edit or s.up == (v > s.far) then s.far = v
    elseif differ(v, s.far, least) then
        s.up, s.far = not s.up, v
        s.n = s.n % TURNS + 1
        s.turns[s.n] = now
    end
    return s.turns[s.n % TURNS + 1]
end

-- t: what is known of this light. edit: the player has just changed the board: that is no flash. Returns true if it isn't shown as it
-- is; then t.r, t.g, t.b is what to show, by t.k of it
local function watch(t, r, g, b, dt, now, least, edit)
    if t.still and r == t.lr and g == t.lg and b == t.lb then return false end
    t.lr, t.lg, t.lb = r, g, b
    local quick, calm = false, true
    for i = 1, 4 do
        local at = follow(t[i], i == 1 and r or i == 2 and g or i == 3 and b or 0.21 * r + 0.72 * g + 0.07 * b, now, least, edit)
        if at and now - at < WITHIN then quick = true end
        if at and now - at < CALM then calm = false end
    end
    local a = 1 - math.exp(-dt / EVEN)
    t.r, t.g, t.b = t.r + (r - t.r) * a, t.g + (g - t.g) * a, t.b + (b - t.b) * a
    if quick then t.k = 1 elseif calm then t.k = math.max(0, t.k - dt / BACK) end
    t.still = t.k == 0 and math.abs(t.r - r) + math.abs(t.g - g) + math.abs(t.b - b) < 1e-4
    return t.k > 0
end

-- The light at the sides of a piece, to be shown another way
local function sides(self, node)
    if node.steady ~= self or node.shownAt ~= self.stamp then
        node.steady, node.shownAt = self, self.stamp
        node.shownIn, node.shownOut = node.shownIn or {}, node.shownOut or {}
        for f = 1, 12 do node.shownIn[f], node.shownOut[f] = node.i[f], node.o[f] end
    end
    return node.shownIn, node.shownOut
end

-- Once in every picture, after everybody who needs the light as it is. dt: seconds since the last time.
-- ahead: only what would be, see scene.lua: its glass is that of the real board, and looked after there
function Steady:show(machine, dt, ahead)
    local now = self.time + dt
    self.time, self.stamp = now, self.stamp + 1
    if not machine.changes then
        if self.machine then self.machine, self.rays = nil, {} end
        return
    end
    local edit = machine ~= self.machine
    if edit then                                 -- what is still there goes on
        local rays = {}
        for _, ray in ipairs(machine.rays) do rays[ray.key] = self.rays[ray.key] end
        self.machine, self.rays = machine, rays
    end
    for n = 1, #machine.rays do
        local ray = machine.rays[n]
        local o, at, fade = ray.node.o, ray.at, ray.fade
        local r, g, b = o[at + 1], o[at + 2], o[at + 3]
        local t = self.rays[ray.key]
        if not t then t = new(r, g, b); self.rays[ray.key] = t end
        if watch(t, r, g, b, dt, now, fade[#fade] or 1, edit) then
            local k = t.k
            r, g, b = r + (t.r - r) * k, g + (t.g - g) * k, b + (t.b - b) * k
            for i = 1, #ray.beams do
                local beam, f = ray.beams[i], fade[i]
                beam.r, beam.g, beam.b = r * f, g * f, b * f
            end
            local _, out = sides(self, ray.node)
            out[at + 1], out[at + 2], out[at + 3] = r, g, b
            if ray.target then
                local into, to, f = sides(self, ray.target), ray.into, ray.factor
                into[to + 1], into[to + 2], into[to + 3] = r * f, g * f, b * f
            end
        end
    end
    if ahead then return end
    for n = 1, #machine.nodes do
        local glass = machine.nodes[n].type == "BOOSTER" and machine.nodes[n].cell.glass
        if glass then
            local t = self.glass[glass]
            if not t then t = new(glass.r, glass.g, glass.b); self.glass[glass] = t end
            if watch(t, glass.r, glass.g, glass.b, dt, now, 1, edit) then
                local s, k = seen[glass] or {}, t.k
                s.r, s.g, s.b = glass.r + (t.r - glass.r) * k, glass.g + (t.g - glass.g) * k, glass.b + (t.b - glass.b) * k
                seen[glass] = s
            else seen[glass] = nil end
        end
    end
end

return Steady
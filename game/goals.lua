-- What a level asks for: target rings, and whether the light reaching them will do.
--
-- A ring is { x, y, entryDir, target = { r, g, b }, match, min, flashes, within }. entryDir is
-- the way light travels as it goes in. match is how close the color must be. min is how
-- bright it must be, if more than just visible. flashes is how many times it must light up
-- by itself, for a ring that wants a rhythm, and within is how many seconds that may take.
--
-- A ring with an order, a list of targets, wants one color after the other. Each fills a part
-- of it, and stays, whatever is changed on the board meanwhile: it is about what the board
-- does from one change to the next. Its target is the color it has, or else the one it
-- wants now. If it has flashes as well, the colors have to take turns by themselves: it starts
-- over after every change, as rings with flashes do, and is lit by any of its colors.

local Objects = require "game.objects"

local Goals = {}
Goals.__index = Goals

Goals.MATCH  = 0.96     -- how close the color must be, as the cosine between the two
Goals.FAINT  = 0.10     -- light weaker than this doesn't light a ring
Goals.HOLD   = 0.35     -- seconds every ring must stay satisfied together: as long as one takes to accept light
Goals.AHEAD  = 10 / Objects.Rules.SPEED       -- and its light has to last for as long as this, see stays() below
Goals.BRIGHT = 1.5      -- a ring that needs this much needs more than one Light gives

local VISIBLE = 0.05
local DIRS = { "N", "E", "S", "W" }

local function intensity(b) return b and b.r + b.g + b.b or 0 end

-- How well the color of a beam fits a target, up to 1
local function likeness(beam, target)
    local a = math.sqrt(beam.r ^ 2 + beam.g ^ 2 + beam.b ^ 2)
    local b = math.sqrt(target.r ^ 2 + target.g ^ 2 + target.b ^ 2)
    if a == 0 or b == 0 then return 0 end
    return (beam.r * target.r + beam.g * target.g + beam.b * target.b) / (a * b)
end

function Goals.need(ring) return ring.min or Goals.FAINT end

-- Beam keys per ring, since this runs several times a frame
local keys = setmetatable({}, { __mode = "k" })
function Goals.keys(ring)
    local k = keys[ring]
    if not k or k.x ~= ring.x or k.y ~= ring.y then
        k = { x = ring.x, y = ring.y }
        for _, d in ipairs(DIRS) do k[d] = ring.x .. "," .. ring.y .. "," .. d end
        keys[ring] = k
    end
    return k
end

-- What is going on at a ring, and the way the light in question travels:
--   "lit", "faint" (right color, not bright enough), "wrong_color",
--   "wrong_side" (light only comes from another side), "idle" (no light)
function Goals.state(ring, beams)
    if not beams then return "idle" end
    local k = Goals.keys(ring)
    local beam = beams[k[ring.entryDir]]
    local I = intensity(beam)
    if I > VISIBLE then
        if likeness(beam, ring.target) < (ring.match or Goals.MATCH) then return ring.passing and "faint" or "wrong_color", ring.entryDir end
        return I >= Goals.need(ring) and "lit" or "faint", ring.entryDir
    end
    for _, d in ipairs(DIRS) do
        if d ~= ring.entryDir and intensity(beams[k[d]]) > VISIBLE then return "wrong_side", d end
    end
    return "idle"
end

function Goals.beamAt(ring, beams) return beams and beams[Goals.keys(ring)[ring.entryDir]] end

-- ── Watching a level ─────────────────────────────────────────────────────────

-- Follows every ring of a level while its machine runs
function Goals.new(rings)
    local self = setmetatable({ rings = rings, hold = Goals.HOLD, times = {}, on = {}, marks = {} }, Goals)
    self:reset(true)
    return self
end

-- Called after every change to the board, so flashes can't be made by hand. all: everything
-- starts over, rings with an order too. They also do once the level has been solved.
function Goals:reset(all)
    all = all or self.solved
    self.held, self.solved, self.clock = 0, false, 0
    for _, ring in ipairs(self.rings) do
        if all or not ring.order or ring.flashes then self.times[ring], self.on[ring], ring.passing, ring.seen = {}, nil, nil, nil end
        if all and ring.order then ring.target = ring.order[1] end
        -- What it has stays, but it isn't news: that was before the clock started over
        for i in ipairs(self.times[ring]) do self.times[ring][i] = -1 end
    end
end

-- What a ring wants next: a target, or nil if it only ever wants the one it has
function Goals:wants(ring)
    return ring.order and ring.order[math.min(#self.times[ring] + 1, #ring.order)] or nil
end

-- How many flashes or colors of a ring count so far
function Goals:count(ring) return #self.times[ring] end

-- One more counts just now. For whoever tells of it: n: how many have since this board is watched, also those that didn't last;
-- target: its color. The length of the list alone doesn't say, for one can run out in the step in which another comes
local function mark(self, ring)
    local m = self.marks[ring] or { n = 0 }
    self.marks[ring] = m
    m.n, m.target = m.n + 1, ring.target
end

function Goals:satisfied(ring)
    if ring.flashes or ring.order then return self:count(ring) >= (ring.flashes or #ring.order) end
    return self.on[ring] == true
end

-- A Boost that is moved or turned keeps the color in its glass, and that can light a ring for some
-- seconds without anything filling it any more. That is no answer, and nobody should have to wait until
-- it has faded. So the machine runs ahead, a part of the way in every step until HOLD is over, and the
-- rings have to be lit all along. In all the boards we tried, the light of an answer stays for good, and
-- what is left in a glass is gone after 1.4 seconds at most. What a ring has counted stays counted.
local function stays(self, machine, dt)
    if self.held == 0 then
        machine:remember()
        self.seen, self.fades = 0, false
    end
    if self.fades or self.seen >= Goals.AHEAD then return not self.fades end
    machine:swap()
    for _ = 1, math.ceil(Goals.AHEAD / self.hold) do
        machine:step(dt)
        self.seen = self.seen + dt
        for _, ring in ipairs(self.rings) do
            if not ring.flashes and not ring.order and Goals.state(ring, machine.beams) ~= "lit" then self.fades = true end
        end
        if self.fades then break end
    end
    machine:swap()
    return not self.fades and self.seen >= Goals.AHEAD
end

-- A ring whose colors take turns: which of them is there now, if it isn't the one it had. The glimpse of a mix on
-- the way from one to the other isn't wrong, see state(). lit: is it the one it wants?
local GLIMPSE = 0.7 / Objects.Rules.SPEED
function Goals:turn(ring, beams, lit)
    ring.passing = nil
    for i = 1, lit and 0 or #ring.order do
        ring.target = ring.order[i]
        lit = Goals.state(ring, beams) == "lit"
        if lit then break end
    end
    if not lit then
        ring.target = self:wants(ring)
        ring.passing = #self.times[ring] > 0 and ring.seen and self.clock - ring.seen < GLIMPSE or nil          -- a small board has counted, but seen nothing yet
    end
    return lit
end

-- Runs once per step of the machine. ready: false while something besides the rings is
-- still to do. machine: the one these beams belong to. Without it, light counts that won't last.
-- Returns true at the moment the level is solved.
function Goals:update(beams, dt, ready, machine)
    local all, steady = #self.rings > 0 and ready ~= false, false
    self.clock = self.clock + dt
    for _, ring in ipairs(self.rings) do
        local state, was = Goals.state(ring, beams), self.on[ring]
        local lit = state == "lit"
        if ring.order and not lit then            -- has it gone over to the next color?
            ring.target = self:wants(ring)
            lit = Goals.state(ring, beams) == "lit"
            if ring.flashes then lit = self:turn(ring, beams, lit) end
        end
        if ring.order and lit then ring.seen = self.clock end
        if ring.order and lit and ring.target == self:wants(ring) and #self.times[ring] < #ring.order then
            table.insert(self.times[ring], self.clock)
            mark(self, ring)
        end
        if ring.flashes and not ring.order then
            -- A flash ends only once it is clearly darker, so flickering at the edge isn't many
            if was and state == "faint" and intensity(Goals.beamAt(ring, beams)) > Goals.need(ring) * 0.6 then lit = true end
            local times = self.times[ring]
            if #times < ring.flashes then
                if lit and was == false then
                    times[#times + 1] = self.clock
                    mark(self, ring)
                end
                if ring.within and times[1] and self.clock - times[1] > ring.within then table.remove(times, 1) end
            end
        end
        self.on[ring] = lit
        all = all and self:satisfied(ring)
        steady = steady or not ring.flashes and not ring.order
    end
    local sure = not (all and steady and machine and machine.changes) or self.solved or stays(self, machine, dt)
    self.held = all and self.held + dt or 0
    local solved = sure and self.held >= self.hold - 1e-9
    local now = solved and not self.solved
    self.solved = self.solved or solved
    return now
end

return Goals

-- What a level asks for: target rings, and whether the light reaching them will do.
--
-- A ring is { x, y, entryDir, target = { r, g, b }, match, min, flashes, within }. entryDir is
-- the way light travels as it goes in. match is how close the color must be. min is how
-- bright it must be, if more than just visible. flashes is how many times it must light up
-- by itself, for a ring that wants a rhythm, and within is how many seconds that may take.

local Goals = {}
Goals.__index = Goals

Goals.MATCH  = 0.96     -- how close the color must be, as the cosine between the two
Goals.FAINT  = 0.10     -- light weaker than this doesn't light a ring
Goals.HOLD   = 1.2      -- seconds every ring must stay satisfied together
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
local function keysFor(ring)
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
    local k = keysFor(ring)
    local beam = beams[k[ring.entryDir]]
    local I = intensity(beam)
    if I > VISIBLE then
        if likeness(beam, ring.target) < (ring.match or Goals.MATCH) then return "wrong_color", ring.entryDir end
        return I >= Goals.need(ring) and "lit" or "faint", ring.entryDir
    end
    for _, d in ipairs(DIRS) do
        if d ~= ring.entryDir and intensity(beams[k[d]]) > VISIBLE then return "wrong_side", d end
    end
    return "idle"
end

function Goals.beamAt(ring, beams) return beams and beams[keysFor(ring)[ring.entryDir]] end

local CHANNELS = { { "r", "red" }, { "g", "green" }, { "b", "blue" } }

-- "red", or "red + green"
function Goals.recipe(target)
    local out = {}
    for _, n in ipairs(CHANNELS) do
        if target[n[1]] > 0 then out[#out + 1] = n[2] end
    end
    return table.concat(out, " + ")
end

-- What to change about light of the wrong color, in a few words
function Goals.advice(beam, target)
    local strongest, wanted = 0, 0
    for _, n in ipairs(CHANNELS) do
        strongest, wanted = math.max(strongest, beam[n[1]]), math.max(wanted, target[n[1]])
    end
    -- A color that shouldn't be there at all comes first, then the one furthest behind
    local worst, name = 0, nil
    for _, n in ipairs(CHANNELS) do
        if target[n[1]] == 0 and beam[n[1]] / strongest > math.max(worst, 0.05) then worst, name = beam[n[1]] / strongest, n[2] end
    end
    if name then return "no " .. name end
    local most = 0
    for _, n in ipairs(CHANNELS) do
        if target[n[1]] > 0 then most = math.max(most, beam[n[1]] * wanted / target[n[1]]) end
    end
    for _, n in ipairs(CHANNELS) do
        if target[n[1]] > 0 then
            local behind = 1 - beam[n[1]] * wanted / target[n[1]] / most
            if behind > worst then worst, name = behind, n[2] end
        end
    end
    return "more " .. (name or Goals.recipe(target))
end

local NAMES = {
    ["100"] = "red", ["010"] = "green", ["001"] = "blue", ["110"] = "yellow", ["101"] = "magenta",
    ["011"] = "cyan", ["111"] = "white", ["210"] = "orange", ["102"] = "violet",
}
function Goals.colorName(t) return NAMES[t.r .. t.g .. t.b] or Goals.recipe(t) end

local SIDE = { N = "below", S = "above", E = "the left", W = "the right" }

-- A ring in one line, for a player who taps it
function Goals.describe(ring)
    local text = Goals.colorName(ring.target) .. " light from " .. SIDE[ring.entryDir]
    if ring.min then text = "bright " .. text end
    if ring.within then return "Needs " .. text .. ", " .. ring.flashes .. " flashes in " .. ring.within .. " seconds" end
    if ring.flashes then return "Needs " .. text .. ", flashing " .. ring.flashes .. " times" end
    return "Needs " .. text
end

-- ── Watching a level ─────────────────────────────────────────────────────────

-- Follows every ring of a level while its machine runs. hold: seconds they must stay
-- satisfied together, if not the usual.
function Goals.new(rings, hold)
    local self = setmetatable({ rings = rings, hold = hold or Goals.HOLD, times = {}, on = {} }, Goals)
    self:reset()
    return self
end

-- Called after every change to the board, so flashes can't be made by hand
function Goals:reset()
    self.held, self.solved, self.clock = 0, false, 0
    for _, ring in ipairs(self.rings) do self.times[ring], self.on[ring] = {}, nil end
end

-- How many flashes of a ring count so far
function Goals:count(ring) return #self.times[ring] end

function Goals:satisfied(ring)
    if ring.flashes then return self:count(ring) >= ring.flashes end
    return self.on[ring] == true
end

-- Runs once per step of the machine. ready: false while something besides the rings is
-- still to do. Returns true at the moment the level is solved.
function Goals:update(beams, dt, ready)
    local all = #self.rings > 0 and ready ~= false
    self.clock = self.clock + dt
    for _, ring in ipairs(self.rings) do
        local lit = Goals.state(ring, beams) == "lit"
        local was = self.on[ring]
        if ring.flashes then
            -- A flash ends only once it is clearly darker, so flickering at the edge isn't many
            if was and not lit and intensity(Goals.beamAt(ring, beams)) > Goals.need(ring) * 0.6 then lit = true end
            local times = self.times[ring]
            if #times < ring.flashes then
                if lit and was == false then times[#times + 1] = self.clock end
                if ring.within and times[1] and self.clock - times[1] > ring.within then table.remove(times, 1) end
            end
        end
        self.on[ring] = lit
        all = all and self:satisfied(ring)
    end
    self.held = all and self.held + dt or 0
    local solved = self.held >= self.hold - 1e-9
    local now = solved and not self.solved
    self.solved = self.solved or solved
    return now
end

return Goals

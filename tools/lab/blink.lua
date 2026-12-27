-- lua tools/lab/main.lua blink <id> ["2,6 +SE  2,8 +SE"]
-- How evenly does the light at a ring change between its two colors? For our answer or another one, from clear glass and
-- from full: how long each color lasts (from the middle of one change to the middle of the next), how long the longest change takes from one that counts to the other, for how much
-- of that it looks like a mix (the weaker color has over 30 %), and how bright it is at its darkest and brightest.
local Levels = require "game.level_book"
local Goals, Grid, Solver = require "game.goals", require "game.grid", require "game.solver"
local Rules = require("game.objects").Rules
local STEP, BEFORE, FOR = Rules.STEP, 10 / Rules.SPEED, 40 / Rules.SPEED

local B = {}

-- What a ring gets, once the machine has run in: { first, second, change, mixed, low, high }, in seconds and brightness
function B.measure(level, pieces, glass)
    local g = Grid.new()
    Levels.lay(level, g)
    for _, p in ipairs(pieces) do g:place(p.x, p.y, { type = p.type, config = p.config }) end
    for _, c in pairs(g.cells) do
        if c.type == "BOOSTER" then c.glass = { r = glass == "R" and 1 or 0, g = glass == "G" and 1 or 0, b = glass == "B" and 1 or 0 } end
    end
    local machine, ring = Solver.compile(g:toLayout()), g.holes[1]
    local colors, one = { ring.order[1], ring.order[2] }, {}
    for k, v in pairs(ring) do one[k] = v end
    one.order, one.flashes = nil, nil
    local time, times, was, since = { 0, 0 }, { 0, 0 }, nil, 0
    local began                                             -- when the color there is now came. nil: before the first change
    local out = { change = 0, mixed = 0, low = math.huge, high = 0 }
    local changes = 0
    for i = 1, (BEFORE + FOR) / STEP do
        machine:step(STEP)
        if i * STEP > BEFORE then
            local beam, now = Goals.beamAt(ring, machine.beams), nil
            for k, c in ipairs(colors) do
                one.target = c
                if Goals.state(one, machine.beams) == "lit" then now = k end
            end
            if now then
                if was and was ~= now then
                    local at = i * STEP - since / 2         -- the middle of the change
                    if began then time[was], times[was] = time[was] + at - began, times[was] + 1 end
                    began, changes = at, changes + 1
                    out.change = math.max(out.change, since)
                end
                was, since = now, 0
            else since = since + STEP end
            local sum, a, b = beam.r + beam.g + beam.b, 0, 0
            for _, ch in ipairs({ "r", "g", "b" }) do a, b = a + beam[ch] * colors[1][ch], b + beam[ch] * colors[2][ch] end
            if math.min(a, b) > 0.3 * (a + b) then out.mixed = out.mixed + STEP end
            out.low, out.high = math.min(out.low, sum), math.max(out.high, sum)
        end
    end
    if changes < 4 then return nil end
    out.first, out.second, out.mixed = time[1] / times[1], time[2] / times[2], out.mixed / changes
    return out
end

return setmetatable(B, { __call = function(_, a)
    local level = assert(Levels.get(a[2]), "which level?")
    local pieces = a[3] and Levels.pieces(a[3]) or Levels.read(level).solution
    for _, glass in ipairs({ "clear", "R", "G", "B" }) do
        local m = B.measure(level, pieces, glass)
        print(m and ("glass %-5s  %.2f s and %.2f s  change at most %.2f, looks mixed for %.2f  light %.2f to %.2f")
            :format(glass, m.first, m.second, m.change, m.mixed, m.low, m.high) or glass .. ": comes to rest")
    end
end })

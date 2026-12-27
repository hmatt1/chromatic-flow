-- lua tools/lab/main.lua series level secs step : light at each ring over time, for the solution (or "start")
local Levels = require "game.level_book"
local Goals, Grid, Solver = require "game.goals", require "game.grid", require "game.solver"
local STEP = require("game.objects").Rules.STEP
return function(a)
  local level = Levels.get(a[2]); local g = Grid.new(); Levels.lay(level, g)
  if a[5] == "start" then Levels.fill(level, g) else Levels.solve(level, g) end
  local m = Solver.compile(g:toLayout()); local goals = Goals.new(g.holes)
  for i = 1, tonumber(a[3]) / STEP do m:step(STEP); goals:update(m.beams, STEP, true, m)
    if i % math.max(1, math.floor(tonumber(a[4]) / STEP + 0.5)) == 0 then local o = { ("%5.1f"):format(i * STEP) }
      for _, r in ipairs(g.holes) do local b = Goals.beamAt(r, m.beams); o[#o + 1] = ("%.2f %.2f %.2f %d"):format(b.r, b.g, b.b, r.flashes and goals:count(r) or 0) end
      print(table.concat(o, "  |  ")) end end
end

-- lua tools/lab/main.lua series level secs step : light at each ring over time, for the solution (or "start")
local Levels = require "game.level_book"
local Goals, Grid, Solver = require "game.goals", require "game.grid", require "game.solver"
return function(a)
  local level = Levels.get(a[2]); local g = Grid.new(); Levels.lay(level, g)
  if a[5] == "start" then Levels.fill(level, g) else Levels.solve(level, g) end
  local m = Solver.compile(g:toLayout()); local goals = Goals.new(g.holes, Levels.hold(level))
  for i = 1, tonumber(a[3]) * 30 do m:step(1 / 30); goals:update(m.beams, 1/30)
    if i % (tonumber(a[4]) * 30) == 0 then local o = { ("%5.1f"):format(i / 30) }
      for _, r in ipairs(g.holes) do local b = Goals.beamAt(r, m.beams); o[#o + 1] = ("%.2f %.2f %.2f %d"):format(b.r, b.g, b.b, r.flashes and goals:count(r) or 0) end
      print(table.concat(o, "  |  ")) end end
end

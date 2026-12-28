-- lua tools/lab/main.lua check  |  lua tools/lab/main.lua check search <id|all> <cap>
local S = require "sim"
local Levels = require "game.level_book"
local Goals, Grid, Solver = require "game.goals", require "game.grid", require "game.solver"
local DT = require("game.objects").Rules.STEP
local function setup(level) local g = Grid.new(); Levels.lay(level, g); Levels.fill(level, g); return g end
local function run(level, g, secs)
  local goals = Goals.new(g.holes); local m = Solver.compile(g:toLayout())
  for i = 1, secs / DT do m:step(DT); if goals:update(m.beams, DT, true, m) then return i * DT, goals, m end end
  return nil, goals, m
end
local function str(v) return ("%.2f %.2f %.2f"):format(v.r, v.g, v.b) end
local function toSim(level)
  local l = Levels.read(level); local b = S.new(l.w, l.h); b.rings = {}
  local names = { SOURCE = "L", MIRROR = "M", ORB = "O", PRISM = "P", BOOSTER = "B", WALL = "#" }
  for _, p in pairs(l.fixed) do
    local t, c, o = names[p.type], p.config, nil
    if t == "L" then o = S.light(c.color, S.F[c.dir])
    elseif t == "M" then o = S.OPT.M[(c.orient == "NW" or c.orient == "SE") and 1 or 2]
    elseif t == "O" then local m = 0; for _, f in ipairs(c.outputs) do m = m + 2 ^ (S.F[f] - 1) end; o = S.OPT.O[m]
    elseif t == "P" then o = S.OPT.P[S.F[c.inputFace]]
    elseif t == "B" then local pa, f = S.F[c.passFace], S.F[c.feedFace]; o = { t = "B", pass = pa, feed = f, exit = S.F[c.exitFace], s = "+", id = "+" }
    else o = S.OPT["#"][1] end
    b.c[(p.y - 1) * l.w + p.x] = o
  end
  for _, r in ipairs(l.rings) do local cell = (r.y - 1) * l.w + r.x; b.c[cell] = { t = "*" }
    b.rings[#b.rings + 1] = { cell = cell, d = S.F[r.entryDir], t = { r.target.r, r.target.g, r.target.b }, min = r.min, match = r.match } end
  local bag, total = {}, 0; for k, n in pairs(l.give) do bag[names[k]] = n; total = total + n end
  return b, bag, total
end
return setmetatable({ toSim = toSim }, { __call = function(_, a)
  if a[2] == "search" then
    for i, level in ipairs(Levels.LIST) do
      local rh = Levels.read(level).lift; for _, r in ipairs(Levels.read(level).rings) do rh = rh or r.flashes end
      if (a[3] == level.id or a[3] == "all" and i % tonumber(a[5]) == tonumber(a[6])) and not rh then
        local b, bag, total = toSim(level)
        local counts, list, complete, nodes = S.search(b, bag, tonumber(a[4]), 3000)
        local c = {}; for n = 0, total do c[#c + 1] = n .. ":" .. (counts[n] or 0) end
        local few = ""; table.sort(list, function(p, q) return p.n < q.n end)
        if list[1] and list[1].n < total then few = "   FEWER: " .. list[1].s:gsub("(%d+)", function(q) q = tonumber(q); return "(" .. (q - 1) % b.w + 1 .. "," .. math.floor((q - 1) / b.w) + 1 .. ")" end) end
        print(("%2d %-11s give %d  solutions by pieces %s  %s nodes %d%s"):format(i, level.id, total, table.concat(c, " "), complete and "all" or "PARTIAL", nodes, few))
      end
    end
    return
  end
  for i, level in ipairs(Levels.LIST) do
    local ok, err = pcall(function()
      local g = setup(level); local early = run(level, g, 40)
      g = setup(level)
      Levels.solve(level, g)
      local lift, t, goals, m = Levels.read(level).lift, nil, nil, nil
      if lift then                                           -- put there and taken off again
        run(level, g, 3); g:place(lift.x, lift.y, { type = lift.type, config = {} }); run(level, g, 2); g:remove(lift.x, lift.y)
      end
      t, goals, m = run(level, g, 120)
      local info = {}
      for _, r in ipairs(g.holes) do
        local beam = Goals.beamAt(r, m.beams); local v = beam or { r = 0, g = 0, b = 0 }
        local I = v.r + v.g + v.b
        local cos = 0; if I > 0 then local q = r.target; cos = (v.r * q.r + v.g * q.g + v.b * q.b) / math.sqrt((v.r ^ 2 + v.g ^ 2 + v.b ^ 2) * (q.r ^ 2 + q.g ^ 2 + q.b ^ 2)) end
        info[#info + 1] = ("%s[%s] %.3f%s%s"):format(("%d%d%d"):format(r.target.r, r.target.g, r.target.b), str(v), cos, r.min and " min " .. r.min or "", r.flashes and " fl " .. goals:count(r) or "")
      end
      print(("%2d %-11s %s %s  %s"):format(i, level.id, early and "ALREADY SOLVED!" or "", t and ("solved %.1fs"):format(t) or "NOT SOLVED", table.concat(info, " | ")))
    end)
    if not ok then print(i, level.id, "ERR " .. tostring(err)) end
  end
end })

-- Is every piece used for what it is for? For each solved level: what goes into each piece, and which outputs are needed.
local Levels = require "game.level_book"; local Goals, Grid, Solver = require "game.goals", require "game.grid", require "game.solver"
local OPP = { N="S", S="N", E="W", W="E" }; local V = { N={0,-1},E={1,0},S={0,1},W={-1,0} }
local function lit(level, g) local m = Solver.compile(g:toLayout()); for _ = 1, 60 do m:step(0.5) end
  for _, r in ipairs(g.holes) do if Goals.state(r, m.beams) ~= "lit" then return false, m end end return true, m end
return function(a)
  for i, level in ipairs(Levels.LIST) do
    local l = Levels.read(level); local flash = level.steps; for _, r in ipairs(l.rings) do flash = flash or r.flashes end
    if not flash then
      local g = Grid.new(); Levels.lay(level, g); Levels.solve(level, g); local ok, m = lit(level, g)
      local out = {}
      for key, cell in pairs(g.cells) do
        local x, y = key:match("(%d+),(%d+)"); x, y = tonumber(x), tonumber(y)
        local function arriving(f) local d = V[f]; local b = m.beams[(x+d[1])..","..(y+d[2])..","..OPP[f]]; return b and (b.r+b.g+b.b) > 0.02 and b or nil end
        local mine = l.fixed[key] and "fixed" or "own"
        if cell.type == "PRISM" then
          local b = arriving(cell.config.inputFace) or {r=0,g=0,b=0}; local n = (b.r>0.02 and 1 or 0)+(b.g>0.02 and 1 or 0)+(b.b>0.02 and 1 or 0)
          local used = 0
          for _, f in ipairs{"outputR","outputG","outputB"} do local was = cell.config[f]; cell.config[f] = cell.config.inputFace; if not lit(level, g) then used = used + 1 end; cell.config[f] = was end
          out[#out+1] = ("PRISM %s in %d colors, %d used%s"):format(mine, n, used, (n < 2 or used < 2) and "  <<<" or "")
        elseif cell.type == "ORB" then local n = 0; for _, f in ipairs{"N","E","S","W"} do local isOut = false; for _, o in ipairs(cell.config.outputs) do isOut = isOut or o == f end; if not isOut and arriving(f) then n = n + 1 end end
          if n < 2 and #cell.config.outputs < 2 then out[#out+1] = "ORB " .. mine .. " " .. n .. " in 1 out  <<< only bends" end
        end
      end
      if #out > 0 then print(("%2d %-11s %s  %s"):format(i, level.id, ok and "" or "NOT LIT", table.concat(out, " | "))) end
    end
  end
end


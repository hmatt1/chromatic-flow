-- Fast tracer for boards without Boosts: everything there is linear, so beams just add up.
local S = {}
local DX, DY = { 0, 1, 0, -1 }, { -1, 0, 1, 0 }       -- N E S W
local F = { N = 1, E = 2, S = 3, W = 4 }
S.F = F
local ACROSS = { 3, 4, 1, 2 }
local DECAY = math.exp(-0.15)
local LAMP, LIGHTS = 1.5, require("game.objects").LIGHTS
-- piece: { t="M", k=1|2 } {t="O", out={..}, on={bool x4}} {t="P", into=, r=,g=,b=} {t="L", d=, c="R"} {t="#"}  ring {t="*"}
local SL, BS = { 4, 3, 2, 1 }, { 2, 1, 4, 3 }          -- by face entered: face left
function S.new(w, h) return { w = w, h = h, c = {}, lamps = {}, n = 0 } end
function S.once(b)
  local w, h, c = b.w, b.h, b.c
  local lit = {}               -- cell*4+dir -> {r,g,b} arriving in / passing through cell travelling d
  local L = lit
  local steps = 0
  local function go(cell, d, r, g, bl)
    local x, y = (cell - 1) % w + 1, math.floor((cell - 1) / w) + 1
    local dx, dy = DX[d], DY[d]
    while true do
      x, y = x + dx, y + dy
      if x < 1 or x > w or y < 1 or y > h then return end
      r, g, bl = r * DECAY, g * DECAY, bl * DECAY
      if r + g + bl < 0.02 then return end
      cell = (y - 1) * w + x
      local key = cell * 4 + d - 1
      local v = L[key]
      if v then v[1] = v[1] + r; v[2] = v[2] + g; v[3] = v[3] + bl else L[key] = { r, g, bl } end
      local p = c[cell]
      if p then
        steps = steps + 1
        if steps > 400 then return end
        local face = ACROSS[d]
        local t = p.t
        if t == "M" then
          local out = p.k == 1 and SL[face] or BS[face]
          return go(cell, out, r, g, bl)
        elseif t == "O" then
          if p.on[face] then return end
          local k = 1 / #p.out
          for i = 1, #p.out do go(cell, p.out[i], r * k, g * k, bl * k) end
          return
        elseif t == "P" then
          if face ~= p.into then return end
          if r > 0 and p.cut ~= 1 then go(cell, p.r, r, 0, 0) end
          if g > 0 and p.cut ~= 2 then go(cell, p.g, 0, g, 0) end
          if bl > 0 and p.cut ~= 3 then go(cell, p.b, 0, 0, bl) end
          return
        elseif t == "B" then
          if face ~= p.pass then return end
          r, g, bl = r * p.gr, g * p.gg, bl * p.gb
          if r + g + bl < 0.02 then return end
          return go(cell, p.exit, r, g, bl)
        else return end
      end
    end
  end
  for cell, p in pairs(c) do
    if p.t == "L" then local v = LIGHTS[p.c]; go(cell, p.d, v[1] * LAMP, v[2] * LAMP, v[3] * LAMP) end
  end
  return lit
end
local function smooth(x) if x >= 1 then return 1 end return x * x * (3 - 2 * x) end
local function gain(o, a, b) local x = o - (a + b) / 2; if x >= 0 then return 1 + 2 * smooth(x) end return 1 - smooth(-2 * x) end
-- Boosts: find the glass that no longer changes, from clear glass
function S.trace(b)
  local bs = {}
  for cell, p in pairs(b.c) do if p.t == "B" then p.gr, p.gg, p.gb = 1, 1, 1; bs[#bs + 1] = { cell, p } end end
  local lit = S.once(b)
  if #bs == 0 then return lit end
  b.stable = false
  for _ = 1, 12 do
    local change = 0
    for _, q in ipairs(bs) do
      local cell, p = q[1], q[2]
      local side, beam = lit[cell * 4 + ACROSS[p.feed] - 1], lit[cell * 4 + ACROSS[p.pass] - 1]
      local r, g, bl = 0, 0, 0
      if side then
        local sum = side[1] + side[2] + side[3]
        local k = math.min(1, 3.6 * sum / (0.6 * (beam and beam[1] + beam[2] + beam[3] or 0) + 0.02)) / sum
        r, g, bl = side[1] * k, side[2] * k, side[3] * k
      end
      local x, y, z = gain(r, g, bl), gain(g, r, bl), gain(bl, r, g)
      change = change + math.abs(x - p.gr) + math.abs(y - p.gg) + math.abs(z - p.gb)
      p.gr, p.gg, p.gb = x, y, z
    end
    if change < 0.01 then b.stable = true; break end
    lit = S.once(b)
  end
  return lit
end
function S.cos(v, t)
  local a = math.sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2) * math.sqrt(t[1] ^ 2 + t[2] ^ 2 + t[3] ^ 2)
  return a > 0 and (v[1] * t[1] + v[2] * t[2] + v[3] * t[3]) / a or 0
end
function S.won(b, lit)
  for i = 1, #b.rings do
    local r = b.rings[i]
    local v = lit[r.cell * 4 + r.d - 1]
    if b.stable == false then return false end
    if not v or v[1] + v[2] + v[3] < (r.min or 0.1) or S.cos(v, r.t) < (r.match or 0.96) then return false end
  end
  return true
end
-- options per type
local OPT = { M = {}, O = {}, P = {}, ["#"] = { { t = "#", s = "#" } }, L = {} }
OPT.M = { { t = "M", k = 1, s = "/" }, { t = "M", k = 2, s = "\\" } }
local NAMES = { "N", "E", "S", "W" }
for mask = 1, 14 do
  local out, on, s = {}, {}, "@"
  for f = 1, 4 do if math.floor(mask / 2 ^ (f - 1)) % 2 == 1 then out[#out + 1] = f; on[f] = true; s = s .. NAMES[f] end end
  OPT.O[#OPT.O + 1] = { t = "O", out = out, on = on, s = s }
end
OPT.O[15] = { t = "O", out = {}, on = {}, s = "@" }      -- without a point nothing goes on; all four do the same
for i = 1, 4 do OPT.P[i] = { t = "P", into = i, r = i % 4 + 1, g = ACROSS[i], b = ACROSS[i % 4 + 1], s = "%" .. NAMES[i] } end
local WAY = { "^", ">", "v", "<" }
-- A Light of any color, for those that belong to a level. The player's own are only ever red, green or blue
function S.light(c, d) return { t = "L", c = c, d = d, s = c .. WAY[d], id = c .. WAY[d] } end
for c in ("RGB"):gmatch(".") do for d = 1, 4 do OPT.L[#OPT.L + 1] = S.light(c, d) end end
OPT.B = {}
for pass = 1, 4 do for _, feed in ipairs({ pass % 4 + 1, (pass + 2) % 4 + 1 }) do OPT.B[#OPT.B + 1] = { pass = pass, feed = feed, exit = ACROSS[pass], s = "+" .. NAMES[pass] .. NAMES[feed] } end end
for _, l in pairs(OPT) do
 end
for _, l in pairs(OPT) do for i, o in ipairs(l) do o.id = o.s end end
S.OPT, S.WAY, S.NAMES = OPT, WAY, NAMES

-- All solutions using the pieces in bag ({M=2,O=1}). Returns { [n]=count }, list, complete?
function S.search(b, bag, nodeCap, solCap)
  local seen, counts, list, nodes, total = {}, {}, {}, 0, 0
  local types = {}
  for t in pairs(bag) do types[#types + 1] = t end
  local placed = {}
  local aborted = false
  local function visit(n)
    if aborted then return end
    nodes = nodes + 1
    if nodes > nodeCap or total > solCap then aborted = true; return end
    local lit = S.trace(b)
    if S.won(b, lit) then
      counts[n] = (counts[n] or 0) + 1; total = total + 1
      local s = {}; for cell, p in pairs(placed) do s[#s + 1] = cell .. p.s end; table.sort(s)
      list[#list + 1] = { n = n, s = table.concat(s, " ") }
      return
    end
    local cells = {}
    for key in pairs(lit) do
      local cell = math.floor(key / 4)
      if not b.c[cell] then cells[cell] = cells[cell] or {}; cells[cell][ACROSS[key % 4 + 1]] = true end
    end
    for _, t in ipairs(types) do
      if bag[t] > 0 then
        bag[t] = bag[t] - 1
        local function try(cell, o)
          b.c[cell] = o; placed[cell] = o
          local k = {}; for c2, p in pairs(placed) do k[#k + 1] = c2 * 100 + 0 .. p.id end; table.sort(k); local key = table.concat(k, ",")
          if not seen[key] then seen[key] = true; visit(n + 1) end
          b.c[cell] = nil; placed[cell] = nil
        end
        if t == "L" then
          for cell = 1, b.w * b.h do if not b.c[cell] then for _, o in ipairs(OPT.L) do if aborted then break end; try(cell, o) end end end
        else
          for cell, faces in pairs(cells) do
            for _, o in ipairs(OPT[t]) do
              if t == "B" then o = { t = "B", pass = o.pass, feed = o.feed, exit = o.exit, s = o.s, id = o.s } end
              if aborted then break end
              local ok = true
              if t == "O" then ok = false; for f in pairs(faces) do if not o.on[f] then ok = true end end
              elseif t == "P" then ok = faces[o.into] elseif t == "B" then ok = faces[o.pass] or faces[o.feed] end
              if ok then try(cell, o) end
            end
          end
        end
        bag[t] = bag[t] + 1
      end
    end
  end
  visit(0)
  return counts, list, not aborted, nodes
end
return S




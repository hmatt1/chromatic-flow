-- lua tools/lab/main.lua gen seed seconds w h lamps bag rings walls maxsol [fixedbag]
local S = require "sim"
local COL = { Y = {1,1,0}, M = {1,0,1}, C = {0,1,1}, W = {1,1,1}, R = {1,0,0}, G = {0,1,0}, B = {0,0,1}, O={2,1,0} }
local rnd = math.random
local function parseBag(s) local b = {}; for t, n in s:gmatch("([MOPLB#])(%d)") do b[t] = tonumber(n) end; return b end
local DX, DY = { 0, 1, 0, -1 }, { -1, 0, 1, 0 }
return function(a)
  local seed, secs, w, h, lamps, bagS, nr, walls, maxsol, fbag, need = tonumber(a[2]), tonumber(a[3]), tonumber(a[4]), tonumber(a[5]), a[6], a[7], tonumber(a[8]), tonumber(a[9]), tonumber(a[10]), a[11] or "-", a[12] or ""
  math.randomseed(seed); for _ = 1, 10 do rnd() end
  local t0 = os.clock(); local tries, found = 0, 0
  while os.clock() - t0 < secs do
    tries = tries + 1
    local b = S.new(w, h); b.rings = {}
    for i = 1, #lamps do
      local c = ("RGB"):find(lamps:sub(i, i))
      for _ = 1, 20 do
        local x, y, d = rnd(w), rnd(h), rnd(4)
        -- shine inwards with room
        local room = d == 1 and y - 1 or d == 2 and w - x or d == 3 and h - y or x - 1
        local cell = (y - 1) * w + x
        if room >= 4 and not b.c[cell] and (x == 1 or x == w or y == 1 or y == h or rnd() < 0.2) then b.c[cell] = S.OPT.L[(c - 1) * 4 + d]; break end
      end
    end
    local sol, fixed = {}, {}
    local todo = {}
    for t, n in pairs(parseBag(bagS)) do for _ = 1, n do todo[#todo + 1] = { t, true } end end
    for t, n in pairs(parseBag(fbag)) do for _ = 1, n do todo[#todo + 1] = { t, false } end end
    for i = #todo, 2, -1 do local j = rnd(i); todo[i], todo[j] = todo[j], todo[i] end
    local good = true
    for _, it in ipairs(todo) do
      local lit = S.trace(b)
      local cand = {}
      for key in pairs(lit) do local cell = math.floor(key / 4); if not b.c[cell] then cand[#cand + 1] = key end end
      if #cand == 0 then good = false; break end
      table.sort(cand)
      local key = cand[rnd(#cand)]; local cell, d = math.floor(key / 4), key % 4 + 1
      -- orbs like places where beams cross
      if it[1] == "O" then for _ = 1, 12 do local k2 = cand[rnd(#cand)]; local c2 = math.floor(k2 / 4); local n = 0; for q = 0, 3 do if lit[c2 * 4 + q] then n = n + 1 end end; if n > 1 then cell, d = c2, k2 % 4 + 1; break end end end
      local face = ({ 3, 4, 1, 2 })[d]
      local o
      for _ = 1, 30 do
        o = S.OPT[it[1]][rnd(#S.OPT[it[1]])]
        if (it[1] == "O" and not o.on[face]) or (it[1] == "P" and o.into == face) or it[1] == "M" or it[1] == "#" or (it[1] == "B" and (o.pass == face or o.feed == face)) then break end
      end
      if it[1] == "B" then o = { t = "B", pass = o.pass, feed = o.feed, exit = o.exit, s = o.s, id = o.s } end
      b.c[cell] = o
      if it[2] then sol[cell] = o else fixed[cell] = o end
    end
    if good then
      -- rings at the ends of beams that leave the board
      local lit = S.trace(b)
      local ends = {}
      for y = 1, h do for x = 1, w do for d = 1, 4 do
        local cell = (y - 1) * w + x
        local v = lit[cell * 4 + d - 1]
        if v and not b.c[cell] then
          local nx, ny = x + DX[d], y + DY[d]
          if nx < 1 or nx > w or ny < 1 or ny > h then
            -- walk back while straight and free
            local px, py, n = x, y, 0
            local back = {}
            while px >= 1 and px <= w and py >= 1 and py <= h and not b.c[(py - 1) * w + px] do back[#back + 1] = (py - 1) * w + px; px, py = px - DX[d], py - DY[d] end
            local pick = back[rnd(math.max(1, math.min(#back - 1, 3)))]; local roomy = #back >= 2
            local vv = lit[pick * 4 + d - 1]
            for name, t in pairs(COL) do if roomy and S.cos(vv, t) > 0.972 and vv[1] + vv[2] + vv[3] > 0.16 then local I = vv[1] + vv[2] + vv[3]; ends[#ends + 1] = { cell = pick, d = d, t = t, name = name, min = I > 1.6 and 1.5 or nil } end end
          end
        end
      end end end
      if #ends >= nr then
        for i = #ends, 2, -1 do local j = rnd(i); ends[i], ends[j] = ends[j], ends[i] end
        local used, names = {}, ""
        for i = 1, nr do if used[ends[i].cell] then good = false end; used[ends[i].cell] = true; b.rings[i] = ends[i]; names = names .. ends[i].name end
        for ch in need:gmatch("[A-Z]") do if not names:find(ch) then good = false end end
        if good then
          for _, r in ipairs(b.rings) do b.c[r.cell] = { t = "*" } end
          lit = S.trace(b)
          good = S.won(b, lit)
          if good then
            -- walls in the dark
            local dark = {}
            for cell = 1, w * h do local n = 0; for q = 0, 3 do if lit[cell * 4 + q] then n = 1 end end; if n == 0 and not b.c[cell] then dark[#dark + 1] = cell end end
            for _ = 1, walls do if #dark > 0 then local i = rnd(#dark); b.c[dark[i]] = S.OPT["#"][1]; table.remove(dark, i) end end
            for cell in pairs(sol) do b.c[cell] = nil end
            -- how interesting: pieces lit on two sides, beams crossing, colors mixed, spread
            local score, minx, maxx, miny, maxy = 0, 99, 0, 99, 0
            for cell, p in pairs(sol) do
              local n, x, y = 0, (cell - 1) % w + 1, math.floor((cell - 1) / w) + 1
              minx, maxx, miny, maxy = math.min(minx, x), math.max(maxx, x), math.min(miny, y), math.max(maxy, y)
              for q = 0, 3 do local v = lit[cell * 4 + q]; local f = ({ 3, 4, 1, 2 })[q + 1]; if v and (p.t == "B" and (f == p.pass or f == p.feed) or p.t == "M" or (p.t == "O" and not p.on[f])) then n = n + 1 end end
              if p.t == "B" and n < 2 then score = score - 20 end
              if p.t == "O" and n == 1 and #p.out == 1 then score = score - 20 end
              if p.t == "O" and n >= 2 and #p.out >= 2 then score = score + 2 end
              if n >= 2 then score = score + 3 end
            end
            for cell = 1, w * h do local n = 0; if not b.c[cell] and not sol[cell] then for q = 0, 3 do if lit[cell * 4 + q] then n = n + 1 end end end; if n >= 2 then score = score + 1 end end
            for cell, p in pairs(b.c) do if p.t == "O" or p.t == "M" then local n = 0; for q = 0, 3 do if lit[cell * 4 + q] then n = n + 1 end end; if n == 0 then score = score - 20 end; if n > 1 then score = score + 1 end end end
            score = score + ((maxx - minx) + (maxy - miny)) * 0.15
            local splits = true
            for cell, p in pairs(b.c) do if p.t == "O" then local n = 0; for q = 0, 3 do if lit[cell*4+q] and not p.on[({3,4,1,2})[q+1]] then n = n + 1 end end; if n < 2 and #p.out < 2 then splits = false end end end
            for cell, p in pairs(sol) do if p.t == "O" then local n = 0; for q = 0, 3 do if lit[cell*4+q] and not p.on[({3,4,1,2})[q+1]] then n = n + 1 end end; if n < 2 and #p.out < 2 then splits = false end end end
            for cell, p in pairs(sol) do if p.t == "P" then local used = 0; for c = 1, 3 do local q = { t = "P", into = p.into, r = p.r, g = p.g, b = p.b, s = p.s, id = p.id, cut = c }
              local all = {}; for k, v in pairs(b.c) do all[k] = v end; for k, v in pairs(sol) do all[k] = v end; all[cell] = q
              local t = { w = b.w, h = b.h, c = all, rings = b.rings }; if not S.won(t, S.trace(t)) then used = used + 1 end end
              if used < 2 then splits = false end end end
            if not splits then goto skip end
            if score < (tonumber(a[13]) or 0) then goto skip end
            local bag = parseBag(bagS); local total = 0; for _, n in pairs(bag) do total = total + n end
            local counts, list, complete, nodes = S.search(b, bag, tonumber(a[14]) or 60000, maxsol)
            local few = false; for n in pairs(counts) do if n < total then few = true end end
            if complete and not few and (counts[total] or 0) >= 1 then
              found = found + 1
              -- drop walls that aren't needed
              for cell = 1, w * h do
                if b.c[cell] and b.c[cell].t == "#" then
                  local keep = b.c[cell]; b.c[cell] = nil
                  local c2, _, done = S.search(b, bag, tonumber(a[14]) or 60000, maxsol)
                  local f2 = false; for n in pairs(c2) do if n < total then f2 = true end end
                  if done and not f2 and (c2[total] or 0) <= counts[total] then counts = c2 else b.c[cell] = keep end
                end
              end
              for cell in pairs(b.c) do if b.c[cell].t == "#" then score = score - 0.3 end end
              print(("=== score %.1f sols %d nodes %d rings %s"):format(score, counts[total], nodes, names))
              for y = 1, h do local row = {}
                for x = 1, w do local cell = (y - 1) * w + x
                  local p, q = b.c[cell], sol[cell]
                  local s = "."
                  if q then s = "?" .. q.s elseif p and p.t == "*" then for _, r in ipairs(b.rings) do if r.cell == cell then s = "*" .. r.name .. S.WAY[r.d] .. (r.min and "!" or "") end end elseif p then s = p.s end
                  row[x] = s .. (" "):rep(5 - #s) end
                print("    " .. table.concat(row):gsub("%s+$", "")) end
            end
            ::skip::
          end
        end
      end
    end
  end
  print("tries", tries, "found", found)
end





-- luajit tools/lab/main.lua moves <id> [deep=8] [room=1] [wait=1.6] [show=6] [map=file.lua]
-- For levels in which the order counts (level.steps): what somebody does one after the other, while the glass remembers. Goes through all that can be
-- done with one piece at a time: put there, turned, moved, taken off, each with some time for the glass, and from everything the glass can hold then.
-- Prints how many moves it takes at least, how many ways there are to do it in that many, and one of them.
-- Only for trays with one piece, or with several of which one is moved while the others stay where they are (then it takes long).
local Levels = require "game.level_book"
local Goals, Grid, Solver = require "game.goals", require "game.grid", require "game.solver"
local STEP = require("game.objects").Rules.STEP

local WAYS = { MIRROR = { "/", "\\" }, WALL = { "#" }, PRISM = { "%N", "%E", "%S", "%W" }, BOOSTER = { "+NE", "+NW", "+ES", "+EN", "+SW", "+SE", "+WN", "+WS" },
    ORB = { "@N", "@E", "@S", "@W", "@NE", "@NS", "@NW", "@ES", "@EW", "@SW", "@NES", "@NEW", "@NSW", "@ESW", "@" }, SOURCE = {} }
for _, c in ipairs({ "R", "G", "B" }) do for _, d in ipairs({ "^", ">", "v", "<" }) do table.insert(WAYS.SOURCE, c .. d) end end

local M = {}
-- Everything from a level as it comes, breadth first. Returns { depth, ways, path = { "3,5 /", ... } } or nil, and how many states there were
function M.search(level, opt)
    local l, room, wait = Levels.read(level), opt.room or 1, opt.wait or 1.6
    local pieces = {}
    for kind, n in pairs(l.give) do for _ = 1, n do pieces[#pieces + 1] = kind end end
    table.sort(pieces)
    local first = Grid.new(); Levels.lay(level, first)
    local boosts = {}
    for key, c in pairs(first.cells) do if c.type == "BOOSTER" then boosts[#boosts + 1] = key end end
    table.sort(boosts)
    local parts = {}                                      -- token -> piece
    local function piece(token) parts[token] = parts[token] or Levels.pieces("1,1 " .. token)[1]; return parts[token] end
    -- A state: what lies where ({ "3,5 /", "" }, one for each piece) and what is in the glass
    local function lay(state)
        local g = Grid.new(); Levels.lay(level, g)
        for i, key in ipairs(boosts) do local c = state.glass[i]; g.cells[key].glass = { r = c[1], g = c[2], b = c[3] } end
        for _, at in ipairs(state.on) do if at ~= "" then
            local x, y, token = at:match("^(%-?%d+),(%-?%d+) (%S+)$"); local p = piece(token)
            if not g:place(tonumber(x), tonumber(y), { type = p.type, config = p.config }) then return nil end
        end end
        return g
    end
    local function run(state, secs)                       -- lets it run; says if it was solved
        local g = lay(state); if not g then return nil end
        local machine, goals, won = Solver.compile(g:toLayout()), Goals.new(g.holes), false
        goals:reset()
        for _ = 1, secs / STEP do machine:step(STEP); if goals:update(machine.beams, STEP, true, machine) then won = true; break end end
        local glass = {}
        for i, key in ipairs(boosts) do local c = g.cells[key].glass or { r = 0, g = 0, b = 0 }; glass[i] = { c.r, c.g, c.b } end
        return won, { on = state.on, glass = glass, from = state }, machine.beams
    end
    local function name(state)
        local t = {}
        for i, c in ipairs(state.glass) do t[i] = ("%d%d%d"):format(c[1] * 4 + 0.5, c[2] * 4 + 0.5, c[3] * 4 + 0.5) end
        return table.concat(state.on, ";") .. "|" .. table.concat(t, ";")
    end
    local start = { on = {}, glass = {} }
    for i in ipairs(pieces) do start.on[i] = "" end
    for i, key in ipairs(boosts) do local c = first.cells[key].glass or { r = 0, g = 0, b = 0 }; start.glass[i] = { c.r, c.g, c.b } end
    local won, now, beams = run(start, 3)
    if won then return { depth = 0, ways = 1, path = {} }, 1 end
    now.beams, now.ways, now.path = beams, 1, {}
    local seen, front, states = { [name(now)] = true }, { now }, 1
    for depth = 1, opt.deep or 8 do
        local nexts, by, wins, sample, list = {}, {}, 0, nil, {}
        for _, s in ipairs(front) do
            for i, kind in ipairs(pieces) do
                if not (i > 1 and pieces[i - 1] == kind and s.on[i - 1] == s.on[i]) then          -- two of a kind that lie in the tray are one
                    -- Without that piece: where light comes then. Only there does it matter
                    local on = { unpack(s.on) }; on[i] = ""
                    local g = lay({ on = on, glass = s.glass })
                    local lit = {}
                    local machine = Solver.compile(g:toLayout())
                    for key, b in pairs(machine.beams) do if b.r + b.g + b.b > 0.02 then lit[key:match("^(%-?%d+,%-?%d+)")] = true end end
                    local todo = s.on[i] ~= "" and { "" } or {}
                    for key in pairs(lit) do
                        local x, y = key:match("^(%-?%d+),(%-?%d+)$"); x, y = tonumber(x), tonumber(y)
                        if x > -room and y > -room and x <= l.w + room and y <= l.h + room and not g:get(x, y) and not g:getHole(x, y) then
                            for _, token in ipairs(WAYS[kind]) do todo[#todo + 1] = key .. " " .. token end
                        end
                    end
                    table.sort(todo)
                    for _, at in ipairs(todo) do if at ~= s.on[i] then
                        local put = { unpack(s.on) }; put[i] = at
                        local ok, new = run({ on = put, glass = s.glass }, wait)
                        if new then
                            local path = { unpack(s.path) }; path[#path + 1] = at == "" and "off " .. s.on[i] or (s.on[i] ~= "" and "move to " or "put ") .. at
                            if ok then wins = wins + s.ways; sample = sample or path; list[#list + 1] = path
                            else
                                local n = name(new)
                                if by[n] then by[n].ways = by[n].ways + s.ways
                                elseif not seen[n] then seen[n] = true; new.ways, new.path = s.ways, path; by[n] = new; nexts[#nexts + 1] = new; states = states + 1 end
                            end
                        end
                    end end
                end
            end
        end
        if opt.tell then print(("  after %d moves: %d states"):format(depth, #nexts)) end
        if wins > 0 then return { depth = depth, ways = wins, path = sample, list = list }, states end
        if #nexts == 0 then return nil, states end
        front = nexts
        if opt.most and #front > opt.most then return nil, states, true end
    end
    return nil, states, true
end

return setmetatable(M, { __call = function(_, a)
    local opt = { show = 6, tell = true }
    for i = 3, #a do local k, v = a[i]:match("^(%w+)=(.*)$"); if k then opt[k] = tonumber(v) or v end end
    local level
    if opt.map then level = { id = a[2] }; level = assert(loadfile(opt.map))()(level) or level else level = assert(Levels.get(a[2]), "which level?") end
    local t0 = os.clock()
    local found, states, cut = M.search(level, opt)
    if not found then return print(("%-10s no way in %d moves%s, %d states, %.0f s"):format(level.id, opt.deep or 8, cut and "" or ", and there is none", states, os.clock() - t0)) end
    print(("%-10s %d moves at least, %d ways to do it in as many, %d states, %.0f s"):format(level.id, found.depth, found.ways, states, os.clock() - t0))
    for i = 1, math.min(opt.show, #(found.list or {})) do print("  " .. table.concat(found.list[i], " | ")) end
end })
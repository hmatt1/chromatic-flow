-- luajit tools/lab/main.lua answers [most per level=2000] [only=id,id] [dry] [secs=900] [to=file] [thin]
-- Makes game/answers_data.lua: the answers hints can lead to. Run it again after a map, a tray or a rule of light
-- has changed; the specs say so. only: for these levels, the others stay as they are in the file. All of them take
-- about two and a half hours: 3/4 for round, 1/2 each for onebeam, faster and takeout, 1/4 for blink. The same levels always give the same file.
-- secs: no longer than that for the search of one machine; what it has found by then is kept, and the next run may find others.
-- to: writes there instead. thin: looks for none, and only keeps those in the file that still win.
--
-- Where they come from: back.lua finds all answers of a level that stands still. For machines it is the search in
-- machines.lua, and where that would take too long, a walk from our answers to others.
-- Which ones stay: those that win in the game itself, with every piece needed, also when the glass of the Boosts is
-- full of any color to begin with, since a player's is. If there are more than fit, the ones that agree with the most
-- boards one or two pieces short of an answer.
local Levels, Goals, Grid, Solver = require "game.level_book", require "game.goals", require "game.grid", require "game.solver"
local Answers = require "game.answers"
local Rules = require("game.objects").Rules
local STEP, LONGEST = Rules.STEP, 32 / Rules.SPEED
local BOARDS = 400000000                     -- for one level, going back from the rings; takeout takes 300 million
local BIG = { yours = 2000 }                 -- machines nobody can search completely: how many tries

local GLASS = { {}, { r = 1 }, { g = 1 }, { b = 1 }, { r = 0.5 }, { g = 0.5 }, { b = 0.5 } }

local function board(level, pieces, without)
    local g = Grid.new()
    Levels.lay(level, g)
    for i, p in ipairs(pieces) do
        if i ~= without and not g:place(p.x, p.y, { type = p.type, config = p.config }) then return nil end
    end
    return g
end
local function wins(level, g, glass)
    if not g then return false end
    local changes = false
    for _, c in pairs(g.cells) do if c.type == "BOOSTER" then
        changes = true
        if glass then c.glass = { r = glass.r or 0, g = glass.g or 0, b = glass.b or 0 } end
    end end
    local machine, goals = Solver.compile(g:toLayout()), Goals.new(g.holes)
    for _ = 1, (changes and LONGEST or 1) / STEP do
        machine:step(STEP)
        if goals:update(machine.beams, STEP, true, machine) then return true end
    end
    return false
end
-- With a Block that has to be put there and taken off again: does it win after that, and only then?
local function lifted(level, pieces)
    local M, Lift, l = require "machines", require "lift", Levels.read(level)
    local list = {}
    for i, p in ipairs(pieces) do list[i] = { x = p.x, y = p.y, p = M.find(p) } end
    for i = 1, #pieces do if Lift.run(l, M.toCells(level, list, i)) then return false end end
    for i = 1, #GLASS do if not Lift.run(l, M.toCells(level, list), GLASS[i]) then return false end end
    return true
end
local function good(level, pieces)
    if Levels.read(level).lift then return lifted(level, pieces) end
    if not wins(level, board(level, pieces)) then return false end
    for i = 1, #pieces do if wins(level, board(level, pieces, i)) then return false end end
    local boosts = false
    for _, c in pairs(board(level, pieces).cells) do boosts = boosts or c.type == "BOOSTER" end
    for i = 1, boosts and #GLASS or 0 do if not wins(level, board(level, pieces), GLASS[i]) then return false end end
    return true
end

-- Every answer there is, as text, and how many boards that took. all: is none missing?
local function find(level, secs, thin)
    local list, seen = {}, {}
    local function add(text) if not seen[text] then seen[text] = true; list[#list + 1] = text end end
    local l = Levels.read(level)
    if thin then
        for i, a in ipairs(Answers.of(level)) do
            local parts = {}
            for k, p in ipairs(Answers.pieces(level, a)) do parts[k] = ("%d,%d %s"):format(p.x, p.y, require("machines").find(p).s) end
            if i > 1 then add(table.concat(parts, "  ")) end
        end
        return list, false
    end
    if Levels.flashes(level) or l.lift then
        local M = require "machines"
        local function found(pieces) add(M.write(pieces)); return true end
        if l.lift then
            local bag, Lift = M.bag(level), require "lift"
            bag["#"] = nil
            local info = M.search(level, bag, { nodes = 1e12, secs = secs, waste = 2, seed = 0, each = 1, boosts = 0,
                run = function(cells) return (Lift.run(l, cells)) end }, found)
            return list, info.complete
        end
        if BIG[level.id] then
            local from = {}
            local own = require("spec.own_ways")[level.id]
            for _, pieces in ipairs({ Levels.read(level).solution, own and Levels.pieces(own) }) do
                local ps = {}
                for i, p in ipairs(pieces) do ps[i] = { x = p.x, y = p.y, p = M.find(p) } end
                from[#from + 1] = ps
            end
            for seed = 1, 4 do
                M.walk(level, M.bag(level), { waste = 1, seed = seed, each = 20000, boosts = 0, off = 4, tries = BIG[level.id], from = from },
                    function(pieces) if not M.needed(level, pieces) then return false end return found(pieces) end)
            end
            return list, false
        end
        local info = M.search(level, M.bag(level), { nodes = 1e12, secs = secs, waste = 1, seed = 0, each = 1, boosts = 0 }, found)
        return list, info.complete
    end
    return list, (require("back").search(level, BOARDS, add))
end

-- Up to `most` of them: again and again the one that agrees with the most boards one or two pieces short of an
-- answer for which there is none yet
local function choose(list, most)
    if #list <= most then return list end
    local short, count = {}, {}
    for i, a in ipairs(list) do
        short[i] = {}
        for p = 1, #a do for q = p, #a do
            local rest = {}
            for k = 1, #a do if k ~= p and k ~= q then rest[#rest + 1] = a[k] end end
            local key = table.concat(rest, " ")
            if key ~= "" then short[i][#short[i] + 1] = key; count[key] = (count[key] or 0) + 1 end
        end end
    end
    local out, taken, covered = {}, {}, {}
    for _ = 1, most do
        local best, gain = nil, -1
        for i in ipairs(list) do if not taken[i] then
            local n = 0
            for _, key in ipairs(short[i]) do if not covered[key] then n = n + count[key] end end
            if n > gain then best, gain = i, n end
        end end
        out[#out + 1], taken[best] = list[best], true
        for _, key in ipairs(short[best]) do covered[key] = true end
    end
    return out
end

return function(a)
    local most, only, dry, thin, secs, to = tonumber(a[2]) or 2000, nil, false, false, 1e9, "game/answers_data.lua"
    for i = 2, #a do
        if a[i] == "dry" then dry = true elseif a[i] == "thin" then thin = true end
        secs, to = tonumber(a[i]:match("^secs=(.+)$")) or secs, a[i]:match("^to=(.+)$") or to
        if a[i]:match("^only=") then only = "," .. a[i]:sub(6) .. "," end
    end
    local ok, kept = pcall(require, "game.answers_data")
    kept = only and ok and kept or {}
    local lines, total = {}, 0
    for i, level in ipairs(Levels.LIST) do
        if only and not only:find("," .. level.id .. ",", 1, true) then
            if kept[level.id] then
                lines[#lines + 1] = ("    %s = \"%s\","):format(level.id, kept[level.id])
                total = total + select(2, kept[level.id]:gsub("%S+", ""))
            end
        else
            local started = os.clock()
            local found, all = find(level, secs, thin)
            local ours, list, seen = Answers.write(level, Levels.read(level).solution), {}, {}
            local function sorted(text)                -- the pieces of an answer in one order, however it was found
                local parts = {}
                for k = 1, #text, 2 do parts[#parts + 1] = text:sub(k, k + 1) end
                table.sort(parts)
                return parts
            end
            seen[table.concat(sorted(ours))] = true
            for _, text in ipairs(found) do
                local pieces = Levels.pieces(text)
                local parts = sorted(Answers.write(level, pieces))
                local key = table.concat(parts)
                if not seen[key] and good(level, pieces) then list[#list + 1] = parts end
                seen[key] = true
            end
            table.sort(list, function(p, q) if #p ~= #q then return #p < #q end return table.concat(p) < table.concat(q) end)
            local n = #list
            list = choose(list, most)
            table.sort(list, function(p, q) if #p ~= #q then return #p < #q end return table.concat(p) < table.concat(q) end)
            local out = {}
            for k, parts in ipairs(list) do out[k] = table.concat(parts) end
            if #out > 0 then lines[#lines + 1] = ("    %s = \"%s\","):format(level.id, table.concat(out, " ")) end
            total = total + #out
            print(("%2d %-10s found %4d%s, good %4d besides ours, kept %3d   %.0f s"):format(i, level.id, #found, all and "" or "+", n, #out, os.clock() - started))
            io.stdout:flush()
        end
    end
    local text = "-- Made by tools/lab/answers.lua; how to read it is in answers.lua. Besides ours, for every level.\nreturn {\n"
        .. table.concat(lines, "\n") .. "\n}\n"
    print(("%d answers, %.1f KB"):format(total, #text / 1024))
    if not dry then
        local f = assert(io.open(to, "wb"))
        f:write(text); f:close()
    end
end

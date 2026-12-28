-- luajit tools/lab/main.lua room <id> <squares> [boards=400000000] [secs=3000] [show=2] [give=M3O1P1] [waste=1]
-- Does a level stay what it is with this many squares more on every side? Finds its answers on the larger board, and
-- compares those that use the new squares with those that don't:
--   fewer    with fewer pieces than the shortest one inside
--   without  leave out more of the pieces that aren't Mirrors than any one inside does
--   wasted   a Prism splits off fewer than two colors that are needed (and none inside does that)
--   plain    only for levels with nothing but Mirrors: no corner shared and nothing crossed (and none inside does that)
-- What is counted there has been run by the game itself. Prints one line; ok means none of these.
-- give: other pieces than the level gives. For the levels that are too big for all of them: is there an answer with
-- one Orb less, or with fewer Mirrors than ours?
-- waste: for machines, how many beams of the player's pieces may go nowhere. If none of ours is found inside, nothing is said
local Levels = require "game.level_book"
local M = require "machines"

local Room = {}
local TYPE = { M = "MIRROR", O = "ORB", P = "PRISM", B = "BOOSTER", L = "SOURCE" }

-- The level with r squares around it. Its own squares are r further on then
function Room.around(level, r)
    local lines, wide = {}, 0
    for line in level.map:gmatch("[^\n]+") do
        local n = select(2, line:gsub("%S+", ""))
        if n > 0 then lines[#lines + 1] = line; wide = n + 2 * r end
    end
    local side, row = (" ."):rep(r) .. " ", (" ."):rep(wide)
    for i, line in ipairs(lines) do lines[i] = side .. line .. side end
    for _ = 1, r do table.insert(lines, 1, row); lines[#lines + 1] = row end
    local copy = {}
    for k, v in pairs(level) do copy[k] = v end
    copy.map = table.concat(lines, "\n")
    return copy
end

return setmetatable(Room, { __call = function(_, a)
    local r, opt = tonumber(a[3]), { boards = 4e8, secs = 3000, show = 2, waste = 1 }
    for i = 4, #a do local k, v = a[i]:match("^(%w+)=(.*)$"); opt[k] = tonumber(v) or v end
    local own = assert(Levels.get(a[2]), "which level?")
    if own.steps then return print(("%2d %-10s %d  not for this: see the report"):format(Levels.number(own), own.id, r)) end
    local level = Room.around(own, r)
    if opt.give then
        level.give, level.spare = {}, nil
        for t, n in opt.give:gmatch("(%u)(%d+)") do level.give[TYPE[t]] = tonumber(n) end
    end
    local l = Levels.read(level)
    local list, seen, all, looked = {}, {}, nil, 0
    local function add(text) if not seen[text] then seen[text] = true; list[#list + 1] = M.read(text) end end
    if Levels.flashes(level) then
        local info = M.search(level, M.bag(level), { nodes = 1e12, secs = opt.secs, waste = opt.waste, seed = 0, each = 1, boosts = 0 },
            function(pieces) add(M.write(pieces)); return true end)
        all, looked = info.complete, info.nodes
    else all, looked = require("back").search(level, opt.boards, add) end

    local want, mirrors = {}, true
    for _, p in ipairs(l.solution) do
        if p.type ~= "MIRROR" then want[M.find(p).t], mirrors = (want[M.find(p).t] or 0) + 1, false end
    end
    for _, p in pairs(l.fixed) do mirrors = mirrors and (p.type == "MIRROR" or p.type == "SOURCE" or p.type == "WALL") end
    local paths = mirrors and require("paths") or nil
    local function count(pieces)
        local missing, has = 0, {}
        for _, q in ipairs(pieces) do has[q.p.t] = (has[q.p.t] or 0) + 1 end
        for t, n in pairs(want) do missing = missing + math.max(0, n - (has[t] or 0)) end
        return missing
    end
    local function outer(pieces)
        for _, q in ipairs(pieces) do if q.x <= r or q.y <= r or q.x > l.w - r or q.y > l.h - r then return true end end
        return false
    end
    local real = {}
    local function wins(pieces)
        if real[pieces] == nil then real[pieces] = M.run(M.toCells(level, pieces), l) ~= nil and M.needed(level, pieces) end
        return real[pieces]
    end
    -- Inside first: it is what the others are measured by
    local least, most, weak, plain, inside, outside = 99, 0, false, false, 0, {}
    for _, pieces in ipairs(list) do
        if outer(pieces) then outside[#outside + 1] = pieces
        else
            inside = inside + 1
            if (#pieces < least or count(pieces) > most) and wins(pieces) then
                least, most = math.min(least, #pieces), math.max(most, count(pieces))
            end
            if not weak and M.weak(level, pieces) and wins(pieces) then weak = true end
            if paths and not plain and paths.plain(level, pieces) then plain = true end
        end
    end
    local bad, shown = { fewer = 0, without = 0, wasted = 0, plain = 0 }, {}
    local function note(what, pieces)
        bad[what] = bad[what] + 1
        if bad[what] <= opt.show then
            local moved = {}
            for i, q in ipairs(pieces) do moved[i] = ("%d,%d %s"):format(q.x - r, q.y - r, q.p.s) end
            shown[#shown + 1] = what .. ": " .. table.concat(moved, "  ")
        end
    end
    for _, pieces in ipairs(outside) do
        if #pieces < least and wins(pieces) then note("fewer", pieces) end
        if count(pieces) > most and wins(pieces) then note("without", pieces) end
        if not weak and M.weak(level, pieces) and wins(pieces) then note("wasted", pieces) end
        if paths and not plain and paths.plain(level, pieces) then note("plain", pieces) end
    end
    if opt.give then io.write(("%-10s "):format(opt.give)) end
    print(("%2d %-10s %d  %-3s inside %5d, least %2d%s%s%s | outside %6d: fewer %d, without %d, wasted %d, plain %d%s  %d boards  %s"):format(
        Levels.number(own), own.id, r, bad.fewer + bad.without + bad.wasted + bad.plain > 0 and "BAD" or inside == 0 and not opt.give and "???" or "ok", inside, least,
        most > 0 and ", without " .. most or "", weak and ", wasted" or "", plain and ", plain" or "", #outside,
        bad.fewer, bad.without, bad.wasted, bad.plain, all and "" or "  (search cut off)", looked, table.concat(shown, " ; ")))
end })

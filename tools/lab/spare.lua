-- lua tools/lab/main.lua spare <id|all> <nodes> [every nth] [which]
-- What do spare pieces do to a level? For the pieces it gives and with a few more: how many
-- solutions, and how many of them are different ideas. Two solutions are the same idea if they
-- use the same pieces turned the same way, only in other squares.
local Levels = require "game.level_book"
local S = require "sim"
local toSim = require("check").toSim

local MORE = { {}, { M = 1 }, { M = 2 }, { O = 1 } }

-- Leaves out solutions that hold a smaller one: they have pieces that do nothing
local function needed(list)
    table.sort(list, function(a, b) return a.n < b.n end)
    local out = {}
    for _, s in ipairs(list) do
        s.has = {}
        for piece in s.s:gmatch("%S+") do s.has[piece] = true end
        local extra = false
        for _, o in ipairs(out) do
            if o.n < s.n and not extra then
                extra = true
                for piece in pairs(o.has) do extra = extra and s.has[piece] end
            end
        end
        if not extra then out[#out + 1] = s end
    end
    return out
end

local function idea(solution)
    local parts = {}
    for piece in solution:gmatch("%d+(%S+)") do parts[#parts + 1] = piece end
    table.sort(parts)
    return table.concat(parts, " ")
end

return setmetatable({ needed = needed, idea = idea }, { __call = function(_, a)
    for i, level in ipairs(Levels.LIST) do
        local flashes = Levels.read(level).lift ~= nil
        for _, r in ipairs(Levels.read(level).rings) do flashes = flashes or r.flashes ~= nil end
        if not flashes and (a[2] == level.id or a[2] == "all" and i % tonumber(a[4] or 1) == tonumber(a[5] or 0)) then
            local out = {}
            for _, more in ipairs(MORE) do
                local b, bag = toSim(level)
                local name = ""
                for t, n in pairs(more) do bag[t] = (bag[t] or 0) + n; name = name .. "+" .. n .. t end
                local _, list, complete = S.search(b, bag, tonumber(a[3]), 4000)
                list = needed(list)
                local ideas, n, least = {}, 0, 99
                for _, s in ipairs(list) do
                    local k = idea(s.s)
                    if not ideas[k] then ideas[k], n = true, n + 1 end
                    least = math.min(least, s.n)
                end
                out[#out + 1] = ("%s %d/%d%s "):format(name == "" and "now" or name, n, #list, complete and "" or "+")
            end
            print(("%2d %-10s ideas/solutions:  %s"):format(i, level.id, table.concat(out, "  |  ")))
        end
    end
end })

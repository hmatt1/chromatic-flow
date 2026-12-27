-- Turns a board into a line of text and back, so a machine is still there next time.
-- The light in the boosters' glass is included: it is the machine's memory.
--
-- "1" and then one entry per piece: x,y,TYPE,settings, and for a booster its glass.

local Board = {}

local VERSION = "1"
local COLOR, ORIENT = { R = true, G = true, B = true }, { NW = true, NE = true, SE = true, SW = true }
local OPPOSITE = { N = "S", S = "N", E = "W", W = "E" }

-- Is s made of `n` to `most` different faces?
local function faces(s, n, most)
    if #s < n or #s > (most or n) then return false end
    local seen = {}
    for f in s:gmatch(".") do
        if not OPPOSITE[f] or seen[f] then return false end
        seen[f] = true
    end
    return true
end

-- How each piece's settings are written and read. Reading returns nil for nonsense.
local TYPES = {
    SOURCE = {
        write = function(c) return c.color .. c.dir end,
        read = function(s)
            local color, dir = s:sub(1, 1), s:sub(2)
            return COLOR[color] and faces(dir, 1) and { color = color, dir = dir } or nil
        end,
    },
    MIRROR = {
        write = function(c) return c.orient end,
        read = function(s) return ORIENT[s] and { orient = s } or nil end,
    },
    ORB = {
        write = function(c) return c.outputs[1] and table.concat(c.outputs) or "none" end,
        read = function(s)
            if s == "none" then return { outputs = {} } end
            if not faces(s, 1, 4) then return nil end
            local outputs = {}
            for f in s:gmatch(".") do outputs[#outputs + 1] = f end
            return { outputs = outputs }
        end,
    },
    PRISM = {
        write = function(c) return c.inputFace .. c.outputR .. c.outputG .. c.outputB end,
        read = function(s)
            return faces(s, 4) and { inputFace = s:sub(1, 1), outputR = s:sub(2, 2), outputG = s:sub(3, 3), outputB = s:sub(4, 4) } or nil
        end,
    },
    BOOSTER = {
        write = function(c) return c.passFace .. c.exitFace .. c.feedFace end,
        read = function(s)
            if not faces(s, 3) or OPPOSITE[s:sub(1, 1)] ~= s:sub(2, 2) then return nil end
            return { passFace = s:sub(1, 1), exitFace = s:sub(2, 2), feedFace = s:sub(3, 3) }
        end,
    },
    WALL = {
        write = function(c) return c.look or "glass" end,
        read = function(s)
            if s == "glass" then return {} end
            return s == "steel" and { look = "steel" } or nil
        end,
    },
}

function Board.encode(grid)
    local keys, out = {}, { VERSION }
    for key in pairs(grid.cells) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local cell = grid.cells[key]
        local entry = key .. "," .. cell.type .. "," .. TYPES[cell.type].write(cell.config)
        local g = cell.glass
        if g and g.r + g.g + g.b > 0 then
            entry = entry .. string.format(",%.4f,%.4f,%.4f", g.r, g.g, g.b)
        end
        out[#out + 1] = entry
    end
    return table.concat(out, ";")
end

-- Puts the pieces described by str on the grid. Anything that makes no sense is left out.
function Board.decode(str, grid)
    if type(str) ~= "string" or str:match("^[^;]*") ~= VERSION then return end
    for entry in str:gmatch(";([^;]+)") do
        local x, y, kind, settings, rest = entry:match("^(-?%d+),(-?%d+),(%u+),(%a+)(.*)$")
        local config = kind and TYPES[kind] and TYPES[kind].read(settings)
        if config then
            local r, g, b = rest:match("^,([%d.]+),([%d.]+),([%d.]+)$")
            r, g, b = tonumber(r), tonumber(g), tonumber(b)
            local glass = kind == "BOOSTER" and r and g and b and r + g + b <= 1.001 and { r = r, g = g, b = b } or nil
            grid:place(tonumber(x), tonumber(y), { type = kind, config = config, glass = glass })
        end
    end
end

return Board

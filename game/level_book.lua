-- Reads the levels in levels.lua. Each one is a map that holds the level and its solution:
--
--   .     nothing                          /  \  a mirror
--   R>    a Light: its color, its way      @NE   an Orb, with its arrows
--   #     a Block                          %W    a Prism, with the side light goes in by
--                                          +WN   a Boost: the side the beam goes in by, the side with the bolt
--   *Y>   a target ring: its color and the way light must travel into it. After it, ! is
--         a ring that needs bright light (level.bright) and ~ one that must flash (level.flashes,
--         and level.within for how many seconds that may take). Several colors, as in *RGR^,
--         have to come one after the other; as in *RB^~ they have to take turns by themselves, each
--         level.flashes times
--   ?     in front of a piece: not on the board, but part of the solution
--
-- The player gets exactly the pieces of the solution, unless level.give says otherwise.
-- level.spare is what they get on top of that, as in { MIRROR = 2 }: room to build a way of their own.
-- level.start puts some of them on the board to begin with, written the way board.lua does.
-- Around the map there are squares as good as any other, Levels.ROOM of them on every side: to push the board
-- about, and to build a little further out. A level opens on its map, so most of them are out of sight then.
-- level.steps means that the pieces of the solution are put there one after the other, and each
-- is taken off again. It lists the colors that this brings to the ring, or is empty if there is
-- only one.

local Objects = require "game.objects"
local Goals   = require "game.goals"
local Board   = require "game.board"
local List    = require "game.levels"
local Dir     = Objects.Dir

local Levels = { LIST = List.LEVELS, CHAPTERS = List.CHAPTERS }

local WAY = { ["^"] = "N", [">"] = "E", v = "S", ["<"] = "W" }
local COLORS = {
    R = { r = 1, g = 0, b = 0 }, G = { r = 0, g = 1, b = 0 }, B = { r = 0, g = 0, b = 1 },
    Y = { r = 1, g = 1, b = 0 }, M = { r = 1, g = 0, b = 1 }, C = { r = 0, g = 1, b = 1 },
    W = { r = 1, g = 1, b = 1 }, O = { r = 2, g = 1, b = 0 }, V = { r = 1, g = 0, b = 2 },
}

-- A shade between two colors has to be closer, or its neighbors would pass for it
local MATCH = { O = 0.99, V = 0.99 }

-- With only one row more, blue can go around below the red ring in Crossing, so that one keeps to its map. All
-- others stay what they are with this many: tools/lab/room.lua finds out, and has to run again after a map has changed
Levels.ROOM = 2
local TIGHT = { crossing = true }

local function readPiece(s)
    local kind = s:sub(1, 1)
    if s == "/" then return { type = "MIRROR", config = { orient = "NW" } }
    elseif s == "\\" then return { type = "MIRROR", config = { orient = "NE" } }
    elseif s == "#" then return { type = "WALL", config = {} }
    elseif kind == "@" then
        local outputs = {}
        for f in s:sub(2):gmatch(".") do outputs[#outputs + 1] = f end
        return { type = "ORB", config = { outputs = outputs } }
    elseif kind == "%" then
        local into = s:sub(2, 2)
        local r = Dir.rotateRight(into)
        return { type = "PRISM", config = { inputFace = into, outputR = r, outputG = Dir.opposite(into), outputB = Dir.opposite(r) } }
    elseif kind == "+" then
        local into, bolt, full = s:match("^%+(%u)(%u)(%u?)$")
        local glass = full ~= "" and { r = full == "R" and 1 or 0, g = full == "G" and 1 or 0, b = full == "B" and 1 or 0 } or nil
        return { type = "BOOSTER", config = { passFace = into, exitFace = Dir.opposite(into), feedFace = bolt }, glass = glass }
    elseif s:match("^[RGBYMCWOV][%^>v<]$") then
        return { type = "SOURCE", config = { color = kind, dir = WAY[s:sub(2)] } }
    end
end

-- Pieces with their squares, from "2,6 /   4,5 @E"
function Levels.pieces(text)
    local out = {}
    for x, y, token in text:gmatch("(%d+),(%d+) (%S+)") do
        local p = assert(readPiece(token), token)
        p.x, p.y = tonumber(x), tonumber(y)
        out[#out + 1] = p
    end
    return out
end

local function parse(level)
    local out = { fixed = {}, rings = {}, solution = {}, give = {}, w = 0, h = 0 }
    for line in level.map:gmatch("[^\n]+") do
        local x = 0
        for token in line:gmatch("%S+") do
            if x == 0 then out.h = out.h + 1 end
            x = x + 1
            local y = out.h
            local color, way, kind = token:match("^%*(%u+)([%^>v<])([!~]*)$")
            if color then
                local order
                if #color > 1 then
                    order = {}
                    for _ = 1, kind:find("~") and level.flashes or 1 do
                        for c in color:gmatch(".") do order[#order + 1] = COLORS[c] end
                    end
                    color = color:sub(1, 1)
                end
                out.rings[#out.rings + 1] = {
                    x = x, y = y, entryDir = WAY[way], target = COLORS[color],
                    min = kind:find("!") and (level.bright or Goals.BRIGHT) or nil,
                    flashes = kind:find("~") and (order and #order or level.flashes or 3) or nil,
                    within = kind:find("~") and level.within or nil,
                    match = MATCH[color], order = order,
                }
            elseif token ~= "." then
                local mine = token:sub(1, 1) == "?"
                local piece = readPiece(mine and token:sub(2) or token)
                assert(piece, "level " .. level.id .. ": what is " .. token .. "?")
                piece.x, piece.y = x, y
                if mine then
                    out.solution[#out.solution + 1] = piece
                    out.give[piece.type] = (out.give[piece.type] or 0) + 1
                else
                    out.fixed[x .. "," .. y] = piece
                end
            end
        end
        if x > 0 then
            assert(out.w == 0 or out.w == x, "level " .. level.id .. ": row " .. out.h .. " has " .. x .. " cells")
            out.w = x
        end
    end
    out.give = level.give or out.give
    for kind, n in pairs(level.spare or {}) do out.give[kind] = (out.give[kind] or 0) + n end
    return out
end

local parsed = {}
function Levels.read(level)
    parsed[level] = parsed[level] or parse(level)
    return parsed[level]
end

local index = {}
for i, level in ipairs(Levels.LIST) do index[level.id] = i end
function Levels.get(id) return id and Levels.LIST[index[id]] end
function Levels.number(level) return index[level.id] end

-- ── Getting on ───────────────────────────────────────────────────────────────

-- In every chapter that is open, the first three unsolved levels can be played, and solving
-- eight of its ten opens the next one. So a hard level can wait for days without holding
-- anything else up, and there is no need for a way to skip it.
-- solved is a set of ids.
local AT_ONCE, ENOUGH = 3, 8
Levels.PER_CHAPTER, Levels.ENOUGH = #Levels.LIST / #Levels.CHAPTERS, ENOUGH

function Levels.chapterOf(n) return math.ceil(n / Levels.PER_CHAPTER) end

function Levels.solvedIn(chapter, solved)
    local count = 0
    for i = (chapter - 1) * Levels.PER_CHAPTER + 1, chapter * Levels.PER_CHAPTER do
        if solved[Levels.LIST[i].id] then count = count + 1 end
    end
    return count
end

-- Levels that have made room for better ones, by the chapter they were in. Who has solved them has still earned what comes next
local GONE = { detour = 1, three = 1, passon = 2, sieve = 3, twomix = 3, strongred = 4, tight = 4, stuck = 5, loud = 5 }
function Levels.goneIn(chapter, solved)
    local n = 0
    for id, was in pairs(GONE) do if was == chapter and solved[id] then n = n + 1 end end
    return n
end
function Levels.chapterOpen(chapter, solved)
    if Levels.allOpen or chapter == 1 then return true end
    if Levels.solvedIn(chapter - 1, solved) + Levels.goneIn(chapter - 1, solved) >= ENOUGH then return true end
    -- Never close one that somebody has been in
    for later = chapter, #Levels.CHAPTERS do
        if Levels.solvedIn(later, solved) > 0 then return true end
    end
    return false
end

function Levels.isOpen(n, solved)
    if Levels.allOpen or solved[Levels.LIST[n].id] then return true end
    local chapter, before = Levels.chapterOf(n), 0
    if not Levels.chapterOpen(chapter, solved) then return false end
    for i = (chapter - 1) * Levels.PER_CHAPTER + 1, n - 1 do
        if not solved[Levels.LIST[i].id] then before = before + 1 end
    end
    return before < AT_ONCE
end

-- What to play after level n: the next one in its chapter, or else the first in the next
-- chapter. nil if that isn't open yet, or if there is nothing left.
function Levels.after(n, solved)
    local chapter = Levels.chapterOf(n)
    for i = n + 1, math.min(#Levels.LIST, (chapter + 1) * Levels.PER_CHAPTER) do
        if not solved[Levels.LIST[i].id] and Levels.isOpen(i, solved) then return Levels.LIST[i] end
    end
end

-- Where somebody is, going by what they have solved: the next one after the last of those
function Levels.current(solved)
    local last = 0
    for i, level in ipairs(Levels.LIST) do if solved[level.id] then last = i end end
    if last == 0 then return Levels.LIST[1] end
    local after = Levels.after(last, solved)
    for i = 1, after and 0 or #Levels.LIST do
        if not solved[Levels.LIST[i].id] and Levels.isOpen(i, solved) then return Levels.LIST[i] end
    end
    return after or Levels.LIST[last]
end

local function place(grid, p)
    local g = p.glass
    local config = {}
    for k, v in pairs(p.config) do config[k] = type(v) == "table" and { unpack(v) } or v end
    grid:place(p.x, p.y, { type = p.type, config = config, glass = g and { r = g.r, g = g.g, b = g.b } or nil })
end

-- Sets an empty grid up as the level: its size, its rings and its own pieces
function Levels.lay(level, grid)
    local l = Levels.read(level)
    grid.gridW, grid.gridH, grid.holes = l.w, l.h, {}
    grid.room = TIGHT[level.id] and 0 or Levels.ROOM
    -- Rings in an order change their color as they count, so every board has its own
    for i, ring in ipairs(l.rings) do
        local own = {}
        for k, v in pairs(ring) do own[k] = v end
        grid.holes[i] = own
    end
    for _, p in pairs(l.fixed) do place(grid, p) end
end

-- Puts the player's pieces there: from a saved board if there is one, or else the ones a
-- level starts with. Pieces the level doesn't give (any more) are left out. Returns whether it is
-- the saved one: a board from an older map of the level isn't used.
function Levels.fill(level, grid, saved)
    local l = Levels.read(level)
    local from = { cells = {}, place = function(self, x, y, cell) self.cells[x .. "," .. y] = cell end }
    if saved then
        Board.decode(saved, from)
        for key, own in pairs(l.fixed) do
            if not Levels.same(own, from.cells[key]) then saved = nil end
        end
    end
    if not saved then
        from.cells = {}
        Board.decode(level.start, from)
    end
    local left = Levels.left(level, grid)
    local keys = {}                       -- in the same order every time, in case there are too many
    for key in pairs(from.cells) do if key:find("^%-?%d+,%-?%d+$") then keys[#keys + 1] = key end end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local x, y = key:match("^(-?%d+),(-?%d+)$")
        local own, cell = l.fixed[key], from.cells[key]
        if own then
            if own.type == cell.type then grid:get(tonumber(x), tonumber(y)).glass = cell.glass end
        elseif (left[cell.type] or 0) > 0 and grid:place(tonumber(x), tonumber(y), cell) then
            left[cell.type] = left[cell.type] - 1
        end
    end
    return saved ~= nil
end

-- How many of each piece the player still has
function Levels.left(level, grid)
    local l, left = Levels.read(level), {}
    for kind, n in pairs(l.give) do left[kind] = n end
    for key, cell in pairs(grid.cells) do
        if not l.fixed[key] and left[cell.type] then left[cell.type] = left[cell.type] - 1 end
    end
    return left
end

-- The piece of the solution whose turn it is, in a level with steps
function Levels.step(level, goals)
    local l = Levels.read(level)
    local want = goals:wants(goals.rings[1])
    for i, color in ipairs(level.steps) do if COLORS[color] == want then return l.solution[i] end end
    return l.solution[1]
end

function Levels.isFixed(level, x, y) return Levels.read(level).fixed[x .. "," .. y] ~= nil end

function Levels.flashes(level)
    for _, ring in ipairs(Levels.read(level).rings) do if ring.flashes then return true end end
    return false
end

function Levels.solve(level, grid)
    for _, p in ipairs(Levels.read(level).solution) do place(grid, p) end
end

local function sameSet(a, b)
    if #a ~= #b then return false end
    local has = {}
    for _, f in ipairs(a) do has[f] = true end
    for _, f in ipairs(b) do if not has[f] then return false end end
    return true
end

-- Do two pieces do the same thing?
function Levels.same(a, b)
    if not a or not b or a.type ~= b.type then return false end
    local p, q = a.config, b.config
    if a.type == "SOURCE" then return p.color == q.color and p.dir == q.dir
    elseif a.type == "MIRROR" then return Objects.MIRROR_REDIRECT[p.orient] == Objects.MIRROR_REDIRECT[q.orient]
    elseif a.type == "ORB" then       -- with no point nothing comes out, and with four nothing gets in
        return sameSet(p.outputs, q.outputs) or #p.outputs % 4 == 0 and #q.outputs % 4 == 0
    elseif a.type == "PRISM" then return p.inputFace == q.inputFace
    elseif a.type == "BOOSTER" then return p.passFace == q.passFace and p.feedFace == q.feedFace end
    return true
end

-- What a hint should lead to: the answer closest to the player's board, ours if they are near none.
-- last: what this gave before, if the player has been following it. goals: only for levels with steps.
-- Returns a table:
--   next    the piece that comes next: { x, y, type, config }. nil if all are there
--   there   the player's piece on that square. If it is of the same type it only has to be set as next is,
--           if not it is in the way
--   from    { x, y } of a piece on the board to take for it, if the tray has none left
--   extra   a set of "x,y": pieces of the player's that aren't part of this answer
--   pieces  all pieces of the answer
--   ours    is it the one in levels.lua?
--   lift    only in a level with steps: the piece that is where it does its work, to be taken off again
function Levels.closest(level, grid, last, goals)
    return require("game.answers").closest(level, grid, last, goals)
end

return Levels

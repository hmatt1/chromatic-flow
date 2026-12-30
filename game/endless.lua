-- Puzzles without end: one picks Easy, Medium or Hard and plays one after the other. Nothing is counted. All that is saved is where
-- somebody is, so that it goes on there.
--
-- The boards are in endless_data.lua, for each difficulty a list of maps as in level_book.lua. They come in an order that is every
-- player's own. When all have been there they come again in another one, and each as another view of itself: mirrored, or in other colors.
--
-- One of them is a level like any other, with level.endless, but it is in no chapter: Levels.number has none for it. There is
-- one id for each difficulty, so the save has one board for each as well.

local Levels = require "game.level_book"
local Save   = require "game.save"

local Endless = {}

-- Also what the save has for each: which one is there now, counted from 0
Endless.IDS = { "endless_easy", "endless_medium", "endless_hard" }
local LAST, SEED = "endless", "endless_seed"        -- the difficulty that was played last, and what the order comes from
local INDEX = {}
for i, id in ipairs(Endless.IDS) do INDEX[id] = i end

local lists
function Endless.load()
    if lists then return end
    local ok, data = pcall(require, "game.endless_data")
    lists = {}
    for _, id in ipairs(Endless.IDS) do lists[id] = ok and type(data) == "table" and data[id:match("_(%a+)$")] or {} end
end

-- ── Views ────────────────────────────────────────────────────────────────────

local ACROSS, DOWN = { E = "W", W = "E", [">"] = "<", ["<"] = ">" }, { N = "S", S = "N", ["^"] = "v", v = "^" }
local BOTH = {}
for _, one in ipairs({ ACROSS, DOWN }) do for from, to in pairs(one) do BOTH[from] = to end end
local FLIPS = { {}, ACROSS, DOWN, BOTH }
-- What red, green and blue become, and what that makes of their mixes. Orange and violet are there only once, so they stay
local MIX = { RG = "Y", GR = "Y", RB = "M", BR = "M", GB = "C", BG = "C" }
local COLORS = {}
for i, to in ipairs({ "RGB", "BGR", "GRB", "RBG", "GBR", "BRG" }) do
    local r, g, b = to:match("(.)(.)(.)")
    COLORS[i] = { R = r, G = g, B = b, Y = MIX[r .. g], M = MIX[r .. b], C = MIX[g .. b] }
end
local SAME, SWAPPED = 1, 2                           -- red and blue

-- All that is truly the same board, as { flip, colors }; the first is the board as it is. A Prism sends its colors the same way
-- round in every mirror, so there red and blue have to be swapped with it
function Endless.views(map)
    local out, prism, own, seen = {}, map:find("%", 1, true), map:find("[OV]"), {}
    for c, to in ipairs(COLORS) do
        local new = ""                               -- what becomes of the colors that are there: one that isn't makes no difference
        for color in ("RGBYMC"):gmatch(".") do new = new .. (map:find(color, 1, true) and to[color] or "-") end
        for f = 1, prism and #FLIPS or seen[new] and 0 or #FLIPS do
            local mirrored = f == 2 or f == 3
            if (not prism or c == (mirrored and SWAPPED or SAME)) and (not own or c == SAME) then out[#out + 1] = { f, c } end
        end
        seen[new] = true
    end
    return out
end

local function turned(token, view)
    local side, color = FLIPS[view[1]], COLORS[view[2]]
    local mine, s = token:match("^(%??)(.+)$")
    local kind = s:sub(1, 1)
    if s == "/" or s == "\\" then
        if view[1] == 2 or view[1] == 3 then s = s == "/" and "\\" or "/" end
    elseif kind == "@" or kind == "%" then s = kind .. s:sub(2):gsub(".", side)
    elseif kind == "+" then s = kind .. s:sub(2, 3):gsub(".", side) .. s:sub(4):gsub(".", color)
    elseif s:find("^%*?%u+[%^>v<]") then s = s:gsub("%u", color):gsub("[%^>v<]", side) end
    return mine .. s
end

function Endless.view(map, view)
    local rows, across, down = {}, view[1] == 2 or view[1] == 4, view[1] >= 3
    for line in map:gmatch("[^\n]+") do
        local row = {}
        for token in line:gmatch("%S+") do table.insert(row, across and 1 or #row + 1, turned(token, view)) end
        table.insert(rows, down and 1 or #rows + 1, table.concat(row, " "))
    end
    return table.concat(rows, "\n")
end

-- ── One after the other ──────────────────────────────────────────────────────

-- Chance that is the same on every phone and at any time: a function that gives numbers from 1 to n
local MOST = 2147483647
local function chance(...)
    local x = 1
    for _, v in ipairs({ ... }) do x = (x * 48271 + v) % MOST end
    x = x % (MOST - 1) + 1
    return function(n)
        x = x * 16807 % MOST
        return x % n + 1
    end
end

local function seed()
    local s = Save.get(SEED)
    if type(s) ~= "number" or not (s >= 0 and s < MOST and s % 1 == 0) then          -- none yet, or damaged
        s = os.time() % MOST
        Save.set(SEED, s)
    end
    return s
end

local BEST = 20
-- The order of a round, all numbers of the list once. Only the last one asked for is kept
local orders = {}
local function order(id, round)
    local k, from, n = orders[id], seed(), #lists[id]
    if k and k.round == round and k.seed == from and #k == n then return k end
    local any = chance(from, INDEX[id], round)
    k = { round = round, seed = from }
    for i = 1, n do k[i] = i end
    local best = round == 0 and math.min(BEST, n) or n
    for i = n, 2, -1 do                          -- the best ones are the first in the file, and the first somebody plays
        local j = i > best and best + any(i - best) or any(i)
        k[i], k[j] = k[j], k[i]
    end
    orders[id] = k
    return k
end

local function boardAt(id, n)
    local count = #lists[id]
    local round = math.floor(n / count)
    return order(id, round)[n % count + 1], round
end

-- The nth of a difficulty, from 0. It depends on n and the seed in the save, and on nothing else
function Endless.level(id, n)
    Endless.load()
    if not INDEX[id] or #lists[id] == 0 then return nil end
    local board, round = boardAt(id, n)
    local map = lists[id][board]:gsub("[|;]", "\n")
    local views = Endless.views(map)
    -- As it is at first, and then all the others, beginning with any of them
    local which = round % #views
    if which > 0 then which = 1 + (which + chance(seed(), INDEX[id], board)(#views)) % (#views - 1) end
    return { id = id, endless = true, n = n, seed = seed(), board = board, map = Endless.view(map, views[which + 1]) }
end

-- The board that is there is saved as well. An update may bring other boards or another order, and nobody loses one they are at
local MAP = "_map"
local function keep(level) Save.set(level.id .. MAP, (level.map:gsub("%s*\n%s*", "|"))) end
local TOKENS = { "^%.$", "^%??[/\\#]$", "^%??@[NESW]*$", "^%??%%[NESW]$", "^%??%+[NS][EW][RGB]?$", "^%??%+[EW][NS][RGB]?$", "^[RGBYMCWOV][%^>v<]$", "^%*[RGBYMCWOV][%^>v<]!?$" }
local function sound(map)                            -- is it a board, whatever has happened to the save?
    if type(map) ~= "string" or map == "" then return false end
    for token in map:gmatch("[^%s|]+") do
        local good = false
        for _, form in ipairs(TOKENS) do good = good or token:find(form) ~= nil end
        if not good then return false end
    end
    return true
end
local function kept(id, n)
    local map = Save.get(id .. MAP)
    return sound(map) and { id = id, endless = true, kept = true, n = n, seed = seed(), map = (map:gsub("|", "\n")) } or nil
end

-- Has the player met all there is on this board? known: a set of types. What they get in the hand they have had there before, see Sandbox.known
local SIGNS = { MIRROR = "[/\\]", ORB = "@", PRISM = "%%", BOOSTER = "%+", WALL = "#" }
local function suits(map, known)
    for type, sign in pairs(SIGNS) do
        if not known[type] and map:find(sign) or known.mine and not known.mine[type] and map:find("%?" .. sign) then return false end
    end
    return true
end
local function isRight(level)                        -- can it be read? One that can't is passed over
    local ok, l = pcall(Levels.read, level)
    return ok and #l.rings > 0
end

local waiting = {}                                   -- the one that is there now, for each difficulty: never more than these are kept
local function numberOf(id)
    local n = Save.get(id)
    return type(n) == "number" and n >= 0 and n < 1e9 and n % 1 == 0 and n or nil
end

-- On to the next one the player has all pieces for: whatever isn't for them yet comes in a later round. nil if there is none.
-- The same board twice in a row only if there is no other
function Endless.next(id, known)
    Endless.load()
    local list, from = lists[id], numberOf(id) or -1
    local left = from >= 0 and #list > 0 and boardAt(id, from)
    for pass = 1, 2 do
        for n = from + 1, from + 2 * #list do
            local board = boardAt(id, n)
            if (board ~= left or pass == 2) and suits(list[board], known) then
                local level = Endless.level(id, n)
                if isRight(level) then
                    Save.set(id, n); keep(level)
                    waiting[id] = level
                    return level
                end
            end
        end
    end
end

-- The one that is there now. If it isn't for this player, or not there any more, the next one is
function Endless.get(id, known)
    if not INDEX[id] then return nil end
    Endless.load()
    local n, level = numberOf(id), waiting[id]
    if n and not (level and level.n == n and level.seed == seed()) then
        level = kept(id, n)
        if not level or not isRight(level) then level = Endless.level(id, n) end
        level = level and isRight(level) and level or nil
        if level and not level.kept and suits(level.map, known) then keep(level) end
        waiting[id] = level
    end
    if n and level and (level.kept or suits(level.map, known)) then return level end
    return Endless.next(id, known)
end

-- It comes with the second chapter
function Endless.isOpen(solved) return Levels.chapterOpen(2, solved) end

-- The difficulty that was played last, nil if there is none
function Endless.last() return INDEX[Save.get(LAST)] and Save.get(LAST) or nil end
function Endless.playing(id) Save.set(LAST, id) end

return Endless

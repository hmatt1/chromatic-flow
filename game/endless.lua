-- Puzzles without end: one picks Easy, Medium, Hard or Expert and plays one after the other. Nothing is counted. All that is saved is where
-- somebody is, so that it goes on there.
--
-- The boards are in endless_data.lua, for each difficulty a list of maps as in level_book.lua, each with the number of its idea in front: "17:. . R> ...".
-- They come in an order that is every player's own: an idea once, twice or three times in a row, a little harder every time, and then not for a long while.
-- When all have been there they come again in another order, and each as another view of itself: mirrored, or in other colors.
-- New boards go to the end of a list, behind a "---": those before it keep their order, so that nobody who is in the middle of them gets one again.
--
-- Those for Expert are in endless_expert.lua: boards that remember, and that beat. They may have more in front of the map, as "17:flashes=2;within=1.65:. . R> ...":
--   flashes, within    as in a level
--   steps              "2,6 \=3,4 B&7,7 /=5,6 G  3,4 B" is level.steps = { { "2,6 \", "3,4 B" }, { "7,7 /", "5,6 G  3,4 B" } }
--   keep, pure         the same in level.steps
-- That and the map are the text of a board: it is what is mirrored, recolored and saved.
--
-- One of them is a level like any other, with level.endless, but it is in no chapter: Levels.number has none for it. There is
-- one id for each difficulty, so the save has one board for each as well.

local Levels = require "game.level_book"
local Save   = require "game.save"
local Answers = require "game.answers"

local Endless = {}

-- Also what the save has for each: which one is there now, counted from 0
Endless.IDS = { "endless_easy", "endless_medium", "endless_hard", "endless_expert" }
local EXPERT = "endless_expert"
local LAST, SEED = "endless", "endless_seed"        -- the difficulty that was played last, and what the order comes from
local INDEX = {}
for i, id in ipairs(Endless.IDS) do INDEX[id] = i end

-- The options of a text, nil if it has none, and its map, a line for each row
local function split(text)
    local options, map = text:match("^([^:]*):(.*)$")
    return options, ((map or text):gsub("[|;]", "\n"))
end

local function listOf(id)
    local kind = id:match("_(%a+)$")
    local ok, data = pcall(require, id == EXPERT and "game.endless_expert" or "game.endless_data")
    if not ok or type(data) ~= "table" then return {} end
    return id == EXPERT and data or data[kind] or {}
end

local lists, ideas, packs                            -- by id: the texts, the idea of each, and the number of the last map before each "---" and of the last of all
-- again: there are other boards now, for the tests
function Endless.load(again)
    if lists and not again then return end
    lists, ideas, packs = {}, {}, {}
    for _, id in ipairs(Endless.IDS) do
        local maps, of, ends = {}, {}, {}
        for _, entry in ipairs(listOf(id)) do
            if entry == "---" then ends[#ends + 1] = #maps
            else
                local idea, map = entry:match("^(%d+):(.*)$")
                maps[#maps + 1], of[#maps + 1] = map or entry, tonumber(idea) or -#maps - 1          -- one without a number is an idea of its own
            end
        end
        if #maps > (ends[#ends] or 0) then ends[#ends + 1] = #maps end
        lists[id], ideas[id], packs[id] = maps, of, ends
    end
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
-- round in every mirror, so there red and blue have to be swapped with it. Cyan where there is white looks too much like it (V17)
function Endless.views(map)
    local out, prism, own, seen = {}, map:find("%", 1, true), map:find("[OV]"), {}
    local white = map:find("W[%^>v<]") and not map:find("C", 1, true)
    for c, to in ipairs(COLORS) do
        local new = ""                               -- what becomes of the colors that are there: one that isn't makes no difference
        for color in ("RGBYMC"):gmatch(".") do new = new .. (map:find(color, 1, true) and to[color] or "-") end
        for f = 1, (white and new:find("C") or not prism and seen[new]) and 0 or #FLIPS do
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

-- What is said about squares and colors in the options goes along. w, h: how large the map is
local function turnedOptions(options, view, w, h)
    local color, across, down = COLORS[view[2]], view[1] == 2 or view[1] == 4, view[1] >= 3
    return (options:gsub("[^;]+", function(one)
        local name, value = one:match("^(%a+)=(.*)$")
        if name == "keep" then return "keep=" .. value:gsub(".", color)
        elseif name == "steps" then
            return "steps=" .. value:gsub("(%d+),(%d+) ([^%s&=]+)", function(x, y, what)          -- a piece, or the color of a glass
                return (across and w + 1 - x or x) .. "," .. (down and h + 1 - y or y) .. " " .. (color[what] or turned(what, view))
            end)
        end
    end))
end

-- text: a map, or one with options
function Endless.view(text, view)
    local options, map = split(text)
    local rows, across, down, w = {}, view[1] == 2 or view[1] == 4, view[1] >= 3, 0
    for line in map:gmatch("[^\n]+") do
        local row = {}
        for token in line:gmatch("%S+") do table.insert(row, across and 1 or #row + 1, turned(token, view)) end
        w = #row
        table.insert(rows, down and 1 or #rows + 1, table.concat(row, " "))
    end
    return (options and turnedOptions(options, view, w, #rows) .. ":" or "") .. table.concat(rows, "\n")
end

-- ── What a text says ─────────────────────────────────────────────────────────

-- Adds the options to a level. Returns false if there is one that makes no sense
local STEP, GLASS = "^(%d+,%d+ [^%s=]+)=(.+)$", "^%d+,%d+ [RGBYMCW]$"
local function between(value, least, most) local n = tonumber(value); return n ~= nil and n >= least and n <= most end
local function understand(options, level)
    local steps, some = {}, false
    for one in options:gmatch("[^;]+") do
        local name, value = one:match("^(%a+)=(.+)$")
        if name == "flashes" and value:find("^[1-9]$") then level.flashes = tonumber(value)
        elseif name == "within" and between(value, 0.1, 60) then level.within = tonumber(value)
        elseif name == "pure" and between(value, 0.5, 0.9999) then steps.pure, some = tonumber(value), true
        elseif name == "keep" and value:find("^[RGB]+$") then steps.keep, some = value, true
        elseif name == "steps" then
            for step in value:gmatch("[^&]+") do
                local piece, glass = step:match(STEP)
                for g in (glass or "-"):gsub("%s%s+", ";"):gmatch("[^;]+") do if not g:find(GLASS) then return false end end
                steps[#steps + 1], some = { piece, glass }, true
            end
        else return false end
    end
    level.steps = some and steps or nil
    return true
end

-- The level that a text is, nil if it can't be read. Whether its map can: see isRight
local function make(id, n, text)
    local options, map = split(text)
    local level = { id = id, endless = true, n = n, text = text, map = map }
    return understand(options or "", level) and level or nil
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

-- Adds the numbers from first to last to an order. In the file the boards of an idea are there from the easiest to the hardest. They are cut into runs of
-- one to three, and those of the same idea are spread evenly over all of it
local RUNS = { 1, 2, 2, 3 }
local function arrange(out, of, first, last, any)
    local by, names, runs = {}, {}, {}
    for i = first, last do
        local idea = of[i]
        if not by[idea] then by[idea] = {}; names[#names + 1] = idea end
        table.insert(by[idea], i)
    end
    for _, idea in ipairs(names) do
        local mine, at, cuts = by[idea], 1, {}
        while at <= #mine do
            local n = math.min(RUNS[any(#RUNS)], #mine - at + 1)
            cuts[#cuts + 1] = { at = at, n = n, mine = mine }
            at = at + n
        end
        for i = #cuts, 2, -1 do local j = any(i); cuts[i], cuts[j] = cuts[j], cuts[i] end          -- the hard ones aren't always the last
        local shift = any(10000) / 10000
        for i, run in ipairs(cuts) do run.place = (i - 1 + shift) / #cuts; runs[#runs + 1] = run end
    end
    table.sort(runs, function(p, q) if p.place ~= q.place then return p.place < q.place end return p.mine[p.at] < q.mine[q.at] end)
    for _, run in ipairs(runs) do for i = run.at, run.at + run.n - 1 do out[#out + 1] = run.mine[i] end end
end

-- The order of a round, all numbers of the list once. Only the last one asked for is kept
local orders = {}
local function order(id, round)
    local k, from, n = orders[id], seed(), #lists[id]
    if k and k.round == round and k.seed == from and #k == n then return k end
    k = { round = round, seed = from }
    if round == 0 then
        for i, last in ipairs(packs[id]) do arrange(k, ideas[id], (packs[id][i - 1] or 0) + 1, last, chance(from, INDEX[id], i)) end
    else arrange(k, ideas[id], 1, n, chance(from, INDEX[id], 1000 + round)) end
    orders[id] = k
    return k
end

local function boardAt(id, n)
    local count = #lists[id]
    local round = math.floor(n / count)
    return order(id, round)[n % count + 1], round
end

-- The nth of a difficulty, from 0, nil if it can't be read. It depends on n and the seed in the save, and on nothing else
function Endless.level(id, n)
    Endless.load()
    if not INDEX[id] or #lists[id] == 0 then return nil end
    local board, round = boardAt(id, n)
    local text = lists[id][board]
    local views = Endless.views(text)
    -- As it is at first, and then all the others, beginning with any of them
    local which = round % #views
    if which > 0 then which = 1 + (which + chance(seed(), INDEX[id], board)(#views)) % (#views - 1) end
    local level = make(id, n, Endless.view(text, views[which + 1]))
    if level then level.seed, level.board = seed(), board end
    return level
end

local waiting = {}                                   -- the one that is there now, for each difficulty: never more than these are kept

-- The board that is there is saved as well. An update may bring other boards or another order, and nobody loses one they are at
local MAP = "_map"
local function keep(level) Save.set(level.id .. MAP, (level.text:gsub("%s*\n%s*", "|"))) end
local TOKENS = { "^%.$", "^%??[/\\#]$", "^%??@[NESW]*$", "^%??%%[NESW]$", "^%??%+[NS][EW][RGB]?$", "^%??%+[EW][NS][RGB]?$", "^[RGBYMCWOV][%^>v<]$",
    "^%?[RGB][%^>v<]$", "^%-#$", "^%*[RGBYMCWOV][%^>v<]!?~?$", "^%*[RGBYMCWOV]+[%^>v<]!?~$" }
local function sound(map)                            -- is it a board, whatever has happened to the save, and one that the bulb knows all pieces of?
    if map == "" then return false end
    for token in map:gmatch("%S+") do
        local good = false
        for _, form in ipairs(TOKENS) do good = good or token:find(form) ~= nil end
        if token:find("@.*(%u).*%1") then good = false end          -- a side that is open twice
        if not good then return false end
    end
    return true
end
local function kept(id, n)
    local text = Save.get(id .. MAP)
    local level = type(text) == "string" and make(id, n, text)
    if not level then return nil end
    level.kept, level.seed = true, seed()
    return level
end

local function numberOf(id)
    local n = Save.get(id)
    return type(n) == "number" and n >= 0 and n < 1e9 and n % 1 == 0 and n or nil
end

-- The one that is there now is no good, the game has stopped because of it: away with it
function Endless.drop(id)
    if not INDEX[id] then return end
    waiting[id] = nil
    Save.set(id .. MAP, "")
    local n = numberOf(id)
    Endless.load()
    if not n or #lists[id] == 0 then return end
    local same = #lists[id] > 1 and (boardAt(id, n + 1)) == (boardAt(id, n))          -- it could be the first of the next round as well
    Save.set(id, n + (same and 2 or 1))
end

-- Has the player met all there is on this board? known: a set of types, and what boards do. What they get in the hand they have had there before, see
-- Sandbox.known
local SIGNS = { MIRROR = "[/\\]", ORB = "@", PRISM = "%%", BOOSTER = "%+", WALL = "#" }
local function suits(text, known)
    local mine = known.mine
    for type, sign in pairs(SIGNS) do
        if not known[type] and text:find(sign) or mine and not mine[type] and text:find("[?%-]" .. sign) then return false end
    end
    if mine and not mine.SOURCE and text:find("%?%u[%^>v<]") then return false end
    return (known.beats or not text:find("~", 1, true)) and (known.remembers or not text:find("steps=", 1, true))
end
local function isRight(level)                        -- can it be read? One that can't is passed over
    if not level or not sound(level.map) then return false end
    local ok, right = pcall(function()
        local l = Levels.read(level)
        if l.w * l.h > Answers.SQUARES then return false end
        for _, step in ipairs(level.steps or {}) do
            if not sound("?" .. step[1]:match("%S+$")) then return false end
            local p = Levels.pieces(step[1])[1]
            if p.x < 1 or p.y < 1 or p.x > l.w or p.y > l.h or not l.give[p.type] then return false end          -- hints would lead nowhere
        end
        return #l.rings > 0
    end)
    return ok and right
end

-- On to the next one the player has all pieces for: whatever isn't for them yet comes in a later round. nil if there is none.
-- The same board twice in a row only if there is no other
function Endless.next(id, known)
    Endless.load()
    local list, from = lists[id], numberOf(id) or -1
    local left = from >= 0 and #list > 0 and boardAt(id, from)
    -- Which ones are for this player? Looked at first: if there is none, no order has to be made to find that out
    local fits, others = {}, 0
    for i, text in ipairs(list) do fits[i] = suits(text, known); if fits[i] and i ~= left then others = others + 1 end end
    if others == 0 and not fits[left or 0] then return nil end
    for pass = others > 0 and 1 or 2, 2 do
        for n = from + 1, from + 2 * #list do
            local board = boardAt(id, n)
            if (board ~= left or pass == 2) and fits[board] then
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
        if not isRight(level) then level = Endless.level(id, n) end
        level = isRight(level) and level or nil
        if level and not level.kept and suits(level.text, known) then keep(level) end
        waiting[id] = level
    end
    if n and level and (level.kept or suits(level.text, known)) then return level end
    return Endless.next(id, known)
end

-- It comes when the last level is solved, all four at once, and nothing hints at it before. Up to build 232 it came with the second chapter, and Expert with
-- Machines: whoever had it then has it still. In the save: 0 not there yet, 1 as it was up to then, 2 there for good, whichever level is the last one later
local OPEN, FROM_THEN, FOR_GOOD = "endless_open", 1, 2
function Endless.had(solved, id) return Levels.chapterOpen(id == EXPERT and 5 or 2, solved) end
-- id: a difficulty, or nil for the page
function Endless.isOpen(solved, id)
    if Levels.allOpen or solved[Levels.LIST[#Levels.LIST].id] or Save.get(OPEN) == FOR_GOOD then return true end
    return Save.get(OPEN) == FROM_THEN and Endless.had(solved, id)
end
-- Writes down which it is: when the game starts, and when a level is solved
function Endless.begin(solved)
    if Levels.allOpen then return end
    local was = Save.get(OPEN)
    local now = solved[Levels.LIST[#Levels.LIST].id] and FOR_GOOD or type(was) == "number" and was or Endless.had(solved) and FROM_THEN or 0
    if now ~= was then Save.set(OPEN, now) end
end

-- The difficulty that was played last, nil if there is none
function Endless.last() return INDEX[Save.get(LAST)] and Save.get(LAST) or nil end
function Endless.playing(id) Save.set(LAST, id) end

return Endless

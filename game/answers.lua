-- Which answer is a player closest to? Hints lead there, instead of talking them out of their own way.
--
-- The answers are in answers_data.lua, which is only loaded when somebody needs help for the first time.
-- tools/lab/answers.lua makes it, and has to run again after a level or a rule of light has changed.
-- There, an answer is two signs for every piece: its square, and what it is and how it is set.

local Levels = require "game.level_book"
local Solver = require "game.solver"
local Objects = require "game.objects"

local Answers = {}

-- Without " and \, so that they can stand in a string as they are
local SIGNS = "!#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[]^_`abcdefghijklmnopqrstuvwxyz{|}~"
local PIECES = [[ / \ # @N @E @NE @S @NS @ES @NES @W @NW @EW @NEW @SW @NSW @ESW %N %E %S %W +NE +NW +ES +EN +SW +SE +WN +WS
    R^ R> Rv R< G^ G> Gv G< B^ B> Bv B< @ ]]

-- What sort of piece it is and how it is set, in one word; two that do the same have the same one
local function word(p)
    local c = p.config
    if p.type == "SOURCE" then return c.color .. c.dir
    elseif p.type == "MIRROR" then return (c.orient == "NW" or c.orient == "SE") and "/" or "\\"
    elseif p.type == "ORB" then
        local mask = 0
        for _, f in ipairs(c.outputs) do mask = mask + (f == "N" and 1 or f == "E" and 2 or f == "S" and 4 or 8) end
        return "@" .. mask % 15                        -- none or all four: no light goes on either way
    elseif p.type == "PRISM" then return "%" .. c.inputFace
    elseif p.type == "BOOSTER" then return "+" .. c.passFace .. c.feedFace end
    return p.type
end

local tokens, types, numbers = {}, {}, {}              -- by number; and the number of a word
for token in PIECES:gmatch("%S+") do
    local p = Levels.pieces("1,1 " .. token)[1]
    tokens[#tokens + 1], types[#types + 1] = token, p.type
    numbers[word(p)] = #tokens
end
Answers.SQUARES = #SIGNS                               -- a larger map can't have its answers written down
local number = {}                                      -- of a sign, by its byte
for i = 1, #SIGNS do number[SIGNS:byte(i)] = i end

-- The pieces of an answer as they are kept in the file
function Answers.write(level, pieces)
    local w, out = Levels.read(level).w, {}
    for i, p in ipairs(pieces) do
        local square, kind = (p.y - 1) * w + p.x, numbers[word(p)]
        assert(square <= #SIGNS, level.id .. ": no sign for a square that far down")
        out[i] = SIGNS:sub(square, square) .. SIGNS:sub(kind, kind)
    end
    return table.concat(out)
end

-- All answers to a level, ours first: numbers in turn for the square and the piece. pieces is only there once needed
local lists = setmetatable({}, { __mode = "k" })          -- puzzles without end come and go
function Answers.of(level)
    if lists[level] then return lists[level] end
    local list = { { ours = true, pieces = Levels.read(level).solution } }
    local text = Answers.write(level, list[1].pieces)
    text = text .. " " .. (require("game.answers_data")[level.id] or "")
    for one in text:gmatch("%S+") do
        local a = #list == 1 and #list[1] == 0 and list[1] or {}
        for i = 1, #one do a[i] = number[one:byte(i)] end
        if not a.ours then list[#list + 1] = a end
    end
    lists[level] = list
    return list
end

function Answers.pieces(level, answer)
    if not answer.pieces then
        local w, out = Levels.read(level).w, {}
        for i = 1, #answer, 2 do
            local square = answer[i] - 1
            out[#out + 1] = Levels.pieces(("%d,%d %s"):format(square % w + 1, math.floor(square / w) + 1, tokens[answer[i + 1]]))[1]
        end
        answer.pieces = out
    end
    return answer.pieces
end

-- What the known answers have of this type on a square, each once. If none has one there: what they have of it anywhere
function Answers.at(level, x, y, type)
    local here, all, l = {}, {}, Levels.read(level)
    local square = x >= 1 and x <= l.w and y >= 1 and y <= l.h and (y - 1) * l.w + x or nil          -- beyond the map there is none
    for _, a in ipairs(Answers.of(level)) do
        for i = 1, #a, 2 do
            local kind = a[i + 1]
            if types[kind] == type then
                all[kind] = true
                if a[i] == square then here[kind] = true end
            end
        end
    end
    local out = {}
    for kind in pairs(next(here) and here or all) do out[#out + 1] = Levels.pieces("1,1 " .. tokens[kind])[1] end
    return out
end

local function sameSquare(p, q) return p and q and p.x == q.x and p.y == q.y end

-- How far is a board from an answer? One for every piece that has to be set, put there or taken away. And
-- how many pieces are on the right square already?
local function distance(answer, at, mine)
    local right, turned = 0, 0
    for i = 1, #answer, 2 do
        local there, wanted = at[answer[i]], answer[i + 1]
        if there == wanted then right = right + 1
        elseif there and types[there] == types[wanted] then turned = turned + 1 end
    end
    return #answer / 2 + mine - 2 * right - turned, right + turned
end

-- Does light come to the piece on this square?
local function reached(beams, x, y)
    for d, v in pairs({ N = { 0, -1 }, E = { 1, 0 }, S = { 0, 1 }, W = { -1, 0 } }) do
        local b = beams[x - v[1] .. "," .. y - v[2] .. "," .. d]
        if b and b.r + b.g + b.b > 0 then return true end
    end
    return false
end

-- A level in which the order counts has steps, each a piece that has to do its work somewhere before it goes on: { "3,5 /", "3,2 B" } is
-- a Mirror on 3,5 until the glass of the Boost on 3,2 is blue. It can be a mix, and there can be several, all at the same time. What the glass holds tells how far somebody is, not what they have done, so it is
-- right whatever they try, and also for a board that was left. Returns the number of the step that is next, one more than there are if all are done
-- How much the glass is of a color, 0 to 1, by the same measure as a ring has (Goals). A ring takes 0.96. A step asks for a little more, so that what is passed on
-- from there is still right in the end; a mix never gets that even. steps.pure: a level that needs more, or gets along with less
local PURE, MIXED = 0.995, 0.97
local function like(g, color)
    local t = Objects.LIGHTS[color]
    local size = math.sqrt((g.r ^ 2 + g.g ^ 2 + g.b ^ 2) * (t[1] ^ 2 + t[2] ^ 2 + t[3] ^ 2))
    return g.r + g.g + g.b > 0.5 and (g.r * t[1] + g.g * t[2] + g.b * t[3]) / size or 0
end
local function holds(level, grid, text)
    for key, color in text:gmatch("(%S+) (%u)") do
        local cell = grid.cells[key]
        if not (cell and cell.glass) or like(cell.glass, color) < (("RGB"):find(color) and (level.steps.pure or PURE) or MIXED) then return false end
    end
    return true
end
function Answers.step(level, grid)
    for i = #level.steps, 1, -1 do if holds(level, grid, level.steps[i][2]) then return i + 1 end end
    return 1
end

-- steps.keep: colors that are only in the glass, and nowhere else on the board. Is one of them gone? Then nothing leads on from here
function Answers.lost(level, grid)
    for color in (level.steps and level.steps.keep or ""):gmatch(".") do
        local there = false
        for _, cell in pairs(grid.cells) do there = there or cell.type == "BOOSTER" and cell.glass and like(cell.glass, color) >= (level.steps.pure or PURE) end
        if not there then return true end
    end
    return false
end

-- The next step, as Levels.closest has it. A piece that lies where it belongs has only to do its work: then there is nothing next
local function closestStep(level, grid, step)
    local p, extra = Levels.pieces(level.steps[step][1])[1], {}
    local there, l = grid.cells[p.x .. "," .. p.y], Levels.read(level)
    local near = { ours = true, pieces = { p }, extra = extra, step = step }          -- no answer: that comes after the last step
    for key in pairs(grid.cells) do if not l.fixed[key] and key ~= p.x .. "," .. p.y then extra[key] = true end end
    if Levels.same(p, there) then near.waits = true; return near end
    near.next, near.there = p, there
    near.from = Answers.spare(level, grid, near)
    return near
end

-- See Levels.closest
function Answers.closest(level, grid, last)
    local step = level.steps and Answers.step(level, grid)
    if step and level.steps[step] then return closestStep(level, grid, step) end
    local l, at, mine, extra, away, block, own = Levels.read(level), {}, 0, {}, {}, nil, nil
    local beams
    local function light() beams = beams or Solver.compile(grid:toLayout()).beams; return beams end
    for key, cell in pairs(grid.cells) do
        if l.lift and cell.type == l.lift.type and not l.fixed[key] then block = key       -- it comes last, wherever it is
        elseif not l.fixed[key] then
            local x, y = key:match("^(-?%d+),(-?%d+)$")
            x, y = tonumber(x), tonumber(y)
            -- Beyond the map there is no part of any answer, see Levels.ROOM. But one that light comes to is a way of the player's own
            local out = x < 1 or y < 1 or x > l.w or y > l.h
            if not out then at[(y - 1) * l.w + x] = numbers[word(cell)] end
            if out and (cell.type == "SOURCE" or reached(light(), x, y)) then own, away[key] = true, true else mine, extra[key] = mine + 1, true end
        end
    end

    -- Of two that are as close, the one that keeps more of what the player has; ours is the first, and stays if
    -- that is the same too. No step towards an answer brings another one closer than it, so they can be followed
    local list = Answers.of(level)
    local best, least, most = nil, math.huge, 0
    for i = 1, #list do
        local far, shared = distance(list[i], at, mine)
        if far < least and (i == 1 or shared > 0) or far == least and shared > most then best, least, most = list[i], far, shared end
    end
    -- A piece that takes several taps to set may look like another answer on the way
    if last and last.answer and last.answer ~= best and distance(last.answer, at, mine) <= least + 1 then best = last.answer end

    local near = { answer = best, ours = best.ours or false, pieces = Answers.pieces(level, best), extra = extra, away = away, own = own, step = step }
    local open = {}
    for _, p in ipairs(near.pieces) do
        local key = p.x .. "," .. p.y
        local there = grid.cells[key]
        if there and there.type == p.type then extra[key] = nil end
        if not Levels.same(p, there) then
            open[#open + 1] = p
            if last and last.answer == best and sameSquare(last.next, p) then near.next = p end
            if there and there.type == p.type then near.turn = near.turn or p end
        end
    end
    near.next, near.turn = near.next or near.turn, nil
    if not near.next and open[1] then                  -- one that light reaches makes sense from what is there
        local beams = light()
        for _, p in ipairs(open) do
            for _, d in ipairs({ "N", "E", "S", "W" }) do
                local b = beams[p.x .. "," .. p.y .. "," .. d]
                if not near.next and b and b.r + b.g + b.b > 0 then near.next = p end
            end
        end
        near.next = near.next or open[1]
    end
    near.all = open[1] == nil
    if l.lift and near.all and not next(extra) then           -- now the Block does its work, and is taken off again
        if block == l.lift.x .. "," .. l.lift.y then near.lift = l.lift
        else near.next, extra[block or ""] = l.lift, block and true or nil end
    end
    if near.next then
        near.there = grid.cells[near.next.x .. "," .. near.next.y]
        near.from = Answers.spare(level, grid, near)
    end
    return near
end

-- If the tray has none left of the piece that comes next: the one on the board that can be taken for it. One that is
-- set the same way, or else the nearest
function Answers.spare(level, grid, near)
    local p = near.next
    if near.there and near.there.type == p.type or (Levels.left(level, grid)[p.type] or 0) > 0 then return nil end
    local best, least
    -- away: those of a way of the player's own beyond the map. Whoever wants to be led in spite of it needs them back
    for _, set in ipairs({ near.extra, near.away }) do for key in pairs(set) do
        local cell, x, y = grid.cells[key], key:match("^(-?%d+),(-?%d+)$")
        if cell.type == p.type then
            x, y = tonumber(x), tonumber(y)
            local far = math.abs(x - p.x) + math.abs(y - p.y) + (Levels.same(p, cell) and 0 or 100) + (y * 100 + x) / 1e5
            if not least or far < least then best, least = { x = x, y = y }, far end
        end
    end end
    return best
end

return Answers

-- Which answer is a player closest to? Hints lead there, instead of talking them out of their own way.
--
-- The answers are in answers_data.lua, which is only loaded when somebody asks for the first hint.
-- tools/lab/answers.lua makes it, and has to run again after a level or a rule of light has changed.
-- There, an answer is two signs for every piece: its square, and what it is and how it is set.

local Levels = require "game.level_book"
local Solver = require "game.solver"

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
local lists = {}
function Answers.of(level)
    if lists[level] then return lists[level] end
    local list = { { ours = true, pieces = Levels.read(level).solution } }
    local text = Answers.write(level, list[1].pieces)
    if not level.steps then text = text .. " " .. (require("game.answers_data")[level.id] or "") end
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

-- See Levels.closest
function Answers.closest(level, grid, last, goals)
    local l, at, mine, extra = Levels.read(level), {}, 0, {}
    for key, cell in pairs(grid.cells) do
        if not l.fixed[key] then
            local x, y = key:match("^(-?%d+),(-?%d+)$")
            x, y = tonumber(x), tonumber(y)
            -- Beyond the map there is no part of any answer, see Levels.ROOM
            if x >= 1 and y >= 1 and x <= l.w and y <= l.h then at[(y - 1) * l.w + x] = numbers[word(cell)] end
            mine, extra[key] = mine + 1, true
        end
    end

    if level.steps then                -- a piece that does its work, and is taken off again
        local p = goals and Levels.step(level, goals) or l.solution[1]
        local key = p.x .. "," .. p.y
        local near = { ours = true, pieces = { p }, extra = extra, steps = true }
        if Levels.same(p, grid.cells[key]) then near.lift, extra[key] = p, nil
        else near.next, near.there = p, grid.cells[key] end
        near.from = near.next and Answers.spare(level, grid, near)
        return near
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

    local near = { answer = best, ours = best.ours or false, pieces = Answers.pieces(level, best), extra = extra }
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
        local beams = Solver.compile(grid:toLayout()).beams
        for _, p in ipairs(open) do
            for _, d in ipairs({ "N", "E", "S", "W" }) do
                local b = beams[p.x .. "," .. p.y .. "," .. d]
                if not near.next and b and b.r + b.g + b.b > 0 then near.next = p end
            end
        end
        near.next = near.next or open[1]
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
    for key in pairs(near.extra) do
        local cell, x, y = grid.cells[key], key:match("^(-?%d+),(-?%d+)$")
        if cell.type == p.type then
            x, y = tonumber(x), tonumber(y)
            local far = math.abs(x - p.x) + math.abs(y - p.y) + (Levels.same(p, cell) and 0 or 100) + (y * 100 + x) / 1e5
            if not least or far < least then best, least = { x = x, y = y }, far end
        end
    end
    return best
end

return Answers

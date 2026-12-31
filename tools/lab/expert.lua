-- The boards of the endless mode that have time in them: memory, machines, and both. From the root of the repo, with LuaJIT:
--
--   luajit tools/lab/main.lua expert make <family> <seed> <minutes> <file> [files to go on from] [tries=n]
--        family: memory, machines, both, or one kind of both: both/lift, both/calm, both/hold, both/wake. Minutes are those of the processor; with tries the
--        same seed always gives the same. What the other files have enough of isn't made again
--   luajit tools/lab/main.lua expert pick <files> [most=120] [share=40]     chooses the best, not too many alike: game/endless_expert.lua, and beside it, in
--        .opencode/work/endless/expert_searched.txt, how far each was searched. most: of a family, share: of each kind of both
--   luajit tools/lab/main.lua expert check [part of]     every limit for every board in it, with the real game
--   luajit tools/lab/main.lua expert show <n>            one of them, how it is done, and what is wrong with it
--
-- What there is:
--   memory    glass that feeds itself keeps the last color it was shown. One piece, or two, used one after the other. The board is made first, at random; then
--             everything is tried that can be done with the piece, one move after the other, and only then the rings are put there: where light gets that
--             nobody can bring there in fewer moves. So how many moves it takes is known, not guessed
--   machine   circles of glass, laid out by a router or grown out of others. Whatever beats gets rings, and some of its pieces go into the tray
--   hold      a beat that writes into memory
--   wake      memory that stands where one of the Lights of a circle was, and starts it
--   calm      beats as it comes, and has to come to rest
--   lift      two that hold each other back: a Block turns them over, and has to come off again
-- A quick copy of the light finds them. Nothing is in that the real one doesn't say yes to: Levels.read, Solver, Goals, and for the steps Levels.closest.
local ffi = require "ffi"
local Levels = require "game.level_book"
local Goals, Grid, Solver, Objects = require "game.goals", require "game.grid", require "game.solver", require "game.objects"
local Rules = Objects.Rules
local floor, min, max, sqrt, exp, abs, rnd = math.floor, math.min, math.max, math.sqrt, math.exp, math.abs, math.random

local X = {}                                                  -- what this file gives to others
local ROOM, STEP = Levels.ROOM, Rules.STEP
local LAMP, MIRROR, ORB, PRISM, BOOST, STEEL, RING = 1, 2, 3, 4, 5, 6, 7
local NAMES, WAYS = { [0] = "N", "E", "S", "W" }, { [0] = "^", ">", "v", "<" }
local FACE, WAY = { N = 0, E = 1, S = 2, W = 3 }, { ["^"] = 0, [">"] = 1, v = 2, ["<"] = 3 }
local COLORS = { "R", "G", "B", "Y", "M", "C", "W", "O", "V" }
local WANT = { R = { 1, 0, 0 }, G = { 0, 1, 0 }, B = { 0, 0, 1 }, Y = { 1, 1, 0 }, M = { 1, 0, 1 }, C = { 0, 1, 1 }, W = { 1, 1, 1 }, O = { 2, 1, 0 }, V = { 1, 0, 2 } }
local CLEAR = { O = 0.994, V = 0.994 }                        -- how close our own answer has to be, 0.985 for the others
local ALIKE = { { "Y", "O" }, { "B", "V" }, { "M", "V" } }     -- V17; white is only in Lights here
local function pick(list) return list[rnd(#list)] end
local function has(mask, f) return floor(mask / 2 ^ f) % 2 == 1 end

-- ── Pieces ───────────────────────────────────────────────────────────────────

-- By how they are written in a map, without the ? of the player's own
local TOKEN = {}
local function T(s)
    if TOKEN[s] then return TOKEN[s] end
    local t, kind = { s = s }, s:sub(1, 1)
    if s == "/" or s == "\\" then t.k, t.a, t.b = MIRROR, s == "/" and 0 or 1, 0
    elseif s == "#" then t.k, t.a, t.b = STEEL, 0, 0
    elseif kind == "@" then
        t.k, t.a, t.b, t.n = ORB, 0, 0, #s - 1
        for f in s:sub(2):gmatch(".") do t.a = t.a + 2 ^ FACE[f] end
    elseif kind == "%" then t.k, t.a, t.b = PRISM, FACE[s:sub(2, 2)], 0
    elseif kind == "+" then
        local a, b, full = s:match("^%+(%u)(%u)(%u?)$")
        t.k, t.a, t.b, t.full = BOOST, FACE[a], FACE[b], full ~= "" and full or nil
    elseif kind == "*" then
        local color, way, how = s:match("^%*(%u+)([%^>v<])([!~]*)$")
        t.k, t.a, t.b, t.color, t.flash, t.bright = RING, 0, WAY[way], color, how:find("~") ~= nil, how:find("!") ~= nil
    else
        local color, way = s:match("^(%u)([%^>v<])$")
        assert(color, "what is " .. s)
        t.k, t.a, t.b, t.color = LAMP, color, WAY[way], color
    end
    TOKEN[s] = t
    return t
end
local ORBS = {}
for mask = 1, 14 do
    local s = "@"
    for f = 0, 3 do if has(mask, f) then s = s .. NAMES[f] end end
    ORBS[#ORBS + 1] = T(s)
end
local BOOSTS, PRISMS = {}, {}
for i = 0, 3 do
    PRISMS[i + 1] = T("%" .. NAMES[i])
    BOOSTS[#BOOSTS + 1] = T("+" .. NAMES[i] .. NAMES[(i + 1) % 4]); BOOSTS[#BOOSTS + 1] = T("+" .. NAMES[i] .. NAMES[(i + 3) % 4])
end
local OPTIONS = { M = { T "/", T "\\" }, O = ORBS, P = PRISMS, B = BOOSTS, ["#"] = { T "#" } }
local LETTER = { [LAMP] = "L", [MIRROR] = "M", [ORB] = "O", [PRISM] = "P", [BOOST] = "B", [STEEL] = "#" }

-- ── A board ──────────────────────────────────────────────────────────────────

-- at: by square. Squares are numbers, with room around the map and a border around that. own: the player's
local WIDE, HIGH = 8 + 2 * ROOM + 2, 11 + 2 * ROOM + 2
local SIZE = WIDE * HIGH
local GO = { [0] = -WIDE, 1, WIDE, -1 }
local Board = {}
Board.__index = Board
X.Board = Board
function Board.new(w, h) return setmetatable({ w = w, h = h, at = {}, own = {} }, Board) end
local function square(x, y) return (y + ROOM) * WIDE + x + ROOM end
local function xy(c) return c % WIDE - ROOM, floor(c / WIDE) - ROOM end
local function inside(b, c) local x, y = xy(c); return x >= 1 and y >= 1 and x <= b.w and y <= b.h end
function Board:copy()
    local b = Board.new(self.w, self.h)
    for c, t in pairs(self.at) do b.at[c] = t end
    for c in pairs(self.own) do b.own[c] = true end
    b.lift, b.opt = self.lift, self.opt
    return b
end
function Board:squares()
    local list = {}
    for c in pairs(self.at) do list[#list + 1] = c end
    table.sort(list)
    return list
end
-- As a list for the light, Boosts first. bare: without the player's
function Board:list(bare)
    local list = {}
    for _, c in ipairs(self:squares()) do if not (bare and self.own[c]) then list[#list + 1] = { c, self.at[c] } end end
    table.sort(list, function(p, q)
        local a, b = p[2].k == BOOST, q[2].k == BOOST
        if a ~= b then return a end
        return p[1] < q[1]
    end)
    return list
end
function Board:text()
    local rows = {}
    for y = 1, self.h do
        local row = {}
        for x = 1, self.w do
            local c = square(x, y)
            row[x] = self.lift == c and "-#" or self.at[c] and (self.own[c] and "?" or "") .. self.at[c].s or "."
        end
        rows[y] = table.concat(row, " ")
    end
    return table.concat(rows, "|") .. "|"
end
function Board.read(text)
    local rows = {}
    for line in text:gmatch("[^|\n]+") do
        local row = {}
        for token in line:gmatch("%S+") do row[#row + 1] = token end
        if #row > 0 then rows[#rows + 1] = row end
    end
    local b = Board.new(#rows[1], #rows)
    for y, row in ipairs(rows) do for x, s in ipairs(row) do
        local c = square(x, y)
        if s == "-#" then b.lift = c
        elseif s ~= "." then
            if s:sub(1, 1) == "?" then b.own[c] = true; s = s:sub(2) end
            b.at[c] = T(s)
        end
    end end
    return b
end
function Board:rings()
    local out = {}
    for _, c in ipairs(self:squares()) do if self.at[c].k == RING then out[#out + 1] = c end end
    return out
end
function Board:mine()
    local out = {}
    for _, c in ipairs(self:squares()) do if self.own[c] then out[#out + 1] = c end end
    return out
end
local function where(c, t) local x, y = xy(c); return x .. "," .. y .. " " .. t.s end

-- ── Light, quickly ───────────────────────────────────────────────────────────

-- What solver.lua does, on numbers alone. It says what is worth a look; whether a board is good, the real one says
local E = {}
local MOST = 48
local SQ, K, A, B, CELL, ORD = ffi.new("int[?]", SIZE), ffi.new("int[?]", MOST), ffi.new("int[?]", MOST), ffi.new("int[?]", MOST), ffi.new("int[?]", MOST), ffi.new("int[?]", MOST)
local TO, F, LEN = ffi.new("int[?]", MOST * 4), ffi.new("double[?]", MOST * 4), ffi.new("int[?]", MOST * 4)
local I, O = ffi.new("double[?]", MOST * 12), ffi.new("double[?]", MOST * 12)
local GL, GN = ffi.new("double[?]", MOST * 3), ffi.new("double[?]", MOST * 3)
local TO2, INS = ffi.new("int[?]", MOST * 4), ffi.new("double[?]", MOST * 8)          -- where in I a side's light goes; which sides of an Orb take light, and how much each lets out
local TURN = ffi.new("int[2][4]", { { 3, 2, 1, 0 }, { 1, 0, 3, 2 } })
local LIGHT = ffi.new("double[?]", MOST * 3)
local N, frameW, frameH, used = 0, 0, 0, {}
local FADES = {}                                              -- by length; weaker: every way counted as if a little less light went over it
local BIT = { [0] = 1, 2, 4, 8 }
local function fades(weaker) for n = 0, 20 do FADES[n] = exp(-Solver.DECAY * n) * (weaker or 1) end end
fades()
E.fades = fades

local seen = {}
local function visit(n, k)
    seen[n] = true
    for d = 0, 3 do
        local to = TO[n * 4 + d]
        if to >= 0 then local m = floor(to / 4); if not seen[m] then k = visit(m, k) end end
    end
    ORD[k] = n
    return k - 1
end
-- list: { square, piece } for all there is, more: some more of them
function E.load(b, list, more)
    if frameW ~= b.w or frameH ~= b.h then
        frameW, frameH = b.w, b.h
        for c = 0, SIZE - 1 do local x, y = c % WIDE, floor(c / WIDE); SQ[c] = (x < 1 or y < 1 or x > b.w + 2 * ROOM or y > b.h + 2 * ROOM) and -1 or 0 end
    else for i = 1, #used do SQ[used[i]] = 0 end end
    for i = #used, 1, -1 do used[i] = nil end
    N = 0
    for part = 1, more and 2 or 1 do
        for _, q in ipairs(part == 1 and list or more) do
            local c, t = q[1], q[2]
            used[#used + 1] = c
            if t.k == RING then SQ[c] = -2
            else
                K[N], CELL[N], SQ[c] = t.k, c, N + 1
                A[N], B[N] = t.k == LAMP and 0 or t.a, t.b
                if t.k == ORB then for f = 0, 3 do local on = has(t.a, f); INS[N * 8 + f], INS[N * 8 + 4 + f] = on and 0 or 1, on and 1 / t.n or 0 end end
                if t.k == LAMP then local v = Objects.LIGHTS[t.color]; for i = 0, 2 do LIGHT[N * 3 + i] = v[i + 1] * Solver.LAMP end end
                N = N + 1
            end
        end
    end
    for n = 0, N - 1 do
        local k, a = K[n], A[n]
        for d = 0, 3 do
            local s = n * 4 + d
            local on = k == MIRROR or k == LAMP and d == B[n] or k == ORB and has(a, d) or k == PRISM and d ~= a or k == BOOST and d == (a + 2) % 4
            TO[s], TO2[s], F[s] = -2, 0, 0
            if on then
                local c, len = CELL[n], 0
                repeat c = c + GO[d]; len = len + 1 until SQ[c] ~= 0
                LEN[s] = len
                if SQ[c] > 0 then TO[s], F[s] = (SQ[c] - 1) * 4 + (d + 2) % 4, FADES[len]; TO2[s] = TO[s] * 3 else TO[s] = -1 end
            end
        end
    end
    for n = 0, N - 1 do seen[n] = false end
    local k = N - 1
    for n = 0, N - 1 do if K[n] == LAMP and not seen[n] then k = visit(n, k) end end
    for n = 0, N - 1 do if not seen[n] then k = visit(n, k) end end
    ffi.fill(I, N * 12 * 8); ffi.fill(O, N * 12 * 8); ffi.fill(GL, N * 3 * 8)
    for n = 0, N * 3 - 1 do GN[n] = 1 end
end
local function gains(n)
    local r, g, b = GL[n * 3], GL[n * 3 + 1], GL[n * 3 + 2]
    local top = max(r, g, b)
    if top <= 0 then GN[n * 3], GN[n * 3 + 1], GN[n * 3 + 2] = 1, 1, 1 return end
    local x = r + g + b
    local full = x >= 1 and 1 or x * x * (3 - 2 * x)
    local k = 3 * full / top
    GN[n * 3], GN[n * 3 + 1], GN[n * 3 + 2] = 1 - full + k * r, 1 - full + k * g, 1 - full + k * b
end
-- Written out for all four sides, so that the compiler has no short loops to stumble over. $ is a side, and what follows it is there for each
local LIGHT_SOURCE = [[
local K, A, I, O, TO2, F, GN, LIGHT, TURN, INS, ORD, B, exp, EPS = ...
return function(sweeps, N)
    for sweep = 1, sweeps do
        local change = 0
        for i = 0, N - 1 do
            local n = ORD[i]
            local k, at = K[n], n * 12
            if k == 3 then
                local e = n * 8
                local r = <I[at + $0] * INS[e + $]>
                local g = <I[at + $0 + 1] * INS[e + $]>
                local b = <I[at + $0 + 2] * INS[e + $]>
                !local s$ = INS[e + 4 + $]; O[at + $0], O[at + $0 + 1], O[at + $0 + 2] = r * s$, g * s$, b * s$!
            elseif k == 2 then
                local t = A[n]
                !local o$ = at + TURN[t][$] * 3; O[o$], O[o$ + 1], O[o$ + 2] = I[at + $0], I[at + $0 + 1], I[at + $0 + 2]!
            elseif k == 5 then
                local a, g3 = A[n], n * 3
                local q, o = at + a * 3, at + (a + 2) % 4 * 3
                local r, g, b = I[q] * GN[g3], I[q + 1] * GN[g3 + 1], I[q + 2] * GN[g3 + 2]
                local sum = r + g + b
                if sum > 4 then local more = (4 + 4 * (1 - exp(-(sum - 4) / 4))) / sum; r, g, b = r * more, g * more, b * more end
                O[o], O[o + 1], O[o + 2] = r, g, b
            elseif k == 1 then
                local o = at + B[n] * 3
                O[o], O[o + 1], O[o + 2] = LIGHT[n * 3], LIGHT[n * 3 + 1], LIGHT[n * 3 + 2]
            elseif k == 4 then
                local a = A[n]
                local q = at + a * 3
                O[at + (a + 1) % 4 * 3], O[at + (a + 2) % 4 * 3 + 1], O[at + (a + 3) % 4 * 3 + 2] = I[q], I[q + 1], I[q + 2]
            end
            !do
                local q, fade = TO2[n * 4 + $], F[n * 4 + $]
                if fade > 0 then
                    local r, g, b = O[at + $0] * fade, O[at + $0 + 1] * fade, O[at + $0 + 2] * fade
                    if r + g + b < EPS then r, g, b = 0, 0, 0 end
                    local x, y, z = r - I[q], g - I[q + 1], b - I[q + 2]
                    change = change + x * x + y * y + z * z
                    I[q], I[q + 1], I[q + 2] = r, g, b
                end
            end!
        end
        if change < 4e-8 then return true end
    end
    return false
end
]]
LIGHT_SOURCE = LIGHT_SOURCE:gsub("!(.-)!", function(part) local t = {}; for f = 0, 3 do t[f + 1] = part:gsub("%$0", tostring(f * 3)):gsub("%$", tostring(f)) end return table.concat(t, " ") end)
    :gsub("<(I.-)>", function(part) local t = {}; for f = 0, 3 do t[f + 1] = part:gsub("%$0", tostring(f * 3)):gsub("%$", tostring(f)) end return table.concat(t, " + ") end)
local shineAll = assert(loadstring(LIGHT_SOURCE))(K, A, I, O, TO2, F, GN, LIGHT, TURN, INS, ORD, B, exp, Solver.EPSILON)
function E.light(sweeps)
    for n = 0, N - 1 do if K[n] == BOOST then gains(n) end end
    return shineAll(sweeps, N)
end
local KEEP = exp(-Rules.FADE * STEP)
local ADD = Rules.FILL * (1 - KEEP) / Rules.FADE
-- One step. Returns how much changed in the glass
function E.step()
    local change = 0
    for n = 0, N - 1 do if K[n] == BOOST then
        local q, g3 = (n * 4 + B[n]) * 3, n * 3
        local r, g, b = GL[g3] * KEEP + I[q] * ADD, GL[g3 + 1] * KEEP + I[q + 1] * ADD, GL[g3 + 2] * KEEP + I[q + 2] * ADD
        local sum = r + g + b
        if sum > 1 then r, g, b = r / sum, g / sum, b / sum end
        change = change + abs(r - GL[g3]) + abs(g - GL[g3 + 1]) + abs(b - GL[g3 + 2])
        GL[g3], GL[g3 + 1], GL[g3 + 2] = r, g, b
    end end
    E.light(24)
    return change
end
-- Lets it run until the glass stands still, at most so many steps. Returns whether it does
function E.rest(steps)
    local calm = 0                                            -- what is left of a color fades for seconds, and does nothing any more
    for i = 1, steps do
        calm = E.step() < 4e-4 and calm + 1 or 0
        if calm == 6 then return true, i end
    end
    return false, steps
end
local function sumOf(at) return O[at] + O[at + 1] + O[at + 2] end
local function fits(name, r, g, b)
    local t = WANT[name]
    local size = sqrt((r * r + g * g + b * b) * (t[1] ^ 2 + t[2] ^ 2 + t[3] ^ 2))
    return size > 0 and (r * t[1] + g * t[2] + b * t[3]) / size or 0
end
-- The light that gets to a square on its way in a direction: looks back along the beam
function E.beam(c, d)
    local q, n = c - GO[d], 1
    while SQ[q] == 0 do q, n = q - GO[d], n + 1 end
    if SQ[q] <= 0 then return 0, 0, 0 end
    local m = SQ[q] - 1
    if TO[m * 4 + d] == -2 then return 0, 0, 0 end
    local o, f = m * 12 + d * 3, FADES[n]
    return O[o] * f, O[o + 1] * f, O[o + 2] * f
end
local function colorOf(r, g, b)                                -- which color it is without a doubt
    for _, name in ipairs(COLORS) do if fits(name, r, g, b) >= (CLEAR[name] or 0.985) then return name end end
end
function E.lit(c, t, sure)
    local r, g, b = E.beam(c, t.b)
    return r + g + b >= (sure and 0.15 or Goals.FAINT) and fits(t.color, r, g, b) >= (sure and (CLEAR[t.color] or 0.985) or (CLEAR[t.color] and 0.99 or Goals.MATCH)), r + g + b
end
function E.count() return N end
function E.glass(n) return GL[n * 3], GL[n * 3 + 1], GL[n * 3 + 2] end

-- ── The real game ────────────────────────────────────────────────────────────

-- An entry of the file as a level, and back. Options as they are written there
local function level(entry)
    local rest = entry:gsub("^%d+:", "")
    local options, map = rest:match("^([^:|]*):(.*)$")
    local lv = { id = "endless_expert", map = ((map or rest):gsub("|", "\n")) }
    for option in (options or ""):gmatch("[^;]+") do
        local name, value = option:match("^(%w+)=(.*)$")
        if name == "steps" then
            lv.steps = lv.steps or {}
            for step in value:gmatch("[^&]+") do local piece, what = step:match("^(%S+ [^=]+)=(.*)$"); table.insert(lv.steps, { piece, what }) end
        elseif name == "keep" then lv.keep = value
        elseif name == "pure" then lv.pure = tonumber(value)
        else lv[name] = tonumber(value) end
    end
    if lv.steps then lv.steps.keep, lv.steps.pure = lv.keep, lv.pure end
    lv.keep, lv.pure = nil, nil
    return lv
end
X.level = level
local function entry(b, o)
    local list = {}
    if o.flashes then list[#list + 1] = "flashes=" .. o.flashes end
    if o.within then list[#list + 1] = "within=" .. o.within end
    if o.keep then list[#list + 1] = "keep=" .. o.keep end
    if o.pure then list[#list + 1] = "pure=" .. o.pure end
    if o.steps then
        local s = {}
        for i, q in ipairs(o.steps) do s[i] = q[1] .. "=" .. q[2] end
        list[#list + 1] = "steps=" .. table.concat(s, "&")
    end
    return (#list > 0 and table.concat(list, ";") .. ":" or "") .. b:text()
end

local Real = {}
X.Real = Real
function Real.grid(lv) local g = Grid.new(); Levels.lay(lv, g); return g end
function Real.put(g, p) return g:place(p.x, p.y, { type = p.type, config = p.config }) end
function Real.fill(g, glass, own)                             -- own: only what isn't the board's
    for key, c in pairs(g.cells) do if c.type == "BOOSTER" and not (own and own[key]) then c.glass = { r = glass.r, g = glass.g, b = glass.b } end end
end
function Real.run(g, secs, goals, lamp)
    local machine = Solver.compile(g:toLayout(), lamp)
    if goals then goals:reset() else goals = Goals.new(g.holes) end
    for i = 1, secs / STEP + 0.5 do
        machine:step(STEP)
        if goals:update(machine.beams, STEP, true, machine) then return i * STEP, machine, goals end
    end
    return nil, machine, goals
end
local function ready(lv)                                      -- is one of several rings content as the board comes?
    for i = 1, #Levels.read(lv).rings do
        local g = Real.grid(lv)
        local goals = Goals.new({ g.holes[i] })
        if Real.run(g, 8, goals) then return true end
    end
end
function Real.clear(lv, g) local l = Levels.read(lv); for key in pairs(g.cells) do if not l.fixed[key] then g.cells[key] = nil end end end

-- Does a ring or a glass beat more than three times in a second? As the tests ask it
local function tooFast(g)
    local machine, on, ups, bad = Solver.compile(g:toLayout()), {}, {}, nil
    local function see(k, v, high, low, now)
        if on[k] == nil then on[k], ups[k] = v > high, {}
        elseif on[k] and v < low then on[k] = false
        elseif not on[k] and v > high then
            on[k] = true; table.insert(ups[k], now)
            if #ups[k] >= 4 and now - ups[k][#ups[k] - 3] < 1 then bad = k end
        end
    end
    for i = 1, 10 / STEP do
        machine:step(STEP)
        for h, ring in ipairs(g.holes) do local v = Goals.beamAt(ring, machine.beams); if v then see("ring " .. h, v.r + v.g + v.b, 0.1, 0.06, i * STEP) end end
        for k, node in ipairs(machine.nodes) do if node.type == "BOOSTER" then for _, c in ipairs({ "r", "g", "b" }) do see("glass " .. k .. c, node.cell.glass[c], 0.5, 0.3, i * STEP) end end end
        if bad then return bad end
    end
end

-- ── Time, quickly ────────────────────────────────────────────────────────────

-- The rings of a board as Goals wants them
local RGB = {}
for c, v in pairs(WANT) do RGB[c] = { r = v[1], g = v[2], b = v[3] } end
local function ringOf(c, t, flashes)
    local x, y = xy(c)
    local r = { c = c, t = t, x = x, y = y, entryDir = NAMES[t.b], target = RGB[t.color:sub(1, 1)], match = CLEAR[t.color] and 0.99 or nil, key = x .. "," .. y .. "," .. NAMES[t.b] }
    if #t.color > 1 then
        r.order = {}
        for _ = 1, t.flash and flashes or 1 do for k in t.color:gmatch(".") do r.order[#r.order + 1] = RGB[k] end end
    end
    if t.flash then r.flashes = r.order and #r.order or flashes end
    return r
end
local function ringsOf(b, flashes)
    local out = {}
    for _, c in ipairs(b:rings()) do out[#out + 1] = ringOf(c, b.at[c], flashes or 2) end
    return out
end
-- What Goals asks a machine for, with the quick light
local Fake = { changes = true }
Fake.__index = Fake
local function shine(m) for i, r in ipairs(m.rings) do local q = m.list[i]; q.r, q.g, q.b = E.beam(r.c, r.t.b) end end
local BYTES = MOST * 12 * 8
local function fake(rings)
    local m = setmetatable({ rings = rings, beams = {}, list = {}, i = ffi.new("double[?]", MOST * 12), o = ffi.new("double[?]", MOST * 12), g = ffi.new("double[?]", MOST * 3) }, Fake)
    for i, r in ipairs(rings) do m.list[i] = { r = 0, g = 0, b = 0 }; m.beams[r.key] = m.list[i] end
    return m
end
function Fake:remember() ffi.copy(self.i, I, BYTES); ffi.copy(self.o, O, BYTES); ffi.copy(self.g, GL, MOST * 3 * 8) end
local spare = ffi.new("double[?]", MOST * 12)
local function trade(p, q, bytes) ffi.copy(spare, p, bytes); ffi.copy(p, q, bytes); ffi.copy(q, spare, bytes) end
function Fake:swap() trade(self.i, I, BYTES); trade(self.o, O, BYTES); trade(self.g, GL, MOST * 3 * 8); shine(self) end
function Fake:step() local change = E.step(); shine(self); return change end
-- Runs what is loaded. Returns when it is won, or nil and whether it has come to rest
local function race(rings, steps)
    local m, goals = fake(rings), Goals.new(rings)
    goals:reset(true)
    local calm = 0
    for i = 1, steps do
        local change = m:step()
        if goals:update(m.beams, STEP, true, m) then return i * STEP end
        calm = change < 1e-5 and calm + 1 or 0
        if calm > 5 and goals.held == 0 then return nil, true end
    end
    return nil, false
end
local PURES = { clear = { 0, 0, 0 }, R = { 1, 0, 0 }, G = { 0, 1, 0 }, B = { 0, 0, 1 } }
local function fillAll(list, glass, own)                      -- the board's own glass as it comes, and all other glass like this
    local n = 0
    for _, q in ipairs(list) do if q[2].k == BOOST then
        local v = PURES[(not own or not own[q[1]]) and q[2].full or own and not own[q[1]] and "clear" or glass]
        for i = 1, 3 do GL[n * 3 + i - 1] = v[i] end
        n = n + 1
    end end
end

-- What runs, for six seconds: nil if it comes to rest or beats too fast, or every beam that leaves the board, with its colors in turn
local function watch()
    local rays, turns, boosts = {}, {}, 0
    for n = 0, N - 1 do
        if K[n] == BOOST then boosts = boosts + 1; for k = 0, 2 do turns[n * 3 + k] = { on = GL[n * 3 + k] > 0.5 } end end
        for d = 0, 3 do if TO[n * 4 + d] == -1 then rays[#rays + 1] = { n = n, d = d, c = CELL[n], len = LEN[n * 4 + d], runs = {} } end end
    end
    for i = 1, 360 do
        if E.step() < 1e-6 then return nil end
        for at, t in pairs(turns) do
            if t.on and GL[at] < 0.3 then t.on = false elseif not t.on and GL[at] > 0.5 then t.on = true; t[#t + 1] = i; if #t > 3 and t[#t] - t[#t - 3] < 66 then return nil, "too fast" end end
        end
        for _, r in ipairs(rays) do
            local o = (r.n * 4 + r.d) * 3
            local sum = sumOf(o) * FADES[min(4, r.len)]
            local name = sum < 0.06 and "." or sum < 0.12 and "?" or colorOf(O[o], O[o + 1], O[o + 2]) or "?"
            local last = r.runs[#r.runs]
            if last and last[1] == name then last[2] = last[2] + 1; last[3] = max(last[3], sum) else r.runs[#r.runs + 1] = { name, 1, sum } end
        end
    end
    local swings = 0
    for _, t in pairs(turns) do if #t >= 2 then swings = swings + 1 end end
    if swings == 0 then return nil end
    return rays, swings, boosts
end
local function beats(b, list)
    E.load(b, list); fillAll(list, "clear"); E.light(200)
    if E.rest(240) then return nil end
    return watch()
end

-- What could a ring want of such a beam? "R~", "RB~", or "R" for one that never changes
local function wantsOf(r)
    local colors, count, long, strong, out = {}, 0, {}, {}, {}
    local seq = {}
    for i, run in ipairs(r.runs) do
        if run[1] ~= "?" and run[1] ~= "." and run[2] >= 8 then
            if not colors[run[1]] then colors[run[1]] = 0; count = count + 1 end
            colors[run[1]] = colors[run[1]] + 1
            strong[run[1]] = max(strong[run[1]] or 0, run[3])
            if seq[#seq] ~= run[1] then seq[#seq + 1] = run[1] end
        end
    end
    if #r.runs == 1 and r.runs[1][1] ~= "." and r.runs[1][1] ~= "?" then return { r.runs[1][1] } end
    if count == 0 then return out end
    if count <= 3 then for c, n in pairs(colors) do if n >= 2 and strong[c] > 0.14 and not CLEAR[c] then out[#out + 1] = c .. "~" end end end
    table.sort(out)
    if count >= 2 and count <= 3 and #seq >= count * 2 then
        local ok, s = true, table.concat(seq, "", 1, count)
        for i, c in ipairs(seq) do ok = ok and s:sub((i - 1) % count + 1, (i - 1) % count + 1) == c end
        for c in s:gmatch(".") do ok = ok and select(2, s:gsub(c, c)) == 1 and strong[c] > 0.14 and not CLEAR[c] end
        if ok then for _ = 1, 6 do out[#out + 1] = s .. "~" end end          -- there are few of them
    end
    return out
end

local function ringAs(want, d) return T("*" .. want:match("%u+") .. WAYS[d] .. want:match("[!~]*$")) end          -- "R~" and a way

-- Could anything here go on beating? Only if glass acts on itself in the end, over other glass or its own
local function circle()
    local into = {}
    for n = 0, N - 1 do if K[n] == BOOST then
        local reach, stack, had = {}, { n * 4 + (A[n] + 2) % 4 }, {}
        while #stack > 0 do
            local s = table.remove(stack)
            local to = TO[s]
            if to >= 0 and not had[to] then
                had[to] = true
                local m, f = floor(to / 4), to % 4
                local k = K[m]
                if k == MIRROR then stack[#stack + 1] = m * 4 + TURN[A[m]][f]
                elseif k == ORB then if TO[m * 4 + f] == -2 then for d = 0, 3 do if TO[m * 4 + d] ~= -2 then stack[#stack + 1] = m * 4 + d end end end
                elseif k == PRISM then if f == A[m] then for d = 1, 3 do stack[#stack + 1] = m * 4 + (f + d) % 4 end end
                elseif k == BOOST then
                    if f == A[m] then stack[#stack + 1] = m * 4 + (f + 2) % 4 elseif f == B[m] then reach[m] = true end
                end
            end
        end
        into[n] = reach
    end end
    for n in pairs(into) do
        local stack, had = { n }, {}
        while #stack > 0 do
            local m = table.remove(stack)
            for q in pairs(into[m] or {}) do if q == n then return true end if not had[q] then had[q] = true; stack[#stack + 1] = q end end
        end
    end
    return false
end

-- ── Memory: everything that can be done with one piece ───────────────────────

local LONG = 300                                              -- steps until something that still changes counts as beating
local function key(boosts)
    local k = {}
    for n = 0, boosts - 1 do k[n + 1] = floor(GL[n * 3] * 4 + 0.5) * 25 + floor(GL[n * 3 + 1] * 4 + 0.5) * 5 + floor(GL[n * 3 + 2] * 4 + 0.5) end
    return table.concat(k, " ")
end
local function glassOf(boosts) local g = {}; for i = 0, boosts * 3 - 1 do g[i + 1] = GL[i] end return g end
local function setGlass(g) for i = 1, #g do GL[i - 1] = g[i] end end

-- Where can the piece go? { square, piece }, wherever light is
local function places(b, list, glass, bag)
    E.load(b, list); setGlass(glass); E.light(200)
    local lit, order = {}, {}
    for n = 0, N - 1 do for d = 0, 3 do if TO[n * 4 + d] ~= -2 then
        local o = (n * 4 + d) * 3
        local sum, c = sumOf(o), CELL[n]
        for k = 1, LEN[n * 4 + d] - (SQ[CELL[n] + GO[d] * LEN[n * 4 + d]] == 0 and 0 or 1) do
            c = c + GO[d]
            if sum * FADES[k] < 0.02 then break end
            if not lit[c] then lit[c] = 0; order[#order + 1] = c end
            if not has(lit[c], (d + 2) % 4) then lit[c] = lit[c] + BIT[(d + 2) % 4] end
        end
    end end end
    table.sort(order)
    local out = {}
    for _, c in ipairs(order) do
        local plug = false                                    -- one that only stops light is the same whichever way it is turned
        for _, t in ipairs(OPTIONS[bag]) do
            local ok = true
            if t.k == ORB or t.k == PRISM then
                local works = false
                for f = 0, 3 do if has(lit[c], f) and (t.k == ORB and not has(t.a, f) or t.k == PRISM and t.a == f) then works = true end end
                if not works then ok = not plug; plug = true end
            end
            if ok then out[#out + 1] = { c, t } end
        end
    end
    return out
end

-- Breadth first, from the board as it comes. A piece is moved in one go, so what the glass holds is all there is to know about where somebody is.
-- With rings: { depth, ways, path, wins }, or nil. Without: also every end, with where rings could be. nil if it is too large, or if something beats
local function search(b, list, bag, o)
    o = o or {}
    local boosts, rings = 0, {}
    for _, q in ipairs(list) do if q[2].k == BOOST then boosts = boosts + 1 elseif q[2].k == RING then rings[#rings + 1] = q end end
    local flash
    for _, q in ipairs(rings) do if q[2].flash then flash = ringsOf(b, 2) end end
    local start = {}
    for i, q in ipairs(list) do if i <= boosts then for _, c in ipairs({ "R", "G", "B" }) do start[#start + 1] = q[2].full == c and 1 or 0 end end end
    E.load(b, list); setGlass(start); E.light(200)
    if not E.rest(LONG) then return nil, "beats" end
    local function won() if flash then return false end for _, q in ipairs(rings) do if not E.lit(q[1], q[2]) then return false end end return #rings > 0 end
    if won() then return nil, "won" end
    local first = { glass = glassOf(boosts), depth = 0, ways = 1, key = key(boosts) }
    local states, front, known, ends, runs = { first }, { first }, { [first.key] = first }, {}, 0
    local win = { ways = 0, wins = {} }
    for depth = 1, o.deep or 7 do
        local nexts = {}
        for _, s in ipairs(front) do
            local todo = places(b, list, s.glass, bag)
            todo[#todo + 1] = { 0 }
            for _, q in ipairs(todo) do
                runs = runs + 1
                E.load(b, list, q[1] ~= 0 and { q } or nil); setGlass(s.glass); E.light(200)
                local calm = E.rest(LONG)
                if not calm and not o.beat then return nil, "beats" end
                if not calm then                              -- an end, and nothing to go on from
                    if rings[1] and flash then
                        E.load(b, list, q[1] ~= 0 and { q } or nil); setGlass(s.glass); E.light(200)
                        if race(flash, 480) then win.ways = win.ways + s.ways; win.wins[#win.wins + 1] = { from = s, by = q } end
                    elseif not rings[1] and o.ends then o.ends(depth, s, q, true) end
                elseif rings[1] then
                    if not flash and won() then win.ways = win.ways + s.ways; win.wins[#win.wins + 1] = { from = s, by = q } end
                elseif o.ends then o.ends(depth, s, q) end
                local k = calm and key(boosts)
                local there = not calm and { depth = 0 } or known[k]
                if not there then
                    there = { glass = glassOf(boosts), depth = depth, ways = 0, key = k, from = s, by = q }
                    known[k], states[#states + 1], nexts[#nexts + 1] = there, there, there
                    if #states > (o.most or 160) or runs > (o.beat and 6000 or 25000) then return nil, "large" end
                end
                if there.depth == depth then there.ways = there.ways + s.ways end
            end
        end
        if #win.wins > 0 then win.depth = depth; break end
        if #nexts == 0 then break end
        front = nexts
    end
    win.states, win.runs = #states, runs
    if rings[1] and not win.depth then return nil, "never", win end
    return win
end

-- The same for two pieces that are both in the tray: every board and every order. Too many for an Orb. Each move puts one of them somewhere, or takes it off.
-- Returns how many moves it takes at least, and in how many ways; or nil and why not
local function search2(b, list, bags, deep)
    local boosts, start, rings, flash = 0, {}, {}, nil
    for _, q in ipairs(list) do
        if q[2].k == BOOST then boosts = boosts + 1; for _, c in ipairs({ "R", "G", "B" }) do start[#start + 1] = q[2].full == c and 1 or 0 end
        elseif q[2].k == RING then rings[#rings + 1] = q; if q[2].flash then flash = ringsOf(b, 2) end end
    end
    local names, count, results, runs = {}, 0, {}, 0
    local function number(q) if not q then return 0 end local id = q[1] * 100 .. q[2].s; if not names[id] then count = count + 1; names[id] = count end return names[id] end
    local twins = bags[1] == bags[2]
    local glasses, known = {}, {}                             -- what glass can hold, by its key
    local function result(p, q, k)                            -- both there, with that in the glass: is it won, and what is in it then
        local x, y = number(p), number(q)
        if twins and x > y then x, y, p, q = y, x, q, p end
        local id = x .. "," .. y .. "," .. k
        local r = results[id]
        if not r then
            runs = runs + 1
            local more = {}
            if p then more[#more + 1] = p end
            if q then more[#more + 1] = q end
            E.load(b, list, more); setGlass(glasses[k]); E.light(200)
            r = { id = x .. "," .. y }
            if E.rest(LONG) then
                r.won = not flash
                for _, o in ipairs(rings) do r.won = r.won and E.lit(o[1], o[2]) end
                r.key = key(boosts)
                if not known[r.key] then known[r.key] = true; glasses[r.key] = glassOf(boosts) end
            elseif flash then
                E.load(b, list, more); setGlass(glasses[k]); E.light(200)
                r.won = race(flash, 480) ~= nil
            else r.beats = true end
            results[id] = r
        end
        return r
    end
    E.load(b, list); setGlass(start); E.light(200)
    if not E.rest(LONG) then return nil, "beats" end
    local k = key(boosts)
    known[k], glasses[k] = true, glassOf(boosts)
    local front, had, spots = { { nil, nil, k, 1 } }, { ["0,0," .. k] = true }, {}
    local function where_(p, bag, glass)                      -- where the other one can go
        local id = number(p) .. bag .. glass
        if not spots[id] then
            local with = { unpack(list) }; if p then with[#with + 1] = p end
            spots[id] = places(b, with, glasses[glass], bag)
        end
        return spots[id]
    end
    for depth = 1, deep do
        local nexts, by, ways = {}, {}, 0
        for _, s in ipairs(front) do
            for side = 1, 2 do
                local stays, moves = s[3 - side], s[side]
                if not (twins and side == 2 and not s[1] and not s[2]) then
                    local todo = where_(stays, bags[side], s[3])
                    for i = 0, #todo do
                        local q = todo[i]
                        if (q or moves) and not (q and stays and q[1] == stays[1]) then
                            local p1, p2 = side == 1 and q or side == 2 and s[1] or nil, side == 2 and q or side == 1 and s[2] or nil
                            local r = result(p1, p2, s[3])
                            if r.won then ways = ways + s[4]
                            elseif r.key then
                                local id = r.id .. "," .. r.key
                                if by[id] then by[id][4] = by[id][4] + s[4]
                                elseif not had[id] then had[id] = true; local new = { p1, p2, r.key, s[4] }; by[id] = new; nexts[#nexts + 1] = new end
                            end
                            if runs > 400000 then return nil, "large" end
                        end
                    end
                end
            end
        end
        if ways > 0 then return depth, ways end
        front = nexts
        if #front > 60000 then return nil, "large" end
    end
    return nil, "never"
end
local function pathOf(win)                                    -- the squares and pieces of one way
    local path, s = { win.by }, win.from
    while s.from do table.insert(path, 1, s.by); s = s.from end
    return path
end

-- ── Memory: making a board ───────────────────────────────────────────────────

-- Glass that feeds itself, around a corner each: the Boost, and three corners on the way from its point back to its neck. One of them at least lets some
-- light out, and one at least takes some in from elsewhere
local loop, lampAt
local function turnBy(rot, flip) return function(d) if flip then d = (4 - d) % 4 end return (d + rot) % 4 end end
local function orb(...)
    local on, s = {}, "@"
    for _, d in ipairs({ ... }) do on[d] = true end
    for d = 0, 3 do if on[d] then s = s .. NAMES[d] end end
    return T(s)
end
local function mirrorFor(from, to)                            -- light on its way in from leaves in to
    for _, t in ipairs(OPTIONS.M) do if TURN[t.a][(from + 2) % 4] == to then return t end end
end
function loop(b, x, y)
    local turn = turnBy(rnd(0, 3), rnd() < 0.5)
    local east, south, west, north = turn(1), turn(2), turn(3), turn(0)
    local a, d = pick({ 1, 1, 1, 1, 2, 2, 3 }), pick({ 1, 1, 1, 1, 2, 2, 3 })
    local c0 = square(x, y)
    local c1 = c0 + GO[east] * a
    local c2, c3 = c1 + GO[south] * d, c0 + GO[south] * d
    local lamp = c0 + GO[west] * pick({ 1, 1, 2, 2, 3 })
    -- 1 split: straight on. 2: at the second corner, on or aside. 3: at the last one
    local split = pick({ 1, 1, 1, 2, 2, 3 })
    local take = pick({ 2, 3, 3, 3 })
    local p1 = split == 1 and orb(east, south) or mirrorFor(east, south)
    local p2 = split == 2 and orb(west, pick({ south, east })) or take == 2 and orb(west) or mirrorFor(south, west)
    local p3 = split == 3 and orb(north, pick({ west, south })) or (take == 3 or split == 1 and rnd() < 0.3) and orb(north) or mirrorFor(west, north)
    local light = rnd() < 0.8 and "W" or pick({ "Y", "M", "C" })
    local new = { { c0, T("+" .. NAMES[west] .. NAMES[south] .. (rnd() < 0.35 and pick({ "R", "G", "B" }) or "")) }, { c1, p1 }, { c2, p2 }, { c3, p3 }, { lamp, T(light .. WAYS[east]) } }
    for _, q in ipairs(new) do if not inside(b, q[1]) or b.at[q[1]] then return false end end
    for q = lamp + GO[east], c0 - GO[east], GO[east] do if b.at[q] then return false end end
    for _, q in ipairs(new) do b.at[q[1]] = q[2] end
    return true
end
function lampAt(b, color)
    for _ = 1, 20 do
        local x, y, d = rnd(b.w), rnd(b.h), rnd(0, 3)
        if rnd() < 0.8 then if d == 0 then y = b.h - rnd(0, 1) elseif d == 2 then y = rnd(2) elseif d == 1 then x = rnd(2) else x = b.w - rnd(0, 1) end end
        local c = square(x, y)
        local n, q = 0, c + GO[d]
        while inside(b, q) and not b.at[q] do n, q = n + 1, q + GO[d] end
        if not b.at[c] and n >= 2 then b.at[c] = T(color .. WAYS[d]); return true end
    end
end
local function drawMemory()
    local b = Board.new(pick({ 6, 7, 7, 7, 8 }), pick({ 7, 8, 9, 9, 10, 11 }))
    for i = 1, pick({ 1, 1, 2, 2, 2, 2, 2, 3 }) do
        -- The light of another one gets to its neck: by itself, or with one Mirror where it crosses the way in
        local how = i > 1 and rnd() or 1
        local chained, near = how < 0.3, how >= 0.3 and how < 0.85
        for _ = 1, (chained or near) and 150 or 40 do
            local try = b:copy()
            if loop(try, rnd(b.w), rnd(b.h)) then
                local good = not chained and not near
                if near then
                    local list = b:list()
                    E.load(b, list); E.light(100)
                    for c, t in pairs(try.at) do if not b.at[c] and t.k == ORB then for f = 0, 3 do if not has(t.a, f) then
                        local q = c + GO[f]
                        while inside(try, q) and not try.at[q] do
                            for d = f + 1, f + 3, 2 do local r, g, l = E.beam(q, d % 4); if r + g + l > 0.2 then good = true end end
                            q = q + GO[f]
                        end
                    end end end end
                end
                if chained then
                    local only = try:copy()
                    for c, t in pairs(try.at) do if t.k == LAMP and not b.at[c] then only.at[c] = nil end end
                    local list = only:list()
                    E.load(only, list); E.light(100)
                    for n = 0, N - 1 do if K[n] == BOOST and not b.at[CELL[n]] then local q = (n * 4 + B[n]) * 3; good = I[q] + I[q + 1] + I[q + 2] > 0.08 end end
                end
                if good then b.at = try.at break end
            end
        end
    end
    local colors = pick({ "R", "B", "G", "RB", "RG", "GB", "RB", "RG", "GB", "RGB", "M", "Y", "RR", "GG", "BB" })
    -- Lights that cross the way into some glass, and end right behind that: then they are of use there and nowhere else
    local ways = {}
    for _, c in ipairs(b:squares()) do local t = b.at[c]; if t.k == ORB then for f = 0, 3 do if not has(t.a, f) then
        local q = c + GO[f]
        while inside(b, q) and not b.at[q] do ways[#ways + 1] = { q, f }; q = q + GO[f] end
    end end end end
    local tight = #ways > 0 and rnd() < 0.7
    for c in colors:gmatch(".") do
        local done = false
        for _ = 1, tight and 30 or 0 do
            local w = pick(ways)
            local d = (w[2] + pick({ 1, 3 })) % 4
            local lamp, far = w[1], pick({ 1, 2, 2, 3, 4 })
            for _ = 1, far do lamp = lamp - GO[d]; if not inside(b, lamp) or b.at[lamp] then lamp = nil break end end
            local stop = w[1] + GO[d]
            if lamp and not b.at[w[1]] then
                b.at[lamp] = T(c .. WAYS[d])
                if inside(b, stop) and not b.at[stop] and rnd() < 0.75 then b.at[stop] = T "#" end
                done = true
                break
            end
        end
        if not done then lampAt(b, c) end
    end
    for _ = 1, tight and pick({ 0, 0, 0, 1 }) or pick({ 0, 0, 1, 1, 2, 3 }) do
        local list = b:list()
        E.load(b, list); E.light(100)
        local c
        for _ = 1, 20 do
            local q = square(rnd(b.w), rnd(b.h))
            local beams = 0
            if not b.at[q] then for d = 0, 3 do local r, g, l = E.beam(q, d); if r + g + l > 0.05 then beams = beams + 1 end end end
            if beams > 1 or beams == 1 and rnd() < 0.4 then c = q break end
        end
        if c then b.at[c] = pick(OPTIONS[pick({ "M", "M", "O", "B", "B", "#", "P" })]) end
    end
    return b
end

-- Where could rings be? Where light leaves the board, on the map. Which of these is lit at each end that search() comes to
local function endsOf(b, list, bag, beat)
    local ends, firsts, slots, idle = {}, {}, {}, {}
    local win, why = search(b, list, bag, { deep = 6, beat = beat, ends = function(depth, s, q, runs)
        local lit = {}
        local function note(c, d, name, k)
            local id = name .. "," .. (c * 4 + d)
            slots[id] = slots[id] or { c = c, d = d, color = name }
            lit[id] = true
            if not firsts[id] then firsts[id] = depth end
            if q[1] == 0 then idle[id] = min(idle[id] or 99, depth) end
        end
        if runs then
            for _, r in ipairs(watch() or {}) do for _, want in ipairs(wantsOf(r)) do
                local c = r.c
                for k = 1, r.len - 1 do c = c + GO[r.d]; if k > 1 and k < 7 and inside(b, c) then note(c, r.d, want) end end
            end end
            ends[#ends + 1] = { depth = depth, lit = lit, q = q, s = s, beat = true }
            return
        end
        for n = 0, N - 1 do for d = 0, 3 do if TO[n * 4 + d] == -1 then
            local o, c = (n * 4 + d) * 3, CELL[n]
            local sum = sumOf(o)
            if sum > 0.15 then
                local name = colorOf(O[o], O[o + 1], O[o + 2])
                if name then for k = 1, LEN[n * 4 + d] - 1 do
                    c = c + GO[d]
                    if sum * FADES[k] >= 0.16 and inside(b, c) and k > 1 then
                        note(c, d, name)
                    end
                end end
            end
        end end end
        ends[#ends + 1] = { depth = depth, lit = lit, q = q, s = s }
    end })
    return win, why, ends, firsts, slots, idle
end

-- One or two rings that together are as far away as can be
local function ringsFor(ends, firsts, slots, idle, flash)
    local deepest, best = 0, {}
    for _, e in ipairs(ends) do deepest = max(deepest, e.depth) end
    if deepest < 2 then return best end
    if flash then local l = {}; for _, e in ipairs(ends) do if e.beat and e.depth >= 2 then l[#l + 1] = e end end; if #l == 0 then return best end; flash = l end
    for _ = 1, 60 do
        local e = pick(flash or ends)
        for _ = 1, 3 do local o = pick(flash or ends); if o.depth > e.depth then e = o end end
        local ids = {}
        for id in pairs(e.lit) do if not idle[id] or idle[id] > firsts[id] then ids[#ids + 1] = id end end
        table.sort(ids)
        local first = ids
        if flash then first = {}; for _, id in ipairs(ids) do if id:find("~", 1, true) then first[#first + 1] = id end end end
        if e.q[1] ~= 0 and #first > 0 then
            local set = { pick(first) }
            local two = pick(ids)
            local p, q = slots[set[1]], slots[two]
            if rnd() < 0.75 and p.c ~= q.c and abs(p.c - q.c) ~= 1 and abs(p.c - q.c) ~= WIDE then set[2] = two end
            local depth = 99
            for _, o in ipairs(ends) do if o.depth < depth then
                local all = true
                for _, id in ipairs(set) do all = all and o.lit[id] end
                if all then depth = o.depth end
            end end
            if depth >= 2 and depth < 99 then best[#best + 1] = { depth = depth + (#set == 2 and firsts[set[1]] < depth and firsts[set[2]] < depth and 0.5 or 0), set = set } end
        end
    end
    table.sort(best, function(p, q) if p.depth ~= q.depth then return p.depth > q.depth end return table.concat(p.set, " ") < table.concat(q.set, " ") end)
    return best
end

-- ── How it lies there ────────────────────────────────────────────────────────

local function crop(b, tall)
    local x1, x2, y1, y2 = 99, -9, 99, -9
    local function see(c) local x, y = xy(c); x1, x2, y1, y2 = min(x1, x), max(x2, x), min(y1, y), max(y2, y) end
    for c in pairs(b.at) do see(c) end
    if b.lift then see(b.lift) end
    local w, h = x2 - x1 + 1, y2 - y1 + 1
    if w > 8 or h > 11 then return end
    local ax, ay = w <= 5 and 1 or 0, h <= 8 and 1 or 0
    local out = Board.new(w + 2 * ax, h + 2 * ay)
    local function to(c) local x, y = xy(c); return square(x - x1 + 1 + ax, y - y1 + 1 + ay) end
    for c, t in pairs(b.at) do out.at[to(c)] = t; out.own[to(c)] = b.own[c] end
    out.lift = b.lift and to(b.lift)
    if out.w < 5 or out.h < 5 then return end
    return out, to
end
local function tidy(b)
    local things, seenColor = 0, {}
    for c, t in pairs(b.at) do
        things = things + 1
        if t.k == RING then
            for d = 0, 3 do local o = b.at[c + GO[d]]; if o and (o.k == LAMP or o.k == RING) then return false, "ring at a Light" end end
        elseif t.k == LAMP then
            for d = 0, 3 do local o = b.at[c + GO[d]]; if o and o.k == LAMP then return false, "two Lights" end end
        end
        if t.color then for color in t.color:gmatch(".") do if not (t.k == LAMP and color == "W") then seenColor[color] = true end end end
    end
    if things > 16 then return false, "crowded" end
    for _, p in ipairs(ALIKE) do if seenColor[p[1]] and seenColor[p[2]] then return false, "V17" end end
    -- White is too near to cyan, and the game lets the colors change places: so not with any mix of two
    if seenColor.W and (seenColor.C or seenColor.M or seenColor.Y) then return false, "V17" end
    local n = 0; for _ in pairs(seenColor) do n = n + 1 end
    return n <= 5, "colors", things
end

-- Takes away whatever only lies there: what leaves the way as long and as narrow as it is
local function prune(b, bag, win, beat)
    local changed = true
    while changed do
        changed = false
        for _, c in ipairs(b:squares()) do
            local t = b.at[c]
            if t.k ~= RING then
                -- What only stands in the way is a Block, and nobody wonders what it is for
                local tries = t.full and { false, T "#", T(t.s:sub(1, 3)) } or t.k == ORB and { false, T "#", T "/", T "\\" } or t.k ~= STEEL and t.k ~= LAMP and { false, T "#" } or { false }
                for _, new in ipairs(tries) do
                    b.at[c] = new or nil
                    local less = search(b, b:list(), bag, { deep = win.depth, beat = beat })
                    if less and less.depth == win.depth and less.ways <= win.ways then win = less; changed = true; break end
                    b.at[c] = t
                end
            end
        end
    end
    return win
end

-- A Block where the short way goes: is there a longer one then? Tried on the squares the shortest ways need
local function deepen(b, bag, win, beat, rounds)
    for _ = 1, rounds do
        local spots, order = {}, {}
        local function add(c) if c and inside(b, c) and not b.at[c] and not spots[c] then spots[c] = true; order[#order + 1] = c end end
        for i = 1, min(3, #win.wins) do
            for _, q in ipairs(pathOf(win.wins[rnd(#win.wins)])) do if q[1] ~= 0 then
                add(q[1])
                for d = 0, 3 do
                    local c, far = q[1], rnd(3)
                    for _ = 1, far do c = c + GO[d]; if not inside(b, c) or b.at[c] then c = nil break end end
                    add(c)
                end
            end end
        end
        for i = #order, 2, -1 do local k = rnd(i); order[i], order[k] = order[k], order[i] end
        local best, at
        for i = 1, min(12, #order) do
            b.at[order[i]] = T "#"
            local new = search(b, b:list(), bag, { deep = 7, beat = beat })
            b.at[order[i]] = nil
            if new and (new.depth > win.depth or new.depth == win.depth and new.ways < win.ways) and new.ways <= 60 and (not best or new.depth > best.depth or new.depth == best.depth and new.ways < best.ways) then best, at = new, order[i] end
        end
        if not best then break end
        b.at[at], win = T "#", best
    end
    return win
end

-- ── Memory: what the bulb says ───────────────────────────────────────────────

-- Goes a way with the quick light: a list of pieces, each until nothing changes, and off again after each but the last. Returns if it is won
local function walk(b, list, glass, path, from)
    local g = glass
    for i = from or 1, #path do
        for part = 1, i < #path and 2 or 1 do
            E.load(b, list, part == 1 and path[i][1] ~= 0 and { path[i] } or nil); setGlass(g); E.light(200)
            if not E.rest(LONG) then
                if i < #path then return false end
                E.load(b, list, { path[i] }); setGlass(g); E.light(200)
                return race(ringsOf(b, 2), 480) ~= nil
            end
            g = glassOf(#glass / 3)
        end
    end
    for _, q in ipairs(list) do if q[2].k == RING and (q[2].flash or not E.lit(q[1], q[2])) then return false end end
    return true, g
end
-- For each step what the glass has to hold: only what the rest of the way depends on. nil if that can't be said with one color for each glass
local function stepsFor(b, path)
    local list = b:list()
    local boosts, start = {}, {}
    for _, q in ipairs(list) do if q[2].k == BOOST then boosts[#boosts + 1] = q[1]; for _, c in ipairs({ "R", "G", "B" }) do start[#start + 1] = q[2].full == c and 1 or 0 end end end
    local steps, g = {}, start
    for i = 1, #path - 1 do
        if path[i][1] == 0 then return nil, "a step that takes off" end
        for part = 1, 2 do
            E.load(b, list, part == 1 and { path[i] } or nil); setGlass(g); E.light(200); E.rest(LONG); g = glassOf(#boosts)
        end
        local needs = {}
        for n, c in ipairs(boosts) do
            local matters = false
            for _, other in ipairs({ { 0, 0, 0 }, { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }) do
                local with = { unpack(g) }
                for k = 1, 3 do with[n * 3 - 3 + k] = other[k] end
                if not walk(b, list, with, path, i + 1) then matters = true break end
            end
            if matters then
                local r, gr, bl = g[n * 3 - 2], g[n * 3 - 1], g[n * 3]
                local name = r + gr + bl > 0.6 and colorOf(r, gr, bl)
                if name == "O" or name == "V" then return nil, "a shade in the glass" end
                if name then local x, y = xy(c); needs[#needs + 1] = x .. "," .. y .. " " .. name else return nil, "clear glass matters" end
            end
        end
        if #needs == 0 then return nil, "a step for nothing" end
        steps[i] = { where(path[i][1], path[i][2]), table.concat(needs, "  ") }
    end
    return steps
end
-- Colors that are in the glass as it comes and nowhere else
local function keepOf(b)
    local there, glass = {}, {}
    for _, t in pairs(b.at) do
        if t.k == LAMP and t.color ~= "W" then for i, c in ipairs({ "R", "G", "B" }) do if WANT[t.color][i] > 0 then there[c] = true end end end
        if t.full then glass[t.full] = true end
    end
    local s = ""
    for _, c in ipairs({ "R", "G", "B" }) do if glass[c] and not there[c] then s = s .. c end end
    return s ~= "" and s or nil
end

-- Somebody who does what the bulb says, from a board as it is: "won", "lost", or nil
local function follow(lv, g, goals)
    goals = goals or Goals.new(g.holes)
    for _ = 1, 24 do
        if Levels.lost(lv, g) then return "lost" end
        local near = Levels.closest(lv, g)
        local p = near.next
        if p then
            for k in pairs(near.extra) do g.cells[k] = nil end
            if g:getHole(p.x, p.y) then return nil end
            Real.put(g, p); goals:reset()
        end
        local machine, step = Solver.compile(g:toLayout()), lv.steps and Levels.step(lv, g) or 1
        for _ = 1, 6 / STEP do
            machine:step(STEP)
            if goals:update(machine.beams, STEP, true, machine) then return "won" end
            if lv.steps and step <= #lv.steps and Levels.step(lv, g) ~= step then break end
        end
    end
end
X.follow = follow

-- Every limit for one in which the order counts, with the real game. nil if it keeps them, or what is wrong. deep: goes through all moves as well
local Moves = require "moves"
-- A mix has to look like what its ring wants: yellow isn't gold. Out of a glass it is never quite as even as from an Orb
local EVEN = { Y = 0.994, M = 0.994, C = 0.994 }
local function uneven(g, machine)
    for _, r in ipairs(g.holes) do
        local beam, t = Goals.beamAt(r, machine.beams), r.target
        for name, least in pairs(EVEN) do local w = WANT[name]
            if beam and w[1] == t.r and w[2] == t.g and w[3] == t.b and fits(name, beam.r, beam.g, beam.b) < least then return "a mix that isn't even" end
        end
    end
end
local function checkSteps(lv, deep)
    local l = Levels.read(lv)
    if Real.run(Real.grid(lv), 12.8) then return "won as it comes" end
    if ready(lv) then return "a ring that is lit already" end
    local g = Real.grid(lv)
    for _, p in ipairs(l.solution) do Real.put(g, p) end
    if Real.run(g, 12.8) then return "won without the steps" end
    -- skip, last: a step or a piece that is left out. cut: a side of the player's Prism that nothing comes out of
    local single = false                                      -- was there a Prism with one color going in?
    local function go(skip, there, off, last, cut)
        local grid = Real.grid(lv)
        local goals = Goals.new(grid.holes)
        local function cutOf(p) if cut and p.type == "PRISM" then local c = {}; for k, v in pairs(p.config) do c[k] = v end; c[cut] = c.inputFace; return { x = p.x, y = p.y, type = p.type, config = c } end return p end
        local function look()
            for _, n in ipairs(Solver.compile(grid:toLayout()).nodes) do if n.type == "PRISM" and not l.fixed[n.x .. "," .. n.y] then
                local a, count = n.into * 3, 0
                for k = a - 2, a do if n.i[k] > 0.02 then count = count + 1 end end
                if count < 2 then single = true end
            end end
        end
        for i, s in ipairs(lv.steps) do if i ~= skip then
            local p = cutOf(Levels.pieces(s[1])[1])
            if not Real.put(grid, p) then return nil, "no room for a step" end
            if Real.run(grid, there, goals) then return nil, "won by step " .. i end
            look()
            grid:remove(p.x, p.y)
            if off > 0 and Real.run(grid, off, goals) then return nil, "won after step " .. i end
            if not skip and Levels.step(lv, grid) ~= i + 1 then return nil, ("step %d isn't seen, but %d, after %.1f s"):format(i, Levels.step(lv, grid) - 1, there) end
        end end
        for i, p in ipairs(l.solution) do if i ~= last and not Real.put(grid, cutOf(p)) then return nil, "no room" end end
        look()
        return Real.run(grid, 13, goals), nil, grid
    end
    for _, secs in ipairs({ 0.8, 1.5, 4 }) do for _, off in ipairs({ 0, 1, 6 }) do
        local t, why, grid = go(nil, secs, off)
        if not t then return why or ("not won with %.1f s a step, %.1f between"):format(secs, off) end
        if t > 5 then return "V8: takes " .. t end
        if secs == 1.5 then
            local _, machine = Real.run(grid, 30)
            if lv.flashes and (tooFast(grid) or not Real.run(grid, 6)) then return "beats too fast, or stops" end
            for _, r in ipairs(lv.flashes and {} or grid.holes) do
                if Goals.state(r, machine.beams) ~= "lit" then return "doesn't last" end
                local beam = Goals.beamAt(r, machine.beams)
                if beam.r + beam.g + beam.b < 0.13 then return "a ring that is hardly lit" end
            end
            if not lv.flashes and uneven(grid, machine) then return uneven(grid, machine) end
        end
    end end
    for i = 1, #lv.steps do if go(i, 1.5, 1) then return "works without step " .. i end end
    if l.give.PRISM then
        local n = 0
        for _, side in ipairs({ "outputR", "outputG", "outputB" }) do if not go(nil, 1.5, 1, nil, side) then n = n + 1 end end
        if single or n < 2 then return "P3: a Prism that doesn't split" end
    end
    for _, p in pairs(l.fixed) do if p.type == "PRISM" then
        local c, n = p.config, 0
        for _, side in ipairs({ "outputR", "outputG", "outputB" }) do
            local was = c[side]
            c[side] = c.inputFace
            if not go(0, 1.5, 1) then n = n + 1 end
            c[side] = was
        end
        if n < 2 then return "P3: a Prism that doesn't split" end
    end end
    for i = 1, #l.solution do if go(nil, 1.5, 1, i) then return "works without a piece" end end
    if deep and #l.solution > 1 then
        local b = Board.read(lv.map)
        local bags = {}
        for c in pairs(b.own) do bags[#bags + 1] = LETTER[b.at[c].k]; b.at[c] = nil end
        b.own = {}
        local least, ways = search2(b, b:list(), bags, #lv.steps + #l.solution)
        if not least then return "not searched: " .. ways elseif least < #lv.steps + #l.solution then return "V6: " .. least .. " moves do" end
    elseif deep then
        local found, states, cut = Moves.search(lv, { deep = #lv.steps, room = ROOM, wait = 1.6, most = 2500 })
        if found then return "V6: " .. found.depth .. " moves do: " .. table.concat(found.path, " | ") end
        if cut and states > 2500 then return "too large" end
    end
    -- The bulb: from the start, and after one move of any kind and length from every place on the way
    if follow(lv, Real.grid(lv)) ~= "won" then return "the bulb doesn't lead there" end
    local kind = l.solution[1].type
    local tokens = ({ MIRROR = { "/", "\\" }, WALL = { "#" }, ORB = { "@N", "@E", "@S", "@W", "@NE", "@ES", "@SW", "@NW", "@NES", "@EW" }, PRISM = { "%N", "%E", "%S", "%W" } })[kind]
    local n = 0
    for done = 0, #lv.steps do
        local base = Real.grid(lv)
        for i = 1, done do local p = Levels.pieces(lv.steps[i][1])[1]; Real.put(base, p); Real.run(base, 1.5); base:remove(p.x, p.y) end
        local beams = Solver.compile(base:toLayout()).beams
        local lit, squares = {}, {}
        for k, v in pairs(beams) do if v.r + v.g + v.b > 0.02 then local sq = k:match("^(%-?%d+,%-?%d+)"); if not lit[sq] then lit[sq] = true; squares[#squares + 1] = sq end end end
        table.sort(squares)
        for _, sq in ipairs(squares) do for _, token in ipairs(tokens) do
            n = n + 1
            local x, y = sq:match("^(%-?%d+),(%-?%d+)$"); x, y = tonumber(x), tonumber(y)
            if (deep or n % 7 == 0) and not base:get(x, y) and not base:getHole(x, y) then
                local grid = Real.grid(lv)
                for k, c in pairs(base.cells) do if c.glass then grid.cells[k].glass = { r = c.glass.r, g = c.glass.g, b = c.glass.b } end end
                local p = Levels.pieces("1,1 " .. token)[1]; p.x, p.y = x, y
                if Real.put(grid, p) and not Real.run(grid, ({ 0.25, 1.6, 0.6 })[n % 3 + 1]) then
                    grid:remove(x, y)
                    local how = follow(lv, grid)
                    if not how then return ("the bulb is stuck after %d steps and %s %s"):format(done, sq, token) end
                end
            end
        end end
    end
end
X.checkSteps = checkSteps

-- What happens on the way, whatever the colors are and wherever it lies: which glass goes from what to what with every move, and what the rings want then.
-- And how many rings are lit in part, or in a wrong color, by one of the first moves: what looks good and isn't
local function storyOf(b, bag, path)
    local list, boosts, g = b:list(true), 0, {}
    for _, q in ipairs(list) do if q[2].k == BOOST then boosts = boosts + 1; for _, c in ipairs({ "R", "G", "B" }) do g[#g + 1] = q[2].full == c and 1 or 0 end end end
    local glasses, ng, out = {}, 0, {}
    local lights, names, count = {}, {}, 0
    for _, t in pairs(b.at) do if t.k == LAMP then local v = ""; for k = 1, 3 do if WANT[t.color][k] > 0 then v = v .. ("RGB"):sub(k, k) end end; lights[v] = true end end
    -- a, b, c, as they come. Whether it is blue or purple makes no other idea; whether somebody has to mix it does: +
    local function color(c)
        if c == "" then return "" end
        if not names[c] then count = count + 1; names[c] = ("abcdefgh"):sub(count, count) .. (lights[c] and "" or #c > 1 and "+" or "") end
        return names[c]
    end
    local function what(n, v) local s = ""; for k = 1, 3 do if v[n * 3 - 3 + k] > 0.25 then s = s .. ("RGB"):sub(k, k) end end return s end
    local own = {}                                            -- what each glass fills itself with, as long as nobody has shown it anything
    E.load(b, list); E.light(200); E.rest(LONG)
    for n = 1, boosts do local r, q, l = E.glass(n - 1); if r + q + l > 0.5 then own[n] = what(n, glassOf(boosts)) end end
    E.load(b, list); setGlass(g); E.light(200); E.rest(LONG); g = glassOf(boosts)
    for i = 1, #path do
        E.load(b, list, { path[i], unpack(path[i].more or {}) }); setGlass(g); E.light(200)
        if not E.rest(LONG) then                               -- does the memory start the machine, or does it only leave the piece free for it?
            local steady = false
            for _, c in ipairs(b:rings()) do steady = steady or not b.at[c].flash end
            out[#out + 1] = steady and "beats beside" or "beats"
            break
        end
        local new = glassOf(boosts)
        local s = {}
        for n = 1, boosts do local p, q = what(n, g), what(n, new); if p ~= q then
            if not glasses[n] then ng = ng + 1; glasses[n] = ng end
            s[#s + 1] = glasses[n] .. (p == own[n] and "" or color(p)) .. ">" .. (q == own[n] and "" or color(q))
        end end
        table.sort(s)
        out[#out + 1] = table.concat(s, ",")
        g = new
    end
    local rings, kinds = {}, { 0, 0, 0 }
    for _, c in ipairs(b:rings()) do local t = b.at[c]; local s = ""; for k = 1, 3 do if WANT[t.color:sub(1, 1)][k] > 0 then s = s .. ("RGB"):sub(k, k) end end; rings[#rings + 1] = color(s) .. (t.flash and "~" or "") end
    table.sort(rings)
    for c, t in pairs(b.at) do if not b.own[c] then
        if t.k == BOOST then kinds[1] = kinds[1] + 1 elseif t.k == PRISM then kinds[2] = kinds[2] + 1 end
    end end
    local lure = 0
    E.load(b, list, { path[#path] }); setGlass(g); for i = 0, boosts * 3 - 1 do GL[i] = 0 end
    for i, q in ipairs(list) do if q[2].full then GL[(i - 1) * 3 + ({ R = 0, G = 1, B = 2 })[q[2].full]] = 1 end end
    E.light(200); E.rest(LONG)
    for _, c in ipairs(b:rings()) do local ok, sum = E.lit(c, { b = b.at[c].b, color = b.at[c].color:sub(1, 1) }); if sum > 0.08 then lure = lure + 1 end end
    return bag .. kinds[1] .. (kinds[2] > 0 and "P" or "") .. " " .. table.concat(out, " "):gsub("%s+$", ""), lure
end

-- As if somebody had put it there: the same on both sides, and in lines
local function shapeOf(b)
    local list, best = {}, 0
    local x1, x2, y1, y2 = 99, -9, 99, -9
    for c, t in pairs(b.at) do if not b.own[c] then local x, y = xy(c); list[#list + 1] = { x, y, t.k }; x1, x2, y1, y2 = min(x1, x), max(x2, x), min(y1, y), max(y2, y) end end
    for flip = 1, 3 do
        local n = 0
        for _, p in ipairs(list) do
            local o = b.at[square(flip ~= 2 and x1 + x2 - p[1] or p[1], flip ~= 1 and y1 + y2 - p[2] or p[2])]
            if o then n = n + (o.k == p[3] and 1 or 0.4) end
        end
        best = max(best, n / #list)
    end
    local lines = 0
    for i, p in ipairs(list) do for k = i + 1, #list do if p[1] == list[k][1] or p[2] == list[k][2] then lines = lines + 1 end end end
    return best + min(1, lines / #list) * 0.5
end

-- How pure the glass is that every step asks for, after 0.77 s of light: a glass that feeds itself keeps what is left of an old color for good, its shares never change.
-- So the bulb may only say go on once there is as little of it as our way needs. nil if a step doesn't get there
local function pureOf(lv)
    local g, least = Real.grid(lv), 1
    for _, s in ipairs(lv.steps) do
        local p = Levels.pieces(s[1])[1]
        if not Real.put(g, p) then return nil end
        Real.run(g, 0.77); g:remove(p.x, p.y)
        for k, color in s[2]:gmatch("(%S+) (%u)") do
            local c = g.cells[k] and g.cells[k].glass
            if not c then return nil end
            local v = fits(color, c.r, c.g, c.b)
            if ("RGB"):find(color) then least = min(least, v) elseif v < 0.97 then return nil end
        end
        Real.run(g, 1)
    end
    least = floor(least * 10000 - 0.5) / 10000
    return least >= 0.97 and least < 1 and least or nil
end

-- One board of the family memory, or nil and why not. from: a board to start from instead of nothing
local function makeMemory(from, beat, bag, enough)
    local b = from or drawMemory()
    bag = bag or pick({ "M", "M", "M", "M", "M", "O", "O", "#", "P" })
    local list = b:list()
    if #list < 5 or #list > 22 then return nil, "size" end
    local win, why, ends, firsts, slots, idle = endsOf(b, list, bag, beat)
    if not win then return nil, why end
    local best = ringsFor(ends, firsts, slots, idle, beat)
    if #best == 0 then return nil, "shallow" end
    local why2, almost = "none", nil
    for i = 1, min(4, #best) do
        local try = b:copy()
        for _, id in ipairs(best[i].set) do local s = slots[id]; try.at[s.c] = ringAs(s.color, s.d) end
        local found, no = search(try, try:list(), bag, { deep = 7, beat = beat })
        if not found then why2 = no
        elseif found.depth < 2 or found.ways > 40 then why2 = "ways"
        else
            if i <= 2 and rnd() < 0.7 then found = deepen(try, bag, found, beat, 5) end
            if found.ways > 12 then found.ways = 13 end
        end
        if found and found.depth >= 2 and found.ways <= 12 then
            found = prune(try, bag, found, beat)
            local out, to = crop(try)
            if out and found.depth >= 3 and not (almost and almost.depth >= found.depth) then almost = { b = out, depth = found.depth } end
            if not out then why2 = "large"
            else
                local ok, what, things = tidy(out)
                if not ok then why2 = what
                else
                    local w = found.wins[rnd(#found.wins)]
                    local path = pathOf(w)
                    local last = path[#path]
                    if last[1] == 0 then why2 = "nothing left"
                    else
                        local moved, there = {}, true
                        for k, q in ipairs(path) do
                            moved[k] = { q[1] ~= 0 and to(q[1]) or 0, q[2] }
                            there = there and (q[1] == 0 or inside(out, moved[k][1]))
                        end
                        local steps
                        if not there then no = "out of the map" else steps, no = stepsFor(out, moved) end
                        if not steps then why2 = no
                        else
                            out.at[moved[#moved][1]], out.own[moved[#moved][1]] = last[2], true
                            local e = { b = out, steps = steps, keep = keepOf(out), bag = bag, depth = found.depth, ways = found.ways, things = things, path = moved }
                            for _, t in pairs(out.at) do if t.flash then e.flashes = 2 end end
                            e.text = entry(out, e)
                            e.idea, e.lure = storyOf(out, bag, moved)
                            local bad = enough and enough(e.idea, found.depth) and "enough" or checkSteps(level(e.text))
                            if bad and (bad:find("isn.t seen") or bad:find("bulb")) then
                                e.pure = pureOf(level(e.text))
                                if e.pure then e.text = entry(out, e); bad = checkSteps(level(e.text)) end
                            end
                            if not bad then
                                e.v = min(4.5, (e.depth - 2) * 1.1) - 0.13 * max(0, things - 8) + 0.5 * min(2, e.lure) - 0.05 * e.ways + (e.flashes and 1 or 0) + shapeOf(out) * 0.6
                                return e
                            end
                            why2 = bad == "enough" and bad or "real: " .. bad:sub(1, 40)
                        end
                    end
                end
            end
        end
    end
    return nil, why2, almost
end

-- One more piece of it goes into the tray: one that only the end of the way needs
local function makeTwo(e, enough)
    if e.bag == "O" or e.bag == "P" then return nil, "bag" end
    local list = {}
    for _, c in ipairs(e.b:squares()) do local k = e.b.at[c].k; if not e.b.own[c] and (k == MIRROR or k == STEEL) then list[#list + 1] = c end end
    for i = #list, 2, -1 do local k = rnd(i); list[i], list[k] = list[k], list[i] end
    local last = "nothing to take"
    for _, c in ipairs(list) do
        local out = e.b:copy()
        out.own[c] = true
        local bare_ = out:copy(); for o in pairs(out.own) do bare_.at[o], bare_.own[o] = nil, nil end
        local new = { b = out, bag = e.bag .. LETTER[out.at[c].k], keep = e.keep, pure = e.pure, flashes = e.flashes, steps = e.steps, ways = 0, depth = e.depth + 1, lure = e.lure }
        new.text = entry(out, new)
        local bad = checkSteps(level(new.text))
        if bad then last = "two, real: " .. bad:gsub("%d[%d%.,]*", "n"):sub(1, 40)
        else
            new.idea = e.idea:gsub("^%u", function(k) return k .. LETTER[out.at[c].k] end)
            if enough and enough(new.idea, new.depth) then return nil, "enough" end
            local least, ways = search2(bare_, bare_:list(), { e.bag, LETTER[out.at[c].k] }, new.depth)
            if not least then last = "two: " .. ways
            elseif least < new.depth then last = "two: fewer moves do"
            elseif ways > 40 then last = "two: too many ways"
            else
                new.ways, new.v = ways, e.v + 0.6 - 0.01 * ways
                return new
            end
        end
    end
    return nil, last
end

-- ── Machines: making a board ─────────────────────────────────────────────────

-- All ways for light from a square in a direction to a side of another one, over empty squares, with so many Mirrors at most
local function routes(b, c, d, to, into, bends)
    local out, busy = {}, {}
    E.load(b, b:list()); E.light(60)
    local function go(q, e, left, path)
        if #out > 24 then return end
        while true do
            q = q + GO[e]
            if q == to and e == into then out[#out + 1] = { unpack(path) } return end
            if not inside(b, q) or b.at[q] then return end
            if left > 0 then
                local free = true
                for f = 0, 3 do local r, g, l = E.beam(q, f); if r + g + l > 0.02 and (f ~= e or #path > 0) then free = false end end
                for i = 1, #path, 2 do if path[i] == q then free = false end end
                if free then
                    for _, m in ipairs(OPTIONS.M) do
                        path[#path + 1] = q; path[#path + 1] = m
                        go(q, TURN[m.a][(e + 2) % 4], left - 1, path)
                        path[#path] = nil; path[#path] = nil
                    end
                end
            end
        end
    end
    go(c, d, bends, {})
    table.sort(out, function(p, q) return #p < #q end)
    return out
end
local function drawMachine(sizes)
    local b = Board.new(pick({ 6, 7, 7, 8 }), pick({ 7, 8, 8, 9, 10 }))
    local n = pick(sizes or { 2, 3, 3, 3, 3, 4, 4, 5 })
    local colors = {}
    for i = 1, n do repeat colors[i] = pick({ "R", "G", "B" }) until i == 1 or colors[i] ~= colors[i - 1] and (i < n or colors[i] ~= colors[1]) or rnd() < 0.1 end
    for i = 1, n do if rnd() < 0.2 then colors[i] = pick({ "W", "W", "Y", "M", "C" }) end end
    local list = {}
    for i = 1, n do
        local ok
        for _ = 1, 30 do
            local c, d = square(rnd(b.w), rnd(b.h)), rnd(0, 3)
            local lamp = c - GO[d] * pick({ 1, 1, 1, 2, 3 })
            if inside(b, lamp) and not b.at[c] and not b.at[lamp] and not b.at[lamp + GO[d]] then
                local side = (d + (rnd() < 0.5 and 1 or 3)) % 4
                b.at[c], b.at[lamp] = T("+" .. NAMES[(d + 2) % 4] .. NAMES[side]), T(colors[i] .. WAYS[d])
                list[i] = { c = c, d = d, side = side }; ok = true
                break
            end
        end
        if not ok then return end
    end
    for i = 1, n do
        local p, q = list[i], list[i % n + 1]
        local ways = routes(b, p.c, p.d, q.c, (q.side + 2) % 4, 3)
        if #ways == 0 then return end
        local way = ways[rnd(min(#ways, 5))]
        for k = 1, #way, 2 do b.at[way[k]] = way[k + 1] end
    end
    -- Light for rings: some corners let light out as well
    for _, c in ipairs(b:squares()) do
        local t = b.at[c]
        if t.k == MIRROR and rnd() < 0.6 then
            E.load(b, b:list()); E.light(60)
            local come
            for d = 0, 3 do local r, g, l = E.beam(c, d); if r + g + l > 0.02 then come = come and -1 or d end end
            if come and come >= 0 then
                local go = TURN[t.a][(come + 2) % 4]
                b.at[c] = orb(go, pick({ come, (go + 2) % 4 }))
            end
        end
    end
    return b
end

-- Two that hold each other back, for a Block that is put there and taken off again. The beam that wins at first has one free square and no other, so nothing
-- else can stop it, and the light that wins in the end has to pass that very square on its way to the ring: so the Block can't stay
local function drawLift()
    local b = Board.new(pick({ 6, 7, 7, 8 }), pick({ 7, 8, 9, 10 }))
    local d = rnd(0, 3)
    local lamp = square(rnd(b.w), rnd(b.h))
    local q, first = lamp + GO[d], lamp + 2 * GO[d]
    local one, two = pick({ "R", "G", "B" }), pick({ "R", "G", "B" })
    if one == two or not inside(b, first) then return end
    local neck = (d + pick({ 1, 3 })) % 4
    b.at[lamp], b.at[first] = T(one .. WAYS[d]), T("+" .. NAMES[(d + 2) % 4] .. NAMES[neck])
    local x, go = first + GO[d], d
    for _ = 1, pick({ 0, 1, 1, 2, 2 }) do                     -- corners side by side: no room for anything in between
        if not inside(b, x) or b.at[x] then return end
        local m = pick(OPTIONS.M)
        b.at[x] = m
        go = TURN[m.a][(go + 2) % 4]
        x = x + GO[go]
    end
    if not inside(b, x) or b.at[x] or x == q then return end
    local through = (go + pick({ 1, 3 })) % 4                 -- the way of the other beam
    b.at[x] = T("+" .. NAMES[(through + 2) % 4] .. NAMES[(go + 2) % 4])
    local other, far = x, pick({ 1, 1, 2, 3 })
    for _ = 1, far do other = other - GO[through]; if not inside(b, other) or b.at[other] or other == q then return end end
    b.at[other] = T(two .. WAYS[through])
    b.at[q] = T "#"                                           -- nothing may stand there meanwhile
    local ways = routes(b, x, through, first, (neck + 2) % 4, 3)
    if #ways == 0 then return end
    local way, corners = ways[rnd(min(#ways, 6))], {}
    for k = 1, #way, 2 do b.at[way[k]] = way[k + 1]; corners[#corners + 1] = way[k] end
    if #corners == 0 then return end
    b.at[q] = nil
    -- One of the corners lets light out to the other side too, and that goes over the free square
    for i = #corners, 2, -1 do local k = rnd(i); corners[i], corners[k] = corners[k], corners[i] end
    for _, c in ipairs(corners) do
        E.load(b, b:list()); E.light(60)
        local come
        for f = 0, 3 do local r, g, l = E.beam(c, f); if r + g + l > 0.02 then come = come and -1 or f end end
        if come and come >= 0 then
            local on = TURN[b.at[c].a][(come + 2) % 4]
            for _, side in ipairs({ come, (on + 2) % 4 }) do for _, h in ipairs({ (d + 1) % 4, (d + 3) % 4 }) do
                local beyond = q + GO[h]
                if inside(b, beyond) and not b.at[beyond] and inside(b, beyond + GO[h]) then
                    local more = routes(b, c, side, q, h, 3)
                    if #more > 0 then
                        b.at[c] = orb(on, side)
                        local w = more[rnd(min(#more, 4))]
                        for k = 1, #w, 2 do b.at[w[k]] = w[k + 1] end
                        return b
                    end
                end
            end end
        end
    end
end

-- One to four things on it are other ones, or somewhere else, or not there, or new. Boosts go where two beams cross
local function vary(b, steps)
    b = b:copy()
    local grow = { rnd(0, 1), rnd(0, 1) }
    if rnd() < 0.3 and b.w + grow[1] <= 8 and b.h + grow[2] <= 11 then
        local out = Board.new(b.w + grow[1], b.h + grow[2])
        local sx, sy = rnd(0, grow[1]), rnd(0, grow[2])
        for c, t in pairs(b.at) do out.at[c + sx + sy * WIDE] = t; out.own[c + sx + sy * WIDE] = b.own[c] end
        b = out
    end
    for _ = 1, steps do
        local list, how = b:squares(), rnd(14)
        if #list == 0 then return end
        local c = pick(list)
        local t = b.at[c]
        if how <= 2 then b.at[c], b.own[c] = nil, nil
        elseif how <= 5 then
            local q, d = c, rnd(0, 3)
            for _ = 1, rnd(3) do q = q + GO[d] end
            if not inside(b, q) or b.at[q] then return end
            b.at[q], b.own[q], b.at[c], b.own[c] = t, b.own[c], nil, nil
        elseif how <= 7 then
            if t.k == LAMP then b.at[c] = T((rnd() < 0.7 and pick({ "R", "G", "B", "R", "G", "B", "Y", "M", "C", "W", "W" }) or t.color) .. WAYS[rnd() < 0.7 and t.b or rnd(0, 3)])
            elseif t.k ~= RING then b.at[c] = pick(OPTIONS[LETTER[t.k]]); if t.full and rnd() < 0.8 then b.at[c] = T(b.at[c].s .. pick({ "R", "G", "B" })) end end
        elseif how == 8 then                                   -- a whole row or column less: what is close together says more
            local x, y = xy(c)
            local across = rnd() < 0.5
            local out = Board.new(b.w - (across and 1 or 0), b.h - (across and 0 or 1))
            for q, v in pairs(b.at) do
                local qx, qy = xy(q)
                if across and qx > x then qx = qx - 1 elseif not across and qy > y then qy = qy - 1 end
                local to = square(qx, qy)
                if out.at[to] then return end
                out.at[to], out.own[to] = v, b.own[q]
            end
            b = out
        elseif how >= 13 then                                  -- glass that a beam fills, and a Light that goes through it
            E.load(b, b:list()); E.light(60)
            for _ = 1, 25 do
                local s, d = square(rnd(b.w), rnd(b.h)), rnd(0, 3)
                local r, g, l = E.beam(s, d)
                if not b.at[s] and r + g + l > 0.15 then
                    local go = (d + pick({ 1, 3 })) % 4
                    local lamp, far = s, pick({ 1, 1, 2, 2, 3 })
                    for _ = 1, far do lamp = lamp - GO[go]; if not inside(b, lamp) or b.at[lamp] then lamp = nil break end end
                    if lamp then
                        b.at[s] = T("+" .. NAMES[(go + 2) % 4] .. NAMES[(d + 2) % 4])
                        b.at[lamp] = T(pick({ "R", "G", "B", "R", "G", "B", "W", "W", "Y", "M", "C" }) .. WAYS[go])
                        break
                    end
                end
            end
        elseif how == 9 then lampAt(b, pick({ "R", "G", "B", "R", "G", "B", "W", "Y", "M", "C" }))
        else
            E.load(b, b:list()); E.light(60)
            local q
            for _ = 1, 25 do
                local s = square(rnd(b.w), rnd(b.h))
                local beams = 0
                if not b.at[s] then for d = 0, 3 do local r, g, l = E.beam(s, d); if r + g + l > 0.05 then beams = beams + 1 end end end
                if beams > 1 or beams == 1 and rnd() < 0.15 then q = s break end
            end
            if not q then return end
            b.at[q] = pick(OPTIONS[pick({ "M", "O", "O", "B", "B", "B", "P", "#" })])
        end
    end
    return b
end
local function bare(b)                                        -- without rings, and nothing is the player's
    local out = Board.new(b.w, b.h)
    for c, t in pairs(b.at) do if t.k ~= RING then out.at[c] = t end end
    return out
end

-- Is it won by its rings, as it stands? own: the player's squares, whose glass may hold anything
local function wins(b, flashes, steps, glass, own)
    local list = b:list()
    E.load(b, list); fillAll(list, glass or "clear", own); E.light(200)
    return race(ringsOf(b, flashes), steps or 480)
end

-- What a machine is, whatever its colors and wherever it lies: which colors go through each glass and which fill it, and what the rings want
local PERMS = { "RGB", "RBG", "GRB", "GBR", "BRG", "BGR" }
local function machineOf(b)
    local list = b:list()
    E.load(b, list); E.light(200)
    local parts, prisms = {}, 0
    for n = 0, N - 1 do
        if K[n] == BOOST then
            local function mask(f) local q, m = (n * 4 + f) * 3, 0; for k = 0, 2 do if I[q + k] > 0.02 then m = m + BIT[k] end end return m end
            parts[#parts + 1] = { mask(B[n]), mask(A[n]) }
        elseif K[n] == PRISM then prisms = prisms + 1 end
    end
    local rings = {}
    for _, c in ipairs(b:rings()) do local t = b.at[c]; rings[(t.flash and "~" or "=") .. #t.color] = true end
    local kinds = {}
    for k in pairs(rings) do kinds[#kinds + 1] = k end
    table.sort(kinds)
    local best
    for _, p in ipairs(PERMS) do
        local at = { (("RGB"):find(p:sub(1, 1))), (("RGB"):find(p:sub(2, 2))), (("RGB"):find(p:sub(3, 3))) }
        local function name(m) local s = 0; for k = 0, 2 do if has(m, k) then s = s + BIT[at[k + 1] - 1] end end return s end
        local s = {}
        for i, q in ipairs(parts) do s[i] = name(q[1]) .. ">" .. name(q[2]) end
        table.sort(s)
        local text = table.concat(s, " ")
        if not best or text < best then best = text end
    end
    return best .. (prisms > 0 and " P" or "") .. " " .. table.concat(kinds, "")
end

-- ── Machines: other ways ─────────────────────────────────────────────────────

local Search, Room = require "machines", require "room"
local TOKENS = setmetatable({}, { __mode = "k" })              -- of the pieces that search has
for _, options in pairs(Search.OPTIONS) do for _, o in ipairs(options) do
    local c = o.config
    if o.t == "M" then TOKENS[c] = T(c.orient == "NW" and "/" or "\\")
    elseif o.t == "O" then local f = {}; for i, name in ipairs(c.outputs) do f[i] = FACE[name] end; TOKENS[c] = #f == 0 and T "#" or #f == 4 and T "#" or orb(unpack(f))
    elseif o.t == "P" then TOKENS[c] = T("%" .. c.inputFace)
    elseif o.t == "B" then TOKENS[c] = T("+" .. c.passFace .. c.feedFace)
    elseif o.t == "#" then TOKENS[c] = T "#" end
end end
-- All boards that light can make of the pieces in a bag ({ M = 2, O = 1 }), with room around. Each that wins: found(list, seconds), and true stops it.
-- o.still: glass that acts on itself isn't needed. o.glass: what the board's own glass holds then. o.lift: a Block may be put somewhere and taken off again.
-- Returns whether all of them were seen, how many boards that were, and how many ran
local function others(b, flashes, bag, nodes, found, o)
    o = o or {}
    local base = Board.new(b.w, b.h)
    for c, t in pairs(b.at) do if not b.own[c] then base.at[c] = t end end
    local around = Room.around({ id = "x", flashes = flashes, map = (base:text():gsub("|", "\n")) }, ROOM)
    local fixed, rings, STOP, more, runs, own, copy = base:list(), ringsOf(base, flashes), {}, {}, 0, {}, {}
    for t, n in pairs(bag) do if n > 0 then copy[t] = n end end
    local function start(list)
        fillAll(list, "clear", own)
        if o.glass then setGlass(o.glass) end                 -- the board's own come first
        E.light(200)
    end
    local ok, info = pcall(Search.search, around, copy, { nodes = nodes, secs = 1e9, waste = 2, seed = 0, each = 1, boosts = 0, run = function(cells, l)
        for i = #more, 1, -1 do more[i] = nil end
        for c in pairs(own) do own[c] = nil end
        for k, cell in pairs(cells) do if not l.fixed[k] then
            local x, y = k:match("^(%d+),(%d+)$")
            local c = square(tonumber(x) - ROOM, tonumber(y) - ROOM)
            more[#more + 1] = { c, TOKENS[cell.config] or T "#" }; own[c] = true
        end end
        table.sort(more, function(p, q) return p[1] < q[1] end)
        local list = {}
        for part = 1, 2 do for _, from in ipairs({ fixed, more }) do for _, q in ipairs(from) do if (q[2].k == BOOST) == (part == 1) then list[#list + 1] = q end end end end
        E.load(b, list)
        if not o.still and not circle() then return nil end
        runs = runs + 1
        E.light(200)
        for _, r in ipairs(rings) do local x, y, z = E.beam(r.c, r.t.b); if x * r.target.r + y * r.target.g + z * r.target.b <= 0 then return nil end end
        start(list)
        if not o.lift then return (race(rings, 420)) end
        if race(rings, 420) then return 1 end
        E.load(b, list); start(list)
        if not E.rest(LONG) then return nil end
        local n = 0; for _, q in ipairs(list) do if q[2].k == BOOST then n = n + 1 end end
        local g, was = glassOf(n), key(n)
        for _, q in ipairs(places(b, list, g, "#")) do
            E.load(b, list, { q }); setGlass(g); E.light(200); E.rest(120)
            local then_ = glassOf(n)
            if key(n) ~= was then
                E.load(b, list); setGlass(then_); E.light(200)
                if race(rings, 300) then return 2 end
            end
        end
    end }, function(list, t) if found(list, t) then error(STOP) end end)
    if not ok then if info == STOP then return false, 0, runs, true end error(info) end
    return info.complete, info.nodes, runs
end
X.others = others

-- ── Machines: every limit, with the real game ────────────────────────────────

local GLASS = { { r = 0, g = 0, b = 0 }, { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 }, { r = 0, g = 0, b = 1 } }
-- A board on which some time has gone by, with pieces put there after that. Each is { x, y, type, config }
local function after(lv, first, secs, pieces, glass)
    local g = Real.grid(lv)
    for _, p in ipairs(first) do Real.put(g, p) end
    if secs > 0 and Real.run(g, secs) then return nil end
    for _, p in ipairs(pieces) do
        if not Real.put(g, p) then return nil end
        if p.type == "BOOSTER" then g:get(p.x, p.y).glass = { r = glass.r, g = glass.g, b = glass.b } end
    end
    return g
end
local function splits(g)                                      -- at least two colors of every Prism are needed
    for _, cell in pairs(g.cells) do if cell.type == "PRISM" then
        local c, n = cell.config, 0
        for _, side in ipairs({ "outputR", "outputG", "outputB" }) do
            local was = c[side]
            c[side] = c.inputFace
            if not Real.run(g, 8) then n = n + 1 end
            c[side] = was
        end
        if n < 2 then return false end
    end end
    return true
end
local function checkMachine(lv)
    local l = Levels.read(lv)
    local n = #l.solution + (l.lift and 1 or 0)
    if n < 2 or n > 6 then return n .. " pieces" end
    if Real.run(Real.grid(lv), 15) then return "won as it comes" end
    if ready(lv) then return "a ring that is lit already" end
    if tooFast(Real.grid(lv)) then return "E3: beats too fast as it comes" end
    local function done(glass) return after(lv, {}, 0, l.solution, glass or GLASS[1]) end
    if l.lift then
        local function there(x, y, secs)                      -- a Block there for so long
            local g = done(); if Real.run(g, 4) then return "won without the Block" end
            if not g:place(x, y, { type = "WALL", config = {} }) then return "no room for the Block" end
            if Real.run(g, secs) then return "won while the Block is there" end
            g:remove(x, y)
            return Real.run(g, 8), g
        end
        for _, secs in ipairs({ 0.8, 1.2, 4 }) do
            local t, g = there(l.lift.x, l.lift.y, secs)
            if type(t) ~= "number" then return t or ("not won after the Block was there for " .. secs) end
            if t > 5 then return "V8: takes " .. t end
            Real.run(g, 30); if not Real.run(g, 6) then return "doesn't last" end
            if tooFast(g) then return "E3" end
        end
        for _, p in ipairs(l.solution) do
            local g = done(); g:remove(p.x, p.y)
            Real.run(g, 4); g:place(l.lift.x, l.lift.y, { type = "WALL", config = {} }); Real.run(g, 1.5); g:remove(l.lift.x, l.lift.y)
            if Real.run(g, 8) then return "works without a piece" end
        end
        for y = 1 - ROOM, l.h + ROOM do for x = 1 - ROOM, l.w + ROOM do
            local g = done()
            if (x ~= l.lift.x or y ~= l.lift.y) and not g:get(x, y) and not g:getHole(x, y) then
                Real.run(g, 1.6); g:place(x, y, { type = "WALL", config = {} })
                if Real.run(g, 4) then return "a Block may stay at " .. x .. "," .. y end
            end
        end end
        return
    end
    for _, glass in ipairs(GLASS) do
        local g = done(glass)
        local t = Real.run(g, 8)
        if not t then return "not won" elseif t > 5 then return "V8: takes " .. t end
        if tooFast(g) then return "E3: beats too fast" end
    end
    for _, secs in ipairs({ 3, 3.35, 3.7, 4.05, 4.4 }) do      -- into a board that runs already, all at once
        local g = after(lv, {}, secs, l.solution, GLASS[1])
        local t = g and Real.run(g, 8)
        if not t or t > 5 then return "not from every moment" end
    end
    for i, p in ipairs(l.solution) do
        local rest = {}
        for k, q in ipairs(l.solution) do if k ~= i then rest[#rest + 1] = q end end
        if Real.run(after(lv, {}, 0, rest, GLASS[1]), 12.8) then return "works without " .. p.type end
        for k, glass in ipairs(p.type == "BOOSTER" and GLASS or { GLASS[1] }) do for _, secs in ipairs({ 5, 5.45 }) do
            local g = after(lv, rest, secs + k * 0.11, { p }, glass)
            local t = g and Real.run(g, 8)
            if not t or t > 5 then return "V8: too slow after the last piece" end
        end end
    end
    local g = done()
    local _, machine = Real.run(g, 30)
    if not Real.run(g, 5) then return "doesn't last" end
    if not lv.flashes and uneven(g, machine) then return uneven(g, machine) end
    for _, weaker in ipairs({ 0.92, 1.08 }) do if not Real.run(done(), 6.5, nil, Solver.LAMP * weaker) then return "on a knife's edge" end end
    if not splits(done()) then return "P3: a Prism that doesn't split" end
end
X.checkMachine = checkMachine

-- ── Machines and both: making one ────────────────────────────────────────────

local function bagOf(b)
    local bag, n = {}, 0
    for c in pairs(b.own) do local t = LETTER[b.at[c].k]; bag[t] = (bag[t] or 0) + 1; n = n + 1 end
    return bag, n
end
local function nameOf(bag) local s = ""; for _, t in ipairs({ "M", "O", "P", "B", "#" }) do s = s .. t:rep(bag[t] or 0) end return s end
local function less(bag, t) local out = {}; for k, n in pairs(bag) do out[k] = k == t and n - 1 or n end return out end
local function boostsIn(list) local n = 0; for _, q in ipairs(list) do if q[2].k == BOOST then n = n + 1 end end return n end

-- Whatever isn't needed goes. good(b): is it still what it was?
local function strip(b, good)
    local list = b:squares()
    for i = #list, 2, -1 do local k = rnd(i); list[i], list[k] = list[k], list[i] end
    for _ = 1, 2 do for _, c in ipairs(list) do
        local t = b.at[c]
        if t and t.k ~= RING then
            b.at[c] = nil
            if not good(b) then
                b.at[c] = t
                if t.full then b.at[c] = T(t.s:sub(1, 3)); if not good(b) then b.at[c] = t end end
                if t.k == ORB then for _, m in ipairs(OPTIONS.M) do if b.at[c] == t then b.at[c] = m; if not good(b) then b.at[c] = t end end end end
            end
        end
    end end
end
-- Does a glass here feed itself, by its own light?
local function remembers(b)
    E.load(b, b:list())
    for n = 0, N - 1 do if K[n] == BOOST then
        local s, seenAt = { n * 4 + (A[n] + 2) % 4 }, {}
        while #s > 0 do
            local to = TO[table.remove(s)]
            if to >= 0 and not seenAt[to] then
                seenAt[to] = true
                local m, f = floor(to / 4), to % 4
                if m == n and f == B[n] then return true end
                if K[m] == MIRROR then s[#s + 1] = m * 4 + TURN[A[m]][f]
                elseif K[m] == ORB and TO[m * 4 + f] == -2 then for d = 0, 3 do if TO[m * 4 + d] ~= -2 then s[#s + 1] = m * 4 + d end end end
            end
        end
    end end
    return false
end

-- Takes pieces out for the player, and looks for ways around. o.good(rest): may the board be left like that? Returns an entry, or nil and why not
local function takeOut(b, o)
    local inner = {}
    for _, c in ipairs(b:squares()) do local k = b.at[c].k; if k ~= RING and k ~= LAMP and (not o.needed or o.needed(c)) then inner[#inner + 1] = c end end
    if o.needed and #inner < 2 then return nil, "nothing to take" end
    local last = "none"
    for _ = 1, o.given and 1 or 10 do
        local n = o.given and #b:mine() or min(#inner - 1, pick(o.sizes or { 2, 3, 3, 3, 3, 3, 4 }))
        local try = b:copy()
        for i = #inner, 2, -1 do local k = rnd(i); inner[i], inner[k] = inner[k], inner[i] end
        if not o.given then for i = 1, n do try.own[inner[i]] = true end end
        local bag = bagOf(try)
        local rest = try:copy(); for c in pairs(try.own) do rest.at[c], rest.own[c] = nil, nil end
        local may = n >= 1 and (bag.O or bag.B or o.lift) and (n < 3 or not (bag.M and bag.M > n - 1)) and (not o.good or o.good(rest))
        if may and wins(rest, o.flashes, 420) then may = false end
        if may then
            local e = { b = try }
            for _, t in pairs(try.at) do if t.flash then e.flashes = o.flashes end end
            e.text = entry(try, e)
            local bad = checkMachine(level(e.text))
            if bad then last = "real: " .. bad:gsub("%d[%d%.,]*", "n"):sub(1, 40)
            else
                -- With fewer pieces: all boards there are, or it isn't in
                local opt, fewer, whole, looked = { still = o.still, glass = o.phase and o.phase(rest), lift = o.lift }, false, true, 0
                local budget = o.nodes or 1.5e7
                if n >= 2 then for t in pairs(bag) do if not fewer and whole then
                    local all, count, _, stopped = others(try, o.flashes, less(bag, t), budget, function() return true end, opt)
                    looked = looked + count
                    if stopped then fewer = true elseif not all then whole = false end
                end end end
                if not fewer and whole and o.lift then        -- the same pieces and the Block, and nothing taken off
                    local with = { ["#"] = 1 }; for k, v in pairs(bag) do with[k] = v end
                    local all, count, _, stopped = others(try, o.flashes, with, budget, function() return true end, { still = true })
                    looked = looked + count
                    if stopped then fewer = true elseif not all then whole = false end
                end
                if fewer then last = "V6: less will do"
                elseif not whole then last = "too large"
                else
                    local answers = 0
                    local all, count, ran = others(try, o.flashes, bag, min(budget, 2.5e6), function() answers = answers + 1; return answers > 60 end, opt)
                    looked = looked + count
                    e.n, e.answers, e.whole, e.looked, e.ran, e.bagName = n, answers, all, looked, ran, nameOf(bag) .. (o.lift and "#" or "")
                    e.hard = math.log((ran + 1) / (answers + 1)) / math.log(2)
                    if answers > (o.given and 12 or 40) then last = "too many ways" else return e end
                end
            end
        end
    end
    return nil, last
end

local function ringUp(b, slots, count)                        -- some of them, not side by side, each from another beam
    local try, had = b:copy(), {}
    for _ = 1, 12 do
        if count == 0 then break end
        local s = pick(slots)
        local free = not had[s.ray] and not try.at[s.c]
        for d = 0, 3 do local t = try.at[s.c + GO[d]]; if t and (t.k == RING or t.k == LAMP) then free = false end end
        if free then try.at[s.c] = ringAs(s.want, s.d); had[s.ray] = true; count = count - 1 end
    end
    return try
end
local function finishOff(e, family, extra)
    local _, _, things = tidy(e.b)
    e.things = things + (e.b.lift and 1 or 0)
    e.family = family
    e.idea = extra .. machineOf(e.b)
    local kinds = 0; for _ in e.bagName:gsub("(.)%1*", "%1"):gmatch(".") do kinds = kinds + 1 end
    e.v = 1.5 + min(2, e.hard / 7) + 0.3 * kinds - 0.13 * max(0, e.things - 9) - 0.012 * e.b.w * e.b.h + 0.8 * shapeOf(e.b) + (e.n >= 3 and 0.4 or 0)
    return e
end
local function along(b, slots, c, d, len, want, ray, sum)     -- the squares of a beam where a ring could be
    for k = 1, len - 1 do
        c = c + GO[d]
        if k > 1 and k < 6 and inside(b, c) and (not sum or sum * FADES[k] > 0.16) then slots[#slots + 1] = { c = c, d = d, want = want, ray = ray } end
    end
end

-- Which pieces does light come to that has been in a glass that feeds itself?
local function behind(b)
    local out = {}
    E.load(b, b:list())
    for n = 0, N - 1 do if K[n] == BOOST then
        local s, had, itself, all = { n * 4 + (A[n] + 2) % 4 }, {}, false, { [CELL[n]] = true }
        while #s > 0 do
            local to = TO[table.remove(s)]
            if to >= 0 and not had[to] then
                had[to] = true
                local m, f = floor(to / 4), to % 4
                if m == n and f == B[n] then itself = true end
                all[CELL[m]] = true
                if K[m] == MIRROR then s[#s + 1] = m * 4 + TURN[A[m]][f]
                elseif K[m] == ORB then if TO[m * 4 + f] == -2 then for d = 0, 3 do if TO[m * 4 + d] ~= -2 then s[#s + 1] = m * 4 + d end end end
                elseif K[m] == PRISM then if f == A[m] then for d = 1, 3 do s[#s + 1] = m * 4 + (f + d) % 4 end end
                elseif K[m] == BOOST and f == A[m] and m ~= n then s[#s + 1] = m * 4 + (f + 2) % 4 end
            end
        end
        if itself then for c in pairs(all) do out[c] = true end end
    end end
    return out
end
-- A machine with memory in it. hold: a beam that beats gets to the neck of glass that feeds itself. wake: such glass stands where one of its Lights was
local function drawBoth(base, kind)
    local b = Board.new(min(8, base.w + rnd(0, 2)), min(11, base.h + rnd(1, 4)))
    local sx, sy = rnd(0, b.w - base.w), rnd(0, b.h - base.h)
    for c, t in pairs(base.at) do b.at[c + sx + sy * WIDE] = t end
    local lamp, was
    if kind == "wake" then
        local l = {}
        for _, c in ipairs(b:squares()) do local t = b.at[c]; if t.k == LAMP and WANT[t.color] and ("RGB"):find(t.color) then l[#l + 1] = c end end
        if #l == 0 then return end
        lamp = pick(l); was = b.at[lamp]; b.at[lamp] = nil
    end
    for _ = 1, 250 do
        local try = b:copy()
        if loop(try, rnd(b.w), rnd(b.h)) then
            if kind == "wake" then
                E.load(try, try:list()); E.light(100)
                local r, g, l = E.beam(lamp, was.b)
                if not try.at[lamp] and r + g + l > 0.3 then
                    for _ = 1, 3 do if lampAt(try, was.color) then break end end
                    -- And one corner of the circle is missing: the piece that has written the color into the glass has to go there in the end
                    local gaps = {}
                    for c, t in pairs(b.at) do if t.k == MIRROR or t.k == ORB and rnd() < 0.4 then gaps[#gaps + 1] = c end end
                    if #gaps == 0 then return end
                    table.sort(gaps)
                    local gap = pick(gaps)
                    try.at[gap] = nil
                    return try, LETTER[b.at[gap].k]
                end
            else
                local only = try:copy()
                for c, t in pairs(try.at) do if t.k == LAMP and not b.at[c] then only.at[c] = nil end end
                E.load(only, only:list()); E.light(100)
                for n = 0, N - 1 do if K[n] == BOOST and not b.at[CELL[n]] then local q = (n * 4 + B[n]) * 3; if I[q] + I[q + 1] + I[q + 2] > 0.08 then return try end end end
            end
        end
    end
end

-- One that beats. b: without rings. memory: its rings are behind glass that feeds itself
local function makeMachine(b, enough, memory)
    local list = b:list()
    if #list < 6 or #list > 17 then return nil, "size" end
    local rays, why = beats(b, list)
    if not rays then return nil, why or "rests" end
    local slots = {}
    local may = memory and behind(b)
    for i, r in ipairs(rays) do if not may or may[r.c] then for _, want in ipairs(wantsOf(r)) do along(b, slots, r.c, r.d, r.len, want, i) end end end
    if #slots == 0 then return nil, "no place for a ring" end
    local last = "rings"
    for _ = 1, 3 do
        local try = ringUp(b, slots, pick({ 1, 1, 2, 2, 3 }))
        local three, steady = false, true
        for _, t in pairs(try.at) do if t.k == RING then if t.flash then steady = false end; if #t.color == 3 then three = true end end end
        local flashes = three and 1 or 2
        local t = wins(try, flashes, 400)
        if t and t < 4.6 then
            strip(try, function(x)                            -- where a beat writes into memory, it has to be one
                if not wins(x, flashes, 300) then return false end
                if not (memory and steady) then return true end
                local only = bare(x)
                return remembers(only) and beats(only, only:list()) ~= nil
            end)
            local out = crop(try)
            local ok, what = false, "large"
            if out then ok, what = tidy(out) end
            if ok then
                E.load(out, out:list())
                if not circle() then ok, what = false, "stands still" end
                if ok and steady and not beats(bare(out), bare(out):list()) then ok, what = false, "stands still" end
            end
            if ok and enough and enough((steady and "holds " or remembers(out) and "memory " or "") .. machineOf(out), 9) then ok, what = false, "enough" end
            if ok then
                local e, no = takeOut(out, { flashes = flashes })
                if e then
                    local both = remembers(out)
                    return finishOff(e, (both or steady) and "both" or "machines", steady and "holds " or both and "memory " or "")
                end
                last = no
            else last = what end
        end
    end
    return nil, last
end

-- One that beats as it comes, and has to come to rest
local function makeCalm(b)
    local list = b:list()
    if #list < 6 or #list > 17 then return nil, "size" end
    E.load(b, list)
    if not circle() then return nil, "no circle" end
    fillAll(list, "clear"); E.light(200)
    if not E.rest(LONG) then return nil, "beats" end
    local slots, inner = {}, {}
    for n = 0, N - 1 do
        if K[n] ~= LAMP then inner[#inner + 1] = CELL[n] end
        for d = 0, 3 do if TO[n * 4 + d] == -1 then
            local o = (n * 4 + d) * 3
            local name = colorOf(O[o], O[o + 1], O[o + 2])
            if name then along(b, slots, CELL[n], d, LEN[n * 4 + d], name, n * 4 + d, sumOf(o)) end
        end end
    end
    if #slots == 0 or #inner < 4 then return nil, "no place for a ring" end
    local function rest(x) local out = x:copy(); for c in pairs(x.own) do out.at[c], out.own[c] = nil, nil end return out end
    local last = "never beats"
    for _ = 1, 14 do
        local x, n = b:copy(), pick({ 2, 2, 2, 3, 3 })
        for i = #inner, 2, -1 do local k = rnd(i); inner[i], inner[k] = inner[k], inner[i] end
        for i = 1, n do x.own[inner[i]] = true end
        local r = rest(x)
        if beats(r, r:list()) then
            last = "rings"
            local try = ringUp(x, slots, pick({ 1, 1, 2 }))
            local function good(y)
                for c in pairs(x.own) do if not y.at[c] then return false end end
                if not wins(y, 2, 300) then return false end
                local q = rest(y)
                local l = q:list()
                for _, c in ipairs(q:rings()) do q.at[c] = T(q.at[c].s) end
                if not beats(q, l) or wins(q, 2, 300) then return false end
                for c in pairs(y.own) do local t = y.at[c]; y.at[c] = nil; local too = wins(y, 2, 300); y.at[c] = t; if too then return false end end
                return true
            end
            if good(try) then
                strip(try, good)
                local out = crop(try)
                local ok, what = false, "large"
                if out then ok, what = tidy(out) end
                if ok then
                    local e, no = takeOut(out, { flashes = 2, still = true, given = true, phase = function(q)
                        local l = q:list()
                        E.load(q, l); fillAll(l, "clear"); E.light(200)
                        for _ = 1, 260 do E.step() end
                        return glassOf(boostsIn(l))
                    end })
                    if e then return finishOff(e, "both", "calms ") end
                    last = no
                else last = what end
            end
        end
    end
    return nil, last
end

-- One where a Block is put there and taken off again
local function makeLift(b, enough)
    local list = b:list()
    if #list < 6 or #list > 16 then return nil, "size" end
    E.load(b, list)
    if not circle() then return nil, "no circle" end
    local boosts = boostsIn(list)
    fillAll(list, "clear"); E.light(200)
    if not E.rest(LONG) then return nil, "beats" end
    local g, was = glassOf(boosts), key(boosts)
    local function edge()                                     -- what leaves the board right now
        local lit = {}
        for n = 0, N - 1 do for d = 0, 3 do if TO[n * 4 + d] == -1 then
            local o = (n * 4 + d) * 3
            local sum = sumOf(o)
            if sum > 0.05 then lit[CELL[n] * 4 + d] = { colorOf(O[o], O[o + 1], O[o + 2]) or "?", sum, LEN[n * 4 + d] } end
        end end end
        return lit
    end
    local before, found = edge(), {}
    for _, q in ipairs(places(b, list, g, "#")) do
        E.load(b, list, { q }); setGlass(g); E.light(200)
        if E.rest(LONG) and key(boosts) ~= was then
            local during, then_ = edge(), glassOf(boosts)
            E.load(b, list); setGlass(then_); E.light(200)
            local slots = {}
            if E.rest(LONG) then
                if key(boosts) ~= was then for id, v in pairs(edge()) do
                    if v[1] ~= "?" and (not before[id] or before[id][1] ~= v[1]) and (not during[id] or during[id][1] ~= v[1]) then
                        along(b, slots, floor(id / 4), id % 4, v[3], v[1], id, v[2])
                    end
                end end
            else
                for _, r in ipairs(watch() or {}) do for _, want in ipairs(wantsOf(r)) do
                    if want:find("~") then along(b, slots, r.c, r.d, r.len, want, r.c * 4 + r.d) end
                end end
            end
            if #slots > 0 then table.sort(slots, function(p, r) if p.c ~= r.c then return p.c < r.c elseif p.d ~= r.d then return p.d < r.d end return p.want < r.want end); found[#found + 1] = { q = q[1], slots = slots } end
        end
    end
    if #found == 0 then return nil, "forgets" end
    local f = pick(found)
    local try = ringUp(b, f.slots, pick({ 1, 1, 2 }))
    if try.at[f.q] then return nil, "rings" end
    try.lift = f.q
    local function good(x)
        local l = x:list()
        local n, rings = boostsIn(l), ringsOf(x, 2)
        E.load(x, l); fillAll(l, "clear"); E.light(200)
        if race(rings, 300) then return false end
        E.load(x, l); fillAll(l, "clear"); E.light(200)
        if not E.rest(LONG) then return false end
        local own = glassOf(n)
        E.load(x, l, { { f.q, T "#" } }); setGlass(own); E.light(200)
        if race(rings, 200) then return false end
        E.load(x, l, { { f.q, T "#" } }); setGlass(own); E.light(200)
        E.rest(LONG); own = glassOf(n)
        E.load(x, l); setGlass(own); E.light(200)
        return race(rings, 300) ~= nil
    end
    if not good(try) then return nil, "rings" end
    strip(try, good)
    local out = crop(try)
    if not out or not inside(out, out.lift) then return nil, "large" end
    local ok, what = tidy(out)
    if not ok then return nil, what end
    if enough and enough("lift " .. machineOf(out), 9) then return nil, "enough" end
    local function needed(c)                                  -- what is only in the way isn't the player's: without it the board is won at once
        local t = out.at[c]
        out.at[c] = nil
        local won = wins(out, 2, 300)
        out.at[c] = t
        return not won
    end
    local e, no = takeOut(out, { flashes = 2, lift = true, needed = needed, sizes = { 1, 2, 2, 3 }, nodes = 3e6 })
    if not e then return nil, no end
    return finishOff(e, "both", "lift ")
end

-- ── An archive of ideas ──────────────────────────────────────────────────────

-- How much of one board lies in another one, whichever way it is turned, whatever its colors are and whoever puts the pieces there. squeezed: without the
-- empty rows and columns, for the same thing with longer ways is the same thing
local SIDE = { [0] = 3, 2, 1, 0 }
local function seenAs(b, squeezed)
    local column, row, n, out = {}, {}, 0, {}
    for x = 1, b.w do for y = 1, b.h do if b.at[square(x, y)] then n = n + 1 break end end; column[x] = squeezed and n or x end
    n = 0
    for y = 1, b.h do for x = 1, b.w do if b.at[square(x, y)] then n = n + 1 break end end; row[y] = squeezed and n or y end
    for t = 0, 1 do for fx = 0, 1 do for fy = 0, 1 do
        local list = { at = {}, total = 0 }
        local function turn(d)
            if t == 1 then d = SIDE[d] end
            if d % 2 == 1 then return fx == 1 and 4 - d or d end
            return fy == 1 and 2 - d or d
        end
        for _, c in ipairs(b:squares()) do
            local p, x, y = b.at[c], xy(c)
            local X_, Y_ = t == 1 and row[y] or column[x], t == 1 and column[x] or row[y]
            X_, Y_ = fx == 1 and 20 - X_ or X_, fy == 1 and 20 - Y_ or Y_
            local code = 0
            if p.k == MIRROR then code = (fx + fy) % 2 == 1 and 1 - p.a or p.a
            elseif p.k == ORB then for f = 0, 3 do if has(p.a, f) then code = code + BIT[turn(f)] end end
            elseif p.k == PRISM then code = turn(p.a)
            elseif p.k == BOOST then code = turn(p.a) * 4 + turn(p.b)
            elseif p.k == LAMP or p.k == RING then code = turn(p.b) end
            local q = { X_, Y_, p.k * 16 + code, (p.k == LAMP or p.k == RING) and 1 or 2 }
            list[#list + 1] = q; list.at[Y_ * 64 + X_] = q[3]; list.total = list.total + q[4]
        end
        out[#out + 1] = list
    end end end
    return out
end
local function looksOf(b) return { seenAs(b), seenAs(b, true) } end
local function overlap(p, q)
    local best, one = 0, q[1]
    for _, view in ipairs(p) do
        local tried = {}
        for _, u in ipairs(view) do if u[4] == 2 then for _, v in ipairs(one) do if u[3] == v[3] then
            local dx, dy = v[1] - u[1], v[2] - u[2]
            local id = dy * 64 + dx
            if not tried[id] then
                tried[id] = true
                local sum = 0
                for _, w in ipairs(view) do if one.at[(w[2] + dy) * 64 + w[1] + dx] == w[3] then sum = sum + w[4] end end
                best = max(best, sum / max(view.total, one.total))
            end
        end end end end
    end
    return best
end
local function alike(p, q) return max(overlap(p[1], q[1]), overlap(p[2], q[2])) end
local SAME, TWIN, CAP = 0.62, 0.82, 10                        -- within an idea, between any two, and how many of an idea
X.looksOf, X.alike = looksOf, alike

-- For each idea the few best boards. What has been tried least is next, so what is rare gets as many children as what is common
local FIELDS = { "family", "idea", "v", "n", "answers", "searched", "text" }
local function write(out, e)
    local row = {}
    for i, k in ipairs(FIELDS) do local v = e[k]; row[i] = type(v) == "number" and ("%.4g"):format(v) or tostring(v) end
    out:write(table.concat(row, "\t"), "\n"); out:flush()
end
local function readRows(files, each)
    for _, name in ipairs(files) do
        local f = io.open(name, "rb")
        if f then
            for row in f:lines() do
                row = row:gsub("\r$", "")
                local e, i = {}, 0
                for s in (row .. "\t"):gmatch("([^\t]*)\t") do i = i + 1; if FIELDS[i] then e[FIELDS[i]] = s end end
                if i == #FIELDS then e.v, e.n, e.answers = tonumber(e.v), tonumber(e.n), tonumber(e.answers); each(e) end
            end
            f:close()
        end
    end
end
local function newArchive(each)
    local A_ = { list = {}, by = {} }
    function A_.add(id, b, v)
        local e = A_.by[id]
        if not e then e = { id = id, n = 0, made = 0 }; A_.by[id] = e; A_.list[#A_.list + 1] = e end
        for _, o in ipairs(e) do if o.text == b:text() then return false end end
        e[#e + 1] = { b = b, v = v, text = b:text() }
        table.sort(e, function(p, q) if p.v ~= q.v then return p.v > q.v end return p.text < q.text end)
        e[each + 1] = nil
        return #e == 1 and e.n == 0
    end
    function A_.next()
        local e = pick(A_.list)
        local function due(o) return (o.n + 1) / (o[1].v > 0 and (1 + o[1].v) ^ 2 or 1) end
        for _ = 1, 4 do local o = pick(A_.list); if due(o) < due(e) then e = o end end
        e.n = e.n + 1
        return pick(e).b, e
    end
    return A_
end
local function without(b)                                     -- the board alone: no rings, nothing of the player's
    local out = bare(b)
    for c in pairs(b.own) do out.at[c] = nil end
    return out
end
-- What there is to make, by family, and how often it is tried. Each keeps boards of its own to go on from
local KINDS = {
    memory = { { "memory", 1 } },
    machines = { { "machine", 1 } },
    both = { { "lift", 0.3 }, { "calm", 0.3 }, { "hold", 0.22 }, { "wake", 0.18 } },
}
local STARTS = { lift = "", machine = "", hold = "g_stays stairs", calm = "toomany heartbeat round", memory = "both copy", wake = "" }
-- family: what to look for. tries: stops after so many instead, and then the same seed always gives the same
local function make(family, seed, minutes, file, from, tries)
    local only
    family, only = family:match("^(%a+)/?(%a*)$")             -- both/calm: only that kind
    math.randomseed(seed); for _ = 1, 10 do rnd() end
    local out = assert(io.open(file, "wb"))
    local arc, seenText, why, made, n = {}, {}, {}, {}, 0
    for _, q in ipairs(KINDS[family]) do arc[q[1]] = newArchive(5) end
    local function no(kind, what) what = kind .. ": " .. (what or "?"); why[what] = (why[what] or 0) + 1 end
    for kind, a in pairs(arc) do for id in STARTS[kind]:gmatch("%S+") do
        local b = without(Board.read((Levels.get(id).map:gsub("%?(%u)", "%1"))))
        if kind ~= "memory" then b = bare(Board.read((Levels.get(id).map:gsub("%?(%u)", "%1")))) end
        b.lift = nil
        if b.w <= 8 and b.h <= 11 then a.add(id, b, 0) end
    end end
    local had = {}                                            -- boards the other files have of each idea: what there is enough of isn't made again
    readRows(from, function(e)
        local map = e.text:match("[^:]*$")
        seenText[map] = true
        local b = Board.read(map)
        local kind = e.family == "memory" and "memory" or e.family == "machines" and "machine" or e.idea:match("^lift") or e.idea:match("^calm") or e.idea:match("^M%d") and "wake" or "hold"
        if not e.text:find("steps=", 1, true) then had[e.idea] = (had[e.idea] or 0) + 1 end
        if arc[kind] then arc[kind].add(e.idea, (kind == "memory" or kind == "wake") and without(b) or bare(b), e.v) end
    end)
    local pulses = {}
    for _, id in ipairs({ "heartbeat", "toomany" }) do pulses[#pulses + 1] = crop(bare(Board.read((Levels.get(id).map:gsub("%?(%u)", "%1"))))) end
    local count, looks = {}, {}                               -- boards of each idea so far, not two alike
    local function enough(idea, depth) return (had[idea] or 0) >= 16 or (count[idea] or 0) >= (depth == 2 and 3 or 12) end
    local function keep(kind, e)
        local map = e.text:match("[^:]*$")
        if seenText[map] then return no(kind, "twice") end
        local mine, same = looksOf(Board.read(map)), nil
        looks[e.idea] = looks[e.idea] or {}
        for _, o in ipairs(looks[e.idea]) do same = same or alike(mine, o.look) >= SAME and o end
        if same and same.v >= e.v - 0.2 then return no(kind, "alike") end
        if same then same.look, same.v = mine, e.v else table.insert(looks[e.idea], { look = mine, v = e.v }) end
        seenText[map] = true; made[kind] = (made[kind] or 0) + 1
        if e.steps then e.n, e.answers, e.searched = e.depth, e.ways, ("all orders of moves, %d squares around"):format(ROOM)
        else e.searched = ("%d boards with less, all of them; %s%d with all pieces, %d answers"):format(e.looked, e.whole and "all " or "the first ", e.ran, e.answers) end
        e.family = family
        if not same then count[e.idea] = (count[e.idea] or 0) + 1 end
        write(out, e)
    end
    local stop = os.clock() + minutes * 60
    while tries and n < tries or not tries and os.clock() < stop do
        n = n + 1
        local kind, p = only ~= "" and only or nil, rnd()
        for _, q in ipairs(KINDS[family]) do if not kind then p = p - q[2]; if p <= 0 then kind = q[1] end end end
        kind = kind or KINDS[family][1][1]
        local a, b, parent, bag = arc[kind], nil, nil, nil
        if kind == "hold" or kind == "wake" then
            for _ = 1, 4 do                                   -- machines to put it into, small ones
                local m = rnd() < 0.3 and drawMachine() or vary(pick(pulses), pick({ 1, 2, 3 })); m = m and next(m.at) and crop(m)
                if m then local l = m:list(); E.load(m, l); if #l <= 11 and boostsIn(l) >= 2 and circle() and beats(m, l) then if #pulses < 150 then pulses[#pulses + 1] = m else pulses[rnd(3, 150)] = m end end end
            end
        end
        if (kind == "hold" or kind == "wake") and (#a.list == 0 or rnd() < 0.4) then b, bag = drawBoth(pick(pulses), kind)
        elseif kind == "lift" and rnd() < 0.7 then for _ = 1, 30 do b = b or drawLift() end; if b and rnd() < 0.4 then b = vary(b, rnd(1, 3)) end
        elseif #a.list == 0 or rnd() < 0.15 then
            b = kind == "memory" and drawMemory() or drawMachine(kind == "lift" and { 2, 2, 2, 4 } or nil)
        else
            b, parent = a.next()
            b = vary(b, pick({ 1, 1, 2, 2, 3, 4, 6 }))
            if b and (kind == "memory" or kind == "wake" or kind == "hold") and rnd() < 0.1 then for _ = 1, 30 do if loop(b, rnd(b.w), rnd(b.h)) then break end end end
        end
        b = b and next(b.at) and crop(b)
        if b then
            local e, what, almost
            if kind == "memory" or kind == "wake" then
                e, what, almost = makeMemory(b, kind == "wake", bag, enough)
                if not e and almost then                      -- as far as that, and only something small is wrong with it
                    local x = without(almost.b)
                    local n = 0; for _, t in pairs(x.at) do if t.k == BOOST then n = n + 1 end end
                    a.add("almost " .. almost.depth .. " " .. n .. (kind == "memory" and x.w % 2 or 0), x, almost.depth * 0.5 - 0.1 * #x:squares())
                end
                if e then a.add(e.idea, without(e.b), e.v + (kind == "wake" and not e.flashes and -3 or 0)) end
                if e and kind == "wake" and not e.flashes then e, what = nil, "no beat" end
            else
                local list = b:list()
                E.load(b, list)
                if #list > 17 or boostsIn(list) < 2 or not circle() then what = "no circle"
                else
                    fillAll(list, "clear"); E.light(200)
                    local rests = E.rest(LONG)
                    local v = -#list - 0.03 * b.w * b.h + 0.8 * shapeOf(b)
                    if kind == "machine" or kind == "hold" then
                        if rests then what = "rests"
                        elseif not beats(b, list) then what = "too fast"
                        elseif kind == "hold" and not remembers(b) then what = "forgets"
                        else
                            local id = machineOf(b)
                            a.add(id, b, v)
                            if (count[id] or 0) < 12 then e, what = makeMachine(b, enough, kind == "hold") else what = "enough" end
                            if e and (e.family == "both") ~= (kind == "hold") then e, what = nil, "other family" end
                        end
                    elseif rests then
                        local id = machineOf(b)
                        if kind == "calm" then e, what = makeCalm(b) else e, what = makeLift(b, enough) end
                        if e or not ({ ["never beats"] = 1, forgets = 1, ["no place for a ring"] = 1, size = 1 })[what] then a.add(id, b, v) end
                    else what = "beats" end
                end
            end
            if e then
                keep(kind, e)
                if e.steps and e.depth >= 2 and rnd() < 0.5 then e, what = makeTwo(e, enough); if e then keep(kind, e) else no(kind, what) end end
            else no(kind, what) end
        end
    end
    local l, m = {}, {}
    for k, c in pairs(why) do l[#l + 1] = k .. " " .. c end
    table.sort(l)
    for k, c in pairs(arc) do m[#m + 1] = ("%s made %d of %d ideas"):format(k, made[k] or 0, #c.list) end
    table.sort(m)
    out:write(("# %s seed %d tries %d, %s: %s\n"):format(family, seed, n, table.concat(m, ", "), table.concat(l, "; "))); out:close()
end

local function picture(text)
    local options, map = text:match("^([^|]-):([^:]*)$")
    print((options and "  " .. options .. "\n" or "") .. "  " .. (map or text):gsub("|", "\n  "):gsub("(%S+) ?", function(t) return t .. (" "):rep(6 - #t) end))
end
X.picture, X.readRows = picture, readRows

-- ── Choosing ─────────────────────────────────────────────────────────────────

-- Red, green and blue change places, on the map, in the steps and in keep. Not where a Prism is: that sends them round one way
local MIX = { RG = "Y", GR = "Y", RB = "M", BR = "M", GB = "C", BG = "C" }
local function recolored(text, to)
    if text:find("%%") then return text end
    local r, g, b = to:match("(.)(.)(.)")
    local new = { R = r, G = g, B = b, Y = MIX[r .. g], M = MIX[r .. b], C = MIX[g .. b] }
    local options, map = text:match("^([^:|]*):(.*)$")
    map = (map or text):gsub("[^%s|]+", function(t)
        if t:find("^%*") then return (t:gsub("%u", new)) elseif t:find("^%??%u[%^>v<]") then return (t:gsub("%u", new)) end
        return (t:gsub("^(%??%+%u%u)(%u)", function(p, c) return p .. new[c] end))
    end)
    if options then
        options = options:gsub("keep=(%u+)", function(k) local s = {}; for c in k:gmatch(".") do s[#s + 1] = new[c] end; table.sort(s); return "keep=" .. table.concat(s) end)
        options = options:gsub("([=&%d ])(%d+,%d+) (%u)%f[%s&;%z]", function(p, sq, c) return p .. sq .. " " .. (new[c] or c) end)
        return options .. ":" .. map
    end
    return map
end

-- An Orb that takes one beam and lets one out is a Mirror in disguise. Returns the board with a Mirror there, or nil if there is none.
-- What comes to an Orb is looked at over all of the way: as the board comes, with every step, and in the end
local function unmasked(text)
    local lv = level(text)
    local l, seenIn = Levels.read(lv), {}
    local function look(g, secs)
        local machine = Solver.compile(g:toLayout())
        for i = 1, secs / STEP do
            machine:step(STEP)
            if i % 6 == 0 then for _, n in ipairs(machine.nodes) do if n.type == "ORB" and #n.outs == 1 then
                local k = n.x .. "," .. n.y
                seenIn[k] = seenIn[k] or { out = n.outs[1] }
                for _, f in ipairs(n.ins) do if n.i[f * 3 - 2] + n.i[f * 3 - 1] + n.i[f * 3] > 0.02 then seenIn[k][-f] = true end end
            end end end
        end
    end
    local g = Real.grid(lv)
    look(g, 3)
    for _, s in ipairs(lv.steps or {}) do local p = Levels.pieces(s[1])[1]; Real.put(g, p); look(g, 1.5); g:remove(p.x, p.y); look(g, 0.5) end
    for _, p in ipairs(l.solution) do Real.put(g, p) end
    if l.lift then look(g, 2); g:place(l.lift.x, l.lift.y, { type = "WALL", config = {} }); look(g, 1.5); g:remove(l.lift.x, l.lift.y) end
    look(g, 5)
    local b, found = Board.read(text:match("[^:]*$")), false
    for k, q in pairs(seenIn) do
        local n, into = 0, nil
        for f = 1, 4 do if q[-f] then n = n + 1; into = f - 1 end end
        local x, y = k:match("^(%-?%d+),(%-?%d+)$")
        local c, out = square(tonumber(x), tonumber(y)), q.out - 1
        if lv.steps and (b.own[c] or not b.at[c]) then        -- see below
        elseif n == 1 then
            found = true
            b.at[c] = nil
            for _, m in ipairs(OPTIONS.M) do if TURN[m.a][into] == out then b.at[c] = m end end
            if not b.at[c] then b.own[c] = nil end
        elseif n == 0 then found = true; b.at[c] = T "#" end
    end
    -- The player's own is moved about: it has to be an Orb at least in one of its places
    local uses, bends = 0, 0
    local function use(p)
        if p.type ~= "ORB" then return end
        uses = uses + 1
        local q, n = seenIn[p.x .. "," .. p.y], 0
        for f = 1, 4 do if q and q[-f] then n = n + 1 end end
        if q and #p.config.outputs == 1 and n <= 1 then bends = bends + 1 end
    end
    for _, s in ipairs(lv.steps or {}) do use(Levels.pieces(s[1])[1]) end
    if lv.steps then for _, p in ipairs(l.solution) do use(p) end end
    if uses > 0 and bends == uses then return false end
    if not found then return nil end
    local options = text:match("^([^:|]*):")
    return (options and options .. ":" or "") .. b:text()
end

-- What a step is for has to stay done, from the first moment it is: while its piece is still there, once it is gone, and with the answer on the board
local function firm(lv)
    if not lv.steps then return end
    for _, before in ipairs({ 0, 0.5, 3 }) do
        local g = Real.grid(lv)
        if before > 0 then Real.run(g, before) end
        local function falls(secs, least)                     -- does it fall back? least: the step that is next at the very least
            local machine, goals = Solver.compile(g:toLayout()), Goals.new(g.holes)
            for _ = 1, secs / STEP do
                machine:step(STEP)
                if goals:update(machine.beams, STEP, true, machine) then return false end
                local now = Levels.step(lv, g)
                if now < least then return true end
                least = max(least, now)
            end
            return false
        end
        for i, s in ipairs(lv.steps) do
            local p = Levels.pieces(s[1])[1]
            if not Real.put(g, p) then return "no room for a step" end
            if falls(3, 1) then return "a step that doesn't stay done" end
            g:remove(p.x, p.y)
            if falls(1, i + 1) then return "a step that is undone when its piece goes" end
        end
        for _, p in ipairs(Levels.read(lv).solution) do Real.put(g, p) end
        if falls(13, #lv.steps + 1) then return "the answer undoes a step" end
    end
end

-- Whoever does what the bulb says, and nothing else, gets there: at once, or with a look at it after every step. A piece takes them
-- from 0.15 seconds, which is quicker than anybody is, to 2.5, and what a glass has at one moment and not a little later would send them back and forth
local function led(lv)
    for _, pause in ipairs({ 0.15, 0.3, 0.7, 2.5 }) do for _, before in ipairs({ 0, 3 }) do
        local g, near, won = Real.grid(lv), nil, false
        local goals = nil
        if before > 0 then Real.run(g, before) end
        for _ = 1, 40 do
            if Levels.lost(lv, g) then return "the bulb: a color is lost" end
            near = Levels.closest(lv, g, near)
            local p, wait = near.next, pause
            if p then
                if near.there then g:remove(p.x, p.y) elseif near.from then g:remove(near.from.x, near.from.y) end
                if (Levels.left(lv, g)[p.type] or 0) < 1 then
                    local key = next(near.extra)
                    if not key then return "the bulb: there is no piece left" end
                    local x, y = key:match("^(-?%d+),(-?%d+)$"); g:remove(tonumber(x), tonumber(y))
                else Real.put(g, p) end
            elseif near.lift then Real.run(g, 1.2); g:remove(near.lift.x, near.lift.y); wait = 6
            elseif near.waits then
                local step = near.step
                local machine, all = Solver.compile(g:toLayout()), Goals.new(g.holes)
                for _ = 1, 3 / STEP do                       -- the bulb goes on in the very moment it is done
                    machine:step(STEP); won = all:update(machine.beams, STEP, true, machine)
                    if won or Levels.step(lv, g) ~= step then break end
                end
                won = won or Real.run(g, pause) ~= nil
                if not won and Levels.step(lv, g) == step then          -- something that is still there from before is in the way
                    local key = next(near.extra)
                    if not key then return "the bulb: a step that is never done" end
                    local x, y = key:match("^(-?%d+),(-?%d+)$"); g:remove(tonumber(x), tonumber(y))
                end
            elseif next(near.extra) then
                local x, y = next(near.extra):match("^(-?%d+),(-?%d+)$"); g:remove(tonumber(x), tonumber(y))
            else wait = 13 end
            if won or wait > 0 and Real.run(g, wait, goals) then won = true; break end
        end
        if not won then return ("the bulb leads nowhere, %.1f s for a piece"):format(pause) end
    end end
end

-- Everything that has to hold for an entry, nil if it does
local function check(text, deep)
    local lv = level(text)
    local l = Levels.read(lv)
    if l.w < 5 or l.w > 8 or l.h < 5 or l.h > 11 then return "size " .. l.w .. "x" .. l.h end
    if #l.rings == 0 then return "no ring" end
    local b = Board.read(text:match("[^:]*$"))
    local ok, what, things = tidy(b)
    if not ok then return what end
    if things + (b.lift and 1 or 0) > (lv.steps and (lv.flashes or #lv.steps >= 3) and 16 or 15) then return "crowded" end
    if unmasked(text) ~= nil then return "an Orb that only bends a beam" end
    for _, s in ipairs(lv.steps or {}) do if not l.give[Levels.pieces(s[1])[1].type] then return "a step with a piece that isn't in the tray" end end
    local why = lv.steps and checkSteps(lv, deep) or not lv.steps and checkMachine(lv) or nil
    return why or deep and (firm(lv) or led(lv)) or nil
end
X.check = check
X.led, X.firm = led, firm

local FILE, SIDE_FILE = "game/endless_expert.lua", ".opencode/work/endless/expert_searched.txt"
local FAMILIES = { "memory", "machines", "both" }
local function choose(files, most, share)
    local pool, names, seenText = {}, {}, {}
    readRows(files, function(e)
        if not seenText[e.text] then
            seenText[e.text] = true
            local lv = level(e.text)
            if lv.steps then                                  -- named again, so that all files say it the same way
                local b, path, bag = Board.read(lv.map), {}, ""
                local function add(p) path[#path + 1] = { square(p.x, p.y), T(p.token) } end
                for _, s in ipairs(lv.steps) do local x, y, t = s[1]:match("^(%d+),(%d+) (%S+)$"); add({ x = tonumber(x), y = tonumber(y), token = t }) end
                local mine = b:mine()
                for _, c in ipairs(mine) do bag = bag .. LETTER[b.at[c].k] end
                path[#path + 1] = { mine[1], b.at[mine[1]] }
                for i = 2, #mine do path[#path].more = path[#path].more or {}; table.insert(path[#path].more, { mine[i], b.at[mine[i]] }) end
                for _, c in ipairs(mine) do b.at[c], b.own[c] = nil, nil end
                e.idea = storyOf(b, bag, path)
            end
            e.id = e.family .. " " .. e.idea
            if not pool[e.id] then pool[e.id] = {}; names[#names + 1] = e.id end
            table.insert(pool[e.id], e)
        end
    end)
    local all, looks = {}, {}
    for _, lv in ipairs(Levels.LIST) do local l = Levels.read(lv); if l.w <= 8 and l.h <= 11 then looks[#looks + 1] = looksOf(Board.read((lv.map:gsub("%?(%u)", "%1")))) end end
    local levels = #looks
    -- The best of every idea first, then the second of every one, and so on: a board that is like one that is there already stays out
    for _, id in ipairs(names) do table.sort(pool[id], function(p, q) if p.v ~= q.v then return p.v > q.v end return p.text < q.text end) end
    table.sort(names, function(p, q) if pool[p][1].v ~= pool[q][1].v then return pool[p][1].v > pool[q][1].v end return p < q end)
    local count, taken, own, bad = {}, {}, {}, {}
    for round = 1, CAP do for _, id in ipairs(names) do
        local list = pool[id]
        while round <= CAP and (list.at or 0) < #list do
            list.at = (list.at or 0) + 1
            local e = list[list.at]
            local mine, new = looksOf(Board.read(e.text:match("[^:]*$"))), e.v >= (e.idea:find("beats") and 0 or 0.9)          -- memory and a machine need many things
            for _, o in ipairs(own[id] or {}) do new = new and alike(mine, o) < SAME end
            for i, o in ipairs(looks) do new = new and alike(mine, o) < (i <= levels and 0.72 or TWIN) end
            local group = e.idea:match("^calms") or e.idea:match("^holds") or e.idea:match("^lift") or e.family == "both" and "wakes" or e.family
            if e.family == "memory" and e.n <= 2 then new = new and (count.short or 0) < most * 0.3 and (count[id .. " 2"] or 0) < 3 end
            new = new and (count[e.family] or 0) < most and (e.family ~= "both" or (count[group] or 0) < share)
            if new then
                local better = unmasked(e.text)
                if better then e.text = better; mine = looksOf(Board.read(better:match("[^:]*$"))) end
                local why = check(e.text, true)
                if why then new = false; bad[#bad + 1] = why:gsub("%d[%d%.,]*", "n"):sub(1, 50) end
            end
            if new then
                if e.family == "both" then count[group] = (count[group] or 0) + 1
                elseif e.family == "memory" and e.n <= 2 then count.short = (count.short or 0) + 1; count[id .. " 2"] = (count[id .. " 2"] or 0) + 1 end
                own[id] = own[id] or {}; table.insert(own[id], mine); looks[#looks + 1] = mine
                count[e.family] = (count[e.family] or 0) + 1; taken[id] = (taken[id] or 0) + 1
                all[#all + 1] = e
                break
            end
        end
    end end
    return all, bad
end
local function pickBoards(files, most, share)
    local good, bad = choose(files, most, share)
    local numbers, n, used_ = {}, 0, {}
    for _, e in ipairs(good) do if not numbers[e.id] then n = n + 1; numbers[e.id] = n end end
    table.sort(good, function(p, q)                           -- an idea from the easiest to the hardest
        if p.id ~= q.id then return numbers[p.id] < numbers[q.id] elseif p.n ~= q.n then return p.n < q.n elseif p.answers ~= q.answers then return p.answers > q.answers end
        return p.text < q.text
    end)
    for _, e in ipairs(good) do                               -- all colors about as often
        local best, least
        for i, to in ipairs(PERMS) do
            local new = recolored(e.text, to)
            local sum = i / 1000
            for c in new:match("[^:]*$"):gmatch("%*(%u+)") do sum = sum + (used_[c] or 0) end
            if not least or sum < least then best, least = new, sum end
        end
        for c in best:match("[^:]*$"):gmatch("%*(%u+)") do used_[c] = (used_[c] or 0) + 1 end
        local why = best ~= e.text and check(best)
        assert(not why, "another color, and it is broken: " .. tostring(why) .. ": " .. best)
        e.text = best
    end
    local f, side = assert(io.open(FILE, "wb")), assert(io.open(SIDE_FILE, "wb"))
    f:write("-- Made by tools/lab/expert.lua: luajit tools/lab/main.lua expert pick <files>, see there. Don't change it by hand.\n",
        "-- Every entry is the number of its idea, options if it has any, and a map as in level_book.lua, with our answer in it. Its rows end with |.\n",
        "-- Options: flashes, within, keep, pure, and steps: piece=what the glass has to hold, one after the other with &. The boards of an idea are there from the\n",
        "-- easiest to the hardest. More of them go to the end of the list, behind a \"---\".\nreturn {\n")
    side:write("number\tfamily\tidea\tmoves or pieces\tways or answers\tsearched\n")
    local per, ideas = {}, {}
    for i, e in ipairs(good) do
        f:write(("%q,\n"):format(numbers[e.id] .. ":" .. e.text))
        side:write(table.concat({ i, e.family, e.idea, e.n, e.answers, e.searched }, "\t"), "\n")
        per[e.family] = (per[e.family] or 0) + 1
        if not ideas[e.id] then ideas[e.id] = true; ideas[e.family] = (ideas[e.family] or 0) + 1 end
    end
    f:write("}\n"); f:close(); side:close()
    for _, k in ipairs(FAMILIES) do print(("%-9s %4d boards, %3d ideas"):format(k, per[k] or 0, ideas[k] or 0)) end
    local kinds, list = {}, {}
    for _, s in ipairs(bad) do if not kinds[s] then kinds[s] = 0; list[#list + 1] = s end; kinds[s] = kinds[s] + 1 end
    for _, s in ipairs(list) do print(("  left out %3d: %s"):format(kinds[s], s)) end
end

return setmetatable(X, { __call = function(_, a)
    if a[2] == "make" then
        local from, tries = {}, nil
        for i = 7, #a do local n = a[i]:match("^tries=(%d+)$"); if n then tries = tonumber(n) else from[#from + 1] = a[i] end end
        make(a[3], tonumber(a[4]), tonumber(a[5]), a[6], from, tries)
    elseif a[2] == "pick" then
        local files, most, share = {}, 1000, 1000            -- most of a family, and of each of the four kinds in both
        for i = 3, #a do local k, n = a[i]:match("^(%a+)=(%d+)$"); if k == "most" then most = tonumber(n) elseif k == "share" then share = tonumber(n) else files[#files + 1] = a[i] end end
        pickBoards(files, most, share)
    elseif a[2] == "show" then
        local text = assert(require("game.endless_expert")[tonumber(a[3])], "there is none")
        picture((text:gsub("^%d+:", "")))
        print("  " .. (check(text, true) or "keeps all limits"))
    elseif a[2] == "check" then
        local part, of, n, bad, ideas, seenText = tonumber(a[3] or 1), tonumber(a[4] or 1), 0, 0, {}, {}
        for i, text in ipairs(require("game.endless_expert")) do if text ~= "---" then
            local idea, rest = text:match("^(%d+):(.*)$")
            local why
            ideas[idea] = (ideas[idea] or 0) + 1
            if ideas[idea] > CAP then why = "more than ten of idea " .. idea end
            if seenText[rest] then why = "is there twice" end
            seenText[rest] = true
            if i % of == part % of then n = n + 1; why = why or check(rest, true) end
            if why then bad = bad + 1; print(i, why) end
        end end
        print(("%d boards checked, %d wrong"):format(n, bad))
    end
end })

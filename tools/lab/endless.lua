-- The boards of the endless mode. From the root of the repo, with LuaJIT:
--
--   luajit tools/lab/main.lua endless make <seed> <tries> [file]    looks for boards, writes each good one as a line of the file
--   luajit tools/lab/main.lua endless pick <file> ...               chooses the best of them, not too many alike: game/endless_data.lua
--   luajit tools/lab/main.lua endless check [difficulty] [part of]  every limit for every board in it, with the real game
--   luajit tools/lab/main.lua endless show <difficulty> <n>         one of them, its answers, and what a player tries first
--   luajit tools/lab/main.lua endless rate <level id>               the same for a level of the chapters that stands still
--
-- The same seed and the same number of tries always give the same boards.
--
-- How a board is made: Lights, then pieces one after the other where light is, then rings where it goes. What is only that is dull
-- nearly every time, so most of the work is throwing away:
--   ideas     what an answer does that is worth finding, see ideas(). The weakest answer counts, not ours: V6
--   answers   all of them, with Levels.ROOM squares around the board, from back.lua. None with fewer pieces. If one is there that is
--             duller than ours, a Block in its way, if that is in nobody else's way
--   player    somebody who always does what looks best right now, see Player: how likely are they to get there in one go?
--             That is the difficulty, in bits: 0 always, 1 every second time, 10 once in 1024
local Levels = require "game.level_book"
local Goals, Grid, Solver, Objects = require "game.goals", require "game.grid", require "game.solver", require "game.objects"
local Back, Room = require "back", require "room"
local Rules = Objects.Rules
local floor, min, max, sqrt, exp, rnd = math.floor, math.min, math.max, math.sqrt, math.exp, math.random

local EMPTY, LAMP, MIRROR, ORB, PRISM, BOOST, STEEL, RING, OUT = 0, 1, 2, 3, 4, 5, 6, 7, 8
local SLASH, BACK = { [0] = 3, 2, 1, 0 }, { [0] = 1, 0, 3, 2 }         -- by the side light comes in: where it goes out
local NAMES, WAYS = { [0] = "N", "E", "S", "W" }, { [0] = "^", ">", "v", "<" }
local FACE, WAY = { N = 0, E = 1, S = 2, W = 3 }, { ["^"] = 0, [">"] = 1, v = 2, ["<"] = 3 }
local FADE = exp(-Solver.DECAY)
local WANT = { R = { 1, 0, 0 }, G = { 0, 1, 0 }, B = { 0, 0, 1 }, Y = { 1, 1, 0 }, M = { 1, 0, 1 }, C = { 0, 1, 1 }, W = { 1, 1, 1 }, O = { 2, 1, 0 }, V = { 1, 0, 2 } }
local COLORS = { "R", "G", "B", "Y", "M", "C", "W", "O", "V" }
local MATCH = { O = 0.99, V = 0.99 }
local CLEAR = { O = 0.994, V = 0.994 }                       -- how close our own answer has to be; 0.98 for the others
local ALIKE = { { "Y", "O" }, { "B", "V" }, { "M", "V" }, { "W", "C" } }                -- V17
local SURE = 1.5                                             -- our answer has this many times what a ring needs
local ROOM = Levels.ROOM

local function has(mask, f) return floor(mask / 2 ^ f) % 2 == 1 end

-- ── Pieces ───────────────────────────────────────────────────────────────────

-- { kind, a, b, name }, by name. a, b: a Mirror 0 / or 1 \, an Orb its points, a Prism its side, a Boost its two sides, a Light its color and way
local PIECE, OPTIONS = {}, { [MIRROR] = {}, [ORB] = {}, [PRISM] = {}, [BOOST] = {}, [STEEL] = {} }
do
    local function add(kind, a, b, name, n) local p = { kind, a, b, name, n = n }; PIECE[name] = p; if OPTIONS[kind] then table.insert(OPTIONS[kind], p) end end
    for _, c in ipairs(COLORS) do for d = 0, 3 do add(LAMP, c, d, c .. WAYS[d]) end end
    add(MIRROR, 0, 0, "/"); add(MIRROR, 1, 0, "\\"); add(STEEL, 0, 0, "#")
    for mask = 1, 14 do
        local name, n = "@", 0
        for f = 0, 3 do if has(mask, f) then name, n = name .. NAMES[f], n + 1 end end
        add(ORB, mask, 0, name, n)
    end
    for i = 0, 3 do
        add(PRISM, i, 0, "%" .. NAMES[i])
        for _, f in ipairs({ (i + 1) % 4, (i + 3) % 4 }) do add(BOOST, i, f, "+" .. NAMES[i] .. NAMES[f]) end
    end
end
local TYPE = { [MIRROR] = "M", [ORB] = "O", [PRISM] = "P", [BOOST] = "B", [STEEL] = "#" }
local KIND = { M = MIRROR, O = ORB, P = PRISM, B = BOOST, ["#"] = STEEL }

-- ── A board, and its light ───────────────────────────────────────────────────

-- Squares are numbers, with room around the map and a border around that. What it says about light is what back.lua says, only quicker to ask
local Board = {}
Board.__index = Board

function Board.new(w, h)
    local W = w + 2 * ROOM + 2
    local b = setmetatable({ w = w, h = h, W = W, size = W * (h + 2 * ROOM + 2), step = { [0] = -W, 1, W, -1 }, kind = {}, A = {}, B = {}, name = {}, own = {},
        R = {}, G = {}, L = {}, gr = {}, gg = {}, gl = {}, touched = {}, n = 0, lamps = {}, rings = {}, ringAt = {}, bag = {} }, Board)
    for c = 0, b.size - 1 do
        local x, y = c % W, floor(c / W)
        b.kind[c] = (x == 0 or y == 0 or x == W - 1 or y == h + 2 * ROOM + 1) and OUT or EMPTY
        b.A[c], b.B[c], b.name[c], b.own[c] = 0, 0, false, false
    end
    for at = 0, b.size * 4 - 1 do b.R[at], b.G[at], b.L[at] = 0, 0, 0 end
    return b
end
function Board:at(x, y) return (y + ROOM) * self.W + x + ROOM end
function Board:xy(c) return c % self.W - ROOM, floor(c / self.W) - ROOM end
function Board:inside(c) local x, y = self:xy(c); return x >= 1 and y >= 1 and x <= self.w and y <= self.h end
function Board:put(c, p, own)
    self.kind[c], self.A[c], self.B[c], self.name[c], self.own[c] = p[1], p[2], p[3], p[4], own or false
    if p[1] == LAMP then self.lamps[#self.lamps + 1] = c; table.sort(self.lamps) end
end
function Board:take(c)
    if self.kind[c] == LAMP then for i, l in ipairs(self.lamps) do if l == c then table.remove(self.lamps, i) break end end end
    local was = { self.kind[c], self.A[c], self.B[c], self.name[c] }
    self.kind[c], self.name[c], self.own[c] = EMPTY, false, false
    return was
end
function Board:ring(c, d, color, bright)
    local t = WANT[color]
    local r = { c = c, d = d, color = color, bright = bright, t[1], t[2], t[3], size = sqrt(t[1] ^ 2 + t[2] ^ 2 + t[3] ^ 2), need = bright and Goals.BRIGHT or Goals.FAINT, match = MATCH[color] or Goals.MATCH }
    self.rings[#self.rings + 1], self.kind[c], self.ringAt[c] = r, RING, r
    return r
end

local steps = 0
local function go(s, c, d, r, g, b)
    local kind, step, R, G, L, touched = s.kind, s.step, s.R, s.G, s.L, s.touched
    while true do
        c = c + step[d]
        local k = kind[c]
        if k == OUT then return end
        r, g, b = r * FADE, g * FADE, b * FADE
        if r + g + b < Solver.EPSILON then return end
        local at = c * 4 + d
        if R[at] == 0 and G[at] == 0 and L[at] == 0 then s.n = s.n + 1; touched[s.n] = at end
        R[at], G[at], L[at] = R[at] + r, G[at] + g, L[at] + b
        if k ~= EMPTY then
            steps = steps + 1
            if steps > 400 then return end
            local f, a = (d + 2) % 4, s.A[c]
            if k == MIRROR then d = a == 0 and SLASH[f] or BACK[f]
            elseif k == ORB then
                if has(a, f) then return end
                local n = PIECE[s.name[c]].n
                for e = 0, 3 do if has(a, e) then go(s, c, e, r / n, g / n, b / n) end end
                return
            elseif k == PRISM then
                if f ~= a then return end
                if r > 0 and s.cut ~= c * 4 then go(s, c, (f + 1) % 4, r, 0, 0) end
                if g > 0 and s.cut ~= c * 4 + 1 then go(s, c, d, 0, g, 0) end
                if b > 0 and s.cut ~= c * 4 + 2 then go(s, c, (f + 3) % 4, 0, 0, b) end
                return
            elseif k == BOOST then
                if f ~= a then return end
                r, g, b = r * s.gr[c], g * s.gg[c], b * s.gl[c]
                local more = Objects.limit(r + g + b)
                r, g, b = r * more, g * more, b * more
            else return end
        end
    end
end
local full = {}
function Board:shine()
    local R, G, L, touched = self.R, self.G, self.L, self.touched
    for i = 1, self.n do local at = touched[i]; R[at], G[at], L[at] = 0, 0, 0 end
    self.n, steps = 0, 0
    for i = 1, #self.lamps do
        local c = self.lamps[i]
        local v = Objects.LIGHTS[self.A[c]]
        go(self, c, self.B[c], v[1] * Solver.LAMP, v[2] * Solver.LAMP, v[3] * Solver.LAMP)
    end
end
-- Finds the light, with the glass of every Boost where it comes to rest. Returns false if it doesn't
function Board:light()
    local boosts
    for c = 0, self.size - 1 do if self.kind[c] == BOOST then boosts = boosts or {}; boosts[#boosts + 1] = { c, 0, 0, 0 }; self.gr[c], self.gg[c], self.gl[c] = 1, 1, 1 end end
    self:shine()
    if not boosts then return true end
    local k = Rules.FILL / Rules.FADE
    for round = 0, 39 do
        local change = 0
        for _, q in ipairs(boosts) do
            local c = q[1]
            local side = c * 4 + (self.B[c] + 2) % 4
            local r, g, b = self.R[side] * k, self.G[side] * k, self.L[side] * k
            local sum, step = max(1, r + g + b), round < 8 and 1 or 0.5
            r, g, b = (r / sum - q[2]) * step, (g / sum - q[3]) * step, (b / sum - q[4]) * step
            change = change + math.abs(r) + math.abs(g) + math.abs(b)
            q[2], q[3], q[4] = q[2] + r, q[3] + g, q[4] + b
            full.r, full.g, full.b = q[2], q[3], q[4]
            self.gr[c], self.gg[c], self.gl[c] = Objects.boostGains(full)
        end
        if change < 0.004 then return true end
        self:shine()
    end
    return false
end
function Board:sum(at) return self.R[at] + self.G[at] + self.L[at] end
local function fits(t, r, g, b)
    local a = sqrt(r * r + g * g + b * b)
    return a > 0 and (r * t[1] + g * t[2] + b * t[3]) / (a * t.size) or 0
end
function Board:lit(ring, sure)
    local at = ring.c * 4 + ring.d
    local r, g, b = self.R[at], self.G[at], self.L[at]
    return r + g + b >= ring.need * (sure and SURE or 1) and fits(ring, r, g, b) >= (sure and (CLEAR[ring.color] or 0.98) or ring.match)
end
function Board:won(sure)
    if not self:light() then return false end
    for _, r in ipairs(self.rings) do if not self:lit(r, sure) then return false end end
    return true
end

-- The map as level_book.lua reads it. bare: without our answer
function Board:text(bare, sep)
    local rows = {}
    for y = 1, self.h do
        local row = {}
        for x = 1, self.w do
            local c = self:at(x, y)
            local r = self.kind[c] == RING and self.ringAt[c]
            row[x] = r and "*" .. r.color .. WAYS[r.d] .. (r.bright and "!" or "") or self.kind[c] ~= EMPTY and (self.own[c] and (bare and "." or "?") or "") .. (self.own[c] and bare and "" or self.name[c]) or "."
        end
        rows[y] = table.concat(row, " ")
    end
    return table.concat(rows, sep or "|")
end
function Board.read(text)
    local rows = {}
    for line in text:gmatch("[^|\n]+") do
        local row = {}
        for token in line:gmatch("%S+") do row[#row + 1] = token end
        if #row > 0 then rows[#rows + 1] = row end
    end
    local b = Board.new(#rows[1], #rows)
    for y, row in ipairs(rows) do for x, token in ipairs(row) do
        local color, way, bright = token:match("^%*(%u)([%^>v<])(!?)$")
        if color then b:ring(b:at(x, y), WAY[way], color, bright == "!")
        elseif token ~= "." then
            local own = token:sub(1, 1) == "?"
            local p = assert(PIECE[own and token:sub(2) or token], token)
            b:put(b:at(x, y), p, own)
            if own then local t = TYPE[p[1]]; b.bag[t] = (b.bag[t] or 0) + 1 end
        end
    end end
    return b
end
function Board:mine()                                        -- the squares of the player's pieces
    local out = {}
    for c = 0, self.size - 1 do if self.own[c] then out[#out + 1] = c end end
    return out
end

-- ── What an answer does ──────────────────────────────────────────────────────

-- Where the light of every ring comes from, back to its Lights. Fixed pieces are what they are and where they are; of the player's only the
-- kind counts, and which of them it is again. So two answers with the same text are the same idea, only in other squares
local WORTH = { again = 1.5, both = 1, share = 0.6, twice = 1.3, chain = 1, split = 0.7, rejoin = 1.5, own = 1, swap = 1.2, stop = 1, clean = 1.3, hold = 1, more = 0.6, itself = 1, uneven = 1.2, cross = 0.3, far = 0.3 }
local IDEAS = {}
for k in pairs(WORTH) do IDEAS[#IDEAS + 1] = k end
table.sort(IDEAS)

local function ideas(b, before)
    local found, uses, outs, ids, count, W = {}, {}, {}, {}, 0, b.W
    local mixed = function(at) return (b.R[at] > 0.03 and 1 or 0) + (b.G[at] > 0.03 and 1 or 0) + (b.L[at] > 0.03 and 1 or 0) end
    local lights
    local function from(c, d, path, turns)
        local q = c - b.step[d]
        while b.kind[q] == EMPTY do q = q - b.step[d] end
        local k, a = b.kind[q], b.A[q]
        if k == LAMP then lights[q] = true; if turns >= 3 then found.far = true end; return a, "l" .. q, "L" .. #tostring(a) end
        if k == OUT or k == RING or k == STEEL or path[q] and path[q] > 1 then return "", "", "" end
        path[q] = (path[q] or 0) + 1
        local kids, names, plain = {}, {}, {}
        local function come(e, mark)
            local at = q * 4 + e
            if b:sum(at) < 0.02 then return end
            uses[q] = uses[q] or {}
            if k == MIRROR then
                local f = (e + 2) % 4
                local side = (a == 0 and (f == 0 or f == 3) or a == 1 and (f == 0 or f == 1)) and 1 or 2
                if uses[q][3 - side] then found[path[q] > 1 and "again" or "both"] = true end
                uses[q][side] = true
            end
            local _, name, bare = from(q, e, path, turns + (k == MIRROR and 1 or 0))
            kids[#kids + 1] = { name, mark .. bare }
        end
        outs[q] = outs[q] or {}; outs[q][d] = true
        if k == MIRROR then come(((a == 0 and SLASH[d] or BACK[d]) + 2) % 4, "")
        elseif k == ORB then
            local ins, colors = 0, 0
            for f = 0, 3 do if not has(a, f) then local at = q * 4 + (f + 2) % 4; if b:sum(at) > 0.02 then ins = ins + 1; colors = max(colors, mixed(at)); come((f + 2) % 4, "") end end end
            if ins > 1 and colors > 1 then found.chain = true end
            local n = 0; for _ in pairs(outs[q]) do n = n + 1 end
            if n > 1 then found[ins > 1 and "twice" or "share"] = true end
        elseif k == PRISM then come((a + 2) % 4, ""); found.split = true
        elseif k == BOOST then
            come((a + 2) % 4, ""); come((b.B[q] + 2) % 4, "^")
            local into = q * 4 + (a + 2) % 4
            local gone = b.R[into] > 0.03 and b.gr[q] < 0.3 or b.G[into] > 0.03 and b.gg[q] < 0.3 or b.L[into] > 0.03 and b.gl[q] < 0.3
            found[gone and "clean" or "more"] = true
        end
        path[q] = path[q] - 1
        table.sort(kids, function(p, r) if p[2] ~= r[2] then return p[2] < r[2] end return p[1] < r[1] end)
        for i, kid in ipairs(kids) do names[i], plain[i] = kid[1], kid[2] end
        local label = b.own[q] and TYPE[k] or TYPE[k]:lower() .. q
        if b.own[q] then if not ids[q] then count = count + 1; ids[q] = count end; label = label .. ids[q] end
        return "", label .. "(" .. table.concat(names, ",") .. ")", (b.own[q] and TYPE[k] or TYPE[k]:lower()) .. "(" .. table.concat(plain, ",") .. ")"
    end
    local names, plain, used = {}, {}, {}
    for i, r in ipairs(b.rings) do
        lights = {}
        local _, name, bare = from(r.c, r.d, {}, 0)
        names[i], plain[i] = name, #r.color .. (WANT[r.color][1] + WANT[r.color][2] + WANT[r.color][3]) .. bare
        used[i] = lights
        if r.color == "O" or r.color == "V" then for l in pairs(lights) do if b.A[l] ~= r.color then found.uneven = true end end end
        if before and before[i] then for l in pairs(before[i]) do if not lights[l] then found.swap = true end end end
    end
    -- A Prism whose colors go on into an Orb, or that gets what the player has mixed
    for c in pairs(uses) do
        if b.kind[c] == PRISM then
            for i = 1, 3 do
                local d, q = (b.A[c] + i) % 4, c
                if outs[c] and outs[c][d] then
                    for _ = 1, 12 do
                        q = q + b.step[d]
                        while b.kind[q] == EMPTY do q = q + b.step[d] end
                        if b.kind[q] == MIRROR then d = b.A[q] == 0 and SLASH[(d + 2) % 4] or BACK[(d + 2) % 4] else break end
                    end
                    if b.kind[q] == ORB and uses[q] then found.rejoin = true end
                end
            end
            if plain[1] then for _, p in ipairs(plain) do if p:find("P%(M?%(?O%(") then found.own = true end end end
        end
    end
    for c = 0, b.size - 1 do
        if b.own[c] and b.kind[c] == STEEL then
            count = count + 1; names[#names + 1] = "#"; plain[#plain + 1] = "#"
            found.stop = true
        end
    end
    for i = 1, b.n do                                        -- light that crosses other light in an empty square
        local at = b.touched[i]
        local c, d = floor(at / 4), at % 4
        if b.kind[c] == EMPTY and d % 2 == 0 and (b:sum(c * 4 + 1) > 0 or b:sum(c * 4 + 3) > 0) then found.cross = true end
    end
    -- One beam that goes through a Boost and fills it too
    for c in pairs(uses) do if b.kind[c] == BOOST then
        lights = {}; from(c, (b.A[c] + 2) % 4, {}, 0); local pass = lights
        lights = {}; from(c, (b.B[c] + 2) % 4, {}, 0)
        for l in pairs(lights) do if pass[l] then found.itself = true end end
    end end
    local worth, list = 0, {}
    for _, k in ipairs(IDEAS) do if found[k] then worth = worth + WORTH[k]; list[#list + 1] = k end end
    table.sort(plain)
    return worth, found, table.concat(names, ";"), table.concat(plain, " "), list, used, uses
end

-- Is every Prism there to split, and does every Orb do more than bend a beam?
local function honest(b)
    for c = 0, b.size - 1 do
        if b.kind[c] == PRISM then
            local used = 0
            for i = 0, 2 do b.cut = c * 4 + i; if not b:won() then used = used + 1 end end
            b.cut = nil
            if used < 2 then b:won(); return false end
        elseif b.kind[c] == ORB then
            b:won()
            local n = 0
            for f = 0, 3 do if not has(b.A[c], f) and b:sum(c * 4 + (f + 2) % 4) > 0.02 then n = n + 1 end end
            if n < 2 and PIECE[b.name[c]].n < 2 then return false end
        end
    end
    b:won()
    return true
end

-- Is there a square next to ours where the same idea doesn't work? Then it would be decided by a hair: whoever has understood the board would
-- think they are wrong. One or two pieces, one square further
local function hair(b)
    b:light()
    local _, _, name = ideas(b)
    local mine, bad = b:mine(), false
    local own = {}
    for i, c in ipairs(mine) do own[i] = PIECE[b.name[c]] end
    for i = 1, #mine do for k = i, #mine do for d = 0, 3 do if not bad then
        local to = {}
        for n, c in ipairs(mine) do b:take(c); to[n] = c + ((n == i or n == k) and b.step[d] or 0) end
        local free = true
        for n, c in ipairs(to) do free = free and b.kind[c] == EMPTY; if free then b:put(c, own[n], true) end end
        if free and not b:won() then
            local _, _, other = ideas(b)
            bad = other == name
        end
        for _, c in ipairs(to) do if b.own[c] then b:take(c) end end
        for n, c in ipairs(mine) do b:put(c, own[n], true) end
    end end end end
    b:light()
    return bad
end

-- ── A player ─────────────────────────────────────────────────────────────────

-- How good a board looks to somebody who plays: a ring that is lit, one that gets a part of what it wants, one that a beam of the right
-- color passes by, so that a Mirror would do. sieve: there is something at hand that takes a color out of a mix
local function looks(b, sieve)
    local value = 0
    for _, r in ipairs(b.rings) do
        local at, v = r.c * 4 + r.d, 0
        local R, G, L = b.R[at], b.G[at], b.L[at]
        if R + G + L > 0.05 then
            if fits(r, R, G, L) >= r.match then v = R + G + L >= r.need and 1 or 0.5
            elseif (r[1] > 0 or R < 0.02) and (r[2] > 0 or G < 0.02) and (r[3] > 0 or L < 0.02) then v = 0.45
            else v = sieve and (r[1] == 0 or R > 0.02) and (r[2] == 0 or G > 0.02) and (r[3] == 0 or L > 0.02) and 0.2 or 0.1 end
        else
            local c, d = r.c, r.d
            for _ = 1, 14 do
                c = c - b.step[d]
                local k = b.kind[c]
                if k == MIRROR then d = ((b.A[c] == 0 and SLASH[d] or BACK[d]) + 2) % 4
                elseif k ~= EMPTY then break
                else
                    for e = d + 1, d + 3, 2 do
                        local q = c * 4 + e % 4
                        R, G, L = b.R[q], b.G[q], b.L[q]
                        if R + G + L > 0.05 and (r[1] > 0 or R < 0.02) and (r[2] > 0 or G < 0.02) and (r[3] > 0 or L < 0.02) then v = max(v, fits(r, R, G, L) >= r.match and 0.3 or 0.2)
                        elseif sieve and R + G + L > 0.05 and (r[1] == 0 or R > 0.02) and (r[2] == 0 or G > 0.02) and (r[3] == 0 or L > 0.02) then v = max(v, 0.2) end
                    end
                end
            end
        end
        value = value + v
    end
    return value
end

local HASTE = 0.15                                           -- the smaller, the more a player goes for what looks best
local Player = {}

-- Everything a player could do next, and how likely each is. more: squares beyond the map that some answer uses
function Player.moves(b, left, more)
    b:light()
    local sieve = (left.P or 0) + (left.B or 0) > 0
    local now, cells, lit = looks(b, sieve), {}, {}
    for i = 1, b.n do
        local c = floor(b.touched[i] / 4)
        if b.kind[c] == EMPTY and (b:inside(c) or more and more[c]) then
            if not lit[c] then lit[c] = {}; cells[#cells + 1] = c end
            lit[c][(b.touched[i] % 4 + 2) % 4] = true
        end
    end
    table.sort(cells)
    -- Where one looks first: in line with a ring that waits, best with two of them, and an Orb where beams cross
    local aims = {}
    for _, r in ipairs(b.rings) do if not b:lit(r) then
        local c, d, was = r.c, r.d, {}
        for _ = 1, 14 do
            c = c - b.step[d]
            local k = b.kind[c]
            if k == MIRROR then d = ((b.A[c] == 0 and SLASH[d] or BACK[d]) + 2) % 4
            elseif k ~= EMPTY then break
            elseif not was[c] then was[c] = true; aims[c] = (aims[c] or 0) + 1 end
        end
    end end
    local out, total = {}, 0
    for _, c in ipairs(cells) do for _, t in ipairs({ "M", "O", "P", "B", "#" }) do if (left[t] or 0) > 0 then
        local try, beams, aim = {}, 0, aims[c] or 0
        for _ in pairs(lit[c]) do beams = beams + 1 end
        local spot = (t == "#" and 1 or aim > 1 and 10 or aim > 0 and 4 or 1) * (beams > 1 and (t == "O" and 5 or t ~= "P" and 2) or 1)
        for _, p in ipairs(OPTIONS[KIND[t]]) do
            local ok = true
            if t == "O" then ok = false; for f in pairs(lit[c]) do ok = ok or not has(p[2], f) end; ok = ok and p.n < 4
            elseif t == "P" then ok = lit[c][p[2]]
            elseif t == "B" then ok = lit[c][p[2]] or lit[c][p[3]] end
            if ok then try[#try + 1] = p end
        end
        for _, p in ipairs(try) do
            b:put(c, p, true); b:light()
            local gain = looks(b, sieve) - now
            b:take(c)
            local w = spot * exp(gain / HASTE) / #try
            if t == "O" then                              -- nobody points an Orb at light that comes in, and seldom where there is nothing
                for d = 0, 3 do if has(p[2], d) then
                    local q = c + b.step[d]
                    while b.kind[q] == EMPTY do q = q + b.step[d] end
                    w = w * (lit[c][d] and 0.25 or b.kind[q] == OUT and 0.6 or 1)
                end end
            end
            out[#out + 1], total = { c = c, p = p, w = w, gain = gain }, total + w
        end
    end end end
    for _, m in ipairs(out) do m.w = m.w / total end
    return out
end

-- answers: lists of { square, piece }. How likely somebody gets to one of them without ever going back, and what they would do first
function Player.rate(b, answers)
    local more = {}
    for _, a in ipairs(answers) do for _, q in ipairs(a) do more[q[1]] = true end end
    local known = {}
    local function key(q) return q[1] * 100 .. q[2][4] end
    local function chance(put, list)                         -- list: the answers that hold all that is there
        local names = {}
        for i, q in ipairs(put) do names[i] = key(q) end
        table.sort(names)
        local id = table.concat(names, " ")
        if known[id] then return known[id] end
        for _, a in ipairs(list) do if #a == #put then known[id] = 1; return 1 end end
        local left = {}
        for t, n in pairs(b.bag) do left[t] = n end
        for _, q in ipairs(put) do b:put(q[1], q[2], true); local t = TYPE[q[2][1]]; left[t] = left[t] - 1 end
        local moves = Player.moves(b, left, more)
        for _, q in ipairs(put) do b:take(q[1]) end
        local sum = 0
        for _, m in ipairs(moves) do
            local on = {}
            for _, a in ipairs(list) do for _, q in ipairs(a) do if q[1] == m.c and q[2][4] == m.p[4] then on[#on + 1] = a break end end end
            m.right = #on > 0
            if #on > 0 and m.w > 1e-7 then
                put[#put + 1] = { m.c, m.p }
                sum = sum + m.w * chance(put, on)
                put[#put] = nil
            end
        end
        known[id] = sum
        if #put == 0 then
            table.sort(moves, function(p, q) if p.w ~= q.w then return p.w > q.w end if p.c ~= q.c then return p.c < q.c end return p.p[4] < q.p[4] end)
            known.first = moves
        end
        return sum
    end
    local p = chance({}, answers)
    return p, known.first
end

-- ── The real game ────────────────────────────────────────────────────────────

local STEP = Rules.STEP
local GLASS = { { r = 0, g = 0, b = 0 }, { r = 1, g = 0, b = 0 }, { r = 0, g = 1, b = 0 }, { r = 0, g = 0, b = 1 } }
local function level(text) return { id = "endless", map = (text:gsub("|", "\n")) } end
local function grid(lv, pieces, glass)
    local g = Grid.new()
    Levels.lay(lv, g)
    for _, p in ipairs(pieces or {}) do if not g:place(p.x, p.y, { type = p.type, config = p.config }) then return nil end end
    if glass then for _, c in pairs(g.cells) do if c.type == "BOOSTER" then c.glass = { r = glass.r, g = glass.g, b = glass.b } end end end
    return g
end
local function run(g, secs)
    if not g then return end
    local machine, goals = Solver.compile(g:toLayout()), Goals.new(g.holes)
    for i = 1, secs / STEP do
        machine:step(STEP)
        if goals:update(machine.beams, STEP, true, machine) then return i * STEP, machine end
        if not machine.changes and i > 60 then break end
    end
    return nil, machine
end

-- All answers with at most what the bag has: lists of { square, piece } on b, those that win in the game. most: stops after that many boards.
-- each(answer): returns true to stop at once. Returns nil if it was stopped. plug: also those in which an Orb without points only stops light
local NODES = 250000
local function answers(b, bag, most, each, plug)
    local lv = b.lv or level(b:text(true))
    local around = Room.around(lv, ROOM)
    around.give = {}
    for t, n in pairs(bag) do if n > 0 then around.give[({ M = "MIRROR", O = "ORB", P = "PRISM", B = "BOOSTER", ["#"] = "WALL" })[t]] = n end end
    local list, seen, near, stopped = {}, {}, 0, false
    local STOP = {}
    local ok, all, tried = pcall(Back.search, around, most or NODES, function(text)
        if seen[text] then return end
        seen[text] = true
        local pieces, a = Levels.pieces(text), {}
        local i = 0
        for _, _, token in text:gmatch("(%d+),(%d+) (%S+)") do
            i = i + 1
            local p = pieces[i]
            p.x, p.y = p.x - ROOM, p.y - ROOM
            if token == "@" and not plug then return end                  -- does what a Block does
            a[i] = { b:at(p.x, p.y), PIECE[token] or PIECE["#"] }
        end
        if run(grid(lv, pieces), 5) then
            list[#list + 1] = a
            if each and each(a) then stopped = true; error(STOP) end
        else near = near + 1 end
    end)
    if not ok and all ~= STOP then error(all) end
    return not stopped and ok and all and list or nil, near, stopped, tried
end

local function with(b, a, f)                                 -- b with an answer on it instead of ours
    local was = {}
    for _, c in ipairs(b:mine()) do was[#was + 1] = { c, PIECE[b.name[c]] }; b:take(c) end
    for _, q in ipairs(a) do b:put(q[1], q[2], true) end
    local r1, r2, r3, r4, r5 = f()
    for _, q in ipairs(a) do b:take(q[1]) end
    for _, q in ipairs(was) do b:put(q[1], q[2], true) end
    return r1, r2, r3, r4, r5
end
local function before(b)                                     -- which Lights light the rings as the board comes
    return with(b, {}, function()
        b:light()
        local _, _, _, _, _, used = ideas(b)
        for i, r in ipairs(b.rings) do if not b:lit(r) then used[i] = nil end end
        return used
    end)
end
local function size(bag) local n = 0; for _, k in pairs(bag) do n = n + k end return n end

-- ── Every limit, with the real game ──────────────────────────────────────────

-- Returns nil if the board keeps all of them, or what is wrong. Nothing in here trusts the quick light above, but for reading the map
local function check(text)
    local lv = level(text)
    local l = Levels.read(lv)
    if l.w < 5 or l.w > 7 or l.h < 6 or l.h > 9 then return "size " .. l.w .. "x" .. l.h end
    if #l.solution < 2 or #l.solution > 5 then return #l.solution .. " pieces" end
    for _, p in ipairs(l.solution) do if p.type == "SOURCE" then return "a Light in the tray" end end
    if #l.rings == 0 or text:find("[~%-]") then return "a ring that doesn't stand still" end
    local seen = {}
    for token in text:gsub("|", " "):gmatch("%S+") do
        local color = token:match("^%*([RGBYMCWOV])[%^>v<]!?$") or token:match("^([RGBYMCWOV])[%^>v<]$")
        if token:sub(1, 1) == "*" and not color then return "what is " .. token end
        if color then seen[color] = true end
    end
    for _, p in ipairs(ALIKE) do if seen[p[1]] and seen[p[2]] then return "V17: " .. p[1] .. " and " .. p[2] end end
    local boosts = text:find("+", 1, true) ~= nil
    local LONG = boosts and 20 or 1

    for _, glass in ipairs(boosts and GLASS or { GLASS[1] }) do
        if run(grid(lv, nil, glass), LONG) then return "won as it comes" end
        local t = run(grid(lv, l.solution, glass), 5)
        if not t then return "ours doesn't win in 5 s" end
    end
    local function settle(g)
        local machine = Solver.compile(g:toLayout())
        for _ = 1, boosts and 10 / STEP or 2 do machine:step(STEP) end
        return machine
    end
    local g = grid(lv, l.solution)
    local machine = settle(g)
    for _, r in ipairs(l.rings) do
        local beam = Goals.beamAt(r, machine.beams)
        local sum = beam.r + beam.g + beam.b
        if sum < Goals.need(r) * SURE then return "a ring has only " .. sum end
        local color
        for name, v in pairs(WANT) do if v[1] == r.target.r and v[2] == r.target.g and v[3] == r.target.b then color = name end end
        local t = { r.target.r, r.target.g, r.target.b, size = sqrt(r.target.r ^ 2 + r.target.g ^ 2 + r.target.b ^ 2) }
        if fits(t, beam.r, beam.g, beam.b) < (CLEAR[color] or 0.98) - 1e-6 then return "a mix that isn't clear" end
    end
    for _, board in ipairs(boosts and { g, grid(lv) } or {}) do         -- it stands still, ours and as it comes
        local m, was = settle(board), {}
        for key, c in pairs(board.cells) do if c.glass then was[key] = { c.glass.r, c.glass.g, c.glass.b } end end
        for _ = 1, 3 / STEP do
            m:step(STEP)
            for key, v in pairs(was) do local s = board.cells[key].glass; if math.abs(s.r - v[1]) + math.abs(s.g - v[2]) + math.abs(s.b - v[3]) > 0.002 then return "it beats" end end
        end
    end
    -- Every piece is needed, and whichever comes last, it is won within 5 s
    for i, p in ipairs(l.solution) do
        local part = grid(lv, l.solution)
        part:remove(p.x, p.y)
        if run(part, LONG) then return "V6: works without " .. p.type end
        if boosts then
            settle(part); part:place(p.x, p.y, { type = p.type, config = p.config })
            if not run(part, 5) then return "V8: too slow after the last piece" end
        end
    end
    for _, cell in pairs(g.cells) do if cell.type == "PRISM" then
        local c, used = cell.config, 0
        for _, side in ipairs({ "outputR", "outputG", "outputB" }) do
            local was = c[side]
            c[side] = c.inputFace
            if not run(g, 5) then used = used + 1 end
            c[side] = was
        end
        if used < 2 then return "P3: a Prism that doesn't split" end
    end end
    -- No answer with fewer pieces, with room around it
    local b = Board.read(text)
    if hair(b) then return "decided by a hair" end
    local n = 0
    for t, k in pairs(b.bag) do
        n = n + k
        local less = {}
        for t2, k2 in pairs(b.bag) do less[t2] = t2 == t and k2 - 1 or k2 end
        if #l.solution > 1 then
            local all, _, stopped = answers(b, less, 20000000, function() return true end, true)
            if stopped then return "V6: fewer pieces do" elseif not all then return "search cut off" end
        end
    end
end
-- ── Is it any good? ──────────────────────────────────────────────────────────

-- Things that lie as if somebody had put them there: in lines, the same on both sides, over all of the board
local function shape(b)
    local list, on = {}, {}
    local x1, x2, y1, y2 = 99, -9, 99, -9
    for y = 1, b.h do for x = 1, b.w do
        local c = b:at(x, y)
        if b.kind[c] ~= EMPTY then
            if not b.own[c] then list[#list + 1] = { x, y, b.kind[c], b.A[c] }; on[x .. "," .. y] = b.kind[c] end
            x1, x2, y1, y2 = min(x1, x), max(x2, x), min(y1, y), max(y2, y)
        end
    end end
    local best = 0
    for flip = 1, 3 do
        local n = 0
        for _, p in ipairs(list) do
            local x, y = flip ~= 2 and x1 + x2 - p[1] or p[1], flip ~= 1 and y1 + y2 - p[2] or p[2]
            if on[x .. "," .. y] == p[3] then n = n + 1 elseif on[x .. "," .. y] then n = n + 0.4 end
        end
        best = max(best, n / #list)
    end
    local lines = 0
    for i, p in ipairs(list) do for k = i + 1, #list do if p[1] == list[k][1] or p[2] == list[k][2] then lines = lines + 1 end end end
    return best + min(1, lines / #list) * 0.5, #list, { x1, x2, y1, y2 }
end

local function tidy(b)
    local _, n, box = shape(b)
    if n > 10 or box[2] - box[1] < b.w - 3 or box[4] - box[3] < b.h - 3 then return false end
    if math.abs(box[1] - 1 - (b.w - box[2])) > 1 or math.abs(box[3] - 1 - (b.h - box[4])) > 1 then return false end
    local seen, count = {}, 0
    for _, r in ipairs(b.rings) do
        seen[r.color] = true
        for d = 0, 3 do local k = b.kind[r.c + b.step[d]]; if k == LAMP or k == RING then return false end end
    end
    for _, c in ipairs(b.lamps) do
        seen[b.A[c]] = true
        for d = 0, 3 do if b.kind[c + b.step[d]] == LAMP then return false end end
        local k = b.kind[c + b.step[b.B[c]]]
        if k ~= EMPTY then return false end
    end
    for _, p in ipairs(ALIKE) do if seen[p[1]] and seen[p[2]] then return false end end
    for _ in pairs(seen) do count = count + 1 end
    return count <= 5
end

-- Does it do without this one? A Light may be there as a trap
local function idle(b)
    local loose
    for c = 0, b.size - 1 do
        local k = b.kind[c]
        if k ~= EMPTY and k ~= OUT and k ~= RING and (b.own[c] or k ~= STEEL) then
            local own = b.own[c]
            local p = PIECE[b:take(c)[4]]
            local still = b:won()
            b:put(c, p, own)
            if still then if k ~= LAMP or loose then return true end; loose = c end
        end
    end
    return false, loose
end

-- All there is to know about a board, or nil and why it is no good. b has our answer on it
local function judge(b, most)
    if not b:won(true) then return nil, "unsure" end
    if not tidy(b) then return nil, "untidy" end
    local start = before(b)
    local lost, loose = idle(b)
    if lost then return nil, "idle" end
    if not honest(b) then return nil, "bends" end
    local worth, _, _, _, list = ideas(b, start)
    if with(b, {}, function() return b:won() end) then return nil, "won" end
    if hair(b) then return nil, "hair" end
    if worth < 0.9 then return nil, "dull" end
    local n = size(b.bag)

    -- With fewer pieces, or in a duller way? Then something in its way, if it isn't in ours. Twice at most
    local function free(c)
        if not b:inside(c) or b.kind[c] ~= EMPTY then return false end
        for d = 0, 3 do if b:sum(c * 4 + d) > 0 then return false end end
        for d = 0, 3 do local k = b.kind[c + b.step[d]]; if k == LAMP then return false end end
        return true
    end
    local walls = {}
    local function block(a)
        if #walls == 2 then return false end
        b:won()
        local can = {}
        for _, q in ipairs(a) do if free(q[1]) then can[#can + 1] = q[1] end end
        if #can == 0 then
            local path = with(b, a, function()
                b:light(); local p = {}
                for i = 1, b.n do p[i] = floor(b.touched[i] / 4) end
                return p
            end)
            b:won()
            for _, c in ipairs(path) do if free(c) then can[#can + 1] = c end end
        end
        if #can == 0 then return false end
        table.sort(can)
        local c = can[rnd(#can)]
        b:put(c, PIECE["#"]); walls[#walls + 1] = c
        return true
    end
    local function dullness(a)
        return with(b, a, function() b:won(); if not honest(b) then return 0 end return (ideas(b, start)) end)
    end
    local all, near
    for _ = 1, 3 do
        local bad
        local kinds = {}
        for t in pairs(b.bag) do kinds[#kinds + 1] = t end
        table.sort(kinds)
        if n > 2 then
            for _, t in ipairs(kinds) do
                local less = {}
                for k, v in pairs(b.bag) do less[k] = v end
                less[t] = less[t] - 1
                local ok, _, stopped = answers(b, less, most, function(a) bad = a; return true end, true)
                if stopped then break elseif not ok then return nil, "large" end
            end
        end
        if not bad then
            local many = 0
            local stopped
            all, near, stopped = answers(b, b.bag, most, function(a)
                many = many + 1
                if #a < n or dullness(a) < min(0.9, worth) then bad = a; return true end
                return many > 60
            end)
            if not bad and stopped then return nil, "many" elseif not bad and not all then return nil, "large" end
        end
        if not bad then break end
        all = nil
        if not block(bad) then return nil, "easier" end
    end
    if not all then return nil, "easier" end
    if near > 0 then return nil, "hair" end
    -- Is each Block still needed?
    for _, c in ipairs(walls) do
        b:take(c)
        local few = answers(b, b.bag, most, function(a) return #a < n or dullness(a) < min(0.9, worth) end)
        if few and #few <= #all and #few > 0 then all = few else b:put(c, PIECE["#"]) end
    end
    if not tidy(b) then return nil, "untidy" end

    -- How many ideas, and what is the least one can get away with?
    local ways, kinds, least, sum = {}, 0, 99, 0
    for _, a in ipairs(all) do
        local w, _, name = with(b, a, function() b:won(); return ideas(b, start) end)
        if not ways[name] then ways[name], kinds = true, kinds + 1 end
        least, sum = min(least, w), sum + w
    end
    if kinds > 3 then return nil, "ways" end
    b:won()
    local plain
    worth, _, _, plain, list = ideas(b, start)
    local p, first = with(b, {}, function() return Player.rate(b, all) end)
    -- What looks good and is wrong: how much of what one wants to do first, and does a ring light up for it?
    local good, wrong, lure = 0, 0, 0
    for _, m in ipairs(first) do if m.gain > 0.15 then
        if m.right then good = good + m.w else wrong = wrong + m.w; if m.gain > 0.45 then lure = lure + 1 end end
    end end
    -- A Light nobody needs has to be a trap
    if loose then
        local count = 0
        with(b, {}, function()
            local lamp = PIECE[b:take(loose)[4]]
            for _, m in ipairs(Player.moves(b, b.bag)) do if m.gain > 0.45 then count = count + 1 end end
            b:put(loose, lamp)
        end)
        local withIt = 0
        for _, m in ipairs(first) do if m.gain > 0.45 then withIt = withIt + 1 end end
        if withIt <= count then return nil, "clutter" end
    end
    local kept = 0                                            -- rings that are lit as it comes and stay so on their own
    for i in pairs(start) do kept = kept + 1 end
    if kept > 0 then
        local _, found = ideas(b, start)
        if kept > 1 or not found.swap then return nil, "kept" end
    end
    b:won()
    return { bits = -math.log(p) / math.log(2), worth = worth, least = least, list = list, ways = kinds, answers = #all, plain = plain, all = all, first = first,
        top = first[1] and first[1].right or false, trap = wrong / max(1e-9, good + wrong), lure = lure, pull = good + wrong, shape = (shape(b)), n = n, loose = loose }
end

-- ── Making one ───────────────────────────────────────────────────────────────

-- What a player gets, and how often that is tried: what seldom works out more often
local BAGS = {}
for bag, n in ("MM 1 MMM 2 MMMM 4 MO 3 MMO 8 MMMO 8 OO 4 MOO 8 MMOO 6 OOO 3 MP 4 MMP 8 MMMP 6 OP 4 MOP 10 MMOP 8 OOP 4 PP 3 MPP 4 MB 6 MMB 8 OB 6 MOB 8 MMOB 4 BB 4 MBB 5 OBB 4 PB 5 MPB 6 OPB 3 " ..
    "#M 8 #MM 10 #O 8 #MO 10 #B 6 #MB 8 #P 5 #MP 6 #OO 4 #OP 4"):gmatch("(%S+) (%d+)") do for _ = 1, tonumber(n) do BAGS[#BAGS + 1] = bag end end
local SET = { "", "", "", "M", "M", "O", "O", "P", "B", "MM", "MO", "OP", "OB", "BB", "OO", "MB", "MP" }

local function pick(list) return list[rnd(#list)] end
local function colors()
    local n = pick({ 1, 2, 2, 2, 3, 3, 3, 4 })
    local out = {}
    local rich = rnd() < 0.3
    local few = rnd() < 0.35 and { pick({ "R", "G", "B" }), pick({ "R", "G", "B" }) }
    for i = 1, n do out[i] = few and pick(few) or rich and rnd() < 0.5 and pick({ "Y", "M", "C", "W", "W", "Y", "M" }) or pick({ "R", "G", "B" }) end
    return out
end

local function draw(only)
    local w, h = pick({ 5, 6, 6, 7, 7 }), pick({ 6, 7, 7, 8, 8, 9 })
    local b = Board.new(w, h)
    local lights = colors()
    for i, color in ipairs(lights) do
        for _ = 1, 20 do
            local x, y, d
            local other = i > 1 and rnd() < 0.5 and b.lamps[rnd(#b.lamps)]
            if other then
                x, y = b:xy(other); d = b.B[other]
                local how = rnd(3)
                if how ~= 2 then x = w + 1 - x; if d % 2 == 1 then d = 4 - d end end
                if how ~= 1 then y = h + 1 - y; if d % 2 == 0 then d = 2 - d end end
            else
                x, y, d = rnd(w), rnd(h), rnd(0, 3)
                if rnd() < 0.75 then if d == 0 then y = h - rnd(0, 1) elseif d == 2 then y = rnd(2) elseif d == 1 then x = rnd(2) else x = w - rnd(0, 1) end end
            end
            local room = d == 0 and y - 1 or d == 1 and w - x or d == 2 and h - y or x - 1
            local c = b:at(x, y)
            if room >= 3 and b.kind[c] == EMPTY then b:put(c, PIECE[color .. WAYS[d]]) break end
        end
    end
    local bag, set = only or pick(BAGS), pick(SET)
    local todo = {}
    for t in bag:gmatch(".") do todo[#todo + 1] = { t, true } end
    for t in set:gmatch(".") do todo[#todo + 1] = { t, false } end
    for i = #todo, 2, -1 do local k = rnd(i); todo[i], todo[k] = todo[k], todo[i] end
    for _, it in ipairs(todo) do
        b:light()
        local cells, lit = {}, {}
        for i = 1, b.n do
            local c = floor(b.touched[i] / 4)
            if b.kind[c] == EMPTY and b:inside(c) then
                if not lit[c] then lit[c] = {}; cells[#cells + 1] = c end
                table.insert(lit[c], (b.touched[i] % 4 + 2) % 4)
            end
        end
        if #cells == 0 then return end
        local c = pick(cells)
        for _ = 1, (it[1] == "O" or it[1] == "B") and 14 or it[1] == "M" and 4 or 0 do if #lit[c] < 2 then c = pick(cells) end end
        local p
        for _ = 1, 30 do
            p = pick(OPTIONS[KIND[it[1]]])
            local f = pick(lit[c])
            if it[1] == "M" or it[1] == "#" or it[1] == "O" and not has(p[2], f) and p.n < 4 or it[1] == "P" and p[2] == f or it[1] == "B" and (p[2] == f or p[3] == f) then break end
        end
        b:put(c, p, it[2])
        if it[2] then b.bag[it[1]] = (b.bag[it[1]] or 0) + 1 end
    end
    return b
end

-- Rings where beams would leave the board, not always at the very edge
local function ringed(b)
    if not b:light() then return end
    local ends = {}
    for i = 1, b.n do
        local at = b.touched[i]
        local c, d = floor(at / 4), at % 4
        if b:inside(c) and b.kind[c] == EMPTY and not b:inside(c + b.step[d]) then
            local line = {}
            while b.kind[c] == EMPTY and b:inside(c) do line[#line + 1] = c; c = c - b.step[d] end
            if #line >= 2 then
                local q = line[rnd(max(1, min(#line - 1, 3)))]
                local k = q * 4 + d
                local sum = b:sum(k)
                for _, name in ipairs(COLORS) do
                    local t = WANT[name]
                    if sum >= Goals.FAINT * SURE and (b.R[k] * t[1] + b.G[k] * t[2] + b.L[k] * t[3]) / sqrt((b.R[k] ^ 2 + b.G[k] ^ 2 + b.L[k] ^ 2) * (t[1] ^ 2 + t[2] ^ 2 + t[3] ^ 2)) >= (CLEAR[name] or 0.98) then
                        ends[#ends + 1] = { q, d, name, sum }
                    end
                end
            end
        end
    end
    local want = pick({ 1, 2, 2, 2, 3, 3, 3, 4 })
    if #ends == 0 then return end
    for i = #ends, 2, -1 do local k = rnd(i); ends[i], ends[k] = ends[k], ends[i] end
    for i = 1, min(want, #ends) do
        local e = ends[i]
        if b.kind[e[1]] ~= EMPTY then return end
        b:ring(e[1], e[2], e[3], b.bag.B and e[4] >= Goals.BRIGHT * SURE)
    end
    return b
end

-- Something like a board that is good: one to three things on it are other ones, or somewhere else. Most of the hard ones come from here
local function vary(text)
    local a = Board.read(text)
    local w, h = rnd(a.w, 7), rnd(a.h, 9)
    local b, dx, dy = Board.new(w, h), rnd(0, w - a.w), rnd(0, h - a.h)
    local rings = {}
    for y = 1, a.h do for x = 1, a.w do
        local c, q = a:at(x, y), b:at(x + dx, y + dy)
        if a.kind[c] == RING then local r = a.ringAt[c]; rings[#rings + 1] = { q, r.d, r.color, r.bright }
        elseif a.kind[c] ~= EMPTY and not (a.kind[c] == STEEL and not a.own[c] and rnd() < 0.7) then b:put(q, PIECE[a.name[c]], a.own[c]) end
    end end
    for _ = 1, pick({ 1, 1, 2, 2, 3 }) do
        local list = {}
        for c = 0, b.size - 1 do if b.kind[c] ~= EMPTY and b.kind[c] ~= OUT then list[#list + 1] = c end end
        if #list == 0 then return end
        local c, how = pick(list), rnd(6)
        if how == 1 then b:take(c)
        elseif how <= 3 then                                 -- a few squares further
            local own, was = b.own[c], b:take(c)
            local q, d = c, rnd(0, 3)
            for _ = 1, rnd(3) do q = q + b.step[d]; if b.kind[q] == OUT then return end end
            if not b:inside(q) or b.kind[q] ~= EMPTY then return end
            b:put(q, PIECE[was[4]], own)
        elseif how == 4 then                                 -- another way round, or another color
            local own, k, was = b.own[c], b.kind[c], b:take(c)
            b:put(c, k == LAMP and PIECE[pick({ "R", "G", "B", "R", "G", "B", "Y", "M", "C", "W" }) .. WAYS[rnd() < 0.7 and was[3] or rnd(0, 3)]] or pick(OPTIONS[k]), own)
        else                                                 -- one more
            if not b:light() or b.n == 0 then return end
            local q
            for _ = 1, 12 do
                local at = b.touched[rnd(b.n)]
                q = floor(at / 4)
                local beams = 0
                for d = 0, 3 do if b:sum(q * 4 + d) > 0 then beams = beams + 1 end end
                if b:inside(q) and b.kind[q] == EMPTY and (beams > 1 or rnd() < 0.4) then break end
                q = nil
            end
            if not q then return end
            local t = pick({ "M", "M", "M", "O", "O", "O", "P", "B", "#" })
            b:put(q, pick(OPTIONS[KIND[t]]), rnd() < 0.65)
        end
    end
    local n = 0
    for _, c in ipairs(b:mine()) do local t = TYPE[b.kind[c]]; b.bag[t] = (b.bag[t] or 0) + 1; n = n + 1 end
    if n < 2 or n > 5 then return end
    if rnd() < 0.4 then
        for _, r in ipairs(rings) do if b.kind[r[1]] ~= EMPTY then return end; b:ring(r[1], r[2], r[3], r[4]) end
        return b
    end
    return ringed(b)
end

-- Only as large as it has to be, with a square of air around it where there is room, so everything is in the middle
local function crop(b)
    local x1, x2, y1, y2 = 99, 0, 99, 0
    for y = 1, b.h do for x = 1, b.w do if b.kind[b:at(x, y)] ~= EMPTY then x1, x2, y1, y2 = min(x1, x), max(x2, x), min(y1, y), max(y2, y) end end end
    local w, h = x2 - x1 + 1, y2 - y1 + 1
    if w < 4 or h < 4 then return end
    local ax, ay = w <= 5 and 1 or 0, h <= 7 and 1 or 0
    local out = Board.new(w + 2 * ax, h + 2 * ay)
    for y = y1, y2 do for x = x1, x2 do
        local c, q = b:at(x, y), out:at(x - x1 + 1 + ax, y - y1 + 1 + ay)
        if b.kind[c] == RING then local r = b.ringAt[c]; out:ring(q, r.d, r.color, r.bright)
        elseif b.kind[c] ~= EMPTY then out:put(q, PIECE[b.name[c]], b.own[c]) end
    end end
    out.bag = b.bag
    return out
end

-- ── The same again ───────────────────────────────────────────────────────────

local SWAPS = { { 1, 2, 3 }, { 1, 3, 2 }, { 2, 1, 3 }, { 2, 3, 1 }, { 3, 1, 2 }, { 3, 2, 1 } }
local function recolor(name, swap)
    local v, t = WANT[name], {}
    for i = 1, 3 do t[swap[i]] = v[i] end
    for _, c in ipairs(COLORS) do if WANT[c][1] == t[1] and WANT[c][2] == t[2] and WANT[c][3] == t[3] then return c end end
    return "x" .. t[1] .. t[2] .. t[3]
end
-- The first of all the ways to write a board that are truly the same one. A Prism sends its colors round one way only: seen in a mirror, red and
-- blue have to change places too
local function canon(text)
    local b = Board.read(text)
    local prism = text:find("%%") ~= nil
    local best
    for fx = 0, 1 do for fy = 0, 1 do for s, swap in ipairs(SWAPS) do
        local odd = fx + fy == 1
        if not prism or s == (odd and 6 or 1) then
            local function turn(d) if d % 2 == 1 then return fx == 1 and 4 - d or d end return fy == 1 and 2 - d or d end
            local out = {}
            for y = 1, b.h do for x = 1, b.w do
                local c = b:at(fx == 1 and b.w + 1 - x or x, fy == 1 and b.h + 1 - y or y)
                local k, a, s2 = b.kind[c], b.A[c], "."
                if k == RING then local r = b.ringAt[c]; s2 = "*" .. recolor(r.color, swap) .. turn(r.d) .. (r.bright and "!" or "")
                elseif k ~= EMPTY and not b.own[c] then
                    if k == LAMP then s2 = recolor(a, swap) .. turn(b.B[c])
                    elseif k == MIRROR then s2 = "m" .. (odd and 1 - a or a)
                    elseif k == ORB then local m = 0; for f = 0, 3 do if has(a, f) then m = m + 2 ^ turn(f) end end; s2 = "o" .. m
                    elseif k == PRISM then s2 = "p" .. turn(a)
                    elseif k == BOOST then s2 = "b" .. turn(a) .. turn(b.B[c])
                    else s2 = "#" end
                end
                out[#out + 1] = s2
            end out[#out + 1] = "|" end
            local id = table.concat(out, " ")
            if not best or id < best then best = id end
        end
    end end end
    local bag = {}
    for t, n in pairs(b.bag) do bag[#bag + 1] = t .. n end
    table.sort(bag)
    return best .. table.concat(bag)
end

-- ── What it can do ───────────────────────────────────────────────────────────

local function bagName(b)
    local s = ""
    for _, t in ipairs({ "M", "O", "P", "B", "#" }) do s = s .. t:rep(b.bag[t] or 0) end
    return s
end

local function line(b, j)
    return table.concat({ ("%.2f"):format(j.bits), ("%.1f"):format(j.worth), ("%.1f"):format(j.least), j.ways, j.answers, j.top and 1 or 0, ("%.2f"):format(j.trap), j.lure, ("%.2f"):format(j.pull),
        ("%.2f"):format(j.shape), bagName(b), table.concat(j.list, ","), j.plain, b:text() }, "\t")
end

-- ── Choosing ─────────────────────────────────────────────────────────────────

-- What is left of an answer without its Mirrors, whoever put the pieces there: O(L,P(O(L,L))) is one idea, wherever its rings are
local function core(plain)
    local out, seen = {}, {}
    for ring in plain:upper():gmatch("%S+") do
        ring = ring:gsub("^%d+", ""):gsub("L%d", "L")
        for _ = 1, 9 do ring = ring:gsub("M(%b())", function(s) return s:sub(2, -2) end) end
        if ring ~= "L" and not seen[ring] then seen[ring] = true; out[#out + 1] = ring end
    end
    table.sort(out, function(p, q) if #p ~= #q then return #p > #q end return p < q end)
    -- one that is a part of another one says nothing new
    local list = {}
    for _, s in ipairs(out) do
        local new = true
        for _, o in ipairs(list) do if o:find(s, 1, true) then new = false end end
        if new then list[#list + 1] = s end
    end
    return table.concat(list, " ")
end

-- How much of one board lies in another one, whichever way it is turned, whatever the colors are and whoever puts the pieces there
local function views(text)
    local b, out = Board.read(text), {}
    for t = 0, 1 do for fx = 0, 1 do for fy = 0, 1 do
        local list, total = { at = {} }, 0
        for y = 1, b.h do for x = 1, b.w do
            local c = b:at(x, y)
            local k, a = b.kind[c], b.A[c]
            if k ~= EMPTY then
                local function turn(d)
                    if t == 1 then d = SLASH[d] end
                    if d % 2 == 1 then return fx == 1 and 4 - d or d end
                    return fy == 1 and 2 - d or d
                end
                local X, Y = t == 1 and y or x, t == 1 and x or y
                X, Y = fx == 1 and 20 - X or X, fy == 1 and 20 - Y or Y
                local code, inner = 0, k ~= LAMP and k ~= RING
                if k == MIRROR then code = (fx + fy) % 2 == 1 and 1 - a or a
                elseif k == ORB then for f = 0, 3 do if has(a, f) then code = code + 2 ^ turn(f) end end
                elseif k == PRISM then code = turn(a)
                elseif k == BOOST then code = turn(a) * 4 + turn(b.B[c])
                elseif k == LAMP then code = turn(b.B[c])
                elseif k == RING then code = turn(b.ringAt[c].d) end
                local p = { X, Y, k * 16 + code, inner and 2 or 1 }
                list[#list + 1] = p; list.at[Y * 64 + X] = p[3]
                total = total + p[4]
            end
        end end
        list.total = total
        out[#out + 1] = list
    end end end
    return out
end
local function alike(p, q)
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
                best = max(best, sum / min(view.total, one.total))
            end
        end end end end
    end
    return best
end

-- a[6]: only these bags, as in MMO,MOP. Or files of boards to start from: then every other one is something like one of those that are at
-- least that hard, and so is what comes of them. No more than a few of each idea, or all would end up the same
local function make(a)
    local seed, tries, file = tonumber(a[3]), tonumber(a[4]), a[5]
    math.randomseed(seed); for _ = 1, 10 do rnd() end
    local out = file and assert(io.open(file, "wb")) or io.stdout
    local why, seen, made, bags = {}, {}, 0, nil
    local parents, like = {}, {}
    local function no(what) why[what] = (why[what] or 0) + 1 end
    local function parent(bits, plain, text, first)
        local id = core(plain); if id == "" then id = plain end
        if bits < 1.5 or (like[id] or 0) >= (first and 4 or 7) then return end
        like[id] = (like[id] or 0) + 1
        parents[#parents + 1] = text
    end
    for i = 6, #a do
        local f = io.open(a[i])
        if f then
            for row in f:lines() do
                local bits, plain, text = row:match("^([%d%.]+)\t.*\t([^\t]+)\t([^\t]+)$")
                if bits then parent(tonumber(bits), plain, text, true); seen[canon(text)] = true end
            end
            f:close()
        else bags = {}; for bag in a[i]:gmatch("[^,]+") do bags[#bags + 1] = bag end end
    end
    for _ = 1, tries do
        local b
        if #parents > 0 then b = vary(pick(parents)) else b = draw(bags and pick(bags)); b = b and ringed(b) end
        b = b and #b.rings > 0 and crop(b)
        if not b then no("nothing")
        else
            local j, what = judge(b)
            if not j then no(what)
            elseif j.bits < 0.6 then no("trivial")
            else
                local text = b:text()
                local id = canon(text)
                if seen[id] then no("twice")
                else
                    seen[id] = true
                    local wrong = check(text)
                    if wrong then no("wrong(" .. wrong:gsub("%s", "_") .. ")")
                    else
                        made = made + 1
                        out:write(line(b, j), "\n"); out:flush()
                        if #parents > 0 then parent(j.bits, j.plain, text) end
                    end
                end
            end
        end
    end
    local list = {}
    for k, n in pairs(why) do list[#list + 1] = k .. " " .. n end
    table.sort(list)
    out:write("# seed ", seed, " tries ", tries, " kept ", made, " ", table.concat(list, " "), "\n")
    if file then out:close() end
end
local NAMES3 = { "easy", "medium", "hard" }
local MOST, SAME = 200, 0.6                                  -- how many of each, and from when on two boards are the same one
-- How hard, in bits. What lies between two of them is neither, and stays out
local function difficulty(e)
    if e.bits >= 0.8 and e.bits < 3 and e.n <= 4 then return "easy" end
    if e.bits >= 4 and e.bits < 7.5 and not e.top and e.lure > 0 and e.trap >= 0.4 then return "medium" end
    if e.bits >= 8.5 and e.bits < 20 and e.lure > 0 and e.trap >= 0.4 and e.least >= 1.8 then return "hard" end
end
-- Rings that share neither a Light nor a piece are two puzzles on one board. How many are there?
local function parts(b)
    b:won()
    local _, _, name = ideas(b)
    local groups, rings = {}, 0
    for ring in name:gmatch("[^;]+") do if ring ~= "#" then
        rings = rings + 1
        local mine, rest = {}, {}
        for id in ring:gmatch("%a%d+") do mine[id] = true end
        for _, g in ipairs(groups) do
            local same = false
            for id in pairs(mine) do same = same or g[id] end
            if same then for id in pairs(g) do mine[id] = true end else rest[#rest + 1] = g end
        end
        rest[#rest + 1] = mine
        groups = rest
    end end
    return #groups
end
-- Which ones are the best: what there is to find, how it lies there, and how well it leads astray. Not many things, and nothing beside the point
local function value(e, d)
    local rings, things, walls = 0, 0, 0
    for token in e.text:gmatch("[^%s|]+") do if token ~= "." and token:sub(1, 1) ~= "?" then
        things = things + 1
        if token:sub(1, 1) == "*" then rings = rings + 1 elseif token == "#" then walls = walls + 1 end
    end end
    local v = min(e.least, d == "easy" and 1.8 or 3.5) + 0.8 * e.shape + (d == "easy" and 0.6 or 1) * e.trap
    v = v - 0.4 * (e.ways - 1) - 0.15 * max(0, things - 5) - 0.2 * walls - 0.02 * min(20, e.answers) - 0.7 * (parts(Board.read(e.text)) - 1)
    if rings == 1 then v = v - 0.5 end
    return v - 0.25 * max(0, e.n - (d == "easy" and 3 or 4))
end
local function pickBoards(a)
    local pool, seen, read = { easy = {}, medium = {}, hard = {} }, {}, 0
    local files = {}
    for i = 3, #a do files[#files + 1] = a[i] end
    for _, file in ipairs(files) do for row in io.lines(file) do if row:sub(1, 1) ~= "#" then
        read = read + 1
        local f = {}
        for s in (row .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = s end
        local e = { bits = tonumber(f[1]), worth = tonumber(f[2]), least = tonumber(f[3]), ways = tonumber(f[4]), answers = tonumber(f[5]), top = f[6] == "1", trap = tonumber(f[7]), lure = tonumber(f[8]),
            shape = tonumber(f[10]), bag = f[11], list = f[12], plain = f[13], text = f[14], n = #f[11] }
        local d = difficulty(e)
        if d then e.v, e.core = value(e, d), core(e.plain); table.insert(pool[d], e) end
    end end end
    local out, uses, all = {}, {}, {}
    for _, d in ipairs({ "hard", "medium", "easy" }) do
        local list = pool[d]
        table.sort(list, function(p, q) if p.v ~= q.v then return p.v > q.v end return p.text < q.text end)
        local taken, bags, lists, cores = {}, {}, {}, {}
        -- The best that isn't too much like those that are there already: the same pieces, the same ideas, and least of all the same way of the light
        while #taken < MOST do
            local best, at
            for i, e in ipairs(list) do if not e.gone then
                if best and e.v <= best then break end
                local v = e.v - 0.8 * (uses[e.plain] or 0) - 4 * (bags[e.bag] or 0) / (#taken + 8) - 3 * (lists[e.list] or 0) / (#taken + 8) - (e.core ~= "" and 0.5 * (cores[e.core] or 0) or 0)
                if (uses[e.plain] or 0) >= 3 or e.core ~= "" and (cores[e.core] or 0) >= (d == "hard" and 4 or 6) then e.gone = true elseif not best or v > best then best, at = v, i end
            end end
            if not at then break end
            local e = list[at]
            e.gone = true
            local id = canon(e.text)
            if not seen[id] then
                seen[id] = true
                local mine, new = views(e.text), true
                for _, o in ipairs(all) do if new and alike(mine, o) >= SAME then new = false end end
                if new then
                    all[#all + 1] = mine
                    taken[#taken + 1] = e
                    uses[e.plain], bags[e.bag], lists[e.list], cores[e.core] = (uses[e.plain] or 0) + 1, (bags[e.bag] or 0) + 1, (lists[e.list] or 0) + 1, (cores[e.core] or 0) + 1
                end
            end
        end        out[d] = taken
        local names = {}
        for bag, n in pairs(bags) do names[#names + 1] = ("%s %d"):format(bag, n) end
        table.sort(names, function(p, q) return tonumber(p:match("%d+$")) > tonumber(q:match("%d+$")) or p:match("%d+$") == q:match("%d+$") and p < q end)
        print(("%-6s %5d to choose from, %3d chosen: %s"):format(d, #list, #taken, table.concat(names, ", ")))
    end
    local f = assert(io.open("game/endless_data.lua", "wb"))
    f:write("-- Made by tools/lab/endless.lua: luajit tools/lab/main.lua endless pick <files>, see there. Don't change it by hand.\n",
        "-- Every entry is a map as in level_book.lua, with our answer in it. Its rows end with |, so before Levels.read: map:gsub(\"|\", \"\\n\")\n",
        "-- The first ones of each are the best.\nreturn {\n")
    for _, d in ipairs(NAMES3) do
        f:write(d, " = {\n")
        for _, e in ipairs(out[d]) do f:write(("%q,\n"):format(e.text)) end
        f:write("},\n")
    end
    f:write("}\n"); f:close()
end

local function picture(b)
    return "  " .. b:text(false, "\n  "):gsub("(%S+) ?", function(t) return t .. (" "):rep(6 - #t) end)
end
local function report(b, title)
    print(title .. "  " .. bagName(b))
    print(picture(b))
    local j, why = judge(b, 3000000)
    if not j then print("  no good: " .. why) return end
    print(("  %.1f bits, worth %.1f (weakest answer %.1f): %s; %d ideas in %d answers; %d%% of what looks good is wrong, first of all %s; shape %.2f"):format(
        j.bits, j.worth, j.least, table.concat(j.list, " "), j.ways, j.answers, j.trap * 100, j.top and "right" or "WRONG", j.shape))
    print("  " .. j.plain)
    for i = 1, min(5, #j.first) do
        local m = j.first[i]; local x, y = b:xy(m.c)
        print(("    first %d: %d,%d %-4s %3d%%  looks %.2f better  %s"):format(i, x, y, m.p[4], m.w * 100, m.gain, m.right and "" or "wrong"))
    end
end

return setmetatable({ Board = Board, Player = Player, judge = judge, ideas = ideas, canon = canon }, { __call = function(_, a)
    if a[2] == "make" then make(a)
    elseif a[2] == "pick" then pickBoards(a)
    elseif a[2] == "show" then
        local text = assert(require("game.endless_data")[a[3]][tonumber(a[4])], "there is none")
        report(Board.read(text), a[3] .. " " .. a[4])
    elseif a[2] == "check" then
        local part, of, bad, n, seen = tonumber(a[4] or 1), tonumber(a[5] or 1), 0, 0, {}
        for _, d in ipairs(NAMES3) do
            for i, text in ipairs(require("game.endless_data")[d]) do
                local id = canon(text)
                if seen[id] then bad = bad + 1; print(d, i, "the same as " .. seen[id]) end
                seen[id] = d .. " " .. i
                if (not a[3] or a[3] == d or a[3] == "all") and i % of == part % of then
                    n = n + 1
                    local why = check(text)
                    if why then bad = bad + 1; print(d, i, why) end
                end
            end
        end
        print(("%d boards checked, %d wrong"):format(n, bad))
    elseif a[2] == "rate" then                               -- how hard are ours, by the same measure?
        for i, lv in ipairs(Levels.LIST) do if (lv.id == a[3] or a[3] == "all") and not Levels.read(lv).lift and not Levels.flashes(lv) then
            pcall(function()
                local b = Board.read(lv.map)
                for _, r in ipairs(b.rings) do if r.bright then r.need = lv.bright or r.need end end
                b.lv = lv
                local all = answers(b, b.bag, 1500000)
                if not all then return print(i, lv.id, "large") end
                local p, first = with(b, {}, function() return Player.rate(b, all) end)
                local start = before(b); b:won()
                local worth, _, _, _, list = ideas(b, start)
                print(("%2d %-10s %-6s %5.1f bits  first %-5s %3d%%  %3d answers  worth %.1f %s"):format(i, lv.id, bagName(b), -math.log(p) / math.log(2), first[1].right and "right" or "WRONG", first[1].w * 100, #all, worth, table.concat(list, " ")))
            end)
        end end
    end
end })

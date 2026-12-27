-- What the game shows instead of saying it.
--
-- A snippet is a tiny machine that plays one idea in a loop: how things are, a fingertip that does
-- one thing about it, and what the light does then. The pieces, the light and the glass are the
-- real ones, stepped by the real solver, so nothing in it can be untrue. It never is the player's
-- level: other colors, another shape. Where the idea applies is for the player to find out.
--
-- The maps are written like those of the levels, see level_book.lua. A piece with a ? is one that
-- the finger brings. acts, one after the other:
--   put x,y          brings the ? piece of that square
--   take x,y         carries a piece away
--   move x,y x,y     from one square to another
--   tap x,y F piece  touches the side F of a piece, which then is like this
--   flip x,y piece   drags the bolt of a Boost across
-- warm: seconds the machine has run before it is shown. hold: seconds to look at it after an act.

local Grid   = require "game.grid"
local Levels = require "game.level_book"
local Mini   = require "game.miniature"
local Pieces = require "game.pieces"
local Solver = require "game.solver"
local Goals  = require "game.goals"
local Style  = require "game.style"
local Layout = require "game.layout"
local TurnArrow = require "game.turn_arrow"
local W      = require "game.widgets"

local Snippets = {}

-- Until the pictures are tried out: false shows the words as before
Snippets.on = false

Snippets.LIST = {

-- A mirror turns light, into the open side of a ring
bend = { acts = { "put 3,1" }, map = [[
    .    .    ?/   .    .    .    B<
    .    .    .    .    .    .    .
    .    .    *Bv  .    .    .    .   ]] },

-- One beam goes right through another, and both arrive
cross = { acts = { "put 5,3" }, map = [[
    .    .    .    .    *R^  .    .    .
    G>   .    .    .    .    .    .    *G>
    R>   .    .    .    ?/   .    .    .   ]] },

-- Light can be led around things, and come back from the other side
round = { acts = { "put 3,3" }, map = [[
    .    .    /    .    .    .    \    .
    .    .    .    #    .    .    .    .
    R>   .    ?/   #    *R<  .    /    .   ]] },

-- Each arrives at the other's ring. One mirror where they cross turns both, one on each side
swap = { acts = { "put 5,2" }, map = [[
    .    .    .    .    *G^  .    .    .
    .    G>   .    .    ?/   .    .    *R>
    .    .    .    .    R^   .    .    .   ]] },

-- An Orb can let light out on as many sides as it is told to
share = { acts = { "tap 4,2 S @ES", "tap 4,2 N @NES" }, hold = 0.9, map = [[
    .    .    .    *B^  .    .    .
    B>   .    .    @E   .    .    *B>
    .    .    .    *Bv  .    .    .   ]] },

-- Beams that cross stay what they are; in an Orb they become one
mix = { acts = { "put 5,2" }, map = [[
    .    .    .    .    Rv   .    .    .
    *M<  .    .    .    ?@W  .    .    B<
    .    .    .    .    .    .    .    .   ]] },

-- Two make yellow, the third makes it white
white = { acts = { "put 4,3" }, map = [[
    .    .    .    Rv   .    .    .
    *W<  .    .    @W   G<   .    .
    .    .    .    ?B^  .    .    .   ]] },

-- One mix, two ways out of it
twice = { acts = { "tap 4,2 N @NW" }, map = [[
    .    .    .    *C^  .    .    .
    *C<  .    .    @W   .    .    G<
    .    .    .    B^   .    .    .   ]] },

-- Too much in the mix: one color is kept out
without = { acts = { "put 6,2" }, map = [[
    .    .    .    .    Rv   .    .    .
    *M<  .    .    .    @W   ?#   G<   .
    .    .    .    .    B^   .    .    .   ]] },

-- What has further to go is weaker when it gets there: nearer to one, or halfway
between = { acts = { "move 7,2 5,2", "move 5,2 7,2" }, map = [[
    .    .    .    .    *Y^  .    *O^  .    .
    G>   .    .    .    .    .    @N   .    R<   ]] },

-- A part of it goes to its own ring, the rest still goes on into a mix
pass = { acts = { "put 2,2" }, map = [[
    .    *B^  .    .    .    .    .    .    .
    B>   ?@NE .    @S   .    .    .    .    R<
    .    .    .    *Mv  .    .    .    .    .   ]] },

-- A Prism takes light apart
split = { acts = { "put 4,2" }, map = [[
    .    .    .    *B^  .    .    .    Rv   .
    *G<  .    .    ?%E  .    .    .    @W   G<
    .    .    .    *Rv  .    .    .    B^   .   ]] },

-- What comes out of it has to go in first: two join in one beam and part again
join = { acts = { "put 3,3" }, map = [[
    .    .    .    .    .    .    .    .
    G>   .    @E   .    .    %W   .    *G>
    .    .    ?B^  .    .    *Bv  .    .   ]] },

-- One color leaves a mix, and what is left of it meets another one
trade = { acts = { "put 4,2" }, map = [[
    .    Rv   .    *R^  .    .    .    .    .
    G>   @E   .    ?%W  .    @S   .    .    B<
    .    .    .    .    .    *Cv  .    .    .   ]] },

-- Taken apart, and two of the three put together again
together = { acts = { "put 4,3" }, map = [[
    .    Rv   .    .    .    .    .    .    .
    G>   @E   .    %W   .    .    @E   .    *C>
    .    B^   .    ?\   .    .    /    .    .   ]] },

-- Light on the bolt fills the glass, and the beam through it gets stronger
boost = { acts = { "put 4,3" }, hold = 2, map = [[
    .    .    .    .    .    .    .
    *B<! .    .    +ES  .    .    B<
    .    .    .    ?B^  .    .    .   ]] },

-- The bolt goes to where the light is
bolt = { acts = { "flip 4,2 +EN" }, hold = 2, map = [[
    .    .    .    Rv   .    .    .
    *R<! .    .    +ES  .    .    R<
    .    .    .    .    .    .    .   ]] },

-- Another color in the glass holds the beam back. Without it, the beam washes it clear
wash = { acts = { "take 4,1" }, warm = 4, hold = 2.4, map = [[
    G>   .    .    \    .    .    .
    B>   .    .    +WNG .    .    *B>   ]] },

-- What is on the bolt is what gets through
through = { acts = { "put 6,1" }, warm = 4, hold = 2, map = [[
    .    Rv   .    R>   @S   ?G<  .    .
    G>   @E   .    .    +WNR .    .    *Y>
    .    B^   .    .    .    .    .    .   ]] },

-- A part of the beam goes ahead and makes the rest stronger
itself = { bright = 0.7, acts = { "put 3,3" }, hold = 2, map = [[
    .    .    .    .    .    .    .    .
    *G<! .    +ES  .    .    @SW  .    G<
    .    .    ?\   .    .    /    .    .   ]] },

-- Stronger, and stronger again
row = { bright = 3, acts = { "put 5,2" }, warm = 4, hold = 2, map = [[
    .    .    .    .    .    .    .    .
    B>   .    +WS  .    ?+WS .    .    *B>!
    .    .    B^   .    B^   .    .    .   ]] },

-- What holds the beam back is held back itself
chain = { acts = { "put 3,2" }, warm = 4, hold = 3, map = [[
    G>   .    +WS  .    \    .    .    .
    .    .    ?R^  .    .    .    .    .
    B>   .    .    .    +WNG .    .    *B>   ]] },

-- It takes only a moment to turn it over, and it stays that way
memory = { acts = { "put 6,2", "take 6,2" }, warm = 4, hold = 1.9, map = [[
    R>   .    +WSG .    @ES  .    *R>
    *G<  .    @NW  .    +EN  ?#   G<   ]] },

-- Each one holds the next one back, all the way round: they take turns
circle = { acts = { "put 6,4" }, warm = 6, hold = 8, map = [[
    .    .    Rv   .    *B^~ .    .    .
    .    .    +NE  .    @NW  +ES  .    B<
    .    *R<~ @SW  *G^~ .    .    .    .
    G>   .    +WN  @NE  .    ?/   .    .   ]] },

-- The nearer, the stronger
nearer = { bright = 1, acts = { "move 1,1 5,1" }, map = [[
    B>   .    .    .    .    .    *B>!   ]] },
}

for name, def in pairs(Snippets.LIST) do def.id = name end

-- Which one belongs to which level. back: the way to its rings on the player's own board instead
Snippets.OF = {
    first = "bend", turns = "back", sides = "swap", crossing = "cross", wall = "round",
    shared = "swap", detour = "back", corner = "round", three = "swap", tangle = "swap",
    share = "share", mix = "mix", threeways = "share", white = "white", twice = "twice",
    keepout = "without", middle = "between", passon = "pass", common = "pass", crossroads = "swap",
    rainbow = "split", pair = "join", recipe = "twice", sieve = "back", order = "join",
    yourlight = "white", orange = "between", nogreen = "trade", twomix = "twice", takeout = "together",
    brighter = "boost", below = "bolt", wash = "wash", twocolors = "through", itself = "itself",
    strongred = "bolt", cyan = "through", tight = "itself", evenmore = "row", letblue = "chain",
    memory = "memory", heartbeat = "circle", stuck = "wash", round = "circle", faster = "nearer",
    five = "circle", loud = "boost", onebeam = "join", wake = "memory", yours = "circle",
}

local function smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

-- ── A fingertip ──────────────────────────────────────────────────────────────

-- It is not a disc, because everything round here is a ring or a light: the end of a finger that
-- comes in from below, solid at its tip and gone where the hand would be. (x, y) is what it touches.
local WIDE, LONG, LEAN = 12, 58, math.rad(-28)
local SKIN = { 0.46, 0.50, 0.60 }
local tipFill, tipLine
local function buildTip()
    if tipFill ~= nil then return end
    tipFill, tipLine = false, false
    if not love.graphics.newMesh then return end
    local outline = {}
    local function add(x, y) outline[#outline + 1] = { x, y } end
    for i = 8, 0, -1 do add(-WIDE - 1.5 * i / 8, (LONG - 0) * i / 8) end
    for i = 1, 23 do
        local a = math.pi + math.pi * i / 24
        add(math.cos(a) * WIDE, math.sin(a) * WIDE * 1.2)
    end
    for i = 0, 8 do add(WIDE + 1.5 * i / 8, LONG * i / 8) end
    local function fade(y) return 1 - smooth((y - LONG * 0.2) / (LONG * 0.8)) end
    local fill = {}
    for i = 1, math.floor(#outline / 2) do
        for _, p in ipairs({ outline[i], outline[#outline + 1 - i] }) do fill[#fill + 1] = { p[1], p[2], 0, 0, 1, 1, 1, fade(p[2]) } end
    end
    tipFill = love.graphics.newMesh(fill, "strip", "static")
    local line = {}
    for i, p in ipairs(outline) do
        local a, b = outline[math.max(1, i - 1)], outline[math.min(#outline, i + 1)]
        local dx, dy = b[1] - a[1], b[2] - a[2]
        local l = math.sqrt(dx * dx + dy * dy)
        local nx, ny = -dy / l, dx / l
        for _, w in ipairs({ -1, 1 }) do line[#line + 1] = { p[1] + nx * w, p[2] + ny * w, 0, 0, 1, 1, 1, fade(p[2]) } end
    end
    tipLine = love.graphics.newMesh(line, "strip", "static")
end

-- down: 0 above the glass, 1 on it. a: how visible
function Snippets.finger(x, y, down, a)
    if a <= 0 then return end
    buildTip()
    local up = 1 - down
    love.graphics.push()
    love.graphics.translate(x + 5 * up, y + 9 * up)
    love.graphics.rotate(LEAN)
    love.graphics.scale(1 + 0.12 * up)
    if tipFill then
        Style.color(SKIN, (0.62 + 0.20 * down) * a)
        love.graphics.draw(tipFill)
        Style.color(Style.glyph, 0.95 * a)
        love.graphics.draw(tipLine)
    end
    love.graphics.pop()
end

-- ── Playing ──────────────────────────────────────────────────────────────────

local STEP = 1 / 30
local AROUND = 6                                  -- empty squares around each, where light runs on
local FIRST, HOLD, LAST, FADE = 1.0, 1.1, 0.5, 0.18     -- seconds before the first act, after each, more after the last
local COME, REST, GO = 0.55, 0.12, 0.20                 -- a hand brings something, stays a moment, and is gone
Snippets.COME = COME

local function piece(token) return Levels.pieces("1,1 " .. token)[1] end

local read = {}
local function acts(def)
    if read[def] then return read[def] end
    local out, t = {}, FIRST
    for i, text in ipairs(def.acts) do
        local kind, x, y, rest = text:match("^(%a+) (%d+),(%d+) ?(.*)$")
        local act = { kind = kind, x = tonumber(x), y = tonumber(y), t = t }
        if kind == "put" then
            for _, p in ipairs(Levels.read(def).solution) do if p.x == act.x and p.y == act.y then act.piece = p end end
        elseif kind == "move" then
            local x2, y2 = rest:match("^(%d+),(%d+)$")
            act.x2, act.y2 = tonumber(x2), tonumber(y2)
        elseif kind == "tap" then
            local side, token = rest:match("^(%u) (%S+)$")
            act.side, act.config = side, piece(token).config
        elseif kind == "flip" then act.config = piece(rest).config end
        act.done = t + COME                       -- when the board changes
        t = act.done + (def.hold or HOLD)
        out[i] = act
    end
    out.length = t + LAST
    read[def] = out
    return out
end

local Player = {}
Player.__index = Player

local function compile(self)
    local layout = self.mini.grid:toLayout()
    layout.gridW, layout.gridH = layout.gridW + AROUND, layout.gridH + AROUND        -- how many, not up to where
    self.machine = Solver.compile(layout)
    self.mini.beams = self.machine.beams
end

function Snippets.new(name)
    local self = setmetatable({ name = name, def = Snippets.LIST[name] }, Player)
    self.acts = acts(self.def)
    self:rewind()
    self.loops = 0
    return self
end

function Player:rewind()
    local grid, old = Grid.new(), self.mini
    Levels.lay(self.def, grid)
    local w, h = grid.gridW, grid.gridH
    grid.minX, grid.minY, grid.gridW, grid.gridH = 1 - AROUND, 1 - AROUND, w + AROUND, h + AROUND
    self.goals = Goals.new(grid.holes)
    self.mini = Mini.new(grid, nil, self.goals)
    self.mini.w, self.mini.h = w, h
    self.mini.time = old and old.time or 0          -- light never starts over
    self.t, self.owed, self.next = 0, 0, 1
    compile(self)
    for _ = 1, (self.def.warm or 0) / STEP do self.machine:step(STEP) end
    self.loops = (self.loops or 0) + 1
end

local function change(self, act)
    local grid = self.mini.grid
    if act.kind == "put" then grid:place(act.x, act.y, { type = act.piece.type, config = act.piece.config })
    elseif act.kind == "take" then grid:remove(act.x, act.y)
    elseif act.kind == "move" then
        local cell = grid:get(act.x, act.y)
        grid:remove(act.x, act.y)
        grid:place(act.x2, act.y2, cell)
    else grid:get(act.x, act.y).config = act.config end
    compile(self)
end

function Player:update(dt)
    self.t = self.t + dt
    self.mini.time = self.mini.time + dt
    local act = self.acts[self.next]
    if act and self.t >= act.done then
        change(self, act)
        self.next = self.next + 1
    end
    self.owed = self.owed + dt
    while self.owed >= STEP do
        self.owed = self.owed - STEP
        self.machine:step(STEP)
        self.goals:update(self.mini.beams, STEP, false)
    end
    if self.t >= self.acts.length then self:rewind() end
end

local SIDE = { N = { 0, -1 }, E = { 1, 0 }, S = { 0, 1 }, W = { -1, 0 } }
local GRASP = 0.30                                -- how far below the middle of a piece the finger holds it, in cells

local drawEdge

-- What the hand is doing now: the piece it holds and where, and the finger
local function drawHand(self, cs, at)
    for _, act in ipairs(self.acts) do
        local t = self.t - act.t
        if t >= 0 and t < COME + REST + GO then
            local x, y = at(act.x, act.y)
            local a = math.min(1, t / 0.15) * math.min(1, (COME + REST + GO - t) / GO)
            local before = self.t < act.done
            if act.kind == "put" then
                local k = 1 - smooth(t / (COME - 0.05))
                local py = y + 1.5 * cs * k
                if before then Pieces.draw(act.piece.type, act.piece.config, x, py, cs * (1 + 0.10 * math.min(1, k * 4)), { alpha = math.min(1, t / 0.12) }) end
                Snippets.finger(x, py + GRASP * cs, 1 - smooth((t - COME - REST) / 0.1), a)
            elseif act.kind == "take" or act.kind == "move" then
                local k = smooth((t - 0.18) / (COME - 0.20))
                local x2, y2 = x, y + 1.7 * cs
                if self.mini.h > act.y then x2, y2 = x + 1.6 * cs, y + 0.9 * cs end      -- not over what is below it
                if act.kind == "move" then x2, y2 = at(act.x2, act.y2) end
                local px, py = x + (x2 - x) * k, y + (y2 - y) * k
                local cell = before and self.mini.grid:get(act.x, act.y)
                if cell and t > 0.18 then
                    Pieces.draw(cell.type, cell.config, px, py, cs * 1.10, { alpha = act.kind == "take" and 1 - 0.6 * k or 1 })
                end
                Snippets.finger(px, py + GRASP * cs, smooth(t / 0.15) - smooth((t - COME - REST) / 0.1), a)
            elseif act.kind == "tap" then
                local d = SIDE[act.side]
                Snippets.finger(x + d[1] * cs * 0.40, y + d[2] * cs * 0.40, smooth((t - COME + 0.12) / 0.12) - smooth((t - COME - REST) / 0.1), a)
            elseif act.kind == "flip" then
                local from = SIDE[act.config.feedFace]
                local k = 1 - 2 * smooth((t - 0.15) / (COME - 0.15))
                Snippets.finger(x - from[1] * cs * 0.42 * k, y - from[2] * cs * 0.42 * k, smooth(t / 0.15) - smooth((t - COME - REST) / 0.1), a)
            end
        end
    end
end

-- Is a piece being carried? Then it is faint where it was, as on the board
local function carried(self)
    for _, act in ipairs(self.acts) do
        if (act.kind == "take" or act.kind == "move") and self.t >= act.t + 0.18 and self.t < act.done then return act end
    end
end

-- Light that leaves at the top fades away before it could be taken for light on the board
local edge
function drawEdge(r)
    if edge == nil then
        edge = love.graphics.newMesh and love.graphics.newMesh({ { 0, 0, 0, 0, 1, 1, 1, 1 }, { 1, 0, 0, 0, 1, 1, 1, 1 },
            { 1, 1, 0, 0, 1, 1, 1, 0 }, { 0, 1, 0, 0, 1, 1, 1, 0 } }, "fan", "static") or false
    end
    if not edge then return end
    Style.color(Style.bg)
    love.graphics.draw(edge, r.x - 20, r.y - 6, 0, r.w + 40, 16)
end

Snippets.CELL = 46                                -- the largest its squares get
function Player:draw(prefs, r)
    local mini, w, h = self.mini, self.mini.w, self.mini.h
    local cs = math.min(Snippets.CELL, r.w / w, r.h / h)
    local bw, bh = cs * w, cs * h
    local box = { x = r.x + (r.w - bw) / 2, y = r.y + (r.h - bh) / 2, w = bw, h = bh }
    local held = carried(self)
    mini.drag = held and { from = { x = held.x, y = held.y } } or nil
    local a = math.min(1, self.t / FADE) * math.min(1, math.max(0, (self.acts.length - self.t) / FADE))
    local before = Style.fade(a)
    -- Its light runs on to the edges of the screen, but never over the board
    local x0, y0, x1, y1 = r.x - 20, r.y - 6, r.x + r.w + 20, r.y + r.h + 40
    if love.graphics.transformPoint then
        x0, y0 = love.graphics.transformPoint(x0, y0)
        x1, y1 = love.graphics.transformPoint(x1, y1)
    end
    love.graphics.setScissor(x0, y0, x1 - x0, y1 - y0)
    Mini.draw(mini, prefs, box)
    drawEdge(r)
    drawHand(self, cs, function(x, y) return box.x + (x - 0.5) * cs, box.y + (y - 0.5) * cs end)
    love.graphics.setScissor()
    Style.unfade(before)
end

-- ── On the player's own board ────────────────────────────────────────────────

-- The way light has to come to a ring, as far as that is certain: from its opening back, around the
-- mirrors that belong to the level, up to another piece of the level, a ring or the edge. The
-- player's own pieces don't count, they can still be moved.
-- Returns a list of { x, y, dx, dy }: dx, dy is the way the light would go there.
function Snippets.wayTo(level, grid, ring)
    local fixed, out = Levels.read(level).fixed, {}
    local d = SIDE[ring.entryDir]
    local x, y, dx, dy = ring.x, ring.y, d[1], d[2]
    for _ = 1, 99 do
        x, y = x - dx, y - dy
        local p = fixed[x .. "," .. y]
        if not grid:isInBounds(x, y) or grid:getHole(x, y) or p and p.type ~= "MIRROR" then break end
        if p then
            if p.config.orient == "NW" or p.config.orient == "SE" then dx, dy = -dy, -dx else dx, dy = dy, dx end
        end
        out[#out + 1] = { x = x, y = y, dx = dx, dy = dy, turn = p ~= nil }
    end
    return out
end

-- The same dots a piece in hand has where it would send its light. These run out of the ring, square
-- by square, and then a brighter spot goes along them the way the light would go.
local RUN, WAVE, EVERY = 14, 7, 9                 -- squares a second out and in, and squares from one spot to the next
-- shared: the squares and directions where the dots of two rings are, by turns then
local function drawWay(cam, way, color, t, calm, shared, which)
    local cs = cam.cs
    for i, c in ipairs(way) do
        local here = calm and 1 or math.min(1, math.max(0, t * RUN - i + 1))
        if here > 0 and not c.turn then
            local cx, cy = cam.x + (c.x - 0.5) * cs, cam.y + (c.y - 0.5) * cs
            local both = shared and (shared[c.x .. "," .. c.y .. (c.dx ~= 0 and "h" or "v")] or 0) > 1
            for k = both and which % 2 or 0, both and which % 2 or 1 do
                local along = (0.25 - k * 0.5) * ((c.dx + c.dy) * (both and 1 or 0) + (both and 0 or 1))
                local from = i - 0.5 - along               -- how far from the ring
                local wave = calm and 0.4 or math.max(0, 1 - math.abs((from + t * WAVE) % EVERY - EVERY / 2) / 1.6)
                local x, y, r = cx + c.dx * along * cs, cy + c.dy * along * cs, math.max(1.8, cs * 0.055) * (1 + 0.45 * wave)
                Style.color(Style.bg, 0.85 * here)
                love.graphics.circle("fill", x, y, r + 1.5, 16)
                Style.color(color, (0.62 + 0.38 * wave) * here)
                love.graphics.circle("fill", x, y, r, 16)
            end
        end
    end
end

-- To every ring that has no light yet. since: when it was asked for
function Snippets.drawWays(view, since)
    local calm, ways, shared = view.prefs and view.prefs.calm, {}, {}
    for _, ring in ipairs(view.grid:getHoles()) do
        if Goals.state(ring, view.beams) ~= "lit" then
            local way = Snippets.wayTo(view.level.def, view.grid, ring)
            ways[#ways + 1], way.target = way, ring.target
            for _, c in ipairs(way) do
                local key = c.x .. "," .. c.y .. (c.dx ~= 0 and "h" or "v")
                shared[key] = (shared[key] or 0) + 1
            end
        end
    end
    for i, way in ipairs(ways) do
        drawWay(view.cam, way, Style.light(way.target.r, way.target.g, way.target.b), view.time - since, calm, shared, i)
    end
end

-- A lesson, or what a note is about: the finger does the thing once, on the real piece, and what would
-- come of it shows for a moment. Nothing on the board changes. Which side, piece or square it does it
-- to is another one every time, so that it never says what to choose.
local ROUND = 2.6                                 -- seconds for all of it, and a pause

local function flash(t, from, to)                 -- there from `from` to `to`, soft at both ends
    return math.max(0, math.min(1, (t - from) / 0.10, (to - t) / 0.25))
end

local function centre(view, key)
    local x, y = key:match("^(%d+),(%d+)$")
    return view.cam:cellCentre(tonumber(x), tonumber(y))
end

local function sorted(set)
    local out = {}
    for key, on in pairs(set or {}) do if on then out[#out + 1] = key end end
    table.sort(out)
    return out
end

local function with(config, name, value)
    local out = {}
    for k, v in pairs(config) do out[k] = v end
    out[name] = value
    return out
end

local function slot(view, kind)
    for _, r in ipairs(view.layout.tray) do if r.type == kind then return r.x + r.w / 2, r.y + r.h / 2 end end
end

-- A tap: the finger comes down at 0.5 and is up again at 0.75
local function tapAt(x, y, t)
    Snippets.finger(x, y, smooth((t - 0.38) / 0.12) - smooth((t - 0.70) / 0.10), flash(t, 0.10, 1.05))
end
-- A drag: down at 0.35, from there on its way until 1.15
local function dragOn(t) return smooth((t - 0.38) / 0.77) end
local function dragAt(x, y, t)
    Snippets.finger(x, y, smooth((t - 0.23) / 0.12) - smooth((t - 1.25) / 0.10), flash(t, 0.05, 1.55))
end

-- The real piece steps back for what it would become
local function dim(x, y, size, a) Style.color(Style.board, 0.88 * a); love.graphics.circle("fill", x, y, size * 0.47, 40) end

local OTHER = { N = "S", S = "N", E = "W", W = "E" }
local function sizeOf(grip) return grip.copy and Layout.COPY or grip.cs end

local DO = {}

-- Out of the tray, towards the board, and gone before it gets anywhere
function DO.place(view, g, t)
    local kind = g.key:match("^place_(.+)$")
    local x, y = slot(view, kind)
    if not x then return end
    y = y - 112 * dragOn(t)
    Pieces.draw(kind, view.configs[kind], x, y - 20 * dragOn(t), 48, { alpha = flash(t, 0.30, 1.50) * 0.95 })
    dragAt(x, y + 12, t)
end

-- The piece is in the tray, marked. It goes where the finger taps
function DO.armed(view, g, t, n)
    local free = {}
    for y = 2, view.grid.gridH - 1 do
        for x = 2, view.grid.gridW - 1 do
            local taken = view.grid:get(x, y) or view.grid:getHole(x, y)
            for f in pairs(SIDE) do
                local b = view.beams[x .. "," .. y .. "," .. f]
                taken = taken or b and b.r + b.g + b.b > 0
            end
            for _, p in ipairs(Levels.read(view.level.def).solution) do taken = taken or p.x == x and p.y == y end
            if not taken then free[#free + 1] = { x, y } end
        end
    end
    if #free == 0 then return end
    local cell = free[(n * 7 + 11) % #free + 1]
    local x, y = view.cam:cellCentre(cell[1], cell[2])
    Pieces.draw(view.armed, view.configs[view.armed], x, y, view.cam.cs,
        { alpha = 0.9 * flash(t, 0.52, 1.45), scale = 0.7 + 0.3 * smooth((t - 0.5) / 0.12) })
    tapAt(x, y + view.cam.cs * 0.12, t)
end

-- What is around a piece once it was tapped
function DO.select(view, g, t, n)
    local keys = sorted(g.cells)
    local key = keys[n % #keys + 1]
    local cs = view.cam.cs
    local x, y = centre(view, key)
    Style.withAlpha(flash(t, 0.52, 1.75), function()
        W.marks(W.corners(x, y, cs * Layout.FRAME, cs * 0.15), W.strokeWidth(cs))
        local gx, gy = key:match("^(%d+),(%d+)$")
        local grip = Layout.grip(view.layout, view.cam, view.grid, tonumber(gx), tonumber(gy))
        if not grip or grip.copy then return end
        if grip.cw then
            TurnArrow.draw(grip.x, grip.y, grip.r, grip.r, grip.cw, 1, 0, 0)
            TurnArrow.draw(grip.x, grip.y, grip.r, grip.r, grip.ccw, -1, 0, 0)
        end
        for _, h in ipairs(grip.handles) do
            local color = h.id:match("^color_(.)$")
            if color then
                Style.color(Style[color])
                love.graphics.rectangle("fill", h.x - 12, h.y - 12, 24, 24, 5, 5)
            else
                local ux, uy = -math.sin(h.a), math.cos(h.a)
                W.marks({ { h.x - ux * 12, h.y - uy * 12, h.x + ux * 12, h.y + uy * 12 } }, 3)
            end
        end
    end)
    tapAt(x, y + cs * 0.12, t)
end

function DO.mirror(view, g, t)
    local key = next(g.cells)
    local cs = view.cam.cs
    local x, y = centre(view, key)
    dim(x, y, cs, flash(t, 0.50, 1.60))
    Pieces.draw("MIRROR", view.grid.cells[key].config, x, y, cs, { alpha = flash(t, 0.50, 1.60), angle = math.pi / 2 * smooth((t - 0.52) / 0.16) })
    tapAt(x + cs * 0.05, y + cs * 0.12, t)
end

-- A side of an Orb, open or closed
local function side(view, g, t, n)
    local grip, s = Layout.gripOf(view), view.selected
    local ids = sorted(g.buttons)
    if #ids == 0 or not grip then return end
    local id, outs, had = ids[n % #ids + 1], {}, false
    local face = id:match("^out_(.)$")
    for _, f in ipairs(view.grid:get(s.x, s.y).config.outputs) do if f == face then had = true else outs[#outs + 1] = f end end
    if not had then outs[#outs + 1] = face end
    if #outs == 0 then outs[1] = OTHER[face] end
    Pieces.draw("ORB", { outputs = outs }, grip.x, grip.y, sizeOf(grip), { alpha = flash(t, 0.52, 1.60) })
    for _, h in ipairs(grip.handles) do if h.id == id then tapAt(h.x, h.y, t) end end
end
DO.arrow_on, DO.arrow_off = side, side

-- Round the piece by an arrow
function DO.turn(view, g, t)
    local grip, s = Layout.gripOf(view), view.selected
    if not grip or not grip.cw then return end
    local cell, a = view.grid:get(s.x, s.y), math.pi / 2 * dragOn(t)
    dim(grip.x, grip.y, sizeOf(grip), flash(t, 0.35, 1.75))
    Pieces.draw(cell.type, cell.config, grip.x, grip.y, sizeOf(grip), { alpha = flash(t, 0.35, 1.75), angle = a, glass = cell.glass })
    dragAt(grip.x + math.cos(grip.cw + a) * grip.r, grip.y + math.sin(grip.cw + a) * grip.r, t)
end

function DO.color(view, g, t, n)
    local grip, s = Layout.gripOf(view), view.selected
    if not grip then return end
    local config, others = view.grid:get(s.x, s.y).config, {}
    for _, h in ipairs(grip.handles) do if h.id ~= "color_" .. config.color then others[#others + 1] = h end end
    local h = others[n % #others + 1]
    dim(grip.x, grip.y, sizeOf(grip), flash(t, 0.52, 1.60))
    Pieces.draw("SOURCE", with(config, "color", h.id:sub(-1)), grip.x, grip.y, sizeOf(grip), { alpha = flash(t, 0.52, 1.60) })
    tapAt(h.x, h.y, t)
end

function DO.flip(view, g, t)
    local grip, s = Layout.gripOf(view), view.selected
    if not grip then return end
    local config, h, k = view.grid:get(s.x, s.y).config, grip.handles[1], 1 - 2 * dragOn(t)
    if k < 0 then
        dim(grip.x, grip.y, sizeOf(grip), flash(t, 0.35, 1.75))
        Pieces.draw("BOOSTER", with(config, "feedFace", OTHER[config.feedFace]), grip.x, grip.y, sizeOf(grip), { alpha = flash(t, 0.35, 1.75) })
    end
    dragAt(grip.x + (h.x - grip.x) * k, grip.y + (h.y - grip.y) * k, t)
end

-- The bolt waits for light, as a ring does: dots run out of it, and back in
function DO.fill(view, g, _, _, all)
    local key = next(g.cells)
    local x, y = key:match("^(%d+),(%d+)$")
    x, y = tonumber(x), tonumber(y)
    local d, way = SIDE[view.grid.cells[key].config.feedFace], {}
    for i = 1, 3 do
        local cx, cy = x + d[1] * i, y + d[2] * i
        if not view.grid:isInBounds(cx, cy) or view.grid:get(cx, cy) or view.grid:getHole(cx, cy) then break end
        way[i] = { x = cx, y = cy, dx = -d[1], dy = -d[2] }
    end
    drawWay(view.cam, way, Style.glyph, all, view.prefs.calm)
end

-- A piece is taken up and moved a little: this one can be moved, or this one is in the way
function DO.move(view, g, t, n)
    local keys = sorted(g.cells)
    local key = keys[n % #keys + 1]
    local cell, cs = view.grid.cells[key], view.cam.cs
    local x, y = centre(view, key)
    x = x + (x > view.cam.x + view.grid.gridW * cs / 2 and -1 or 1) * 1.25 * cs * dragOn(t)
    Pieces.draw(cell.type, cell.config, x, y - 14 * dragOn(t), cs * 1.08, { alpha = flash(t, 0.35, 1.60), glass = cell.glass })
    dragAt(x, y + cs * 0.22, t)
end

-- One too many goes back into the tray
function DO.back(view, g, t, n)
    local keys = sorted(g.cells)
    local key = keys[n % #keys + 1]
    local cell, cs = view.grid.cells[key], view.cam.cs
    local x, y = centre(view, key)
    local x2, y2 = slot(view, cell.type)
    local k = dragOn(t)
    x, y = x + (x2 - x) * k, y + (y2 - y) * k
    Pieces.draw(cell.type, cell.config, x, y, cs + (44 - cs) * k, { alpha = flash(t, 0.35, 1.60), glass = cell.glass })
    dragAt(x, y + 12, t)
end

-- Nothing to do but look: a hand goes round every ring that isn't through yet
function DO.wait(view, _, _, _, all)
    for _, ring in ipairs(view.grid:getHoles()) do
        if not (view.goals and view.goals:satisfied(ring)) then
            local x, y = view.cam:cellCentre(ring.x, ring.y)
            local r, a = view.cam.cs * 0.38 + 8, all * 2.4 - math.pi / 2
            love.graphics.setLineWidth(3)
            for i = 0, 11 do
                Style.color(Style.glyph, 0.95 * (1 - i / 12))
                love.graphics.arc("line", "open", x, y, r, a - (i + 1) * 0.13, a - i * 0.13, 4)
            end
        end
    end
end

-- g: { key, cells, buttons }, since: when it began. Draws nothing for what isn't known here
function Snippets.gesture(view, g, since)
    local all = view.time - since
    local name = g.key:match("^place_") and "place" or g.key:match("^select_") and "select" or g.key
    if DO[name] and all >= 0 then DO[name](view, g, all % ROUND, math.floor(all / ROUND), all) end
end

-- A phone that lies on its side gets up: for the only way it can't be played
function Snippets.drawPhone(x, y, t, calm)
    t = t % 2.6
    local k = calm and 0 or smooth((t - 0.6) / 0.5) * (1 - smooth((t - 2.35) / 0.2))
    local w, h = 46, 88
    local function phone(angle, a)
        love.graphics.push()
        love.graphics.translate(x, y)
        love.graphics.rotate(angle)
        Style.color(Style.glyph, a)
        love.graphics.setLineWidth(2.5)
        love.graphics.rectangle("line", -w / 2, -h / 2, w, h, 9, 9)
        love.graphics.line(-6, h / 2 - 7, 6, h / 2 - 7)
        love.graphics.circle("line", 0, -6, 9, 32)
        love.graphics.pop()
    end
    phone(math.pi / 2 * (1 - k), 1)
    if calm then phone(0, 0.35) end
end

return Snippets

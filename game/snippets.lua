-- What the game shows instead of saying it.
--
-- A snippet is a tiny machine that plays one idea in a loop: how things are, a fingertip that does
-- one thing about it, and what the light does then. The pieces, the light and the glass are the
-- real ones, stepped by the real solver, so nothing in it can be untrue. It never is the player's
-- level: other colors, another shape. Where the idea applies is for the player to find out.
--
-- The maps are written like those of the levels, see level_book.lua. A piece with a ? is one that
-- the finger brings. acts, one after the other:
--   put x,y [piece]  brings the ? piece of that square, or this one where another one has been
--   take x,y         carries a piece away
--   move x,y x,y     from one square to another
--   tap x,y F piece  touches the side F of a piece, which then is like this
--   flip x,y piece   drags the bolt of a Boost across
-- warm: seconds the machine has run before it is shown, if it isn't at rest from the start. hold: seconds to look at it
-- after an act: until its light has come to rest, and a moment more.

local Grid   = require "game.grid"
local Levels = require "game.level_book"
local Mini   = require "game.miniature"
local Pieces = require "game.pieces"
local Solver = require "game.solver"
local Goals  = require "game.goals"
local Style  = require "game.style"
local Layout = require "game.layout"
local Dir    = require("game.objects").Dir

local Snippets = {}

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

-- The light of one ring goes to another, and a second one just like it takes its place
either = { acts = { "put 5,2", "put 3,2" }, map = [[
    .    .    Gv   .    .    .    .
    *G<  .    ?/   .    ?/   .    G<
    .    .    .    .    .    .    .
    .    .    .    .    *Gv  .    .   ]] },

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

-- One of the two is a mix already, so they are enough for white
two = { acts = { "put 4,2" }, map = [[
    .    .    .    Mv   .    .    .    .    .
    *W<  .    .    ?@W  .    .    .    .    G<
    .    .    .    .    .    .    .    .    .   ]] },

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

-- What is shared twice on its way is a quarter. With the second Orb on the other half, half of it goes there
early = { bright = 0.16, acts = { "move 5,3 3,2" }, map = [[
    .    .    *B^  .    .    .    .    .
    .    .    .    .    *B>  .    .    .
    B>   .    @NE  .    @NE  .    .    *B>!   ]] },

-- Red gives half of itself to a ring of its own, and what is left makes another color of the mix
half = { acts = { "tap 3,2 N @NE" }, map = [[
    .    .    *R^  .    .    .    .    .
    .    R>   @E   .    @S   .    .    B<
    .    .    .    .    .    .    .    .
    .    .    .    .    *Vv  .    .    .   ]] },

-- A Prism takes light apart
split = { acts = { "put 4,2" }, map = [[
    .    .    .    *B^  .    .    .    Rv   .
    *G<  .    .    ?%E  .    .    .    @W   G<
    .    .    .    *Rv  .    .    .    B^   .   ]] },

-- It sends its colors the same way round every time: red goes up here and down there, for the light comes from the other side
behind = { acts = { "put 7,2" }, map = [[
    .    .    *R^  .    .    .    .    .    .
    Y>   .    %W   *G>  .    *G<  ?%E  .    Y<
    .    .    .    .    .    .    *Rv  .    .   ]] },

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
boost = { acts = { "put 4,3" }, map = [[
    .    .    .    .    .    .    .
    *B<! .    .    +ES  .    .    B<
    .    .    .    ?B^  .    .    .   ]] },

-- The bolt goes to where the light is
bolt = { acts = { "flip 4,2 +EN" }, map = [[
    .    .    .    Rv   .    .    .
    *R<! .    .    +ES  .    .    R<
    .    .    .    .    .    .    .   ]] },

-- An Orb adds up what comes in. Put a Boost there instead, and the little on its bolt makes much more of the beam
more = { bright = 2, acts = { "move 5,2 7,3", "move 2,3 5,2" }, map = [[
    B>   .    .    .    \    .    .    .
    .    .    .    B>   @E   .    .    *B>!
    .    +WN  .    .    .    .    .    .   ]] },

-- Another color in the glass holds the beam back. Take it away, and what is left in the glass fades by itself
wash = { acts = { "take 4,1" }, hold = 1.7, map = [[
    G>   .    .    \    .    .    .
    B>   .    .    +WNG .    .    *B>   ]] },

-- What is on the bolt is what gets through
through = { acts = { "put 6,1" }, map = [[
    .    Rv   .    R>   @S   ?G<  .    .
    G>   @E   .    .    +WNR .    .    *Y>
    .    B^   .    .    .    .    .    .   ]] },

-- One color alone holds the beam back. Its own joins that one, and their mix lets it through
opens = { acts = { "put 6,1" }, hold = 1.3, map = [[
    .    R>   .    @S   .    ?\   .    .
    B>   .    .    +WNR .    .    .    *B>
    .    .    .    .    .    B^   .    .   ]] },

-- A part of the beam goes ahead and makes the rest stronger
itself = { bright = 0.7, acts = { "put 3,2" }, hold = 1.3, map = [[
    .    .    .    .    *G^! .    .
    .    .    ?/   .    +SW  .    .
    G>   .    @NE  .    /    .    .   ]] },

-- Stronger, and stronger again
row = { bright = 3, acts = { "put 5,2" }, warm = 0.5, map = [[
    .    .    .    .    .    .    .    .
    G>   .    +WS  .    ?+WS .    .    *G>!
    .    .    G^   .    G^   .    .    .   ]] },

-- One of the two gets stronger, and what they make together is another color
tint = { acts = { "put 3,3" }, hold = 1.3, map = [[
    .    .    .    .    Rv   .    .    .
    B>   .    +WS  .    @E   .    .    *V>
    .    .    ?B^  .    .    .    .    .   ]] },

-- What holds the beam back is held back itself
chain = { acts = { "put 3,2" }, hold = 1.9, map = [[
    G>   .    +WS  .    \    .    .    .
    .    .    ?R^  .    .    .    .    .
    B>   .    .    .    +WNG .    .    *B>   ]] },

-- It takes only a moment to turn it over, and it stays that way
memory = { acts = { "put 6,2", "take 6,2" }, hold = 1.4, map = [[
    B>   .    +WSG .    @ES  .    *B>
    *G<  .    @NW  .    +EN  ?#   G<   ]] },

-- Each one holds the next one back, all the way round: they take turns. Three glasses are the least that
-- does: with two, whatever one does to the other comes back to it as the same push, and they settle.
-- There are no rings here, the beams themselves come and go: one round takes 1.4 s, and there are more than two to see
circle = { acts = { "put 6,4" }, warm = 2, hold = 3, map = [[
    .    .    Rv   .    .    .    .    .
    .    .    +NE  .    .    +ES  .    B<
    .    .    .    .    .    .    .    .
    G>   .    +WN  .    .    ?/   .    .   ]] },

-- Four in a circle hold each other still, and with one of them gone they beat. The light goes round where it was
four = { acts = { "take 7,2", "put 7,2 \\" }, warm = 2, hold = 1.4, map = [[
    B>   +WS  .    .    \    .    Bv   .
    .    .    .    R>   +WN  .    +NW  .
    .    \    .    .    .    .    +EN  G<   ]] },

-- The shorter the way, the more light arrives
shorter = { bright = 0.5, acts = { "put 4,1", "put 4,2" }, map = [[
    .    R>   .    ?\   .    .    .    \
    *R<! .    .    ?/   .    .    .    /   ]] },
}

for name, def in pairs(Snippets.LIST) do def.id = name end

-- Which one belongs to which level. back: the way to its rings on the player's own board instead
Snippets.OF = {
    first = "bend", turns = "back", sides = "swap", crossing = "cross", wall = "round",
    shared = "swap", again = "swap", corner = "round", either = "either", tangle = "swap",
    share = "share", mix = "mix", firstcome = "early", white = "white", twice = "twice",
    keepout = "without", middle = "between", enough = "two", common = "pass", crossroads = "swap",
    rainbow = "split", pair = "join", recipe = "twice", behind = "behind", order = "join",
    yourlight = "white", orange = "between", nogreen = "trade", takeout = "together", everything = "half",
    brighter = "boost", below = "bolt", wash = "wash", twocolors = "through", itself = "itself",
    sum = "more", company = "opens", ember = "tint", evenmore = "row", letblue = "chain",
    winner = "memory", heartbeat = "circle", blink = "through", round = "opens", faster = "shorter",
    five = "circle", toomany = "four", onebeam = "join", awake = "memory", yours = "circle",
}

local function smooth(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

-- ── A fingertip ──────────────────────────────────────────────────────────────

-- It is not a disc, because everything round here is a ring or a light: the end of a finger that
-- comes in from below, solid at its tip and gone where the hand would be. (x, y) is what it touches.
local WIDE, LONG, LEAN, LEAN_SIDE = 12, 58, math.rad(-28), math.rad(-78)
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

-- down: 0 above the glass, 1 on it. a: how visible. hit: for a tap, 0 to 1 since it came down: a ring
-- opens around the tip, over the hand too. Only a part of it would look like a way to swipe
-- side: does it come more from the side? Then it doesn't cover what is below
function Snippets.finger(x, y, down, a, hit, side)
    if a <= 0 then return end
    buildTip()
    local up = 1 - down
    love.graphics.push()
    love.graphics.translate(x + 5 * up, y + 9 * up)
    love.graphics.rotate(side and LEAN_SIDE or LEAN)
    love.graphics.scale(1 + 0.12 * up)
    if tipFill then
        Style.color(SKIN, (0.62 + 0.20 * down) * a)
        love.graphics.draw(tipFill)
        Style.color(Style.glyph, 0.95 * a)
        love.graphics.draw(tipLine)
    end
    if hit and hit > 0 and hit < 1 then
        Style.color(Style.glyph, 0.95 * a * math.min(1, (1 - hit) * 2))
        love.graphics.setLineWidth(2)
        love.graphics.circle("line", 0, 0, WIDE + 5 + 9 * hit, 40)
    end
    love.graphics.pop()
end

-- ── Playing ──────────────────────────────────────────────────────────────────

local STEP = require("game.objects").Rules.STEP
local AROUND = 6                                  -- empty squares around each, where light runs on
local FIRST, HOLD, LAST = 1.0, 1.1, 0.5           -- seconds before the first act, after each, more after the last
local FADE, FADE_CALM = 0.18, 0.08
local COME, REST, GO = 0.55, 0.12, 0.20                 -- a hand brings something, stays a moment, and is gone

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
            if rest ~= "" then act.piece = piece(rest) end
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
    self.machine = Solver.compile(self.mini.grid:toLayout())
    self.mini.beams = self.machine.beams
end

function Snippets.new(name)
    local self = setmetatable({ name = name, def = Snippets.LIST[name], box = {}, held = { from = {} } }, Player)
    self.acts = acts(self.def)
    self:rewind()
    return self
end

function Player:rewind()
    local grid, old = Grid.new(), self.mini
    Levels.lay(self.def, grid)
    grid.room = AROUND
    self.goals = Goals.new(grid.holes)
    self.mini = Mini.new(grid, nil, self.goals)
    self.mini.time = old and old.time or 0          -- light never starts over
    self.t, self.owed, self.next = 0, 0, 1
    compile(self)
    for _ = 1, (self.def.warm or 0) / STEP do self.machine:step(STEP) end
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
local OPTS = {}                                   -- used again for every piece in a hand
local function drawHeld(kind, config, x, y, size, alpha, scale, glass)
    OPTS.alpha, OPTS.scale, OPTS.glass = alpha, scale, glass
    Pieces.draw(kind, config, x, y, size, OPTS)
end

-- What the hand does in one act, t seconds after it began: the piece it holds and where, and the finger.
-- With reduced motion it doesn't travel: it rests where it does the thing, and is gone.
local function drawAct(self, act, t, cs, calm)
    local x, y = self.box.x + (act.x - 0.5) * cs, self.box.y + (act.y - 0.5) * cs
    local before = self.t < act.done
    local a = calm and 1 or math.min(1, t / 0.15) * math.min(1, (COME + REST + GO - t) / GO)
    local up = smooth((t - COME - REST) / 0.1)              -- the finger lifts
    if act.kind == "put" then
        local k = calm and 0 or 1 - smooth(t / (COME - 0.05))
        y = y + 1.5 * cs * k
        if before then drawHeld(act.piece.type, act.piece.config, x, y, cs * (1 + 0.10 * math.min(1, k * 4)), calm and 1 or math.min(1, t / 0.12)) end
        Snippets.finger(x, y + GRASP * cs, 1 - up, a)
    elseif act.kind == "take" or act.kind == "move" then
        local k, away = smooth((t - 0.18) / (COME - 0.20)), act.kind == "take"
        local x2, y2 = x, y + 1.7 * cs
        if self.mini.h > act.y then x2, y2 = x + 1.6 * cs, y + 0.9 * cs end          -- not over what is below it
        if not away then x2, y2 = self.box.x + (act.x2 - 0.5) * cs, self.box.y + (act.y2 - 0.5) * cs end
        if calm then k = away and 0.5 or 1 end
        x, y = x + (x2 - x) * k, y + (y2 - y) * k
        local cell = before and self.mini.grid:get(act.x, act.y)
        if cell and (t > 0.18 or calm) then drawHeld(cell.type, cell.config, x, y, cs * 1.10, away and not calm and 1 - 0.6 * k or 1, nil, cell.glass) end
        Snippets.finger(x, y + GRASP * cs, smooth(t / 0.15) - up, a)
    elseif act.kind == "tap" then
        local d = SIDE[act.side]
        Snippets.finger(x + d[1] * cs * 0.40, y + d[2] * cs * 0.40, smooth((t - COME + 0.12) / 0.12) - up, a)
    elseif act.kind == "flip" then
        local from = SIDE[act.config.feedFace]
        local k = calm and 1 or 1 - 2 * smooth((t - 0.15) / (COME - 0.15))
        Snippets.finger(x - from[1] * cs * 0.42 * k, y - from[2] * cs * 0.42 * k, smooth(t / 0.15) - up, a)
    end
end

-- Is a piece being carried? Then it is faint where it was, as on the board
local function carried(self, calm)
    for _, act in ipairs(self.acts) do
        if (act.kind == "take" or act.kind == "move") and self.t >= act.t + (calm and 0 or 0.18) and self.t < act.done then return act end
    end
end

-- Light that leaves at the top fades away before it could be taken for light on the board
local edge
local function drawEdge(r)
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
    local mini, box, calm = self.mini, self.box, prefs and prefs.calm
    local cs, t = math.min(Snippets.CELL, r.w / mini.w, r.h / mini.h), self.t
    box.w, box.h = cs * mini.w, cs * mini.h
    box.x, box.y = r.x + (r.w - box.w) / 2, r.y + (r.h - box.h) / 2
    local act, fade = carried(self, calm), calm and FADE_CALM or FADE
    mini.drag = act and self.held or nil
    if act then self.held.from.x, self.held.from.y = act.x, act.y end
    local before = Style.fade(math.min(1, t / fade) * math.min(1, math.max(0, (self.acts.length - t) / fade)))
    -- Its light runs on to the edges of the screen, but never over the board
    local x0, y0, x1, y1 = r.x - 20, r.y - 6, r.x + r.w + 20, r.y + r.h + 40
    if love.graphics.transformPoint then
        x0, y0 = love.graphics.transformPoint(x0, y0)
        x1, y1 = love.graphics.transformPoint(x1, y1)
    end
    love.graphics.setScissor(x0, y0, x1 - x0, y1 - y0)
    Mini.draw(mini, prefs, box)
    drawEdge(r)
    for _, one in ipairs(self.acts) do
        if t >= one.t and t < one.t + COME + REST + GO then drawAct(self, one, t - one.t, cs, calm) end
    end
    love.graphics.setScissor()
    Style.unfade(before)
end

-- ── Dots: light is wanted here ───────────────────────────────────────────────

-- The way light has to come to a ring, as far as that is certain: from its opening back, around the
-- mirrors that belong to the level, up to another piece of the level, a ring or the edge. The
-- player's own pieces don't count, they can still be moved.
-- Returns a list of { x, y, dx, dy }: dx, dy is the way the light comes into that square.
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
        out[#out + 1] = { x = x, y = y, dx = dx, dy = dy }
    end
    return out
end

-- The same dots a piece in hand has where it would send its light. They come in from the far end and go
-- up to the ring's arrow, as light would, and get larger on the way: so a picture that stands still says it as well.
-- t: since when they are there. to: which way the light goes in at the end
local EVERY, ALONG, IN = 0.5, 2.5, 0.40           -- cells from dot to dot, cells a second, and seconds until all are there
local function drawDots(cam, way, to, color, t, calm, alpha)
    local cs, long = cam.cs, #way
    if long == 0 then return end
    local front = calm and 0 or long * (1 - math.min(1, t / IN))         -- how far from the ring the first one has got
    local off = calm and 0.25 or EVERY - t * ALONG % EVERY
    for j = 0, long / EVERY - 1 do
        local s = j * EVERY + off                                        -- from the edge of the ring's square
        if s < long and s >= front then
            local i = math.floor(s) + 1
            local c, along = way[i], i - 0.5 - s                         -- along: from the middle of its square
            local next = i > 1 and way[i - 1] or to
            local dx, dy = c.dx, c.dy
            if along > 0 then dx, dy = next.dx, next.dy end
            local k = 1 - s / long
            local x, y = cam.x + (c.x - 0.5 + dx * along) * cs, cam.y + (c.y - 0.5 + dy * along) * cs
            local r = math.max(1.5, cs * 0.045) + math.max(1, cs * 0.040) * k
            local a = (alpha or 1) * math.min(1, (long - s) / 0.4) * (calm and 1 or math.min(1, (s - 0.10) / 0.3))
            Style.color(Style.bg, 0.85 * a)
            love.graphics.circle("fill", x, y, r + 1.5, 16)
            Style.color(color, (0.60 + 0.40 * k) * a)
            love.graphics.circle("fill", x, y, r, 16)
        end
    end
end

-- What there is to show of the ways to all rings of a level. Where two of them share a line, the rings
-- take turns, or nobody could tell which dot belongs to which. since: when it was asked for
function Snippets.ways(level, grid, since)
    local out, used = { since = since, turns = false }, {}
    for _, ring in ipairs(grid:getHoles()) do
        local way = Snippets.wayTo(level, grid, ring)
        local d, t = SIDE[ring.entryDir], ring.target
        way.ring, way.to, way.color = ring, { dx = d[1], dy = d[2] }, Style.light(t.r, t.g, t.b)
        for _, c in ipairs(way) do
            local key = c.x .. "," .. c.y .. (c.dx ~= 0 and "h" or "v")
            out.turns, used[key] = out.turns or used[key] ~= nil, true
        end
        out[#out + 1] = way
    end
    return out
end

-- Only to rings that have no light yet
local TURN, AFTER = 2.2, 0.35                     -- seconds for one ring, or until the next one comes along
function Snippets.drawWays(view, ways)
    local calm, t, waiting = view.prefs and view.prefs.calm, view.time - ways.since, 0
    for _, way in ipairs(ways) do if Goals.state(way.ring, view.beams) ~= "lit" then waiting = waiting + 1 end end
    if waiting == 0 then return end
    local now, n = math.floor(t / TURN) % waiting, 0
    for _, way in ipairs(ways) do
        if Goals.state(way.ring, view.beams) ~= "lit" then
            if not ways.turns or waiting == 1 then
                if calm or t >= n * AFTER then drawDots(view.cam, way, way.to, way.color, t - n * AFTER, calm) end
            elseif n == now then
                local since = t % TURN
                drawDots(view.cam, way, way.to, way.color, since, calm, calm and 1 or math.min(1, (TURN - since) / 0.15))
            end
            n = n + 1
        end
    end
end

-- ── A hand on the player's own board ─────────────────────────────────────────

-- It shows what to do, never what comes of it: the finger comes to a control and presses it, and that gives
-- way as under a real one. Or it takes a piece up, which looks as it does in a real hand. The board stays as
-- it is, the player does it and sees the answer. Which side, piece or square is another one every time, so that it
-- never says what to choose.
--
-- There are three kinds: "tap" a control, a piece or a square, "lift" a piece, and "dots" to a bolt.
local KIND = { armed = "tap", mirror = "tap", select = "tap", arrow_on = "tap", arrow_off = "tap", turn = "tap", color = "tap", flip = "tap",
    place = "lift", room = "lift", back = "lift", bring = "lift", fill = "dots" }
local ROUND = { tap = 2.2, lift = 2.8, dots = 1 }                -- seconds for one time
local TIMES, PAUSE = 3, 6                                        -- so often, and then nothing for so many seconds
Snippets.LESS = 0.42                                             -- how much smaller a piece is over the bin
local LIFT = 40                                                  -- how far above the finger a piece in hand floats

local harmless
local function sorted(set)
    local out = {}
    for key, on in pairs(set or {}) do if on then out[#out + 1] = key end end
    table.sort(out)
    return out
end

local function slot(view, kind)
    for _, r in ipairs(view.layout.tray) do if r.type == kind then return r.x + r.w / 2, r.y + r.h / 2 end end
end

local function lit(view, x, y)
    for f in pairs(SIDE) do
        local b = view.beams[x .. "," .. y .. "," .. f]
        if b and b.r + b.g + b.b > 0 then return true end
    end
    return false
end

-- Squares to tap with a piece that is picked: nothing is there, not even light, it isn't the answer, and it is in sight
local function freeSquares(view)
    local out, taken = {}, {}
    for _, p in ipairs(view.level and Levels.read(view.level.def).solution or {}) do taken[p.x .. "," .. p.y] = true end
    for y = 2, view.grid.gridH - 1 do
        for x = 2, view.grid.gridW - 1 do
            if Layout.hit(view.layout.play, view.cam:cellCentre(x, y)) and not taken[x .. "," .. y] and not view.grid:get(x, y) and not view.grid:getHole(x, y) and not lit(view, x, y) then out[#out + 1] = { x = x, y = y } end
        end
    end
    return out
end

-- What a piece is like once this control was used
local function after(cell, id)
    local c, to, side = cell.config, {}, id:match("^out_(%u)$")
    for k, v in pairs(c) do to[k] = v end
    if side then
        to.outputs = {}
        for _, f in ipairs({ "N", "E", "S", "W" }) do
            local on = f == side
            for _, o in ipairs(c.outputs) do if o == f then on = not on end end
            if on then to.outputs[#to.outputs + 1] = f end
        end
    elseif id:match("^color_") then to.color = id:sub(-1)
    elseif id:match("^turn_") then
        local turn = id == "turn_cw" and Dir.rotateRight or Dir.rotateLeft
        for _, k in ipairs({ "dir", "inputFace", "passFace", "feedFace", "exitFace" }) do if c[k] then to[k] = turn(c[k]) end end
    end
    return { type = cell.type, config = to }
end
-- Does it bring the piece closer to one of the known answers? Only by what this control changes: a side, a color, a direction
local function helps(piece, p, id)
    local side = id:match("^out_(%u)$")
    if side then
        local a, b = false, false
        for _, f in ipairs(piece.config.outputs) do a = a or f == side end
        for _, f in ipairs(p.config.outputs) do b = b or f == side end
        return a == b
    end
    if id:match("^color_") then return piece.config.color == p.config.color end
    if id:match("^turn_") then
        for _, k in ipairs({ "dir", "passFace", "inputFace" }) do if p.config[k] then return piece.config[k] == p.config[k] end end
    end
    return Levels.same(piece, p)
end
-- A hand shows how, and never what: without the controls that would lead to an answer, as long as another one is left
function harmless(view, s, cell, list)
    if not (view.level and s and cell) or #list < 2 then return list end
    local there, out = require("game.answers").at(view.level.def, s.x, s.y, cell.type), {}
    for _, t in ipairs(list) do
        local to, bad = after(cell, t.control), false
        for _, p in ipairs(there) do bad = bad or helps(to, p, t.control) end
        if not bad then out[#out + 1] = t end
    end
    return out[1] and out or list
end

-- What a hand does with these: which controls, pieces or squares, by turns
local function targets(view, name, what)
    local out = {}
    if name == "armed" then
        local free = freeSquares(view)
        for i = 1, math.min(3, #free) do out[i] = free[(i * 7 + 4) % #free + 1] end
    elseif name == "place" then out[1] = { type = what.key:match("^place_(.+)$") }
    elseif name == "turn" then
        local s = view.selected
        out = harmless(view, s, s and view.grid:get(s.x, s.y), { { control = "turn_cw" }, { control = "turn_ccw" } })
    elseif what.buttons then
        local s = view.selected
        local cell = s and view.grid:get(s.x, s.y)
        for _, id in ipairs(sorted(what.buttons)) do
            if not (cell and cell.type == "SOURCE" and id == "color_" .. cell.config.color) then out[#out + 1] = { control = id } end
        end
        out = harmless(view, s, cell, out)
    else
        for _, key in ipairs(sorted(what.cells)) do
            local x, y = key:match("^(-?%d+),(-?%d+)$")
            out[#out + 1] = { x = tonumber(x), y = tonumber(y) }
        end
    end
    return out
end

-- Dots to a bolt that has no light, for as far as there is room
local function wayToBolt(view, x, y)
    local d, out = SIDE[view.grid:get(x, y).config.feedFace], {}
    for i = 1, 3 do
        local cx, cy = x + d[1] * i, y + d[2] * i
        if not view.grid:isInBounds(cx, cy) or view.grid:get(cx, cy) or view.grid:getHole(cx, cy) then break end
        out[i] = { x = cx, y = cy, dx = -d[1], dy = -d[2] }
    end
    out.to = { dx = -d[1], dy = -d[2] }
    return out
end

-- what: { key, cells or buttons, to = { x, y } }, see coach.lua and the hints in scene.lua. nil if there is nothing to show for it
function Snippets.show(view, what)
    local name = what.key:match("^place_") and "place" or what.key:match("^select_") and "select" or what.key
    local g = { what = what, name = name, kind = KIND[name], since = view.time, list = KIND[name] and targets(view, name, what) or {} }
    if #g.list == 0 then return nil end
    if g.kind == "dots" then g.way = wayToBolt(view, g.list[1].x, g.list[1].y) end
    return g
end

-- Which way a piece is moved aside: where there is room, rather to the middle of the board
local function aside(view, x, y)
    local way = x > view.grid.gridW / 2 and -1 or 1
    local function free(d) return view.grid:isInBounds(x + d, y) and not view.grid:get(x + d, y) and not view.grid:getHole(x + d, y) end
    return (free(way) or not free(-way)) and way or -way
end

-- How far everything is in this frame. What the rest of the game has to know for it is in view.hand, as if there
-- were a finger: control: the one it presses; x, y: the piece under it, and lifted: whether that is in the
-- hand; type: what sort of piece, out: is it from the tray, bin: is it on its way to the bin, over: is it there
local HAND = {}
function Snippets.move(view, g)
    local calm, all, round = view.prefs and view.prefs.calm, view.time - g.since, ROUND[g.kind]
    view.hand, g.a = nil, 0
    if g.kind == "dots" then return end
    local n = math.floor(all % (TIMES * round + PAUSE) / round)
    local t = all % (TIMES * round + PAUSE) - n * round
    if n >= TIMES and not calm then return end
    n = n + TIMES * math.floor(all / (TIMES * round + PAUSE))
    if calm then n, t = 0, g.kind == "tap" and 0.62 or 1.45 end          -- the moment that says it
    local at, cam, hand = g.list[n % #g.list + 1], view.cam, HAND
    hand.tilt = nil
    hand.control, hand.x, hand.y, hand.lifted, hand.type, hand.out, hand.bin, hand.over = nil, nil, nil, nil, nil, nil, nil, nil
    view.hand = hand

    if g.kind == "tap" then
        -- Down at 0.50, up at 0.85
        g.down = smooth((t - 0.38) / 0.12) - smooth((t - 0.85) / 0.10)
        g.a = math.max(0, math.min(1, (t - 0.10) / 0.15, (1.25 - t) / 0.20))
        g.hit, g.side = (t - 0.50) / 0.35, false
        local pressed = t >= 0.50 and t < 0.88
        if at.control then
            local grip = Layout.gripOf(view)
            if not grip then g.a = 0; return end
            if at.control == "turn_cw" or at.control == "turn_ccw" then
                local a = at.control == "turn_cw" and grip.cw or grip.ccw
                if not a then g.a = 0; return end
                g.x, g.y = grip.x + math.cos(a) * grip.r, grip.y + math.sin(a) * grip.r
            else for _, h in ipairs(grip.handles) do if h.id == at.control then g.x, g.y = h.x, h.y end end end
            hand.control = pressed and at.control or nil
            g.side = g.y < grip.y - 10                     -- it is above the piece
        else
            g.x, g.y = cam:cellCentre(at.x, at.y)
            g.y = g.y + 0.12 * cam.cs
            local cell = view.grid:get(at.x, at.y)
            local turning = not calm and t >= 0.50 and t < 1.15 and cell and cell.type == "MIRROR" and (g.name == "mirror" or g.name == "select")
            if g.name ~= "armed" and (pressed or turning) then hand.x, hand.y = at.x, at.y end
            -- A Mirror leans the way it would turn, and comes back: it is the player who turns it
            if turning then hand.tilt = 0.55 * math.sin(math.pi * (t - 0.50) / 0.65) end
        end
        g.y = g.y + (g.side and -6 or 3)
        return
    end

    -- Down at 0.35, the piece comes up at 0.45, is where it goes at 1.40, and at 2.10 it is over
    local k, up, over = smooth((t - 0.50) / 0.90), smooth((t - 0.42) / 0.20), 2.10
    local cell, x, y, x2, y2 = nil, nil, nil, nil, nil
    if g.name == "place" then
        x, y = slot(view, at.type)
        if not x then return end
        x2, y2 = x, y - 104
        hand.type, hand.out = at.type, true
        g.piece, g.config, g.glass = at.type, view.configs[at.type], nil
    else
        cell = view.grid:get(at.x, at.y)
        if not cell then return end
        x, y = cam:cellCentre(at.x, at.y)
        hand.x, hand.y, hand.type = at.x, at.y, cell.type
        g.piece, g.config, g.glass = cell.type, cell.config, cell.glass
        if g.name == "back" then
            x2, y2 = Layout.bin(view.layout)
            y2 = y2 + LIFT - 14                    -- so that the piece is at its opening
            hand.over = k > 0.75
        elseif g.name == "bring" then x2, y2 = cam:cellCentre(g.what.to.x, g.what.to.y); y2 = y2 + LIFT
        else x2, y2 = x + aside(view, at.x, at.y) * 1.35 * cam.cs, y + 10 end
    end
    if not x2 then return end
    local held = t >= 0.42 and t < over
    hand.lifted, hand.out, hand.bin = held, hand.out and held, held and g.name == "back"
    if not held and t >= 1 then hand.x, hand.type = nil, nil end                  -- it is where it was again
    if t < 0.35 then hand.x, hand.type = nil, nil end
    g.x, g.y = x + (x2 - x) * k, y + (y2 - y) * k + 8
    g.down = smooth((t - 0.23) / 0.12) - smooth((t - over + 0.10) / 0.10)
    g.a, g.hit = math.max(0, math.min(1, (t - 0.05) / 0.15, (over + 0.15 - t) / 0.20)), nil
    g.up = held and LIFT * up or nil
    g.held = math.max(0, math.min(1, (over - t) / 0.20))
end

function Snippets.drawHand(view, g)
    if g.kind == "dots" then return drawDots(view.cam, g.way, g.way.to, Style.glyph, view.time - g.since, view.prefs and view.prefs.calm) end
    if g.a <= 0 or not view.hand then return end
    if g.up then
        local size = math.max(view.cam.cs * 1.12, 46)
        Style.glowSpot(g.x, g.y - 8 - g.up, size * 0.95, Style.white, 0.16 * g.held)
        drawHeld(g.piece, g.config, g.x, g.y - 8 - g.up, size, g.held, 1 - Snippets.LESS * (view.bin or 0), g.glass)
    end
    Snippets.finger(g.x, g.y, g.down, g.a, g.hit, g.kind == "tap" and g.side)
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

-- The game itself: input, editing and simulation. Everything on screen is drawn by renderer.lua
-- from the `view` table built here.

local Grid     = require "game.grid"
local Solver   = require "game.solver"
local Board    = require "game.board"
local Levels   = require "game.level_book"
local Goals    = require "game.goals"
local Steady   = require "game.steady"
local TurnArrow = require "game.turn_arrow"
local Layout   = require "game.layout"
local Camera   = require "game.camera"
local Gestures = require "game.gestures"
local Mini     = require "game.miniature"
local Dial     = require "game.dial"
local Sandbox  = require "game.sandbox"
local Endless  = require "game.endless"
local Pages    = require "game.pages"
local Unveil   = require "game.unveil"
local Snippets = require "game.snippets"
local Objects  = require "game.objects"
local Sounds   = require "game.sounds"
local Haptics  = require "game.haptics"
local Power    = require "game.power"
local Save     = require "game.save"
local Screen   = require "game.screen"
local Renderer = require "game.renderer"
local Finale   = require "game.finale"

local CF = {}

local MAX_STEP         = 1 / 20
local MAX_SIM_STEP     = 0.25   -- so coming back from a phone call doesn't skip ahead
local GLASS_STEP       = require("game.objects").Rules.STEP -- glass changes in steps of this, so a machine runs the same on any phone

local PICK_RADIUS      = 22
local BUTTON_SLOP      = 8
local LIFT             = 44     -- points a held piece floats above the finger
local LIFT_RATE        = 40     -- 1/s
local SNAP_STICKINESS  = 0.2    -- cells of advantage the current target keeps
local DROP_REACH       = 1      -- cells from the drawn centre a drop may land
local TWITCH_TIME      = 0.12   -- a pick-up this short and small was a sloppy tap
local TWITCH_DIST      = 14

-- What the player means at the end of a gesture counts for more than its last moment
local SURE_TIME        = 0.10   -- a target held this long was meant,
local GRACE_TIME       = 0.08   -- and stays meant this long after the finger slips off it,
local GRACE_DIST       = 0.85   -- if the piece is still this near to it, in cells,
local NEW_TIME         = 0.06   -- unless the new target has been held this long
local NEW_DIST         = 0.25   -- or was hit this squarely
local AWAY_DIST        = 28     -- a piece taken this far, in points,
local HOME_DIST        = 12     -- and brought back this near to where the finger went down
local HOME_TIME        = 0.10   -- for this long goes home; it leaves again beyond HOME_LEAVE
local HOME_LEAVE       = 18
local TRASH_DEPTH      = 10     -- how far into the dock a piece must be to be deleted,
local TRASH_TIME       = 0.18   -- or for how long
local ARROW_REACH      = 21     -- a touch this near to a turning arrow is on it,
local ARROW_MIDDLE     = 29     -- or this near to its middle
local ON_ARROW         = 9      -- and here it can't be meant for anything else
local HANDLE_REACH     = 24     -- a touch this near to the middle of a handle is on it
local ARROW_MISS       = 37     -- a tap this near to its middle was meant for it
local ARROW_AGAIN      = 0.35   -- and the second one in this time turns the piece
local TOUCHES_PIECE    = 0.32   -- but this near to another piece, in cells, it is that piece
local TAP_TURN_TIME    = 0.16   -- a drag of an arrow shorter than this and TWITCH_DIST is a tap
local FLICK_ANGLE      = math.rad(35)    -- a turn let go of this far on, still moving this fast,
local FLICK_SPEED      = math.rad(240)   -- goes on to the next quarter
local FLICK_TIME       = 0.07
local MAX_SPIN         = math.rad(135)   -- quick taps don't wind a piece up further than this

local SNAP_EVERY       = 0.095  -- squares passed under a piece, for the ear and the hand alike

local ZOOM_IN_CS       = 48
local ZOOM_TIME        = 0.14
local CROWD_CS         = 34     -- below this size, a tap between two pieces zooms in instead of guessing
local CROWD_MARGIN     = 10     -- how much nearer one piece must be to be a clear choice
local EDGE_ZONE        = 48
local EDGE_SPEED       = 520    -- points per second at full depth
local EDGE_DELAY       = 0.15   -- so passing through the edge on the way to the dock doesn't pan
local EDGE_RAMP        = 0.15
local CATCH_SPEED      = 60     -- touching a board gliding faster than this only stops it

local ANIM_TIME        = 0.25
local MIRROR_TIME      = 0.065
local SETTLED          = 0.40   -- after so long the circle of the levels has come to rest, and something else may move
local LOCK_TIME        = 1.2    -- how long the rings that are missing for a level stay bright
local SWIPE_EDGE       = 16     -- a finger that lands this near to the left edge and
local SWIPE_DIST       = 40     -- moves this far to the right goes back
local SWIPE_STRAY      = 10
local FLIP_START       = 16     -- on the levels, a finger that goes this far across isn't tapping any more,
local FLIP_DIST        = 40     -- and this far takes it to the next chapter
local SPIN_START       = 7      -- on the circle of the levels it turns that, from this far on
local SPIN_MIDDLE      = 30     -- too near to its middle to tell which way a finger goes
local TWICE            = 0.3    -- a second tap on the same place this soon plays the level that has just turned away from there
local LOOKED           = 12     -- how many small boards of levels are kept to be looked at again

local soundOn = true
-- A tap that slipped has been heard and felt as a pick-up already. So it is nothing but that, unless it
-- changes something: that is heard as well
local slipped = false
local QUIET = { tray = true, select = true, deselect = true }
-- What the hand has another name for
local FELT = { delete = "gone", ratchet = "notch" }

-- For the ear alone: what nobody's finger has done
local function hear(name, kind, config) if soundOn then Sounds.play(name, kind, config) end end

-- kind, config: the piece it is about, or the color for "color". felt: what it is for the hand, if not the same
local function play(name, kind, config, felt)
    if slipped and QUIET[name] then return end
    hear(name, kind, config)
    if not slipped then Haptics.play(felt or FELT[name] or name, kind, config) end
end

local function copyConfig(c)
    local copy = {}
    for k, v in pairs(c or {}) do
        if type(v) == "table" then
            local sub = {}
            for i, w in ipairs(v) do sub[i] = w end
            v = sub
        end
        copy[k] = v
    end
    return copy
end

local function sameCell(a, x, y)
    return a ~= nil and a.x == x and a.y == y
end

-- Stored as 1 or 0
local PREF_KEYS = { sound = "sound", shapes = "shapes", calm = "reduce_motion", haptics = "haptics" }
-- The player's own board; what is open: "level:" and an id, or "mine", which is that board;
-- the levels that are solved; the controls used so far
local BOARD_KEY, OPEN_KEY, DONE_KEY, KNOWN_KEY = "board", "open", "solved", "known"
local PUZZLE_KEY = "puzzle"              -- the id of the level that was open last, also while the player's own board is
local CAMERA_KEY = "camera"              -- where that board was seen from, see CF:_saveCamera
local UNVEILED_KEY = "unveiled"          -- the pieces of the sandbox that the title has shown
local OPENED_KEY = "opened"              -- the chapter that has just opened, until the levels have shown it
local BEHIND = #Levels.CHAPTERS + 1      -- the page of the endless puzzles, as if it were a chapter

-- Every level keeps the player's changes under its own name, so opening one never touches the
-- player's own board
local function levelKey(level) return BOARD_KEY .. "_level_" .. level.id end
-- A small board of a level, as the player left it
local function asLeft(level)
    local saved = Save.get(levelKey(level))
    return Mini.ofLevel(level, type(saved) == "string" and saved ~= "" and saved or nil)
end

-- Lists of names are kept as "a,b,c"
local function loadSet(key)
    local set = {}
    for name in tostring(Save.get(key) or ""):gmatch("[%w_]+") do set[name] = true end
    return set
end

local function saveSet(key, set)
    local names = {}
    for name in pairs(set) do names[#names + 1] = name end
    table.sort(names)
    Save.set(key, table.concat(names, ","))
end

-- Whoever has asked the phone for less motion has it from the first picture. A choice made in the game counts for more
local function calmly()
    local chosen, system = Save.get(PREF_KEYS.calm), love.system
    if chosen ~= nil then return chosen == 1 end
    local ok, less = pcall(function() return system.prefersReducedMotion() end)
    return ok and less == true
end

local function loadPrefs()
    local prefs = {
        sound  = Save.get(PREF_KEYS.sound) ~= 0,
        shapes = Save.get(PREF_KEYS.shapes) == 1,
        calm   = calmly(),
        haptics = Save.get(PREF_KEYS.haptics) ~= 0,
        effects = tonumber(Save.get("effects")) or 1,          -- strength of what is only there to feel good
    }
    soundOn = prefs.sound
    Haptics.setOn(prefs.haptics)
    return prefs
end

-- Lifecycle -------------------------------------------------------------------

-- Something went wrong, see love.errorhandler in main.lua. How often in a row, and where: "2 level:wall", or "menu"
-- for all that isn't the board itself. There may be no scene yet
local CRASHED_KEY, SAFE = "crashed", 10          -- seconds in the same place without a mistake, until it is forgotten
local function crashes()
    local n, where = tostring(Save.get(CRASHED_KEY) or ""):match("^(%d+) (.+)$")
    return tonumber(n) or 0, where
end
local function place(self) return self and self.view and not self.view.screen and Save.get(OPEN_KEY) or "menu" end
function CF.crashed(self)
    local n, where = crashes()
    local here = place(self)
    Save.set(CRASHED_KEY, (where == here and n + 1 or 1) .. " " .. here)
end

-- Twice in a row at the same board: it may be what is on it, so that is put aside, and the board is as it was at first.
-- Nothing is thrown away: it is still in the file. In the menus it may be the small board of the puzzle, or else the player's own
function CF:_putAside()
    local n, where = crashes()
    self.wrong, self.well = where, 0
    if n < 2 then return end
    local puzzle = Save.get(PUZZLE_KEY)
    local what = where ~= "menu" and where or n >= 4 and "mine" or puzzle and "level:" .. puzzle
    -- An endless puzzle comes back as it was from the save: there the board itself is what has to go. Its small board is in the menus as well
    for _, id in ipairs(Endless.IDS) do if where == "level:" .. id or where == "menu" and n == 3 then
        Endless.drop(id)
        if where == "menu" then Save.set(BOARD_KEY .. "_level_" .. id, "") end          -- and what the player had put on it
    end end
    if what then
        local key = what == "mine" and BOARD_KEY or BOARD_KEY .. "_" .. what:gsub(":", "_")
        local board = Save.get(key)
        if type(board) == "string" and board ~= "" then Save.set("aside_" .. key, board) end
        Save.set(key, "")
    end
    if where ~= "menu" or n >= 4 then Save.set(CRASHED_KEY, ""); self.wrong = nil end
end

-- The game starts. Somebody new is in the first level at once. Whoever comes back sees the title,
-- one tap from their board.
-- Up to build 189 some pieces of these levels belonged to the board that are the player's now, on the same squares: a board
-- begun then would come with them where they have to go. So those begin anew, once
local MAPS_KEY, MAPS, REBUILT = "maps", 190, { "blink", "round", "onebeam" }
local function beginAnew()
    if Save.get(MAPS_KEY) == MAPS then return end
    local solved = loadSet(DONE_KEY)
    for _, id in ipairs(REBUILT) do
        local key = levelKey(Levels.get(id))
        if not solved[id] and Save.get(key) then Save.set(key, "") end
    end
    Save.set(MAPS_KEY, MAPS)
end

function CF:start()
    self:_putAside()
    beginAnew()
    Endless.begin(loadSet(DONE_KEY))
    local open = Save.get(OPEN_KEY)
    -- Someone left their own board open before it had to be earned: it waits for them, and they go on with the puzzles
    if open == "mine" and not Sandbox.isOpen(loadSet(DONE_KEY)) then
        open = "level:" .. (Levels.get(Save.get(PUZZLE_KEY)) or Levels.current(loadSet(DONE_KEY))).id
        Save.set(OPEN_KEY, open)
    end
    local back = type(open) == "string" and open ~= "" or next(loadSet(DONE_KEY)) or next(loadSet(KNOWN_KEY))
    self:load(back and "title" or nil)
end

-- The endless puzzle that is there now in one difficulty, by its id; nil if that has none for this player
function CF:_endless(id) return Endless.isOpen(self.solved, id) and Endless.get(id, Sandbox.known(self.solved)) or nil end

-- Puts the board that is open on the table. screen: what to show instead for now
function CF:load(screen)
    local sw, sh = Screen.w, Screen.h
    self.solved, self.known = loadSet(DONE_KEY), loadSet(KNOWN_KEY)
    local open = Save.get(OPEN_KEY)
    if type(open) ~= "string" or open == "" then open = "level:" .. Levels.LIST[1].id end        -- someone new
    -- Something that isn't there: on to where they are in the levels
    local id = open:match("^level:(.+)$")
    self.level = Levels.get(id) or self:_endless(id)
    if open ~= "mine" and not self.level then
        self.level = Levels.current(self.solved)
        open = "level:" .. self.level.id
    end
    Save.set(OPEN_KEY, open)
    -- An endless puzzle is a place beside the levels: where the player is in those stays as it was
    local aside = self.level and self.level.endless
    if aside then Endless.playing(self.level.id) end
    self.puzzle = not aside and self.level or Levels.get(Save.get(PUZZLE_KEY)) or Levels.current(self.solved)
    Save.set(PUZZLE_KEY, self.puzzle.id)

    self.grid = Grid.new()
    self.types = nil                -- the pieces in the tray, if not all of them
    local saved = Save.get(self:_boardKey())
    self.changed = type(saved) == "string" and saved ~= ""
    self.touched = false            -- has the player changed anything since it was opened?
    if self.level then
        self.types = {}
        for _, t in ipairs(Layout.TRAY_TYPES) do
            if Levels.read(self.level).give[t] then self.types[#self.types + 1] = t end
        end
        Levels.lay(self.level, self.grid)
        self.changed = Levels.fill(self.level, self.grid, self.changed and saved or nil)
    else
        self.grid.room = Sandbox.ROOM
        Board.decode(saved, self.grid)
    end
    local layout = self:_layout(sw, sh)
    self.cam      = Camera.new(layout, self.grid.gridW, self.grid.gridH, self.grid.room)
    if not self.level then self:_placeCamera() else self:_showAround() end
    self.gestures = Gestures.new(self)

    self.held           = nil    -- finger and lift state behind view.drag
    self.solverDirty    = true
    self.byPlayer       = false  -- is it because the player changed something? See CF:_findMixes
    self.machine        = nil    -- the board as compiled by the solver
    self.owed           = 0      -- time the glass hasn't caught up with yet
    self.steady         = Steady.new()
    self.ahead          = Steady.new()      -- the same for what would be, see _foresee
    self.lastSnapSound  = -1
    self.goals          = self.level and Goals.new(self.grid.holes) or nil
    self.swipe          = nil    -- a finger that came in from the left edge
    self.flip           = nil    -- one that may be turning to another chapter: { id, x, y, on }
    self.spin           = nil    -- one that may be turning the circle of the levels: { id, x, y, last, total, on, caught }
    self.lastRing       = nil    -- the last tap on a level there: { t, x, y }

    self.view = {
        layout = layout, cam = self.cam, grid = self.grid,
        beams = {}, time = 0,
        configs = {
            SOURCE   = { color = "R", dir = "E" },
            MIRROR   = { orient = "NW" },
            ORB      = { outputs = { "N", "E" } },
            PRISM    = { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" },
            BOOSTER  = { feedFace = "N", passFace = "W", exitFace = "E" },
            WALL     = {},
        },
        selected = nil, armed = nil, pressed = nil, pressedCell = nil, drag = nil,
        anims = {},
        screen = screen,         -- "title" | "levels" | "settings", or nil while playing
        dial = self.view and self.view.dial,     -- the chapter on the levels screen, see CF:_dial
        door = nil, other = nil, -- the small boards on the title, see CF:_doors
        puzzle = { def = self.puzzle, number = Levels.number(self.puzzle) },     -- the level that is open, or was last
        pieces = Sandbox.pieces(self.solved),    -- those of the sandbox
        unveil = nil,            -- what is new on the title, see sandbox.lua
        opened = nil,            -- a chapter that has just opened, on the levels screen: { chapter, t }, see home.lua
        give = nil,              -- the control that was just used gives: { x, y, id, t }, see grip.lua
        modal = nil,             -- the glass that asks, see modal.lua
        canReset = false,
        prefs = loadPrefs(),
        goals = self.goals,      -- follows the rings of a level
        won = nil,               -- { quiet, chapter, t } once the level is solved, until the player changes something. t: since when
        canHint = false,         -- is there anything to hint at?
        canSkip = false,         -- is it an endless puzzle that isn't solved?
        touching = false,        -- is there a finger on the screen, wherever it is?
        tapped = false,          -- has one come down since the last frame, even where there is nothing?
        hand = nil,              -- what a hand that shows something is doing, see snippets.lua
        solved = self.solved,    -- ids of solved levels
    }
    if Renderer.enter and not self.opening then Renderer.enter(self.view) end
    self.view.known = self.known
    Sounds.init()
    Sounds.pause(false)
    Sounds.board()
    Haptics.cancel()
    Sounds.setVolume(soundOn and 1 or 0)
    if self.level then self:_beginLevel() end
    if screen == "title" then self:_doors() end
end

-- The player has used a control, so coach.lua needn't explain it any more
function CF:_learn(what)
    local l = self.view and self.view.level
    if l and l.did and not l.did[what] then          -- in this level: see ui.lua. To select a piece is only half of flipping it
        l.did[what] = true
        if what ~= "select" then l.spent = 0 end
    end
    if self.level and self.level.endless then return false end          -- what the levels have to show stays theirs
    if self.known[what] then return false end
    self.known[what] = true
    saveSet(KNOWN_KEY, self.known)
    return true
end

function CF:_layout(sw, sh)
    local layout = Layout.compute(sw, sh, self.grid.gridW, self.grid.gridH, self.types, not self.types and Sandbox.pieces(self.solved) or nil)
    Layout.pages(layout, Endless.isOpen(self.solved))
    return layout
end

-- The player's own board is seen from where it was left: "x,y,size", the square in the middle of the screen, counted
-- in squares from the corner, and points for a square, 0 being all of it. On a screen of another size the same square is
-- in the middle again.
function CF:_saveCamera()
    local x, y, cs = self.cam:view()
    Save.set(CAMERA_KEY, ("%.2f,%.2f,%.2f"):format(x, y, cs))
end

-- The first time, a piece is as large as on a level of middle size, so many squares across, and what has been built is in the
-- middle, or the middle of the board. If more has been built than fits, it is seen from further away
local ACROSS, WIDEST = 8.86, 560
function CF:_placeCamera()
    local cam, p = self.cam, self.cam.play
    local x, y, cs = tostring(Save.get(CAMERA_KEY) or ""):match("^(-?[%d.]+),(-?[%d.]+),([%d.]+)$")
    x, y, cs = tonumber(x), tonumber(y), tonumber(cs)
    -- 0 is from a build whose board was 16 by 20: all of that could be seen
    if x and y and cs then return cam:place(x, y, cs > 0 and cs or cam.homeCs) end
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for key in pairs(self.grid.cells) do
        local gx, gy = key:match("^(-?%d+),(-?%d+)$")
        gx, gy = tonumber(gx), tonumber(gy)
        x0, y0, x1, y1 = math.min(x0, gx), math.min(y0, gy), math.max(x1, gx), math.max(y1, gy)
    end
    if x1 < x0 then x0, y0, x1, y1 = 1, 1, self.grid.gridW, self.grid.gridH end
    cs = math.min(p.w, WIDEST) / ACROSS
    if next(self.grid.cells) then cs = math.min(cs, p.w / (x1 - x0 + 2), p.h / (y1 - y0 + 2)) end
    cam:place((x0 + x1 - 1) / 2, (y0 + y1 - 1) / 2, math.max(cs, cam.minCs))
end

-- A level begins with its map. If the player left a piece on the squares around that, it is seen from as far away as that takes
function CF:_showAround()
    local grid, cam, out = self.grid, self.cam, 0
    for key in pairs(grid.cells) do
        local x, y = key:match("^(-?%d+),(-?%d+)$")
        x, y = tonumber(x), tonumber(y)
        out = math.max(out, 1 - x, 1 - y, x - grid.gridW, y - grid.gridH)
    end
    if out > 0 then cam:place(grid.gridW / 2, grid.gridH / 2, math.min(cam.homeCs, cam.play.w / (grid.gridW + 2 * out), cam.play.h / (grid.gridH + 2 * out))) end
end

-- Levels ------------------------------------------------------------------------

function CF:_beginLevel()
    local level, view = self.level, self.view
    view.level = {
        def = level, number = Levels.number(level), fixed = Levels.read(level).fixed,
        left = Levels.left(level, self.grid),
        did = {}, spent = 0,     -- what the player has done in it, as in known, and how long ago the last new thing of that was
        asked = 0,               -- how often the hint button was used. The rest belongs to the hints: see CF:_hint
        edited = 0,              -- when the board was changed last
        right = false,           -- is all there? Then it only has to run. put: since when the Block lies there that has to be taken off again
        stage = nil,             -- how far the hints are: "idea", "ways" or "piece"
        snippet = nil,           -- a small machine that plays the idea, see snippets.lua
        ways = nil,              -- the ways light has to come to the rings
        near = nil,              -- the answer they lead to, see CF:_closest
        goal = nil,              -- the piece of it that is shown now: x, y, type, config, spot
        picture = nil,           -- that piece is there but set wrong: { from, to }
        show = nil,              -- what a hand shows about it: { key, cells, to, at }
    }
    self:_checkRight()
end

-- Something that has to be answered first. The board runs on under it. It can be answered at once: the
-- tap that asked is over, so it can't answer as well.
-- It shows the board as it is, and as it would be
function CF:_ask(kind)
    self:_letGo()
    play("button")
    local modal, text = { kind = kind }, Board.encode(self.grid)
    if self.level then
        modal.now, modal.after = Mini.ofLevel(self.level, text, self.goals), Mini.ofLevel(self.level)
        modal.now.clip, modal.after.clip = true, true
    else modal.now, modal.after = Mini.ofBoard(text), Mini.ofBoard(text, true) end
    self.view.modal = modal
    self.view.armed = nil
end

-- What the title shows: always the puzzle the player was at last, which goes on running there while the real one
-- waits as it was left; and the player's own board, once it is earned. What is new about that is unveiled now, and
-- counts as shown from here on, whatever happens
function CF:_doors()
    local view, text = self.view, Board.encode(self.grid)
    local open = Sandbox.isOpen(self.solved)
    view.pieces = Sandbox.pieces(self.solved)
    local shown = loadSet(UNVEILED_KEY)
    view.unveil = Sandbox.news(self.solved, shown)
    if view.unveil then
        for _, kind in ipairs(view.unveil.pieces) do shown[kind] = true end
        saveSet(UNVEILED_KEY, shown)
        if view.unveil.whole then play("unlock") end
        if view.prefs.calm then view.unveil.t = math.huge end          -- it is simply there
    end
    view.door = self.level == self.puzzle and Mini.ofLevel(self.level, text, self.goals) or asLeft(self.puzzle)
    view.door.time = view.time
    local own = text
    if self.level then own = Save.get(BOARD_KEY) or "" end          -- nothing has been built there yet
    view.other = (open or not self.level) and Mini.ofBoard(own) or nil
end

function CF:_answer(id)
    self.view.modal = nil
    if id == "cancel" then return play("back") end
    self:_reset()
end

function CF:_win()
    local view, id, endless = self.view, self.level.id, self.level.endless
    local again = (endless or self.solved[id]) and not self.touched      -- opened as it was left, solved
    if view.pressed == "hint" or view.pressed == "skip" or tostring(view.pressed):find("^tray") then self:_letGo() end         -- what was under the finger is gone
    view.won = { quiet = again, t = view.time }
    view.selected, view.armed = nil, nil
    self:_endHints()
    if not endless and not self.solved[id] then self:_count(id) end
    if not again then
        local r = view.layout.next
        view.won.score = Finale.compose(self.grid, self.goals, { x = r.x + r.w / 2, y = r.y + r.h / 2 }, self.machine)
        view.won.score.events[#view.won.score.events].chapter = view.won.chapter and true or nil
        -- And the last one of all, whichever that is
        view.won.last = view.won.chapter and true or nil
        for _, level in ipairs(Levels.LIST) do if not self.solved[level.id] then view.won.last = nil end end
        view.won.played = 0
    end
    self:_saveBoard()
    Save.soon()                     -- not all in this picture: it is the one everybody looks at
end

-- A level is solved for the first time: it counts, and what comes of that
function CF:_count(id)
    local chapter = Levels.chapterOf(Levels.number(self.level))
    local closed = Levels.CHAPTERS[chapter + 1] and not Levels.chapterOpen(chapter + 1, self.solved)
    local ends = not Endless.isOpen(self.solved)
    self.solved[id] = true
    saveSet(DONE_KEY, self.solved)
    if closed and Levels.chapterOpen(chapter + 1, self.solved) then Save.set(OPENED_KEY, chapter + 1) end
    Endless.begin(self.solved)
    if ends and Endless.isOpen(self.solved) then Save.set(OPENED_KEY, BEHIND) end          -- that was the last level: behind it the endless puzzles begin
    -- The last one that was missing in a chapter: its ten rings, see finale_view.lua
    if Levels.solvedIn(chapter, self.solved) == Levels.PER_CHAPTER then self.view.won.chapter = chapter end
end

-- The board plays itself, see finale.lua: whatever has come is heard and felt now. Nobody has to wait for the end of it
local LATE = 0.2         -- after a phone call, say, nothing is made up for
function CF:_perform()
    local won = self.view.won
    local score = won and won.score
    while score and score.events[won.played + 1] and self.view.time >= won.t + score.events[won.played + 1].t do
        won.played = won.played + 1
        local e = score.events[won.played]
        if self.view.time - won.t - e.t < LATE then
            if soundOn then Sounds.perform(e) end
            Haptics.perform(e)
        end
    end
end

-- Hints -------------------------------------------------------------------------

local TURN_OVER = 0.7    -- seconds the Block has to lie there that is taken off again; both boards that remember have turned over after 0.65
local PATIENCE  = 16     -- a board that is right is solved by itself long before. If not, something is odd: hints again

-- One step for every tap: the idea, as a small machine of its own or as the way light has to come to the rings;
-- in the first chapter that way in any case; then the square that matters next; then the piece, and so on piece by piece.
-- A machine that was sent away comes back first.
-- The bulb rings once, for the first of them. After that something new is only a touch, and nothing new is silent
function CF:_hint()
    local l = self.view.level
    if not self:_canHint() then return end
    if Levels.lost(self.level, self.grid) then self:_endHints(); return self:_ask("reset") end          -- nothing else leads on
    local stage, snippet, ways, goal, spot, show = l.stage, l.snippet, l.ways, l.goal, l.goal and l.goal.spot, l.show
    l.asked = l.asked + 1
    self:_nextHint()
    if not stage then play("hint")
    elseif stage ~= l.stage or snippet ~= l.snippet or ways ~= l.ways or goal ~= l.goal or spot ~= (l.goal and l.goal.spot) or show ~= l.show then play("step") end
end

function CF:_nextHint()
    local l, view = self.view.level, self.view
    local idea, stage, snippet, ways = Snippets.OF[self.level.id] or "back", l.stage, l.snippet, l.ways          -- an endless puzzle has no small machine
    if not stage or stage == "idea" and idea ~= "back" and not snippet then return self:_showIdea() end
    l.snippet = nil
    local chapter = Levels.chapterOf(l.number)
    if l.stage == "idea" and idea ~= "back" and chapter == 1 then
        l.stage, l.ways = "ways", Snippets.ways(self.level, self.grid, view.time)
        return
    end
    -- With a way of the player's own out there, no answer that is known here would be of any help: the idea, and the ways to the
    -- rings. Whoever has seen both and asks again is stuck all the same, and is led like everybody else
    local near = self:_closest(l.near)
    if near.own then
        if l.stage ~= "ways" and not l.ways then
            self:_endHints()
            l.stage, l.ways = "ways", Snippets.ways(self.level, self.grid, view.time)
            return
        end
        l.led = true; near = self:_closest(l.near)
    end
    local first = l.stage ~= "piece"
    l.stage, l.ways = "piece", nil
    if l.goal then
        l.goal.spot = nil                   -- nothing new until that one is there
    else
        l.near = near
        self:_checkRight(true)              -- a Block that is there already does its work from now on
        local p = l.near.next
        if p then l.goal = { x = p.x, y = p.y, type = p.type, config = p.config, spot = first or nil, t = view.time }
        elseif not l.near.lift and not next(l.near.extra) then                       -- all is right: begin again
            if stage ~= "idea" then return self:_showIdea() end
            l.stage, l.snippet, l.ways, l.near = stage, snippet, ways, nil           -- or go on, if that is where it is
            return
        end
    end
    self:_followHint()
end

function CF:_showIdea()
    local l, view = self.view.level, self.view
    local idea = Snippets.OF[self.level.id] or "back"
    self:_endHints()
    view.selected, view.armed = nil, nil
    l.stage = "idea"
    if idea == "back" then l.ways = Snippets.ways(self.level, self.grid, view.time) else l.snippet = Snippets.new(idea) end
end

function CF:_endHints()
    local l = self.view.level
    l.stage, l.snippet, l.ways, l.near, l.goal, l.picture, l.show = nil, nil, nil, nil, nil, nil, nil
end

-- The answer that hints lead to, and what is next on the way there. The only place that chooses.
-- last: what this gave before. Returns, as Levels.closest does:
--   next: the piece that comes next, nil if all are there. there: the player's piece on that square, if any.
--   from: { x, y } of a piece on the board to take for it, if the tray has none. extra: a set of "x,y", pieces that
--   aren't part of the answer. lift: the Block that has done its work and has to be taken off again
-- own: light comes to a piece beyond the map, unless the player wants to be led in spite of it
function CF:_closest(last)
    local near, l = Levels.closest(self.level, self.grid, last), self.view.level
    if not near.own then l.led = nil elseif l.led then near.own = nil end
    return near
end

local function sameCells(a, b)
    for key in pairs(a) do if not b[key] then return false end end
    for key in pairs(b) do if not a[key] then return false end end
    return true
end

-- What goes with a hint on the board as it is now: a picture, or a hand that takes a piece up. After every
-- change, and after every tap on the bulb.
function CF:_followHint()
    local l, view = self.view.level, self.view
    if l.near.own then return self:_endHints() end
    local near, p = l.near, l.near.next
    if l.goal and not (p and p.x == l.goal.x and p.y == l.goal.y) then l.goal = nil end         -- it is there, or there is a better way
    if l.goal then l.goal.type, l.goal.config = p.type, p.config end
    local was, there = l.show, near.there
    l.show, l.picture = nil, nil
    if near.lift then              -- once the machine has turned over; until then there is that to see
        l.show = { key = "back", cells = { [near.lift.x .. "," .. near.lift.y] = true }, at = view.time + TURN_OVER }
    elseif l.goal and not l.goal.spot then
        if there and there.type == p.type then l.picture = { from = there, to = p }
        elseif there then l.show = { key = "room", cells = { [p.x .. "," .. p.y] = true }, at = view.time }
        elseif near.from then l.show = { key = "bring", cells = { [near.from.x .. "," .. near.from.y] = true }, to = p, at = view.time } end
    elseif not p and next(near.extra) then          -- where a step only has to do its work, not before it had the time to
        l.show = { key = "back", cells = near.extra, at = view.time + (near.waits and TURN_OVER or 0) }
    end
    -- The same as before goes on as it was
    local now = l.show
    if was and now and was.key == now.key and sameCells(was.cells, now.cells)
        and (not now.to or sameCell(was.to, now.to.x, now.to.y)) then l.show = was end
end

-- Where a board is right and only has to run there is nothing to hint at. That depends on the pieces alone, not on
-- the light, so it can't flicker. Only called when a piece has changed.
function CF:_checkRight(asked)
    local l, near = self.view.level, self.view.level.near
    if not asked then l.edited = self.view.time end
    local n, all, lift = 0, Levels.read(self.level).solution, Levels.read(self.level).lift
    local block = false                                    -- is the Block on the board that has to be taken off again?
    for key, cell in pairs(self.grid.cells) do
        if not l.fixed[key] then
            if lift and cell.type == lift.type then block = true else n = n + 1 end
        end
    end
    if lift and not near and n >= #all - 1 then near = self:_closest() end          -- one that is built without hints counts as well
    l.right = n == #all
    for _, p in ipairs(all) do l.right = l.right and Levels.same(p, self.grid:get(p.x, p.y)) end
    if near and near.all and not next(near.extra) and (lift or not near.next) then l.right = true end       -- another answer
    if lift then                   -- right once the Block has done its work and is gone, not only somewhere else
        local all, there = l.right, Levels.same(lift, self.grid:get(lift.x, lift.y))
        l.right = all and not block and l.put ~= nil and self.view.time - l.put >= TURN_OVER
        l.put = all and there and (l.put or self.view.time) or nil
    end
    -- Where the order counts, the pieces alone don't say it: the glass has to hold what the last step was for
    if self.level.steps and Levels.step(self.level, self.grid) <= #self.level.steps then l.right = false end
end

-- In a level where the order counts it is the glass that says how far somebody is, and it changes a moment after the piece: then hints go on
function CF:_watchSteps()
    local l = self.view.level
    if l.stage and Levels.lost(self.level, self.grid) then self:_endHints() end          -- what is shown leads nowhere any more
    local step = Levels.step(self.level, self.grid)
    if step == l.step then return end
    l.step = step
    self:_checkRight(true)
    if l.near then
        l.near = self:_closest(l.near)
        self:_followHint()
    end
end

function CF:_canHint()
    local l = self.view.level
    return l ~= nil and not self.view.won and (not l.right or self.view.time - l.edited > PATIENCE)
end

-- Forgets whatever finger is on the screen
function CF:_letGo()
    self.swipe, self.flip, self.spin = nil, nil, nil
    if self.view.dial then
        self.view.dial.drag = nil
        Dial.release(self.view.dial, true)
    end
    self.gestures:cancel()
end

-- Another app takes over: a call, a notification. This is the last chance to save.
function CF:focus(focused)
    if focused then
        Sounds.pause(false)
        if self.view and self.view.prefs then self.view.prefs.calm = calmly() end          -- it may have been changed in the phone's settings meanwhile
        return
    end
    self:_letGo()
    Sounds.pause(true)
    Haptics.stop()
    self:_flush()
end

function CF:onResize(w, h)
    if w <= 0 or h <= 0 then return end          -- a window that is put away
    self:_letGo()
    self.view.layout = self:_layout(w, h)
    self.cam:resize(self.view.layout)
end

function CF:_boardKey() return self.level and levelKey(self.level) or BOARD_KEY end

-- A level nobody has changed isn't saved, so it starts fresh every time
function CF:_saveBoard()
    if not self.level then self:_saveCamera() end
    if self.level and not self.changed then return end
    Save.set(self:_boardKey(), Board.encode(self.grid))
end

-- Puts another board on the table: "level:" and an id, or "mine"
function CF:_open(what)
    self:_saveBoard()
    Save.set(OPEN_KEY, what)
    self.opening = true
    self:load()
    self.opening = nil
end

-- Past an endless puzzle, solved or not: it is gone, with all that was built on it, and the next one is there
function CF:_onward()
    local id = self.level.id
    Endless.next(id, Sandbox.known(self.solved))
    self.changed = false                         -- so nothing of it is saved any more
    Save.set(self:_boardKey(), "")
    self:_open("level:" .. id)
end

function CF:_canSkip() return self.level ~= nil and self.level.endless == true and not self.view.won end

function CF:_isOn(what)
    return what == (self.level and "level:" .. self.level.id or "mine")
end

-- Writes everything now. Saving usually waits a moment, which the app may not have left, and
-- the glass has changed since the last edit.
function CF:_flush()
    self:_saveBoard()
    Save.flush()
end

-- To "title", "levels", "settings" or "about" behind them, or back to the board with nil. The board keeps everything
-- meanwhile: its zoom, what is selected and what the glass holds. What comes up can be touched at once,
-- whatever still fades. Only fingers that are down already do nothing any more: see CF:_letGo.
function CF:_goto(screen)
    local view = self.view
    if screen == view.screen then return end
    self:_letGo()
    self.cam:stop()
    view.lock, view.armed = nil, nil
    self:_endEffects()
    if view.won and view.won.score then view.won.score, view.won.quiet = nil, true end       -- it is over, and its light is home
    if not view.screen then self:_saveBoard(); Save.soon() end           -- not all in this picture
    if screen == "settings" and view.screen ~= "about" then self.parent = view.screen end
    view.opened = nil
    if screen == "levels" and view.screen ~= "settings" then
        self.minis = {}
        Layout.pages(view.layout, Endless.isOpen(self.solved))
        local beside = self.level and self.level.endless          -- they are behind the last chapter
        view.dial = self:_dial(beside and BEHIND or Levels.chapterOf(Levels.number(self.puzzle)), nil, not view.prefs.calm)
        -- A chapter that has opened since the last time shows itself, once. It counts as shown when it does, not before
        local new = Save.get(OPENED_KEY)
        if (Levels.CHAPTERS[new] or new == BEHIND and Endless.isOpen(self.solved)) and not Levels.allOpen then view.opened = { chapter = new, t = -SETTLED } end
    end
    view.screen, view.unveil = screen, nil
    if screen == "title" then self:_doors() end
end

-- One step back: from a board to its chapter, or from the sandbox to the title, and from there on
-- to the title. It is where the game starts, so there is nothing before it.
function CF:_back()
    local view = self.view
    if view.modal then return self:_answer("cancel") end
    if view.screen == "title" then return end
    play("back")
    if view.screen == "about" then self:_goto("settings")
    elseif view.screen == "settings" then self:_goto(self.parent)
    else self:_goto(not view.screen and self.level and "levels" or "title") end
end

-- A chapter on the levels screen: { chapter, pick, open, mini, turned, drag }, and how its circle is turned, see
-- dial.lua. pick: the level at the arrow, at first the one the player was at if it is here, or else the next to
-- solve. mini: its board as it was left, nil if it is closed. turned: 1 if it came after an earlier chapter, -1 after
-- a later one. drag: how far a finger is pulling at it. swing: show that it turns.
function CF:_dial(chapter, turned, swing)
    if chapter > #Levels.CHAPTERS then return self:_doorsOfEndless(chapter, turned) end
    local first, here = (chapter - 1) * Levels.PER_CHAPTER + 1, Levels.number(self.puzzle)
    local pick = Levels.chapterOf(here) == chapter and here or nil
    local dial = { chapter = chapter, open = pick ~= nil or Levels.chapterOpen(chapter, self.solved), turned = turned }
    for n = first, first + Levels.PER_CHAPTER - 1 do
        if not self.solved[Levels.LIST[n].id] then pick = pick or n end
    end
    dial.pick = pick or first
    Dial.start(dial, dial.pick - first + 1, swing and dial.open)
    dial.mini = dial.open and self:_look(dial.pick) or nil
    return dial
end

-- The page behind the chapters is only there once it is open. It has no circle: { chapter, endless, open, turned, pick, mini, drag }. endless: for the id of each
-- difficulty whether it has a puzzle for this player. pick: the one that was played last, or else the first. mini: the board that waits there
function CF:_doorsOfEndless(chapter, turned)
    local dial = { chapter = chapter, endless = {}, open = true, turned = turned, pick = Endless.last() }
    for _, id in ipairs(Endless.IDS) do
        dial.endless[id] = self:_endless(id) ~= nil
    end
    if not dial.endless[dial.pick or ""] then
        dial.pick = nil
        for _, id in ipairs(Endless.IDS) do dial.pick = dial.pick or dial.endless[id] and id or nil end
    end
    local level = dial.pick and self:_endless(dial.pick)
    if level then
        dial.mini = level == self.level and Mini.ofLevel(level, Board.encode(self.grid), self.goals) or asLeft(level)
        dial.mini.time = self.view.time
    end
    return dial
end

function CF:_isLevelOpen(n) return self.puzzle == Levels.LIST[n] or Levels.isOpen(n, self.solved) end

-- The small board of a level, or nil if it is closed. The last ones are kept, so that turning back and forth
-- makes nothing new
function CF:_look(n)
    if not self:_isLevelOpen(n) then return nil end
    self.minis = self.minis or {}
    local kept, level = self.minis, Levels.LIST[n]
    for i, one in ipairs(kept) do
        if one.n == n then
            table.remove(kept, i)
            table.insert(kept, one)
            return one.mini
        end
    end
    local mini = level == self.level and Mini.ofLevel(level, Board.encode(self.grid), self.goals) or asLeft(level)
    mini.time = self.view.time
    kept[#kept + 1] = { n = n, mini = mini }
    if #kept > LOOKED then table.remove(kept, 1) end
    return mini
end

-- Another level is at the arrow, and its board in the middle, at once
function CF:_pick(n)
    local d, time = self.view.dial, self.view.dial.mini and self.view.dial.mini.time
    d.pick, d.mini, self.view.lock = n, self:_look(n), nil
    if d.mini then d.mini.time = time or d.mini.time end          -- light never starts over
end

local function firstOf(dial) return (dial.chapter - 1) * Levels.PER_CHAPTER end

-- A tap on a ring turns it to the arrow, and counts at once: its board is there while it is still on its way. One on
-- the ring at the arrow plays it
function CF:_tapRing(i, x, y)
    local d, last, now = self.view.dial, self.lastRing, self.gestures.clock
    local twice = last and x and now - last.t <= TWICE and math.abs(x - last.x) <= PICK_RADIUS and math.abs(y - last.y) <= PICK_RADIUS
    self.lastRing = x and { t = now, x = x, y = y } or nil
    if twice or firstOf(d) + i == d.pick then return self:_level(d.pick) end
    Dial.go(d, i)
    d.aim = true
    self:_pick(firstOf(d) + i)
    if self:_isLevelOpen(d.pick) then self:_tooth()
    else self:_level(d.pick) end                                  -- it says no, and shows why
end

-- One tooth, for the ear, the hand and the arrow, for every level that comes to the middle, and for nothing else
function CF:_tooth()
    play("ratchet", nil, nil, "pick")
    self.view.dial.tooth = 0
end

-- The level at the arrow is the one in the middle, unless the circle is on its way to a ring that was tapped: that one
-- is there already, and what goes by meanwhile is nothing
function CF:_notches()
    local d = self.view.dial
    Dial.notches(d)
    local n = firstOf(d) + Dial.wrap(d.notch)
    if d.aim or n == d.pick then return end
    self:_pick(n)
    self:_tooth()
end

function CF:_updateDial(dt)
    local d = self.view.dial
    if not d or not d.open or d.endless then return end
    if d.tooth then d.tooth = d.tooth + dt end
    local rests = Dial.update(d, dt, self.view.prefs.calm)
    self:_notches()
    if not rests then return end
    local byHand = not d.aim and d.how ~= "open"
    d.aim = nil
    if byHand and not self:_isLevelOpen(d.pick) then self.view.lock = { t = LOCK_TIME } end
end

function CF:_turnTo(chapter)
    local view = self.view
    if chapter < 1 or chapter > (Endless.isOpen(self.solved) and BEHIND or BEHIND - 1) or chapter == view.dial.chapter then return end
    play("button")
    if view.opened and view.opened.chapter == chapter then Save.set(OPENED_KEY, nil) end        -- they are on their way already. Anybody else is shown it the next time
    view.lock, view.opened, self.spin, self.flip = nil, nil, nil, nil          -- a finger that rests on the circle turned the one before
    view.dial = self:_dial(chapter, chapter > view.dial.chapter and 1 or -1)
end

-- Is there anything to undo by resetting?
function CF:_canReset()
    if self.level then return self.changed end
    if self.view.drag and self.view.drag.from then return false end          -- the tray is a bin now, and one is enough
    return next(self.grid.cells) ~= nil
end

function CF:_togglePref(name)
    local prefs = self.view.prefs
    prefs[name] = not prefs[name]
    self:_endEffects()
    if name == "sound" then
        soundOn = prefs.sound
        Sounds.setVolume(soundOn and 1 or 0)
    elseif name == "haptics" then
        Haptics.setOn(prefs.haptics)
        Haptics.play("drop", "ORB")          -- this is what there is to feel
    end
    Save.set(PREF_KEYS[name], prefs[name] and 1 or 0)
end

-- Raw input -------------------------------------------------------------------

-- A finger that comes in from the left edge goes back a step if it moves on to the right. Until
-- that is clear the gestures don't hear of it, so the board doesn't move along.
function CF:_edgeSwipe(x, y)
    if x > SWIPE_EDGE or not self.gestures:isIdle() or self.view.layout.turned then return false end
    if self.view.modal then return true end
    if self.view.screen == "title" then return false end
    local kind = self:hit(x, y)
    return kind == nil or kind == "board"
end

-- It wasn't one: the finger did what it did
function CF:_noSwipe()
    local s = self.swipe
    self.swipe = nil
    if s then self.gestures:down(s.id, s.x, s.y, false, s.t) end
end

-- On the levels screen a finger on the circle turns it. One that catches it on its way after a flick only stops it
function CF:_spinDown(id, x, y)
    local view, d = self.view, self.view.dial
    if view.screen ~= "levels" or not d.open or d.endless or self.spin or self.flip or view.layout.turned or not self.gestures:isIdle() then return false end
    if not Layout.onDial(view.layout, x, y) then return false end
    local c = view.layout.dial
    self.spin = { id = id, x = x, y = y, last = math.atan2(y - c.y, x - c.x), total = 0, caught = Dial.coasts(d) }
    if self.spin.caught then Dial.hold(d) end
    return true
end

-- Is this finger doing that? Then it isn't tapping anything
function CF:_spinMove(id, x, y)
    local s = self.spin
    if not s or s.id ~= id then return false end
    local d, c = self.view.dial, self.view.layout.dial
    if not s.on then
        if (x - s.x) ^ 2 + (y - s.y) ^ 2 < SPIN_START ^ 2 then return false end
        s.on, d.aim, self.lastRing = true, nil, nil
        self.gestures:cancel()
        if not s.caught then Dial.hold(d) end
    end
    if (x - c.x) ^ 2 + (y - c.y) ^ 2 < SPIN_MIDDLE ^ 2 then return true end
    local a = math.atan2(y - c.y, x - c.x)
    s.total, s.last = s.total + (a - s.last + math.pi) % (2 * math.pi) - math.pi, a
    Dial.turn(d, s.total)
    self:_notches()
    return true
end

-- still: it was taken away, or nothing is to go on by itself
function CF:_spinUp(id, still)
    local s = self.spin
    if not s or s.id ~= id then return false end
    self.spin = nil
    if not s.on and not s.caught then return false end
    self.gestures:cancel()
    Dial.release(self.view.dial, still or not s.on or self.view.prefs.calm)
    self:_notches()
    return true
end

-- Is a finger turning something? Then another one does nothing
function CF:_isTurning() return self.spin and (self.spin.on or self.spin.caught) or self.flip and self.flip.on end

-- On the levels screen a finger that goes across takes the chapter along, and lets the next one in
function CF:_flipDown(id, x, y)
    local ready = self.view.screen == "levels" and not self.flip and self.gestures:isIdle()
    if ready and not self.spin and not self.view.layout.turned then self.flip = { id = id, x = x, y = y } end
end

-- Is this finger doing that? Then it isn't tapping anything
function CF:_flipMove(id, x, y)
    local f = self.flip
    if not f or f.id ~= id then return false end
    local dx = x - f.x
    if not f.on then
        if math.abs(dx) < FLIP_START or math.abs(dx) < math.abs(y - f.y) * 1.5 then return false end
        f.on = true
        self.gestures:cancel()
    end
    self.view.dial.drag = dx
    return true
end

function CF:_flipUp(id)
    local f = self.flip
    if not f or f.id ~= id then return false end
    self.flip = nil
    if not f.on then return false end
    local dial = self.view.dial
    local dx = dial.drag
    dial.drag = nil
    if math.abs(dx) >= FLIP_DIST then self:_turnTo(dial.chapter + (dx < 0 and 1 or -1)) end
    return true
end

-- A finger comes down. Is another one turning something? Then it does nothing. If it is the same again, it had left without a word
function CF:_tooMany(id)
    if self:_isTurning() then
        if (self.spin or self.flip).id ~= id then return true end
        self:_letGo()
    end
    if self.spin and self.spin.id == id then self.spin = nil end
    if self.flip and self.flip.id == id then self.flip = nil end
end

-- A double tap on a button that opens something else: the second one was meant for that as well, and not for what is there now. Without this it skips a
-- puzzle nobody has seen, turns to another chapter or flips a Mirror. Only for these: after Back and in the next level a quick tap is meant, and the first one
-- on any screen counts if it is somewhere else
local OPENS = { levels = true, resume = true, door = true, other = true, middle = true, skip = true }
local AGAIN_TIME, AGAIN_DIST = 0.30, 30
CF.clock = 0                                  -- seconds since the game was opened. brought: the last button that opened something, and when
function CF:_again(x, y)
    local b = self.brought
    local again = b ~= nil and self.clock - b.t < AGAIN_TIME and math.abs(x - b.x) < AGAIN_DIST and math.abs(y - b.y) < AGAIN_DIST
    if not again then self.brought = nil end          -- a finger that has been somewhere else meanwhile knows what it does
    return again
end

function CF:touchpressed(id, x, y)
    if self:_again(x, y) then return end
    Haptics.prepare()
    self.view.tapped = true
    if self.swipe then self:_noSwipe() end
    if self:_tooMany(id) then return end
    if self:_edgeSwipe(x, y) then self.swipe = { id = id, x = x, y = y, t = self.gestures.clock }
    else
        if not self:_spinDown(id, x, y) then self:_flipDown(id, x, y) end
        self.gestures:down(id, x, y, false)
    end
end

function CF:touchmoved(id, x, y)
    local s = self.swipe
    if s and s.id == id then
        local dx, dy = x - s.x, math.abs(y - s.y)
        if dx >= SWIPE_DIST and dx > dy * 2 then
            self.swipe = nil
            self:_back()
            return
        elseif dy <= SWIPE_STRAY and dx >= -SWIPE_STRAY then return end
        if dx > dy * 2 then return end
        self:_noSwipe()
    end
    if not self:_spinMove(id, x, y) and not self:_flipMove(id, x, y) then self.gestures:move(id, x, y) end
end

function CF:touchreleased(id, x, y)
    if self.swipe and self.swipe.id == id then self:_noSwipe() end
    self:_spinMove(id, x, y)
    if self:_spinUp(id) then return end
    if self:_flipMove(id, x, y) and self:_flipUp(id) then return end
    if self.flip and self.flip.id == id then self.flip = nil end
    self.gestures:up(id, x, y)
end

-- iOS took the finger away, which is not the same as lifting it: nothing is dropped, deleted or tapped
function CF:touchcancelled(id)
    if self.swipe and self.swipe.id == id then self.swipe = nil end
    if self.flip and self.flip.id == id then
        self.flip = nil
        if self.view.dial then self.view.dial.drag = nil end
    end
    self:_spinUp(id, true)
    self.gestures:cancelled(id)
end

function CF:mousepressed(x, y, button, istouch)
    if istouch or button ~= 1 or self:_again(x, y) then return end
    self.view.tapped = true
    if self:_tooMany("mouse") then return end
    if not self:_spinDown("mouse", x, y) then self:_flipDown("mouse", x, y) end
    self.gestures:down("mouse", x, y, true)
end

function CF:mousemoved(x, y, _, _, istouch)
    if istouch then return end
    self.mouseX, self.mouseY = x, y
    if not self:_spinMove("mouse", x, y) and not self:_flipMove("mouse", x, y) then self.gestures:move("mouse", x, y) end
end

function CF:mousereleased(x, y, button, istouch)
    if istouch or button ~= 1 then return end
    self:_spinMove("mouse", x, y)
    if self:_spinUp("mouse") then return end
    if self:_flipMove("mouse", x, y) and self:_flipUp("mouse") then return end
    if self.flip and self.flip.id == "mouse" then self.flip = nil end
    self.gestures:up("mouse", x, y)
end

function CF:wheelmoved(_, dy)
    local view = self.view
    if not dy or dy == 0 or view.screen or view.modal or view.layout.turned or not self.gestures:isIdle() then return end
    local area = view.layout.play
    local x = self.mouseX or area.x + area.w / 2
    local y = self.mouseY or area.y + area.h / 2
    if not Layout.hit(area, x, y) then return end
    self.cam:zoomAt(x, y, self.cam:targetCs() * 1.15 ^ dy, 0.08)
end

-- Escape, or the back button of a phone that has one. First it calls off what the player is in the middle of
function CF:back()
    local busy = self.view.drag or self.view.turn or self.view.adjust
    self:_letGo()
    if not busy then self:_back() end
end

-- On a keyboard
function CF:deleteSelected()
    local s = self:_selectedPiece() and self.view.selected
    if s and not self.view.screen and not self.view.modal and self.gestures:isIdle() then self:_delete(s.x, s.y) end
end

-- Hit testing -----------------------------------------------------------------

-- Exact rects win over slop, so neighbours can't steal each other's touches.
-- What there is to touch on a screen, in one list for each layout
local function screenButtons(L, screen)
    L.buttons = L.buttons or {}
    local all = L.buttons[screen]
    if all then return all end
    if screen == "title" then all = { L.resume, L.levels, L.gear, L.door, L.other }
    elseif screen == "settings" then all = { L.back, L.info, unpack(L.toggles) }
    elseif screen == "about" then all = { L.back, unpack(L.pages) }
    else
        all = { L.back, unpack(screen == "levels" and { L.middle } or { L.waits, unpack(L.doors) }) }
        for _, r in ipairs(L.chapters) do all[#all + 1] = r end
        if L.endless.there then all[#all + 1] = L.endless end
    end
    L.buttons[screen] = all
    return all
end
local function rectAt(rects, x, y)
    for _, r in ipairs(rects) do
        if Layout.hit(r, x, y) then return r end
    end
    for _, r in ipairs(rects) do
        if Layout.hit(r, x, y, BUTTON_SLOP) then return r end
    end
    return nil
end

-- Pieces and cells hidden behind the HUD or dock can't be what the player means.
function CF:_inView(gx, gy)
    local px, py = self.cam:cellCentre(gx, gy)
    return Layout.hit(self.view.layout.play, px, py, self.cam.cs * 0.25)
end

-- Returns the piece's cell, and whether a neighbour was nearly as close.
function CF:_pieceAt(x, y)
    local gx, gy = self.cam:toCell(x, y)
    local exact = self.grid:get(gx, gy) ~= nil
    -- An armed tap is aimed at an empty cell, so don't pull it to a neighbour.
    if self.view.armed then
        if exact then return gx, gy end
        return nil
    end

    local reach = math.ceil(PICK_RADIUS / self.cam.cs)
    local best, second, bx, by = PICK_RADIUS, math.huge, nil, nil
    for cy = gy - reach, gy + reach do
        for cx = gx - reach, gx + reach do
            if self.grid:get(cx, cy) and self:_inView(cx, cy) then
                local px, py = self.cam:cellCentre(cx, cy)
                local d = math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
                if d <= best then
                    if bx then second = best end
                    best, bx, by = d, cx, cy
                elseif d < second then
                    second = d
                end
            end
        end
    end
    if exact then bx, by = gx, gy end
    return bx, by, bx ~= nil and second <= PICK_RADIUS and second - best < CROWD_MARGIN
end

function CF:hit(x, y)
    local view = self.view
    local L = view.layout
    if L.turned then return nil end
    if view.modal then                -- only the glass can be touched, and next to it means no
        if not Layout.hit(L.ask.panel, x, y) then return "button", { x = 0, y = 0, w = L.sw, h = L.sh, id = "cancel" } end
        local r = rectAt(L.ask, x, y)
        if r then return "button", r end
        return nil
    elseif view.screen then
        local d = view.screen == "levels" and view.dial
        local r = rectAt(screenButtons(L, d and d.endless and "endless" or view.screen), x, y)
        if d and d.open and not d.endless and Layout.onDial(L, x, y) then
            -- Where it comes to rest, once it is nearly there: that is what a finger is aimed at. Or else where it is now
            local nearly = not d.held and math.abs(d.to - d.at) < 0.6
            r = nearly and Layout.ringAt(L, d.to, x, y) or Layout.ringAt(L, d.at, x, y) or r
        end
        if r and not (r == L.other and not view.other) then return "button", r end           -- nothing is there before it is earned
        return nil
    end
    if Layout.hit(L.play, x, y) then
        -- The selected piece comes first, and what is around it: nothing under an arrow or a color can take the touch.
        -- On the piece itself a finger can take it along, and a tap on an Orb is for one of its sides
        local s, g = view.selected, Layout.gripOf(view)
        if g and math.max(math.abs(x - g.x), math.abs(y - g.y)) <= g.h then
            return "piece", { x = s.x, y = s.y, side = g.sides and Layout.sideAt(g, x, y) or nil }
        end
        local control, data = self:_gripAt(x, y)
        if control then return control, data end
        local gx, gy, crowded = self:_pieceAt(x, y)
        -- A level's own pieces can't be picked up: a finger there moves the board
        if gx and not self:_isFixed(gx, gy) then return "piece", { x = gx, y = gy, crowded = crowded } end
        return "board"
    elseif y < L.play.y then
        -- What isn't there isn't in the way of the one beside it either
        local r = rectAt({ L.home, self:_canReset() and L.reset or L.home, self:_canHint() and L.hint or L.home,
            self:_canSkip() and L.skip or L.home }, x, y)
        if r then return "button", r end
    elseif view.level and view.level.snippet then
        return "button", { x = 0, y = L.strip.y, w = L.sw, h = L.sh - L.strip.y, id = "snippet" }
    else
        local on = Layout.nextOf(view)
        on = on and Layout.hit(on, x, y) and on or nil
        -- As long as the tray is only just making room, whoever reaches for a piece they see there gets it
        if on and L.aside == 1 then return "button", on end
        local r = rectAt(L.tray, x, y)
        if r and self:_left(r.type) > 0 and (not on or Layout.hit(r, x, y)) then return "tray", r end
        if on then return "button", on end
    end
    return nil
end

-- How far the finger is from the middle of the piece or ring under it, if that is another one than the selected one
function CF:_toOther(s, x, y)
    local gx, gy = self.cam:toCell(x, y)
    if (gx == s.x and gy == s.y) or not (self.grid:get(gx, gy) or self.grid:getHole(gx, gy)) then return nil end
    local px, py = self.cam:cellCentre(gx, gy)
    return math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
end

-- What of the selected piece's grip is here? "turn" and { way }, or "handle" and { id }.
-- The third result is a turning arrow that was only just missed: 1 clockwise, -1 the other.
function CF:_gripAt(x, y)
    local g, s = Layout.gripOf(self.view), self.view.selected
    if not g then return nil end
    local other = self:_toOther(s, x, y)
    local id, near = Layout.handleAt(g, x, y, other)
    local best, way, missed = math.huge, nil, nil
    for w = -1, g.cw and 1 or -2, 2 do
        local a = w > 0 and g.cw or g.ccw
        local middle = math.sqrt((g.x + math.cos(a) * g.r - x) ^ 2 + (g.y + math.sin(a) * g.r - y) ^ 2)
        -- The nearest point of the curve itself
        local off = (math.atan2(y - g.y, x - g.x) - a + math.pi) % (2 * math.pi) - math.pi
        off = w * math.max(-TurnArrow.BACK, math.min(TurnArrow.TIP, w * off))
        local curve = math.sqrt((g.x + math.cos(a + off) * g.r - x) ^ 2 + (g.y + math.sin(a + off) * g.r - y) ^ 2)
        if (curve <= ARROW_REACH or middle <= ARROW_MIDDLE) and curve < best then best, way = curve, w end
        if middle <= ARROW_MISS then missed = missed or w end
    end
    -- Right on an arrow it is that, also where the bolt of a Boost would land
    if id and near <= best + 4 and best > ON_ARROW then return "handle", { id = id } end

    local toPiece = math.sqrt((g.x - x) ^ 2 + (g.y - y) ^ 2)
    if way and toPiece >= best then return "turn", { way = way } end
    return nil, nil, not way and not (other and other < TOUCHES_PIECE * self.cam.cs) and toPiece > self.cam.cs * 0.5 and missed or nil
end

function CF:_isFixed(x, y) return self.level ~= nil and Levels.isFixed(self.level, x, y) end

-- How many of a piece the player still has: a number in a level, no limit in the sandbox
function CF:_left(objType) return self.level and self.view.level.left[objType] or math.huge end

function CF:canPinch(x, y)
    return not self.view.screen and Layout.hit(self.view.layout.play, x, y)
end

function CF:inside(_, rect, x, y)
    return Layout.hit(rect, x, y, BUTTON_SLOP)
end

function CF:leftTray(_, y)
    return y < self.view.layout.dock.y
end

-- Gesture callbacks -------------------------------------------------------------

function CF:press(kind, data)
    local view = self.view
    if view.level and not (data and data.id == "hint") then view.level.snippet = nil end        -- a touch anywhere sends it away
    if kind == "turn" or kind == "handle" then self.cam:hold() end      -- it stays put meanwhile
    if kind == "turn" then
        view.pressed = data.way > 0 and "turn_cw" or "turn_ccw"
        return
    elseif kind == "handle" then
        view.pressed = data.id
        return
    elseif kind == "piece" then
        local cell = self.grid:get(data.x, data.y)
        view.pressed = "cell"
        if not (self.level and cell and cell.type == "WALL") then view.pressedCell = data end          -- there is nothing about a Block that a tap could change
    elseif kind ~= "board" then
        if kind == "tray" and view.gone and not view.gone.back then view.gone = nil end    -- the slot takes over from the bin
        view.pressed = data.id
        if data.id == "next" then play("next_down") end
    end
    self.caughtGlide = false
    if kind == "piece" or kind == "board" then
        self.caughtGlide = self.cam:speed() > CATCH_SPEED
        self.cam:stop()
        if data and data.side and not self.caughtGlide then view.pressed = data.side end
    end
end

function CF:unpress()
    self.view.pressed, self.view.pressedCell = nil, nil
end

function CF:tap(kind, data, x, y)
    if kind == "turn" then
        local s = self.view.selected
        if s then self:_rotate(s.x, s.y, data.way) end
    elseif kind == "handle" then
        self:_handle(data.id)
    elseif kind == "button" then
        local screen, level = self.view.screen, self.level
        self:_button(data.id, x, y)
        local opens = OPENS[data.id] or data.id:find("^endless_") or data.id == "next" and self.view.screen
        if opens and (self.view.screen ~= screen or self.level ~= level) then self.brought = { x = x, y = y, t = self.clock } end
    elseif kind == "tray" then
        self.view.selected = nil
        self.view.armed = self.view.armed ~= data.type and data.type or nil
        play(self.view.armed and "tray" or "deselect", data.type, self.view.configs[data.type])
    elseif self.caughtGlide then
        return
    elseif kind == "piece" then
        if data.crowded and self.cam:targetCs() < CROWD_CS and not sameCell(self.view.selected, data.x, data.y) then
            self:_zoom(x, y, ZOOM_IN_CS)
        else
            self:_tapPiece(data.x, data.y, data.side)
        end
    else
        self:_tapBoard(x, y)
    end
end

-- side: of the selected Orb, if one is meant
function CF:_tapPiece(x, y, side)
    if not self.grid:get(x, y) then return end
    local before = self.view.selected
    if side then return self:_handle(side) end
    -- There is only one thing to a Mirror, and to a Block of the player's own board: so they needn't be selected first. On a solved
    -- board they do, or a stray tap would take the win away
    local kind = self.grid:get(x, y).type
    local right = self.view.won or self.view.level and self.view.level.right          -- solved, or just opened as it was left and about to be
    if kind == "MIRROR" and not right or kind == "WALL" and not self.level then
        if not self.level and self.cam:targetCs() < self.cam.homeCs * 0.9 then          -- too small to have been meant
            local cx, cy = self.cam:cellCentre(x, y)
            return self:_zoom(cx, cy, ZOOM_IN_CS)
        end
        self:_select(x, y)
        if kind == "WALL" then self.view.selected = nil end
        return self:_change(x, y)
    end
    if sameCell(before, x, y) then return self:_change(x, y) end
    self:_select(x, y)
    if self.view.selected then
        self:_learn("select")
        play("select")
    elseif before then play("deselect") end
end

-- A tap on the piece that is selected, on a Mirror or a Block at once: a Mirror flips, a Block changes
-- between glass and steel, the bolt of a Boost goes across, and a Light and a Prism turn. An Orb has only sides. A Boost turns by its arrows
-- alone, or whoever just misses the bolt would turn it instead
function CF:_change(x, y)
    local cell = self.grid:get(x, y)
    if cell.type == "BOOSTER" then self:_handle("bolt")
    elseif cell.type ~= "WALL" then
        self:_rotate(x, y)
    else
        self:_configure(x, y, { look = cell.config.look ~= "steel" and "steel" or nil })
        self:_animate(x, y, { scale = 0.85 })
        play("look", cell.type, cell.config)
    end
end

function CF:_tapBoard(x, y)
    local view = self.view
    local gx, gy = self.cam:toCell(x, y)
    if not view.armed then
        -- A near miss of a turning arrow doesn't take the arrows away, and trying again works
        local _, _, missed = self:_gripAt(x, y)
        if missed and not self.grid:get(gx, gy) and not self.grid:getHole(gx, gy) then
            local last, s = view.nudge, view.selected
            view.nudge = { way = missed, t = view.time }
            if last and last.way == missed and view.time - last.t <= ARROW_AGAIN then
                view.nudge = nil
                self:_rotate(s.x, s.y, missed)
            end
            return
        end
        local ring = self.grid:getHole(gx, gy)
        local px, py = self:_pieceAt(x, y)
        if px and not ring and self:_isFixed(px, py) then
            view.selected, view.lockMark = nil, { x = px, y = py, t = view.time }
            self.listen = view.lockMark          -- it can't be moved, but its machine answers like any other
            play("reject")
        elseif view.selected then
            view.selected = nil
            play("deselect")
        end
        return
    end
    if not self.grid:isInBounds(gx, gy) then return end
    if self:_left(view.armed) == 0 then
        view.armed = nil
    elseif self:_isFree(gx, gy) then
        local kind = view.armed
        self:_place(gx, gy, kind, view.configs[kind])
        self:_select(gx, gy)
        self:_animate(gx, gy, { scale = 0.5 })
        play("drop", kind, view.configs[kind])
    else self:_refuse(gx, gy) end
end

-- A piece can't go here: amber corners say where, however it was tried
function CF:_refuse(x, y)
    self.view.refused = { x = x, y = y, t = self.view.time }
    play("reject")
end

-- With reduced motion it is simply there
-- cs: nil for back to where the board started. The player's own only gets as small as that, or it would take them away
-- from what they have built
function CF:_zoom(x, y, cs)
    local time = self.view.prefs.calm and 0.001 or ZOOM_TIME
    if self.cam:isPlace() then cs = cs or self.cam.homeCs end
    if cs then self.cam:zoomAt(x, y, cs, time) else self.cam:goHome(time) end
end

function CF:doubleTap(x, y)
    if self.view.armed then return false end
    local gx, gy = self:_pieceAt(x, y)
    if gx and self:_isFixed(gx, gy) then return false end       -- an attempt to turn it, not to zoom
    local _, _, missed = self:_gripAt(x, y)
    if missed or self.caughtGlide or self.grid:getHole(self.cam:toCell(x, y)) then return false end
    local cam = self.cam
    local near, cs = math.max(ZOOM_IN_CS, cam.homeCs * 1.5), cam:targetCs()
    if cam:isPlace() then                        -- far, all of it, near again: so one finger is enough to see everything
        self:_zoom(x, y, cs > cam.homeCs * 1.15 and cam.homeCs or cs > cam.minCs * 1.15 and cam.minCs or near)
    else self:_zoom(x, y, not cam:isZoomed() and near or nil) end
    return true
end

function CF:panStart(x, y)        self.cam:panStart(x, y) end
function CF:panMove(dx, dy, x, y) self.cam:panMove(dx, dy, x, y) end
function CF:panEnd()              self.cam:panEnd() end
function CF:gestureCancel()       self.cam:release() end
function CF:pinchStart(...)       self.cam:pinchStart(...) end
function CF:pinchMove(...)        self.cam:pinchMove(...) end

-- Turning -----------------------------------------------------------------------

-- Dragging a turning arrow: the piece follows the finger round, and takes on each new
-- position as it gets nearest to it, so the light answers while you turn.
-- view.turn: { x, y, angle } how far the piece is drawn off its real position, and total,
-- how far the finger has gone round.
function CF:turnStart(data, x0, y0, x, y)
    local s, g = self.view.selected, Layout.gripOf(self.view)
    if not g then return end
    if data.id then return self:_adjustStart(data.id, s, g, x0, y0, x, y) end
    self.view.turn = { x = s.x, y = s.y, grip = g, angle = 0, total = 0, quarters = 0, last = math.atan2(y0 - g.y, x0 - g.x),
        x0 = x0, y0 = y0, far = 0, age = 0, trail = {}, way = data.way, config = copyConfig(self.grid:get(s.x, s.y).config) }
    self.view.anims[s.x .. "," .. s.y] = nil
    self:turnMove(x, y)
end

function CF:turnMove(x, y)
    if self.view.adjust then return self:_adjustMove(x, y) end
    local t = self.view.turn
    if not t then return end
    t.far = math.max(t.far, math.sqrt((x - t.x0) ^ 2 + (y - t.y0) ^ 2))
    local cx, cy = t.grip.x, t.grip.y
    if (x - cx) ^ 2 + (y - cy) ^ 2 < 100 then return end       -- too close to the middle to tell
    local a = math.atan2(y - cy, x - cx)
    t.total = t.total + (a - t.last + math.pi) % (2 * math.pi) - math.pi
    t.last = a
    -- A little past halfway, so it doesn't flicker between two positions
    local quarter = math.pi / 2
    while t.total - t.quarters * quarter > quarter * 0.58 do self:_quarter(1) end
    while t.total - t.quarters * quarter < -quarter * 0.58 do self:_quarter(-1) end
    t.angle = t.total - t.quarters * quarter
end

-- free: the finger has let go, so it goes on by itself, as after a tap
function CF:_quarter(way, free)
    local t = self.view.turn
    t.quarters = t.quarters + way
    self:_turnConfig(t.x, t.y, way)
    play(free and "rotate" or "ratchet")
end

-- Remembers where the finger was over the last moments, to know a flick from a stop
function CF:_updateTurn(dt)
    local t = self.view.turn
    if not t then return end
    t.age = t.age + dt
    t.trail[#t.trail + 1] = { age = t.age, total = t.total }
    while #t.trail > 2 and t.age - t.trail[2].age >= FLICK_TIME do table.remove(t.trail, 1) end
end

function CF:turnEnd()
    if self.view.adjust then return self:_adjustEnd() end
    local t = self.view.turn
    if t and t.far < TWITCH_DIST and t.age < TAP_TURN_TIME then
        self.view.turn = nil                     -- the finger slipped during a tap
        self:_rotate(t.x, t.y, t.way)
        return
    end
    if t and t.trail[1] and math.abs(t.angle) > FLICK_ANGLE then
        local speed = (t.total - t.trail[1].total) / math.max(1 / 60, t.age - t.trail[1].age)
        local way = t.angle > 0 and 1 or -1
        if speed * way > FLICK_SPEED then
            self:_quarter(way, true)
            t.angle = t.angle - way * math.pi / 2
        end
    end
    self.view.turn = nil
    if t and self.grid:get(t.x, t.y) then self:_animate(t.x, t.y, { angle = t.angle }) end
end

-- Called off: it goes back to how it was, the shorter way round
function CF:turnCancel()
    if self.view.adjust then return self:_adjustCancel() end
    local t = self.view.turn
    self.view.turn = nil
    if not t or not self.grid:get(t.x, t.y) then return end
    if t.quarters % 4 ~= 0 then self:_configure(t.x, t.y, t.config) end
    self:_animate(t.x, t.y, { angle = (t.total + math.pi) % (2 * math.pi) - math.pi })
end

-- Handles -----------------------------------------------------------------------

-- A handle can be tapped, or dragged: the bolt of a Boost across to the other side, the color of a
-- Source from one to the next. The piece changes meanwhile, so the light answers, and if the finger
-- goes back it is all as it was. Next to an Orb a finger can slide from one side to another: the one
-- it is on when it lifts changes, and none if it has left them.
-- view.adjust: { id, x, y, grip, at } id: nil while the finger is on no side. at: where the mark of the
-- bolt is, seen from the middle of the piece: from where it was on its own side to grip.to on the other, less than 0
function CF:_adjustStart(id, s, g, x0, y0, x, y)
    if g.sides then
        self.view.adjust = { id = id, x = s.x, y = s.y, grip = g }
        return self:turnMove(x, y)
    end
    local h
    for _, one in ipairs(g.handles) do if one.id == id then h = one end end
    self.view.adjust = { id = id, x = s.x, y = s.y, grip = g, x0 = x0, y0 = y0, far = 0,
        ux = math.cos(h.a), uy = math.sin(h.a), config = copyConfig(self.grid:get(s.x, s.y).config) }
    self:turnMove(x, y)
end

local function sameSetting(a, b) return a.feedFace == b.feedFace and a.color == b.color end

function CF:_adjustMove(x, y)
    local a = self.view.adjust
    if a.grip.sides then
        a.id = Layout.sideAt(a.grip, x, y, self:_toOther(a, x, y))
        return
    end
    a.far = math.max(a.far, math.sqrt((x - a.x0) ^ 2 + (y - a.y0) ^ 2))
    local want = a.config
    if a.id == "bolt" then
        -- The mark travels with the finger, along the frame's middle, and it goes over as the
        -- finger crosses the piece
        local at = (x - a.grip.x) * a.ux + (y - a.grip.y) * a.uy
        a.at = math.max(Layout.along(a.grip, a.grip.to, a.ux, a.uy), math.min(Layout.along(a.grip, a.grip.handles[1], a.ux, a.uy), at))
        if at < -4 or a.over and at < 4 then
            want = copyConfig(a.config)
            want.feedFace = Objects.Dir.opposite(want.feedFace)
        end
        a.over = want ~= a.config
    else
        local near = HANDLE_REACH + 6
        for _, h in ipairs(a.grip.handles) do
            local d = math.sqrt((h.x - x) ^ 2 + (h.y - y) ^ 2)
            if d < near then near, a.color = d, h.id:sub(-1) end
        end
        want = copyConfig(a.config)
        want.color = a.color or a.config.color
    end
    if not sameSetting(want, self.grid:get(a.x, a.y).config) then
        self:_configure(a.x, a.y, copyConfig(want))
        a.changed = true
        self:_give(a.x, a.y, a.id == "bolt" and "bolt" or "color_" .. want.color)
        if a.id == "bolt" then play("flip") else play("color", want.color) end
    end
end

function CF:_adjustEnd()
    local a = self.view.adjust
    self.view.adjust = nil
    if a.grip.sides then return a.id and self:_handle(a.id) end
    local now = self.grid:get(a.x, a.y).config
    if sameSetting(now, a.config) then
        if a.far < TWITCH_DIST and not a.changed then self:_handle(a.id) end     -- the finger slipped during a tap
        return
    end
    self:_learnHandle(a.id, a.config)
end

function CF:_adjustCancel()
    local a = self.view.adjust
    self.view.adjust = nil
    if a.grip.sides then return end
    if not sameSetting(self.grid:get(a.x, a.y).config, a.config) then self:_configure(a.x, a.y, a.config) end
end

-- What the player has found out by using a handle. before: how the piece was set
function CF:_learnHandle(id, before)
    local face = id:match("^out_([NESW])$")
    if face then self:_learn(table.concat(before.outputs):find(face) and "arrow_off" or "arrow_on")
    else self:_learn(id == "bolt" and "flip" or "color") end
end

-- The control that was used gives, and not the piece: the mark, or the frame around the color
function CF:_give(x, y, id) self.view.give = { x = x, y = y, id = id, t = self.view.time } end

-- A tap on a handle of the selected piece
function CF:_handle(id)
    local cell, s = self:_selectedPiece(), self.view.selected
    if not cell then return end
    local before, now = cell.config, copyConfig(cell.config)
    local face, color = id:match("^out_([NESW])$"), id:match("^color_([RGB])$")
    if face then now = CF._withArrow(before, face)
    elseif id == "bolt" then now.feedFace = Objects.Dir.opposite(now.feedFace)
    elseif color == before.color then return
    else now.color = color end
    self:_configure(s.x, s.y, now)
    self:_learnHandle(id, before)
    self:_give(s.x, s.y, id)
    if face then play(table.concat(before.outputs):find(face) and "close" or "open")
    elseif color then play("color", color)
    else play("flip") end
end

-- Dragging ----------------------------------------------------------------------

function CF:dragStart(kind, data, x0, y0, x, y, isMouse)
    local view = self.view
    self.cam:hold()
    if kind == "tray" and view.armed ~= data.type then view.armed = nil end
    local drag = { valid = false, overTrash = false }
    local cx, cy
    if kind == "piece" then
        local cell = self.grid:get(data.x, data.y)
        drag.type, drag.config, drag.glass = cell.type, cell.config, cell.glass
        drag.from = { x = data.x, y = data.y }
        cx, cy = self.cam:cellCentre(data.x, data.y)
        view.anims[data.x .. "," .. data.y] = nil
    else
        drag.type, drag.config = data.type, view.configs[data.type]
        cx, cy = data.x + data.w / 2, data.y + data.h / 2
    end
    view.drag = drag
    self.held = {
        kind = kind, data = data,
        x = x, y = y, x0 = x0, y0 = y0,
        -- Starts where the piece was, then eases to its place above the finger.
        ox = cx - x0, oy = cy - y0,
        lift = isMouse and 0 or -LIFT,
        age = 0, edgeTime = 0,
        far = math.sqrt((x - x0) ^ 2 + (y - y0) ^ 2),    -- the furthest the finger has been from where it went down
        nearHome = 0, home = false,      -- being brought back, and for how long
        inDock = 0,
        cell = nil, valid = false,       -- the target. What counts, and shows, is in view.drag: see CF:_meantCell
        since = 0, sure = nil,   -- since when the target is what it is, and the one before if it was meant
    }
    self:_aimDrag(true)
    play("lift", drag.type, drag.config)
end

function CF:dragMove(x, y)
    local held = self.held
    held.x, held.y = x, y
    local off = math.sqrt((x - held.x0) ^ 2 + (y - held.y0) ^ 2)
    held.far = math.max(held.far, off)
    if off > HOME_LEAVE then held.home = false end
    if off > HOME_DIST then held.nearHome = 0 end
    self:_aimDrag()
end

function CF:_isFree(x, y)
    if not self.grid:isInBounds(x, y) or self.grid:getHole(x, y) then return false end
    local drag = self.view.drag
    return self.grid:get(x, y) == nil or (drag ~= nil and sameCell(drag.from, x, y))
end

-- Below this a piece in hand is over the dock. In a level there is a strip between the board
-- and the dock, and most of it counts too, so that the finger needn't go down to the very edge.
function CF:_dropLine()
    local L = self.view.layout
    return L.dock.y - (L.strip and 22 or 0)
end

-- Where the piece would go if it were let go of now: that is what shows, and what can be heard and felt
function CF:_aimDrag(silent)
    local view, held = self.view, self.held
    local drag = view.drag
    local before = drag.cell
    self:_aim()
    drag.cell, drag.valid = self:_meantCell()
    if drag.valid then drag.overTrash = false end
    if not drag.valid or silent or held.home or before and sameCell(before, drag.cell.x, drag.cell.y) then return end
    if view.time - self.lastSnapSound < SNAP_EVERY then return end
    self.lastSnapSound = view.time
    play("snap", drag.type, drag.config)
end

-- Picks the free cell nearest to the drawn piece. The current one keeps a small
-- advantage so the target doesn't flicker on a boundary.
function CF:_aim()
    local view, held, cam = self.view, self.held, self.cam
    local drag, L = view.drag, view.layout
    drag.x, drag.y = held.x + held.ox, held.y + held.oy

    local before = held.cell
    local line = self:_dropLine()
    local overDock = drag.y >= line
    if not overDock then held.inDock = 0 end
    held.deep = overDock and (drag.y >= line + TRASH_DEPTH or held.inDock >= TRASH_TIME)
    drag.overTrash = drag.from ~= nil and held.deep and not held.home
    if held.home then
        held.cell, held.valid = { x = drag.from.x, y = drag.from.y }, true
        return
    end

    local bx, by, over = nil, nil, false
    if not overDock and drag.y >= L.play.y - cam.cs / 2 then
        local u, v = (drag.x - cam.x) / cam.cs + 0.5, (drag.y - cam.y) / cam.cs + 0.5
        local gx, gy = math.floor(u + 0.5), math.floor(v + 0.5)
        local best = math.huge
        for cy = gy - 1, gy + 1 do
            for cx = gx - 1, gx + 1 do
                if self:_isFree(cx, cy) and self:_inView(cx, cy) then
                    local d = math.sqrt((cx - u) ^ 2 + (cy - v) ^ 2)
                    if d <= DROP_REACH + 1e-6 then
                        if held.valid and sameCell(held.cell, cx, cy) then d = d - SNAP_STICKINESS end
                        -- Between equals, the one on the side the piece comes from
                        if drag.from then d = d + 0.0005 * math.sqrt((cx - drag.from.x) ^ 2 + (cy - drag.from.y) ^ 2) end
                        if d < best then best, bx, by = d, cx, cy end
                    end
                end
            end
        end
        if not bx and self.grid:isInBounds(gx, gy) and self:_inView(gx, gy) then
            bx, by, over = gx, gy, true
        end
    end

    local changed = not (bx and before and sameCell(before, bx, by))
    if changed then
        if before and held.valid and held.age - held.since >= SURE_TIME then held.sure = { cell = before, left = held.age } end
        held.since = held.age
    end
    if not bx then
        held.cell, held.valid = nil, false
        -- The finger itself is in the tray, and there is no square it could mean. Near the edge of the
        -- board there is one: the piece floats above the finger
        drag.overTrash = drag.from ~= nil and (drag.overTrash or held.y >= L.dock.y)
        return
    end
    held.valid = not over
    if changed then held.cell = { x = bx, y = by } end
end

local function edgePush(pos, lo, hi, zone)
    if pos < lo + zone then return math.min(1, (lo + zone - pos) / zone) end
    if pos > hi - zone then return -math.min(1, (pos - hi + zone) / zone) end
    return 0
end

function CF:_updateDrag(dt)
    local held, drag = self.held, self.view.drag
    if not held then return end
    held.age = held.age + dt
    if drag.y >= self:_dropLine() then held.inDock = held.inDock + dt end
    if drag.from and held.far >= AWAY_DIST and (held.x - held.x0) ^ 2 + (held.y - held.y0) ^ 2 <= HOME_DIST ^ 2 then
        held.nearHome = held.nearHome + dt
        held.home = held.home or held.nearHome >= HOME_TIME
    end
    local k = 1 - math.exp(-LIFT_RATE * dt)
    held.ox = held.ox - held.ox * k
    held.oy = held.oy + (held.lift - held.oy) * k
    drag.x, drag.y = held.x + held.ox, held.y + held.oy

    local p = self.view.layout.play
    local px, py = 0, 0
    if drag.y < p.y + p.h then
        local zone = self.cam:edgeZone(EDGE_ZONE)
        px = edgePush(drag.x, p.x, p.x + p.w, zone)
        py = edgePush(drag.y, p.y, p.y + p.h, zone)
    end
    if px == 0 and py == 0 then
        held.edgeTime = 0
    else
        held.edgeTime = held.edgeTime + dt
        local ramp = math.max(0, math.min(1, (held.edgeTime - EDGE_DELAY) / EDGE_RAMP))
        if ramp > 0 then
            local s = EDGE_SPEED * ramp * dt
            self.cam:nudge(px * math.abs(px) * s, py * math.abs(py) * s)
        end
    end
    self:_aimDrag()
end

function CF:_clearDrag()
    self.view.drag, self.held = nil, nil
end

-- Anim from where the piece was drawn to the cell it now belongs to.
function CF:_glideFrom(drag, x, y)
    local cx, cy = self.cam:cellCentre(x, y)
    self:_animate(x, y, {
        dx = (drag.x - cx) / self.cam.cs, dy = (drag.y - cy) / self.cam.cs, scale = 1.12,
    })
end

-- The square a piece is let go over. A finger often rolls a little as it lifts, so one that
-- was held for a while still counts for a moment after slipping off it.
function CF:_meantCell()
    local drag, held, cam = self.view.drag, self.held, self.cam
    local cell, sure = held.cell, held.sure
    if not sure or held.home or held.deep or held.age - sure.left > GRACE_TIME then return cell, held.valid end
    local u, v = (drag.x - cam.x) / cam.cs + 0.5, (drag.y - cam.y) / cam.cs + 0.5
    local function off(c) return math.sqrt((c.x - u) ^ 2 + (c.y - v) ^ 2) end
    local meant = held.valid and cell and (held.age - held.since >= NEW_TIME or off(cell) <= NEW_DIST)
    if meant or off(sure.cell) > GRACE_DIST or not self:_isFree(sure.cell.x, sure.cell.y) then return cell, held.valid end
    return sure.cell, true
end

function CF:dragEnd()
    self:_aimDrag(true)
    local view = self.view
    local drag, held = view.drag, self.held
    local from, cell = drag.from, drag.cell
    local twitch = held.age < TWITCH_TIME and held.far < TWITCH_DIST
    self:_clearDrag()

    if twitch then
        -- The finger slipped during a tap, so do what the tap would have done.
        if from then self:_glideFrom(drag, from.x, from.y) end
        slipped = true
        self:tap(held.kind, held.data, held.x0, held.y0)
        slipped = false
    elseif not from then
        if drag.valid then
            self:_place(cell.x, cell.y, drag.type, drag.config)
            self:_select(cell.x, cell.y)
            self:_glideFrom(drag, cell.x, cell.y)
            play("drop", drag.type, drag.config)
        else                                      -- back into the tray, where it came from
            view.gone = { type = drag.type, config = drag.config, x = drag.x, y = drag.y, t = view.time, back = true }
            if cell then self:_refuse(cell.x, cell.y) else play("seat", drag.type, drag.config) end
        end
    elseif drag.overTrash then
        self:_delete(from.x, from.y)
        view.gone = { type = drag.type, config = drag.config, glass = drag.glass, x = drag.x, y = drag.y, t = view.time }
    elseif not drag.valid or sameCell(from, cell.x, cell.y) then
        self:_glideFrom(drag, from.x, from.y)
        -- Only a square that is taken says no. Next to the board there is none, so it is just back
        if cell and not drag.valid then self:_refuse(cell.x, cell.y) else play("drop", drag.type, drag.config) end
    else
        self:_move(from, cell)
        self:_select(cell.x, cell.y)
        self:_glideFrom(drag, cell.x, cell.y)
        play("drop", drag.type, drag.config)
    end
end

function CF:dragCancel()
    local drag = self.view.drag
    self:_clearDrag()
    if drag and drag.from then self:_glideFrom(drag, drag.from.x, drag.from.y) end
end

-- Editing -------------------------------------------------------------------------

function CF:_selectedPiece()
    local s = self.view.selected
    return s and self.grid:get(s.x, s.y) or nil
end

-- A Block in a level is never selected: there is nothing to change about it
function CF:_select(x, y)
    local cell = self.level and self.grid:get(x, y)
    self.view.selected = not (cell and cell.type == "WALL") and { x = x, y = y } or nil
    self.view.armed = nil
end

-- What only lingers to feel good never outlives the next change, or the board
function CF:_endEffects()
    local view = self.view
    view.flick, view.gone, view.mixes, view.powers, view.refused, view.give = nil, nil, nil, nil, nil, nil
    Sounds.charge(nil)
    Haptics.cancel()
    if Renderer.endEffects then Renderer.endEffects(self.view) end
end

-- Call after every change to the board. x, y: where the hand was, and x0, y0 where it took the piece from
function CF:_edited(x, y, x0, y0)
    self.solverDirty, self.changed, self.touched, self.byPlayer = true, true, true, true
    self.hand = { { x = x, y = y }, x0 and { x = x0, y = y0 } or nil }
    self.view.edits = (self.view.edits or 0) + 1
    self:_endEffects()
    Sounds.edited()
    Haptics.edited()
    self:_saveBoard()
    if self.level then
        local view = self.view
        self.goals:reset()
        view.won = nil
        view.level.left = Levels.left(self.level, self.grid)
        if view.armed and self:_left(view.armed) == 0 then view.armed = nil end
        if view.level.near then
            view.level.near = self:_closest(view.level.near)
            self:_followHint()
        end
        self:_checkRight()
    end
end

function CF:_place(x, y, objType, config)
    local before = self:_exits(x, y)
    self.grid:place(x, y, { type = objType, config = copyConfig(config) })
    self:_edited(x, y)
    self:_newWay(x, y, before)
    self:_learn("place")
    self:_learn("place_" .. objType)
end

function CF:_move(from, to)
    local cell, before = self.grid:get(from.x, from.y), self:_exits(to.x, to.y)
    self.grid:remove(from.x, from.y)
    self.grid:place(to.x, to.y, cell)
    self:_edited(to.x, to.y, from.x, from.y)
    self:_newWay(to.x, to.y, before)
    if sameCell(self.view.selected, from.x, from.y) then self:_select(to.x, to.y) end
end

function CF:_delete(x, y)
    self.grid:remove(x, y)
    self:_edited(x, y)
    self.view.anims[x .. "," .. y] = nil
    if sameCell(self.view.selected, x, y) then self.view.selected = nil end
    play("delete")
end

function CF:_configure(x, y, config)
    local cell = self.grid:get(x, y)
    cell.config = config
    self.view.configs[cell.type] = copyConfig(config)
    self:_edited(x, y)
end

-- Empties the player's own board, or puts a level back to how it came
function CF:_reset()
    local view = self.view
    self:_letGo()               -- of a piece another finger still holds, too
    play("reset")
    self.grid:clear()
    view.selected, view.armed, view.anims = nil, nil, {}
    self:_edited()
    self.byPlayer = false
    if self.level then
        Levels.lay(self.level, self.grid)
        Levels.fill(self.level, self.grid)
        local l = view.level
        self:_endHints()
        l.left, l.asked, l.put = Levels.left(self.level, self.grid), 0, nil
        self:_checkRight()
        self.goals = Goals.new(self.grid.holes)          -- the board has new rings now, and these are followed
        view.goals = self.goals
        Save.set(self:_boardKey(), "")
        self.changed = false
        Sounds.board()
    end
end

local ORIENT_CW = { NW = "NE", NE = "NW", SE = "NE", SW = "NW" }   -- a mirror has two positions

-- The same piece turned a quarter clockwise.
function CF._rotated(config)
    local turn = Objects.Dir.rotateRight
    local out = copyConfig(config)
    for k, v in pairs(out) do
        if k == "orient" then
            out[k] = ORIENT_CW[v]
        elseif k ~= "color" and k ~= "look" and type(v) == "string" then
            out[k] = turn(v)
        end
    end
    return out
end

-- Turns one side of an orb from arrow to input or back, and only that one
function CF._withArrow(config, face)
    local on = {}
    for _, f in ipairs(config.outputs) do on[f] = true end
    on[face] = not on[face]
    local outputs = {}
    for _, f in ipairs({ "N", "E", "S", "W" }) do
        if on[f] then outputs[#outputs + 1] = f end
    end
    return { outputs = outputs }
end

-- The light leaving a square: a set of directions, each with its beam
function CF:_exits(x, y)
    local out = {}
    for _, d in ipairs({ "N", "E", "S", "W" }) do
        local b = self.view.beams[x .. "," .. y .. "," .. d]
        if b and b.r + b.g + b.b > 0.012 then out[d] = b end
    end
    return out
end

-- A Mirror has just been set down or turned: the ways light leaves by it now, and didn't before, answer for a moment, see
-- renderer.lua. Which those are is known once the light is, see _aimFlick. before: what left its square until now
function CF:_newWay(x, y, before)
    local cell = self.grid:get(x, y)
    if cell and cell.type == "MIRROR" and not self.view.prefs.calm then self.view.flick = { x = x, y = y, before = before } end
end
function CF:_aimFlick()
    local f = self.view.flick
    f.exits, f.t = {}, self.view.time
    for d, beam in pairs(self:_exits(f.x, f.y)) do
        -- Lit from both sides, a mirror only swaps the two colors: that is a new way as well
        local was = f.before[d]
        local same = was and math.abs(was.r - beam.r) + math.abs(was.g - beam.g) + math.abs(was.b - beam.b) < 0.012
        if not same then f.exits[d] = beam end
    end
end

-- Is this color another one than that, not only more or less of it?
local function differs(r, g, b, r0, g0, b0)
    local most, most0 = math.max(r, g, b), math.max(r0, g0, b0)
    if most < 0.03 or most0 < 0.03 then return most >= 0.03 end
    return math.max(math.abs(r / most - r0 / most0), math.abs(g / most - g0 / most0), math.abs(b / most - b0 / most0)) > 0.1
end

-- All the light a piece sends out, as one. node: as the solver sees it, nil for one that wasn't there
local function sent(node)
    local r, g, b = 0, 0, 0
    for n = 1, node and 10 or 0, 3 do r, g, b = r + node.o[n], g + node.o[n + 1], b + node.o[n + 2] end
    return r, g, b
end

-- Does an Orb make one color out of others, or a Prism more than one out of one?
local function works(node)
    local r, g, b = sent(node)
    if node.type == "PRISM" then return (r >= 0.03 and 1 or 0) + (g >= 0.03 and 1 or 0) + (b >= 0.03 and 1 or 0) > 1 end
    local more, other = 0, false
    for _, f in ipairs(node.ins) do
        local i, at = node.i, f * 3
        if i[at - 2] + i[at - 1] + i[at] >= 0.03 then
            more, other = more + 1, other or differs(r, g, b, i[at - 2], i[at - 1], i[at])
        end
    end
    return more > 1 and other
end

-- The first of these squares that light comes to from where the hand was, as it goes now or as it went before.
-- found: a set of "x,y"
function CF:_firstOf(found, old)
    local list, seen = {}, {}
    local function leave(x, y, only)
        for _, beams in ipairs({ self.view.beams, old.beams }) do
            for _, d in ipairs({ "N", "E", "S", "W" }) do
                local key = x .. "," .. y .. "," .. d
                local b = (not only or only == d) and beams[key]
                if b and b.r + b.g + b.b > 0.012 and not seen[key] then
                    seen[key] = true
                    list[#list + 1] = { x, y, d }
                end
            end
        end
    end
    for _, h in ipairs(self.hand) do
        if h.x and found[h.x .. "," .. h.y] then return h.x .. "," .. h.y end
        if h.x then leave(h.x, h.y) end
    end
    local n = 0
    while list[n + 1] do
        n = n + 1
        local x, y, d = unpack(list[n])
        local dx, dy = Objects.Dir.toVector(d)
        x, y = x + dx, y + dy
        if found[x .. "," .. y] then return x .. "," .. y end
        local cell = self.grid:get(x, y)
        if not self.grid:getHole(x, y) then
            if not cell then leave(x, y, d)
            elseif cell.type == "MIRROR" then leave(x, y, Objects.MIRROR_REDIRECT[cell.config.orient][Objects.Dir.opposite(d)])
            else leave(x, y) end
        end
    end
end

-- The Orb that makes another color out of others now, or the Prism that takes another one apart, because of what the player just
-- did. The first one the light comes to: what follows from that needs no show of its own. The glass is
-- the same before and after, so whatever a machine does by itself doesn't count. It answers for a moment, see renderer.lua.
-- old: the machine as it was
function CF:_findMixes(old)
    local was, found, n, first = {}, {}, 0, nil
    for _, node in ipairs(old.nodes) do was[node.cell] = node end
    for _, node in ipairs(self.machine.nodes) do
        if node.type == "ORB" or node.type == "PRISM" then
            local r, g, b = sent(node)
            if works(node) and differs(r, g, b, sent(was[node.cell])) then          -- one that is new here had nothing in it
                first, n = node.x .. "," .. node.y, n + 1
                found[first] = true
            end
        end
    end
    if n > 1 then first = self:_firstOf(found, old) end
    self.view.mixes = first and { t = self.view.time, [first] = true } or nil
end

-- What the light will do if the piece in hand is let go of here. Worked out by the same rules as everything else, on a board
-- that has it there, so it is true for every piece, also for one that light comes to from two sides or that is taken from its
-- own beam. Glass that changes meanwhile is the same in both. view.foreseen: { x, y, beams }, see Renderer.drawGuides
function CF:_foresee(dt)
    local view, drag = self.view, self.view.drag
    local c, f = drag and drag.valid and not drag.overTrash and drag.cell, view.foreseen
    if not c then
        view.foreseen = nil
        return
    end
    if f and f.drag == drag and f.now == self.machine and f.x == c.x and f.y == c.y then
        if f.machine.changes then f.machine:light(); self.ahead:show(f.machine, dt or 0, true) end
        return
    end
    local layout, cells = self.grid:toLayout(), {}
    for key, cell in pairs(layout.cells) do cells[key] = cell end
    if drag.from then cells[drag.from.x .. "," .. drag.from.y] = nil end
    cells[c.x .. "," .. c.y] = { type = drag.type, config = drag.config, glass = drag.glass }
    layout.cells = cells
    local machine = Solver.compile(layout)
    view.foreseen = { x = c.x, y = c.y, beams = machine.beams, machine = machine, now = self.machine, drag = drag }
end

-- way: 1 for clockwise, -1 for the other way
function CF:_turnConfig(x, y, way)
    local cell = self.grid:get(x, y)
    local config = cell.config
    for _ = 1, way > 0 and 1 or 3 do config = CF._rotated(config) end
    local before = self:_exits(x, y)
    self:_configure(x, y, config)
    self:_newWay(x, y, before)
    self:_learn(cell.type == "MIRROR" and "mirror" or "turn")
end

function CF:_rotate(x, y, way)
    way = way or 1
    local cell = self.grid:get(x, y)
    if not cell or cell.type == "ORB" then return end           -- that one can't be turned
    self:_turnConfig(x, y, way)
    local key = x .. "," .. y
    if cell.type == "MIRROR" then
        -- Already on the side the light takes, even if the last flip hadn't finished.
        if self.view.prefs.calm then self.view.anims[key] = nil else self:_flip(key, -way * math.pi / 6) end
    else
        local a = self.view.anims[key]
        local angle = -way * math.pi / 2 + (a and a.angle or 0)
        self:_animate(x, y, { angle = math.max(-MAX_SPIN, math.min(MAX_SPIN, angle)) })
    end
    play("rotate")
end

-- Opens a level, or shows what would: the rings that are still missing light up for a moment
function CF:_level(n)
    local view, what = self.view, "level:" .. Levels.LIST[n].id
    if self:_isLevelOpen(n) then
        if self:_isOn(what) then self:_goto(nil) else self:_open(what) end
        return play("enter")
    end
    play("reject")
    view.lock = { t = LOCK_TIME }
end

-- And the endless puzzle of a difficulty. If there is none yet the levels it takes light up
function CF:_door(id)
    local what = "level:" .. tostring(id)
    if not self:_endless(id) then
        self.view.lock = { t = LOCK_TIME }
        return play("reject")
    end
    if self:_isOn(what) then self:_goto(nil) else self:_open(what) end
    play("enter")
end

-- x, y: where the finger was
function CF:_button(id, x, y)
    local view = self.view
    local pref, ring, chapter = id:match("^toggle_(%a+)$"), id:match("^ring_(%d+)$"), id:match("^chapter_(%d+)$")
    if pref then
        self:_togglePref(pref)
        play(view.prefs[pref] == (pref ~= "calm") and "on" or "off")        -- the switch is for motion
    elseif id == "home" or id == "back" then self:_back()
    elseif id == "resume" or id == "door" then
        if self.level == self.puzzle then self:_goto(nil) else self:_open("level:" .. self.puzzle.id) end
        play("enter")
    elseif id:find("^page_") then play(Pages.open(id) and "enter" or "reject")
    elseif id == "levels" or id == "settings" or id == "about" then
        play("enter")
        self:_goto(id)
    elseif id == "other" then
        if self.level then self:_open("mine") else self:_goto(nil) end
        play("enter")
    elseif ring then self:_tapRing(tonumber(ring), x, y)
    elseif id == "middle" then if view.dial.endless then self:_door(view.dial.pick) else self:_level(view.dial.pick) end
    elseif id:find("^endless_") then self:_door(id)
    elseif chapter then self:_turnTo(tonumber(chapter))
    elseif id == "skip" then
        if not self:_canSkip() then return end
        self:_onward()
        play("enter")
    elseif id == "next" and self.level.endless then
        if Renderer.open then Renderer.open(view) end
        self:_onward()
        play("next")
    elseif id == "next" then
        local level = Levels.after(Levels.number(self.level), self.solved)
        if Renderer.open then Renderer.open(view) end
        if level then self:_open("level:" .. level.id) else self:_goto("levels") end
        play("next")
    elseif id == "hint" then self:_hint()
    elseif id == "reset" then
        self:_ask(self.level and "reset" or "clear")
    elseif id == "cancel" or id == "reset_yes" then self:_answer(id)
    end
end

-- Piece animations ------------------------------------------------------------------

-- Fields that aren't given carry on from their current value.
function CF:_animate(x, y, from)
    local key = x .. "," .. y
    local a = self.view.anims[key]
    if not a then
        a = { dx = 0, dy = 0, scale = 1, angle = 0 }
        self.view.anims[key] = a
    end
    a.dx, a.dy = from.dx or a.dx, from.dy or a.dy
    a.scale, a.angle = from.scale or a.scale, from.angle or a.angle
    a.flip, a.still = nil, nil
    a.dx0, a.dy0, a.scale0, a.angle0, a.t = a.dx, a.dy, a.scale, a.angle, 0
end

-- A Mirror that flips has a clock of its own, so one that is still on its way to its square goes on gliding there. flip: how long it has
-- been turning. still: there is nothing but that
function CF:_flip(key, angle)
    local a = self.view.anims[key]
    if not a then
        a = { dx = 0, dy = 0, scale = 1, dx0 = 0, dy0 = 0, scale0 = 1, t = 0, still = true }
        self.view.anims[key] = a
    end
    a.angle, a.angle0, a.flip = angle, angle, 0
end

function CF:_updateAnims(dt)
    local anims = self.view.anims
    for key, a in pairs(anims) do
        a.t = a.t + dt
        if a.flip then
            a.flip = a.flip + dt
            a.angle = a.angle0 * math.max(0, 1 - a.flip / MIRROR_TIME) ^ 3
        end
        if (a.still or a.t >= ANIM_TIME) and (not a.flip or a.flip >= MIRROR_TIME) then
            anims[key] = nil
        elseif not a.still then
            local settle = math.exp(-45 * a.t) * (1 + 45 * a.t)
            a.dx, a.dy = a.dx0 * settle, a.dy0 * settle
            if not a.flip then a.angle = a.angle0 * settle end
            a.scale = 1 + (a.scale0 - 1) * math.exp(-26 * a.t) * math.cos(40 * a.t)
        end
    end
end

-- Simulation --------------------------------------------------------------------------

-- May a machine be heard that goes on by itself? Not over what a solved board plays, nor under something that is shown
local RINGS_OUT = 1.6            -- seconds, for the last note of it
function CF:_machineHeard()
    local view, won = self.view, self.view.won
    if view.modal or view.level and view.level.snippet then return false end
    return not (won and won.score) or view.time > won.t + won.score.length + RINGS_OUT
end

local TOUCHED = {}
function CF:_simulate(dt)
    local view = self.view
    Sounds.from(self.cam)
    local touched = view.pressedCell ~= self.heeded and view.pressedCell or self.listen          -- a finger on a piece: its machine answers
    self.heeded, self.listen = view.pressedCell, nil
    if self.solverDirty then
        local old = self.machine
        self.machine = Solver.compile(self.grid:toLayout())
        view.beams, self.solverDirty = self.machine.beams, false
        view.machine = self.machine
        if view.flick then self:_aimFlick() end
        if self.byPlayer and old and not view.prefs.calm then self:_findMixes(old) end
        view.powers = self.byPlayer and Power.begin(old, self.machine, view.time) or nil
        if self.byPlayer then Sounds.forward(self.machine, self.hand) end
        self.byPlayer = false
    end
    if touched then TOUCHED[1] = touched; Sounds.forward(self.machine, TOUCHED) end
    self.owed = self.owed + dt
    while self.owed >= GLASS_STEP - 1e-9 do
        self.machine:step(GLASS_STEP)
        self.owed = self.owed - GLASS_STEP
        local setting = view.turn or view.adjust
        local won = self.level and self.goals:update(view.beams, GLASS_STEP, not (view.drag or setting), self.machine)
        -- What comes of turning a piece is heard once it is let go of. One that is only held changes nothing
        if setting then Haptics.waiting() end
        local answer = Sounds.observe(self.grid, self.goals, self.touched and not won and not view.won, setting, not won and self:_machineHeard())
        if answer then Haptics.play(answer) end
        if won then self:_win(); Sounds.stepBack() end
    end
    self.steady:show(self.machine, dt)
    Sounds.work(self.machine, view.powers, self:_machineHeard(), self.level ~= nil and self.touched)
    if view.powers and not view.powers.quiet then self:_feelPower() end
    self:_foresee(dt)
end

-- What the player has just done to a Boost is heard and felt while the glass changes, and when it is there. Only once it is let
-- go of, and not over what a solved board plays
function CF:_feelPower()
    local view, powers = self.view, self.view.powers
    local e = powers.lead
    if view.won then                                 -- strength that is on its way already may arrive
        Sounds.charge(nil)
        if e.felt and not e.done then Haptics.cancel() end
        powers.quiet = true
        return
    end
    Power.follow(powers, self.grid, view.time)
    if not (view.turn or view.adjust) and not e.done then
        if not e.over then
            if soundOn then Sounds.charge(e.kind, e.node.cell.glass, e.p) end
            if e.felt == nil then e.felt = Haptics.charge(e.kind, e.long - (view.time - powers.t)) end
        else
            e.done = true
            Sounds.charge(nil)
            if e.felt then Haptics.cancel() end          -- the glass is there, so whatever is left of it is over
            if e.kind ~= "none" then play(e.kind, Sounds.held(e.node.cell.glass)) end
        end
    end
end

-- Has a booster the player placed taken in some light?
function CF:_watchFill()
    for key, cell in pairs(self.grid.cells) do
        local g = cell.type == "BOOSTER" and not self.view.level.fixed[key] and cell.glass
        if g and g.r + g.g + g.b > 0.5 then self:_learn("fill") end
    end
end

function CF:update(dt)
    local view = self.view
    if self.wrong and self.wrong == place(self) then
        self.well = self.well + dt
        if self.well > SAFE then Save.set(CRASHED_KEY, ""); self.wrong = nil end
    end
    local step = math.min(dt, MAX_STEP)
    self.clock = self.clock + dt
    Sounds.update(dt)
    local frozen = view.screen or view.layout.turned
    view.canReset, view.canHint, view.canSkip = self:_canReset(), self:_canHint(), self:_canSkip()
    if not frozen then view.time = view.time + dt end

    self.gestures:update(dt)
    view.touching = not self.gestures:isIdle()
    self.cam:update(step)
    self:_updateDrag(step)
    self:_updateTurn(step)
    self:_updateAnims(step)

    if not frozen then
        self:_simulate(math.min(dt, MAX_SIM_STEP))
        if self.level and self.level.steps and not view.won then self:_watchSteps() end
        self:_perform()
        Layout.makeRoom(view, step)
    end
    if view.screen == "title" and not view.layout.turned then
        Mini.run(view.door, step)
        if view.other then Mini.run(view.other, step) end
        local u = view.unveil
        if u then
            u.t = u.t + step
            local lands = Unveil.landing(u)
            if not u.whole and not u.landed and lands and u.t >= lands then
                u.landed = true
                hear("drop", u.pieces[#u.pieces], view.configs[u.pieces[#u.pieces]])
            end
        end
    end
    if view.screen == "levels" and not view.layout.turned then
        self:_updateDial(step)
        local new = view.opened
        if new then
            if new.t < 0 and new.t + step >= 0 then Save.set(OPENED_KEY, nil); hear("opened") end
            new.t = new.t + step
        end
    end
    -- What draws these lets their light flow, see home.lua and modal.lua
    if not view.layout.turned then
        if view.screen == "levels" and view.dial and view.dial.mini then Mini.step(view.dial.mini, step) end
        if view.modal and view.modal.now then
            Mini.step(view.modal.now, step)
            Mini.step(view.modal.after, step)
        end
    end
    if view.lock then
        view.lock.t = view.lock.t - dt
        if view.lock.t <= 0 then view.lock = nil end
    end
    if self.level and not self.known.fill then self:_watchFill() end

    if Renderer.update then Renderer.update(view, step) end
end

function CF:draw()
    Renderer.draw(self.view)
end

return CF

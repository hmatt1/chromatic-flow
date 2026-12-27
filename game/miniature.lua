-- A small board outside the game's own. It is drawn like the real one, and it is always a door: a tap
-- on it leads to what it shows. The title has the board the player left, the levels the one that is
-- next, the glass before a reset both boards to choose from.
--
-- One that can be seen is alive: its light flows, and its machine runs, on a copy of the board, so the
-- real one waits as it was left.

local Board  = require "game.board"
local Goals  = require "game.goals"
local Grid   = require "game.grid"
local Levels = require "game.level_book"
local Solver = require "game.solver"

local Mini = {}

Mini.paint = nil        -- set by renderer.lua: draws one that knows its place

-- goals: what its rings have counted so far, if they have
function Mini.new(grid, beams, goals)
    return { grid = grid, beams = beams, goals = goals, anims = {}, time = 0, cam = { x = 0, y = 0, cs = 1 },
        w = grid.gridW, h = grid.gridH }
end

-- One with a machine of its own
local function running(grid)
    local machine = Solver.compile(grid:toLayout())
    local mini = Mini.new(grid, machine.beams, Goals.new(grid.holes))
    mini.machine, mini.owed = machine, 0
    return mini
end

-- A level as the player left it. saved: its board, if there is one. goals: what its rings have counted so far
function Mini.ofLevel(level, saved, goals)
    local grid = Grid.new()
    Levels.lay(level, grid)
    Levels.fill(level, grid, saved)
    -- Rings in an order change their color as they count: these are its own
    for i, ring in ipairs(grid.holes) do
        if i == 1 then grid.holes = {} end
        local own = {}
        for k, v in pairs(ring) do own[k] = v end
        grid.holes[i] = own
    end
    local mini = running(grid)
    mini.fixed = Levels.read(level).fixed           -- these stand on a slab
    for i, ring in ipairs(goals and goals.rings or {}) do
        for n = 1, goals:count(ring) do mini.goals.times[grid.holes[i]][n] = -1 end       -- it isn't news
    end
    return mini
end

-- The player's own board: only the part of it that is in use, and a square around that. text: as it is
-- saved. bare: the same part of it, but empty
local LEAST_W, LEAST_H = 7, 7
function Mini.ofBoard(text, bare)
    local all, x0, y0, x1, y1 = Grid.new(), math.huge, math.huge, -math.huge, -math.huge
    Board.decode(text, all)
    for key in pairs(all.cells) do
        local x, y = key:match("(%d+),(%d+)")
        x, y = tonumber(x), tonumber(y)
        x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y)
    end
    if x1 < x0 then x0, y0, x1, y1 = 1, 1, 1, 1 end
    local grid = Grid.new()
    grid.gridW, grid.gridH = math.max(LEAST_W, x1 - x0 + 3), math.max(LEAST_H, y1 - y0 + 3)
    local dx = math.floor((grid.gridW - (x1 - x0 + 1)) / 2) - x0 + 1
    local dy = math.floor((grid.gridH - (y1 - y0 + 1)) / 2) - y0 + 1
    for key, cell in pairs(bare and {} or all.cells) do
        local x, y = key:match("(%d+),(%d+)")
        grid:place(x + dx, y + dy, cell)
    end
    local mini = running(grid)
    mini.clip = true
    return mini
end

-- Lets its machine run, in steps like the real one, if it has one. Mini.run lets its light flow as well
local STEP = 1 / 30
function Mini.step(mini, dt)
    if not mini.machine or not mini.machine.changes then return end
    mini.owed = mini.owed + dt
    while mini.owed >= STEP - 1e-9 do
        mini.machine:step(STEP)
        mini.goals:update(mini.beams, STEP)
        mini.owed = mini.owed - STEP
    end
end
function Mini.run(mini, dt)
    mini.time = mini.time + dt
    Mini.step(mini, dt)
end

-- In the middle of a rectangle, as large as fits
function Mini.draw(mini, prefs, r)
    local cam, cs = mini.cam, math.min(r.w / mini.w, r.h / mini.h)
    cam.cs = cs
    cam.x, cam.y = r.x + r.w / 2 - mini.w / 2 * cs, r.y + r.h / 2 - mini.h / 2 * cs
    mini.prefs = prefs
    if Mini.paint then Mini.paint(mini) end
end

return Mini

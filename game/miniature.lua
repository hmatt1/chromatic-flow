-- A small board outside the game's own: the machine on the title, the board in the middle of a
-- chapter, the one on the card about flashing rings. It is drawn like the real one. Its light
-- flows, but its glass stands still: whoever wants it to run steps the machine.

local Board  = require "game.board"
local Grid   = require "game.grid"
local Levels = require "game.level_book"
local Solver = require "game.solver"

local Mini = {}

Mini.paint = nil        -- set by renderer.lua: draws one that knows its place

-- goals: what its rings have counted so far, if they have
function Mini.new(grid, beams, goals)
    return { grid = grid, beams = beams, goals = goals, anims = {}, time = 0, cam = { x = 0, y = 0, cs = 1 },
        x = 1, y = 1, w = grid.gridW, h = grid.gridH }
end

local function light(grid) return Solver.compile(grid:toLayout()) end

-- A level as the player left it. saved: its board, if there is one
function Mini.ofLevel(level, saved)
    local grid = Grid.new()
    Levels.lay(level, grid)
    Levels.fill(level, grid, saved)
    return Mini.new(grid, light(grid).beams)
end

-- A machine by itself: only as much of the board as it takes
function Mini.ofMachine(text)
    local grid = Grid.new()
    Board.decode(text, grid)
    local mini = Mini.new(grid, light(grid).beams)
    local x0, y0, x1, y1 = math.huge, math.huge, 0, 0
    for key in pairs(grid.cells) do
        local x, y = key:match("(%d+),(%d+)")
        x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y)
    end
    mini.x, mini.y, mini.w, mini.h = x0, y0, x1 - x0 + 1, y1 - y0 + 1
    return mini
end

-- In the middle of a rectangle, as large as fits
function Mini.draw(mini, prefs, r)
    local cam, cs = mini.cam, math.min(r.w / mini.w, r.h / mini.h)
    cam.cs = cs
    cam.x, cam.y = r.x + r.w / 2 - (mini.x - 1 + mini.w / 2) * cs, r.y + r.h / 2 - (mini.y - 1 + mini.h / 2) * cs
    mini.prefs = prefs
    if Mini.paint then Mini.paint(mini) end
end

return Mini

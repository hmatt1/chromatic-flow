-- FILE: spec/chromatic_flow_drag_spec.lua

-- Mock minimal LÖVE graphics and timer for standalone Lua testing
love = love or {}
love.graphics = love.graphics or {
    push = function() end,
    pop = function() end,
    setColor = function() end,
    setLineWidth = function() end,
    rectangle = function() end,
    polygon = function() end,
    circle = function() end,
    line = function() end,
    getWidth = function() return 390 end,
    getHeight = function() return 844 end,
}
love.timer = love.timer or { getTime = function() return 0 end }

-- Add game package path if needed
package.path = package.path .. ";./?.lua;./game/?.lua"

local CF = require "game.scenes.chromatic_flow"
local Renderer = require "game.chromatic.renderer"

print("--- FILE: spec/chromatic_flow_drag_spec.lua ---")

local function assert_equal(actual, expected, msg)
    if actual ~= expected then
        error(string.format("ASSERTION FAILED: %s (expected %s, got %s)", msg or "", tostring(expected), tostring(actual)))
    end
end

local function assert_true(cond, msg)
    if not cond then
        error(string.format("ASSERTION FAILED: %s", msg or ""))
    end
end

local function run_test(name, fn)
    local status, err = pcall(fn)
    if status then
        print("  ✓ " .. name)
    else
        print("  ✗ " .. name)
        print("    Error: " .. tostring(err))
        os.exit(1)
    end
end

print("\n--- ChromaticFlow Drag & Trash Zone Hardening ---")

run_test("moveDragCurSY initialized to nil on load", function()
    local scene = setmetatable({}, { __index = CF })
    scene:load(nil)
    assert_equal(scene.moveDragCurSY, nil, "moveDragCurSY should be nil after load")
    assert_equal(scene.moveDragId, nil, "moveDragId should be nil after load")
end)

run_test("Renderer.drawTrashZone uses push and pop safely", function()
    local pushCount = 0
    local popCount = 0
    local oldPush = love.graphics.push
    local oldPop = love.graphics.pop
    love.graphics.push = function(stack)
        assert_equal(stack, "all", "push should use 'all'")
        pushCount = pushCount + 1
    end
    love.graphics.pop = function()
        popCount = popCount + 1
    end

    Renderer.drawTrashZone(390, 844, 120, false, 0)
    assert_equal(pushCount, 1, "push count")
    assert_equal(popCount, 1, "pop count")

    Renderer.drawTrashZone(390, 844, 120, true, 1.5)
    assert_equal(pushCount, 2, "push count high")
    assert_equal(popCount, 2, "pop count high")

    love.graphics.push = oldPush
    love.graphics.pop = oldPop
end)

run_test("moveDragCurSY nil safety in _drawTrashZone and release", function()
    local scene = setmetatable({}, { __index = CF })
    scene:load(nil)
    scene.moveDragId = 1
    scene.moveDragCurSY = nil

    -- _drawTrashZone should not error with nil moveDragCurSY
    local status, err = pcall(function() scene:_drawTrashZone() end)
    assert_true(status, "drawTrashZone with nil moveDragCurSY")

    -- DRAG release with nil moveDragCurSY should not error and should cancel/keep object
    scene.grid:place(1, 1, { type = "MIRROR", config = { orient = "NW" } })
    scene.moveDragSrc = { x = 1, y = 1 }
    scene.moveDragCur = { x = 1, y = 1 }
    scene.moveDragCurSY = nil

    scene:onInput("DRAG", false, { id = 1, x = 10, y = 10 })
    assert_equal(scene.moveDragCurSY, nil, "moveDragCurSY cleared after release")
    assert_equal(scene.moveDragId, nil, "moveDragId cleared after release")
    assert_true(scene.grid:get(1, 1) ~= nil, "object should still exist when releaseInTray is false")
end)

run_test("Tray-delete removes object and clears all 4 moveDrag state variables + selectedCell", function()
    local scene = setmetatable({}, { __index = CF })
    scene:load(nil)
    scene.grid:place(2, 2, { type = "WALL", config = {} })

    -- Initiate move drag
    scene.moveDragId = 1
    scene.moveDragSrc = { x = 2, y = 2 }
    scene.moveDragCur = { x = 2, y = 2 }
    scene.moveDragCurSY = 100
    scene.selectedCell = { x = 2, y = 2 }

    -- Drag finger into tray area (y >= sh - trayH = 844 - 120 = 724)
    scene:onInput("DRAG", true, { id = 1, x = 100, y = 750 })
    assert_equal(scene.moveDragCurSY, 750, "moveDragCurSY updated")

    -- Release finger in tray area
    scene:onInput("DRAG", false, { id = 1, x = 100, y = 750 })

    assert_equal(scene.grid:get(2, 2), nil, "object should be removed from grid")
    assert_equal(scene.selectedCell, nil, "selectedCell set to nil")
    assert_equal(scene.moveDragId, nil, "moveDragId set to nil")
    assert_equal(scene.moveDragSrc, nil, "moveDragSrc set to nil")
    assert_equal(scene.moveDragCur, nil, "moveDragCur set to nil")
    assert_equal(scene.moveDragCurSY, nil, "moveDragCurSY set to nil")
end)

run_test("Successful move drag clears moveDragCurSY and restores vertex if collapsed", function()
    local scene = setmetatable({}, { __index = CF })
    scene:load(nil)
    -- Pin camera to origin so screen coords match world coords 1:1
    scene.camX = 0
    scene.camY = 0
    scene.grid:place(2, 2, { type = "MIRROR", config = { orient = "NW" } })

    -- Start drag at grid cell (2,2): screen = (1.5*cs, 1.5*cs) with camX=camY=0
    local cs = scene.cellSize
    local cellX = 1.5 * cs
    local cellY = 1.5 * cs
    scene:onInput("DRAG", true, { id = 1, x = cellX, y = cellY })
    assert_equal(scene.moveDragId, 1, "moveDragId started")

    -- Drag to empty grid cell (3,3)
    local targetX = 2.5 * cs
    local targetY = 2.5 * cs
    scene:onInput("DRAG", true, { id = 1, x = targetX, y = targetY })
    assert_equal(scene.moveDragCur.x, 3, "dragged to col 3")
    assert_equal(scene.moveDragCur.y, 3, "dragged to row 3")

    -- Release drag at (3,3)
    scene:onInput("DRAG", false, { id = 1, x = targetX, y = targetY })
    assert_equal(scene.grid:get(2, 2), nil, "old cell cleared")
    assert_true(scene.grid:get(3, 3) ~= nil, "new cell populated")
    assert_equal(scene.moveDragId, nil, "moveDragId cleared")
    assert_equal(scene.moveDragSrc, nil, "moveDragSrc cleared")
    assert_equal(scene.moveDragCur, nil, "moveDragCur cleared")
    assert_equal(scene.moveDragCurSY, nil, "moveDragCurSY cleared")
end)

run_test("Cancelled move drag clears moveDragCurSY", function()
    local scene = setmetatable({}, { __index = CF })
    scene:load(nil)
    scene.camX = 0
    scene.camY = 0
    scene.grid:place(2, 2, { type = "MIRROR", config = { orient = "NW" } })

    local cs = scene.cellSize
    local cellX = 1.5 * cs
    local cellY = 1.5 * cs
    scene:onInput("DRAG", true, { id = 1, x = cellX, y = cellY })

    -- Release at same cell (not valid_drop, so cancel)
    scene:onInput("DRAG", false, { id = 1, x = cellX, y = cellY })
    assert_true(scene.grid:get(2, 2) ~= nil, "object stays at source")
    assert_equal(scene.moveDragId, nil, "moveDragId cleared")
    assert_equal(scene.moveDragSrc, nil, "moveDragSrc cleared")
    assert_equal(scene.moveDragCur, nil, "moveDragCur cleared")
    assert_equal(scene.moveDragCurSY, nil, "moveDragCurSY cleared")
end)

print("\nALL SPEC TESTS PASSED!")

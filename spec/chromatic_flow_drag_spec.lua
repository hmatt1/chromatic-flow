-- Drag & trash-zone hardening tests for chromatic_flow scene.
-- Uses the busted-style describe/it framework from run_tests.lua.

-- Force-set the required love stubs (may run after clay_spec which sets a partial stub)
_G.love = _G.love or {}
_G.love.graphics = _G.love.graphics or {}
_G.love.graphics.push        = function() end
_G.love.graphics.pop         = function() end
_G.love.graphics.setColor    = function() end
_G.love.graphics.setLineWidth = function() end
_G.love.graphics.rectangle   = function() end
_G.love.graphics.polygon      = function() end
_G.love.graphics.circle       = function() end
_G.love.graphics.line         = function() end
_G.love.graphics.getWidth     = function() return 390 end
_G.love.graphics.getHeight    = function() return 844 end
_G.love.timer = _G.love.timer or {}
_G.love.timer.getTime = _G.love.timer.getTime or function() return 0 end

package.path = package.path .. ";./?.lua;./game/?.lua"

local CF       = require "game.scenes.chromatic_flow"
local Renderer = require "game.chromatic.renderer"

local function new_scene()
    _G.windowWidth = nil
    _G.windowHeight = nil
    local s = setmetatable({}, { __index = CF })
    s:load(nil)
    return s
end

describe("ChromaticFlow: drag state initialisation", function()

    it("moveDragCurSY and moveDragId are nil after load", function()
        local s = new_scene()
        assert.is_nil(s.moveDragCurSY)
        assert.is_nil(s.moveDragId)
    end)

end)

describe("ChromaticFlow: Renderer.drawTrashZone push/pop balance", function()

    it("calls push and pop exactly once per drawTrashZone call", function()
        local pushCount, popCount = 0, 0
        local oldPush = love.graphics.push
        local oldPop  = love.graphics.pop
        love.graphics.push = function(stack)
            assert.equal("all", stack)
            pushCount = pushCount + 1
        end
        love.graphics.pop = function() popCount = popCount + 1 end

        Renderer.drawTrashZone(390, 844, 120, false, 0)
        assert.equal(1, pushCount)
        assert.equal(1, popCount)

        Renderer.drawTrashZone(390, 844, 120, true, 1.5)
        assert.equal(2, pushCount)
        assert.equal(2, popCount)

        love.graphics.push = oldPush
        love.graphics.pop  = oldPop
    end)

end)

describe("ChromaticFlow: nil moveDragCurSY safety", function()

    it("_drawTrashZone does not error when moveDragCurSY is nil", function()
        local s = new_scene()
        s.moveDragId    = 1
        s.moveDragCurSY = nil
        local ok, err = pcall(function() s:_drawTrashZone() end)
        assert(ok, err)
    end)

    it("DRAG release with nil moveDragCurSY clears drag state without erroring", function()
        local s = new_scene()
        s.grid:place(1, 1, { type = "MIRROR", config = { orient = "NW" } })
        s.moveDragId    = 1
        s.moveDragSrc   = { x = 1, y = 1 }
        s.moveDragCur   = { x = 1, y = 1 }
        s.moveDragCurSY = nil
        s:onInput("DRAG", false, { id = 1, x = 10, y = 10 })
        assert.is_nil(s.moveDragCurSY)
        assert.is_nil(s.moveDragId)
        assert.is_not_nil(s.grid:get(1, 1))
    end)

end)

describe("ChromaticFlow: tray-delete clears all drag state", function()

    it("dropping in tray removes object and clears 4 drag vars + selectedCell", function()
        local s = new_scene()
        s.grid:place(2, 2, { type = "WALL", config = {} })
        s.moveDragId    = 1
        s.moveDragSrc   = { x = 2, y = 2 }
        s.moveDragCur   = { x = 2, y = 2 }
        s.moveDragCurSY = 100
        s.selectedCell  = { x = 2, y = 2 }

        -- drag into tray area (y >= sh - trayH = 844 - 120 = 724)
        s:onInput("DRAG", true,  { id = 1, x = 100, y = 750 })
        assert.equal(750, s.moveDragCurSY)

        s:onInput("DRAG", false, { id = 1, x = 100, y = 750 })

        assert.is_nil(s.grid:get(2, 2))
        assert.is_nil(s.selectedCell)
        assert.is_nil(s.moveDragId)
        assert.is_nil(s.moveDragSrc)
        assert.is_nil(s.moveDragCur)
        assert.is_nil(s.moveDragCurSY)
    end)

end)

describe("ChromaticFlow: successful move drag", function()

    it("clears all drag state and moves object to new cell", function()
        local s = new_scene()
        s.camX = 0; s.camY = 0
        s.grid:place(2, 2, { type = "MIRROR", config = { orient = "NW" } })

        local cs    = s.cellSize
        local srcX  = 1.5 * cs
        local srcY  = 1.5 * cs
        local dstX  = 2.5 * cs
        local dstY  = 2.5 * cs

        s:onInput("DRAG", true,  { id = 1, x = srcX, y = srcY })
        assert.equal(1, s.moveDragId)

        s:onInput("DRAG", true,  { id = 1, x = dstX, y = dstY })
        assert.equal(3, s.moveDragCur.x)
        assert.equal(3, s.moveDragCur.y)

        s:onInput("DRAG", false, { id = 1, x = dstX, y = dstY })
        assert.is_nil(s.grid:get(2, 2))
        assert.is_not_nil(s.grid:get(3, 3))
        assert.is_nil(s.moveDragId)
        assert.is_nil(s.moveDragSrc)
        assert.is_nil(s.moveDragCur)
        assert.is_nil(s.moveDragCurSY)
    end)

end)

describe("ChromaticFlow: cancelled move drag", function()

    it("returns object to source and clears all drag state", function()
        local s = new_scene()
        s.camX = 0; s.camY = 0
        s.grid:place(2, 2, { type = "MIRROR", config = { orient = "NW" } })

        local cs   = s.cellSize
        local cellX = 1.5 * cs
        local cellY = 1.5 * cs

        s:onInput("DRAG", true,  { id = 1, x = cellX, y = cellY })
        s:onInput("DRAG", false, { id = 1, x = cellX, y = cellY })

        assert.is_not_nil(s.grid:get(2, 2))
        assert.is_nil(s.moveDragId)
        assert.is_nil(s.moveDragSrc)
        assert.is_nil(s.moveDragCur)
        assert.is_nil(s.moveDragCurSY)
    end)

end)

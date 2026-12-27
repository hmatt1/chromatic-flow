local Grid = {}
Grid.__index = Grid

function Grid.new()
    local self = setmetatable({}, Grid)
    self.cells  = {}     -- "x,y" -> { type, config, glass }
    self.holes  = {}     -- target rings, see goals.lua
    self.gridW  = 16     -- how many squares it has, counted from 1
    self.gridH  = 20
    self.room   = 0      -- and how many more there are beyond those on every side: 0, -1 and so on
    return self
end

function Grid:isInBounds(x, y)
    local room = self.room
    return x > -room and x <= self.gridW + room and y > -room and y <= self.gridH + room
end

function Grid:getHole(x, y)
    for _, hole in ipairs(self.holes) do
        if hole.x == x and hole.y == y then
            return hole
        end
    end
    return nil
end

function Grid:getHoles()
    return self.holes
end

function Grid:get(x, y)
    local key = x .. "," .. y
    return self.cells[key]
end

function Grid:place(x, y, objDef)
    if not self:isInBounds(x, y) then
        return false
    end
    if self:getHole(x, y) then
        return false
    end
    local key = x .. "," .. y
    self.cells[key] = {
        type = objDef.type,
        config = objDef.config,
        glass = objDef.glass,       -- what a booster holds goes with it when it is moved
    }
    return true
end

function Grid:remove(x, y)
    if not self:isInBounds(x, y) then
        return false
    end
    local key = x .. "," .. y
    if self.cells[key] then
        self.cells[key] = nil
        return true
    end
    return false
end

function Grid:toLayout()
    return {
        cells = self.cells,   -- same reference
        holes = self.holes,
        gridW = self.gridW,
        gridH = self.gridH,
        room  = self.room,
    }
end

function Grid:clear()
    self.cells = {}
end

function Grid:clearAll()
    self.cells = {}
    self.holes = {}
end

return Grid

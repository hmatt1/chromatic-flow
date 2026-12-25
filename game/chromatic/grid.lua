-- FILE: ~/love2d-iphone/game/chromatic/grid.lua

local Grid = {}
Grid.__index = Grid

local TARGETS = {
    R = { r = 1, g = 0, b = 0 },
    G = { r = 0, g = 1, b = 0 },
    B = { r = 0, g = 0, b = 1 },
    Y = { r = 1, g = 1, b = 0 },
    M = { r = 1, g = 0, b = 1 },
    C = { r = 0, g = 1, b = 1 },
}

function Grid.new()
    local self = setmetatable({}, Grid)
    self.cells  = {}     -- "x,y" -> { type, config, boosterInCycle=false }
    self.holes  = {}     -- list of hole tables
    self.gridW  = 16
    self.gridH  = 20
    self.minX   = 1
    self.minY   = 1
    return self
end

function Grid:isInBounds(x, y)
    return x >= self.minX and x <= self.gridW and y >= self.minY and y <= self.gridH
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
        boosterInCycle = (objDef.type == "BOOSTER") and false or (objDef.boosterInCycle or false)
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
        minX  = self.minX,
        minY  = self.minY,
    }
end

function Grid:generateHoles(n)
    n = n or 4
    if n < 1 then n = 1 end
    if n > 6 then n = 6 end

    self.holes = {}

    -- Select colors
    local colors = {}
    if n == 4 then
        local mixed = { TARGETS.Y, TARGETS.M, TARGETS.C }
        local chosenMixed = mixed[math.random(1, #mixed)]
        colors = { TARGETS.R, TARGETS.G, TARGETS.B, chosenMixed }
    else
        local order = { TARGETS.R, TARGETS.G, TARGETS.B, TARGETS.Y, TARGETS.M, TARGETS.C }
        for i = 1, n do
            colors[i] = order[i]
        end
    end

    for i = 1, n do
        local candidateX, candidateY
        local found = false

        -- Retry loop (up to 100 attempts) for Manhattan distance >= 3
        for attempt = 1, 100 do
            local rx = math.random(1, self.gridW)
            local ry = math.random(1, self.gridH - 1)
            local valid = true
            for _, h in ipairs(self.holes) do
                local dist = math.abs(rx - h.x) + math.abs(ry - h.y)
                if dist < 3 then
                    valid = false
                    break
                end
            end
            if valid then
                candidateX = rx
                candidateY = ry
                found = true
                break
            end
        end

        -- Fallback: 100 random attempts for any non-overlapping position
        if not found then
            for attempt = 1, 100 do
                local rx = math.random(1, self.gridW)
                local ry = math.random(1, self.gridH - 1)
                local overlap = false
                for _, h in ipairs(self.holes) do
                    if rx == h.x and ry == h.y then
                        overlap = true
                        break
                    end
                end
                if not overlap then
                    candidateX = rx
                    candidateY = ry
                    found = true
                    break
                end
            end
        end

        -- Final fallback: deterministic scan
        if not found then
            for ry = 1, self.gridH - 1 do
                for rx = 1, self.gridW do
                    local overlap = false
                    for _, h in ipairs(self.holes) do
                        if rx == h.x and ry == h.y then
                            overlap = true
                            break
                        end
                    end
                    if not overlap then
                        candidateX = rx
                        candidateY = ry
                        found = true
                        break
                    end
                end
                if found then break end
            end
        end

        -- entryDir is the direction light travels as it arrives, so it needs room on
        -- the opposite side of the hole: two cells, enough to mix a colour and aim it.
        -- At least one of each opposing pair always has that room.
        local validDirs = {}
        if candidateY <= self.gridH - 2 then table.insert(validDirs, "N") end
        if candidateX > 2 then table.insert(validDirs, "E") end
        if candidateY > 2 then table.insert(validDirs, "S") end
        if candidateX <= self.gridW - 2 then table.insert(validDirs, "W") end

        local entryDir = validDirs[math.random(1, #validDirs)]

        local col = colors[i]
        local hole = {
            x           = candidateX,
            y           = candidateY,
            entryDir    = entryDir,
            target      = { r = col.r, g = col.g, b = col.b },
            cos_min     = 0.85,
            I_threshold = 1.0,
        }
        table.insert(self.holes, hole)
    end
end

function Grid:clear()
    self.cells = {}
end

function Grid:clearAll()
    self.cells = {}
    self.holes = {}
end

return Grid

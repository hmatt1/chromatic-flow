-- FILE: ~/love2d-iphone/game/scenes/chromatic_flow.lua

local Clay     = require "clay"
local Grid     = require "game.chromatic.grid"
local Solver   = require "game.chromatic.solver"
local Scoring  = require "game.chromatic.scoring"
local Session  = require "game.chromatic.session"
local Renderer = require "game.chromatic.renderer"
local Particles = require "game.chromatic.particles"

local CF = {}

local function deepCopyConfig(c)
    if not c then return {} end
    local copy = {}
    for k, v in pairs(c) do
        if type(v) == "table" then
            local sub = {}
            for i, w in ipairs(v) do sub[i] = w end
            copy[k] = sub
        else
            copy[k] = v
        end
    end
    return copy
end

function CF:load(data)
    local sw = _G.windowWidth  or love.graphics.getWidth()
    local sh = _G.windowHeight or love.graphics.getHeight()
    self.sw, self.sh = sw, sh
    self.trayH = 120
    self.cellSize = 56
    self.gridW = 16
    self.gridH = 20

    -- Camera (world-pixel offset of viewport top-left); grid origin is world (0,0)
    local playH = sh - self.trayH
    local worldW = self.gridW * self.cellSize
    local worldH = self.gridH * self.cellSize
    self.camX = math.max(0, math.floor((worldW - sw) / 2))
    self.camY = math.max(0, math.floor((worldH - playH) / 2))

    -- Pan drag state
    self.panDragActive  = false
    self.panStartX      = 0
    self.panStartY      = 0
    self.panCamStartX   = 0
    self.panCamStartY   = 0

    self.grid = Grid.new()
    self.grid:generateHoles(4)

    self.session        = Session.new()
    self.beams          = {}
    self.rhoMap         = {}
    self.deliveredBeams = {}
    self.solverDirty    = true
    self.time           = 0

    self.gameOver     = false   -- true when session.isOver
    self.gameOverTime = 0       -- seconds since game over (for fade-in)
    self.bestScore    = (_G.Settings and _G.Settings.get and _G.Settings.get("cf_best_score")) or 0

    -- Default object configurations
    self.defaultConfigs = {
        SOURCE   = { color = "R", dir = "E" },
        MIRROR   = { orient = "NW" },
        SPLITTER = { outputs = { "N", "E" } },
        PRISM    = { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" },
        COMBINER = { inputFaces = { "N", "W" }, outputFace = "E" },
        BOOSTER  = { feedFace = "N", passFace = "W", exitFace = "E" },
        WALL     = {},
    }

    -- Interaction state
    self.selectedTrayType = nil   -- "SOURCE"/"MIRROR"/etc. currently selected in tray
    self.selectedCell     = nil   -- {x,y} of selected placed object, or nil
    self.pickerCell       = nil   -- {x,y} of source that needs color pick, or nil

    -- Move drag state
    self.moveDragId   = nil
    self.moveDragSrc  = nil
    self.moveDragCur  = nil
    self.moveDragCurSY = nil

    -- Tray drag state
    self.trayDragId   = nil   -- touch id of active tray drag
    self.trayDragType = nil   -- object type being dragged from tray
    self.trayDragCurX = nil   -- current screen x of drag finger
    self.trayDragCurY = nil   -- current screen y of drag finger

    Particles.clear()
end

function CF:unload() end
function CF:pause() end
function CF:resume() end

function CF:_clampCamera()
    local playH = self.sh - self.trayH
    local maxCamX = math.max(0, self.gridW * self.cellSize - self.sw)
    local maxCamY = math.max(0, self.gridH * self.cellSize - playH)
    self.camX = math.max(0, math.min(self.camX, maxCamX))
    self.camY = math.max(0, math.min(self.camY, maxCamY))
end

function CF:_screenToGrid(sx, sy)
    local gx = math.floor((sx + self.camX) / self.cellSize) + 1
    local gy = math.floor((sy + self.camY) / self.cellSize) + 1
    return gx, gy
end

function CF:_isValidCell(gx, gy)
    return gx >= 1 and gx <= self.gridW and gy >= 1 and gy <= self.gridH
end

function CF:_isTrayCoord(sx, sy)
    return sy >= (self.sh - self.trayH) and sy <= self.sh and sx >= 0 and sx <= self.sw
end

function CF:_traySlotAt(sx, sy)
    if not self:_isTrayCoord(sx, sy) then return nil end
    local types = { "SOURCE", "MIRROR", "SPLITTER", "PRISM", "COMBINER", "BOOSTER", "WALL", "ERASER" }
    local slotW = self.sw / 8
    local slotIndex = math.floor(sx / slotW) + 1
    if slotIndex >= 1 and slotIndex <= 8 then
        return types[slotIndex]
    end
    return nil
end

function CF:_defaultConfig(objType)
    if self.defaultConfigs and self.defaultConfigs[objType] then
        return deepCopyConfig(self.defaultConfigs[objType])
    end
    return {}
end

function CF:_cycleConfig(objType, config, dir)
    config = config or {}
    dir = dir or 1

    if objType == "SOURCE" then
        local dirs = { "E", "S", "W", "N" }
        local curDir = config.dir or "E"
        local foundIdx = 1
        for i, d in ipairs(dirs) do
            if d == curDir then
                foundIdx = i
                break
            end
        end
        local nextIdx
        if dir > 0 then
            nextIdx = (foundIdx % #dirs) + 1
        else
            nextIdx = ((foundIdx - 2) % #dirs) + 1
        end
        return { color = config.color or "R", dir = dirs[nextIdx] }

    elseif objType == "MIRROR" then
        local orients = { "NW", "NE", "SE", "SW" }
        local curOrient = config.orient or "NW"
        local foundIdx = 1
        for i, o in ipairs(orients) do
            if o == curOrient then
                foundIdx = i
                break
            end
        end
        local nextIdx
        if dir > 0 then
            nextIdx = (foundIdx % #orients) + 1
        else
            nextIdx = ((foundIdx - 2) % #orients) + 1
        end
        return { orient = orients[nextIdx] }

    elseif objType == "SPLITTER" then
        local presets = {
            { "N", "E" },
            { "E", "S" },
            { "S", "W" },
            { "W", "N" },
            { "N", "E", "S" },
            { "E", "S", "W" },
            { "S", "W", "N" },
            { "W", "N", "E" },
            { "N", "E", "S", "W" }
        }
        local curOutputs = config.outputs or {}
        local function setsEqual(a, b)
            if #a ~= #b then return false end
            local map = {}
            for _, v in ipairs(a) do map[v] = true end
            for _, v in ipairs(b) do if not map[v] then return false end end
            return true
        end

        local foundIdx = nil
        for i, preset in ipairs(presets) do
            if setsEqual(curOutputs, preset) then
                foundIdx = i
                break
            end
        end

        local nextIdx
        if dir > 0 then
            nextIdx = foundIdx and ((foundIdx % #presets) + 1) or 1
        else
            nextIdx = foundIdx and (((foundIdx - 2) % #presets) + 1) or #presets
        end
        local nextPreset = presets[nextIdx]
        local newOutputs = {}
        for i, v in ipairs(nextPreset) do newOutputs[i] = v end
        return { outputs = newOutputs }

    elseif objType == "PRISM" then
        local presets = {
            { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" },
            { inputFace = "N", outputR = "E", outputG = "S", outputB = "W" },
            { inputFace = "E", outputR = "S", outputG = "W", outputB = "N" },
            { inputFace = "S", outputR = "W", outputG = "N", outputB = "E" }
        }
        local curIn = config.inputFace or "W"
        local foundIdx = nil
        for i, p in ipairs(presets) do
            if p.inputFace == curIn then
                foundIdx = i
                break
            end
        end

        local nextIdx
        if dir > 0 then
            nextIdx = foundIdx and ((foundIdx % #presets) + 1) or 1
        else
            nextIdx = foundIdx and (((foundIdx - 2) % #presets) + 1) or #presets
        end
        local p = presets[nextIdx]
        return { inputFace = p.inputFace, outputR = p.outputR, outputG = p.outputG, outputB = p.outputB }

    elseif objType == "COMBINER" then
        local presets = {
            { inputFaces = { "N", "W" }, outputFace = "E" },
            { inputFaces = { "W", "S" }, outputFace = "N" },
            { inputFaces = { "S", "E" }, outputFace = "W" },
            { inputFaces = { "E", "N" }, outputFace = "S" }
        }
        local curOut = config.outputFace or "E"
        local foundIdx = nil
        for i, p in ipairs(presets) do
            if p.outputFace == curOut then
                foundIdx = i
                break
            end
        end

        local nextIdx
        if dir > 0 then
            nextIdx = foundIdx and ((foundIdx % #presets) + 1) or 1
        else
            nextIdx = foundIdx and (((foundIdx - 2) % #presets) + 1) or #presets
        end
        local p = presets[nextIdx]
        return { inputFaces = { p.inputFaces[1], p.inputFaces[2] }, outputFace = p.outputFace }

    elseif objType == "BOOSTER" then
        local presets = {
            { feedFace = "N", passFace = "W", exitFace = "E" },
            { feedFace = "E", passFace = "N", exitFace = "S" },
            { feedFace = "S", passFace = "E", exitFace = "W" },
            { feedFace = "W", passFace = "S", exitFace = "N" }
        }
        local curFeed = config.feedFace or "N"
        local foundIdx = nil
        for i, p in ipairs(presets) do
            if p.feedFace == curFeed then
                foundIdx = i
                break
            end
        end

        local nextIdx
        if dir > 0 then
            nextIdx = foundIdx and ((foundIdx % #presets) + 1) or 1
        else
            nextIdx = foundIdx and (((foundIdx - 2) % #presets) + 1) or #presets
        end
        local p = presets[nextIdx]
        return { feedFace = p.feedFace, passFace = p.passFace, exitFace = p.exitFace }

    elseif objType == "WALL" then
        return {}
    end

    return {}
end

function CF:_rotateCurrent(dir)
    if self.selectedCell then
        local cell = self.grid:get(self.selectedCell.x, self.selectedCell.y)
        if cell then
            local newConfig = self:_cycleConfig(cell.type, cell.config, dir)
            cell.config = newConfig
            self.defaultConfigs[cell.type] = deepCopyConfig(newConfig)
            self.solverDirty = true
            if Foley and Foley.play then
                Foley.play("click")
            end
        end
    elseif self.selectedTrayType then
        local curConfig = self.defaultConfigs[self.selectedTrayType] or {}
        local newConfig = self:_cycleConfig(self.selectedTrayType, curConfig, dir)
        self.defaultConfigs[self.selectedTrayType] = deepCopyConfig(newConfig)
        self.solverDirty = true
        if Foley and Foley.play then
            Foley.play("click")
        end
    end
end

function CF:_placeObject(gx, gy, objType, config)
    self.grid:place(gx, gy, { type = objType, config = config })
    self.solverDirty = true
    if Foley and Foley.play then
        Foley.play("confirm")
    end
end

function CF:_removeObject(gx, gy)
    self.grid:remove(gx, gy)
    self.solverDirty = true
    if Foley and Foley.play then
        Foley.play("error")
    end
end

function CF:update(dt)
    self.time = self.time + dt

    if not self.gameOver then
        -- Apply collapsed vertex wall overrides so solver treats them as walls
        local layout = self.grid:toLayout()
        local overrideCells = {}
        for k, v in pairs(layout.cells) do overrideCells[k] = v end
        layout = {
            cells = overrideCells,
            holes = layout.holes,
            gridW = layout.gridW,
            gridH = layout.gridH,
            minX  = layout.minX,
            minY  = layout.minY
        }
        if self.session and self.session.vertexStates then
            for cellKey, vs in pairs(self.session.vertexStates) do
                if vs.collapsed and layout.cells[cellKey] then
                    local c = layout.cells[cellKey]
                    layout.cells[cellKey] = { type = "WALL", config = {}, x = c.x, y = c.y }
                end
            end
        end

        local gamma = Session.getGamma(self.session)
        self.beams, self.rhoMap, self.deliveredBeams = Solver.solve(layout, gamma)
        local totalRate = Scoring.totalScoreRate(self.deliveredBeams, self.grid:getHoles())
        Session.update(self.session, dt, totalRate, self.rhoMap)

        -- Spawn particles for visual feedback
        Particles.update(dt)
        local ox, oy, cs = self.gridOffX, self.gridOffY, self.cellSize

        -- Overload and starvation particles
        for key, data in pairs(self.rhoMap) do
            local gxs, gys = key:match("^(-?%d+),(-?%d+)$")
            if gxs and gys then
                local gx, gy = tonumber(gxs), tonumber(gys)
                local cx = ox + (gx - 0.5) * cs
                local cy = oy + (gy - 0.5) * cs
                local rho = data.rho or 0
                local S_i = data.S or 0
                if rho >= 0.6 then
                    Particles.addOverloadBurst(cx, cy, S_i, dt)
                end
                -- Starvation: combiner (balance field) or booster (rho_feed field)
                if data.balance ~= nil then
                    local starve = 1 - math.max(0, math.min(data.balance, 1))
                    if starve > 0.15 then
                        Particles.addStarvationRing(cx, cy, starve, dt)
                    end
                elseif data.rho_feed ~= nil then
                    local starve = 1 - math.min(data.rho_feed, 1)
                    if starve > 0.15 then
                        Particles.addStarvationRing(cx, cy, starve, dt)
                    end
                end
            end
        end

        -- Beam trail particles
        for key, beam in pairs(self.beams) do
            local gxs, gys, dir = key:match("^(-?%d+),(-?%d+),([NESW])$")
            if gxs and gys and dir then
                local gx, gy = tonumber(gxs), tonumber(gys)
                local I = (beam.r or 0) + (beam.g or 0) + (beam.b or 0)
                if I > 0.05 then
                    local half = cs * 0.5
                    local cx = ox + (gx - 0.5) * cs
                    local cy = oy + (gy - 0.5) * cs
                    local x1, y1, x2, y2
                    if dir == "E" or dir == "W" then
                        x1, y1 = cx - half, cy
                        x2, y2 = cx + half, cy
                    else
                        x1, y1 = cx, cy - half
                        x2, y2 = cx, cy + half
                    end
                    local scale = math.min(1, 1 / math.max(I, 0.001))
                    Particles.addBeamTrail(x1, y1, x2, y2,
                        math.min(beam.r * scale, 1),
                        math.min(beam.g * scale, 1),
                        math.min(beam.b * scale, 1),
                        I, dt)
                end
            end
        end

        if not self.gameOver and self.session.isOver then
            self.gameOver = true
            self.gameOverTime = 0
            -- Save best score
            local score = math.floor(self.session.totalScore)
            if score > self.bestScore then
                self.bestScore = score
                if _G.Settings and _G.Settings.set then
                    _G.Settings.set("cf_best_score", score)
                end
            end
        end
    end

    if self.gameOver then
        self.gameOverTime = self.gameOverTime + dt
    end
end

function CF:draw()
    local sw, sh = self.sw, self.sh
    local cs = self.cellSize
    local playH = sh - self.trayH
    local ox = -self.camX
    local oy = -self.camY

    -- Store gamma in a global accessible to renderer for source pulse
    _G._cf_gamma = self.session and self.session.gamma or 0.5

    love.graphics.push("all")
    love.graphics.setColor(0.06, 0.06, 0.10, 1)
    love.graphics.rectangle("fill", 0, 0, sw, sh)
    love.graphics.pop()

    -- Scissor so world drawing doesn't bleed over the tray
    love.graphics.setScissor(0, 0, sw, playH)

    Renderer.drawGrid(ox, oy, cs, self.gridW, self.gridH)
    Renderer.drawHoles(self.grid:getHoles(), ox, oy, cs, self.deliveredBeams)
    Renderer.drawBeams(self.beams, ox, oy, cs)
    Renderer.drawBeamJunctions(self.beams, ox, oy, cs)
    Particles.draw()
    Renderer.drawObjects(self.grid, self.rhoMap, ox, oy, cs, self.session)

    if self.selectedCell and self.grid:get(self.selectedCell.x, self.selectedCell.y) then
        Renderer.drawSelectionRing(self.selectedCell, ox, oy, cs)
        self:_drawRotateButtons()
    end

    -- Ghost preview during tray drag
    if self.trayDragId and self.trayDragType and self.trayDragType ~= "ERASER" and self.trayDragCurX and self.trayDragCurY then
        local gx, gy = self:_screenToGrid(self.trayDragCurX, self.trayDragCurY)
        local validDrop = self:_isValidCell(gx, gy) and not self.grid:getHole(gx, gy) and not self.grid:get(gx, gy)
        local ghostR = cs * 0.38
        if validDrop then
            love.graphics.push("all")
            love.graphics.setColor(0.4, 0.8, 0.4, 0.25)
            love.graphics.rectangle("fill", ox + (gx - 1) * cs, oy + (gy - 1) * cs, cs, cs)
            love.graphics.pop()
            love.graphics.push("all")
            local snapCx = ox + (gx - 0.5) * cs
            local snapCy = oy + (gy - 0.5) * cs
            Renderer._drawTrayIcon(self.trayDragType, snapCx, snapCy, ghostR, false, self.defaultConfigs[self.trayDragType] or {})
            love.graphics.pop()
        else
            love.graphics.push("all")
            love.graphics.setColor(1, 1, 1, 0.22)
            Renderer._drawTrayIcon(self.trayDragType, self.trayDragCurX, self.trayDragCurY, ghostR, false, self.defaultConfigs[self.trayDragType] or {})
            love.graphics.pop()
        end
    end

    -- Scroll edge indicators
    self:_drawScrollIndicators(playH)

    love.graphics.setScissor()  -- reset before drawing HUD/tray

    if self.gameOver then
        self:_drawGameOver()
    end

    Renderer.drawTray(sw, sh, self.trayH, cs, self.selectedTrayType, self.defaultConfigs)

    if self.moveDragId then
        self:_drawTrashZone()
    end

    if self.pickerCell then
        self:_drawColorPicker()
    end
end

function CF:_drawRotateButtons()
    if not self.selectedCell then return end

    local gx0, gy0 = self.selectedCell.x, self.selectedCell.y
    local scx = self.gridOffX + (gx0 - 0.5) * self.cellSize
    local scy = self.gridOffY + (gy0 - 0.5) * self.cellSize
    local btnR = self.cellSize * 0.40

    local leftX  = math.max(btnR + 4, scx - self.cellSize * 0.9)
    local rightX = math.min(self.sw - btnR - 4, scx + self.cellSize * 0.9)

    love.graphics.push("all")

    local chev = btnR * 0.35

    -- Left button (CCW — < chevron)
    love.graphics.setColor(0.12, 0.15, 0.22, 0.90)
    love.graphics.circle("fill", leftX, scy, btnR)
    love.graphics.setColor(0.70, 0.80, 1.00, 0.85)
    love.graphics.setLineWidth(2)
    love.graphics.circle("line", leftX, scy, btnR)

    love.graphics.setColor(1, 1, 1, 0.95)
    love.graphics.setLineWidth(3.5)
    love.graphics.setLineJoin("miter")
    love.graphics.line(
        leftX + chev * 0.5, scy - chev,
        leftX - chev * 0.5, scy,
        leftX + chev * 0.5, scy + chev
    )

    -- Right button (CW — > chevron)
    love.graphics.setColor(0.12, 0.15, 0.22, 0.90)
    love.graphics.circle("fill", rightX, scy, btnR)
    love.graphics.setColor(0.70, 0.80, 1.00, 0.85)
    love.graphics.setLineWidth(2)
    love.graphics.circle("line", rightX, scy, btnR)

    love.graphics.setColor(1, 1, 1, 0.95)
    love.graphics.setLineWidth(3.5)
    love.graphics.setLineJoin("miter")
    love.graphics.line(
        rightX - chev * 0.5, scy - chev,
        rightX + chev * 0.5, scy,
        rightX - chev * 0.5, scy + chev
    )

    love.graphics.pop()
end

function CF:_drawScrollIndicators(playH)
    local maxCamX = math.max(0, self.gridW * self.cellSize - self.sw)
    local maxCamY = math.max(0, self.gridH * self.cellSize - playH)
    local barW, barH = 36, 4

    love.graphics.push("all")
    love.graphics.setColor(1, 1, 1, 0.18)
    if self.camY > 0 then
        love.graphics.rectangle("fill", (self.sw - barW) / 2, 6, barW, barH, 2, 2)
    end
    if self.camY < maxCamY then
        love.graphics.rectangle("fill", (self.sw - barW) / 2, playH - 10, barW, barH, 2, 2)
    end
    if self.camX > 0 then
        love.graphics.rectangle("fill", 6, (playH - barW) / 2, barH, barW, 2, 2)
    end
    if self.camX < maxCamX then
        love.graphics.rectangle("fill", self.sw - 10, (playH - barW) / 2, barH, barW, 2, 2)
    end
    love.graphics.pop()
end

function CF:_drawTrashZone()
    local highlighted = self.moveDragCurSY ~= nil and self.moveDragCurSY >= (self.sh - self.trayH)
    Renderer.drawTrashZone(self.sw, self.sh, self.trayH, highlighted, self.time)
end

function CF:_drawGameOver()
    local sw, sh = self.sw, self.sh
    -- Fade-in dim overlay (alpha increases from 0 to 0.7 over 1 second)
    local fadeAlpha = math.min(self.gameOverTime, 1.0) * 0.7
    love.graphics.push("all")
    love.graphics.setColor(0.04, 0.04, 0.08, fadeAlpha)
    love.graphics.rectangle("fill", 0, 0, sw, sh - self.trayH)
    love.graphics.pop()

    -- Only show panel after 0.5 seconds (after fade settles)
    if self.gameOverTime < 0.5 then return end
    local panelAlpha = math.min((self.gameOverTime - 0.5) * 2, 1.0)

    local panelW = math.min(sw * 0.82, 340)
    local panelH = 260
    local px = (sw - panelW) / 2
    local py = (sh - self.trayH - panelH) / 2

    love.graphics.push("all")
    -- Panel bg
    love.graphics.setColor(0.10, 0.10, 0.16, panelAlpha * 0.97)
    love.graphics.rectangle("fill", px, py, panelW, panelH, 16, 16)
    love.graphics.setColor(0.45, 0.30, 0.65, panelAlpha)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", px, py, panelW, panelH, 16, 16)

    local score = math.floor(self.session.totalScore)
    local isNewBest = (score >= self.bestScore and score > 0)

    -- Title
    love.graphics.setColor(0.85, 0.65, 1.0, panelAlpha)
    if FontManager and FontManager.get then
        love.graphics.setFont(FontManager.get("title") or love.graphics.getFont())
    end
    love.graphics.printf("NETWORK COLLAPSED", px, py + 24, panelW, "center")

    -- Score
    love.graphics.setColor(1.0, 1.0, 1.0, panelAlpha)
    if FontManager and FontManager.get then
        love.graphics.setFont(FontManager.get("body") or love.graphics.getFont())
    end
    love.graphics.printf("Score: " .. score, px, py + 72, panelW, "center")

    -- Best score
    if isNewBest then
        love.graphics.setColor(1.0, 0.85, 0.2, panelAlpha)
        love.graphics.printf("NEW BEST!", px, py + 100, panelW, "center")
    else
        love.graphics.setColor(0.6, 0.6, 0.7, panelAlpha)
        love.graphics.printf("Best: " .. self.bestScore, px, py + 100, panelW, "center")
    end

    -- Buttons: "Play Again" and "Exit"
    local btnW = (panelW - 48) / 2
    local btnH = 52
    local btnY = py + panelH - btnH - 20

    -- Play Again button
    local playX = px + 16
    love.graphics.setColor(0.22, 0.65, 0.35, panelAlpha)
    love.graphics.rectangle("fill", playX, btnY, btnW, btnH, 10, 10)
    love.graphics.setColor(1, 1, 1, panelAlpha)
    if FontManager and FontManager.get then
        love.graphics.setFont(FontManager.get("body") or love.graphics.getFont())
    end
    love.graphics.printf("Play Again", playX, btnY + (btnH - 18) / 2, btnW, "center")

    -- Exit button
    local exitX = px + panelW / 2 + 8
    love.graphics.setColor(0.55, 0.18, 0.22, panelAlpha)
    love.graphics.rectangle("fill", exitX, btnY, btnW, btnH, 10, 10)
    love.graphics.setColor(1, 1, 1, panelAlpha)
    love.graphics.printf("Exit", exitX, btnY + (btnH - 18) / 2, btnW, "center")

    love.graphics.pop()
end

function CF:_drawColorPicker()
    local sw, sh = self.sw, self.sh
    local panelW, panelH = 200, 80
    local px = (sw - panelW) / 2
    local py = ((sh - self.trayH) - panelH) / 2

    love.graphics.push("all")
    -- Background panel
    love.graphics.setColor(0.12, 0.12, 0.18, 0.95)
    love.graphics.rectangle("fill", px, py, panelW, panelH, 8, 8)
    love.graphics.setColor(0.4, 0.4, 0.55, 1)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", px, py, panelW, panelH, 8, 8)

    local btnW, btnH = 54, 54
    local btnY = py + (panelH - btnH) / 2
    local buttons = {
        { label = "R", color = { 1.0, 0.2, 0.2, 0.9 }, x = px + 10 },
        { label = "G", color = { 0.2, 1.0, 0.2, 0.9 }, x = px + 73 },
        { label = "B", color = { 0.3, 0.5, 1.0, 0.9 }, x = px + 136 },
    }

    if FontManager and FontManager.get then
        love.graphics.setFont(FontManager.get("caption") or love.graphics.getFont())
    end

    for _, btn in ipairs(buttons) do
        love.graphics.setColor(btn.color[1], btn.color[2], btn.color[3], btn.color[4])
        love.graphics.rectangle("fill", btn.x, btnY, btnW, btnH, 6, 6)
        love.graphics.setColor(1, 1, 1, 0.8)
        love.graphics.setLineWidth(1.5)
        love.graphics.rectangle("line", btn.x, btnY, btnW, btnH, 6, 6)

        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.printf(btn.label, btn.x, btnY + (btnH / 2) - 8, btnW, "center")
    end
    love.graphics.pop()
end

function CF:onInput(action, pressed, meta)
    meta = meta or {}

    if action == "UI_BACK" then
        if pressed then
            if SceneManager and SceneManager.pop then
                SceneManager.pop()
            end
        end
        return
    end

    if action == "TAP" then
        if not pressed then return end

        -- Refresh collapsed object on tap
        if meta.x and meta.y then
            local gx, gy = self:_screenToGrid(meta.x, meta.y)
            if self:_isValidCell(gx, gy) then
                local cell = self.grid:get(gx, gy)
                if cell and Session.isCollapsed(self.session, gx, gy) then
                    Session.restoreVertex(self.session, gx, gy)
                    self.solverDirty = true
                    if Foley and Foley.play then Foley.play("confirm") end
                    return
                end
            end
        end

        -- Arc rotation button tap check (only when object is selected)
        if self.selectedCell and meta.x and meta.y then
            local gx0, gy0 = self.selectedCell.x, self.selectedCell.y
            local scx = self.gridOffX + (gx0 - 0.5) * self.cellSize
            local scy = self.gridOffY + (gy0 - 0.5) * self.cellSize
            local btnR = self.cellSize * 0.40
            local leftX  = math.max(btnR + 4, scx - self.cellSize * 0.9)
            local rightX = math.min(self.sw - btnR - 4, scx + self.cellSize * 0.9)
            local function dsq(ax,ay,bx,by) return (ax-bx)^2+(ay-by)^2 end
            local hitR = btnR * 1.4   -- generous hit target
            if dsq(meta.x, meta.y, leftX, scy) <= hitR*hitR then
                self:_rotateCurrent(-1)
                return
            end
            if dsq(meta.x, meta.y, rightX, scy) <= hitR*hitR then
                self:_rotateCurrent(1)
                return
            end
        end

        -- Game-over panel button taps
        if self.gameOver and self.gameOverTime >= 0.5 then
            local panelW = math.min(self.sw * 0.82, 340)
            local panelH = 260
            local px = (self.sw - panelW) / 2
            local py = (self.sh - self.trayH - panelH) / 2
            local btnW = (panelW - 48) / 2
            local btnH = 52
            local btnY = py + panelH - btnH - 20
            local playX = px + 16
            local exitX = px + panelW / 2 + 8
            local mx, my = meta.x or 0, meta.y or 0

            if my >= btnY and my <= btnY + btnH then
                if mx >= playX and mx <= playX + btnW then
                    -- Play Again: restart session
                    if Foley and Foley.play then Foley.play("confirm") end
                    self:load(nil)
                    return
                elseif mx >= exitX and mx <= exitX + btnW then
                    -- Exit
                    if Foley and Foley.play then Foley.play("tap") end
                    if SceneManager and SceneManager.pop then SceneManager.pop() end
                    return
                end
            end
            return  -- consume all taps while game over panel is showing
        end

        -- Source color picker tap check
        if self.pickerCell then
            local panelW, panelH = 200, 80
            local px = (self.sw - panelW) / 2
            local py = ((self.sh - self.trayH) - panelH) / 2
            local btnW, btnH = 54, 54
            local btnY = py + (panelH - btnH) / 2
            local buttons = {
                { label = "R", x = px + 10 },
                { label = "G", x = px + 73 },
                { label = "B", x = px + 136 },
            }

            local chosenColor = nil
            for _, btn in ipairs(buttons) do
                if meta.x and meta.y and meta.x >= btn.x and meta.x <= btn.x + btnW and meta.y >= btnY and meta.y <= btnY + btnH then
                    chosenColor = btn.label
                    break
                end
            end

            if chosenColor then
                local cellObj = self.grid:get(self.pickerCell.x, self.pickerCell.y)
                if cellObj and cellObj.config then
                    cellObj.config.color = chosenColor
                    if self.defaultConfigs and self.defaultConfigs.SOURCE then
                        self.defaultConfigs.SOURCE.color = chosenColor
                    end
                end
                self.solverDirty = true
                if Foley and Foley.play then
                    Foley.play("click")
                end
            end
            self.pickerCell = nil
            return
        end

        -- Tray tap: only handle ERASER selection; all other types use drag-to-place
        if meta.x and meta.y and self:_isTrayCoord(meta.x, meta.y) then
            local tappedType = self:_traySlotAt(meta.x, meta.y)
            if tappedType == "ERASER" then
                self.selectedTrayType = "ERASER"
                self.selectedCell = nil
            end
            return
        end

        -- Grid cell tap check
        if not (meta.x and meta.y) then
            self.selectedCell = nil
            return
        end

        local gx, gy = self:_screenToGrid(meta.x, meta.y)
        if not self:_isValidCell(gx, gy) then
            self.selectedCell = nil
            return
        end

        local cell = self.grid:get(gx, gy)
        local isHole = self.grid:getHole(gx, gy)

        -- If eraser selected, delete object at tap
        if self.selectedTrayType == "ERASER" then
            if cell and not isHole then
                if Session.isCollapsed(self.session, gx, gy) then
                    Session.restoreVertex(self.session, gx, gy)
                end
                self:_removeObject(gx, gy)
                self.selectedCell = nil
            end
            return
        end

        -- Tap on occupied cell: move or select
        if cell and not isHole then
            if self.selectedCell and (self.selectedCell.x ~= gx or self.selectedCell.y ~= gy) then
                -- Different selected object already → just select this one
                self.selectedCell = { x = gx, y = gy }
                self.selectedTrayType = nil
                return
            end
            if self.selectedCell and self.selectedCell.x == gx and self.selectedCell.y == gy then
                -- Tap same selected cell → open color picker if SOURCE, else deselect
                if cell.type == "SOURCE" then
                    self.pickerCell = { x = gx, y = gy }
                else
                    self.selectedCell = nil
                end
                return
            end
            -- Not selected yet → select it
            self.selectedCell = { x = gx, y = gy }
            self.selectedTrayType = nil
            return
        end

        -- Tap on empty cell
        if not isHole then
            if self.selectedCell then
                -- Move selected object here
                local selCell = self.grid:get(self.selectedCell.x, self.selectedCell.y)
                if selCell then
                    local prevType = selCell.type
                    local prevConfig = selCell.config
                    self.grid:remove(self.selectedCell.x, self.selectedCell.y)
                    self:_placeObject(gx, gy, prevType, prevConfig)
                    -- Restore vertex state if collapsed
                    if Session.isCollapsed(self.session, self.selectedCell.x, self.selectedCell.y) then
                        Session.restoreVertex(self.session, self.selectedCell.x, self.selectedCell.y)
                    end
                    self.selectedCell = { x = gx, y = gy }
                    return
                end
            end
            -- Tap empty with nothing selected → deselect
            self.selectedCell = nil
            return
        end

        -- Tap on hole → deselect
        self.selectedCell = nil
        return
    end

    if action == "LONG_PRESS" then
        if not pressed then return end
        if not (meta.x and meta.y) then return end
        local gx, gy = self:_screenToGrid(meta.x, meta.y)
        if self:_isValidCell(gx, gy) and not self.grid:getHole(gx, gy) and self.grid:get(gx, gy) then
            self:_removeObject(gx, gy)
            self.selectedCell = nil
        end
        return
    end

    if action == "DRAG" then
        local dragId = meta.id or 1

        if pressed then
            -- 1. Disambiguation: initiate drag mode when no drag is currently active
            if self.trayDragId == nil and self.moveDragId == nil and not self.panDragActive then
                if self:_isTrayCoord(meta.x or 0, meta.y or 0) then
                    local objType = self:_traySlotAt(meta.x or 0, meta.y or 0)
                    if objType and objType ~= "ERASER" then
                        self.trayDragId   = dragId
                        self.trayDragType = objType
                        self.trayDragCurX = meta.x
                        self.trayDragCurY = meta.y
                        self.selectedTrayType = nil
                        self.selectedCell = nil
                        return
                    end
                else
                    local gx, gy = self:_screenToGrid(meta.x or 0, meta.y or 0)
                    if self:_isValidCell(gx, gy) and not self.grid:getHole(gx, gy) and self.grid:get(gx, gy) then
                        -- MOVE MODE
                        self.moveDragId   = dragId
                        self.moveDragSrc  = { x = gx, y = gy }
                        self.moveDragCur  = { x = gx, y = gy }
                        self.moveDragCurSY = meta.y
                        self.selectedCell = { x = gx, y = gy }
                        return
                    else
                        -- PAN MODE — empty cell, hole, or off-grid
                        self.panDragActive  = true
                        self.panStartX      = meta.x or 0
                        self.panStartY      = meta.y or 0
                        self.panCamStartX   = self.camX
                        self.panCamStartY   = self.camY
                        return
                    end
                end
            end

            -- 2. Update active drag mode
            if self.trayDragId then
                if meta.x and meta.y then
                    self.trayDragCurX = meta.x
                    self.trayDragCurY = meta.y
                end
                return
            elseif self.moveDragId then
                local gx, gy = self:_screenToGrid(meta.x or 0, meta.y or 0)
                self.moveDragCur = { x = gx, y = gy }
                self.moveDragCurSY = meta.y
                if self.moveDragCurSY and self.moveDragCurSY >= (self.sh - self.trayH) then
                    self.selectedCell = nil
                elseif self:_isValidCell(gx, gy) then
                    self.selectedCell = { x = gx, y = gy }
                end
                return
            elseif self.panDragActive then
                self.camX = self.panCamStartX - ((meta.x or 0) - self.panStartX)
                self.camY = self.panCamStartY - ((meta.y or 0) - self.panStartY)
                self:_clampCamera()
                return
            end
        else
            -- DRAG RELEASE — clear selection unconditionally on any finger lift
            self.selectedCell = nil
            if self.trayDragId then
                if self.trayDragCurX and self.trayDragCurY and self.trayDragType then
                    local gx, gy = self:_screenToGrid(self.trayDragCurX, self.trayDragCurY)
                    if self:_isValidCell(gx, gy) and not self.grid:getHole(gx, gy) and not self.grid:get(gx, gy) then
                        local cfg = self:_defaultConfig(self.trayDragType)
                        self:_placeObject(gx, gy, self.trayDragType, cfg)
                        if self.trayDragType == "SOURCE" then
                            self.pickerCell = { x = gx, y = gy }
                        end
                    end
                end
                self.selectedCell = nil
                self.trayDragId   = nil
                self.trayDragType = nil
                self.trayDragCurX = nil
                self.trayDragCurY = nil
                return
            elseif self.moveDragId then
                if meta.y then
                    self.moveDragCurSY = meta.y
                end
                -- Check if released onto tray (delete)
                local releaseInTray = self.moveDragCurSY ~= nil 
                    and self.moveDragCurSY >= (self.sh - self.trayH)

                if releaseInTray then
                    -- Delete the source object
                    local srcCell = self.moveDragSrc and self.grid:get(self.moveDragSrc.x, self.moveDragSrc.y)
                    if srcCell then
                        if Session.isCollapsed(self.session, self.moveDragSrc.x, self.moveDragSrc.y) then
                            Session.restoreVertex(self.session, self.moveDragSrc.x, self.moveDragSrc.y)
                        end
                        self:_removeObject(self.moveDragSrc.x, self.moveDragSrc.y)
                    end
                    self.selectedCell = nil
                    self.moveDragId   = nil
                    self.moveDragSrc  = nil
                    self.moveDragCur  = nil
                    self.moveDragCurSY = nil
                    return
                end

                local final_x, final_y
                if self.moveDragCur then
                    final_x = self.moveDragCur.x
                    final_y = self.moveDragCur.y
                end

                local valid_drop = final_x ~= nil
                    and self.moveDragSrc ~= nil
                    and self:_isValidCell(final_x, final_y)
                    and not self.grid:getHole(final_x, final_y)
                    and self.grid:get(final_x, final_y) == nil
                    and (final_x ~= self.moveDragSrc.x or final_y ~= self.moveDragSrc.y)

                if valid_drop then
                    local srcCell = self.grid:get(self.moveDragSrc.x, self.moveDragSrc.y)
                    if srcCell then
                        if Session.isCollapsed(self.session, self.moveDragSrc.x, self.moveDragSrc.y) then
                            Session.restoreVertex(self.session, self.moveDragSrc.x, self.moveDragSrc.y)
                        end
                        self.grid:remove(self.moveDragSrc.x, self.moveDragSrc.y)
                        self:_placeObject(final_x, final_y, srcCell.type, srcCell.config)
                        self.solverDirty = true
                    end
                end

                self.selectedCell = nil
                self.moveDragId   = nil
                self.moveDragSrc  = nil
                self.moveDragCur  = nil
                self.moveDragCurSY = nil
                return
            elseif self.panDragActive then
                self.panDragActive = false
                return
            end
        end
        return
    end
end

return CF

-- FILE: ~/love2d-iphone/game/scenes/chromatic_flow.lua

local Clay     = require "clay"
local Grid     = require "game.chromatic.grid"
local Solver   = require "game.chromatic.solver"
local Scoring  = require "game.chromatic.scoring"
local Session  = require "game.chromatic.session"
local Renderer = require "game.chromatic.renderer"
local Particles = require "game.chromatic.particles"

local CF = {}

function CF:load(data)
    local sw = _G.windowWidth  or love.graphics.getWidth()
    local sh = _G.windowHeight or love.graphics.getHeight()
    self.sw, self.sh = sw, sh
    self.trayH = 120
    self.cellSize = math.floor(math.min(sw / 12, (sh - self.trayH) / 16))
    self.gridOffX = math.floor((sw - self.cellSize * 12) / 2)
    self.gridOffY = math.floor(((sh - self.trayH) - self.cellSize * 16) / 2)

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

    -- Interaction state
    self.selectedTrayType = nil   -- "SOURCE"/"MIRROR"/etc. currently selected in tray
    self.selectedCell     = nil   -- {x,y} of selected placed object, or nil
    self.dragId           = nil   -- touch id currently dragging
    self.dragOrigin       = nil   -- {x,y} screen where drag started
    self.dragState        = nil   -- nil | { kind="tray"/"grid", objType, config, liftedCell }
    self.ghostPos         = nil   -- {x,y} current finger screen pos for ghost
    self.pickerCell       = nil   -- {x,y} of source that needs color pick, or nil

    Particles.clear()
end

function CF:unload() end
function CF:pause() end
function CF:resume() end

function CF:_screenToGrid(sx, sy)
    local gx = math.floor((sx - self.gridOffX) / self.cellSize) + 1
    local gy = math.floor((sy - self.gridOffY) / self.cellSize) + 1
    return gx, gy
end

function CF:_isValidCell(gx, gy)
    return gx >= 1 and gx <= 12 and gy >= 1 and gy <= 16
end

function CF:_isTrayCoord(sx, sy)
    return sy >= (self.sh - self.trayH) and sy <= self.sh and sx >= 0 and sx <= self.sw
end

function CF:_traySlotAt(sx, sy)
    if not self:_isTrayCoord(sx, sy) then return nil end
    local types = { "SOURCE", "MIRROR", "SPLITTER", "PRISM", "COMBINER", "BOOSTER", "WALL" }
    local slotW = self.sw / 7
    local slotIndex = math.floor(sx / slotW) + 1
    if slotIndex >= 1 and slotIndex <= 7 then
        return types[slotIndex]
    end
    return nil
end

function CF:_defaultConfig(objType)
    if objType == "SOURCE" then
        return { color = "R", dir = "E" }
    elseif objType == "MIRROR" then
        return { orient = "NW" }
    elseif objType == "SPLITTER" then
        return { outputs = { "N", "E" } }
    elseif objType == "PRISM" then
        return { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" }
    elseif objType == "COMBINER" then
        return { inputFaces = { "N", "W" }, outputFace = "E" }
    elseif objType == "BOOSTER" then
        return { feedFace = "N", passFace = "W", exitFace = "E" }
    elseif objType == "WALL" then
        return {}
    end
    return {}
end

function CF:_cycleConfig(objType, config)
    config = config or {}
    if objType == "SOURCE" then
        local dirs = { E = "S", S = "W", W = "N", N = "E" }
        local curDir = config.dir or "E"
        return { color = config.color or "R", dir = dirs[curDir] or "E" }

    elseif objType == "MIRROR" then
        local orients = { NW = "NE", NE = "SE", SE = "SW", SW = "NW" }
        local curOrient = config.orient or "NW"
        return { orient = orients[curOrient] or "NW" }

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

        local nextIdx = foundIdx and ((foundIdx % #presets) + 1) or 1
        local nextPreset = presets[nextIdx]
        local newOutputs = {}
        for i, v in ipairs(nextPreset) do newOutputs[i] = v end
        return { outputs = newOutputs }

    elseif objType == "PRISM" then
        local curIn = config.inputFace or "W"
        if curIn == "W" then
            return { inputFace = "N", outputR = "E", outputG = "S", outputB = "W" }
        elseif curIn == "N" then
            return { inputFace = "E", outputR = "S", outputG = "W", outputB = "N" }
        elseif curIn == "E" then
            return { inputFace = "S", outputR = "W", outputG = "N", outputB = "E" }
        else
            return { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" }
        end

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
        local nextIdx = foundIdx and ((foundIdx % #presets) + 1) or 1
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
        local nextIdx = foundIdx and ((foundIdx % #presets) + 1) or 1
        local p = presets[nextIdx]
        return { feedFace = p.feedFace, passFace = p.passFace, exitFace = p.exitFace }

    elseif objType == "WALL" then
        return {}
    end

    return {}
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
    local ox, oy = self.gridOffX, self.gridOffY

    -- Store gamma in a global accessible to renderer for source pulse
    _G._cf_gamma = self.session and self.session.gamma or 0.5

    love.graphics.push("all")
    love.graphics.setColor(0.06, 0.06, 0.10, 1)
    love.graphics.rectangle("fill", 0, 0, sw, sh)
    love.graphics.pop()

    Renderer.drawGrid(ox, oy, cs, 12, 16)
    Renderer.drawHoles(self.grid:getHoles(), ox, oy, cs, self.deliveredBeams)
    Renderer.drawBeams(self.beams, ox, oy, cs)
    Particles.draw()
    Renderer.drawObjects(self.grid, self.rhoMap, ox, oy, cs, self.session)

    if self.selectedCell then
        Renderer.drawSelectionRing(self.selectedCell, ox, oy, cs)
    end

    if self.dragState and self.ghostPos then
        Renderer.drawGhost(self.dragState, self.ghostPos, ox, oy, cs)
    end

    if self.gameOver then
        self:_drawGameOver()
    end

    Renderer.drawTray(sw, sh, self.trayH, cs, self.selectedTrayType)

    if self.pickerCell then
        self:_drawColorPicker()
    end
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
                end
                self.solverDirty = true
                if Foley and Foley.play then
                    Foley.play("click")
                end
            end
            self.pickerCell = nil
            return
        end

        -- Tray tap check
        if meta.x and meta.y and self:_isTrayCoord(meta.x, meta.y) then
            self.selectedTrayType = self:_traySlotAt(meta.x, meta.y)
            self.selectedCell = nil
            return
        end

        -- Grid cell tap check
        if not (meta.x and meta.y) then
            self.selectedCell = nil
            return
        end

        local gx, gy = self:_screenToGrid(meta.x, meta.y)
        if not self:_isValidCell(gx, gy) or self.grid:getHole(gx, gy) then
            self.selectedCell = nil
            return
        end

        local cell = self.grid:get(gx, gy)
        if cell then
            if self.selectedCell and self.selectedCell.x == gx and self.selectedCell.y == gy then
                local newConfig = self:_cycleConfig(cell.type, cell.config)
                cell.config = newConfig
                self.solverDirty = true
                if Foley and Foley.play then
                    Foley.play("click")
                end
            else
                self.selectedCell = { x = gx, y = gy }
            end
        else
            self.selectedCell = nil
        end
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
        local currentTouchId = meta.id or 1
        if pressed then
            if self.dragId == nil then
                self.dragId = currentTouchId
                local origin = {
                    x = (meta.x or 0) - (meta.dx or 0),
                    y = (meta.y or 0) - (meta.dy or 0)
                }
                self.dragOrigin = origin

                if self:_isTrayCoord(origin.x, origin.y) then
                    local slotType = self:_traySlotAt(origin.x, origin.y)
                    if slotType then
                        self.dragState = {
                            kind = "tray",
                            objType = slotType,
                            config = self:_defaultConfig(slotType)
                        }
                        self.selectedTrayType = slotType
                    else
                        self.dragState = nil
                    end
                else
                    local ogx, ogy = self:_screenToGrid(origin.x, origin.y)
                    if self:_isValidCell(ogx, ogy) and not self.grid:getHole(ogx, ogy) then
                        local cell = self.grid:get(ogx, ogy)
                        if cell then
                            local cellType = cell.type
                            local cellConfig = cell.config
                            self.grid:remove(ogx, ogy)
                            self.solverDirty = true
                            self.dragState = {
                                kind = "grid",
                                objType = cellType,
                                config = cellConfig,
                                liftedCell = { x = ogx, y = ogy }
                            }
                            self.selectedCell = nil
                        else
                            self.dragState = nil
                        end
                    else
                        self.dragState = nil
                    end
                end
            end

            if self.dragId == currentTouchId and self.dragState then
                self.ghostPos = { x = meta.x or 0, y = meta.y or 0 }
            end
        else
            -- DRAG release (pressed == false)
            if self.dragId == currentTouchId then
                if self.dragState then
                    local gx, gy = self:_screenToGrid(meta.x or 0, meta.y or 0)
                    local isValid = self:_isValidCell(gx, gy) and not self.grid:getHole(gx, gy)
                    local isLiftedSame = self.dragState.liftedCell and (self.dragState.liftedCell.x == gx and self.dragState.liftedCell.y == gy)
                    local isOccupied = self.grid:get(gx, gy) ~= nil

                    if isValid and (not isOccupied or isLiftedSame) then
                        self:_placeObject(gx, gy, self.dragState.objType, self.dragState.config)
                        if self.dragState.objType == "SOURCE" and self.dragState.kind == "tray" then
                            self.pickerCell = { x = gx, y = gy }
                        end
                        self.selectedCell = { x = gx, y = gy }
                    elseif self.dragState.kind == "grid" and self.dragState.liftedCell then
                        self:_placeObject(self.dragState.liftedCell.x, self.dragState.liftedCell.y, self.dragState.objType, self.dragState.config)
                    end
                    self.dragState = nil
                end
                self.dragId = nil
                self.ghostPos = nil
            end
        end
        return
    end
end

return CF

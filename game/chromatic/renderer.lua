-- FILE: ~/love2d-iphone/game/chromatic/renderer.lua

local Session = require "game.chromatic.session"
local Scoring = require "game.chromatic.scoring"

local Renderer = {}

-- Cell center in screen coordinates
local function cellCenter(gx, gy, ox, oy, cs)
    return ox + (gx - 0.5) * cs, oy + (gy - 0.5) * cs
end

-- Cell top-left corner
local function cellOrigin(gx, gy, ox, oy, cs)
    return ox + (gx - 1) * cs, oy + (gy - 1) * cs
end

function Renderer.drawGrid(ox, oy, cs, gridW, gridH)
    gridW = gridW or 12
    gridH = gridH or 16
    love.graphics.push("all")

    -- Dim grid lines
    love.graphics.setColor(0.18, 0.18, 0.24, 1)
    love.graphics.setLineWidth(1)

    for i = 0, gridW do
        local x = ox + i * cs
        love.graphics.line(x, oy, x, oy + gridH * cs)
    end

    for j = 0, gridH do
        local y = oy + j * cs
        love.graphics.line(ox, y, ox + gridW * cs, y)
    end

    -- Grid border slightly brighter
    love.graphics.setColor(0.30, 0.30, 0.40, 1)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", ox, oy, gridW * cs, gridH * cs)

    love.graphics.pop()
end

function Renderer.drawBeams(beams, ox, oy, cs)
    if not beams then return end
    love.graphics.push("all")
    for key, beam in pairs(beams) do
        local gx, gy, dir = key:match("^(-?%d+),(-?%d+),([NESW])$")
        if gx and gy and dir then
            gx, gy = tonumber(gx), tonumber(gy)
            local br = beam.r or 0
            local bg = beam.g or 0
            local bb = beam.b or 0
            local I  = br + bg + bb
            if I > 0.001 then
                -- Normalize color if I > 1 (from boosters)
                local scale = (I > 1) and (1.0 / math.max(I * 0.8, 1)) or 1.0
                local r = math.min(br * scale, 1)
                local g = math.min(bg * scale, 1)
                local b = math.min(bb * scale, 1)

                local cx, cy = cellCenter(gx, gy, ox, oy, cs)
                local half = cs * 0.5
                local x1, y1, x2, y2
                if dir == "E" or dir == "W" then
                    x1, y1, x2, y2 = cx - half, cy, cx + half, cy
                else
                    x1, y1, x2, y2 = cx, cy - half, cx, cy + half
                end

                local alpha = math.min(1, I * 0.6 + 0.4)
                local lineW = math.max(2, math.min(I * 3, cs * 0.3))

                -- Glow pass
                love.graphics.setColor(r, g, b, alpha * 0.25)
                love.graphics.setLineWidth(lineW + 6)
                love.graphics.line(x1, y1, x2, y2)

                -- Core pass
                love.graphics.setColor(r, g, b, alpha)
                love.graphics.setLineWidth(lineW)
                love.graphics.line(x1, y1, x2, y2)
            end
        end
    end
    love.graphics.pop()
end

function Renderer.drawHoles(holes, ox, oy, cs, deliveredBeams)
    if not holes then return end
    love.graphics.push("all")
    for _, hole in ipairs(holes) do
        local cx = ox + (hole.x - 0.5) * cs
        local cy = oy + (hole.y - 0.5) * cs
        local r  = cs * 0.38
        local t  = hole.target or { r = 1, g = 1, b = 1 }

        local delivered = deliveredBeams and deliveredBeams[hole]
        local matchInfo = { match = 0, cosSim = 0 }
        if delivered then
            matchInfo = Scoring.matchInfo(delivered, hole)
        end

        -- Base ring: target color, partially transparent
        love.graphics.setColor(t.r, t.g, t.b, 0.4)
        love.graphics.setLineWidth(cs * 0.06)
        love.graphics.circle("line", cx, cy, r)

        -- Match ring: full target color, thickness proportional to match score
        if matchInfo.match > 0 then
            local thickness = cs * 0.06 + matchInfo.match * cs * 0.12
            love.graphics.setLineWidth(thickness)
            love.graphics.setColor(t.r, t.g, t.b, 0.9)
            love.graphics.circle("line", cx, cy, r)
        end

        -- Inner fill (dim)
        love.graphics.setColor(t.r * 0.15, t.g * 0.15, t.b * 0.15, 1)
        love.graphics.circle("fill", cx, cy, r - cs * 0.06)

        -- Entry direction indicator: a small arrow pointing FROM the required entry direction (inward toward center)
        local arrLen = cs * 0.2
        local arrW   = cs * 0.12
        love.graphics.setColor(t.r, t.g, t.b, 0.9)

        if hole.entryDir == "N" then
            -- Top of hole, pointing DOWN (+Y)
            love.graphics.polygon("fill",
                cx - arrW * 0.5, cy - r - arrLen,
                cx + arrW * 0.5, cy - r - arrLen,
                cx,              cy - r
            )
        elseif hole.entryDir == "E" then
            -- Right of hole, pointing LEFT (-X)
            love.graphics.polygon("fill",
                cx + r + arrLen, cy - arrW * 0.5,
                cx + r + arrLen, cy + arrW * 0.5,
                cx + r,          cy
            )
        elseif hole.entryDir == "S" then
            -- Bottom of hole, pointing UP (-Y)
            love.graphics.polygon("fill",
                cx - arrW * 0.5, cy + r + arrLen,
                cx + arrW * 0.5, cy + r + arrLen,
                cx,              cy + r
            )
        elseif hole.entryDir == "W" then
            -- Left of hole, pointing RIGHT (+X)
            love.graphics.polygon("fill",
                cx - r - arrLen, cy - arrW * 0.5,
                cx - r - arrLen, cy + arrW * 0.5,
                cx - r,          cy
            )
        end
    end
    love.graphics.pop()
end

function Renderer.drawObjects(grid, rhoMap, ox, oy, cs, session)
    if not grid or not grid.cells then return end
    love.graphics.push("all")
    for key, cell in pairs(grid.cells) do
        local gx, gy = key:match("^(-?%d+),(-?%d+)$")
        if gx and gy then
            gx, gy = tonumber(gx), tonumber(gy)
            local cx, cy = cellCenter(gx, gy, ox, oy, cs)
            local rhoData = rhoMap and rhoMap[key]
            local rho = rhoData and rhoData.rho or 0

            -- Check if collapsed
            local collapsed = session and Session.isCollapsed(session, gx, gy)

            if collapsed then
                -- Draw X
                love.graphics.setColor(1, 0.2, 0.2, 1)
                love.graphics.setLineWidth(cs * 0.08)
                local h = cs * 0.3
                love.graphics.line(cx - h, cy - h, cx + h, cy + h)
                love.graphics.line(cx + h, cy - h, cx - h, cy + h)
            else
                Renderer._drawObjectShape(cell, cx, cy, cs, rho, key, ox, oy, gx, gy)
            end
        end
    end
    love.graphics.pop()
end

function Renderer._drawObjectShape(cell, cx, cy, cs, rho, key, ox, oy, gx, gy)
    local cType  = cell.type
    local config = cell.config or {}

    -- Vertex brightness encoding
    local bVal = math.min(rho or 0, 1.0)

    local function applyRhoColor(baseR, baseG, baseB)
        local factor = 1 - bVal * 0.5
        local r = math.min(baseR * factor + bVal * 0.5, 1)
        local g = math.min(baseG * factor + bVal * 0.5, 1)
        local b = math.min(baseB * factor + bVal * 0.5, 1)
        return r, g, b
    end

    if cType == "SOURCE" then
        -- Source color
        local sR, sG, sB = 0.8, 0.8, 0.8
        if config.color == "R" then sR, sG, sB = 1.0, 0.2, 0.2
        elseif config.color == "G" then sR, sG, sB = 0.2, 1.0, 0.2
        elseif config.color == "B" then sR, sG, sB = 0.3, 0.5, 1.0
        end

        local r, g, b = applyRhoColor(sR, sG, sB)

        -- Subtle pulse based on time
        local tSec = love.timer and love.timer.getTime() or 0
        local pulse = math.sin(tSec * 3) * 0.15
        local rad = cs * 0.3 * (1 + pulse * 0.1)

        -- Outer glow
        love.graphics.setColor(r, g, b, 0.3)
        love.graphics.circle("fill", cx, cy, rad + cs * 0.05)

        -- Core circle
        love.graphics.setColor(r, g, b, 1.0)
        love.graphics.circle("fill", cx, cy, rad)

        -- Direction arrow pointing in config.dir
        local d = config.dir
        if d then
            local dx, dy = 0, 0
            if d == "N" then dy = -1
            elseif d == "E" then dx = 1
            elseif d == "S" then dy = 1
            elseif d == "W" then dx = -1
            end

            local px, py = -dy, dx
            local apexX, apexY = cx + dx * cs * 0.28, cy + dy * cs * 0.28
            local baseCenterX, baseCenterY = cx + dx * cs * 0.14, cy + dy * cs * 0.14
            local c1x = baseCenterX + px * cs * 0.08
            local c1y = baseCenterY + py * cs * 0.08
            local c2x = baseCenterX - px * cs * 0.08
            local c2y = baseCenterY - py * cs * 0.08

            love.graphics.setColor(1, 1, 1, 0.95)
            love.graphics.polygon("fill", c1x, c1y, c2x, c2y, apexX, apexY)
        end

    elseif cType == "MIRROR" then
        local r, g, b = applyRhoColor(0.6, 0.7, 1.0)
        love.graphics.setColor(r, g, b, 1.0)
        love.graphics.setLineWidth(cs * 0.12)

        local orient = config.orient
        local half = cs * 0.5
        if orient == "NE" then
            love.graphics.line(cx, cy - half, cx + half, cy)
        elseif orient == "NW" then
            love.graphics.line(cx, cy - half, cx - half, cy)
        elseif orient == "SE" then
            love.graphics.line(cx, cy + half, cx + half, cy)
        elseif orient == "SW" then
            love.graphics.line(cx, cy + half, cx - half, cy)
        else
            -- Fallback diagonal
            love.graphics.line(cx - half * 0.7, cy - half * 0.7, cx + half * 0.7, cy + half * 0.7)
        end

    elseif cType == "SPLITTER" then
        -- Fork/diverge: compute implied input face, draw thick stem + output arrows
        -- Input face = any face not in outputs (use first such face as the visual stem)
        local r2, g2, b2 = applyRhoColor(1.0, 0.7, 0.2)
        local outputs = config.outputs or {}
        local allFaces = {"N","E","S","W"}
        local outputSet = {}
        for _, d in ipairs(outputs) do outputSet[d] = true end
        local inputFace = nil
        for _, f in ipairs(allFaces) do
            if not outputSet[f] then inputFace = f; break end
        end

        local function faceDir(f)
            if f == "N" then return 0, -1
            elseif f == "E" then return 1, 0
            elseif f == "S" then return 0, 1
            elseif f == "W" then return -1, 0
            end
            return 0, 0
        end

        -- Thick input stem from cell edge to center
        love.graphics.setColor(r2, g2, b2, 1.0)
        love.graphics.setLineWidth(cs * 0.14)
        if inputFace then
            local idx2, idy2 = faceDir(inputFace)
            love.graphics.line(cx + idx2 * cs * 0.45, cy + idy2 * cs * 0.45, cx, cy)
        end

        -- Center node
        love.graphics.setColor(r2, g2, b2, 1.0)
        love.graphics.circle("fill", cx, cy, cs * 0.09)

        -- Output arms: thinner, with arrowheads
        love.graphics.setColor(r2, g2, b2, 1.0)
        love.graphics.setLineWidth(cs * 0.07)
        for _, outDir in ipairs(outputs) do
            local dx, dy = faceDir(outDir)
            local ex, ey = cx + dx * cs * 0.42, cy + dy * cs * 0.42
            love.graphics.line(cx, cy, ex, ey)
            -- Small arrowhead
            local px2, py2 = -dy, dx
            love.graphics.polygon("fill",
                ex + dx * cs * 0.08,        ey + dy * cs * 0.08,
                ex - dx * cs * 0.05 + px2 * cs * 0.05, ey - dy * cs * 0.05 + py2 * cs * 0.05,
                ex - dx * cs * 0.05 - px2 * cs * 0.05, ey - dy * cs * 0.05 - py2 * cs * 0.05
            )
        end

    elseif cType == "PRISM" then
        local r, g, b = applyRhoColor(0.2, 0.9, 0.8)

        -- Equilateral triangle, apex UP
        local topX, topY   = cx, cy - cs * 0.35
        local blX, blY     = cx - cs * 0.32, cy + cs * 0.25
        local brX, brY     = cx + cs * 0.32, cy + cs * 0.25

        love.graphics.setColor(r * 0.25, g * 0.25, b * 0.25, 0.7)
        love.graphics.polygon("fill", topX, topY, blX, blY, brX, brY)

        love.graphics.setColor(r, g, b, 1.0)
        love.graphics.setLineWidth(cs * 0.08)
        love.graphics.polygon("line", topX, topY, blX, blY, brX, brY)

    elseif cType == "COMBINER" then
        -- Funnel/converge: thin inward lines from inputFaces, thick output arm
        local r2, g2, b2 = applyRhoColor(0.7, 0.3, 1.0)

        local function faceDir2(f)
            if f == "N" then return 0, -1
            elseif f == "E" then return 1, 0
            elseif f == "S" then return 0, 1
            elseif f == "W" then return -1, 0
            end
            return 0, 0
        end

        -- Thin input lines with inward arrowheads (pointing toward center)
        love.graphics.setColor(r2 * 0.75, g2 * 0.4, b2, 1.0)
        love.graphics.setLineWidth(cs * 0.07)
        local inputFaces = config.inputFaces or {}
        for _, inFace in ipairs(inputFaces) do
            local dx, dy = faceDir2(inFace)
            local sx, sy = cx + dx * cs * 0.42, cy + dy * cs * 0.42
            -- Line from edge toward center
            love.graphics.line(sx, sy, cx + dx * cs * 0.10, cy + dy * cs * 0.10)
            -- Arrowhead pointing inward (toward center)
            local px2, py2 = -dy, dx
            local tip_x = cx + dx * cs * 0.10
            local tip_y = cy + dy * cs * 0.10
            love.graphics.polygon("fill",
                tip_x - dx * cs * 0.08,                          tip_y - dy * cs * 0.08,
                tip_x + dx * cs * 0.04 + px2 * cs * 0.05,        tip_y + dy * cs * 0.04 + py2 * cs * 0.05,
                tip_x + dx * cs * 0.04 - px2 * cs * 0.05,        tip_y + dy * cs * 0.04 - py2 * cs * 0.05
            )
        end

        -- Center node
        love.graphics.setColor(r2, g2, b2, 1.0)
        love.graphics.circle("fill", cx, cy, cs * 0.09)

        -- Thick output arm with arrowhead
        love.graphics.setColor(r2, g2, b2, 1.0)
        love.graphics.setLineWidth(cs * 0.14)
        if config.outputFace then
            local odx, ody = faceDir2(config.outputFace)
            local ex, ey = cx + odx * cs * 0.42, cy + ody * cs * 0.42
            love.graphics.line(cx, cy, ex, ey)
            -- Arrowhead
            local px2, py2 = -ody, odx
            love.graphics.setColor(r2, g2, b2, 1.0)
            love.graphics.polygon("fill",
                ex + odx * cs * 0.08,                          ey + ody * cs * 0.08,
                ex - odx * cs * 0.05 + px2 * cs * 0.06,        ey - ody * cs * 0.05 + py2 * cs * 0.06,
                ex - odx * cs * 0.05 - px2 * cs * 0.06,        ey - ody * cs * 0.05 - py2 * cs * 0.06
            )
        end

    elseif cType == "BOOSTER" then
        local inCycle = cell.boosterInCycle or false

        if inCycle then
            -- Amber color with dashed outline effect
            love.graphics.setColor(1.0, 0.7, 0.1, 0.3)
            love.graphics.rectangle("fill", cx - cs * 0.3, cy - cs * 0.2, cs * 0.6, cs * 0.4, cs * 0.08, cs * 0.08)

            love.graphics.setColor(1.0, 0.7, 0.1, 1.0)
            love.graphics.setLineWidth(cs * 0.06)
            local rx1, ry1 = cx - cs * 0.3, cy - cs * 0.2
            local rx2, ry2 = cx + cs * 0.3, cy + cs * 0.2
            local dashLen = cs * 0.1
            local gapLen  = cs * 0.06
            local step    = dashLen + gapLen

            local x = rx1
            while x < rx2 do
                local endX = math.min(x + dashLen, rx2)
                love.graphics.line(x, ry1, endX, ry1)
                love.graphics.line(x, ry2, endX, ry2)
                x = x + step
            end
            local y = ry1
            while y < ry2 do
                local endY = math.min(y + dashLen, ry2)
                love.graphics.line(rx1, y, rx1, endY)
                love.graphics.line(rx2, y, rx2, endY)
                y = y + step
            end
        else
            local r2, g2, b2 = applyRhoColor(0.2, 0.95, 0.7)

            local function faceDir3(f)
                if f == "N" then return 0, -1
                elseif f == "E" then return 1, 0
                elseif f == "S" then return 0, 1
                elseif f == "W" then return -1, 0
                end
                return 0, 0
            end

            -- Pass-through beam: bold line from passFace edge to exitFace edge
            local pdx, pdy = faceDir3(config.passFace or "W")
            local edx, edy = faceDir3(config.exitFace or "E")
            love.graphics.setColor(r2, g2, b2, 1.0)
            love.graphics.setLineWidth(cs * 0.16)
            love.graphics.line(
                cx + pdx * cs * 0.44, cy + pdy * cs * 0.44,
                cx + edx * cs * 0.44, cy + edy * cs * 0.44
            )
            -- Double arrowhead on exit (shows amplification)
            local px2, py2 = -edy, edx
            local ex2, ey2 = cx + edx * cs * 0.44, cy + edy * cs * 0.44
            love.graphics.setColor(r2, g2, b2, 1.0)
            love.graphics.polygon("fill",
                ex2 + edx * cs * 0.09, ey2 + edy * cs * 0.09,
                ex2 - edx * cs * 0.05 + px2 * cs * 0.06, ey2 - edy * cs * 0.05 + py2 * cs * 0.06,
                ex2 - edx * cs * 0.05 - px2 * cs * 0.06, ey2 - edy * cs * 0.05 - py2 * cs * 0.06
            )
            local ex2b, ey2b = cx + edx * cs * 0.30, cy + edy * cs * 0.30
            love.graphics.polygon("fill",
                ex2b + edx * cs * 0.07, ey2b + edy * cs * 0.07,
                ex2b - edx * cs * 0.04 + px2 * cs * 0.05, ey2b - edy * cs * 0.04 + py2 * cs * 0.05,
                ex2b - edx * cs * 0.04 - px2 * cs * 0.05, ey2b - edy * cs * 0.04 - py2 * cs * 0.05
            )

            -- Feed input: distinct lightning-bolt style indicator
            -- Draw an amber/orange arrow pointing INWARD from the feedFace edge
            local fdx, fdy = faceDir3(config.feedFace or "N")
            local fx1, fy1 = cx + fdx * cs * 0.44, cy + fdy * cs * 0.44
            local fx2, fy2 = cx + fdx * cs * 0.14, cy + fdy * cs * 0.14
            local fpx, fpy = -fdy, fdx
            -- Amber inward arrow (bold, different color = "this is the power input")
            love.graphics.setColor(1.0, 0.75, 0.15, 1.0)
            love.graphics.setLineWidth(cs * 0.10)
            love.graphics.line(fx1, fy1, fx2, fy2)
            -- Arrowhead pointing inward
            love.graphics.polygon("fill",
                fx2 - fdx * cs * 0.08,                            fy2 - fdy * cs * 0.08,
                fx2 + fdx * cs * 0.04 + fpx * cs * 0.06,          fy2 + fdy * cs * 0.04 + fpy * cs * 0.06,
                fx2 + fdx * cs * 0.04 - fpx * cs * 0.06,          fy2 + fdy * cs * 0.04 - fpy * cs * 0.06
            )
            -- Small lightning bolt symbol: two small diagonal lines forming a zigzag near the feed edge
            love.graphics.setColor(1.0, 0.90, 0.3, 0.9)
            love.graphics.setLineWidth(cs * 0.07)
            local lbx = cx + fdx * cs * 0.30
            local lby = cy + fdy * cs * 0.30
            -- Zigzag: two short angled segments forming a ⚡ shape perpendicular to feedFace
            love.graphics.line(lbx + fpx*cs*0.08, lby + fpy*cs*0.08, lbx - fpx*cs*0.02, lby - fpy*cs*0.02)
            love.graphics.line(lbx - fpx*cs*0.02, lby - fpy*cs*0.02, lbx + fpx*cs*0.06, lby + fpy*cs*0.06)
        end

    elseif cType == "WALL" then
        love.graphics.setColor(0.3, 0.3, 0.35, 1.0)
        love.graphics.rectangle("fill", cx - cs * 0.3, cy - cs * 0.3, cs * 0.6, cs * 0.6, cs * 0.05, cs * 0.05)
        love.graphics.setColor(0.45, 0.45, 0.5, 1.0)
        love.graphics.setLineWidth(cs * 0.04)
        love.graphics.rectangle("line", cx - cs * 0.3, cy - cs * 0.3, cs * 0.6, cs * 0.6, cs * 0.05, cs * 0.05)
    end
end

function Renderer.drawSelectionRing(selectedCell, ox, oy, cs)
    if not selectedCell then return end
    local cx = ox + (selectedCell.x - 0.5) * cs
    local cy = oy + (selectedCell.y - 0.5) * cs
    local r  = cs * 0.45
    love.graphics.push("all")
    love.graphics.setColor(1, 1, 1, 0.9)
    love.graphics.setLineWidth(3)
    love.graphics.circle("line", cx, cy, r)
    love.graphics.pop()
end

local function _drawTrayIcon(objType, cx, cy, r, selected, config)
    config = config or {}
    love.graphics.push("all")

    -- Base color: dim when unselected, bright when selected
    local bright = selected and 1.0 or 0.55

    -- Helper: draw directional arrow tip at (ax,ay) pointing in direction (dx,dy), size=s
    local function arrowHead(ax, ay, dx, dy, s)
        local px, py = -dy, dx   -- perpendicular
        love.graphics.polygon("fill",
            ax + dx*s, ay + dy*s,
            ax - dx*s*0.5 + px*s*0.5, ay - dy*s*0.5 + py*s*0.5,
            ax - dx*s*0.5 - px*s*0.5, ay - dy*s*0.5 - py*s*0.5
        )
    end

    -- Helper: direction vector
    local function dirVec(d)
        if d == "N" then return 0,-1
        elseif d == "E" then return 1,0
        elseif d == "S" then return 0,1
        elseif d == "W" then return -1,0
        end
        return 0,0
    end

    if objType == "SOURCE" then
        -- Filled circle in beam color + bold outward arrow
        local sR, sG, sB = bright, bright*0.6, bright*0.1
        if config.color == "R" then sR,sG,sB = bright, bright*0.15, bright*0.1
        elseif config.color == "G" then sR,sG,sB = bright*0.1, bright, bright*0.1
        elseif config.color == "B" then sR,sG,sB = bright*0.2, bright*0.35, bright
        end
        love.graphics.setColor(sR, sG, sB, 1)
        love.graphics.circle("fill", cx, cy, r * 0.55)
        -- Glow ring
        love.graphics.setColor(sR, sG, sB, 0.3)
        love.graphics.setLineWidth(2)
        love.graphics.circle("line", cx, cy, r * 0.72)
        -- Directional arrow
        local dx, dy = dirVec(config.dir or "E")
        local ax, ay = cx + dx * r * 0.82, cy + dy * r * 0.82
        love.graphics.setColor(1, 1, 1, bright)
        love.graphics.setLineWidth(2.5)
        love.graphics.line(cx + dx*r*0.55, cy + dy*r*0.55, ax, ay)
        arrowHead(ax, ay, dx, dy, r*0.2)

    elseif objType == "MIRROR" then
        -- Diagonal line showing reflection surface + two small path arrows
        local orient = config.orient or "NW"
        -- NW/SE = "/" line; NE/SW = "\" line
        local isSlash = (orient == "NW" or orient == "SE")
        love.graphics.setColor(bright*0.6, bright*0.75, bright, 1)
        love.graphics.setLineWidth(math.max(3, r*0.25))
        if isSlash then
            love.graphics.line(cx + r*0.65, cy - r*0.65, cx - r*0.65, cy + r*0.65)
        else
            love.graphics.line(cx - r*0.65, cy - r*0.65, cx + r*0.65, cy + r*0.65)
        end
        -- Two small arrows showing input → redirect path
        love.graphics.setColor(1, 1, 1, bright * 0.7)
        if isSlash then
            -- NW: beam from W (→) redirected N (↑); beam from S (↑) redirected E
            arrowHead(cx - r*0.5, cy, 1, 0, r*0.18)  -- input arrow → pointing right toward mirror
            arrowHead(cx, cy - r*0.5, 0, -1, r*0.18) -- output ↑
        else
            -- NE: beam from W (→) redirected S; beam from N redirected E
            arrowHead(cx - r*0.5, cy, 1, 0, r*0.18)
            arrowHead(cx, cy + r*0.5, 0, 1, r*0.18)
        end

    elseif objType == "SPLITTER" then
        -- Fork/diverge shape: thick stem from center, multiple thin output arrows
        -- Distinct from COMBINER: lines go OUTWARD (diverge), no inward arrows
        local outputs = config.outputs or {"N","E"}
        love.graphics.setColor(bright, bright*0.65, bright*0.1, 1)
        love.graphics.setLineWidth(math.max(3, r*0.18))
        -- Thick center node
        love.graphics.circle("fill", cx, cy, r * 0.18)
        -- Thin output arms with arrowheads
        love.graphics.setLineWidth(math.max(2, r*0.12))
        for _, d in ipairs(outputs) do
            local dx, dy = dirVec(d)
            local ex, ey = cx + dx * r * 0.82, cy + dy * r * 0.82
            love.graphics.line(cx, cy, ex, ey)
            arrowHead(ex, ey, dx, dy, r * 0.22)
        end

    elseif objType == "PRISM" then
        -- Triangle pointing toward inputFace, RGB-colored vertices at outputs
        local inputFace = config.inputFace or "W"
        -- The triangle apex points toward the input face direction
        local idx, idy = dirVec(inputFace)
        -- Three output directions
        local outR = config.outputR or "N"
        local outG = config.outputG or "E"
        local outB = config.outputB or "S"

        -- Triangle: apex at input side, base at opposite
        local apex = { cx + idx * r * 0.7, cy + idy * r * 0.7 }
        -- Base corners: 90° from (opposite of apex)
        local ox2, oy2 = -idy, idx   -- perpendicular to input direction
        local base1 = { cx - idx*r*0.5 + ox2*r*0.6, cy - idy*r*0.5 + oy2*r*0.6 }
        local base2 = { cx - idx*r*0.5 - ox2*r*0.6, cy - idy*r*0.5 - oy2*r*0.6 }

        love.graphics.setColor(bright*0.8, bright*0.8, bright*0.8, 0.7)
        love.graphics.setLineWidth(2)
        love.graphics.polygon("line", apex[1],apex[2], base1[1],base1[2], base2[1],base2[2])

        -- RGB dots at output directions
        local function dot(dir, cr, cg, cb)
            local ddx, ddy = dirVec(dir)
            love.graphics.setColor(cr, cg, cb, 1)
            love.graphics.circle("fill", cx + ddx*r*0.6, cy + ddy*r*0.6, r*0.16)
        end
        dot(outR, bright, 0.1, 0.1)
        dot(outG, 0.1, bright, 0.1)
        dot(outB, 0.2, 0.4, bright)

    elseif objType == "COMBINER" then
        -- Funnel/converge shape: multiple thin input arrows pointing INWARD, one thick output arrow
        -- Distinct from SPLITTER: inward arrows (funnel) + one bold exit, no outward fan
        local faces   = config.inputFaces or {"N","W"}
        local outFace = config.outputFace or "E"
        -- Thin inward arrows (from cell edges pointing toward center)
        love.graphics.setColor(bright*0.55, bright*0.2, bright, 0.9)
        love.graphics.setLineWidth(math.max(1.5, r*0.10))
        for _, d in ipairs(faces) do
            local dx, dy = dirVec(d)
            local sx, sy = cx + dx * r * 0.82, cy + dy * r * 0.82
            -- Arrow tip points inward toward center
            love.graphics.line(sx, sy, cx + dx*r*0.22, cy + dy*r*0.22)
            arrowHead(cx + dx*r*0.22, cy + dy*r*0.22, -dx, -dy, r*0.18)
        end
        -- Small center merge node
        love.graphics.setColor(bright*0.6, bright*0.2, bright, 1)
        love.graphics.circle("fill", cx, cy, r * 0.15)
        -- Thick output arrow
        love.graphics.setColor(bright, bright*0.85, bright*0.25, 1)
        love.graphics.setLineWidth(math.max(3, r*0.20))
        local odx, ody = dirVec(outFace)
        local ex, ey = cx + odx * r * 0.82, cy + ody * r * 0.82
        love.graphics.line(cx, cy, ex, ey)
        arrowHead(ex, ey, odx, ody, r*0.26)

    elseif objType == "BOOSTER" then
        -- Bold pass-through arrow + small angled feed arrow
        local passFace = config.passFace or "W"
        local exitFace = config.exitFace or "E"
        local feedFace = config.feedFace or "N"
        love.graphics.setColor(bright*0.1, bright, bright*0.65, 0.9)
        -- Main beam line (passFace → exitFace)
        local px2, py2 = dirVec(passFace)
        local ex2, ey2 = dirVec(exitFace)
        love.graphics.setLineWidth(3)
        love.graphics.line(cx + px2*r*0.72, cy + py2*r*0.72, cx + ex2*r*0.72, cy + ey2*r*0.72)
        -- Double arrowhead on exit to indicate boost
        arrowHead(cx + ex2*r*0.72, cy + ey2*r*0.72, ex2, ey2, r*0.22)
        arrowHead(cx + ex2*r*0.48, cy + ey2*r*0.48, ex2, ey2, r*0.18)
        -- Feed arrow (smaller, different color)
        local fdx, fdy = dirVec(feedFace)
        love.graphics.setColor(bright*0.9, bright*0.5, bright*0.1, 0.8)
        love.graphics.setLineWidth(1.5)
        love.graphics.line(cx + fdx*r*0.72, cy + fdy*r*0.72, cx + fdx*r*0.25, cy + fdy*r*0.25)
        arrowHead(cx + fdx*r*0.28, cy + fdy*r*0.28, -fdx, -fdy, r*0.16)

    elseif objType == "WALL" then
        -- Solid dark square with cross-hatch lines (indicates absorption)
        love.graphics.setColor(bright*0.35, bright*0.35, bright*0.40, 1)
        love.graphics.rectangle("fill", cx - r*0.65, cy - r*0.65, r*1.3, r*1.3, r*0.1, r*0.1)
        love.graphics.setColor(bright*0.55, bright*0.55, bright*0.60, 0.6)
        love.graphics.setLineWidth(1.5)
        -- X symbol
        love.graphics.line(cx - r*0.4, cy - r*0.4, cx + r*0.4, cy + r*0.4)
        love.graphics.line(cx + r*0.4, cy - r*0.4, cx - r*0.4, cy + r*0.4)
    elseif objType == "ERASER" then
        -- Bold red X symbol — clear meaning, no text needed
        local eraserBright = selected and 1.0 or 0.5
        love.graphics.setColor(eraserBright, eraserBright*0.18, eraserBright*0.18, 1)
        love.graphics.setLineWidth(math.max(3.5, r*0.28))
        love.graphics.line(cx - r*0.58, cy - r*0.58, cx + r*0.58, cy + r*0.58)
        love.graphics.line(cx + r*0.58, cy - r*0.58, cx - r*0.58, cy + r*0.58)
        -- Outer circle border to frame the X
        love.graphics.setColor(eraserBright*0.7, eraserBright*0.1, eraserBright*0.1, 0.55)
        love.graphics.setLineWidth(math.max(1.5, r*0.10))
        love.graphics.circle("line", cx, cy, r * 0.72)
    end

    love.graphics.pop()
end

function Renderer.drawTray(sw, sh, trayH, cs, selectedTrayType, defaultConfigs)
    love.graphics.push("all")
    -- Background
    love.graphics.setColor(0.10, 0.10, 0.14, 0.97)
    love.graphics.rectangle("fill", 0, sh - trayH, sw, trayH)
    -- Separator line at top of tray
    love.graphics.setColor(0.3, 0.3, 0.4, 1)
    love.graphics.setLineWidth(1)
    love.graphics.line(0, sh - trayH, sw, sh - trayH)

    local types  = { "SOURCE", "MIRROR", "SPLITTER", "PRISM", "COMBINER", "BOOSTER", "WALL", "ERASER" }
    local slotW  = sw / 8
    local iconR  = math.min(slotW * 0.28, trayH * 0.30)
    local iconCY = sh - trayH / 2

    for i, t in ipairs(types) do
        local cx = (i - 0.5) * slotW
        local isSelected = (t == selectedTrayType)
        if isSelected then
            love.graphics.setColor(0.25, 0.25, 0.35, 1)
            love.graphics.rectangle("fill", (i-1)*slotW+2, sh-trayH+2, slotW-4, trayH-4, 6,6)
            love.graphics.setColor(0.55, 0.55, 0.80, 1)
            love.graphics.setLineWidth(2)
            love.graphics.rectangle("line", (i-1)*slotW+2, sh-trayH+2, slotW-4, trayH-4, 6,6)
        end
        local cfg = defaultConfigs and defaultConfigs[t] or {}
        _drawTrayIcon(t, cx, iconCY, iconR, isSelected, cfg)
    end
    love.graphics.pop()
end

return Renderer

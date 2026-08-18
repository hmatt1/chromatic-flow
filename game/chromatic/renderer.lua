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

                local alpha = math.min(1, I * 0.5 + 0.5)
                local lineW = math.max(cs * 0.18, math.min(I * cs * 0.22, cs * 0.35))

                -- Wide outer glow
                love.graphics.setColor(r, g, b, alpha * 0.30)
                love.graphics.setLineWidth(lineW + cs * 0.28)
                love.graphics.line(x1, y1, x2, y2)

                -- Medium glow pass
                love.graphics.setColor(r, g, b, alpha * 0.55)
                love.graphics.setLineWidth(lineW + cs * 0.12)
                love.graphics.line(x1, y1, x2, y2)

                -- Solid core
                love.graphics.setColor(r, g, b, alpha)
                love.graphics.setLineWidth(lineW)
                love.graphics.line(x1, y1, x2, y2)

                -- Inner white highlight
                love.graphics.setColor(1, 1, 1, alpha * 0.75)
                love.graphics.setLineWidth(lineW * 0.35)
                love.graphics.line(x1, y1, x2, y2)
            end
        end
    end
    love.graphics.pop()
end

function Renderer.drawBeamJunctions(beams, ox, oy, cs)
    if not beams then return end
    love.graphics.push("all")

    local cells = {}
    for key, beam in pairs(beams) do
        local gx, gy = key:match("^(-?%d+),(-?%d+),[NESW]$")
        if gx and gy then
            gx, gy = tonumber(gx), tonumber(gy)
            local cellKey = gx .. "," .. gy
            if not cells[cellKey] then
                cells[cellKey] = { gx = gx, gy = gy, r = 0, g = 0, b = 0, count = 0 }
            end
            local c = cells[cellKey]
            c.r = c.r + (beam.r or 0)
            c.g = c.g + (beam.g or 0)
            c.b = c.b + (beam.b or 0)
            c.count = c.count + 1
        end
    end

    for _, c in pairs(cells) do
        -- Only draw junction dots where beams cross or turn (multiple directions)
        if c.count >= 2 then
            local I = c.r + c.g + c.b
            if I > 0.001 then
                local scale = (I > 1) and (1.0 / math.max(I * 0.8, 1)) or 1.0
                local r = math.min(c.r * scale, 1)
                local g = math.min(c.g * scale, 1)
                local b = math.min(c.b * scale, 1)

                local cx, cy = cellCenter(c.gx, c.gy, ox, oy, cs)
                local alpha = math.min(1, I * 0.5 + 0.5)
                local lineW = math.max(cs * 0.18, math.min(I * cs * 0.22, cs * 0.35))
                local dotR = lineW * 0.5

                love.graphics.setColor(r, g, b, alpha * 0.35)
                love.graphics.circle("fill", cx, cy, dotR + cs * 0.08)

                love.graphics.setColor(r, g, b, alpha)
                love.graphics.circle("fill", cx, cy, dotR)

                love.graphics.setColor(1, 1, 1, alpha * 0.75)
                love.graphics.circle("fill", cx, cy, dotR * 0.4)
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
        local sR, sG, sB = 1.0, 0.2, 0.2
        if config.color == 'G' then sR, sG, sB = 0.2, 1.0, 0.2
        elseif config.color == 'B' then sR, sG, sB = 0.3, 0.5, 1.0
        end
        local cr, cg, cb = applyRhoColor(sR, sG, sB)

        -- Pulsing time
        local tSec = love.timer and love.timer.getTime() or 0
        local pulse = 1.0 + math.sin(tSec * (3 + (_G._cf_gamma or 0.5))) * 0.08

        -- Ambient glow disk
        love.graphics.setColor(cr, cg, cb, 0.25)
        love.graphics.circle('fill', cx, cy, cs * 0.38 * pulse)

        -- Filled core circle
        love.graphics.setColor(cr, cg, cb, 1.0)
        love.graphics.circle('fill', cx, cy, cs * 0.22 * pulse)

        -- White hotspot at very center
        love.graphics.setColor(1, 1, 1, 0.6)
        love.graphics.circle('fill', cx, cy, cs * 0.09)

        -- Direction arrow OUTSIDE the circle
        local d = config.dir or 'E'
        local dx, dy = 0, 0
        if d == 'N' then dy = -1 elseif d == 'E' then dx = 1 elseif d == 'S' then dy = 1 elseif d == 'W' then dx = -1 end
        local px2, py2 = -dy, dx   -- perpendicular
        local tipX  = cx + dx * cs * 0.44
        local tipY  = cy + dy * cs * 0.44
        local baseX = cx + dx * cs * 0.27
        local baseY = cy + dy * cs * 0.27
        love.graphics.setColor(cr, cg, cb, 1.0)
        love.graphics.polygon('fill',
          tipX, tipY,
          baseX + px2 * cs * 0.08, baseY + py2 * cs * 0.08,
          baseX - px2 * cs * 0.08, baseY - py2 * cs * 0.08
        )

    elseif cType == "MIRROR" then
        local r, g, b = applyRhoColor(0.65, 0.78, 1.0)
        local h = cs * 0.44
        local orient = config.orient
        local x1, y1, x2, y2
        if orient == "NW" or orient == "SE" then
            x1, y1 = cx - h, cy + h
            x2, y2 = cx + h, cy - h
        else
            x1, y1 = cx - h, cy - h
            x2, y2 = cx + h, cy + h
        end

        -- Outer glow pass
        love.graphics.setColor(r, g, b, 0.25)
        love.graphics.setLineWidth(cs * 0.22)
        love.graphics.line(x1, y1, x2, y2)

        -- Main line
        love.graphics.setColor(r, g, b, 1.0)
        love.graphics.setLineWidth(cs * 0.12)
        love.graphics.line(x1, y1, x2, y2)

    elseif cType == "SPLITTER" then
        local r2, g2, b2 = applyRhoColor(1.0, 0.7, 0.2)
        love.graphics.setColor(r2, g2, b2, 1.0)
        love.graphics.circle("fill", cx, cy, cs * 0.10)

        local function faceDir(f)
            if f == "N" then return 0, -1
            elseif f == "E" then return 1, 0
            elseif f == "S" then return 0, 1
            elseif f == "W" then return -1, 0
            end
            return 0, 0
        end

        local outputs = config.outputs or {}
        for _, outDir in ipairs(outputs) do
            local dx, dy = faceDir(outDir)
            local px, py = -dy, dx
            love.graphics.setLineWidth(cs * 0.08)
            love.graphics.line(cx, cy, cx + dx * cs * 0.26, cy + dy * cs * 0.26)

            local tipX, tipY = cx + dx * cs * 0.40, cy + dy * cs * 0.40
            local baseX, baseY = cx + dx * cs * 0.26, cy + dy * cs * 0.26
            love.graphics.polygon("fill",
                tipX, tipY,
                baseX + px * cs * 0.10, baseY + py * cs * 0.10,
                baseX - px * cs * 0.10, baseY - py * cs * 0.10
            )
        end

    elseif cType == "PRISM" then
        local function fd(f)
            if f=='N' then return 0,-1 elseif f=='E' then return 1,0 elseif f=='S' then return 0,1 elseif f=='W' then return -1,0 end
            return 0,0
        end

        local idx, idy = fd(config.inputFace or 'W')
        local perpX, perpY = -idy, idx   -- perpendicular to input direction

        -- Triangle vertices
        local apexX  = cx + idx * cs * 0.35
        local apexY  = cy + idy * cs * 0.35
        local base1X = cx - idx * cs * 0.25 - perpX * cs * 0.30
        local base1Y = cy - idy * cs * 0.25 - perpY * cs * 0.30
        local base2X = cx - idx * cs * 0.25 + perpX * cs * 0.30
        local base2Y = cy - idy * cs * 0.25 + perpY * cs * 0.30

        local r2, g2, b2 = applyRhoColor(0.2, 0.9, 0.8)
        -- Dim fill
        love.graphics.setColor(r2*0.15, g2*0.15, b2*0.15, 0.7)
        love.graphics.polygon('fill', apexX, apexY, base1X, base1Y, base2X, base2Y)
        -- Bright outline
        love.graphics.setColor(r2, g2, b2, 1.0)
        love.graphics.setLineWidth(cs * 0.08)
        love.graphics.polygon('line', apexX, apexY, base1X, base1Y, base2X, base2Y)

        -- RGB output dots (one per output face)
        local function dot(outFace, dr, dg, db)
            if not outFace then return end
            local ox2, oy2 = fd(outFace)
            local dotX = cx + ox2 * cs * 0.40
            local dotY = cy + oy2 * cs * 0.40
            love.graphics.setColor(dr, dg, db, 0.45)
            love.graphics.circle('fill', dotX, dotY, cs * 0.10)
            love.graphics.setColor(dr, dg, db, 1.0)
            love.graphics.circle('fill', dotX, dotY, cs * 0.06)
        end
        dot(config.outputR, 1.0, 0.2, 0.2)
        dot(config.outputG, 0.1, 0.9, 0.2)
        dot(config.outputB, 0.25, 0.55, 1.0)

    elseif cType == "COMBINER" then
        local r2, g2, b2 = applyRhoColor(0.7, 0.3, 1.0)
        love.graphics.setColor(r2, g2, b2, 1.0)

        local function faceDir(f)
            if f == "N" then return 0, -1
            elseif f == "E" then return 1, 0
            elseif f == "S" then return 0, 1
            elseif f == "W" then return -1, 0
            end
            return 0, 0
        end

        -- A) Hollow center ring (NOT a solid dot)
        love.graphics.setLineWidth(cs * 0.05)
        love.graphics.circle("line", cx, cy, cs * 0.16)

        -- B) For each face in config.inputFaces (thin inward arms)
        local inputFaces = config.inputFaces or {}
        for _, inFace in ipairs(inputFaces) do
            local dx, dy = faceDir(inFace)
            love.graphics.setLineWidth(cs * 0.07)
            love.graphics.line(cx + dx * cs * 0.45, cy + dy * cs * 0.45, cx + dx * cs * 0.16, cy + dy * cs * 0.16)

            love.graphics.polygon("fill",
                cx + dx * cs * 0.16, cy + dy * cs * 0.16,
                cx + dx * cs * 0.30 - dy * cs * 0.09, cy + dy * cs * 0.30 + dx * cs * 0.09,
                cx + dx * cs * 0.30 + dy * cs * 0.09, cy + dy * cs * 0.30 - dx * cs * 0.09
            )
        end

        -- C) Output arm (heavy, bold)
        if config.outputFace then
            local odx, ody = faceDir(config.outputFace)
            love.graphics.setLineWidth(cs * 0.20)
            love.graphics.line(cx + odx * cs * 0.16, cy + ody * cs * 0.16, cx + odx * cs * 0.45, cy + ody * cs * 0.45)

            love.graphics.polygon("fill",
                cx + odx * cs * 0.48, cy + ody * cs * 0.48,
                cx + odx * cs * 0.30 - ody * cs * 0.14, cy + ody * cs * 0.30 + odx * cs * 0.14,
                cx + odx * cs * 0.30 + ody * cs * 0.14, cy + ody * cs * 0.30 - odx * cs * 0.14
            )
        end

    elseif cType == "BOOSTER" then
        local function fd(f) if f=='N' then return 0,-1 elseif f=='E' then return 1,0 elseif f=='S' then return 0,1 elseif f=='W' then return -1,0 end return 0,0 end

        local pdx, pdy = fd(config.passFace or 'W')   -- pass-through entry direction
        local edx, edy = fd(config.exitFace or 'E')   -- exit direction
        local fdx, fdy = fd(config.feedFace or 'N')   -- feed direction
        local perpE_x, perpE_y = -edy, edx            -- perpendicular to exit axis

        local inCycle = cell.boosterInCycle or false
        local r2, g2, b2 = applyRhoColor(0.2, 0.95, 0.7)

        -- MAIN BODY (tapered wedge trapezoid from passFace side to exitFace side):
        -- Narrow side at passFace (half-width = cs*0.10), wide side at exitFace (half-width = cs*0.22)
        local pInX = cx + pdx * cs * 0.42   -- passFace edge midpoint
        local pInY = cy + pdy * cs * 0.42
        local eOutX = cx + edx * cs * 0.42  -- exitFace edge midpoint
        local eOutY = cy + edy * cs * 0.42
        -- Four corners of the trapezoid:
        local p1x, p1y = pInX + perpE_x * cs * 0.10, pInY + perpE_y * cs * 0.10
        local p2x, p2y = pInX - perpE_x * cs * 0.10, pInY - perpE_y * cs * 0.10
        local p3x, p3y = eOutX - perpE_x * cs * 0.22, eOutY - perpE_y * cs * 0.22
        local p4x, p4y = eOutX + perpE_x * cs * 0.22, eOutY + perpE_y * cs * 0.22
        -- Draw dim fill
        love.graphics.setColor(r2*0.2, g2*0.2, b2*0.2, 0.8)
        love.graphics.polygon('fill', p1x,p1y, p2x,p2y, p3x,p3y, p4x,p4y)
        -- Draw teal outline
        love.graphics.setColor(r2, g2, b2, inCycle and 0.4 or 1.0)
        love.graphics.setLineWidth(cs * 0.06)
        love.graphics.polygon('line', p1x,p1y, p2x,p2y, p3x,p3y, p4x,p4y)

        -- DOUBLE CHEVRONS pointing toward exitFace (inside the body, centered):
        -- Chevron 1 (closer to exit): apex at 0.12*cs from center toward exit
        local c1tip_x, c1tip_y = cx + edx*cs*0.12, cy + edy*cs*0.12
        local c1b_x, c1b_y     = cx + edx*cs*0.00, cy + edy*cs*0.00
        -- Chevron 2 (further back): apex at -0.06*cs from center
        local c2tip_x, c2tip_y = cx + edx*cs*(-0.06), cy + edy*cs*(-0.06)
        local c2b_x, c2b_y     = cx + edx*cs*(-0.18), cy + edy*cs*(-0.18)

        love.graphics.setColor(r2, g2, b2, inCycle and 0.3 or 0.9)
        love.graphics.setLineWidth(cs * 0.07)
        -- Chevron 1 (V shape, tip pointing toward exit)
        love.graphics.line(c1b_x + perpE_x*cs*0.10, c1b_y + perpE_y*cs*0.10, c1tip_x, c1tip_y)
        love.graphics.line(c1tip_x, c1tip_y, c1b_x - perpE_x*cs*0.10, c1b_y - perpE_y*cs*0.10)
        -- Chevron 2
        love.graphics.line(c2b_x + perpE_x*cs*0.10, c2b_y + perpE_y*cs*0.10, c2tip_x, c2tip_y)
        love.graphics.line(c2tip_x, c2tip_y, c2b_x - perpE_x*cs*0.10, c2b_y - perpE_y*cs*0.10)

        -- FEED NOTCH (small amber socket, stops at cs*0.18 from center — does NOT reach cell edge):
        local fNotchTipX, fNotchTipY = cx + fdx*cs*0.24, cy + fdy*cs*0.24
        local fNotchBaseX, fNotchBaseY = cx + fdx*cs*0.12, cy + fdy*cs*0.12
        local fPerpX, fPerpY = -fdy, fdx
        love.graphics.setColor(1.0, 0.75, 0.15, inCycle and 0.4 or 1.0)
        love.graphics.setLineWidth(cs * 0.07)
        -- U-shaped socket: two short parallel lines + connecting crossbar
        love.graphics.line(fNotchBaseX + fPerpX*cs*0.07, fNotchBaseY + fPerpY*cs*0.07,
                           fNotchTipX + fPerpX*cs*0.07, fNotchTipY + fPerpY*cs*0.07)
        love.graphics.line(fNotchBaseX - fPerpX*cs*0.07, fNotchBaseY - fPerpY*cs*0.07,
                           fNotchTipX - fPerpX*cs*0.07, fNotchTipY - fPerpY*cs*0.07)
        love.graphics.line(fNotchTipX + fPerpX*cs*0.07, fNotchTipY + fPerpY*cs*0.07,
                           fNotchTipX - fPerpX*cs*0.07, fNotchTipY - fPerpY*cs*0.07)

    elseif cType == "WALL" then
        -- Base block
        love.graphics.setColor(0.35, 0.35, 0.40, 1.0)
        love.graphics.rectangle('fill', cx - cs*0.32, cy - cs*0.32, cs*0.64, cs*0.64, cs*0.07, cs*0.07)
        love.graphics.setColor(0.55, 0.55, 0.60, 1.0)
        love.graphics.setLineWidth(cs * 0.06)
        love.graphics.rectangle('line', cx - cs*0.32, cy - cs*0.32, cs*0.64, cs*0.64, cs*0.07, cs*0.07)

        -- Brick mortar lines (dark lines inside block)
        love.graphics.setColor(0.20, 0.20, 0.24, 1.0)
        love.graphics.setLineWidth(cs * 0.05)
        -- Horizontal midline
        love.graphics.line(cx - cs*0.28, cy, cx + cs*0.28, cy)
        -- Top-row vertical (center)
        love.graphics.line(cx, cy - cs*0.28, cx, cy)
        -- Bottom-row verticals (offset/staggered)
        love.graphics.line(cx - cs*0.14, cy, cx - cs*0.14, cy + cs*0.28)
        love.graphics.line(cx + cs*0.14, cy, cx + cs*0.14, cy + cs*0.28)

        -- Corner rivets
        love.graphics.setColor(0.65, 0.65, 0.70, 1.0)
        love.graphics.circle('fill', cx - cs*0.22, cy - cs*0.22, cs*0.04)
        love.graphics.circle('fill', cx + cs*0.22, cy - cs*0.22, cs*0.04)
        love.graphics.circle('fill', cx - cs*0.22, cy + cs*0.22, cs*0.04)
        love.graphics.circle('fill', cx + cs*0.22, cy + cs*0.22, cs*0.04)
    end
end

function Renderer.drawSelectionRing(selectedCell, ox, oy, cs)
    if not selectedCell then return end
    local cx = ox + (selectedCell.x - 0.5) * cs
    local cy = oy + (selectedCell.y - 0.5) * cs
    local r  = cs * 0.60

    love.graphics.push("all")

    -- Faint outer glow ring
    love.graphics.setColor(1, 1, 1, 0.25)
    love.graphics.setLineWidth(7.0)
    love.graphics.circle("line", cx, cy, r)

    -- Main sharp selection ring
    love.graphics.setColor(1, 1, 1, 0.95)
    love.graphics.setLineWidth(3.5)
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
        local orient = config.orient or "NW"
        local isSlash = (orient == "NW" or orient == "SE")
        -- Glow pass
        love.graphics.setColor(bright*0.6, bright*0.75, bright, 0.25)
        love.graphics.setLineWidth(math.max(6, r*0.45))
        if isSlash then
            love.graphics.line(cx + r*0.72, cy - r*0.72, cx - r*0.72, cy + r*0.72)
        else
            love.graphics.line(cx - r*0.72, cy - r*0.72, cx + r*0.72, cy + r*0.72)
        end
        -- Main line
        love.graphics.setColor(bright*0.6, bright*0.75, bright, 1)
        love.graphics.setLineWidth(math.max(3, r*0.22))
        if isSlash then
            love.graphics.line(cx + r*0.72, cy - r*0.72, cx - r*0.72, cy + r*0.72)
        else
            love.graphics.line(cx - r*0.72, cy - r*0.72, cx + r*0.72, cy + r*0.72)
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
        love.graphics.setColor(bright * 0.7, bright * 0.2, bright, 1.0)

        -- A) Hollow ring at center: radius r*0.22, line width r*0.08 (line style, not fill)
        love.graphics.setLineWidth(r * 0.08)
        love.graphics.circle("line", cx, cy, r * 0.22)

        -- B) For each input face (thin inward arms + inward arrowhead)
        local inputFaces = config.inputFaces or {}
        for _, d in ipairs(inputFaces) do
            local dx, dy = dirVec(d)
            love.graphics.setLineWidth(r * 0.08)
            love.graphics.line(cx + dx * r * 0.82, cy + dy * r * 0.82, cx + dx * r * 0.22, cy + dy * r * 0.22)

            love.graphics.polygon("fill",
                cx + dx * r * 0.22, cy + dy * r * 0.22,
                cx + dx * r * 0.38 - dy * r * 0.12, cy + dy * r * 0.38 + dx * r * 0.12,
                cx + dx * r * 0.38 + dy * r * 0.12, cy + dy * r * 0.38 - dx * r * 0.12
            )
        end

        -- C) Output arm (bold)
        if config.outputFace then
            local odx, ody = dirVec(config.outputFace)
            love.graphics.setLineWidth(r * 0.22)
            love.graphics.line(cx + odx * r * 0.22, cy + ody * r * 0.22, cx + odx * r * 0.82, cy + ody * r * 0.82)

            love.graphics.polygon("fill",
                cx + odx * r * 0.85, cy + ody * r * 0.85,
                cx + odx * r * 0.52 - ody * r * 0.22, cy + ody * r * 0.52 + odx * r * 0.22,
                cx + odx * r * 0.52 + ody * r * 0.22, cy + ody * r * 0.52 - odx * r * 0.22
            )
        end

    elseif objType == "BOOSTER" then
        local passFace = config.passFace or "W"
        local exitFace = config.exitFace or "E"
        local feedFace = config.feedFace or "N"

        local pdx, pdy = dirVec(passFace)
        local edx, edy = dirVec(exitFace)
        local fdx, fdy = dirVec(feedFace)
        local perpE_x, perpE_y = -edy, edx

        local pInX = cx + pdx * r * 0.72
        local pInY = cy + pdy * r * 0.72
        local eOutX = cx + edx * r * 0.72
        local eOutY = cy + edy * r * 0.72

        local p1x, p1y = pInX + perpE_x * r * 0.12, pInY + perpE_y * r * 0.12
        local p2x, p2y = pInX - perpE_x * r * 0.12, pInY - perpE_y * r * 0.12
        local p3x, p3y = eOutX - perpE_x * r * 0.26, eOutY - perpE_y * r * 0.26
        local p4x, p4y = eOutX + perpE_x * r * 0.26, eOutY + perpE_y * r * 0.26

        local tr, tg, tb = bright * 0.1, bright, bright * 0.65
        love.graphics.setColor(tr * 0.2, tg * 0.2, tb * 0.2, 0.8)
        love.graphics.polygon("fill", p1x, p1y, p2x, p2y, p3x, p3y, p4x, p4y)

        love.graphics.setColor(tr, tg, tb, 1.0)
        love.graphics.setLineWidth(math.max(1.5, r * 0.10))
        love.graphics.polygon("line", p1x, p1y, p2x, p2y, p3x, p3y, p4x, p4y)

        local c1tip_x, c1tip_y = cx + edx * r * 0.24, cy + edy * r * 0.24
        local c1b_x, c1b_y     = cx,                 cy
        local c2tip_x, c2tip_y = cx - edx * r * 0.12, cy - edy * r * 0.12
        local c2b_x, c2b_y     = cx - edx * r * 0.36, cy - edy * r * 0.36

        love.graphics.setColor(tr, tg, tb, 0.9)
        love.graphics.setLineWidth(math.max(1.5, r * 0.11))
        love.graphics.line(c1b_x + perpE_x * r * 0.15, c1b_y + perpE_y * r * 0.15, c1tip_x, c1tip_y)
        love.graphics.line(c1tip_x, c1tip_y, c1b_x - perpE_x * r * 0.15, c1b_y - perpE_y * r * 0.15)
        love.graphics.line(c2b_x + perpE_x * r * 0.15, c2b_y + perpE_y * r * 0.15, c2tip_x, c2tip_y)
        love.graphics.line(c2tip_x, c2tip_y, c2b_x - perpE_x * r * 0.15, c2b_y - perpE_y * r * 0.15)

        local fNotchTipX, fNotchTipY = cx + fdx * r * 0.45, cy + fdy * r * 0.45
        local fNotchBaseX, fNotchBaseY = cx + fdx * r * 0.25, cy + fdy * r * 0.25
        local fPerpX, fPerpY = -fdy, fdx
        love.graphics.setColor(bright * 1.0, bright * 0.75, bright * 0.15, 1.0)
        love.graphics.setLineWidth(math.max(1.5, r * 0.10))
        love.graphics.line(fNotchBaseX + fPerpX * r * 0.12, fNotchBaseY + fPerpY * r * 0.12,
                           fNotchTipX + fPerpX * r * 0.12, fNotchTipY + fPerpY * r * 0.12)
        love.graphics.line(fNotchBaseX - fPerpX * r * 0.12, fNotchBaseY - fPerpY * r * 0.12,
                           fNotchTipX - fPerpX * r * 0.12, fNotchTipY - fPerpY * r * 0.12)
        love.graphics.line(fNotchTipX + fPerpX * r * 0.12, fNotchTipY + fPerpY * r * 0.12,
                           fNotchTipX - fPerpX * r * 0.12, fNotchTipY - fPerpY * r * 0.12)

    elseif objType == "WALL" then
        local wallBright = selected and 0.70 or 0.42
        -- Base block
        love.graphics.setColor(wallBright*0.50, wallBright*0.50, wallBright*0.58, 1.0)
        love.graphics.rectangle('fill', cx - r*0.65, cy - r*0.65, r*1.30, r*1.30, r*0.12, r*0.12)
        love.graphics.setColor(wallBright*0.80, wallBright*0.80, wallBright*0.88, 1.0)
        love.graphics.setLineWidth(math.max(1.5, r*0.10))
        love.graphics.rectangle('line', cx - r*0.65, cy - r*0.65, r*1.30, r*1.30, r*0.12, r*0.12)

        -- Brick mortar lines
        love.graphics.setColor(wallBright*0.30, wallBright*0.30, wallBright*0.36, 1.0)
        love.graphics.setLineWidth(math.max(1, r*0.08))
        love.graphics.line(cx - r*0.55, cy, cx + r*0.55, cy)
        love.graphics.line(cx, cy - r*0.55, cx, cy)
        love.graphics.line(cx - r*0.25, cy, cx - r*0.25, cy + r*0.55)

        -- Corner rivets
        love.graphics.setColor(wallBright*0.95, wallBright*0.95, wallBright, 1.0)
        love.graphics.circle('fill', cx - r*0.45, cy - r*0.45, r*0.06)
        love.graphics.circle('fill', cx + r*0.45, cy - r*0.45, r*0.06)
        love.graphics.circle('fill', cx - r*0.45, cy + r*0.45, r*0.06)
        love.graphics.circle('fill', cx + r*0.45, cy + r*0.45, r*0.06)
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

function Renderer.drawTrashZone(sw, sh, trayH, highlighted, time)
    local cx = 28
    local cy = sh - trayH / 2

    love.graphics.push("all")

    -- Dim bg pill when not highlighted / bright pill when highlighted
    local bgAlpha = highlighted and (0.35 + 0.15 * math.sin((time or 0) * 8)) or 0.2
    local bgR = highlighted and 0.9 or 0.3
    local bgG = highlighted and 0.2 or 0.1
    local bgB = highlighted and 0.15 or 0.1
    love.graphics.setColor(bgR, bgG, bgB, bgAlpha)
    love.graphics.rectangle("fill", 4, sh - trayH + 8, 48, trayH - 16, 10, 10)

    if highlighted then
        love.graphics.setColor(1.0, 0.4, 0.3, 0.8)
        love.graphics.setLineWidth(2)
        love.graphics.rectangle("line", 4, sh - trayH + 8, 48, trayH - 16, 10, 10)
    end

    -- Color for trash can: (0.9, 0.3, 0.2, alpha) when highlighted, (0.5, 0.2, 0.15, 0.6) when not
    local alpha = highlighted and (0.85 + 0.15 * math.sin((time or 0) * 8)) or 0.6
    local r, g, b = 0.5, 0.2, 0.15
    if highlighted then
        r, g, b = 0.9, 0.3, 0.2
    end

    -- Bin body: rectangle 20px wide, 22px tall, rounded
    local bodyW, bodyH = 20, 22
    local bodyX = cx - bodyW / 2
    local bodyY = cy - 4

    love.graphics.setColor(r, g, b, alpha)
    love.graphics.rectangle("fill", bodyX, bodyY, bodyW, bodyH, 3, 3)

    -- Bin lid: trapezoid (wide top, narrow base), 4px above body
    -- Lid height: 5px, 4px gap above body (so lid bottom is at bodyY - 4)
    local lidBottomY = bodyY - 4
    local lidTopY = lidBottomY - 5
    love.graphics.polygon("fill",
        cx - 12, lidTopY,
        cx + 12, lidTopY,
        cx + 9,  lidBottomY,
        cx - 9,  lidBottomY
    )
    -- Lid handle
    love.graphics.rectangle("fill", cx - 3, lidTopY - 3, 6, 3, 1, 1)

    -- 3 vertical lines inside body (detail)
    local lineAlpha = highlighted and 0.9 or 0.7
    love.graphics.setColor(0.12, 0.05, 0.04, alpha * lineAlpha)
    love.graphics.setLineWidth(2)
    local lineY1 = bodyY + 4
    local lineY2 = bodyY + bodyH - 4
    love.graphics.line(cx - 5, lineY1, cx - 5, lineY2)
    love.graphics.line(cx,     lineY1, cx,     lineY2)
    love.graphics.line(cx + 5, lineY1, cx + 5, lineY2)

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

Renderer._drawTrayIcon = _drawTrayIcon

return Renderer

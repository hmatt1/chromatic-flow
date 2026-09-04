-- FILE: ~/love2d-iphone/game/chromatic/renderer.lua

local Session = require "game.chromatic.session"
local Scoring = require "game.chromatic.scoring"

local Renderer = {}

-- ─── Palette ────────────────────────────────────────────────────────────────
local P = {
    -- World zone (achromatic dark)
    bg          = {0,      0,      0     },  -- #000000
    cell        = {0.055,  0.055,  0.063 },  -- #0E0E10
    bevel_hi    = {0.078,  0.078,  0.086 },  -- top/left edge highlight
    bevel_lo    = {0.035,  0.035,  0.043 },  -- bottom/right edge shadow
    obj_fill    = {0.078,  0.102,  0.141 },  -- #141A24 dark glass
    mirror_surf = {0.68,   0.73,   0.85  },  -- achromatic grey-blue
    wall_fill   = {0.20,   0.20,   0.22  },
    wall_edge   = {0.36,   0.36,   0.40  },
    -- Light zone (pure additive primaries)
    red         = {1.0,    0.125,  0.125 },  -- #FF2020
    green       = {0.125,  0.908,  0.251 },  -- #20E840
    blue        = {0.125,  0.314,  1.0   },  -- #2050FF
    -- Object border hues (functional identity)
    src_R       = {1.0,    0.18,   0.18  },
    src_G       = {0.18,   1.0,    0.28  },
    src_B       = {0.18,   0.38,   1.0   },
    split_col   = {1.0,    0.70,   0.15  },  -- amber
    comb_col    = {0.75,   0.25,   1.0   },  -- purple
    boost_col   = {0.15,   0.90,   0.72  },  -- teal
    boost_feed  = {1.0,    0.75,   0.15  },  -- amber feed notch
    prism_col   = {0.85,   0.85,   0.85  },  -- near-white
    hole_ring   = {0.5,    0.5,    0.5   },  -- dim base ring
}

-- ─── Helpers ────────────────────────────────────────────────────────────────
local function cellCenter(gx, gy, ox, oy, cs)
    return ox + (gx - 0.5) * cs, oy + (gy - 0.5) * cs
end

local function cellOrigin(gx, gy, ox, oy, cs)
    return ox + (gx - 1) * cs, oy + (gy - 1) * cs
end

local function dirVec(d)
    if d == "N" then return 0, -1
    elseif d == "E" then return 1,  0
    elseif d == "S" then return 0,  1
    elseif d == "W" then return -1, 0
    end
    return 0, 0
end

-- ─── Grid ───────────────────────────────────────────────────────────────────
function Renderer.drawGrid(ox, oy, cs, gridW, gridH)
    gridW = gridW or 12
    gridH = gridH or 16
    love.graphics.push("all")
    love.graphics.setLineStyle("smooth")

    for x = 1, gridW do
        for y = 1, gridH do
            local px = ox + (x - 1) * cs + 1
            local py = oy + (y - 1) * cs + 1
            local w  = cs - 2
            local r  = math.max(1, cs * 0.025)

            -- Cell face
            love.graphics.setColor(P.cell[1], P.cell[2], P.cell[3], 1)
            love.graphics.rectangle("fill", px, py, w, w, r, r)

            -- Inner bevel: top + left (lighter)
            love.graphics.setLineWidth(1)
            love.graphics.setColor(P.bevel_hi[1], P.bevel_hi[2], P.bevel_hi[3], 0.85)
            love.graphics.line(px + r, py + 0.5, px + w - r, py + 0.5)
            love.graphics.line(px + 0.5, py + r, px + 0.5, py + w - r)

            -- Inner bevel: bottom + right (darker)
            love.graphics.setColor(P.bevel_lo[1], P.bevel_lo[2], P.bevel_lo[3], 0.85)
            love.graphics.line(px + r, py + w - 0.5, px + w - r, py + w - 0.5)
            love.graphics.line(px + w - 0.5, py + r, px + w - 0.5, py + w - r)
        end
    end

    love.graphics.pop()
end

-- ─── Beams ──────────────────────────────────────────────────────────────────
function Renderer.drawBeams(beams, ox, oy, cs)
    if not beams then return end
    love.graphics.push("all")

    for key, beam in pairs(beams) do
        local gx, gy, dir = key:match("^(-?%d+),(-?%d+),([NESW])$")
        if gx and gy and dir then
            gx, gy = tonumber(gx), tonumber(gy)
            local r = beam.r or 0
            local g = beam.g or 0
            local b = beam.b or 0
            local I = r + g + b
            if I > 0.001 then
                local mx = math.max(r, g, b)
                local nr, ng, nb = r / mx, g / mx, b / mx

                -- Detect near-white beam (all channels within 30% of max)
                local isWhite = (math.min(r, g, b) > mx * 0.7)

                local cx, cy = cellCenter(gx, gy, ox, oy, cs)
                local isH = (dir == "E" or dir == "W")

                local bloomScale = math.min(I * 0.4 + 0.9, 2.0)

                -- Bloom passes (additive blend)
                love.graphics.setBlendMode("add")

                local bloomPasses = {
                    { size = cs * 2.0 * bloomScale, alpha = 0.016 },
                    { size = cs * 1.0 * bloomScale, alpha = 0.032 },
                    { size = cs * 0.50,              alpha = 0.065 },
                }
                if isWhite then
                    bloomPasses = {
                        { size = cs * 0.8,  alpha = 0.015 },
                        { size = cs * 0.4,  alpha = 0.030 },
                    }
                end

                for _, pass in ipairs(bloomPasses) do
                    local s = pass.size
                    love.graphics.setColor(nr, ng, nb, pass.alpha)
                    if isH then
                        love.graphics.rectangle("fill", cx - cs * 0.5, cy - s * 0.5, cs, s)
                    else
                        love.graphics.rectangle("fill", cx - s * 0.5, cy - cs * 0.5, s, cs)
                    end
                end

                -- Body (alpha blend, saturated hue)
                love.graphics.setBlendMode("alpha")
                local bodySize = cs * 0.30
                if isWhite then
                    love.graphics.setColor(0.55, 0.57, 0.62, 1.0)
                else
                    love.graphics.setColor(nr, ng, nb, 1.0)
                end
                if isH then
                    love.graphics.rectangle("fill", cx - cs * 0.5, cy - bodySize * 0.5, cs, bodySize)
                else
                    love.graphics.rectangle("fill", cx - bodySize * 0.5, cy - cs * 0.5, bodySize, cs)
                end

                -- Core (near-white for colored, brighter grey for white)
                local coreSize = cs * 0.13
                if isWhite then
                    love.graphics.setColor(0.80, 0.82, 0.88, 1.0)
                else
                    love.graphics.setColor(nr * 0.28 + 0.72, ng * 0.28 + 0.72, nb * 0.28 + 0.72, 1.0)
                end
                if isH then
                    love.graphics.rectangle("fill", cx - cs * 0.5, cy - coreSize * 0.5, cs, coreSize)
                else
                    love.graphics.rectangle("fill", cx - coreSize * 0.5, cy - cs * 0.5, coreSize, cs)
                end
            end
        end
    end

    love.graphics.pop()
end

-- Junction dots no longer needed — additive beam rects produce correct additive
-- mix at intersections. Kept as no-op for call-site compatibility.
function Renderer.drawBeamJunctions(beams, ox, oy, cs) end

-- ─── Holes ──────────────────────────────────────────────────────────────────
function Renderer.drawHoles(holes, ox, oy, cs, deliveredBeams)
    if not holes then return end
    love.graphics.push("all")
    for _, hole in ipairs(holes) do
        local cx = ox + (hole.x - 0.5) * cs
        local cy = oy + (hole.y - 0.5) * cs
        local rad = cs * 0.36
        local t   = hole.target or { r = 1, g = 1, b = 1 }

        -- Map target to pure primary color
        local tr, tg, tb = t.r or 0, t.g or 0, t.b or 0
        local tmx = math.max(tr, tg, tb)
        if tmx > 0 then tr, tg, tb = tr / tmx, tg / tmx, tb / tmx end

        local delivered  = deliveredBeams and deliveredBeams[hole]
        local matchInfo  = { match = 0, cosSim = 0 }
        if delivered then
            matchInfo = Scoring.matchInfo(delivered, hole)
        end

        -- Dim base ring
        love.graphics.setColor(tr * 0.25, tg * 0.25, tb * 0.25, 1.0)
        love.graphics.setLineWidth(cs * 0.05)
        love.graphics.circle("line", cx, cy, rad)

        -- Match ring: thickens and brightens as match improves
        if matchInfo.match > 0 then
            local m = matchInfo.match
            -- Glow (additive)
            love.graphics.setBlendMode("add")
            love.graphics.setColor(tr * m, tg * m, tb * m, 0.18)
            love.graphics.circle("fill", cx, cy, rad + cs * 0.10)
            love.graphics.setBlendMode("alpha")

            love.graphics.setColor(tr, tg, tb, 0.5 + m * 0.5)
            love.graphics.setLineWidth(cs * 0.05 + m * cs * 0.14)
            love.graphics.circle("line", cx, cy, rad)
        end

        -- Dark inner fill
        love.graphics.setColor(tr * 0.08, tg * 0.08, tb * 0.08, 1.0)
        love.graphics.circle("fill", cx, cy, rad - cs * 0.04)

        -- Entry direction chevron (cleaner than filled triangle)
        local dx, dy = dirVec(hole.entryDir or "E")
        local ex = cx + dx * (rad + cs * 0.18)
        local ey = cy + dy * (rad + cs * 0.18)
        local px2, py2 = -dy, dx
        local s = cs * 0.09
        love.graphics.setColor(tr, tg, tb, 0.85)
        love.graphics.setLineWidth(cs * 0.055)
        love.graphics.line(ex - dx * s - px2 * s, ey - dy * s - py2 * s, ex, ey)
        love.graphics.line(ex, ey, ex - dx * s + px2 * s, ey - dy * s + py2 * s)
    end
    love.graphics.pop()
end

-- ─── Object tile container ───────────────────────────────────────────────────
local function drawTile(cx, cy, cs, br, bg, bb)
    local tw  = cs * 0.72
    local tcr = tw * 0.15
    local tx  = cx - tw * 0.5
    local ty  = cy - tw * 0.5

    -- Glow bleeds into surrounding cells (additive)
    love.graphics.setBlendMode("add")
    love.graphics.setColor(br, bg, bb, 0.05)
    love.graphics.rectangle("fill", tx - cs * 0.18, ty - cs * 0.18,
        tw + cs * 0.36, tw + cs * 0.36, tcr + 5, tcr + 5)
    love.graphics.setColor(br, bg, bb, 0.09)
    love.graphics.rectangle("fill", tx - cs * 0.07, ty - cs * 0.07,
        tw + cs * 0.14, tw + cs * 0.14, tcr + 2, tcr + 2)

    -- Dark glass fill
    love.graphics.setBlendMode("alpha")
    love.graphics.setColor(P.obj_fill[1], P.obj_fill[2], P.obj_fill[3], 0.90)
    love.graphics.rectangle("fill", tx, ty, tw, tw, tcr, tcr)

    -- Colored border
    love.graphics.setColor(br, bg, bb, 1.0)
    love.graphics.setLineWidth(1.5)
    love.graphics.rectangle("line", tx, ty, tw, tw, tcr, tcr)

    return tx, ty, tw, tcr
end

-- ─── Objects ─────────────────────────────────────────────────────────────────
function Renderer.drawObjects(grid, rhoMap, ox, oy, cs, session)
    if not grid or not grid.cells then return end
    love.graphics.push("all")
    love.graphics.setLineStyle("smooth")
    for key, cell in pairs(grid.cells) do
        local gx, gy = key:match("^(-?%d+),(-?%d+)$")
        if gx and gy then
            gx, gy = tonumber(gx), tonumber(gy)
            local cx, cy = cellCenter(gx, gy, ox, oy, cs)
            local collapsed = session and Session.isCollapsed(session, gx, gy)

            if collapsed then
                drawTile(cx, cy, cs, 0.9, 0.15, 0.15)
                love.graphics.setBlendMode("alpha")
                love.graphics.setColor(1, 1, 1, 1)
                love.graphics.setLineWidth(cs * 0.09)
                local h = cs * 0.24
                love.graphics.line(cx - h, cy - h, cx + h, cy + h)
                love.graphics.line(cx + h, cy - h, cx - h, cy + h)
            else
                Renderer._drawObjectShape(cell, cx, cy, cs, key)
            end
        end
    end
    love.graphics.pop()
end

function Renderer._drawObjectShape(cell, cx, cy, cs, key)
    local cType  = cell.type
    local config = cell.config or {}

    if cType == "SOURCE" then
        local br, bg, bb = table.unpack(P.src_R)
        if config.color == "G" then br, bg, bb = table.unpack(P.src_G)
        elseif config.color == "B" then br, bg, bb = table.unpack(P.src_B)
        end
        drawTile(cx, cy, cs, br, bg, bb)
        love.graphics.setBlendMode("alpha")

        local d = config.dir or "E"
        local dx, dy = dirVec(d)

        -- Glyph: filled circle + bold directional arrow
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.circle("fill", cx, cy, cs * 0.10)

        -- Arrow shaft + head
        local shaft_start = cs * 0.12
        local shaft_end   = cs * 0.28
        local tip_x = cx + dx * shaft_end
        local tip_y = cy + dy * shaft_end
        local px2, py2 = -dy, dx
        love.graphics.setLineWidth(cs * 0.09)
        love.graphics.line(cx + dx * shaft_start, cy + dy * shaft_start, tip_x, tip_y)
        love.graphics.polygon("fill",
            tip_x + dx * cs * 0.10,            tip_y + dy * cs * 0.10,
            tip_x - dx * cs * 0.05 + px2 * cs * 0.08, tip_y - dy * cs * 0.05 + py2 * cs * 0.08,
            tip_x - dx * cs * 0.05 - px2 * cs * 0.08, tip_y - dy * cs * 0.05 - py2 * cs * 0.08
        )

    elseif cType == "MIRROR" then
        -- Right triangle — no tile container, triangle IS the shape
        local h = cs * 0.40
        local orient = config.orient or "NW"

        -- Triangle fill
        local v1x, v1y, v2x, v2y, v3x, v3y
        if orient == "NW" or orient == "SE" then
            -- "/" surface: right angle at bottom-right
            v1x, v1y = cx - h, cy + h   -- bottom-left
            v2x, v2y = cx + h, cy - h   -- top-right
            v3x, v3y = cx + h, cy + h   -- bottom-right (right angle)
        else
            -- "\" surface: right angle at bottom-left
            v1x, v1y = cx - h, cy - h   -- top-left
            v2x, v2y = cx + h, cy + h   -- bottom-right
            v3x, v3y = cx - h, cy + h   -- bottom-left (right angle)
        end

        love.graphics.setBlendMode("alpha")
        love.graphics.setColor(P.obj_fill[1], P.obj_fill[2], P.obj_fill[3], 0.88)
        love.graphics.polygon("fill", v1x, v1y, v2x, v2y, v3x, v3y)

        -- Hypotenuse = mirror surface (bright achromatic line)
        love.graphics.setColor(P.mirror_surf[1], P.mirror_surf[2], P.mirror_surf[3], 1.0)
        love.graphics.setLineWidth(cs * 0.09)
        love.graphics.line(v1x, v1y, v2x, v2y)

        -- Subtle glow along hypotenuse (additive)
        love.graphics.setBlendMode("add")
        love.graphics.setColor(P.mirror_surf[1], P.mirror_surf[2], P.mirror_surf[3], 0.06)
        love.graphics.setLineWidth(cs * 0.40)
        love.graphics.line(v1x, v1y, v2x, v2y)
        love.graphics.setBlendMode("alpha")

    elseif cType == "SPLITTER" then
        local br, bg, bb = table.unpack(P.split_col)
        drawTile(cx, cy, cs, br, bg, bb)
        love.graphics.setBlendMode("alpha")

        -- Glyph: center node + fork arms to outputs
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.circle("fill", cx, cy, cs * 0.06)
        love.graphics.setLineWidth(cs * 0.09)
        local outputs = config.outputs or {"N", "E"}
        for _, outDir in ipairs(outputs) do
            local dx, dy = dirVec(outDir)
            love.graphics.line(cx, cy, cx + dx * cs * 0.30, cy + dy * cs * 0.30)
        end

    elseif cType == "PRISM" then
        local br, bg, bb = table.unpack(P.prism_col)
        drawTile(cx, cy, cs, br, bg, bb)
        love.graphics.setBlendMode("alpha")

        -- Glyph: triangle outline
        local function fd(f)
            if f=="N" then return 0,-1 elseif f=="E" then return 1,0
            elseif f=="S" then return 0,1 elseif f=="W" then return -1,0 end
            return 0,0
        end
        local idx, idy = fd(config.inputFace or "W")
        local perpX, perpY = -idy, idx
        local apexX  = cx + idx  * cs * 0.27
        local apexY  = cy + idy  * cs * 0.27
        local base1X = cx - idx  * cs * 0.20 - perpX * cs * 0.24
        local base1Y = cy - idy  * cs * 0.20 - perpY * cs * 0.24
        local base2X = cx - idx  * cs * 0.20 + perpX * cs * 0.24
        local base2Y = cy - idy  * cs * 0.20 + perpY * cs * 0.24

        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.setLineWidth(cs * 0.09)
        love.graphics.polygon("line", apexX, apexY, base1X, base1Y, base2X, base2Y)

        -- RGB output dots at output face edges
        local function dot(outFace, dr, dg, db)
            if not outFace then return end
            local ox2, oy2 = fd(outFace)
            local dotX = cx + ox2 * cs * 0.32
            local dotY = cy + oy2 * cs * 0.32
            love.graphics.setColor(dr, dg, db, 1.0)
            love.graphics.circle("fill", dotX, dotY, cs * 0.055)
        end
        dot(config.outputR, P.src_R[1], P.src_R[2], P.src_R[3])
        dot(config.outputG, P.src_G[1], P.src_G[2], P.src_G[3])
        dot(config.outputB, P.src_B[1], P.src_B[2], P.src_B[3])

    elseif cType == "COMBINER" then
        local br, bg, bb = table.unpack(P.comb_col)
        drawTile(cx, cy, cs, br, bg, bb)
        love.graphics.setBlendMode("alpha")

        love.graphics.setColor(1, 1, 1, 1)
        -- Hollow center ring
        love.graphics.setLineWidth(cs * 0.07)
        love.graphics.circle("line", cx, cy, cs * 0.12)

        -- Input arms (thin, converging inward)
        local inputFaces = config.inputFaces or {}
        love.graphics.setLineWidth(cs * 0.07)
        for _, inFace in ipairs(inputFaces) do
            local dx, dy = dirVec(inFace)
            love.graphics.line(cx + dx * cs * 0.32, cy + dy * cs * 0.32,
                               cx + dx * cs * 0.12, cy + dy * cs * 0.12)
        end

        -- Output arm (bold)
        if config.outputFace then
            local odx, ody = dirVec(config.outputFace)
            love.graphics.setLineWidth(cs * 0.13)
            love.graphics.line(cx + odx * cs * 0.12, cy + ody * cs * 0.12,
                               cx + odx * cs * 0.32, cy + ody * cs * 0.32)
        end

    elseif cType == "BOOSTER" then
        local br, bg, bb = table.unpack(P.boost_col)
        drawTile(cx, cy, cs, br, bg, bb)
        love.graphics.setBlendMode("alpha")

        local edx, edy = dirVec(config.exitFace or "E")
        local fdx, fdy = dirVec(config.feedFace or "N")
        local perpX, perpY = -edy, edx

        -- Double chevron glyph in white
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.setLineWidth(cs * 0.09)
        for _, off in ipairs({ 0.10, -0.08 }) do
            local bx = cx - edx * cs * off
            local by = cy - edy * cs * off
            local tx2 = cx + edx * cs * (0.10 - off)
            local ty2 = cy + edy * cs * (0.10 - off)
            love.graphics.line(bx + perpX * cs * 0.14, by + perpY * cs * 0.14, tx2, ty2)
            love.graphics.line(tx2, ty2, bx - perpX * cs * 0.14, by - perpY * cs * 0.14)
        end

        -- Feed notch (amber U at feed face)
        local fNotchTip  = { cx + fdx * cs * 0.30, cy + fdy * cs * 0.30 }
        local fNotchBase = { cx + fdx * cs * 0.16, cy + fdy * cs * 0.16 }
        local fPerpX, fPerpY = -fdy, fdx
        love.graphics.setColor(P.boost_feed[1], P.boost_feed[2], P.boost_feed[3], 1.0)
        love.graphics.setLineWidth(cs * 0.07)
        love.graphics.line(fNotchBase[1] + fPerpX * cs * 0.07, fNotchBase[2] + fPerpY * cs * 0.07,
                           fNotchTip[1]  + fPerpX * cs * 0.07, fNotchTip[2]  + fPerpY * cs * 0.07)
        love.graphics.line(fNotchBase[1] - fPerpX * cs * 0.07, fNotchBase[2] - fPerpY * cs * 0.07,
                           fNotchTip[1]  - fPerpX * cs * 0.07, fNotchTip[2]  - fPerpY * cs * 0.07)
        love.graphics.line(fNotchTip[1] + fPerpX * cs * 0.07, fNotchTip[2] + fPerpY * cs * 0.07,
                           fNotchTip[1] - fPerpX * cs * 0.07, fNotchTip[2] - fPerpY * cs * 0.07)

    elseif cType == "WALL" then
        -- Flat grey, no glow, no color, no glyph
        local tw  = cs * 0.72
        local tcr = tw * 0.15
        local tx  = cx - tw * 0.5
        local ty  = cy - tw * 0.5
        love.graphics.setBlendMode("alpha")
        love.graphics.setColor(P.wall_fill[1], P.wall_fill[2], P.wall_fill[3], 1.0)
        love.graphics.rectangle("fill", tx, ty, tw, tw, tcr, tcr)
        love.graphics.setColor(P.wall_edge[1], P.wall_edge[2], P.wall_edge[3], 1.0)
        love.graphics.setLineWidth(1.5)
        love.graphics.rectangle("line", tx, ty, tw, tw, tcr, tcr)
    end
end

-- ─── Selection ring ──────────────────────────────────────────────────────────
function Renderer.drawSelectionRing(selectedCell, ox, oy, cs)
    if not selectedCell then return end
    local cx = ox + (selectedCell.x - 0.5) * cs
    local cy = oy + (selectedCell.y - 0.5) * cs
    local r  = cs * 0.42

    love.graphics.push("all")
    love.graphics.setLineStyle("smooth")

    love.graphics.setColor(1, 1, 1, 0.18)
    love.graphics.setLineWidth(6.0)
    love.graphics.circle("line", cx, cy, r)

    love.graphics.setColor(1, 1, 1, 0.90)
    love.graphics.setLineWidth(2.0)
    love.graphics.circle("line", cx, cy, r)

    love.graphics.pop()
end

-- ─── Tray icon ───────────────────────────────────────────────────────────────
local function _drawTrayIcon(objType, cx, cy, r, selected, config)
    config = config or {}
    love.graphics.push("all")
    love.graphics.setLineStyle("smooth")

    local dim = selected and 1.0 or 0.55

    local function dv(d)
        if d == "N" then return 0,-1 elseif d == "E" then return 1,0
        elseif d == "S" then return 0,1 elseif d == "W" then return -1,0 end
        return 0,0
    end

    -- Shared tile container for tray icons
    local function trayTile(br, bg, bb)
        local tw  = r * 1.44
        local tcr = tw * 0.15
        local tx  = cx - tw * 0.5
        local ty  = cy - tw * 0.5
        love.graphics.setBlendMode("add")
        love.graphics.setColor(br * dim, bg * dim, bb * dim, 0.08)
        love.graphics.rectangle("fill", tx - 3, ty - 3, tw + 6, tw + 6, tcr + 2, tcr + 2)
        love.graphics.setBlendMode("alpha")
        love.graphics.setColor(P.obj_fill[1] * 0.7, P.obj_fill[2] * 0.7, P.obj_fill[3] * 0.7, 0.92)
        love.graphics.rectangle("fill", tx, ty, tw, tw, tcr, tcr)
        love.graphics.setColor(br * dim, bg * dim, bb * dim, 1.0)
        love.graphics.setLineWidth(1.5)
        love.graphics.rectangle("line", tx, ty, tw, tw, tcr, tcr)
    end

    if objType == "SOURCE" then
        local br, bg, bb = table.unpack(P.src_R)
        if config.color == "G" then br, bg, bb = table.unpack(P.src_G)
        elseif config.color == "B" then br, bg, bb = table.unpack(P.src_B)
        end
        trayTile(br, bg, bb)
        love.graphics.setBlendMode("alpha")
        love.graphics.setColor(dim, dim, dim, 1)
        love.graphics.circle("fill", cx, cy, r * 0.20)
        local dx, dy = dv(config.dir or "E")
        local tipX, tipY = cx + dx * r * 0.52, cy + dy * r * 0.52
        love.graphics.setLineWidth(r * 0.16)
        love.graphics.line(cx + dx * r * 0.22, cy + dy * r * 0.22, tipX, tipY)
        local px2, py2 = -dy, dx
        love.graphics.polygon("fill",
            tipX + dx * r * 0.18, tipY + dy * r * 0.18,
            tipX - dx * r * 0.09 + px2 * r * 0.14, tipY - dy * r * 0.09 + py2 * r * 0.14,
            tipX - dx * r * 0.09 - px2 * r * 0.14, tipY - dy * r * 0.09 - py2 * r * 0.14
        )

    elseif objType == "MIRROR" then
        local orient = config.orient or "NW"
        local h = r * 0.80
        local isSlash = (orient == "NW" or orient == "SE")
        local v1x, v1y, v2x, v2y, v3x, v3y
        if isSlash then
            v1x, v1y = cx - h, cy + h
            v2x, v2y = cx + h, cy - h
            v3x, v3y = cx + h, cy + h
        else
            v1x, v1y = cx - h, cy - h
            v2x, v2y = cx + h, cy + h
            v3x, v3y = cx - h, cy + h
        end
        love.graphics.setBlendMode("alpha")
        love.graphics.setColor(P.obj_fill[1], P.obj_fill[2], P.obj_fill[3], 0.88)
        love.graphics.polygon("fill", v1x, v1y, v2x, v2y, v3x, v3y)
        love.graphics.setColor(P.mirror_surf[1] * dim, P.mirror_surf[2] * dim, P.mirror_surf[3] * dim, 1.0)
        love.graphics.setLineWidth(math.max(2, r * 0.17))
        love.graphics.line(v1x, v1y, v2x, v2y)

    elseif objType == "SPLITTER" then
        trayTile(P.split_col[1], P.split_col[2], P.split_col[3])
        love.graphics.setBlendMode("alpha")
        love.graphics.setColor(dim, dim, dim, 1)
        love.graphics.circle("fill", cx, cy, r * 0.12)
        love.graphics.setLineWidth(r * 0.16)
        local outputs = config.outputs or {"N", "E"}
        for _, d in ipairs(outputs) do
            local dx, dy = dv(d)
            love.graphics.line(cx, cy, cx + dx * r * 0.55, cy + dy * r * 0.55)
        end

    elseif objType == "PRISM" then
        trayTile(P.prism_col[1], P.prism_col[2], P.prism_col[3])
        love.graphics.setBlendMode("alpha")
        local inputFace = config.inputFace or "W"
        local idx, idy = dv(inputFace)
        local perpX, perpY = -idy, idx
        local apex  = { cx + idx * r * 0.52, cy + idy * r * 0.52 }
        local base1 = { cx - idx * r * 0.38 + perpX * r * 0.45, cy - idy * r * 0.38 + perpY * r * 0.45 }
        local base2 = { cx - idx * r * 0.38 - perpX * r * 0.45, cy - idy * r * 0.38 - perpY * r * 0.45 }
        love.graphics.setColor(dim, dim, dim, 1)
        love.graphics.setLineWidth(r * 0.14)
        love.graphics.polygon("line", apex[1], apex[2], base1[1], base1[2], base2[1], base2[2])
        -- RGB dots
        local outR = config.outputR or "N"
        local outG = config.outputG or "E"
        local outB = config.outputB or "S"
        local function dot(dir, dr, dg, db)
            local ddx, ddy = dv(dir)
            love.graphics.setColor(dr * dim, dg * dim, db * dim, 1)
            love.graphics.circle("fill", cx + ddx * r * 0.55, cy + ddy * r * 0.55, r * 0.13)
        end
        dot(outR, P.src_R[1], P.src_R[2], P.src_R[3])
        dot(outG, P.src_G[1], P.src_G[2], P.src_G[3])
        dot(outB, P.src_B[1], P.src_B[2], P.src_B[3])

    elseif objType == "COMBINER" then
        trayTile(P.comb_col[1], P.comb_col[2], P.comb_col[3])
        love.graphics.setBlendMode("alpha")
        love.graphics.setColor(dim, dim, dim, 1)
        love.graphics.setLineWidth(r * 0.12)
        love.graphics.circle("line", cx, cy, r * 0.20)
        local inputFaces = config.inputFaces or {}
        for _, d in ipairs(inputFaces) do
            local dx, dy = dv(d)
            love.graphics.line(cx + dx * r * 0.65, cy + dy * r * 0.65,
                               cx + dx * r * 0.20, cy + dy * r * 0.20)
        end
        if config.outputFace then
            local odx, ody = dv(config.outputFace)
            love.graphics.setLineWidth(r * 0.22)
            love.graphics.line(cx + odx * r * 0.20, cy + ody * r * 0.20,
                               cx + odx * r * 0.65, cy + ody * r * 0.65)
        end

    elseif objType == "BOOSTER" then
        trayTile(P.boost_col[1], P.boost_col[2], P.boost_col[3])
        love.graphics.setBlendMode("alpha")
        local edx, edy = dv(config.exitFace or "E")
        local perpX, perpY = -edy, edx
        love.graphics.setColor(dim, dim, dim, 1)
        love.graphics.setLineWidth(r * 0.16)
        for _, off in ipairs({ 0.18, -0.14 }) do
            local bx = cx - edx * r * off
            local by = cy - edy * r * off
            local tx2 = cx + edx * r * (0.18 - off)
            local ty2 = cy + edy * r * (0.18 - off)
            love.graphics.line(bx + perpX * r * 0.25, by + perpY * r * 0.25, tx2, ty2)
            love.graphics.line(tx2, ty2, bx - perpX * r * 0.25, by - perpY * r * 0.25)
        end

    elseif objType == "WALL" then
        local wd = selected and 0.70 or 0.38
        local tw  = r * 1.44
        local tcr = tw * 0.15
        love.graphics.setBlendMode("alpha")
        love.graphics.setColor(P.wall_fill[1] * wd * 1.5, P.wall_fill[2] * wd * 1.5, P.wall_fill[3] * wd * 1.5, 1)
        love.graphics.rectangle("fill", cx - tw * 0.5, cy - tw * 0.5, tw, tw, tcr, tcr)
        love.graphics.setColor(P.wall_edge[1] * wd * 1.5, P.wall_edge[2] * wd * 1.5, P.wall_edge[3] * wd * 1.5, 1)
        love.graphics.setLineWidth(1.5)
        love.graphics.rectangle("line", cx - tw * 0.5, cy - tw * 0.5, tw, tw, tcr, tcr)

    elseif objType == "ERASER" then
        local tw  = r * 1.44
        local tcr = tw * 0.15
        local ed  = selected and 1.0 or 0.45
        love.graphics.setBlendMode("add")
        love.graphics.setColor(ed, ed * 0.08, ed * 0.08, 0.07)
        love.graphics.rectangle("fill", cx - tw * 0.5 - 3, cy - tw * 0.5 - 3, tw + 6, tw + 6, tcr + 2, tcr + 2)
        love.graphics.setBlendMode("alpha")
        love.graphics.setColor(P.obj_fill[1] * 0.7, P.obj_fill[2] * 0.7, P.obj_fill[3] * 0.7, 0.92)
        love.graphics.rectangle("fill", cx - tw * 0.5, cy - tw * 0.5, tw, tw, tcr, tcr)
        love.graphics.setColor(ed, ed * 0.15, ed * 0.15, 1)
        love.graphics.setLineWidth(1.5)
        love.graphics.rectangle("line", cx - tw * 0.5, cy - tw * 0.5, tw, tw, tcr, tcr)
        -- X glyph
        love.graphics.setColor(ed, ed, ed, 1)
        love.graphics.setLineWidth(math.max(2.5, r * 0.22))
        love.graphics.line(cx - r * 0.46, cy - r * 0.46, cx + r * 0.46, cy + r * 0.46)
        love.graphics.line(cx + r * 0.46, cy - r * 0.46, cx - r * 0.46, cy + r * 0.46)
    end

    love.graphics.pop()
end

-- ─── Trash zone ──────────────────────────────────────────────────────────────
function Renderer.drawTrashZone(sw, sh, trayH, highlighted, time)
    local cx = 28
    local cy = sh - trayH / 2

    love.graphics.push("all")

    local bgAlpha = highlighted and (0.35 + 0.15 * math.sin((time or 0) * 8)) or 0.2
    local bgR = highlighted and 0.9 or 0.25
    local bgG = highlighted and 0.2 or 0.08
    local bgB = highlighted and 0.15 or 0.08
    love.graphics.setColor(bgR, bgG, bgB, bgAlpha)
    love.graphics.rectangle("fill", 4, sh - trayH + 8, 48, trayH - 16, 10, 10)

    if highlighted then
        love.graphics.setColor(1.0, 0.4, 0.3, 0.8)
        love.graphics.setLineWidth(2)
        love.graphics.rectangle("line", 4, sh - trayH + 8, 48, trayH - 16, 10, 10)
    end

    local alpha = highlighted and (0.85 + 0.15 * math.sin((time or 0) * 8)) or 0.6
    local r2, g2, b2 = 0.5, 0.2, 0.15
    if highlighted then r2, g2, b2 = 0.9, 0.3, 0.2 end

    local bodyW, bodyH = 20, 22
    local bodyX = cx - bodyW / 2
    local bodyY = cy - 4

    love.graphics.setColor(r2, g2, b2, alpha)
    love.graphics.rectangle("fill", bodyX, bodyY, bodyW, bodyH, 3, 3)

    local lidBottomY = bodyY - 4
    local lidTopY = lidBottomY - 5
    love.graphics.polygon("fill",
        cx - 12, lidTopY,
        cx + 12, lidTopY,
        cx + 9,  lidBottomY,
        cx - 9,  lidBottomY
    )
    love.graphics.rectangle("fill", cx - 3, lidTopY - 3, 6, 3, 1, 1)

    love.graphics.setColor(0.12, 0.05, 0.04, alpha * 0.8)
    love.graphics.setLineWidth(2)
    local lineY1 = bodyY + 4
    local lineY2 = bodyY + bodyH - 4
    love.graphics.line(cx - 5, lineY1, cx - 5, lineY2)
    love.graphics.line(cx,     lineY1, cx,     lineY2)
    love.graphics.line(cx + 5, lineY1, cx + 5, lineY2)

    love.graphics.pop()
end

-- ─── Tray ─────────────────────────────────────────────────────────────────────
function Renderer.drawTray(sw, sh, trayH, cs, selectedTrayType, defaultConfigs)
    love.graphics.push("all")

    -- Near-black background
    love.graphics.setColor(0.04, 0.04, 0.05, 0.97)
    love.graphics.rectangle("fill", 0, sh - trayH, sw, trayH)

    -- Subtle separator
    love.graphics.setColor(0.15, 0.15, 0.18, 1)
    love.graphics.setLineWidth(1)
    love.graphics.line(0, sh - trayH, sw, sh - trayH)

    local types  = { "SOURCE", "MIRROR", "SPLITTER", "PRISM", "COMBINER", "BOOSTER", "WALL", "ERASER" }
    local slotW  = sw / 8
    local iconR  = math.min(slotW * 0.28, trayH * 0.30)
    local iconCY = sh - trayH / 2

    for i, t in ipairs(types) do
        local icx = (i - 0.5) * slotW
        local isSelected = (t == selectedTrayType)
        if isSelected then
            -- Selected slot: dark glass inset
            love.graphics.setColor(0.10, 0.12, 0.18, 1)
            love.graphics.rectangle("fill", (i - 1) * slotW + 2, sh - trayH + 2, slotW - 4, trayH - 4, 6, 6)
            love.graphics.setColor(0.35, 0.38, 0.55, 1)
            love.graphics.setLineWidth(1.5)
            love.graphics.rectangle("line", (i - 1) * slotW + 2, sh - trayH + 2, slotW - 4, trayH - 4, 6, 6)
        end
        local cfg = defaultConfigs and defaultConfigs[t] or {}
        _drawTrayIcon(t, icx, iconCY, iconR, isSelected, cfg)
    end
    love.graphics.pop()
end

Renderer._drawTrayIcon = _drawTrayIcon

return Renderer

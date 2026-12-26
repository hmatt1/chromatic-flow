-- Screen geometry for Chromatic Flow. Pure functions, no LÖVE calls.
-- The scene hit-tests against these rects and the renderer draws them, so
-- what you see and what you can touch can't drift apart.

local Examples = require "game.chromatic.examples"
local Levels   = require "game.chromatic.level_book"

local Layout = {}

Layout.HUD_H    = 56
Layout.DOCK_H   = 138
Layout.CELL_MAX = 72
Layout.MAX_W    = 560    -- controls stay together on wide screens
Layout.STRIP_H  = 52     -- in a level: room for tips between the board and the dock

-- Tray order, left to right.
Layout.TRAY_TYPES = { "SOURCE", "MIRROR", "ORB", "PRISM", "BOOSTER", "WALL" }

local function rect(x, y, w, h, id)
    return { x = x, y = y, w = w, h = h, id = id }
end

-- The list of boards: the player's own across the top, then the examples in two columns
local function examplesPanel(L)
    local rows = math.ceil(#Examples.LIST / 2)
    local step = math.min(52, (L.sh - 16 - 56 - 54 - 62) / rows)
    local w, h = math.min(L.sw - 24, 360), 56 + 54 + rows * step + 62
    local x, y = (L.sw - w) / 2, math.max(8, (L.sh - h) / 2)
    local ix, iw = x + 14, w - 28
    L.examplesPanel = rect(x, y, w, h, "examplesPanel")
    L.examplesList = { rect(ix, y + 52, iw, 46, "open_mine") }
    local half = (iw - 8) / 2
    for i, e in ipairs(Examples.LIST) do
        local r = rect(ix + (i % 2 == 0 and half + 8 or 0), y + 106 + math.floor((i - 1) / 2) * step, half, step - 6, "open_" .. e.id)
        L.examplesList[i + 1] = r
    end
    L.examplesList[#L.examplesList + 1] = rect(ix, y + h - 58, half, 46, "levels")
    L.examplesList[#L.examplesList + 1] = rect(ix + half + 8, y + h - 58, half, 46, "resume")
end

-- All levels in rows of five, two rows to a chapter, with its name above them if there is room
local ACROSS = 5
local function levelsPanel(L)
    local w = math.min(L.sw - 24, 360)
    local ix, iw = 14, w - 28
    local rows, chapters = math.ceil(#Levels.LIST / ACROSS), #Levels.CHAPTERS
    local room = L.sh - 8 - 44 - 56
    local label = room >= rows * 44 + chapters * 20 and 20 or 0
    local step = math.min(54, (room - chapters * label) / rows)
    local gap = math.max(2, math.min(6, step - 44))
    local h = 44 + rows * step + chapters * label + 56
    local x, y = (L.sw - w) / 2, math.max(4, (L.sh - h) / 2)
    L.levelsPanel = rect(x, y, w, h, "levelsPanel")
    L.levelsList, L.chapters = {}, {}
    local perChapter = #Levels.LIST / chapters
    local cw = (iw - 6 * (ACROSS - 1)) / ACROSS
    local ty = y + 44
    for i in ipairs(Levels.LIST) do
        local column, row = (i - 1) % ACROSS, math.floor((i - 1) / ACROSS)
        local chapter = math.floor((i - 1) / perChapter)
        if (i - 1) % perChapter == 0 and label > 0 then
            L.chapters[chapter + 1] = rect(x + ix, ty + row * step + chapter * label, iw, label, Levels.CHAPTERS[chapter + 1])
        end
        L.levelsList[i] = rect(x + ix + column * (cw + 6), ty + row * step + (chapter + 1) * label, cw, step - gap, "level_" .. i)
    end
    L.levelsList[#L.levelsList + 1] = rect(x + ix, y + h - 54, (iw - 8) / 2, 46, "sandbox")
    L.levelsList[#L.levelsList + 1] = rect(x + ix + (iw + 8) / 2, y + h - 54, (iw - 8) / 2, 46, "resume")
end

-- The card about rings that flash
local function cardPanel(L)
    local w, h = math.min(L.sw - 40, 320), 262
    local x, y = (L.sw - w) / 2, math.max(8, (L.sh - h) / 2)
    L.card = rect(x, y, w, h, "card")
    L.cardBoard = rect(x + 20, y + 24, w - 40, 96, "cardBoard")
    L.cardClose = rect(x + 20, y + h - 66, w - 40, 50, "card_close")
end

local function pausePanel(L)
    local w, h = math.min(L.sw - 40, 330), 376
    local x, y = (L.sw - w) / 2, math.max(8, (L.sh - h) / 2)
    local ix, iw = x + 20, w - 40
    L.pausePanel = rect(x, y, w, h, "pausePanel")
    L.pauseMenu = {
        rect(ix, y + 56,  iw, 50, "resume"),
        rect(ix, y + 114, iw, 46, "help"),
        rect(ix, y + 166, iw, 46, "toggle_sound"),
        rect(ix, y + 212, iw, 46, "toggle_shapes"),
        rect(ix, y + 258, iw, 46, "toggle_calm"),
        rect(ix, y + 314, (iw - 8) / 2, 46, "clear"),
        rect(ix + (iw + 8) / 2, y + 314, (iw - 8) / 2, 46, "exit"),
    }
    local hh = math.min(L.sh - 16, 480)
    L.helpPanel = rect(x, (L.sh - hh) / 2, w, hh, "helpPanel")
    L.helpClose = rect(ix, L.helpPanel.y + hh - 62, iw, 48, "help_close")
    L.helpTabs = {
        rect(ix, L.helpPanel.y + 46, (iw - 8) / 2, 44, "help_controls"),
        rect(ix + (iw + 8) / 2, L.helpPanel.y + 46, (iw - 8) / 2, 44, "help_pieces"),
    }
end

-- types: the pieces in the tray of a level, which also gets a hint button; nil in the sandbox
function Layout.compute(sw, sh, gridW, gridH, types)
    -- A phone on its side leaves no room for the board, so the player is asked to turn it
    local turned = sw > sh and sh < 480
    -- A sliver of a desktop window still needs a play area with positive size
    sh = math.max(sh, Layout.HUD_H + Layout.DOCK_H + 80)
    local L = { sw = sw, sh = sh, turned = turned }
    L.margin = math.max(0, (sw - Layout.MAX_W) / 2)
    L.hud  = rect(0, 0, sw, Layout.HUD_H, "hud")
    L.dock = rect(0, sh - Layout.DOCK_H, sw, Layout.DOCK_H, "dock")
    local strip = types and Layout.STRIP_H or 0
    L.play = rect(0, Layout.HUD_H, sw, sh - Layout.HUD_H - Layout.DOCK_H - strip, "play")
    L.strip = types and rect(0, L.dock.y - strip, sw, strip, "strip") or nil

    L.pause = rect(L.margin + 8, 4, 48, 48, "pause")
    L.list = rect(sw - L.margin - 56, 4, 48, 48, "list")
    L.about = rect(L.margin + 64, 4, sw - L.margin * 2 - 128, 48, "about")     -- the name of an example

    -- Tray slots (shown when nothing is selected)
    L.tray = {}
    local pad = L.margin + 6
    local slots = types or Layout.TRAY_TYPES
    local n = #slots + (types and 1 or 0)
    local slotW = (sw - pad * 2) / n
    if types then slotW = math.min(slotW, 84) end
    local x = (sw - n * slotW) / 2
    for i, t in ipairs(slots) do
        local r = rect(x + (i - 1) * slotW, L.dock.y + 14, slotW, 92, "tray_" .. t)
        r.type = t
        L.tray[i] = r
    end
    if types then
        L.hint = rect(x + #slots * slotW, L.dock.y + 14, slotW, 92, "hint")
        local bw = math.min(sw - 32, 360)
        L.won = {
            rect((sw - bw) / 2, L.dock.y + 62, bw * 0.4 - 4, 50, "stay"),
            rect((sw - bw) / 2 + bw * 0.4 + 4, L.dock.y + 62, bw * 0.6 - 4, 50, "next"),
        }
    end

    -- Whole board visible at this cell size
    L.fitCell = math.min(L.play.w / gridW, L.play.h / gridH)

    pausePanel(L)
    examplesPanel(L)
    levelsPanel(L)
    cardPanel(L)
    return L
end

-- An orb's side buttons sit around a small copy of it, each on the side it changes
local SIDE, MIDDLE = 44, 44
function Layout.orbCross(L)
    return rect(L.margin + 12, L.dock.y + 3, SIDE * 2 + MIDDLE, SIDE * 2 + MIDDLE, "orbCross")
end

local function orbButtons(L)
    local c = Layout.orbCross(L)
    local mid, far = (c.w - SIDE) / 2, c.w - SIDE
    local x, y, h, del = c.x + c.w + 16, L.dock.y + 68, 50, 50
    local w = L.sw - L.margin - 16 - x
    return {
        rect(c.x + mid, c.y, SIDE, SIDE, "out_N"),
        rect(c.x + far, c.y + mid, SIDE, SIDE, "out_E"),
        rect(c.x + mid, c.y + far, SIDE, SIDE, "out_S"),
        rect(c.x, c.y + mid, SIDE, SIDE, "out_W"),
        rect(x, y, w - del - 8, h, "rotate"),
        rect(x + w - del, y, del, h, "delete"),
    }
end

-- Buttons shown in the dock while a piece is selected (they replace the tray).
-- ids: color_R/G/B (SOURCE), out_N/E/S/W (ORB: arrow or not on that side), rotate,
--      flip (BOOSTER: the bolt on the other side), look (WALL: steel or glass, only in the
--      sandbox), delete
local FLEX = { rotate = true, flip = true, look = true }       -- these share the width that is left
function Layout.inspectorButtons(L, objType, inLevel)
    if objType == "ORB" then return orbButtons(L) end
    local ids = {}
    if objType == "SOURCE" then
        ids = { "color_R", "color_G", "color_B", "rotate", "delete" }
    elseif objType == "WALL" then
        ids = inLevel and { "delete" } or { "look", "delete" }
    elseif objType == "BOOSTER" then
        ids = { "rotate", "flip", "delete" }
    else
        ids = { "rotate", "delete" }
    end

    local pad, gap, h = L.margin + 16, 8, 50
    local fixed = 50                       -- swatches and delete are square
    local y = L.dock.y + 68
    local nFixed, nFlex = 0, 0
    for _, id in ipairs(ids) do
        if FLEX[id] then nFlex = nFlex + 1 else nFixed = nFixed + 1 end
    end
    local flexW = 0
    if nFlex > 0 then
        flexW = (L.sw - pad * 2 - gap * (#ids - 1) - nFixed * fixed) / nFlex
    end

    local out, x = {}, pad
    for _, id in ipairs(ids) do
        local w = FLEX[id] and flexW or fixed
        out[#out + 1] = rect(x, y, w, h, id)
        x = x + w + gap
    end
    return out
end

-- The two arrows for turning a selected piece, on a circle around it. They sit on the
-- diagonals, where no beam runs, on the side of the piece where they are furthest from
-- other pieces and rings, above it if that makes no difference.
-- Returns the radius and the angles of the clockwise and the counterclockwise one.
local FACING = { -math.pi / 2, math.pi / 2, 0, math.pi }
Layout.ARROW_BACK, Layout.ARROW_TIP = 0.40, 0.42      -- how far an arrow reaches from its middle, in radians

-- How far a point, in cells from the middle of (gx, gy), is from anything else on the board
local function clearance(grid, gx, gy, x, y)
    local best = 1
    local nx, ny = math.floor(x + 0.5), math.floor(y + 0.5)
    for cy = ny - 1, ny + 1 do
        for cx = nx - 1, nx + 1 do
            if (cx ~= 0 or cy ~= 0) and (grid:get(gx + cx, gy + cy) or grid:getHole(gx + cx, gy + cy)) then
                best = math.min(best, math.sqrt((cx - x) ^ 2 + (cy - y) ^ 2))
            end
        end
    end
    return best
end

function Layout.turnArrows(L, cam, grid, gx, gy)
    local cs, p, turn = cam.cs, L.play, math.pi / 4
    local cx, cy = cam.x + (gx - 0.5) * cs, cam.y + (gy - 0.5) * cs
    local r = math.max(cs * 0.94, 48)
    local best, facing = -1, FACING[1]
    for _, a in ipairs(FACING) do
        local room = 1
        for way = -1, 1, 2 do
            local dx, dy = math.cos(a + way * turn) * r, math.sin(a + way * turn) * r
            local x, y = cx + dx, cy + dy
            if x < p.x + 14 or x > p.x + p.w - 14 or y < p.y + 14 or y > p.y + p.h - 14 then room = -1
            elseif room >= 0 then room = math.min(room, clearance(grid, gx, gy, dx / cs, dy / cs)) end
        end
        if room > best + 0.05 then best, facing = room, a end
    end
    return r, facing + turn, facing - turn
end
-- slop grows the rect on every side, for generous touch targets
function Layout.hit(r, x, y, slop)
    slop = slop or 0
    return x >= r.x - slop and x <= r.x + r.w + slop
       and y >= r.y - slop and y <= r.y + r.h + slop
end

return Layout

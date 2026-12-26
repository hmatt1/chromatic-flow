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

-- Home: a header, the levels or the boards of the sandbox, and two tabs near the thumb.
-- Settings, which has the help too, uses the same header.
local ACROSS = 5
local function homeScreen(L)
    local small = L.sh < 700
    local margin = small and 15 or 18
    local w = math.min(L.sw, 460) - margin * 2
    local x, top = (L.sw - w) / 2, small and 52 or 56
    local nav = small and 56 or 60
    local bottom = L.sh - nav
    L.homeTop = top
    L.games = rect(x - margin + 4, (top - 48) / 2, 96, 48, "exit")
    L.back = rect(x - margin + 8, (top - 48) / 2, 48, 48, "levels")
    L.gear = rect(x + w + margin - 56, (top - 48) / 2, 48, 48, "settings")
    local navH = small and 44 or 46
    L.nav = rect(x, bottom + 4, w, navH, "nav")
    L.tabs = { rect(x, bottom + 4, w / 2, navH, "tab_levels"), rect(x + w / 2, bottom + 4, w / 2, navH, "tab_sandbox") }

    -- Two rows to a chapter, under its name
    local label, between, gap, across = small and 20 or 24, small and 4 or 8, 4, small and 5 or 6
    local chapters = #Levels.CHAPTERS
    local per = Levels.PER_CHAPTER
    local rows = per / ACROSS
    local fixed = chapters * (label + (rows - 1) * gap) + (chapters - 1) * between
    local th = math.min(54, (bottom - top - 4 - fixed) / (chapters * rows))
    local tw = (w - across * (ACROSS - 1)) / ACROSS
    local block = label + rows * th + (rows - 1) * gap + between
    local y = top + math.max(0, (bottom - top - 4 - (chapters * block - between)) / 2)
    L.levels, L.chapters = {}, {}
    for c = 1, chapters do
        L.chapters[c] = rect(x, y, w, label, Levels.CHAPTERS[c])
        for i = 0, per - 1 do
            L.levels[(c - 1) * per + i + 1] = rect(x + (i % ACROSS) * (tw + across),
                y + label + math.floor(i / ACROSS) * (th + gap), tw, th, "level_" .. (c - 1) * per + i + 1)
        end
        y = y + block
    end

    -- The player's own board, and the examples in two columns
    local own = small and 64 or 80
    L.boards = { rect(x, top + 8, w, own, "open_mine") }
    L.examples = rect(x, top + own + 20, w, 24, "examples")
    y = L.examples.y + 28
    local step = math.min(64, (bottom - 6 - y) / math.ceil(#Examples.LIST / 2))
    for i, e in ipairs(Examples.LIST) do
        L.boards[i + 1] = rect(x + (i % 2 == 0 and (w + 8) / 2 or 0), y + math.floor((i - 1) / 2) * step, (w - 8) / 2, step - 8, "open_" .. e.id)
    end

    local row = small and 48 or 52
    L.toggles = {}
    for i, id in ipairs({ "toggle_sound", "toggle_shapes", "toggle_calm" }) do
        L.toggles[i] = rect(x, top + 4 + (i - 1) * row, w, row, id)
    end
    y = top + 4 + 3 * row + (small and 8 or 20)
    L.helpTitle = rect(x, y, w, 24, "helpTitle")
    L.helpTabs = {
        rect(x, y + 28, (w - 8) / 2, 44, "help_controls"),
        rect(x + (w + 8) / 2, y + 28, (w - 8) / 2, 44, "help_pieces"),
    }
    L.helpRows = rect(x, y + 80, w, math.min(6 * 64, L.sh - 8 - y - 80), "helpRows")
end

-- The card about rings that flash
local function cardPanel(L)
    local w, h = math.min(L.sw - 40, 320), 262
    local x, y = (L.sw - w) / 2, math.max(8, (L.sh - h) / 2)
    L.card = rect(x, y, w, h, "card")
    L.cardBoard = rect(x + 20, y + 24, w - 40, 96, "cardBoard")
    L.cardClose = rect(x + 20, y + h - 66, w - 40, 50, "card_close")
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

    L.home = rect(L.margin + 8, 4, 48, 48, "home")
    L.reset = rect(sw - L.margin - 56, 4, 48, 48, "reset")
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
    local bw = math.min(sw - 32, 360)
    local bx, by = (sw - bw) / 2, L.dock.y + 62
    L.confirm = { rect(bx, by, bw / 2 - 4, 50, "cancel"), rect(bx + bw / 2 + 4, by, bw / 2 - 4, 50, "reset_yes") }
    if types then
        L.hint = rect(x + #slots * slotW, L.dock.y + 14, slotW, 92, "hint")
        L.won = { rect(bx, by, bw * 0.4 - 4, 50, "stay"), rect(bx + bw * 0.4 + 4, by, bw * 0.6 - 4, 50, "next") }
    end

    -- Whole board visible at this cell size
    L.fitCell = math.min(L.play.w / gridW, L.play.h / gridH)

    homeScreen(L)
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
    local r = math.max(cs * 0.94, 48) + 6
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

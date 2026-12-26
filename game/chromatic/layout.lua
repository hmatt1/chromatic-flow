-- Screen geometry for Chromatic Flow. Pure functions, no LÖVE calls.
-- The scene hit-tests against these rects and the renderer draws them, so
-- what you see and what you can touch can't drift apart.

local Examples = require "game.chromatic.examples"

local Layout = {}

Layout.HUD_H    = 64
Layout.DOCK_H   = 138
Layout.CELL_MAX = 72
Layout.MAX_W    = 560    -- controls stay together on wide screens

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
    L.examplesList[#L.examplesList + 1] = rect(ix, y + h - 58, iw, 46, "resume")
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
    local hh = math.min(L.sh - 16, 452)
    L.helpPanel = rect(x, (L.sh - hh) / 2, w, hh, "helpPanel")
    L.helpClose = rect(ix, L.helpPanel.y + hh - 66, iw, 50, "help_close")
end

function Layout.compute(sw, sh, gridW, gridH)
    -- A phone on its side leaves no room for the board, so the player is asked to turn it
    local turned = sw > sh and sh < 480
    -- A sliver of a desktop window still needs a play area with positive size
    sh = math.max(sh, Layout.HUD_H + Layout.DOCK_H + 80)
    local L = { sw = sw, sh = sh, turned = turned }
    L.margin = math.max(0, (sw - Layout.MAX_W) / 2)
    L.hud  = rect(0, 0, sw, Layout.HUD_H, "hud")
    L.dock = rect(0, sh - Layout.DOCK_H, sw, Layout.DOCK_H, "dock")
    L.play = rect(0, Layout.HUD_H, sw, sh - Layout.HUD_H - Layout.DOCK_H, "play")

    L.pause = rect(L.margin + 8, 8, 48, 48, "pause")
    L.examples = rect(sw - L.margin - 56, 8, 48, 48, "examples")

    -- Tray slots (shown when nothing is selected)
    L.tray = {}
    local pad = L.margin + 6
    local slotW = (sw - pad * 2) / #Layout.TRAY_TYPES
    for i, t in ipairs(Layout.TRAY_TYPES) do
        local r = rect(pad + (i - 1) * slotW, L.dock.y + 14, slotW, 92, "tray_" .. t)
        r.type = t
        L.tray[i] = r
    end

    -- Whole board visible at this cell size
    L.fitCell = math.min(L.play.w / gridW, L.play.h / gridH)

    pausePanel(L)
    examplesPanel(L)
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
--      flip (BOOSTER: side light from the other side), look (WALL: steel or glass), delete
local FLEX = { rotate = true, flip = true, look = true }       -- these share the width that is left
function Layout.inspectorButtons(L, objType)
    if objType == "ORB" then return orbButtons(L) end
    local ids = {}
    if objType == "SOURCE" then
        ids = { "color_R", "color_G", "color_B", "rotate", "delete" }
    elseif objType == "WALL" then
        ids = { "look", "delete" }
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

-- slop grows the rect on every side, for generous touch targets
function Layout.hit(r, x, y, slop)
    slop = slop or 0
    return x >= r.x - slop and x <= r.x + r.w + slop
       and y >= r.y - slop and y <= r.y + r.h + slop
end

return Layout

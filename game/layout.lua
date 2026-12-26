-- Screen geometry for Chromatic Flow. Pure functions, no LÖVE calls.
-- The scene hit-tests against these rects and the renderer draws them, so
-- what you see and what you can touch can't drift apart.

local Examples = require "game.examples"
local Levels   = require "game.level_book"
local TurnArrow = require "game.turn_arrow"

local Layout = {}

Layout.HUD_H    = 56
Layout.DOCK_H   = 96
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
    L.back = rect(x - margin + 8, (top - 48) / 2, 48, 48, "levels")
    L.build = rect(x + w - 110, (top - 44) / 2, 110, 44, "build")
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

-- types: the pieces in the tray of a level, which also has hints; nil in the sandbox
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
    L.hint = types and rect(L.reset.x - 48, 4, 48, 48, "hint") or nil
    L.about = rect(L.margin + 64, 4, sw - L.margin * 2 - 128, 48, "about")     -- the name of an example

    -- Tray slots (shown when nothing is selected)
    L.tray = {}
    local pad = L.margin + 6
    local slots = types or Layout.TRAY_TYPES
    local n = #slots
    local slotW = (sw - pad * 2) / n
    if types then slotW = math.min(slotW, 84) end
    local x = (sw - n * slotW) / 2
    for i, t in ipairs(slots) do
        local r = rect(x + (i - 1) * slotW, L.dock.y + 8, slotW, 80, "tray_" .. t)
        r.type = t
        L.tray[i] = r
    end
    local bw = math.min(sw - 32, 360)
    local bx, by = (sw - bw) / 2, L.dock.y + 38
    L.confirm = { rect(bx, by, bw / 2 - 4, 50, "cancel"), rect(bx + bw / 2 + 4, by, bw / 2 - 4, 50, "reset_yes") }
    if types then
                L.won = { rect(bx, by, bw * 0.4 - 4, 50, "stay"), rect(bx + bw * 0.4 + 4, by, bw * 0.6 - 4, 50, "next") }
    end

    -- Whole board visible at this cell size
    L.fitCell = math.min(L.play.w / gridW, L.play.h / gridH)

    homeScreen(L)
    cardPanel(L)
    return L
end

-- ?? The grip ?????????????????????????????????????????????????????????????????

-- What a selected piece can be changed with sits on the frame around it and just outside, in
-- the gaps between pieces, so that it hides nothing that a player wants to watch: on every side
-- of an Orb a mark, open outwards or closed; on the side of a Boost that has the bolt a mark
-- pointing across; two arrows to turn a piece; and the three colors of a Source. A Mirror and a
-- Block need none, a tap on them is enough. What can be touched is much larger than what shows.
--
-- The arrows sit on the diagonals, where no beam runs, on the side of the piece where they are
-- furthest from other pieces and rings, above it if that makes no difference.
--
-- Where there is no room for all of it, at an edge or on a board seen from far away, it goes
-- around a larger copy of the piece next to it.
local FACING = { -math.pi / 2, math.pi / 2, 0, math.pi }
local ANGLE  = { N = -math.pi / 2, E = 0, S = math.pi / 2, W = math.pi }
local SMALLEST = 34                       -- cells smaller than this always get the copy
Layout.FRAME = 0.51                       -- half the size of the frame, in cells
Layout.SWATCH = 19                        -- size of a color
local COPY_CELL = 64                      -- the copy has the controls of a cell this big
Layout.COPY, Layout.COPY_RIM = 52, 84     -- size of the copy, and the radius of the disc it is on
local COPY_AWAY = 128

-- How far a point, in cells from the middle of (gx, gy), is from anything else on the board:
-- 1 at most, which means that it touches nothing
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

local function handle(g, id, a, out)
    g.handles[#g.handles + 1] = { id = id, a = a, x = g.x + math.cos(a) * out, y = g.y + math.sin(a) * out }
end

local function addHandles(g, cell, facing)
    g.handles = {}
    if cell.type == "ORB" then
        for _, f in ipairs({ "N", "E", "S", "W" }) do handle(g, "out_" .. f, ANGLE[f], g.h + 14) end
    elseif cell.type == "BOOSTER" then
        handle(g, "bolt", ANGLE[cell.config.feedFace], g.h + 14)
    elseif cell.type == "SOURCE" then
        handle(g, "color_R", facing + math.pi * 4 / 3, g.reach)
        handle(g, "color_G", facing + math.pi, g.reach)
        handle(g, "color_B", facing + math.pi * 2 / 3, g.reach)
    end
end

local function within(p, x, y, m)
    return x >= p.x + m and x <= p.x + p.w - m and y >= p.y + m and y <= p.y + p.h - m
end

-- The grip of the piece at a cell, or nil if it has none or can't be seen:
-- x, y: its middle. cs: the size of its cell. h: from there to its frame. r: radius of the
-- circle the arrows are on. cw, ccw: the angles of the clockwise and the counterclockwise one,
-- nil without arrows. handles: { id, a, x, y }, with the ids out_N/E/S/W, bolt and color_R/G/B;
-- x, y is where a finger is best put. reach: how far out the colors are. copy: is it around a copy?
function Layout.grip(L, cam, grid, gx, gy)
    local cell = grid:get(gx, gy)
    if not cell or cell.type == "MIRROR" or cell.type == "WALL" then return nil end
    local cs, p, turn = cam.cs, L.play, math.pi / 4
    local cx, cy = cam.x + (gx - 0.5) * cs, cam.y + (gy - 0.5) * cs
    if not within(p, cx, cy, 0) then return nil end

    local g = { x = cx, y = cy, cs = cs, h = cs * Layout.FRAME, r = math.max(cs * 0.94, 48) + 6, reach = math.max(cs * 1.04, 60), copy = false }
    local best, facing = -1, nil
    if cs >= SMALLEST then
        for _, a in ipairs(FACING) do
            local room = 1
            for way = -1, 1, 2 do
                if cell.type ~= "ORB" then
                    -- All along the arrow, from its tail to its tip
                    for _, off in ipairs({ -TurnArrow.BACK, 0, TurnArrow.TIP }) do
                        local at = a + way * (turn + off)
                        local dx, dy = math.cos(at) * g.r, math.sin(at) * g.r
                        if not within(p, cx + dx, cy + dy, 10) then room = -1
                        elseif room >= 0 then room = math.min(room, clearance(grid, gx, gy, dx / cs, dy / cs)) end
                    end
                end
            end
            addHandles(g, cell, a)
            if cell.type == "BOOSTER" then         -- it needs room on every side, for when it is turned
                for _, f in pairs(ANGLE) do handle(g, "bolt", f, g.h + 14) end
            end
            for _, h in ipairs(g.handles) do
                local colors = cell.type == "SOURCE"
                if not within(p, h.x, h.y, colors and Layout.SWATCH / 2 + 4 or 4) then room = -1
                elseif colors and room >= 0 then room = math.min(room, clearance(grid, gx, gy, (h.x - cx) / cs, (h.y - cy) / cs)) end
            end
            if room > best + 0.05 then best, facing = room, a end
        end
    end
    if not facing then
        local rim = Layout.COPY_RIM + 12
        local above = cy - p.y > p.y + p.h - cy
        g.copy, facing = true, FACING[1]
        g.x = math.max(p.x + rim, math.min(p.x + p.w - rim, cx))
        g.y = math.max(p.y + rim, math.min(p.y + p.h - rim, cy + (above and -COPY_AWAY or COPY_AWAY)))
        g.cs, g.h, g.r, g.reach = COPY_CELL, COPY_CELL * Layout.FRAME, 55, 60
    end
    if cell.type ~= "ORB" then g.cw, g.ccw = facing + turn, facing - turn end
    addHandles(g, cell, facing)
    return g
end

-- The handle at a point, and how far off the finger is; nil if there is none. A side of the
-- frame is touched anywhere between its two diagonals, from inside the frame to well outside.
-- The bolt can be touched where it is and where it would go. squarely: only right on the mark,
-- because something else is there too.
local TOUCH_WIDTH, TOUCH_COLOR = 24, 24
function Layout.handleAt(g, x, y, squarely)
    local near, id = math.huge, nil
    for _, h in ipairs(g.handles) do
        local d = math.huge
        if h.id:find("^color") then
            d = math.sqrt((h.x - x) ^ 2 + (h.y - y) ^ 2)
            if d > (squarely and Layout.SWATCH / 2 or TOUCH_COLOR) then d = math.huge end
        else
            local ux, uy = math.cos(h.a), math.sin(h.a)
            local out, across = (x - g.x) * ux + (y - g.y) * uy, math.abs((y - g.y) * ux - (x - g.x) * uy)
            if h.id == "bolt" then out = math.abs(out) end
            local furthest = squarely and g.h + 9 or h.id == "bolt" and g.h + 27 or g.h + 48
            if out >= math.max(16, g.cs * 0.36) and out <= furthest and across <= math.min(out, TOUCH_WIDTH) then d = across end
        end
        if d < near then near, id = d, h.id end
    end
    return id, near
end

-- The grip on the screen now. It stays as it was while a finger is working it.
function Layout.gripOf(view)
    local held = view.turn or view.adjust
    if held then return held.grip end
    local s = view.selected
    if not s or view.drag or view.level and view.level.fixed[s.x .. "," .. s.y] then return nil end
    return Layout.grip(view.layout, view.cam, view.grid, s.x, s.y)
end

-- slop grows the rect on every side, for generous touch targets
function Layout.hit(r, x, y, slop)
    slop = slop or 0
    return x >= r.x - slop and x <= r.x + r.w + slop
       and y >= r.y - slop and y <= r.y + r.h + slop
end

return Layout

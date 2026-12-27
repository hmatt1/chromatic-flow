-- Screen geometry for Chromatic Flow. Pure functions, no LÖVE calls.
-- The scene hit-tests against these rects and the renderer draws them, so
-- what you see and what you can touch can't drift apart.

local Levels   = require "game.level_book"
local Haptics = require "game.haptics"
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

local function around(x, y, w, h, id) return rect(x - w / 2, y - h / 2, w, h, id) end

-- The middle of the bin, which is in the place of the tray while a piece of the board is in the hand
function Layout.bin(L) return L.sw / 2, L.dock.y + 46 end

-- How long whatever comes takes to be all there, and whatever goes to be gone. Nobody ever waits for
-- it: what comes can be touched in its first frame, and both do most of their way at once. With
-- reduced motion it is only just not a jump.
function Layout.fade(view, leaving) return view.prefs and view.prefs.calm and 0.08 or leaving and 0.10 or 0.12 end
function Layout.ease(t) return 1 - (1 - t) ^ 3 end

-- The menus. Most of it hangs on the height, so that they look the same on every phone.
-- The one for haptics only where there are any
local function toggles()
    if Haptics.available() then return { "toggle_sound", "toggle_haptics", "toggle_shapes", "toggle_calm" } end
    return { "toggle_sound", "toggle_shapes", "toggle_calm" }
end
local MENU_W = 460
local function menus(L)
    local w, h, cx = math.min(L.sw, MENU_W), L.sh, L.sw / 2
    local left, right = cx - w / 2, cx + w / 2
    L.back, L.gear = around(left + 32, 28, 48, 48, "back"), around(right - 32, 28, 48, 48, "settings")

    -- The title: the name, the puzzle the player was at, and under it the way back to it between two doors
    L.name = { x = cx, y = h * 0.145 }
    L.door = around(cx, h * 0.515, w - 64, h * 0.38, "door")
    -- These never change places. The last one is empty until the sandbox is earned
    local low, aside = h * 0.86, w * 0.32
    L.levels, L.resume = around(cx - aside, low, 88, 88, "levels"), around(cx, low, 84, 84, "resume")
    L.other = around(cx + aside, low, 70, 70, "other")

    -- One chapter: its ten levels in a circle around the board of the one at the top, where the arrow is
    local r = math.min(w * 0.374, h * 0.24)
    local y = h * 0.50
    L.dial = { x = cx, y = y, r = r }
    L.chapterName = { x = cx, y = h * 0.145 }
    L.chapters = {}
    local middle = math.min(144, 2 * (r * 0.809 - 26))
    L.middle = around(cx, y, middle, middle, "middle")
    for i = 1, #Levels.CHAPTERS do L.chapters[i] = around(cx + (i - 3) * 48, h * 0.86, 48, 56, "chapter_" .. i) end

    -- A little below the middle, where a thumb is
    local ids = toggles()
    local n, step = #ids, math.min(88, h * 0.115)
    L.toggles = {}
    for i, id in ipairs(ids) do L.toggles[i] = around(cx, h * 0.54 + (i - (n + 1) / 2) * step, 264, step, id) end
end

-- Level i of the circle when at is the one at the top: its middle, and which way that is from the middle of the circle
local PER = Levels.PER_CHAPTER
function Layout.ring(L, at, i)
    local c, a = L.dial, -math.pi / 2 + 2 * math.pi * (i - at) / PER
    return c.x + c.r * math.cos(a), c.y + c.r * math.sin(a), a
end

-- Is a point on the circle, where a finger turns it? And which level is there
local RIM = 33
function Layout.onDial(L, x, y)
    return math.abs(math.sqrt((x - L.dial.x) ^ 2 + (y - L.dial.y) ^ 2) - L.dial.r) <= RIM
end
function Layout.ringAt(L, at, x, y)
    for i = 1, PER do
        local rx, ry = Layout.ring(L, at, i)
        if math.sqrt((rx - x) ^ 2 + (ry - y) ^ 2) <= RIM then return around(rx, ry, 50, 50, "ring_" .. i) end
    end
end

-- The glass that asks before a reset. It holds two boards to choose from: as it is, and as it would be
local function modals(L)
    local w, bottom, cx = math.min(350, L.sw - 40), math.floor(L.sh * 0.72 + 0.5), L.sw / 2
    local half, tall = (w - 60) / 2, 164
    L.ask = { panel = rect(cx - w / 2, bottom - tall - 48, w, tall + 48, "panel") }
    local y = L.ask.panel.y + 24 + tall / 2
    L.ask[1], L.ask[2] = around(cx - half / 2 - 7, y, half, tall, "cancel"), around(cx + half / 2 + 7, y, half, tall, "reset_yes")
end

-- types: the pieces in the tray of a level, which also has hints; nil in the sandbox. own: those of the sandbox, if
-- not all of them are there yet
function Layout.compute(sw, sh, gridW, gridH, types, own)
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

    -- Tray slots. In a level there is a number under each piece
    L.tray = {}
    local pad = L.margin + 6
    local slots = types or own or Layout.TRAY_TYPES
    local n = #slots
    local slotW = (sw - pad * 2) / n
    if types or own then slotW = math.min(slotW, 84) end
    local x = (sw - n * slotW) / 2
    for i, t in ipairs(slots) do
        local r = rect(x + (i - 1) * slotW, L.dock.y + (types and -4 or 8), slotW, types and 86 or 80, "tray_" .. t)
        r.type = t
        L.tray[i] = r
    end
    -- Solved: the way on, large and in the middle, where a thumb is. The tray makes room for it to both sides
    if types then
        L.next = around(sw / 2, L.strip.y + (L.strip.h + L.dock.h) / 2, 96, 96, "next")
        local left = math.ceil(n / 2)
        local gap = math.max(L.next.w, math.min(150, sw - pad * 2 - 2 * left * 46))
        local wide = math.min(slotW, (sw - pad * 2 - gap) / 2 / left)
        for i, r in ipairs(L.tray) do
            local on = i <= left and left or n - left
            local middle = sw / 2 + (i <= left and -1 or 1) * (gap / 2 + math.min(wide * left, (sw / 2 - pad - gap / 2)) / 2)
            r.x0, r.w0, r.w1 = r.x, r.w, wide
            r.x1 = middle + ((i <= left and i or i - left) - 1 - on / 2) * wide
        end
    end

    -- Whole board visible at this cell size
    L.fitCell = math.min(L.play.w / gridW, L.play.h / gridH)

    menus(L)
    modals(L)
    return L
end

-- ?? The grip ?????????????????????????????????????????????????????????????????

-- What a selected piece can be changed with sits on the frame around it and just outside, in
-- the gaps between pieces, so that it hides nothing that a player wants to watch: on every side
-- of an Orb a mark, open outwards or closed; on the side of a Boost that has the bolt a mark
-- pointing across; two arrows to turn a piece; and the three colors of a Source. A Mirror and a
-- Block need none, a tap on them is enough. What can be touched is much larger than what shows. An Orb
-- can't be turned, so all of it and the space around it belong to its four sides, see Layout.sideAt.
--
-- The arrows sit on the diagonals, where no beam runs, on the side of the piece where they are
-- furthest from other pieces and rings, above it if that makes no difference.
--
-- A finger needs 44 points. Next to another piece there is less, but always a circle of 32
-- around the middle of a mark that is the mark's alone. Where there is no room for that, at an
-- edge, in a crowd or on a board seen from far away, it all goes around a larger copy of the
-- piece, put where it hides the least.
local FACING = { -math.pi / 2, math.pi / 2, 0, math.pi }
local ANGLE  = { N = -math.pi / 2, E = 0, S = math.pi / 2, W = math.pi }
local SMALLEST = 34                       -- cells smaller than this always get the copy
Layout.FRAME = 0.51                       -- half the size of the frame, in cells
Layout.SWATCH = 24                        -- size of a color
Layout.CLEAR = 16                         -- this near to the middle of a mark, a touch is always the mark's
local KEEP = 6.5                          -- and this near to the middle of another piece, always that piece's
local MARK_WIDE, MARK_DEEP = 24, 9        -- size of the marks on the frame
local MARK_OUT, MARK_NEAR = 31.5, 26      -- how far from the middle of the piece they are at least: alone, and in a crowd
local ARROW_OUT = 60                      -- the radius for the arrows that leaves room for the bolt between them
local EDGE = 20                           -- the middle of a mark is this far from the edge of the screen
local OVERLAP = 0.32                      -- an arrow nearer than this to the middle of another piece, in cells, would cover it
local COPY_CELL = 60                      -- the copy has the controls of a cell this big
Layout.COPY = 52                          -- size of the copy
local COPY_RIM = { ORB = 52, PRISM = 74, BOOSTER = 74, SOURCE = 78 }   -- the radius of the disc it is on

-- Everything else within two cells of (gx, gy), from its middle, in points
local function neighbors(grid, gx, gy, cs)
    local out = { beside = false }
    for y = -2, 2 do
        for x = -2, 2 do
            if (x ~= 0 or y ~= 0) and (grid:get(gx + x, gy + y) or grid:getHole(gx + x, gy + y)) then
                out[#out + 1] = { x = x * cs, y = y * cs }
                out.beside = out.beside or math.abs(x) + math.abs(y) == 1
            end
        end
    end
    return out
end

local function clearance(others, x, y)
    local best = math.huge
    for _, o in ipairs(others) do best = math.min(best, math.sqrt((o.x - x) ^ 2 + (o.y - y) ^ 2)) end
    return best
end

-- How far out the marks on the frame are; nil if they have no room. The one of a bolt is a
-- little further out, clear of its cap; the one of a side leaves the opening of a ring free
local function markOut(cs, beside, boost)
    local out = cs * Layout.FRAME + (boost and 4 or 2.5)
    if not beside then return math.max(MARK_OUT, out) end
    out = math.min(out, cs - Layout.CLEAR - KEEP, boost and out or math.max(MARK_NEAR, cs * 0.6 - MARK_DEEP / 2))
    return out >= MARK_NEAR and out or nil
end

local function handle(g, id, a, out, w, d)
    g.handles[#g.handles + 1] = { id = id, a = a, x = g.x + math.cos(a) * out, y = g.y + math.sin(a) * out, w = w, d = d }
end

local function addHandles(g, cell, facing)
    g.handles = {}
    if cell.type == "ORB" then
        for _, f in ipairs({ "N", "E", "S", "W" }) do handle(g, "out_" .. f, ANGLE[f], g.mark, MARK_WIDE, MARK_DEEP) end
    elseif cell.type == "BOOSTER" then
        handle(g, "bolt", ANGLE[cell.config.feedFace], g.mark, MARK_WIDE, MARK_DEEP)
    elseif cell.type == "SOURCE" then
        handle(g, "color_R", facing + math.pi * 4 / 3, g.reach, Layout.SWATCH, Layout.SWATCH)
        handle(g, "color_G", facing + math.pi, g.reach, Layout.SWATCH, Layout.SWATCH)
        handle(g, "color_B", facing + math.pi * 2 / 3, g.reach, Layout.SWATCH, Layout.SWATCH)
    end
end

local function within(p, x, y, m)
    return x >= p.x + m and x <= p.x + p.w - m and y >= p.y + m and y <= p.y + p.h - m
end

-- The board as it was when the grip was last worked out: which squares are taken, and by what
-- doesn't matter. Looking whether it is still the same makes no garbage.
local board = { grid = nil, w = 0, h = 0, cells = {}, n = 0, x = {}, y = {}, rings = 0 }    -- x, y: first the rings, then the pieces
local function boardChanged(grid)
    local rings, n = grid:getHoles(), 0
    if board.grid ~= grid or board.w ~= grid.gridW or board.h ~= grid.gridH or board.rings ~= #rings then return true end
    for i = 1, #rings do
        if rings[i].x ~= board.x[i] or rings[i].y ~= board.y[i] then return true end
    end
    for key in pairs(grid.cells) do
        if not board.cells[key] then return true end
        n = n + 1
    end
    return n ~= board.n
end
local function readBoard(grid)
    board.grid, board.w, board.h, board.cells, board.n, board.x, board.y = grid, grid.gridW, grid.gridH, {}, 0, {}, {}
    local x, y = board.x, board.y
    for i, ring in ipairs(grid:getHoles()) do x[i], y[i] = ring.x, ring.y end
    board.rings = #x
    for key in pairs(grid.cells) do
        local gx, gy = key:match("^(-?%d+),(-?%d+)$")
        board.cells[key], board.n = true, board.n + 1
        x[#x + 1], y[#y + 1] = tonumber(gx), tonumber(gy)
    end
end

-- Where the copy goes: beside the board if it can, or else over as few pieces and rings as
-- possible, and not in the way of the light to and from the piece itself. Only the places of
-- things count, not their light, so that it stays where it is while the piece is changed.
local SPOTS_X, SPOTS_Y = 5, 9
local HIDES, IN_THE_WAY = 8, 6            -- what a hidden thing counts, and the piece's own row and column

-- What is wrong with a spot, all in all; how many things it hides; and how much it is in the way of the piece itself
local function spotCost(cam, gx, gy, x, y, rim)
    local cs = cam.cs
    local cx, cy = cam.x + (gx - 0.5) * cs, cam.y + (gy - 0.5) * cs
    local far, body = math.sqrt((x - cx) ^ 2 + (y - cy) ^ 2), cs * 0.4
    local cost, hidden, way = far * 0.006, 0, 0
    for i = 1, #board.x do
        local tx, ty = board.x[i], board.y[i]
        if tx ~= gx or ty ~= gy then
            -- How much of the thing is under the disc, 0 to 1
            local d = math.sqrt((cam.x + (tx - 0.5) * cs - x) ^ 2 + (cam.y + (ty - 0.5) * cs - y) ^ 2)
            if d < rim + body then cost = cost + math.min(1, (rim + body - d) / (2 * body)) end
            if d < rim then hidden = hidden + 1 end
        end
    end
    local w = math.max(0, math.min(cam.x + board.w * cs, x + rim) - math.max(cam.x, x - rim))
    local h = math.max(0, math.min(cam.y + board.h * cs, y + rim) - math.max(cam.y, y - rim))
    cost = cost + 1.5 * w * h / (4 * rim * rim)
    if w > 0 and h > 0 and (math.abs(x - cx) < rim or math.abs(y - cy) < rim) then way = IN_THE_WAY end
    if far < rim + cs * 0.6 then way = 100 end                          -- never over the piece itself
    return cost + hidden * HIDES + way, hidden, way
end

-- The middle of the disc can be from x0 to x1 and y0 to y1: all that can be touched is on the board's part of the screen
local function spotRange(p, rim)
    local mx, my = math.min(p.w / 2, math.max(rim + 4, 64)), math.min(p.h / 2, math.max(rim + 4, 64))
    return p.x + mx, p.x + p.w - mx, p.y + my, p.y + p.h - my
end

-- Once found, the copy goes along with its piece when the board is moved or zoomed, until there is
-- no room on that side: it would be in the way of the piece, or hide more than one thing more.
-- dx, dy: from the piece, in cells
local spot = { dx = nil, dy = nil, hidden = 0, way = 0 }
local function copySpot(p, cam, gx, gy, cx, cy, rim)
    local x0, x1, y0, y1 = spotRange(p, rim)
    if spot.dx then
        local x = math.max(x0, math.min(x1, cx + spot.dx * cam.cs))
        local y = math.max(y0, math.min(y1, cy + spot.dy * cam.cs))
        local _, hidden, way = spotCost(cam, gx, gy, x, y, rim)
        if hidden <= spot.hidden + 1 and way <= spot.way then return x, y end
    end
    local best, bx, by = math.huge, x0, y0
    for j = 0, SPOTS_Y - 1 do
        for i = 0, SPOTS_X - 1 do
            local x, y = x0 + (x1 - x0) * i / (SPOTS_X - 1), y0 + (y1 - y0) * j / (SPOTS_Y - 1)
            local cost, hidden, way = spotCost(cam, gx, gy, x, y, rim)
            if cost < best - 1e-6 then best, bx, by, spot.hidden, spot.way = cost, x, y, hidden, way end
        end
    end
    spot.dx, spot.dy = (bx - cx) / cam.cs, (by - cy) / cam.cs
    return bx, by
end

-- The grip of the piece at a cell, or nil if it has none or can't be seen:
-- x, y: its middle. cs: the size of its cell. h: from there to its frame. mark: to the middle of
-- the marks on it. sides: is it an Orb's? r: radius of the circle the arrows are on. cw, ccw: the angles of the
-- clockwise and the counterclockwise one, nil without arrows. handles: { id, a, x, y, w, d },
-- with the ids out_N/E/S/W, bolt and color_R/G/B; x, y is the middle of its mark, w and d how
-- wide and deep that is. reach: how far out the colors are. copy: is it around a copy? rim: the
-- radius of the disc that one is on.
local function makeGrip(p, cam, grid, cell, gx, gy)
    local cs, turn = cam.cs, math.pi / 4
    local cx, cy = cam.x + (gx - 0.5) * cs, cam.y + (gy - 0.5) * cs
    if not within(p, cx, cy, 0) then return nil end

    local orb, boost, source = cell.type == "ORB", cell.type == "BOOSTER", cell.type == "SOURCE"
    local g = { x = cx, y = cy, cs = cs, h = cs * Layout.FRAME, r = math.max(cs * 0.94 + 6, boost and ARROW_OUT or 54),
        reach = math.max(cs * 1.04, 60), copy = false, sides = orb }
    local best, facing = -1, nil
    local others = cs >= SMALLEST and neighbors(grid, gx, gy, cs)
    g.mark = others and markOut(cs, others.beside, boost)
    if others and (g.mark or not (orb or boost)) then
        for _, a in ipairs(FACING) do
            local room = 1
            if not orb then
                for way = -1, 1, 2 do
                    -- All along the arrow, from its tail to its tip
                    for _, off in ipairs({ -TurnArrow.BACK, 0, TurnArrow.TIP }) do
                        local at = a + way * (turn + off)
                        local dx, dy = math.cos(at) * g.r, math.sin(at) * g.r
                        local clear = clearance(others, dx, dy)
                        if not within(p, cx + dx, cy + dy, off == 0 and EDGE or 10) or clear < OVERLAP * cs
                            or off == 0 and clear < Layout.CLEAR + KEEP then room = -1
                        elseif room >= 0 then room = math.min(room, clear / cs) end
                    end
                end
            end
            addHandles(g, cell, a)
            if boost then                          -- it needs room on every side, for when it is turned
                for _, f in pairs(ANGLE) do handle(g, "bolt", f, g.mark) end
            end
            for _, h in ipairs(g.handles) do
                local clear = source and clearance(others, h.x - cx, h.y - cy) or math.huge
                if not within(p, h.x, h.y, EDGE) or clear < Layout.CLEAR + KEEP then room = -1
                elseif room >= 0 then room = math.min(room, clear / cs) end
            end
            if room > best + 0.05 then best, facing = room, a end
        end
    end
    if not facing then
        g.copy, facing, g.rim = true, FACING[1], COPY_RIM[cell.type]
        g.x, g.y = copySpot(p, cam, gx, gy, cx, cy, g.rim)
        g.cs, g.h, g.r, g.reach = COPY_CELL, COPY_CELL * Layout.FRAME, ARROW_OUT, 60
        g.mark = markOut(COPY_CELL, false, boost)
    else spot.dx = nil end
    if not orb then
        g.cw, g.ccw = facing + turn, facing - turn
        g.arrowLong, g.arrowWide = (TurnArrow.BACK + TurnArrow.TIP) * g.r, TurnArrow.WIDE
    end
    addHandles(g, cell, facing)
    return g
end

-- This is asked for several times in every frame, so the answer is kept until something it
-- depends on is different. Whoever has the old one may go on using it: it isn't changed.
local kept = { x = nil, y = nil, key = nil, play = nil, camX = 0, camY = 0, cs = 0, type = nil, bolt = nil, grip = nil }
local function keyOf(x, y)
    if kept.x ~= x or kept.y ~= y then kept.x, kept.y, kept.key, kept.play, spot.dx = x, y, x .. "," .. y, nil, nil end
    return kept.key
end
function Layout.grip(L, cam, grid, gx, gy)
    local cell, k = grid.cells[keyOf(gx, gy)], kept
    if not cell or cell.type == "MIRROR" or cell.type == "WALL" then return nil end
    local bolt = cell.config.feedFace
    local changed = boardChanged(grid)
    if not changed and k.play == L.play and k.cs == cam.cs and k.camX == cam.x and k.camY == cam.y and k.type == cell.type and k.bolt == bolt then
        return k.grip
    end
    if changed then readBoard(grid) end
    if changed or k.play ~= L.play or k.type ~= cell.type then spot.dx = nil end        -- look for a place again
    k.play, k.cs, k.camX, k.camY, k.type, k.bolt = L.play, cam.cs, cam.x, cam.y, cell.type, bolt
    k.grip = makeGrip(L.play, cam, grid, cell, gx, gy)
    return k.grip
end

-- The side of an Orb that a finger means: the one in whose direction it is from the middle. The whole piece
-- counts, and the space around it to well outside of the marks. Right in the middle no side is meant.
-- other: how far the finger is from the middle of another piece or ring; outside of the Orb's own square
-- whatever is nearer has it, but for the circle that is the mark's alone.
local MIDDLE = 8
function Layout.sideAt(g, x, y, other)
    local dx, dy = x - g.x, y - g.y
    local far, across = math.sqrt(dx * dx + dy * dy), math.abs(dx) > math.abs(dy)
    if far < MIDDLE or far > g.mark + (g.copy and 29 or 46) then return nil end
    local ux, uy = across and (dx > 0 and 1 or -1) or 0, across and 0 or (dy > 0 and 1 or -1)
    local mark = math.sqrt((dx - ux * g.mark) ^ 2 + (dy - uy * g.mark) ^ 2)
    if other and other < mark and mark > Layout.CLEAR and math.max(math.abs(dx), math.abs(dy)) > g.h then return nil end
    return ux > 0 and "out_E" or ux < 0 and "out_W" or uy > 0 and "out_S" or "out_N"
end

-- The handle at a point, and how far off the finger is; nil if there is none. The bolt can be touched where
-- it is and where it would go. other: as above.
local TOUCH_WIDTH, TOUCH_COLOR = 24, 24
function Layout.handleAt(g, x, y, other)
    if g.sides then return Layout.sideAt(g, x, y, other), 0 end
    local near, id = math.huge, nil
    for _, h in ipairs(g.handles) do
        local d, mark = math.huge, math.sqrt((h.x - x) ^ 2 + (h.y - y) ^ 2)
        if h.id:find("^color") then
            if mark <= TOUCH_COLOR then d = mark end
        else
            local ux, uy = math.cos(h.a), math.sin(h.a)
            local out, across = math.abs((x - g.x) * ux + (y - g.y) * uy), math.abs((y - g.y) * ux - (x - g.x) * uy)
            mark = math.sqrt((out - g.mark) ^ 2 + across ^ 2)
            if out >= g.mark - Layout.CLEAR and out <= g.mark + 29 and across <= math.min(out, TOUCH_WIDTH) then d = across end
        end
        if other and other < mark and mark > Layout.CLEAR then d = math.huge end
        if d < near then near, id = d, h.id end
    end
    return id, near
end

-- The grip on the screen now. It stays as it was while a finger is working it.
function Layout.gripOf(view)
    local held = view.turn or view.adjust
    if held then return held.grip end
    local s = view.selected
    if not s or view.drag or view.level and view.level.fixed[keyOf(s.x, s.y)] then return nil end
    return Layout.grip(view.layout, view.cam, view.grid, s.x, s.y)
end

-- The way on from a level that is solved, or nil: it waits while the player has something in the hand
function Layout.nextOf(view)
    if not view.won or view.drag or view.turn or view.adjust then return nil end
    return view.layout.next
end

-- The tray goes aside for the way on, and comes back when something is changed. Never while a finger is on it
local ROOM = 0.14
function Layout.makeRoom(view, dt)
    local L = view.layout
    local to, at = view.won and 1 or 0, L.aside or 0
    if at == to or not L.next or view.pressed and view.pressed:find("^tray") then return end
    if view.won and view.won.quiet or view.prefs and view.prefs.calm then at = to end
    at = to > at and math.min(1, at + dt / ROOM) or math.max(to, at - dt / ROOM)
    L.aside = at
    local k = Layout.ease(at)
    for _, r in ipairs(L.tray) do r.x, r.w = r.x0 + (r.x1 - r.x0) * k, r.w0 + (r.w1 - r.w0) * k end
end

-- slop grows the rect on every side, for generous touch targets
function Layout.hit(r, x, y, slop)
    slop = slop or 0
    return x >= r.x - slop and x <= r.x + r.w + slop
       and y >= r.y - slop and y <= r.y + r.h + slop
end

return Layout

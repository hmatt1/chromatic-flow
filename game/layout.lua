-- Screen geometry for Chromatic Flow. Pure functions, no LÖVE calls.
-- The scene hit-tests against these rects and the renderer draws them, so
-- what you see and what you can touch can't drift apart.

local Levels   = require "game.level_book"
local Endless  = require "game.endless"
local Pages    = require "game.pages"
local Haptics = require "game.haptics"
local TurnArrow = require "game.turn_arrow"
local Dir     = require("game.objects").Dir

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
    -- In the settings there is a way on in the same place, to three words that lead out of the game
    L.info, L.pages = around(right - 32, 28, 48, 48, "about"), {}
    for i, page in ipairs(Pages.LIST) do L.pages[i] = around(cx, h * 0.50 + (i - (#Pages.LIST + 1) / 2) * 72, 200, 64, page.id) end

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
    local wide = math.min(48, w / (#Levels.CHAPTERS + 1))
    local function page(i) return around(cx, h * 0.86, wide, 56, "chapter_" .. i) end
    for i in ipairs(Levels.CHAPTERS) do L.chapters[i] = page(i) end
    L.endless = page(#Levels.CHAPTERS + 1)
    Layout.pages(L, true)
    -- There, in the place of the circle: the puzzle that waits, and under it a ring with a word for each difficulty
    L.waits = around(cx, y - r * 0.32, 148, 160, "middle")
    L.doors = {}
    local apart = w * 0.235
    for i, id in ipairs(Endless.IDS) do L.doors[i] = around(cx + (i - (#Endless.IDS + 1) / 2) * apart, y + r * 0.80 + 14, apart, 92, id) end

    -- A little below the middle, where a thumb is
    local ids = toggles()
    local n, step = #ids, math.min(88, h * 0.115)
    L.toggles = {}
    for i, id in ipairs(ids) do L.toggles[i] = around(cx, h * 0.54 + (i - (n + 1) / 2) * step, 264, step, id) end
end

-- The chapters in a row in the middle, and behind them, once they are there, the endless puzzles
function Layout.pages(L, endless)
    if not L.endless or L.endless.there == endless then return end
    L.endless.there, L.buttons = endless, nil            -- see screenButtons in scene.lua
    local n = #L.chapters + (endless and 1 or 0)
    local function put(r, i) r.x = L.dial.x + (i - (n + 1) / 2) * r.w - r.w / 2 end
    for i, r in ipairs(L.chapters) do put(r, i) end
    put(L.endless, #L.chapters + 1)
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
    sw, sh = math.max(sw, 200), math.max(sh, Layout.HUD_H + Layout.DOCK_H + 80)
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
    -- Past an endless puzzle: on the way to the ring in the middle, and far from the bulb and the reset, for nothing brings it back
    L.skip = types and around(sw / 2 - 62, 28, 48, 48, "skip") or nil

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

-- What a selected piece can be changed with sits on the frame around it and just outside: on every side
-- of an Orb a mark, open outwards or closed; on the side of a Boost that has the bolt a mark
-- pointing across; two arrows to turn a piece; and the three colors of a Light. A Mirror and a
-- Block need none, a tap on them is enough. What can be touched is much larger than what shows. An Orb
-- can't be turned, so all of it and the space around it belong to its four sides, see Layout.sideAt.
--
-- It is always at the piece itself, and never smaller than a finger needs, however small the squares are. What is
-- around the piece steps back instead, see grip.lua. The arrows find the side with the most room, the colors are
-- across from them. In a corner of the screen they share the part of the circle that is on it. Once they are
-- somewhere they stay there while the piece is turned and changed, and go along with it when the board is moved, also over the edge.
local FACING = { -math.pi / 2, math.pi / 2, 0, math.pi }            -- above comes first, if nothing else speaks for a side
local ANGLE  = { N = -math.pi / 2, E = 0, S = math.pi / 2, W = math.pi }
Layout.FRAME = 0.51                       -- half the size of the frame, in cells,
local FRAME_LEAST = 18                    -- and in points at least, if there are controls on it
Layout.SWATCH = 24                        -- size of a color
Layout.CLEAR = 16                         -- this near to the middle of a mark, a touch is always the mark's
local MARK_WIDE, MARK_DEEP = 24, 9        -- size of the marks on the frame
local MARK_OUT = 25                       -- how far from the middle of the piece they are at least,
local ARROW_OUT, BOLT_OUT = 52, 58        -- and the arrows; and with a bolt between them,
local COLOR_OUT, COLOR_APART = 56, 48     -- and the colors; and those from each other
local SECOND = 44                         -- where they don't fit next to the arrows: this far outside of them
local ARROWS_APART = 46                   -- where the arrows don't fit on any side they come closer, down to this
local EDGE, INSET = 20, 4                 -- the middle of a control is this far from the edge of the screen, and all of it this far
local FROM_ARROW = 40                     -- from the middle of a color to an arrow
local QUARTER = math.pi / 4

-- Half the size of the corners around a piece
function Layout.frame(cs, kind)
    return kind ~= "MIRROR" and kind ~= "WALL" and math.max(FRAME_LEAST, cs * Layout.FRAME) or cs * Layout.FRAME
end

-- How far a point is from the edge of a part of the screen, less than 0 outside
local function depth(p, x, y) return math.min(x - p.x, p.x + p.w - x, y - p.y, p.y + p.h - y) end

-- Where the middle of a piece would be if all of its square were on the screen: its arrows are on the side that is best there
local function inside(p, cs, cx, cy)
    local h = math.min(cs, p.w, p.h) / 2
    return math.max(p.x + h, math.min(p.x + p.w - h, cx)), math.max(p.y + h, math.min(p.y + p.h - h, cy))
end

-- How much room there is around an arrow, less than 0 if any of it would be cut off. a: its middle
local function arrowRoom(p, cx, cy, r, a, way)
    local function at(angle, rad) return depth(p, cx + math.cos(angle) * rad, cy + math.sin(angle) * rad) end
    local neck = a + way * (TurnArrow.TIP - TurnArrow.HEAD / r)
    return math.min(at(a, r) - EDGE, at(a - way * TurnArrow.BACK, r) - INSET, at(a + way * TurnArrow.TIP, r) - INSET,
        at(neck, r - TurnArrow.WIDE / 2) - INSET, at(neck, r + TurnArrow.WIDE / 2) - INSET)
end
local function arrowsRoom(p, cx, cy, r, facing, spread)
    return math.min(arrowRoom(p, cx, cy, r, facing + spread, 1), arrowRoom(p, cx, cy, r, facing - spread, -1))
end

-- How far an angle is off another one, 0 to pi
local function off(a, b) return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi) end

-- Red is always on the left, then green and blue, or at the top if they are below each other
local function inOrder(middle, step)
    local s, c = math.sin(middle), math.cos(middle)
    return math.abs(s) > 0.5 and (s > 0 and step or -step) or c > 0 and -step or step
end

-- Where the colors go: middle, the angle of the one in the middle, step, from there to the next, out, how far away, and
-- whether that is on the second circle. Across from the arrows if they can be, or a little further along
local ON_BEAM = 17                        -- a color nearer than this to the row or column of the Light would lie on its beam
local function placeColors(p, cx, cy, c, cs)
    local function room(middle, step, rad)
        local least = math.huge
        for i = -1, 1 do least = math.min(least, depth(p, cx + math.cos(middle + i * step) * rad, cy + math.sin(middle + i * step) * rad) - EDGE) end
        return least
    end
    local out, across, tail = math.max(COLOR_OUT, cs * 1.04), c.facing + math.pi, c.spread + TurnArrow.BACK
    for step = 60, 52, -4 do
        for more = 0, 60, 5 do
            for way = 1, more > 0 and -1 or 1, -2 do
                local middle, s = across + way * math.rad(more), math.rad(step)
                local free = off(middle + way * s, c.facing) - tail              -- from the outermost one to the arrow it comes near to
                if room(middle, s, out) >= 0 and 2 * out * math.sin(math.min(math.pi, free) / 2) >= FROM_ARROW then
                    c.middle, c.step, c.out, c.second = middle, inOrder(middle, s), out, false
                    return
                end
            end
        end
    end
    out = c.r + SECOND
    local step = 2 * math.asin(COLOR_APART / 2 / out)
    local best, middle = -math.huge, c.facing
    for i = 0, 71 do
        local a = c.facing + math.rad(i * 5)
        local value = math.min(0, room(a, step, out)) - 2 * off(a, c.facing)
        for k = -1, 1 do
            if math.min(math.abs(math.sin(a + k * step)), math.abs(math.cos(a + k * step))) * out < ON_BEAM then value = value - 0.8 end
        end
        if value > best then best, middle = value, a end
    end
    c.middle, c.step, c.out, c.second = middle, inOrder(middle, step), out, true
end

-- How much is under a control: a piece, a ring or a beam, 0 to 1
local function under(grid, beams, cam, x, y)
    local cs = cam.cs
    local u, v = (x - cam.x) / cs, (y - cam.y) / cs
    local gx, gy = math.floor(u) + 1, math.floor(v) + 1
    local dx, dy = (u - gx + 0.5) * cs, (v - gy + 0.5) * cs
    local here = (grid:get(gx, gy) or grid:getHole(gx, gy)) and (cs * 0.4 + 12 - math.sqrt(dx * dx + dy * dy)) / 12 or 0
    for d in pairs(beams and ANGLE or {}) do
        local b = beams[gx .. "," .. gy .. "," .. d]
        if b and b.r + b.g + b.b > 0.012 then here = math.max(here, (14 - math.abs((d == "N" or d == "S") and dx or dy)) / 8) end
    end
    return math.max(0, math.min(1, here))
end

local function radius(cs, least) return math.max(least, cs * 0.94 + 6) end

-- Where the controls of a piece go: { facing, spread, more, r } for the arrows, which are spread to both sides of
-- facing, more points further out than they have to be; middle, step, out and second for the colors, see placeColors. plain:
-- is it as it should be, or only the best that can be had here?
local function choose(p, cam, grid, beams, cell, cx, cy)
    local cs, boost, source = cam.cs, cell.type == "BOOSTER", cell.type == "SOURCE"
    local best, value = nil, nil
    for i, facing in ipairs(FACING) do
        local c = { facing = facing, spread = QUARTER, least = ARROW_OUT, more = 0, plain = true }
        local class = 0                                  -- the lower the better, before anything else
        if boost then
            local bolt = off(facing, ANGLE[cell.config.feedFace])
            class = bolt > 3 and 0 or bolt > 1 and 1 or 2
            if class == 2 then c.least = BOLT_OUT end
        end
        c.r = radius(cs, c.least)
        if arrowsRoom(p, cx, cy, c.r, facing, QUARTER) >= 0 then
            local v = i > 1 and 0.3 or 0
            local function count(a, r) v = v + under(grid, beams, cam, cx + math.cos(a) * r, cy + math.sin(a) * r) end
            for way = -1, 1, 2 do
                for _, along in ipairs({ -TurnArrow.BACK, 0, TurnArrow.TIP }) do count(facing + way * (QUARTER + along), c.r) end
            end
            if source then
                placeColors(p, cx, cy, c, cs)
                for k = -1, 1 do count(c.middle + k * c.step, c.out) end
                if c.second then class, c.plain = 1, false end
            end
            v = v + class * 100
            if not best or v < value - 1e-6 then best, value = c, v end
        end
    end
    if best then return best end
    -- A corner: on the part of the circle that is on the screen, as far apart as they can be
    for more = 0, 24, 6 do
        local r = radius(cs, ARROW_OUT) + more
        local least = math.asin(ARROWS_APART / 2 / r)
        for k = 4, 0, -1 do
            local spread = least + (QUARTER - least) * k / 4
            for i = 0, 35 do
                local a = math.rad(i * 10)
                local room = arrowsRoom(p, cx, cy, r, a, spread)
                local v = room >= 0 and 1000 - more * 10 + k * 20 + math.min(15, room) or room
                if not best or v > value then
                    best, value = { facing = a, spread = spread, least = ARROW_OUT, more = more, r = r, plain = false }, v
                end
            end
        end
        if value > 0 then break end
    end
    if source then placeColors(p, cx, cy, best, cs) end
    return best
end

-- At the edge of the screen a mark or a color is moved inwards, as far as it has to where the board came to rest. While the board moves
-- everything goes along with the piece: over the edge as it is, and away from the edge back to its own place, never further onto the piece.
-- at: how far from the middle of the piece it is, half: how much room it needs, now and rest: where that middle is and was, from
-- and to: the edges
local function needed(at, half, middle, from, to) return math.max(0, from + half - middle - at) - math.max(0, middle + at + half - to) end
local OVER = 10                           -- a piece that is this far over the edge at rest has all of it in its own place
local function inwards(at, half, now, rest, cs, from, to)
    local h = math.min(cs, to - from) / 2
    local over = math.max(0, from + h - rest, rest - to + h)
    local held = needed(at, half, math.max(from + h, math.min(to - h, rest)), from, to) * math.max(0, 1 - over / OVER)
    local wants = needed(at, half, now, from, to)
    if held * wants <= 0 then return 0 end
    return held > 0 and math.min(held, wants) or math.max(held, wants)
end

-- A mark on the frame. In a corner two of them keep out of each other's way. r: where the piece was when the board came to rest, x, y
local CORNER = 25
local function mark(p, g, id, face, r)
    local a = ANGLE[face]
    local ux, uy = math.cos(a), math.sin(a)
    local flat = math.abs(ux) > 0.5
    local w, d = MARK_WIDE / 2 + 2.5, MARK_DEEP / 2 + 2.5
    local x, y = ux * g.mark, uy * g.mark
    local along = flat and inwards(x, d, g.x, r.x, g.cs, p.x, p.x + p.w) or not flat and inwards(y, d, g.y, r.y, g.cs, p.y, p.y + p.h)
    if g.sides and along ~= 0 then w = CORNER end
    local across = flat and inwards(y, w, g.y, r.y, g.cs, p.y, p.y + p.h) or not flat and inwards(x, w, g.x, r.x, g.cs, p.x, p.x + p.w)
    g.handles[#g.handles + 1] = { id = id, a = a, w = MARK_WIDE, d = MARK_DEEP, x = g.x + x + (flat and along or across), y = g.y + y + (flat and across or along) }
    return g.handles[#g.handles]
end
-- The grip of a piece, c being what choose() has found:
-- x, y: its middle. cs: the size of its cell. h: from there to its frame. mark: to the middle of
-- the marks on it. sides: is it an Orb's? r: radius of the circle the arrows are on. cw, ccw: the angles of the
-- clockwise and the counterclockwise one, nil without arrows. handles: { id, a, x, y, w, d },
-- with the ids out_N/E/S/W, bolt and color_R/G/B; x, y is the middle of its mark, w and d how
-- wide and deep that is. far: how far from the middle the outermost of all this ends.
-- mx, my: where the four sides of an Orb meet. to: where the mark of a bolt would be on the other side
-- r: where its middle was when the board came to rest
local function makeGrip(p, cam, cell, cx, cy, c, r)
    local cs, boost = cam.cs, cell.type == "BOOSTER"
    local g = { x = cx, y = cy, cs = cs, h = Layout.frame(cs, cell.type), sides = cell.type == "ORB", handles = {} }
    g.mark = math.max(MARK_OUT, g.h + (boost and 4 or 2.5))
    g.far = g.mark + MARK_DEEP / 2
    if g.sides then
        for _, f in ipairs({ "N", "E", "S", "W" }) do mark(p, g, "out_" .. f, f, r) end
        g.mx, g.my = (g.handles[2].x + g.handles[4].x) / 2, (g.handles[1].y + g.handles[3].y) / 2
        return g
    elseif boost then
        local bolt = cell.config.feedFace
        mark(p, g, "bolt", bolt, r)
        g.to = mark(p, g, "bolt", Dir.opposite(bolt), r)
        g.handles[2] = nil
    end
    g.r = radius(cs, c.least) + c.more
    g.cw, g.ccw = c.facing + c.spread, c.facing - c.spread
    g.arrowLong, g.arrowWide = (TurnArrow.BACK + TurnArrow.TIP) * g.r, TurnArrow.WIDE
    g.far = g.r + TurnArrow.WIDE / 2
    if cell.type == "SOURCE" then
        local out, inset = c.second and g.r + SECOND or math.max(COLOR_OUT, cs * 1.04), Layout.SWATCH / 2 + INSET
        for i, id in ipairs({ "color_R", "color_G", "color_B" }) do
            local a = c.middle + (2 - i) * c.step
            local x, y = math.cos(a) * out, math.sin(a) * out
            g.handles[i] = { id = id, a = a, w = Layout.SWATCH, d = Layout.SWATCH,
                x = cx + x + inwards(x, inset, cx, r.x, cs, p.x, p.x + p.w), y = cy + y + inwards(y, inset, cy, r.y, cs, p.y, p.y + p.h) }
        end
        g.far = math.max(g.far, out + Layout.SWATCH / 2)
    end
    return g
end

-- How far something is from the middle of the piece in a direction
function Layout.along(g, h, ux, uy) return (h.x - g.x) * ux + (h.y - g.y) * uy end

-- This is asked for several times in every frame, so the answer is kept until something it
-- depends on is different. Whoever has the old one may go on using it: it isn't changed.
-- choice: where everything is. That is looked at again only when the board has come to rest somewhere else, and
-- then it only changes if it doesn't fit any more, or wasn't as it should be
local kept = { piece = nil, key = nil, grid = nil, play = nil, type = nil, bolt = nil, camX = 0, camY = 0, cs = 0, restX = 0, restY = 0, restCs = 0, at = {}, choice = nil, grip = nil }

local function stillFits(p, cam, cx, cy, c)
    if not c.plain or arrowsRoom(p, cx, cy, radius(cam.cs, c.least), c.facing, c.spread) < 0 then return false end
    if not c.middle then return true end
    c.r = radius(cam.cs, c.least)
    placeColors(p, cx, cy, c, cam.cs)
    return not c.second
end

-- The grip on the screen now, or nil: if nothing is selected, or something that has no controls, or that can't be
-- seen. It stays as it was while a finger is working it.
function Layout.gripOf(view)
    local held = view.turn or view.adjust
    if held then return held.grip end
    local s, k, cam, grid, p = view.selected, kept, view.cam, view.grid, view.layout.play
    if not s or view.drag then return nil end
    if k.piece ~= s or k.grid ~= grid then k.piece, k.grid, k.key, k.type = s, grid, s.x .. "," .. s.y, nil end
    local cell = grid.cells[k.key]
    if not cell or cell.type == "MIRROR" or cell.type == "WALL" or view.level and view.level.fixed[k.key] then return nil end
    local new, bolt = k.type ~= cell.type or k.play ~= p, cell.config.feedFace
    local moved = k.camX ~= cam.x or k.camY ~= cam.y or k.cs ~= cam.cs
    -- Not under a finger that is just pressing one of them
    local rests = not view.pressed and (k.restX ~= cam.x or k.restY ~= cam.y or k.restCs ~= cam.cs) and (not cam.resting or cam:resting())
    if not new and not moved and not rests and k.bolt == bolt then return k.grip end
    k.type, k.play, k.bolt, k.camX, k.camY, k.cs = cell.type, p, bolt, cam.x, cam.y, cam.cs
    local cx, cy = cam.x + (s.x - 0.5) * cam.cs, cam.y + (s.y - 0.5) * cam.cs
    local ix, iy = inside(p, cam.cs, cx, cy)
    local seen = depth(p, cx, cy) > -cam.cs / 2          -- any of it
    if new then k.choice = nil end
    if new or rests or k.at.cs ~= cam.cs then k.at.x, k.at.y, k.at.cs = cx, cy, cam.cs end
    if cell.type ~= "ORB" and seen and (not k.choice or rests and not stillFits(p, cam, ix, iy, k.choice)) then
        k.choice = choose(p, cam, grid, view.beams, cell, ix, iy)
    end
    if rests or new then k.restX, k.restY, k.restCs = cam.x, cam.y, cam.cs end
    k.grip = seen and makeGrip(p, cam, cell, cx, cy, k.choice, k.at) or nil
    return k.grip
end

-- The side of an Orb that a finger means: the one in whose direction it is from the middle. The whole piece
-- counts, and the space around it to well outside of the marks. Right in the middle no side is meant.
-- other: how far the finger is from the middle of another piece or ring; outside of the Orb's own frame
-- whatever is nearer has it, but for the circle that is the mark's alone.
local MIDDLE = 8
local SIDE_OF = { out_N = 1, out_E = 2, out_S = 3, out_W = 4 }
function Layout.sideAt(g, x, y, other)
    local dx, dy = x - g.mx, y - g.my
    local far, across = math.sqrt(dx * dx + dy * dy), math.abs(dx) > math.abs(dy)
    if far < MIDDLE or far > math.max(g.mark + 29, math.min(g.mark + 46, 1.5 * g.cs)) then return nil end
    local id = across and (dx > 0 and "out_E" or "out_W") or not across and (dy > 0 and "out_S" or "out_N")
    if other then
        local h = g.handles[SIDE_OF[id]]
        local mark = math.sqrt((x - h.x) ^ 2 + (y - h.y) ^ 2)
        if other < mark and mark > Layout.CLEAR and math.max(math.abs(x - g.x), math.abs(y - g.y)) > g.h then return nil end
    end
    return id
end

-- The handle at a point, and how far off the finger is; nil if there is none. The bolt can be touched where
-- it is and where it would go. other: as above, only for the marks. A color is never in doubt.
local TOUCH_WIDTH, TOUCH_COLOR = 24, 24
local function onBolt(g, h, x, y, other)
    local ux, uy = math.cos(h.a), math.sin(h.a)
    local out, across = (x - h.x) * ux + (y - h.y) * uy, math.abs((y - h.y) * ux - (x - h.x) * uy)
    if out < -Layout.CLEAR or out > 29 or across > TOUCH_WIDTH then return math.huge end
    local mark = math.sqrt(out * out + across * across)
    return other and other < mark and mark > Layout.CLEAR and math.huge or across
end
function Layout.handleAt(g, x, y, other)
    if g.sides then return Layout.sideAt(g, x, y, other), 0 end
    if g.to then
        local d = math.min(onBolt(g, g.handles[1], x, y, other), onBolt(g, g.to, x, y, other))
        return d < math.huge and "bolt" or nil, d
    end
    local near, id = TOUCH_COLOR, nil
    for _, h in ipairs(g.handles) do
        local d = math.sqrt((h.x - x) ^ 2 + (h.y - y) ^ 2)
        if d <= near then near, id = d, h.id end
    end
    return id, id and near or math.huge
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

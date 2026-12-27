-- What a finger hits around a selected piece, found by asking the scene itself, point by point.
-- For scene_spec.lua and for the pictures of tools/play.

local Layout = require "game.layout"
local Levels = require "game.level_book"

local Map = {}

-- The free part of the screen of the two phones, without the notch
Map.PHONES = { { name = "390x844", w = 390, h = 766 }, { name = "375x667", w = 375, h = 667 } }

-- The controls of a grip: { id, x, y, a, w, d }, the middle of the mark, the way out from the
-- piece, and how wide and how deep it is drawn
function Map.controls(g)
    local out = {}
    for _, h in ipairs(g.handles) do
        out[#out + 1] = { id = h.id, x = h.x, y = h.y, a = h.a, w = h.w, d = h.d }
    end
    for way = -1, g.cw and 1 or -2, 2 do
        local a = way > 0 and g.cw or g.ccw
        out[#out + 1] = { id = way > 0 and "turn_cw" or "turn_ccw", x = g.x + math.cos(a) * g.r, y = g.y + math.sin(a) * g.r,
            a = a, w = g.arrowLong, d = g.arrowWide }
    end
    return out
end

-- What a tap does: the id of a control, "own" for the piece itself (or the very middle of an Orb), "other" for another one,
-- "ring", "miss" for the second chance of an arrow, or "board"
function Map.at(s, x, y)
    local kind, data = s:hit(x, y)
    local sel = s.view.selected
    if kind == "turn" then return data.way > 0 and "turn_cw" or "turn_ccw" end
    if kind == "handle" then return data.id end
    if kind == "piece" then
        if data.x ~= sel.x or data.y ~= sel.y then return "other" end
        return data.side or s.grid:get(sel.x, sel.y).type == "BOOSTER" and "bolt" or "own"            -- a tap on a Boost is one for its bolt
    end
    if kind ~= "board" then return "off" end
    local gx, gy = s.cam:toCell(x, y)
    if s.grid:getHole(gx, gy) then return "ring" end
    if s:_pieceAt(x, y) then return "other" end
    local _, _, missed = s:_gripAt(x, y)
    return missed and "miss" or "board"
end

-- How far the control goes from its middle along a direction
local function reach(s, c, dx, dy)
    local r = 0
    while r < 80 and Map.at(s, c.x + dx * (r + 1), c.y + dy * (r + 1)) == c.id do r = r + 1 end
    return r
end

-- The touch area of a control: across and out, through the middle of its mark; clear, the size
-- of the largest circle around it with nothing else in it; and what the taps within 22 points
-- of it do that it doesn't get: { own = 12, ... } of n
function Map.measure(s, c)
    local ux, uy = math.cos(c.a), math.sin(c.a)
    local m = { across = 0, out = 0, clear = 44, n = 0, lost = {}, missed = 0 }
    if Map.at(s, c.x, c.y) == c.id then
        m.out = reach(s, c, ux, uy) + reach(s, c, -ux, -uy) + 1
        m.across = reach(s, c, -uy, ux) + reach(s, c, uy, -ux) + 1
    end
    for dy = -22, 22, 2 do
        for dx = -22, 22, 2 do
            local d = math.sqrt(dx * dx + dy * dy)
            if d <= 22 then
                m.n = m.n + 1
                local what = Map.at(s, c.x + dx, c.y + dy)
                if what ~= c.id then
                    m.lost[what], m.missed = (m.lost[what] or 0) + 1, m.missed + 1
                    m.clear = math.min(m.clear, d * 2)
                end
            end
        end
    end
    return m
end

-- Calls fn(phone, number, level, piece, grip) for every piece of every solution that has a grip,
-- with all the others there. open: puts a level on the board of a phone and returns the scene
function Map.each(open, fn)
    for _, phone in ipairs(Map.PHONES) do
        for n, level in ipairs(Levels.LIST) do
            local s = open(phone, level)
            Levels.solve(level, s.grid)
            s:_edited()
            s.view.won = nil
            for _, p in ipairs(Levels.read(level).solution) do
                s:_select(p.x, p.y)
                local g = Layout.gripOf(s.view)
                if g then fn(phone, n, s, p, g) end
            end
        end
    end
end

return Map

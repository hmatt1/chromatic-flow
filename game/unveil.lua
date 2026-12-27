-- The player's own board comes to the title, once: the light that leaves the board there goes on, over a
-- Mirror or two and down to the empty place, and the pieces that were earned come along with it. The Mirror at
-- the last corner is the last of them. Later a new piece comes the same way, by itself.
--
-- view.unveil says what is new, see sandbox.lua. It takes nothing away: all doors are where they belong, and
-- can be touched, from the first frame.

local Pieces = require "game.pieces"
local Style  = require "game.style"

local Unveil = {}

-- Seconds. ROOM: the other doors step aside. RUN: the light is on its way. LANDS: it arrives. RIDE: one piece's
-- way, and EACH: from one to the next, all of them within SPAN. DROP: the Mirror's way down
local ROOM, LEAVES, RUN = 0.24, 0.12, 0.28
local LANDS = LEAVES + RUN
local RIDE, EACH, SPAN, DROP = 0.34, 0.15, 0.45, 0.22
local LARGEST = 31                       -- a piece on its way is as large as on the board there, but has to fit beside it
local FLOW = 1.6                         -- cells a second, as on the board

local MIRRORS = { NE = { orient = "NE" }, NW = { orient = "NW" } }

local function ease(k) return 1 - (1 - math.max(0, math.min(1, k))) ^ 3 end
local function smooth(k) k = math.max(0, math.min(1, k)); return k * k * (3 - 2 * k) end

-- Where piece i of n sits on an empty board, and how large
function Unveil.seat(r, i, n)
    local columns = n > 4 and 3 or 2
    local row, rows = math.floor((i - 1) / columns), math.ceil(n / columns)
    local inRow = math.min(columns, n - row * columns)
    local x = r.x + r.w * (0.5 + ((i - 1) % columns - (inRow - 1) / 2) / columns)
    return x, r.y + r.h * (rows == 1 and 0.5 or 0.287 + 0.426 * row), r.w * (columns == 3 and 0.30 or 0.36)
end

-- ── The way of the light ─────────────────────────────────────────────────────

local VEC = { N = { 0, -1 }, E = { 1, 0 }, S = { 0, 1 }, W = { -1, 0 } }
-- The Mirror that turns light from one way to another
local TURNS = { ES = "NE", SE = "NE", NW = "NE", WN = "NE", NE = "NW", EN = "NW", SW = "NW", WS = "NW" }

-- Where light leaves the board on the title, or would after its last ring, it goes on, over a Mirror at every
-- corner, down to the top of the place. The shortest way with the fewest corners, or nil if no light leaves.
-- Returns its legs { x, y, dir, length, from }, from being how far along the whole way it begins, and:
-- beam, cs, length, corners { x, y, orient, at }
function Unveil.findWay(mini, r)
    local cam, grid, cs = mini.cam, mini.grid, mini.cam.cs
    local mid, near = r.x + r.w / 2, r.w * 0.42
    local left, right, top, bottom = cam.x, cam.x + mini.w * cs, cam.y, cam.y + mini.h * cs
    local gap = math.max(15, cs * 0.55)
    local beside = math.min(right + gap, r.x + r.w + 18)          -- down there if there is no way over the board
    -- Is this the last square of a beam: the edge of the board, or a ring with nothing behind it?
    local function leaves(x, y, dx, dy)
        if grid:get(x, y) then return false end
        local ring = grid:getHole(x, y)
        while true do
            x, y = x + dx, y + dy
            if x < 1 or y < 1 or x > grid.gridW or y > grid.gridH then return true end
            if not ring or grid:get(x, y) or grid:getHole(x, y) then return false end
        end
    end
    local function clear(x, from)                    -- nothing is in the way of light going down there
        local function off(gx, gy)
            local px, py = cam.x + (gx - 0.5) * cs, cam.y + (gy - 0.5) * cs
            return math.abs(px - x) > cs * 0.72 or py < from - cs * 0.5
        end
        for key in pairs(grid.cells) do
            local gx, gy = key:match("^(%d+),(%d+)$")
            if not off(tonumber(gx), tonumber(gy)) then return false end
        end
        for _, ring in ipairs(grid:getHoles()) do if not off(ring.x, ring.y) then return false end end
        return true
    end
    local function wayDown(from, least)              -- as near to the middle of the place as can be
        for d = 0, near, 2 do
            for side = 1, -1, -2 do
                local x = mid + side * d
                if x >= least and clear(x, from) then return x end
            end
        end
    end
    local best, cost = nil, math.huge
    local function try(beam, x, y, ...)              -- ...: where the corners are, and the end
        local pts, way, dirs = { { x, y }, ... }, { beam = beam, cs = cs, length = 0, corners = {} }, {}
        for i = 1, #pts - 1 do
            local dx, dy = pts[i + 1][1] - pts[i][1], pts[i + 1][2] - pts[i][2]
            local dir = math.abs(dx) > math.abs(dy) and (dx > 0 and "E" or "W") or dy > 0 and "S" or "N"
            if i > 1 then way.corners[i - 1] = { x = pts[i][1], y = pts[i][2], orient = TURNS[dirs[i - 1] .. dir], at = way.length } end
            dirs[i] = dir
            way[i] = { x = pts[i][1], y = pts[i][2], dir = dir, length = math.abs(dx) + math.abs(dy), from = way.length }
            way.length = way.length + way[i].length
        end
        local c = way.length + 70 * #way.corners
        if c < cost then best, cost = way, c end
    end
    for key, beam in pairs(mini.beams or {}) do
        local x, y, dir = key:match("^(%d+),(%d+),(%u)$")
        x, y = tonumber(x), tonumber(y)
        local v = VEC[dir]
        if v and beam.r + beam.g + beam.b > 0.03 and x >= 1 and y >= 1 and x <= grid.gridW and y <= grid.gridH
            and leaves(x, y, v[1], v[2]) then
            local px, py = cam.x + (x - 0.5) * cs, cam.y + (y - 0.5) * cs
            if dir == "E" then
                local down = wayDown(py, px + cs * 0.8)
                if down then try(beam, px, py, { down, py }, { down, r.y })
                else try(beam, px, py, { beside, py }, { beside, bottom + gap }, { mid, bottom + gap }, { mid, r.y }) end
            elseif dir == "N" then
                local down = wayDown(top - gap, px + cs)
                if down then try(beam, px, py, { px, top - gap }, { down, top - gap }, { down, r.y })
                else try(beam, px, py, { px, top - gap }, { beside, top - gap }, { beside, bottom + gap }, { mid, bottom + gap }, { mid, r.y }) end
            elseif dir == "S" then
                if math.abs(px - mid) <= near then try(beam, px, py, { px, r.y })
                else try(beam, px, py, { px, bottom + gap }, { mid, bottom + gap }, { mid, r.y }) end
            else
                local out = math.max(12, left - gap)
                try(beam, px, py, { out, py }, { out, bottom + gap }, { mid, bottom + gap }, { mid, r.y })
            end
        end
    end
    return best
end

-- The point this far along it, from the middle of the square where it begins
local function along(way, far)
    for i = #way, 1, -1 do
        local leg = way[i]
        if far >= leg.from or i == 1 then
            local v, d = VEC[leg.dir], math.min(leg.length, far - leg.from)
            return leg.x + v[1] * d, leg.y + v[2] * d
        end
    end
end

local function drawLight(way, from, to, flow)
    if to <= from then return end
    local b, cs = way.beam, way.cs
    local I, c = b.r + b.g + b.b, Style.light(b.r, b.g, b.b)
    local moved = flow * FLOW - (b.along or 0)
    for pass = 1, 2 do
        if pass == 1 then love.graphics.setBlendMode("add") else Style.beginBeams() end
        for _, leg in ipairs(way) do
            local a, z, v = math.max(0, from - leg.from), math.min(leg.length, to - leg.from), VEC[leg.dir]
            if z > a and pass == 1 then Style.glowLine(leg.x + v[1] * a, leg.y + v[2] * a, leg.x + v[1] * z, leg.y + v[2] * z, cs * 1.22, c, 0.30)
            elseif z > a then Style.beam(leg.x, leg.y, v[1], v[2], a / cs, z / cs, cs, I, c, moved - leg.from / cs, 0, nil, z < leg.length) end
        end
        if pass == 1 then love.graphics.setBlendMode("alpha") else Style.endBeams() end
    end
end

-- ── What happens when ────────────────────────────────────────────────────────

-- When the pieces set off, and when the last of them has arrived. What the light needed on its way, the Mirror at the
-- last corner or the Light it comes from, goes down after them, if it is one that was earned: its kind, or nil
local function plan(u, way)
    local riders, holds, tool = {}, nil, way.lamp and "SOURCE" or #way.corners > 0 and "MIRROR"
    for _, kind in ipairs(u.pieces) do
        if kind == tool and u.whole then holds = kind else riders[#riders + 1] = kind end
    end
    local each = math.min(EACH, SPAN / math.max(1, #riders - 1))
    return riders, each, holds, LANDS + (#riders - 1) * each + RIDE
end

-- How far the other doors are from where they belong, 1 to 0
function Unveil.aside(u) return u and u.whole and 1 - ease(u.t / ROOM) or 0 end

-- How much of the place is there
function Unveil.there(u) return u and u.whole and smooth((u.t - LANDS + 0.04) / 0.10) or 1 end

-- How much of its name. It stays until the player leaves the title
function Unveil.name(u) return u and u.whole and smooth((u.t - LANDS) / 0.25) or 0 end

-- Is everything where it belongs?
function Unveil.over(u) return u.t >= (u.length or math.huge) end

-- On some boards no light gets away: every beam ends in a piece. Then a Light of the player's own shines into the place
local ABOVE = 46
local function ownLight(mini, r, config)
    local x, y, c = r.x + r.w / 2, r.y - ABOVE, config.color
    return { { x = x, y = y, dir = "S", length = ABOVE, from = 0 }, cs = mini.cam.cs, length = ABOVE, corners = {},
        beam = { r = c == "R" and 1 or 0, g = c == "G" and 1 or 0, b = c == "B" and 1 or 0 }, lamp = { color = c, dir = "S" } }
end

-- all: every piece of the player's, in order. empty: do they sit on that board, or is something built on it already?
-- Then they are taken in
local LIT = { into = {}, out = {} }
function Unveil.draw(view, r, all, empty)
    local u = view.unveil
    if u.on ~= r then u.on, u.way = r, Unveil.findWay(view.door, r) or ownLight(view.door, r, view.configs.SOURCE) end          -- r is a new one after the phone was turned
    local way, t = u.way, u.t
    local riders, each, holds, last = plan(u, way)
    u.length = last + (holds and DROP or 0) + 0.25
    if Unveil.over(u) then return end

    local start = way.cs * 0.48
    local span = way.length - start
    local head, tail = start + span * smooth((t - LEAVES) / RUN), start + span * smooth((t - last + 0.10) / RUN)
    local beam, large = way.beam, math.min(way.cs, LARGEST)
    local color = Style.light(beam.r, beam.g, beam.b)
    drawLight(way, tail, head, view.door.time)
    if head >= way.length and tail < way.length then Style.glowSpot(way[#way].x, r.y, 26, color, 0.55) end         -- where it lands

    local function seat(kind)
        if empty then for i, one in ipairs(all) do if one == kind then return Unveil.seat(r, i, #all) end end end
        return r.x + r.w / 2, r.y + r.h / 2, 0
    end
    local function land(kind, since)                 -- it gives a little
        if not empty then return end
        local x, y, size = seat(kind)
        Pieces.draw(kind, view.configs[kind], x, y, size, { scale = 1 + 0.16 * math.exp(-22 * since) * math.cos(34 * since) })
    end
    -- What the light needs. Turned by a quarter, a half or not at all on its way down, as it lies there
    local function tool(kind, stays, config, x, y, comes, gone, light, turn)
        if kind ~= holds or not stays then
            local scale = comes * (1 - gone)         -- only lent
            return scale > 0.02 and Pieces.draw(kind, config, x, y, large, { scale = scale, light = light })
        end
        local k = smooth((t - last) / DROP)
        if k >= 1 then return land(kind, t - last - DROP) end
        local tx, ty, size = seat(kind)
        Pieces.draw(kind, config, x + (tx - x) * k, y + (ty - y) * k, large + (size - large) * k,
            { scale = comes + 1e-3, angle = turn * k, light = light })
    end
    for i, corner in ipairs(way.corners) do
        local out = way[i + 1].dir
        local orient, final = corner.orient, view.configs.MIRROR.orient
        LIT.out[out] = head > corner.at and tail < corner.at and beam or nil
        local other = (final == "NE" or final == "SW") ~= (orient == "NE")
        tool("MIRROR", i == #way.corners, MIRRORS[orient], corner.x, corner.y, ease((t - (i - 1) * 0.04) / 0.12),
            smooth((tail - corner.at) / way.cs), LIT.out[out] and LIT or nil, other and -math.pi / 2 or 0)
        LIT.out[out] = nil
    end
    if way.lamp then
        local turn = ({ E = -math.pi / 2, S = 0, W = math.pi / 2, N = math.pi })[view.configs.SOURCE.dir]
        tool("SOURCE", true, way.lamp, way[1].x, way[1].y, ease(t / 0.12), smooth((t - last) / 0.12), nil, turn)
    end
    for i, kind in ipairs(riders) do
        local at = t - LANDS - (i - 1) * each
        if at >= RIDE then land(kind, at - RIDE)
        elseif at > 0 then
            -- With the light to the top of the place, and then to its seat
            local k = at / RIDE
            local tx, ty, small = seat(kind)
            local x, y = along(way, start + span * math.min(1, k / 0.72))
            local down = smooth((k - 0.62) / 0.38)
            Pieces.draw(kind, view.configs[kind], x + (tx - x) * down, y + (ty - y) * down, large + (small - large) * down,
                { scale = 0.35 + 0.65 * ease(k / 0.35), alpha = ease(k / 0.2) })
        end
    end
end

-- The pieces that have been there before, or all of them once it is over
function Unveil.isNew(u, kind)
    if not u or Unveil.over(u) then return false end
    for _, new in ipairs(u.pieces) do if new == kind then return true end end
    return false
end

-- When the last piece lands, for its sound. nil until the way is known
function Unveil.landing(u) return u.length and u.length - 0.25 end

return Unveil

-- Board camera for Chromatic Flow: pan, pinch, inertia and spring-back.
-- x, y is the screen position of the corner of square 1, 1 and cs is points
-- per cell. A board starts at home: all of its own squares can be seen, as large as they fit. Those
-- around them, see grid.lua, are a little push away, or one can pinch until they show. Pure maths, no LÖVE calls. Motion uses closed-form solutions so it
-- looks the same at 60 and 120 Hz.

local Layout = require "game.layout"

local Camera = {}
Camera.__index = Camera

local FRICTION     = 3.5    -- 1/s, inertia decay
local SPRING       = 22     -- rad/s, critically damped return to bounds
local ZOOM_SPRING  = 22     -- 1/s, return of an over-zoom
local STIFFNESS    = 0.55   -- share of finger motion followed just past an edge
local ZOOM_SLACK   = 0.35   -- furthest over-zoom, in log units
local PINCH_SLACK  = 0.35   -- share of the play area a pinch may push past an edge freely
local MAX_FLING    = 3500
local MIN_FLING    = 40
local VEL_WINDOW   = 0.1    -- seconds of movement that decide the fling speed
local SAMPLES      = 16
local MIN_SPREAD   = 24     -- closest two fingers count as, so the ratio stays sane

local exp, log, abs, max, min = math.exp, math.log, math.abs, math.max, math.min

local function clamp(v, lo, hi) return max(lo, min(hi, v)) end

-- Rubber band: excess past the edge approaches `dim` but never reaches it.
local function band(v, lo, hi, dim)
    if v < lo then
        local d = lo - v
        return lo - (1 - 1 / (d * STIFFNESS / dim + 1)) * dim
    elseif v > hi then
        local d = v - hi
        return hi + (1 - 1 / (d * STIFFNESS / dim + 1)) * dim
    end
    return v
end

local function unband(v, lo, hi, dim)
    if v < lo then
        local r = min((lo - v) / dim, 0.95)
        return lo - (1 / (1 - r) - 1) * dim / STIFFNESS
    elseif v > hi then
        local r = min((v - hi) / dim, 0.95)
        return hi + (1 / (1 - r) - 1) * dim / STIFFNESS
    end
    return v
end

function Camera.new(layout, gridW, gridH, room)
    local self = setmetatable({}, Camera)
    self.gridW, self.gridH, self.room = gridW, gridH, room or 0
    self.x, self.y, self.cs = 0, 0, 1
    self.vx, self.vy = 0, 0
    self.panning, self.pinch, self.anim = false, nil, nil
    self.focusX, self.focusY = 0, 0
    self.travelX, self.travelY, self.clock = 0, 0, 0
    self.st, self.sx, self.sy, self.sn = {}, {}, {}, 0
    self:setLayout(layout)
    self:fit()
    return self
end

function Camera:setLayout(layout)
    local p, more = layout.play, 2 * self.room
    self.play   = p
    self.homeCs = layout.fitCell
    self.minCs  = min(self.homeCs, p.w / (self.gridW + more), p.h / (self.gridH + more))
    self.maxCs  = max(Layout.CELL_MAX, self.homeCs)
end

-- Where square 1, 1 is when the board is at home
function Camera:home()
    local p, cs = self.play, self.homeCs
    return p.x + (p.w - self.gridW * cs) / 2, p.y + (p.h - self.gridH * cs) / 2, cs
end

function Camera:fit()
    self:stop()
    self.anim, self.pinch, self.panning = nil, nil, false
    self.x, self.y, self.cs = self:home()
end

-- board: how long its own squares are together, room: those before and after them
local function axisBounds(start, size, board, room)
    if board + 2 * room <= size then
        local c = start + (size - board) / 2
        return c, c
    end
    return start + size - board - room, start + room
end

function Camera:boundsX(cs)
    return axisBounds(self.play.x, self.play.w, self.gridW * cs, self.room * cs)
end

function Camera:boundsY(cs)
    return axisBounds(self.play.y, self.play.h, self.gridH * cs, self.room * cs)
end

-- Where it looks, or is about to: the point in the middle, in cells from the corner, and the size of a cell, 0 if
-- the whole board is in sight. On a place it is always the size
function Camera:view()
    local a, p = self.anim, self.play
    local x, y, cs = self.x, self.y, self.cs
    if a then x, y, cs = a.x1, a.y1, a.cs1 end
    return (p.x + p.w / 2 - x) / cs, (p.y + p.h / 2 - y) / cs, (cs > self.minCs * 1.02 or self:isPlace()) and cs or 0
end

-- The other way round, as far as the screen and the edges of the board allow
function Camera:place(wx, wy, cs)
    self:fit()
    cs = clamp(cs, self.minCs, self.maxCs)
    local p = self.play
    self.cs = cs
    self.x = clamp(p.x + p.w / 2 - wx * cs, self:boundsX(cs))
    self.y = clamp(p.y + p.h / 2 - wy * cs, self:boundsY(cs))
end

-- New screen size: a board that is at home stays there, otherwise keep the same cell centred.
function Camera:resize(layout)
    local hx, hy = self:home()
    local fitted = abs(self.cs / self.homeCs - 1) <= 0.02 and max(abs(self.x - hx), abs(self.y - hy)) < self.cs / 4
    local wx, wy, cs = self:view()
    if cs <= self.minCs * 1.02 then cs = 0 end                -- all of it stays all of it
    self:setLayout(layout)
    if fitted then self:fit() else self:place(wx, wy, cs) end
end

function Camera:toCell(sx, sy)
    return math.floor((sx - self.x) / self.cs) + 1, math.floor((sy - self.y) / self.cs) + 1
end

function Camera:cellCentre(gx, gy)
    return self.x + (gx - 0.5) * self.cs, self.y + (gy - 0.5) * self.cs
end

function Camera:speed()
    return math.sqrt(self.vx * self.vx + self.vy * self.vy)
end

function Camera:stop()
    self.vx, self.vy = 0, 0
end

-- Has it come to rest: no finger moves it, and it isn't on its way anywhere?
function Camera:resting()
    if self.panning or self.pinch or self.anim or self.vx ~= 0 or self.vy ~= 0 or self.cs < self.minCs or self.cs > self.maxCs then return false end
    local lx, hx = self:boundsX(self.cs)
    local ly, hy = self:boundsY(self.cs)
    return self.x >= lx and self.x <= hx and self.y >= ly and self.y <= hy
end

-- Stops everything, a zoom on its way too, so the board stays put under a piece in hand
function Camera:hold()
    self:stop()
    self.anim = nil
end

-- Panning -------------------------------------------------------------------

function Camera:_sample()
    if self.sn == SAMPLES then
        for i = 1, SAMPLES - 1 do
            self.st[i], self.sx[i], self.sy[i] = self.st[i + 1], self.sx[i + 1], self.sy[i + 1]
        end
    else
        self.sn = self.sn + 1
    end
    self.st[self.sn], self.sx[self.sn], self.sy[self.sn] = self.clock, self.travelX, self.travelY
end

function Camera:panStart(fx, fy)
    self:stop()
    self.anim, self.pinch = nil, nil
    self.panning = true
    self.focusX, self.focusY = fx, fy
    self.sn = 0
    self:_sample()
end

-- Moving relative to where the board is now means a pan can start from any
-- state, even mid-bounce, without a jump.
local function slide(pos, delta, lo, hi, dim)
    local c = clamp(pos, lo - 0.9 * dim, hi + 0.9 * dim)
    return pos + band(unband(c, lo, hi, dim) + delta, lo, hi, dim) - c
end

function Camera:panMove(dx, dy, fx, fy)
    if not self.panning then return end
    self.focusX, self.focusY = fx, fy
    self.travelX, self.travelY = self.travelX + dx, self.travelY + dy
    local lo, hi = self:boundsX(self.cs)
    self.x = slide(self.x, dx, lo, hi, self.play.w)
    lo, hi = self:boundsY(self.cs)
    self.y = slide(self.y, dy, lo, hi, self.play.h)
end

local function flingAxis(v, pos, lo, hi)
    -- Past an edge the spring takes over; adding outward speed would make it lurch.
    if (pos < lo and v < 0) or (pos > hi and v > 0) then return 0 end
    return v
end

function Camera:panEnd()
    if not self.panning then return end
    self.panning = false
    local n = self.sn
    if n == 0 then return end
    local i = n
    while i > 1 and self.clock - self.st[i - 1] <= VEL_WINDOW + 1e-9 do i = i - 1 end
    local elapsed = self.clock - self.st[i]
    if self.travelX ~= self.sx[n] or self.travelY ~= self.sy[n] then
        -- Movement since the last update took roughly one more frame.
        elapsed = elapsed + (self.lastDt or 1 / 60)
    end
    if elapsed <= 0 then return end
    local vx = (self.travelX - self.sx[i]) / elapsed
    local vy = (self.travelY - self.sy[i]) / elapsed
    local speed = math.sqrt(vx * vx + vy * vy)
    if speed < MIN_FLING then return end
    local k = min(1, MAX_FLING / speed)
    self.vx = flingAxis(vx * k, self.x, self:boundsX(self.cs))
    self.vy = flingAxis(vy * k, self.y, self:boundsY(self.cs))
end

-- Pinch ---------------------------------------------------------------------

local function spread(x1, y1, x2, y2)
    local dx, dy = x2 - x1, y2 - y1
    return max(MIN_SPREAD, math.sqrt(dx * dx + dy * dy))
end

function Camera:_pinchBounds(cs)
    local sx, sy = self.play.w * PINCH_SLACK, self.play.h * PINCH_SLACK
    local lx, hx = self:boundsX(cs)
    local ly, hy = self:boundsY(cs)
    return lx - sx, hx + sx, ly - sy, hy + sy
end

function Camera:pinchStart(x1, y1, x2, y2)
    self:stop()
    self.anim, self.panning = nil, false
    local mx, my = (x1 + x2) / 2, (y1 + y2) / 2
    local lx, hx, ly, hy = self:_pinchBounds(self.cs)
    local rx = unband(self.x, lx, hx, self.play.w)
    local ry = unband(self.y, ly, hy, self.play.h)
    self.pinch = {
        d0 = spread(x1, y1, x2, y2),
        log0 = unband(log(self.cs), log(self.minCs), log(self.maxCs), ZOOM_SLACK),
        wx = (mx - rx) / self.cs,
        wy = (my - ry) / self.cs,
    }
    self.focusX, self.focusY = mx, my
end

function Camera:pinchMove(x1, y1, x2, y2)
    local p = self.pinch
    if not p then return end
    local mx, my = (x1 + x2) / 2, (y1 + y2) / 2
    local raw = p.log0 + log(spread(x1, y1, x2, y2) / p.d0)
    self.cs = exp(band(raw, log(self.minCs), log(self.maxCs), ZOOM_SLACK))
    local lx, hx, ly, hy = self:_pinchBounds(self.cs)
    self.x = band(mx - p.wx * self.cs, lx, hx, self.play.w)
    self.y = band(my - p.wy * self.cs, ly, hy, self.play.h)
    self.focusX, self.focusY = mx, my
end

function Camera:release()
    self.pinch, self.panning = nil, false
end

-- Programmatic movement -------------------------------------------------------

-- Animate to a zoom level keeping the point under (fx, fy) still where bounds allow.
function Camera:zoomAt(fx, fy, cs, duration)
    cs = clamp(cs, self.minCs, self.maxCs)
    self:stop()
    local wx, wy = (fx - self.x) / self.cs, (fy - self.y) / self.cs
    self.anim = {
        t = 0, dur = duration,
        x0 = self.x, y0 = self.y, cs0 = self.cs,
        x1 = clamp(fx - wx * cs, self:boundsX(cs)),
        y1 = clamp(fy - wy * cs, self:boundsY(cs)),
        cs1 = cs,
    }
end

-- Back to where it started
function Camera:goHome(duration)
    self:stop()
    local x, y, cs = self:home()
    self.anim = { t = 0, dur = duration, x0 = self.x, y0 = self.y, cs0 = self.cs, x1 = x, y1 = y, cs1 = cs }
end

-- Is it clearly larger or smaller than at home, or on its way there?
function Camera:isZoomed()
    local k = self:targetCs() / self.homeCs
    return k > 1.15 or k < 1 / 1.15 and not self:isPlace()          -- from far above a place, the next thing is to go down to it
end

function Camera:targetCs()
    return self.anim and self.anim.cs1 or self.cs
end

local function nudgeAxis(pos, d, lo, hi)
    if d > 0 then return max(pos, min(pos + d, hi)) end
    return min(pos, max(pos + d, lo))
end

-- Is there far more around the middle than a level has? Then nobody is at home there: the board is a place to be anywhere in
function Camera:isPlace() return self.room > 4 end

-- How near to the edge of the screen a piece in hand has to be to push the board along. Where the board is
-- all there this is less than half a square, or it would move away while somebody aims at the last one
function Camera:edgeZone(most)
    if self.room == 0 or self.cs > self.homeCs * 1.02 or self:isPlace() then return most end
    return min(most, self.cs * 0.30)
end

-- Auto-pan: moves within bounds only.
function Camera:nudge(dx, dy)
    if dx ~= 0 then self.x = nudgeAxis(self.x, dx, self:boundsX(self.cs)) end
    if dy ~= 0 then self.y = nudgeAxis(self.y, dy, self:boundsY(self.cs)) end
end

-- Simulation ------------------------------------------------------------------

local function settleAxis(pos, v, lo, hi, dt)
    local edge = (pos < lo and lo) or (pos > hi and hi) or nil
    if not edge then
        if v == 0 then return pos, 0 end
        local decay = exp(-FRICTION * dt)
        local nextPos = pos + v * (1 - decay) / FRICTION
        if nextPos >= lo and nextPos <= hi then
            v = v * decay
            if abs(v) < 4 then v = 0 end
            return nextPos, v
        end
        -- Glide exactly to the edge, then spend the rest of the step on the spring.
        edge = nextPos < lo and lo or hi
        local remaining = 1 - FRICTION * (edge - pos) / v
        dt = dt + log(remaining) / FRICTION
        pos, v = edge, v * remaining
    end
    local d = pos - edge
    local b = v + SPRING * d
    local e = exp(-SPRING * dt)
    d, v = (d + b * dt) * e, (v - SPRING * b * dt) * e
    if abs(d) < 0.1 and abs(v) < 4 then return edge, 0 end
    return edge + d, v
end

function Camera:update(dt)
    self.clock = self.clock + dt
    self.lastDt = dt
    if self.panning then self:_sample() end

    local a = self.anim
    if a then
        a.t = a.t + dt
        local p = min(1, a.t / a.dur)
        local e = 1 - (1 - p) ^ 3
        self.cs = exp(log(a.cs0) + (log(a.cs1) - log(a.cs0)) * e)
        -- Position is linear in cs when zooming about a fixed point.
        local f = abs(a.cs1 - a.cs0) > 1e-6 and (self.cs - a.cs0) / (a.cs1 - a.cs0) or e
        self.x = a.x0 + (a.x1 - a.x0) * f
        self.y = a.y0 + (a.y1 - a.y0) * f
        if p >= 1 then
            self.x, self.y, self.cs, self.anim = a.x1, a.y1, a.cs1, nil
        end
        return
    end
    if self.pinch then return end

    local limit = clamp(self.cs, self.minCs, self.maxCs)
    if self.cs ~= limit then
        local l = log(self.cs / limit) * exp(-ZOOM_SPRING * dt)
        local cs = abs(l) < 0.0005 and limit or limit * exp(l)
        local k = cs / self.cs
        self.x = self.focusX - (self.focusX - self.x) * k
        self.y = self.focusY - (self.focusY - self.y) * k
        self.cs = cs
    end
    if self.panning then return end

    local lo, hi = self:boundsX(self.cs)
    self.x, self.vx = settleAxis(self.x, self.vx, lo, hi, dt)
    lo, hi = self:boundsY(self.cs)
    self.y, self.vy = settleAxis(self.y, self.vy, lo, hi, dt)
end

return Camera

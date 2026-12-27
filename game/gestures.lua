-- Touch recogniser for the Chromatic Flow scene. It turns raw pointer events
-- into taps, drags, pans and pinches and knows nothing about the game.
--
-- The handler decides what a finger landed on and reacts:
--   hit(x, y) -> kind, data      kind: "board" | "piece" | "turn" | "handle" | "tray" | "button" | nil (ignored)
--   canPinch(x, y) -> bool       may a second finger landing here start a pinch
--   press(kind, data) / unpress()          visual feedback for a held finger
--   inside(kind, data, x, y) -> bool       is the finger still on a tray slot or button
--   leftTray(x, y) -> bool
--   tap(kind, data, x, y), doubleTap(x, y)
--   dragStart(kind, data, x0, y0, x, y, isMouse), dragMove(x, y), dragEnd(x, y), dragCancel()
--   turnStart(data, x0, y0, x, y), turnMove(x, y), turnEnd(), turnCancel()       for "turn" and "handle"
--   panStart(x, y), panMove(dx, dy, x, y), panEnd()
--   pinchStart(x1, y1, x2, y2), pinchMove(x1, y1, x2, y2), gestureCancel()

local Gestures = {}
Gestures.__index = Gestures

Gestures.SLOP        = 7
Gestures.DOUBLE_TIME = 0.3
Gestures.DOUBLE_DIST = 32
Gestures.UP          = 18     -- a tray slot pulled up this far is picked up, however slanted the pull
Gestures.SPREAD      = 8      -- fingers that come this much closer or further apart are pinching,
Gestures.TOGETHER    = 6      -- and so are two that both move this far; a resting palm does neither
Gestures.DOUBT       = 0.03   -- how long to wait for the second finger's move before deciding
Gestures.REST        = 0.35   -- a finger that has lain still this long is a resting hand: the next one plays

function Gestures.new(handler)
    return setmetatable({
        h = handler,
        mode = "idle",      -- idle | press | pan | pinch | drag | turn
        first = nil, second = nil,
        waiting = nil,      -- a second finger that hasn't shown yet that it means to pinch
        clock = 0,
        lastTap = nil,
    }, Gestures)
end

function Gestures:isIdle()
    return self.mode == "idle"
end

function Gestures:update(dt)
    self.clock = self.clock + dt
end

function Gestures:_reset()
    self.mode, self.first, self.second, self.waiting, self.doubt = "idle", nil, nil, nil, nil
end

function Gestures:_find(id)
    if self.first and self.first.id == id then return self.first end
    if self.second and self.second.id == id then return self.second end
    if self.waiting and self.waiting.id == id then return self.waiting end
    return nil
end

-- since: when it came down, if that wasn't now
function Gestures:down(id, x, y, isMouse, since)
    -- The same id going down twice means its release was lost.
    if self:_find(id) then self:cancel() end

    if self.mode == "idle" then
        local kind, data = self.h:hit(x, y)
        if not kind then return end
        self.first = {
            id = id, kind = kind, data = data, mouse = isMouse or false,
            x0 = x, y0 = y, x = x, y = y, inside = true, t = since or self.clock,
        }
        self.mode = "press"
        self.h:press(kind, data)
        return
    end

    if self.waiting then return end
    local second = { id = id, x = x, y = y, x0 = x, y0 = y, t = self.clock, mouse = isMouse or false }
    if self.mode == "pan" and self.h:canPinch(x, y) then
        self.waiting = second
        self:_pinch(self.first.x, self.first.y)
    elseif self.mode == "press" then
        local a = self.first
        second.pinch = self.h:canPinch(x, y) and self.h:canPinch(a.x0, a.y0)
        second.rested = self.clock - a.t >= Gestures.REST
        if second.rested and not (second.pinch and self.h:hit(x, y) == "board") then self:_takeOver(second)
        else self.waiting = second end
    end
end

-- The first finger only rests there, or is gone without a word: the second one plays instead
function Gestures:_takeOver(w)
    self.h:unpress()
    self:_reset()
    self.lastTap = nil
    self:down(w.id, w.x0, w.y0, w.mouse)
end

-- Starts pinching with the waiting finger, from where the first one was at (x, y)
function Gestures:_pinch(x, y)
    local w = self.waiting
    if self.mode == "press" then self.h:unpress() end
    self.second, self.waiting = w, nil
    self.mode, self.lastTap = "pinch", nil
    self.h:pinchStart(x, y, w.x0, w.y0)
end

local function far(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

function Gestures:_meansToPinch()
    local a, b = self.first, self.waiting
    local spread = far(a.x, a.y, b.x, b.y) - far(a.x0, a.y0, b.x0, b.y0)
    return math.abs(spread) >= Gestures.SPREAD
        or far(a.x, a.y, a.x0, a.y0) >= Gestures.TOGETHER and far(b.x, b.y, b.x0, b.y0) >= Gestures.TOGETHER
end

function Gestures:_movePress(t)
    local dx, dy = t.x - t.x0, t.y - t.y0
    local far = dx * dx + dy * dy > Gestures.SLOP * Gestures.SLOP

    if t.kind == "board" then
        if far then
            self.mode = "pan"
            self.lastTap = nil
            self.h:panStart(t.x, t.y)
        end
        return
    end

    if t.kind == "turn" or t.kind == "handle" then
        if far then
            self.mode = "turn"
            self.lastTap = nil
            self.h:unpress()
            self.h:turnStart(t.data, t.x0, t.y0, t.x, t.y)
        end
        return
    end

    if t.kind == "piece" or t.kind == "tray" then
        local pickUp = far
        if t.kind == "tray" then
            pickUp = far and (-dy > math.abs(dx) or -dy >= Gestures.UP or self.h:leftTray(t.x, t.y))
        end
        if pickUp then
            self.mode = "drag"
            self.lastTap = nil
            self.h:unpress()
            self.h:dragStart(t.kind, t.data, t.x0, t.y0, t.x, t.y, t.mouse)
            return
        end
        if t.kind == "piece" then return end
    end

    local inside = self.h:inside(t.kind, t.data, t.x, t.y)
    if inside ~= t.inside then
        t.inside = inside
        if inside then self.h:press(t.kind, t.data) else self.h:unpress() end
    end
end

function Gestures:move(id, x, y)
    local t = self:_find(id)
    if not t or (t.x == x and t.y == y) then return end
    local dx, dy = x - t.x, y - t.y
    t.x, t.y = x, y

    if self.mode == "press" and self.waiting and self.waiting.pinch and self:_meansToPinch() then
        self:_pinch(self.first.x0, self.first.y0)
        self.h:pinchMove(self.first.x, self.first.y, self.second.x, self.second.y)
    elseif t == self.waiting then
        return
    elseif self.mode == "press" then
        if self.waiting and self.waiting.pinch and far(t.x, t.y, t.x0, t.y0) > Gestures.SLOP then
            self.doubt = self.doubt or self.clock
            if self.clock - self.doubt < Gestures.DOUBT then return end
        end
        self:_movePress(t)
        if self.mode == "pan" and self.waiting and self.waiting.pinch then self:_pinch(t.x, t.y)
        elseif self.mode ~= "press" then self.waiting = nil end
    elseif self.mode == "pan" then
        self.h:panMove(dx, dy, x, y)
    elseif self.mode == "drag" then
        self.h:dragMove(x, y)
    elseif self.mode == "turn" then
        self.h:turnMove(x, y)
    elseif self.mode == "pinch" then
        self.h:pinchMove(self.first.x, self.first.y, self.second.x, self.second.y)
    end
end

function Gestures:_tap(t)
    self.h:unpress()
    if not t.inside then return end

    local last = self.lastTap
    self.lastTap = nil
    if t.kind == "board" then
        if last and self.clock - last.t <= Gestures.DOUBLE_TIME
            and math.abs(t.x - last.x) <= Gestures.DOUBLE_DIST
            and math.abs(t.y - last.y) <= Gestures.DOUBLE_DIST
            and self.h:doubleTap(t.x, t.y) then
            return
        end
        self.lastTap = { t = self.clock, x = t.x, y = t.y }
    end
    self.h:tap(t.kind, t.data, t.x, t.y)
end

function Gestures:up(id, x, y)
    local t = self:_find(id)
    if not t then return end
    if x and y then self:move(id, x, y) end
    if t == self.waiting then
        self.waiting = nil
        if t.rested then                   -- a tap next to a resting hand
            self:_takeOver(t)
            self:up(id, x, y)
        end
        return
    end
    if self.mode == "press" and self.doubt then self:_movePress(t) end      -- it never became a pinch
    local mode = self.mode

    if mode == "pinch" then
        local rest = (t == self.first) and self.second or self.first
        self.first, self.second = rest, nil
        self.mode = "pan"
        self.h:panStart(rest.x, rest.y)
        return
    end

    -- Go idle first: the handler may leave the scene or restart it.
    local w = self.waiting
    self:_reset()
    if mode == "press" then
        self:_tap(t)
        -- Two thumbs in turn: the second one was down before the first was up. After a tap on the
        -- board it may be a palm, and a button may have opened another board
        if w and (t.kind == "tray" or t.kind == "turn" or t.kind == "handle") and self.clock - w.t < Gestures.REST then
            self:down(w.id, w.x0, w.y0, w.mouse)
            self:move(w.id, w.x, w.y)
        end
    elseif mode == "pan" then
        self.h:panEnd()
    elseif mode == "drag" then
        self.h:dragEnd(t.x, t.y)
    elseif mode == "turn" then
        self.h:turnEnd()
    end
end

-- The system took this finger away. Whatever it was doing is called off; the others go on
function Gestures:cancelled(id)
    local t = self:_find(id)
    if not t then return end
    local other = t == self.first and (self.second or self.waiting) or t == self.second and self.first or nil
    if t == self.waiting then
        self.waiting, self.doubt = nil, nil
    elseif self.mode == "pinch" then
        self.first, self.second, self.mode = other, nil, "pan"
        self.h:panStart(other.x, other.y)
    else
        self:cancel()
        if other then
            self:down(other.id, other.x0, other.y0, other.mouse)
            self:move(other.id, other.x, other.y)
        end
    end
end

function Gestures:cancel()
    local mode = self.mode
    self:_reset()
    self.lastTap = nil
    if mode == "press" then
        self.h:unpress()
    elseif mode == "drag" then
        self.h:dragCancel()
    elseif mode == "turn" then
        self.h:turnCancel()
    elseif mode == "pan" or mode == "pinch" then
        self.h:gestureCancel()
    end
end

return Gestures

-- A monkey at the game: it taps, drags, turns, pinches, lets go in the middle, is called away, turns the phone, closes the app and comes back, all at random.
-- Whatever it does, nothing may break. In the real game: tools/play.ps1 monkey. Without graphics, and much faster: lua tools/lab/main.lua monkey <seed> <steps>
--
-- world: scene() the scene that runs now; update(dt); restart(how) closes the app, "killed" without a word to it, and opens it again.

local Levels  = require "game.level_book"
local Board   = require "game.board"
local Sandbox = require "game.sandbox"
local Screen  = require "game.screen"

local Monkey = {}
Monkey.__index = Monkey

local SIZES = { { 375, 667 }, { 390, 766 }, { 320, 568 }, { 430, 850 }, { 440, 880 } }

function Monkey.new(world, seed)
    math.randomseed(seed); for _ = 1, 10 do math.random() end
    return setmetatable({ world = world, seed = seed, steps = 0, log = {}, down = {}, best = {}, seen = {} }, Monkey)
end

local rnd = math.random
local function pick(list) return list[rnd(#list)] end
function Monkey:say(what) self.log[#self.log + 1] = what; if #self.log > 60 then table.remove(self.log, 1) end end
function Monkey:wait(n, dt) for _ = 1, n or 1 do self.world.update(dt or pick({ 1 / 60, 1 / 60, 1 / 60, 1 / 120, 1 / 30 })) end end

-- Everything on the layout that has a place and a name
local function rects(t, out, depth)
    for _, v in pairs(t) do if type(v) == "table" then
        if v.x and v.y and v.w and v.h and v.id then out[#out + 1] = v elseif depth < 2 then rects(v, out, depth + 1) end
    end end
    return out
end
-- Something worth touching: a button, a piece, a piece in the tray, a square, a handle, or anywhere
function Monkey:spot()
    local s = self.world.scene()
    local L, how = s.view.layout, rnd(10)
    if how <= 4 then
        local all = rects(L, {}, 0)
        table.sort(all, function(p, q) if p.id ~= q.id then return p.id < q.id elseif p.x ~= q.x then return p.x < q.x end return p.y < q.y end)
        local r = pick(all)
        if r then return r.x + r.w * (0.2 + 0.6 * rnd()), r.y + r.h * (0.2 + 0.6 * rnd()), r.id end
    elseif how <= 7 and not s.view.screen then
        local keys = {}
        for key in pairs(s.grid.cells) do keys[#keys + 1] = key end
        table.sort(keys)
        local key = pick(keys)
        if key then
            local x, y = key:match("^(-?%d+),(-?%d+)$")
            local px, py = s.cam:cellCentre(tonumber(x), tonumber(y))
            local off = s.cam.cs * (rnd() < 0.5 and 0 or 0.7)
            return px + (rnd() * 2 - 1) * off, py + (rnd() * 2 - 1) * off, "piece " .. key
        end
    end
    return rnd() * Screen.w, rnd() * Screen.h, "anywhere"
end

function Monkey:touch(what, id, x, y)
    local s = self.world.scene()
    self:say(("%s %d %.0f,%.0f"):format(what, id, x or 0, y or 0))
    if what == "down" then self.down[id] = { x = x, y = y }; s:touchpressed(id, x, y)
    elseif what == "move" then self.down[id] = { x = x, y = y }; s:touchmoved(id, x, y)
    elseif what == "up" then self.down[id] = nil; s:touchreleased(id, x, y)
    else self.down[id] = nil; s:touchcancelled(id) end
end
function Monkey:lift()
    for id, at in pairs(self.down) do self:touch(rnd() < 0.15 and "cancel" or "up", id, at.x, at.y) end
end

local ACTS = {}
local function act(weight, name, run) ACTS[#ACTS + 1] = { weight = weight, name = name, run = run } end
act(30, "tap", function(self)
    local x, y, id = self:spot(); self:say("tap " .. tostring(id))
    for _ = 1, pick({ 1, 1, 1, 2, 3 }) do self:touch("down", 1, x, y); self:wait(rnd(0, 4)); self:touch("up", 1, x, y); self:wait(rnd(0, 3)) end
end)
act(20, "drag", function(self)
    local s = self.world.scene()
    local x, y = self:spot()
    if rnd() < 0.5 and not s.view.screen and #s.view.layout.tray > 0 then local r = pick(s.view.layout.tray); x, y = r.x + r.w / 2, r.y + r.h / 2 end
    local x1, y1 = self:spot()
    self:touch("down", 1, x, y); self:wait(rnd(0, 20))
    local n = rnd(1, 12)
    for i = 1, n do self:touch("move", 1, x + (x1 - x) * i / n, y + (y1 - y) * i / n); self:wait(rnd(0, 2)) end
    self:wait(rnd(0, 30))
    if rnd() < 0.85 then self:touch(rnd() < 0.1 and "cancel" or "up", 1, x1, y1) end
end)
act(8, "fingers", function(self)
    for id = 1, rnd(2, 4) do if not self.down[id] then local x, y = self:spot(); self:touch("down", id, x, y); self:wait(rnd(0, 3)) end end
    for _ = 1, rnd(0, 15) do
        local id = rnd(1, 4); local at = self.down[id]
        if at then self:touch("move", id, at.x + rnd(-60, 60), at.y + rnd(-60, 60)) end
        self:wait(rnd(0, 2))
    end
end)
act(4, "circle", function(self)                              -- around the levels, or around a piece
    local s = self.world.scene()
    local c, r = s.view.layout.dial, s.view.layout.dial.r
    local a = rnd() * 6.3
    self:touch("down", 1, c.x + r * math.cos(a), c.y + r * math.sin(a))
    for _ = 1, rnd(3, 25) do a = a + (rnd() - 0.3) * 0.5; self:touch("move", 1, c.x + r * math.cos(a), c.y + r * math.sin(a)); self:wait(rnd(0, 2)) end
    self:touch("up", 1, c.x + r * math.cos(a), c.y + r * math.sin(a))
end)
act(6, "bulb", function(self)
    local s = self.world.scene(); local r = s.view.layout.hint
    if r then for _ = 1, rnd(1, 5) do self:touch("down", 1, r.x + r.w / 2, r.y + r.h / 2); self:touch("up", 1, r.x + r.w / 2, r.y + r.h / 2); self:wait(rnd(1, 40)) end end
end)
act(5, "follow", function(self)                              -- does what the bulb says, by the shortest way
    local s = self.world.scene()
    self:lift()                                              -- no hand can take a piece away that another one holds
    if not s.level or s.view.screen or s.view.drag then return end
    for _ = 1, rnd(1, 8) do
        local near = Levels.closest(s.level, s.grid); local p = near.next
        if p then
            if near.there then s:_delete(p.x, p.y) elseif near.from then s:_delete(near.from.x, near.from.y) end
            if (Levels.left(s.level, s.grid)[p.type] or 0) > 0 and not s.grid:get(p.x, p.y) then s:_place(p.x, p.y, p.type, p.config) end
        elseif near.lift then s:_delete(near.lift.x, near.lift.y) end
        self:wait(rnd(1, 60))
        if s.view.won then break end
    end
end)
act(5, "solve", function(self)
    local s = self.world.scene()
    self:lift()
    if not s.level or s.view.screen or s.view.drag or s.view.modal then return end
    for key in pairs(s.grid.cells) do if not Levels.read(s.level).fixed[key] then local x, y = key:match("^(-?%d+),(-?%d+)$"); s:_delete(tonumber(x), tonumber(y)) end end
    for _, step in ipairs(s.level.steps or {}) do local p = Levels.pieces(step[1])[1]; if not s.grid:get(p.x, p.y) then s:_place(p.x, p.y, p.type, p.config); self:wait(90, 1 / 60); s:_delete(p.x, p.y) end end
    Levels.solve(s.level, s.grid); s:_edited()
    self:wait(rnd(1, 300), 1 / 60)
end)
act(5, "on", function(self)
    local s = self.world.scene(); local r = s.view.won and s.view.layout.next
    if r then for _ = 1, rnd(1, 3) do self:touch("down", 1, r.x + r.w / 2, r.y + r.h / 2); self:touch("up", 1, r.x + r.w / 2, r.y + r.h / 2); self:wait(rnd(0, 20)) end end
end)
act(3, "called", function(self) local s = self.world.scene(); s:focus(false); if rnd() < 0.5 then self:wait(1, pick({ 0.3, 5, 600 })) end; s:focus(true) end)
act(2, "turned", function(self)
    local size = pick(SIZES); local w, h = size[1], size[2]
    if rnd() < 0.4 then w, h = h, w end
    self:say("size " .. w .. "x" .. h); self.world.resize(w, h); self:wait(rnd(0, 10))
    if w > h then self:lift(); self.world.resize(h, w) end
end)
act(2, "back", function(self) self.world.scene():back() end)
act(4, "waits", function(self) self:wait(rnd(1, 200)) end)
act(1, "hiccup", function(self) self:wait(1, pick({ 0.3, 1, 30 })) end)
act(2, "closed", function(self)
    local s = self.world.scene()
    self:lift(); self:wait(1)
    local killed = rnd() < 0.4
    local level, cells = s.level, Board.encode(s.grid)
    if not killed then s:focus(false) end
    local was = self:solved()
    self.world.restart(killed)
    self.down = {}
    s = self.world.scene()
    if not killed then
        assert((s.level and s.level.id) == (level and level.id), "another board after the app was closed: " .. tostring(level and level.id) .. ", now " .. tostring(s.level and s.level.id))
        if not (level and level.endless) then
            local function pieces(text) local out = {}; for one in text:gmatch("[^;]+") do out[#out + 1] = one:match("^(%-?%d+,%-?%d+,%u+)") end table.sort(out); return table.concat(out, ";") end
            assert(pieces(cells) == pieces(Board.encode(s.grid)), "other pieces after the app was closed: " .. pieces(cells) .. " | " .. pieces(Board.encode(s.grid)))
        end
        for id in pairs(was) do assert(s.solved[id], id .. " isn't solved any more") end
    end
    self.best = {}; for id in pairs(s.solved) do self.best[id] = true end
end)
local TOTAL = 0; for _, a in ipairs(ACTS) do TOTAL = TOTAL + a.weight end

function Monkey:solved() local out = {}; for id in pairs(self.world.scene().solved) do out[id] = true end return out end

-- What has to be true at any time
function Monkey:look()
    local s = self.world.scene()
    local view = s.view
    for id in pairs(self.best) do assert(s.solved[id], id .. " isn't solved any more") end
    for id in pairs(s.solved) do self.best[id] = true end
    if s.level then
        local l = Levels.read(s.level)
        for key, p in pairs(l.fixed) do local c = s.grid.cells[key]; assert(c and c.type == p.type, "a piece of the level is gone: " .. key) end
        local used = {}
        for key, c in pairs(s.grid.cells) do if not l.fixed[key] then used[c.type] = (used[c.type] or 0) + 1 end end
        for type, n in pairs(used) do assert(n <= (l.give[type] or 0), "more " .. type .. " than there are: " .. n) end
        for type, n in pairs(Levels.left(s.level, s.grid)) do assert(n >= 0, type .. " " .. n) end
    end
    for key, c in pairs(s.grid.cells) do
        if c.glass then for _, k in ipairs({ "r", "g", "b" }) do local v = c.glass[k]; assert(v == v and v >= 0 and v < 1e4, "glass " .. key .. " " .. tostring(v)) end end
        assert(not s.grid:getHole(tonumber(key:match("^(-?%d+)")), tonumber(key:match("(-?%d+)$"))), "a piece on a ring at " .. key)
    end
    for key, b in pairs(view.beams or {}) do local sum = b.r + b.g + b.b; assert(sum == sum and sum >= 0 and sum < 1e5, "light " .. key .. " " .. tostring(sum)) end
    if view.screen == "levels" then assert(view.dial, "no chapter on the levels screen") end
    local where = view.screen or s.level and (s.level.endless and s.level.id or "level") or "mine"
    self.seen[where] = (self.seen[where] or 0) + 1
    -- With no finger on the screen nothing is held
    if not next(self.down) then
        assert(not view.drag, "a piece in the hand, and no finger"); assert(not s.spin and not s.flip and not s.swipe, "something turns, and no finger")
        assert(s.gestures:isIdle(), "gestures aren't idle, and no finger")
    end
end

function Monkey:step()
    self.steps = self.steps + 1
    local at = rnd() * TOTAL
    for _, a in ipairs(ACTS) do
        at = at - a.weight
        if at <= 0 then self.last = a.name; self:say("-- " .. a.name); a.run(self); break end
    end
    if rnd() < 0.7 then self:lift() end
    self:wait(rnd(0, 6))
    self:look()
end

-- n steps. Returns nil, or what went wrong and what it had done before
function Monkey:play(n)
    for _ = 1, n do
        local ok, err = xpcall(function() self:step() end, debug.traceback)
        if not ok then return ("seed %d, step %d, %s: %s\n%s"):format(self.seed, self.steps, tostring(self.last), err, table.concat(self.log, "; ", math.max(1, #self.log - 24))) end
    end
end

-- Saves to begin with: nobody, somebody in every chapter, and somebody at the end
function Monkey.save(k)
    local ids = {}
    local n = ({ 0, 0, 3, 7, 11, 19, 28, 33, 37, 41, 46, 49, 50, 50, 50 })[k % 15 + 1]
    for i = 1, n do if k % 3 > 0 or i % 10 ~= 4 then ids[#ids + 1] = Levels.LIST[i].id end end
    return { solved = table.concat(ids, ","), open = n == 0 and "" or k % 4 == 0 and "mine" or "level:" .. Levels.LIST[math.min(50, n + 1)].id }
end

return Monkey
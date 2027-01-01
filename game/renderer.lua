-- Draws Chromatic Flow from a view table supplied by the scene. The scene owns
-- state and input; nothing here changes the game. Board drawing is in this file,
-- piece glyphs in pieces.lua, and the HUD, dock and panels in ui.lua.

local Style     = require "game.style"
local Glass     = require "game.glass"
local Pieces    = require "game.pieces"
local Particles = require "game.particles"
local Goals     = require "game.goals"
local Objects   = require "game.objects"
local UI        = require "game.ui"
local Home      = require "game.home"
local Grip      = require "game.grip"
local Layout    = require "game.layout"
local Levels    = require "game.level_book"
local Mini      = require "game.miniature"
local Modal     = require "game.modal"
local Snippets  = require "game.snippets"
local Light     = require "game.light"
local Steady    = require "game.steady"
local W         = require "game.widgets"
local Energy    = require "game.energy"
local FinaleView = require "game.finale_view"
local Ready     = require "game.ready"
require "game.ready_list"

local Renderer = {}

local FLOW_SPEED    = Style.FLOW
local FACES         = { "N", "E", "S", "W" }

local lastGrid = nil
local litHoles = {}         -- which targets are lit
local opened = true          -- a board has just come up: what is lit on it isn't news
local litAt = setmetatable({}, { __mode = "k" })     -- when each target sends out its halo: once the level is solved
local HALO_TIME = 0.25
local tookAt = setmetatable({}, { __mode = "k" })    -- when each last took in light for the player,
local tookFor = setmetatable({}, { __mode = "k" })   -- and after which change of the board that was
local celebrated = nil     -- the win whose rings have been told when to send out theirs

-- ── Helpers ──────────────────────────────────────────────────────────────────

local parsed = {}
local function parseKey(key)
    local p = parsed[key]
    if not p then
        local x, y, d = key:match("^(-?%d+),(-?%d+),?([NESW]?)$")
        if not x then return nil end
        p = { x = tonumber(x), y = tonumber(y), d = d, key = key }
        if d ~= "" then
            local dx, dy = Style.dir(d)
            p.cell = p.x .. "," .. p.y
            p.ahead = (p.x + dx) .. "," .. (p.y + dy)
            p.behind = (p.x - dx) .. "," .. (p.y - dy)
            p.against = p.cell .. "," .. Style.opposite(d)
            p.aheadAgainst = p.ahead .. "," .. Style.opposite(d)
            p.next, p.previous = p.ahead .. "," .. d, p.behind .. "," .. d
        else
            -- Where light arriving at each face of this cell comes from
            p.from, p.out = {}, {}
            for _, f in ipairs(FACES) do
                local dx, dy = Style.dir(f)
                p.out[f] = p.x .. "," .. p.y .. "," .. f
                p.from[f] = (p.x + dx) .. "," .. (p.y + dy) .. "," .. Style.opposite(f)
            end
        end
        parsed[key] = p
    end
    return p
end

local function intensity(b)
    return b and ((b.r or 0) + (b.g or 0) + (b.b or 0)) or 0
end

local function center(cam, gx, gy)
    return cam.x + (gx - 0.5) * cam.cs, cam.y + (gy - 0.5) * cam.cs
end

-- What can be seen of a board, in squares, and what is just outside of that: glows are wide. A small board is all there
local left, right, top, bottom = 0, 0, 0, 0
local function lookAt(cam)
    local r, more = cam.play, 2.5
    if not r then left, right, top, bottom = -1e9, 1e9, -1e9, 1e9; return end
    left, right = (r.x - cam.x) / cam.cs - more, (r.x + r.w - cam.x) / cam.cs + 1 + more
    top, bottom = (r.y - cam.y) / cam.cs - more, (r.y + r.h - cam.y) / cam.cs + 1 + more
end
local function away(p) return p.x < left or p.x > right or p.y < top or p.y > bottom end

-- The beam arriving at a face of the piece in cell p. A target next door absorbs
-- its light, though the solver still lists that beam in the target's cell. Neither does light
-- arrive that has run into another beam on its way.
local boards = 0                          -- looked at so far, see findCollisions
local function arriving(p, f, view)
    local beam = view.beams[p.from[f]]
    if intensity(beam) <= 0.012 then return nil end
    local dx, dy = Style.dir(f)
    if view.grid:getHole(p.x + dx, p.y + dy) then return nil end
    local q = parseKey(p.from[f])
    if q.met == boards and q.stop < 1 then return nil end
    return beam
end

-- Viewfinder corners. They frame a cell without boxing in the piece's own outline.
local function corners(cx, cy, half, len, width)
    love.graphics.setLineWidth(width)
    for _, l in ipairs(W.corners(cx, cy, half, len)) do love.graphics.line(l) end
end

-- How strong everything is that is only there to feel good: 0 is none of it, 1 all
local function effects(view)
    local prefs = view.prefs
    if prefs and prefs.calm then return 0 end
    return prefs and prefs.effects or 1
end

-- ── Board ────────────────────────────────────────────────────────────────────

function Renderer.drawBoard(view)
    local cam, cs = view.cam, view.cam.cs
    local room = view.grid.room
    local x0, y0 = cam.x - room * cs, cam.y - room * cs
    local w, h = (view.grid.gridW + 2 * room) * cs, (view.grid.gridH + 2 * room) * cs
    Style.color(Style.board)
    love.graphics.rectangle("fill", x0, y0, w, h, cs * 0.25, cs * 0.25)

    love.graphics.setLineWidth(1)
    Grip.lines(view, x0, y0, w, h)
end

-- ── Beams ────────────────────────────────────────────────────────────────────

-- Beams that run into each other head-on stop there. That is only how it looks: no piece takes
-- light in on a side where it sends light out, so what would go on past there never did anything.
-- The rules don't know about it.

-- Is there light coming the other way in this cell?
local function facing(p, view)
    if view.grid:getHole(p.x, p.y) then return false end
    -- Light leaving a piece meets what comes from the next cell, unless that ends in a ring there
    local leaving = view.grid.cells[p.cell]
    local ahead = leaving and parseKey(p.ahead)
    if ahead and view.grid:getHole(ahead.x, ahead.y) then return false end
    return intensity(view.beams[leaving and p.aheadAgainst or p.against]) > 0.012
end

local FADING = 0.15                       -- the solver's, per cell
local SPLASH = 1.2                        -- cells before that point where it shows, glow and all
local ROOM = 0.35                         -- they keep this far from mirrors, if there is as much
local way, bends = {}, {}                 -- used again and again, because this runs on every frame

-- Notes for a beam where it stops, measured like t0 and t1. at: how far along the way its cell is;
-- step: 1 along the way, -1 against it; straight: is there no mirror between here and there?
local function note(p, at, step, stop, straight, contact)
    p.met, p.stop, p.step, p.contact = boards, (stop - at) * step, step, contact
    p.splash = straight and p.stop - 0.5 < SPLASH and p.stop or nil
end

-- How far the swells that get there now push the front to and fro, in cells, the way the first one goes.
-- Only drawn: for everything else they meet in the middle of that
local PUSH = 0.13
local function pushOf(e, flow)
    return PUSH * (Style.swellAt(e.oneAt - flow, flow) - Style.swellAt(e.twoAt - flow, flow))
end

-- Finds the whole way of two beams that run into each other, from piece to piece and around
-- mirrors, and notes where they do for every stretch of both. That is where they are equally
-- bright: the stronger one pushes the other back. Worked out once for each pair.
local function collide(p, view, again)
    if p.met == boards then return end
    local cells, beams = view.grid.cells, view.beams
    local first = p                       -- back to where this beam comes from
    for _ = 1, 999 do
        local cell = cells[first.cell]
        if cell and cell.type ~= "MIRROR" then break end
        local before = cell and parseKey(first.cell).from[Objects.MIRROR_REDIRECT[cell.config.orient][first.d]] or first.previous
        if not beams[before] then return end
        first = parseKey(before)
    end
    local n, b, last = 1, 1, first        -- and on to where it goes. way[i] starts i - 1 cells along
    way[1], bends[1] = first, 0.5
    for _ = 1, 999 do
        local cell, on = cells[last.ahead], last.next
        if cell and cell.type ~= "MIRROR" then break end
        if cell then on = parseKey(last.ahead).out[Objects.MIRROR_REDIRECT[cell.config.orient][Style.opposite(last.d)]] end
        if not beams[on] then return end
        n, last = n + 1, parseKey(on)
        way[n] = last
        if cell then b = b + 1; bends[b] = n - 1 end
    end
    local back = parseKey(last.aheadAgainst)       -- where the other one starts
    local mine, other = intensity(beams[first.key]), intensity(beams[back.key])
    if mine <= 0 or other <= 0 then return end
    -- Always from the same end, whichever beam was looked at first
    if not again and (back.y < first.y or back.y == first.y and (back.x < first.x or back.x == first.x and back.d < first.d)) then
        return collide(back, view, true)
    end
    b = b + 1
    bends[b] = math.max(0.5, n - 0.5)
    local stop = n / 2 + math.log(mine / other) / (2 * FADING)
    stop = math.max(0.5, math.min(bends[b], stop))
    local i = 1
    while i < b - 1 and bends[i + 1] < stop do i = i + 1 end
    local from, to = bends[i], bends[i + 1]
    local room = math.min(ROOM, (to - from) / 2)
    stop = math.max(from + room, math.min(to - room, stop))
    from, to = i == 1 and 0 or from, i == b - 1 and n or to
    local list = view.contacts
    list.n = list.n + 1
    local e = list[list.n] or {}
    list[list.n] = e
    for k = 1, n do
        local at = k - 1
        note(way[k], at, 1, stop, at >= from, e)
        if not cells[way[k].cell] then note(parseKey(way[k].against), at, -1, stop, at <= to, e)
        elseif k > 1 then note(parseKey(way[k - 1].aheadAgainst), at, -1, stop, at <= to, e) end
    end
    note(back, n, -1, stop, n <= to, e)
    -- Where it is, which way the first one was going, and both lights
    local at = way[n]
    for k = 1, n do if way[k].stop <= (cells[way[k].ahead] and 1 or 0.5) then at = way[k]; break end end
    local dx, dy = Style.dir(at.d)
    e.x, e.y, e.dx, e.dy = at.x - 0.5 + dx * at.stop, at.y - 0.5 + dy * at.stop, dx, dy
    local one, two = beams[first.key], beams[back.key]          -- a mirror doesn't change a color
    e.one, e.two = Style.light(one.r, one.g, one.b), Style.light(two.r, two.g, two.b)
    -- How far both lights have come by then, see Style.swellAt
    e.oneAt, e.twoAt = (one.along or 0) + stop, (two.along or 0) + n - stop
    e.strongOne = Style.beamAlpha(mine * math.exp(-FADING * stop))
    e.strongTwo = Style.beamAlpha(other * math.exp(-FADING * (n - stop)))
end

-- For everything that asks where beams stop: before a board is drawn, and before its motes are. The
-- picture right after Renderer.update shows the same light, so what that has found still holds
local known = nil                         -- the view that is so, until its picture
local function findCollisions(view)
    boards = boards + 1
    view.contacts = view.contacts or {}
    view.contacts.n = 0
    for key, beam in pairs(view.beams or {}) do
        if intensity(beam) > 0.012 then
            local p = parseKey(key)
            if facing(p, view) then collide(p, view) end
        end
    end
end

-- Where a beam that starts here runs into another one, for its motes: the contact, and which way along it this one goes
local function meeting(key)
    local p = parseKey(key)
    if p.met == boards then return p.contact, p.step end
end

-- Does this piece take in light that goes this way?
local function takes(cell, d)
    local c, f = cell.config, Style.opposite(d)
    if cell.type == "ORB" then
        for _, out in ipairs(c.outputs) do if out == f then return false end end
        return true
    end
    return cell.type == "PRISM" and c.inputFace == f or cell.type == "BOOSTER" and (c.passFace == f or c.feedFace == f)
end

function Renderer.drawBeams(view)
    local beams, grid, cam = view.beams, view.grid, view.cam
    if not beams then return end
    Light.draw(view)                           -- on the board, under all beams
    lookAt(cam)
    Style.swells(Energy.swells(view))
    local cs = cam.cs
    -- With reduced motion beams are flat: no pulses, not even ones that stand still
    local calm = view.prefs and view.prefs.calm
    local shapes = view.prefs and view.prefs.shapes
    local flow = calm and 0.5 or (view.time or 0) * FLOW_SPEED
    local phase = flow % 1
    -- The light of the room says what a beam does to the board around it. Then its glow is only its own edge: a wide one would
    -- be added to that of the next beam, and red and green would look yellow where nobody has mixed them
    local lit = Light.shows(view)
    local gw0, gw1, gd0, gd1, gk = 0.75, 0.35, 0.6, 0.2, 0.30
    local over, back, wide = 0.35, 0.12, 0.8          -- where it runs into another one: how far on it goes, and the dot there
    if lit then gw0, gw1, gd0, gd1, gk, over, back, wide = 0.45, 0.18, 0.45, 0.12, 0.20, 0.08, 0.25, 0.45 end

    local cells = grid.cells
    if known ~= view then findCollisions(view) end
    known = nil
    for i = 1, view.contacts.n do
        local e = view.contacts[i]
        e.push = not calm and not shapes and Style.meetingMoves() and pushOf(e, flow) or 0
    end
    -- Glows, then beams, then any shapes: each pass keeps to one kind of drawing,
    -- which LÖVE can send to the GPU in a few batches.
    for pass = 1, shapes and 3 or 2 do
        love.graphics.setBlendMode(pass == 1 and "add" or "alpha")
        if pass == 2 then Style.beginBeams() end
        for key, beam in pairs(beams) do
            local I = intensity(beam)
            -- However faint: up to where it runs into another one it is there
            local p = I > 0 and parseKey(key)
            if p and (I > 0.012 or p.met == boards) and not away(p) then
                local dx, dy = Style.dir(p.d)
                -- The segment runs from t0 to t1 along the direction of travel,
                -- with 0 at the cell centre.
                local t0, t1 = -0.5, 0.5
                local here = cells[p.cell]
                if here then t0 = 0 end
                -- Out of a piece it starts at the point: before that it is drawn with the piece, see Pieces.draw. While that still flies to its square
                -- there is none
                local coming = here and view.anims and not calm and view.anims[p.cell]
                local from = here and here.type ~= "MIRROR" and not (coming and ((coming.dx or 0) ~= 0 or (coming.dy or 0) ~= 0))
                if grid:getHole(p.x, p.y) then t1 = -0.36
                elseif cells[p.ahead] then
                    -- Light runs right up to a mirror, so you see it bounce
                    t1 = cells[p.ahead].type == "MIRROR" and 1 or 0.62
                end

                -- Up to where it runs into another one, and not on from there
                local stop, splash = p.met == boards and p.stop or nil, nil
                if stop then
                    local push = p.contact.push * p.step
                    stop, splash = stop + push, p.splash and p.splash + push
                end
                if from and pass == 2 then t0 = Pieces.LEAVE end
                local goes = not stop or stop > t0
                local ends = goes and stop and stop <= t1
                if ends then t1 = stop end

                local cx, cy = center(cam, p.x, p.y)
                local c = Style.light(beam.r or 0, beam.g or 0, beam.b or 0)
                -- Faint beams look faint, so fading over distance is visible
                local a = Style.beamAlpha(I)
                local s = math.min(I, 3)

                if not goes then              -- nothing of it gets here
                elseif pass == 1 then
                    -- Next to a piece the glow fades towards its middle, where a round one
                    -- takes over
                    local gw, ga, gd = cs * (gw0 + gw1 * s), gk * a, cs * (gd0 + gd1 * s)
                    local g0, g1 = t0, ends and t1 or math.min(t1, 0.5)
                    if t0 == 0 then
                        g0 = math.min(0.5, t1)
                        Style.glowLine(cx, cy, cx + dx * g0 * cs, cy + dy * g0 * cs, gw, c, ga, "in")
                        Style.glowDot(cx, cy, gd, c, 0.22 * a)
                    end
                    if ends then                -- it reaches a little further than the beam
                        Style.glowLine(cx + dx * t1 * cs, cy + dy * t1 * cs, cx + dx * (t1 + over) * cs, cy + dy * (t1 + over) * cs, gw, c, ga, "out")
                        Style.glowDot(cx + dx * (t1 - back) * cs, cy + dy * (t1 - back) * cs, cs * wide, c, 0.45 * a)
                    elseif cells[p.ahead] and t1 > 0 then
                        Style.glowLine(cx + dx * 0.5 * cs, cy + dy * 0.5 * cs, cx + dx * cs, cy + dy * cs, gw, c, ga, "out")
                        Style.glowDot(cx + dx * cs, cy + dy * cs, gd, c, 0.22 * a)
                    end
                    if g1 > g0 then Style.glowLine(cx + dx * g0 * cs, cy + dy * g0 * cs, cx + dx * g1 * cs, cy + dy * g1 * cs, gw, c, ga, t1 == -0.36 and "out") end
                elseif pass == 2 then
                    -- Waves travelling along the beam show which way the light goes;
                    -- with shapes on, those do it instead
                    local moved = not shapes and not calm and Style.flowAt(flow, beam) or nil
                    -- A wide one is as narrow as the glass where it comes out of it and where it goes in
                    local behind, ahead = cells[p.behind], cells[p.ahead]
                    local out = here and here.type ~= "MIRROR" and 0 or not here and behind and behind.type ~= "MIRROR" and 1 or nil
                    local into = ahead and not ends and takes(ahead, p.d) and 1 or nil
                    local near = here and (ahead or grid:getHole(p.x + dx, p.y + dy)) or grid:getHole(p.x, p.y)
                    Style.beam(cx, cy, dx, dy, t0, t1, cs, I, c, moved, 0, splash, ends and 9 or t1 ~= 0.5 and t1 or grid:getHole(p.x + dx, p.y + dy) and 0.64 or 9, nil, nil, out, into, near and Style.SHORT or Style.FUNNEL)
                else
                    -- One shape per cell, taking turns between the colours in the
                    -- beam. The count is carried along so a shape keeps its form
                    -- as it crosses from cell to cell.
                    -- They keep clear of pieces and targets, so they can't be taken
                    -- for the arrows there.
                    local u, size = phase - 0.5, math.max(3, math.min(5, cs * 0.11))
                    local clear = (size + 5) / cs
                    local room = 1
                    if cells[p.cell] and cells[p.ahead] then u = 0.5         -- between two pieces side by side
                    elseif cells[p.cell] or grid:getHole(p.x, p.y) then room = 0 end
                    if cells[p.behind] then room = math.min(room, (u + 0.5 - clear) * 8) end
                    if u < 0.5 and (cells[p.ahead] or grid:getHole(p.x + dx, p.y + dy)) then room = math.min(room, (0.5 - clear - u) * 8) end
                    if stop then room = math.min(room, (stop - 0.12 - clear - u) * 8) end
                    if room > 0 then
                        local r, g, b = beam.r or 0, beam.g or 0, beam.b or 0
                        local top = math.max(r, g, b) * 0.15
                        local s1 = r > top and "R" or nil
                        local s2 = g > top and "G" or nil
                        local s3 = b > top and "B" or nil
                        if not s1 then s1, s2, s3 = s2, s3, nil end
                        if not s1 then s1, s2, s3 = s2, s3, nil end
                        if not s2 then s2, s3 = s3, nil end
                        local count = s3 and 3 or s2 and 2 or 1
                        -- Of two colors, the one there is clearly more of comes twice as often
                        local a1, a2 = beam[s1:lower()], s2 and beam[s2:lower()] or 0
                        local more = count == 2 and (a1 > 1.5 * a2 and s1 or a2 > 1.5 * a1 and s2) or nil
                        local turn = (p.x * dx + p.y * dy - math.floor(flow)) % (more and 3 or count)
                        local ch = turn == 0 and s1 or turn == 1 and s2 or more or s3
                        local x, y = cx + dx * u * cs, cy + dy * u * cs
                        Style.color(Style.bg, 0.85 * room)
                        Style.symbol(ch, x, y, size + 1.3, "fill", dx, dy)
                        Style.color(Style.white, math.max(0.7, a) * room)
                        Style.symbol(ch, x, y, size, "fill", dx, dy)
                    end
                end
            end
        end
        if pass == 2 then Style.endBeams() end
        if pass == 2 then Energy.draw(view, "beams") end
    end
end

-- Where light will go if the piece in hand is let go of here: dots in its color, as far as the next piece, the edge, or light that
-- comes the other way. The scene has found that out by the rules, for every piece alike, see CF:_foresee, so without light
-- there are none. A beam that goes that way already says so itself; over any other they are white, or blue ones couldn't be
-- seen on blue
local GUIDE, GUIDE_FADE = 6, 0.16         -- cells
function Renderer.drawGuides(view)
    local d, f = view.drag, view.foreseen
    if not f or not d or not d.valid or d.overTrash or not d.cell or d.cell.x ~= f.x or d.cell.y ~= f.y then return end
    local grid, cam, cs = view.grid, view.cam, view.cam.cs
    local from, here = d.from, parseKey(f.x .. "," .. f.y)
    for _, face in ipairs(FACES) do
        local beam, p = f.beams[here.out[face]], parseKey(here.out[face])
        if intensity(beam) > 0.012 then
            local c = Style.light(beam.r, beam.g, beam.b)
            local dx, dy = Style.dir(face)
            local signs, dots = view.prefs and view.prefs.shapes and Style.signs(beam), 0          -- the shapes of its colors in turn
            for n = 1, GUIDE do
                p = parseKey(p.next)
                if not grid:isInBounds(p.x, p.y) or grid:getHole(p.x, p.y) then break end
                if grid.cells[p.cell] and not (from and from.x == p.x and from.y == p.y) then break end          -- where it was taken from is free then
                local mine, other = intensity(f.beams[p.key]), intensity(f.beams[p.against])
                if mine <= 0.012 then break end
                local now, over, stopped = view.beams[p.key], false, false
                for _, side in ipairs(FACES) do over = over or side ~= face and intensity(view.beams[p.cell .. "," .. side]) > 0.012 end
                Style.color(over and Style.glyph or c, 0.86 * math.exp(-GUIDE_FADE * (n - 1)))
                local cx, cy = center(cam, p.x, p.y)
                for t = -0.25, 0.25, 0.5 do
                    stopped = stopped or other * math.exp(FADING * t) >= mine * math.exp(-FADING * t)
                    local there = intensity(now) > 0.012 and not (p.met == boards and p.stop < t)
                    dots = dots + 1
                    if not stopped and not there then
                        local x, y, r = cx + dx * t * cs, cy + dy * t * cs, math.max(1.5, cs * 0.047)
                        if signs then Style.symbol(signs[dots % #signs + 1], x, y, math.max(3, r * 1.6), "fill", dx, dy) else love.graphics.circle("fill", x, y, r) end
                    end
                end
                if stopped then break end
            end
        end
    end
end

-- ── Targets ──────────────────────────────────────────────────────────────────

local GATE = { E = math.pi, S = -math.pi / 2, W = 0, N = math.pi / 2 }

local RIM = { pts = {}, turned = { long = 0.44, wide = 0.187, thin = 0.143, much = 0.90 } }                   -- the outside of a ring, for light that lands on it
for i = 0, 71 do
    RIM.pts[i * 2 + 1], RIM.pts[i * 2 + 2] = 0.40 * math.cos(i * math.pi / 36), 0.40 * math.sin(i * math.pi / 36)
end

local CHANNELS = { "R", "G", "B" }
local PART_TIME = 0.12                     -- a part of a ring that has just filled
-- Light that has just come in: it swells until the reflection from the hand gets there, as the finger feels it (haptics.lua)
local TOOK_OPEN, TOOK_TIME, TOOK, TOOK_WIDE = 0.105, 0.22, 0.80, 0.40
local function arc(cx, cy, rad, from, to, width)
    love.graphics.setLineWidth(width)
    love.graphics.arc("line", "open", cx, cy, rad, from, to, 36)
end

-- A ring that wants beats is only lit by one: from the picture in which it was dark, or had another color, and as long as beats last at
-- most. Light that was there already, or that stays, has come but isn't what it wants: it lies low at the gate. ring.heart says how
-- much of the light gets to the middle, 0 to 1; rings that want no beats have none. Counted in the time of its machine
local LASTS, SINKS = 2.9, 0.25             -- seconds: the longest beat of any level is 2.6
local beats = setmetatable({}, { __mode = "k" })
local function followBeats(view)
    local goals = view.goals
    if not goals or not goals.on then return end
    for _, ring in ipairs(view.grid:getHoles()) do
        local b = ring.flashes and (beats[ring] or { heart = 0, clock = 0 })
        if b and (b.goals ~= goals or b.edits ~= view.edits or b.clock ~= goals.clock) then
            beats[ring] = b
            if b.goals ~= goals or b.edits ~= view.edits or goals.clock < b.clock then b.edits = view.edits; b.goals, b.dark, b.target, b.age, b.clock = goals, false, nil, nil, 0 end          -- a change on the board
            local dt, on = goals.clock - b.clock, goals.on[ring]
            b.clock = goals.clock
            if on then
                if b.dark or b.target and b.target ~= ring.target then b.age, b.heart = 0, 1 end
                b.dark, b.target, b.age = false, ring.target, b.age and b.age + dt
                if goals:count(ring) >= ring.flashes then b.heart = 1                   -- it has all it wants
                elseif not b.age or b.age > LASTS then b.heart = math.max(0, b.heart - dt / SINKS) end
            elseif on == false then b.dark, b.age, b.heart = true, nil, 0 end
            ring.heart = b.heart
        end
    end
end

local COUNTING = 0.93                      -- how large the pool is there, 1 up to the arc
local LOW = 0.10                           -- from the middle: so far in, and no further, gets light that only stays
function Renderer.drawHoles(view)
    followBeats(view)                      -- a small board has nobody else who does
    local cam, cs = view.cam, view.cam.cs
    local calm = view.prefs and view.prefs.calm
    local shapes = view.prefs and view.prefs.shapes
    for _, hole in ipairs(view.grid:getHoles()) do
        local cx, cy = center(cam, hole.x, hole.y)
        local t = hole.target
        local c = Style.light(t.r, t.g, t.b)
        local beam = Goals.beamAt(hole, view.beams)
        local state, from = Goals.state(hole, view.beams)
        local lit = state == "lit"
        -- What the light does here is in its own colour, which can be a little off the ring's
        local arrived = lit and Style.light(beam.r, beam.g, beam.b) or c
        local heart = hole.flashes and hole.heart or 1
        local rad = cs * 0.38
        local time = calm and 0 or view.time or 0

        if lit then
            Style.glowSpot(cx, cy, cs * 0.95, arrived, (0.25 + 0.14 * math.min(3, intensity(beam))) * heart)
            -- It has just taken it in: that pool swells, and lies still again. No second ring around it, that is a touch or the end
            local t = effects(view) > 0 and tookAt[hole] and time - tookAt[hole] or TOOK_TIME
            if t < TOOK_TIME and not view.won then
                local out, left = 1 - (1 - math.min(1, t / TOOK_OPEN)) ^ 3, 1 - math.max(0, t - TOOK_OPEN) / (TOOK_TIME - TOOK_OPEN)
                Style.glowSpot(cx, cy, cs * (0.95 + TOOK_WIDE * out), arrived, TOOK * effects(view) * (0.45 + 0.55 * out) * left ^ 2)
            end
        end
        -- Its halo, once the level is solved. A ring can be dark at that moment, and is part of it all the same
        local k = view.won and not calm and litAt[hole] and (time - litAt[hole]) / HALO_TIME or 1
        if k >= 0 and k < 1 then
            local out = 1 - (1 - k) ^ 2
            Style.color(arrived, 0.9 * (1 - k) ^ 2)
            love.graphics.setLineWidth(cs * 0.10 * (1 - 0.6 * k))
            love.graphics.circle("line", cx, cy, rad * (1 + 0.8 * out), 40)
        end
        -- Light that lands on it from any other side spreads along it: it came, but not in
        for _, d in ipairs(FACES) do
            local other = d ~= hole.entryDir and view.beams and view.beams[Goals.keys(hole)[d]]
            if intensity(other) > 0.012 then
                love.graphics.push()
                love.graphics.translate(cx, cy)
                -- What gets the cross most of all: that sits on it
                for _ = 1, state == "wrong_side" and d == from and 3 or 1 do Pieces.lose(RIM, Style.opposite(d), cs, other) end
                love.graphics.pop()
            end
        end
        -- Around a selected piece a ring steps back, but not the light in it: see Grip.dim
        local there = lit and 1 or Grip.dim(view, hole.x, hole.y, true)
        Style.color(Style.bg, there)
        love.graphics.circle("fill", cx, cy, rad)
        Style.color(arrived, lit and 0.10 + 0.24 * heart or 0.10 * there)
        love.graphics.circle("fill", cx, cy, rad)
        -- Light that will do pours into the heart. What only stays in a ring that wants beats spreads at the gate.
        local inside = (lit or state == "faint") and intensity(beam) or 0
        if inside > 0 then
            local dx, dy = Style.dir(hole.entryDir)
            local flow = not shapes and not calm and Style.flowAt(time * FLOW_SPEED, beam) or nil
            -- In a ring that counts there is a thin dark line between the pool and its arcs, or one couldn't see at a glance how many are missing
            local pooling = lit and heart == 1 and not shapes and ((hole.flashes or hole.order) and COUNTING or 1) or nil
            if lit and heart > 0 and not shapes then Glass.ringPool(cx, cy, cs, dx, dy, arrived, heart, pooling and beam, flow, (hole.flashes or hole.order) and COUNTING) end
            love.graphics.push()
            love.graphics.translate(cx, cy)
            -- Too weak, it doesn't get to the middle. A color that is only passing isn't. At the gate it spreads as far as LOW
            Style.beamThrough(dx, dy, -0.38, lit and (0.22 + LOW) * heart - LOW or hole.passing and 0.22 or -0.02, cs, inside * math.exp(0.15), Style.light(beam.r, beam.g, beam.b), 0, lit and arrived, flow, nil, nil, nil, pooling)
            love.graphics.pop()
        end

        -- The ring is open where light must come in. One that wants flashes is cut into as
        -- many pieces, and each flash fills one. One that needs bright light is thick, and
        -- fills up as far as the light is bright enough.
        local start, span = GATE[hole.entryDir] + 0.46, math.pi * 2 - 0.92
        local thin, full = math.max(1.2, cs * 0.052), cs * 0.13
        local parts, done, times = hole.flashes or hole.order and #hole.order or 1, lit and 1 or 0, nil
        if parts > 1 then
            done, times = view.goals and view.goals:count(hole) or 0, view.goals and view.goals.times[hole]
        elseif state == "faint" then done = intensity(beam) / Goals.need(hole) end
        local gap = parts > 1 and 0.20 or 0
        local each = (span - gap * (parts - 1)) / parts
        for i = 0, parts - 1 do
            local a, c = start + i * (each + gap), c
            if hole.order then c = Style.light(hole.order[i + 1].r, hole.order[i + 1].g, hole.order[i + 1].b) end
            if hole.min then                    -- solid, or the pieces an arc is made of show where they overlap
                local bg = Style.bg
                local k = 0.39 * there
                Style.rgb(bg[1] + (c[1] - bg[1]) * k, bg[2] + (c[2] - bg[2]) * k, bg[3] + (c[3] - bg[3]) * k)
                arc(cx, cy, rad, a, a + each, full)
            end
            Style.color(c, 0.9 * there)
            arc(cx, cy, hole.min and rad + full / 2 or rad, a, a + each, thin)
            local fill = math.min(1, math.max(0, done - i))
            if fill > 0 then
                -- A flash that has to be followed by others soon fades as its time runs out
                local age = times and times[i + 1] and view.goals.clock - times[i + 1]
                local running = hole.within and age and done < parts
                Style.color(c, running and math.max(0.25, 1 - 0.75 * age / hole.within) or 1)
                arc(cx, cy, rad, a, a + each * fill, full)
                if age and age < PART_TIME and not calm then
                    Style.color(c, 0.8 * (1 - age / PART_TIME) ^ 2)
                    arc(cx, cy, rad + full * (0.5 + 0.8 * age / PART_TIME), a, a + each, full * 0.5)
                end
            end
        end
        -- Every part of an order has the shape of its color, or only the one that is next would show it: white with a dark edge, as on a beam
        if shapes and hole.order and cs >= 24 then          -- on smaller ones they would be specks
            local size = math.max(2.4, cs * 0.072)
            for i = 0, parts - 1 do
                local a, want = start + i * (each + gap) + each / 2, hole.order[i + 1]
                local x, y = cx + rad * math.cos(a), cy + rad * math.sin(a)
                for _, ch in ipairs(CHANNELS) do
                    if want[ch:lower()] > 0 then
                        Style.color(Style.bg, 0.9 * there)
                        Style.symbol(ch, x, y, size * 1.5, "fill")
                        Style.color(Style.white, (i < done and 1 or 0.72) * there)
                        Style.symbol(ch, x, y, size, "fill")
                    end
                end
            end
        end
        -- A flash that isn't bright enough to count shows how far it gets. Only where brightness is asked
        -- for: any flash is weak for a moment as it comes and goes
        if hole.flashes and hole.min and state == "faint" then
            Style.color(c, 0.9)
            arc(cx, cy, rad * 0.70, start, start + span * math.min(1, intensity(beam) / hole.min), math.max(1.5, cs * 0.045))
        end
        if shapes then
            -- Recipe: one shape per colour of light this target needs
            local need = {}
            for _ = 1, t.r do need[#need + 1] = "R" end        -- two for orange, which is mostly red
            for _ = 1, t.g do need[#need + 1] = "G" end
            for _ = 1, t.b do need[#need + 1] = "B" end
            local dotR = cs * (#need > 1 and 0.112 or 0.165)
            -- How many of the shapes are there, going by the color that is furthest ahead: with
            -- too little of one, its shape stays empty, even though there is some
            local scale = 0
            for _, ch in ipairs({ "r", "g", "b" }) do
                if beam and t[ch] > 0 then scale = math.max(scale, beam[ch] / t[ch]) end
            end
            local seen = { R = 0, G = 0, B = 0 }
            for i, ch in ipairs(need) do
                local ox = (i - (#need + 1) / 2) * cs * 0.27
                seen[ch] = seen[ch] + 1
                local got = scale > 0.02 and beam[ch:lower()] / scale > seen[ch] - 0.45 and heart > 0.5
                if got then
                    Style.color(Style[ch])
                    Style.symbol(ch, cx + ox, cy, dotR, "fill")
                else
                    Style.color(Style[ch], there)
                    love.graphics.setLineWidth(math.max(1, cs * 0.05))
                    Style.symbol(ch, cx + ox, cy, dotR, "line")
                end
            end
        end

        -- Light that arrives but can't score stops at a small cross. From the wrong side it lies on the outside, see above, and the
        -- arrow still says where the way in is. Of another color it stands at the gate, next to the color that is wanted. A ring that
        -- has all its beats is content, whatever color comes between them: no cross
        local content = (hole.flashes or hole.order) and view.goals and view.goals:satisfied(hole)
        if state == "wrong_side" or state == "wrong_color" then
            local fx, fy = Style.dir(from)
            if state == "wrong_color" then
                Style.glowSpot(cx - fx * cs * 0.62, cy - fy * cs * 0.62, cs * 0.42, Style.light(beam.r, beam.g, beam.b), 0.8 * Style.beamAlpha(intensity(beam)))
            end
            local at = state == "wrong_side" and 0.16 or 0.10
            local k, x, y = math.max(3, cs * 0.10), cx - fx * (rad + cs * at), cy - fy * (rad + cs * at)
            local wide = math.max(1.5, cs * 0.05)
            for pass = 1, content and state == "wrong_color" and 0 or 2 do          -- with a dark edge, so the light can be seen right up to it
                local r = pass == 1 and k * 0.8 + wide * 0.7 or k * 0.8
                Style.color(pass == 1 and Style.bg or Style.warn)
                love.graphics.setLineWidth(pass == 1 and wide * 2.6 or wide)
                love.graphics.line(x - r, y - r, x + r, y + r)
                love.graphics.line(x - r, y + r, x + r, y - r)
            end
        end

        -- Arrow on the side the light must come in from, pointing inwards. It goes as light
        -- starts to flow in, because then the light itself shows the way.
        local dx, dy = Style.dir(hole.entryDir)
        local tip = rad - cs * 0.02
        local arrow = 1 - math.min(1, inside / Goals.FAINT)
        if state ~= "wrong_color" and arrow > 0 then
            Style.color(c, arrow * there)
            Style.arrow(cx - dx * tip, cy - dy * tip, dx, dy, cs * 0.19, cs * 0.16)
        end
    end
end

-- ── Levels ───────────────────────────────────────────────────────────────────

-- Pieces that belong to the level stand on a slab: they are part of the board and stay put
function Renderer.drawFixed(view)
    local fixed = view.fixed or view.level and view.level.fixed
    if not fixed then return end
    local cam, cs = view.cam, view.cam.cs
    for _, p in pairs(fixed) do
        local x, y = cam.x + (p.x - 1) * cs, cam.y + (p.y - 1) * cs
        local inset = cs * 0.035
        local previous = Style.fade(Grip.dim(view, p.x, p.y))
        Style.color(Style.slab)
        local size, r = cs - inset * 2, cs * 0.16
        love.graphics.rectangle("fill", x + inset, y + inset, size, size, r, r)
        Style.color(Style.silver, 0.20)
        love.graphics.setLineWidth(1)
        love.graphics.rectangle("line", x + inset, y + inset, size, size, r, r)
        Style.color(Style.white, 0.16)
        love.graphics.line(x + inset + r, y + inset, x + inset + size - r, y + inset)
        Style.unfade(previous)
    end
end

-- Dashes around a cell. Four solid corners mean "selected", so a hint looks different.
local function dashes(cx, cy, half, width)
    love.graphics.setLineWidth(width)
    local n, r = 3, half * 0.86
    for i = 0, n - 1 do
        local a = -r + 2 * r * (i + 0.18) / n
        local b = -r + 2 * r * (i + 0.82) / n
        love.graphics.line(cx + a, cy - half, cx + b, cy - half)
        love.graphics.line(cx + a, cy + half, cx + b, cy + half)
        love.graphics.line(cx - half, cy + a, cx - half, cy + b)
        love.graphics.line(cx + half, cy + a, cx + half, cy + b)
    end
end

local hintOpts = {}
-- What a hint shows on the board: the way light has to come to the rings; and then the square that matters
-- next, view.level.goal, first only marked (spot), later with the piece itself, see-through. If the same
-- piece is there already but set wrong, the picture below the board shows how it should be.
function Renderer.drawHints(view)
    local l = view.level
    if not l or view.won then return end
    if l.ways then Snippets.drawWays(view, l.ways) end
    local p = l.goal
    if not p then return end
    local cs, cx, cy = view.cam.cs, center(view.cam, p.x, p.y)
    Style.color(Style.white, 0.075)
    love.graphics.rectangle("fill", cx - cs / 2, cy - cs / 2, cs, cs, cs * 0.12, cs * 0.12)
    -- It closes in on its square, and is brighter then: from the bulb the eye has to come down here
    local u = view.prefs and view.prefs.calm and 1 or math.min(1, (view.time - (p.t or -1)) / 0.16)
    local more = (1 - u) ^ 3 * math.min(1, effects(view))
    Style.color(Style.white, 0.78 + 0.17 * more)
    dashes(cx, cy, cs * (0.5 + 0.16 * more), math.max(1.5, cs * 0.04))
    local hand = view.hand
    local free = not view.grid:get(p.x, p.y) or hand and hand.lifted and hand.x == p.x and hand.y == p.y
    if free and not p.spot then
        hintOpts.alpha = 0.52
        Pieces.draw(p.type, p.config, cx, cy, cs, hintOpts)
    end
end

-- ── Pieces ───────────────────────────────────────────────────────────────────

local pieceOpts = {}      -- reused for every piece drawn
local pieceLight = { into = {}, out = {}, flow = nil }

-- The light in one piece, taken straight from the solver's beams. Returns a shared table.
local function lightIn(p, view)
    for _, f in ipairs(FACES) do
        local b = view.beams[p.out[f]]
        pieceLight.into[f] = arriving(p, f, view)
        local q = parseKey(p.out[f])
        pieceLight.out[f] = intensity(b) > 0.012 and not (q.met == boards and q.stop <= 0) and b or nil
    end
    return pieceLight
end

-- The cells around a block, in the order of the bits in Pieces' joins
local AROUND = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 }, { 1, -1 }, { 1, 1 }, { -1, 1 }, { -1, -1 } }
local blockHeat = { n = 0 }

local function isSteel(cell) return cell.type == "WALL" and cell.config.look == "steel" end

-- Is there a steel block at this cell that is sitting still, not lifted or bouncing?
local function restingBlock(key, view)
    local cell = view.grid.cells[key]
    if not cell or not isSteel(cell) then return false end
    local from = view.drag and view.drag.from
    local p = parseKey(key)
    if from and from.x == p.x and from.y == p.y then return false end
    local a = not (view.prefs and view.prefs.calm) and view.anims and view.anims[key]
    return not a or (math.abs(a.dx or 0) < 0.02 and math.abs(a.dy or 0) < 0.02 and math.abs((a.scale or 1) - 1) < 0.03)
end

local function heatFrom(p, x, y, view)
    for _, f in ipairs(FACES) do
        local beam = arriving(p, f, view)
        if beam then
            local dx, dy = Style.dir(f)
            blockHeat.n = blockHeat.n + 1
            local h = blockHeat[blockHeat.n]
            if not h then
                h = {}
                blockHeat[blockHeat.n] = h
            end
            h.x, h.y, h.beam = x + dx * 0.375, y + dy * 0.375, beam
        end
    end
end

-- Which blocks this one is joined to, and the light landing on any of them
local function joinsOf(key, p, view)
    local joins = 0
    blockHeat.n = 0
    if view.beams then heatFrom(p, 0, 0, view) end
    if not restingBlock(key, view) then return 0, blockHeat end
    if not p.around then
        p.around = {}
        for i, d in ipairs(AROUND) do p.around[i] = (p.x + d[1]) .. "," .. (p.y + d[2]) end
    end
    for i, d in ipairs(AROUND) do
        if restingBlock(p.around[i], view) then
            joins = joins + 2 ^ (i - 1)
            if view.beams then heatFrom(parseKey(p.around[i]), d[1], d[2], view) end
        end
    end
    return joins, blockHeat
end

local frame = { on = false, x = 0, y = 0, half = 0 }          -- the corners around the selected piece

-- Light that finds no way out rests, in a Block and in a mixer without a point, and fades by itself as it does in a Boost: by the same
-- numbers. That is only a picture, the rules don't know it. Each piece has its own, and pieces that are new on a board have none, so
-- nothing is left when it is opened or reset. What is there as a board comes up is simply there.
local rests = setmetatable({}, { __mode = "k" })          -- by piece: r, g, b, and when that was
local came = setmetatable({}, { __mode = "k" })           -- by all pieces of a board: when it was seen first
local function restOf(cell, cells, light, now)
    local kind, r, g, b = cell.type, 0, 0, 0
    came[cells] = came[cells] or now
    if kind ~= "ORB" and kind ~= "WALL" then return nil end
    if isSteel(cell) or kind == "ORB" and #(cell.config.outputs or {}) > 0 then rests[cell] = nil; return nil end          -- there is a way out, or no glass
    for _, f in ipairs(kind == "ORB" and Objects.orbInputs(cell.config) or FACES) do
        local beam = light.into[f]
        if beam then r, g, b = r + beam.r, g + beam.g, b + beam.b end
    end
    local rest = rests[cell]
    if not rest then
        if r + g + b <= 0 then return nil end
        rest = { r = 0, g = 0, b = 0, t = came[cells] == now and -math.huge or now - Objects.Rules.STEP }
        rests[cell] = rest
    end
    if now ~= rest.t then Objects.fillGlass(rest, r, g, b, now > rest.t and math.min(9, now - rest.t) or 9); rest.t = now end
    if r + g + b <= 0 and rest.r + rest.g + rest.b < 0.01 then rests[cell] = nil; return nil end
    return rest
end

-- part: for a steel block, "body" or "light"; nil for everything else
local function drawPiece(key, cell, view, part)
    local cam, cs = view.cam, view.cam.cs
    local calm = view.prefs and view.prefs.calm
    local from = view.drag and view.drag.from
    local p = parseKey(key)
    local cx, cy = center(cam, p.x, p.y)
    local a = not calm and view.anims and view.anims[key] or nil
    if a then cx, cy = cx + (a.dx or 0) * cs, cy + (a.dy or 0) * cs end
    local scale = a and a.scale or 1
    local lifted = from and from.x == p.x and from.y == p.y
    local held = view.pressedCell and view.pressedCell.x == p.x and view.pressedCell.y == p.y
    local hand = view.hand                       -- one that shows what to do holds it like a real one
    if hand and hand.x == p.x and hand.y == p.y then
        local goal = view.level and view.level.goal
        if hand.lifted and goal and goal.x == p.x and goal.y == p.y then return end      -- the one that belongs there shows, see drawHints
        held, lifted = true, lifted or hand.lifted
    end
    if held and not lifted then scale = scale * 0.92 end

    local o = pieceOpts
    o.scale, o.alpha, o.glass = scale, lifted and 0.25 or 1, Steady.glass(cell.glass)
    o.angle, o.light, o.rest = a and a.angle, nil, nil
    if view.turn and view.turn.x == p.x and view.turn.y == p.y then o.angle = view.turn.angle end
    if hand and hand.tilt and hand.x == p.x and hand.y == p.y then o.angle = (o.angle or 0) + hand.tilt end
    o.part, o.joins, o.heat, o.dim = part, nil, nil, Grip.dim(view, p.x, p.y)
    if part then o.joins, o.heat = joinsOf(key, p, view) end
    if view.beams and not lifted then
        o.light = lightIn(p, view)
        o.rest = restOf(cell, view.grid.cells, o.light, view.time or 0)
    end
    local selected = view.selected and view.selected.x == p.x and view.selected.y == p.y and not view.drag
    Pieces.draw(cell.type, cell.config, cx, cy, cs, o)

    if selected then frame.on, frame.x, frame.y, frame.half = true, cx, cy, Layout.frame(cs, cell.type) * scale end
end
-- Over all pieces: on a board seen from far away they are larger than its square
local function drawFrame(view)
    Light.edges(view)
    if frame.on then W.marks(W.corners(frame.x, frame.y, frame.half, frame.half * 0.295), W.strokeWidth(view.cam.cs)) end
end

-- Still on its way to its square?
local function flying(key, view)
    local a = not (view.prefs and view.prefs.calm) and view.anims and view.anims[key]
    return a and (math.abs(a.dx or 0) >= 0.02 or math.abs(a.dy or 0) >= 0.02)
end
local function unseen(key, view) return away(parseKey(key)) and not (view.anims and view.anims[key]) end

function Renderer.drawPieces(view)
    -- With shapes on or reduced motion, beams are even, inside pieces too
    local even = Pieces.shapes or view.prefs and view.prefs.calm
    pieceLight.flow = not even and (view.time or 0) * FLOW_SPEED or nil
    -- The steel of every block goes first, so the glow of light landing on a wall isn't
    -- cut off where the next block starts
    local late = false
    frame.on = false
    lookAt(view.cam)
    for key, cell in pairs(view.grid.cells) do
        if unseen(key, view) then                    -- nothing to do
        elseif flying(key, view) then late = true
        elseif isSteel(cell) then drawPiece(key, cell, view, "body") end
    end
    for key, cell in pairs(view.grid.cells) do
        if not unseen(key, view) and not (late and flying(key, view)) then drawPiece(key, cell, view, isSteel(cell) and "light" or nil) end
    end
    if not late then return drawFrame(view) end
    for key, cell in pairs(view.grid.cells) do          -- over everything else, steel too
        if flying(key, view) then
            if isSteel(cell) then drawPiece(key, cell, view, "body") end
            drawPiece(key, cell, view, isSteel(cell) and "light" or nil)
        end
    end
    drawFrame(view)
end

-- Tapped, though it belongs to the level: a little lock shows that it stays as it is
local LOCK_TIME = 0.45
function Renderer.drawLock(view)
    local m = view.lockMark
    local t = m and (view.time or 0) - m.t
    if not m or t >= LOCK_TIME then return end
    local cam, cs = view.cam, view.cam.cs
    local a = math.min(1, (LOCK_TIME - t) / 0.20) ^ 2
    local x, y, inset, r = cam.x + (m.x - 1) * cs, cam.y + (m.y - 1) * cs, cs * 0.035, cs * 0.16
    Style.color(Style.silver, 0.9 * a)
    love.graphics.setLineWidth(2)
    love.graphics.rectangle("line", x + inset, y + inset, cs - inset * 2, cs - inset * 2, r, r)
    local p = view.layout.play
    local bx = math.max(p.x + 14, math.min(p.x + p.w - 14, x + cs - 3))
    local by = math.max(p.y + 14, math.min(p.y + p.h - 14, y + 3))
    Style.color(Style.bg, a)
    love.graphics.circle("fill", bx, by, 12.5, 32)
    Style.color(Style.silver, a)
    Style.icon("lock", bx, by, 18)
end

-- It can't go there, whether tapped or let go of: the corners a piece in hand gets on such a square
local REFUSED_TIME = 0.25
local function drawRefused(view)
    local r = view.refused
    local t = r and ((view.time or 0) - r.t) / REFUSED_TIME
    if not t or t < 0 or t >= 1 then return end
    local cs, cx, cy = view.cam.cs, center(view.cam, r.x, r.y)
    Style.color(Style.warn, 0.9 * (view.prefs and view.prefs.calm and 1 or (1 - t) ^ 2))
    corners(cx, cy, cs * 0.5, cs * 0.19, math.max(1.5, cs * 0.05))
end

function Renderer.drawDrag(view)
    local d = view.drag
    if not d then return end
    local cam, cs = view.cam, view.cam.cs
    if d.cell and not d.overTrash then
        local cx, cy = center(cam, d.cell.x, d.cell.y)
        local c = d.valid and Style.white or Style.warn
        Style.color(c, 0.14)
        love.graphics.rectangle("fill", cx - cs / 2, cy - cs / 2, cs, cs, cs * 0.24, cs * 0.24)
        Style.color(c, 0.9)
        corners(cx, cy, cs * 0.5, cs * 0.19, math.max(1.5, cs * 0.05))
    end
end

local function heldSize(view) return math.max(view.cam.cs * 1.12, 46) end

-- A piece that was let go over the bin is off the board at once; what the hand held falls in, see ui.lua. One from
-- the tray that found no square goes back there
local BACK_TIME, FREE_PIECE = 0.10, 52
local function drawBack(view, g)
    local k = ((view.time or 0) - g.t) / BACK_TIME
    if k >= 1 or effects(view) <= 0 then return end
    k = (1 - k) ^ 3
    for _, r in ipairs(view.layout.tray) do
        if r.type == g.type then
            local x, y, size = r.x + r.w / 2, r.y + r.h / 2, math.min(FREE_PIECE, r.w * 0.9)
            Pieces.draw(g.type, g.config, x + (g.x - x) * k, y + (g.y - y) * k, size + (heldSize(view) - size) * k)
        end
    end
end
local function drawGone(view)
    local g = view.gone
    if not g then return end
    if g.back and not view.level then return drawBack(view, g) end
    UI.drawReturn(view, heldSize(view))
end

-- The piece in hand is drawn last, over everything, and never smaller than a
-- readable size however far out the board is zoomed.
function Renderer.drawHeld(view)
    local d = view.drag
    if not d then return drawGone(view) end
    local size = heldSize(view)
    Style.glowSpot(d.x, d.y, size * 0.95, Style.white, 0.16)
    Pieces.draw(d.type, d.config, d.x, d.y, size, {
        scale = 1 - Snippets.LESS * (view.bin or 0), glass = Steady.glass(d.glass),
    })
end

-- ── Entry points ─────────────────────────────────────────────────────────────

-- A board in miniature. clip: with its ground, and nothing goes over its edge
function Mini.paint(mini)
    if not mini.clip then
        Renderer.drawFixed(mini)
        Renderer.drawBeams(mini)
        Renderer.drawHoles(mini)
        Renderer.drawPieces(mini)
        return Energy.draw(mini, "glass")
    end
    local cam, w, h = mini.cam, mini.cam.cs * mini.grid.gridW, mini.cam.cs * mini.grid.gridH
    local x, y = cam.x, cam.y
    if love.graphics.transformPoint then x, y = love.graphics.transformPoint(x, y) end
    love.graphics.setScissor(x, y, w, h)
    Renderer.drawBoard(mini)
    Renderer.drawFixed(mini)
    Renderer.drawBeams(mini)
    Renderer.drawHoles(mini)
    Renderer.drawPieces(mini)
    love.graphics.setScissor()
end

-- The game has just been opened, on a board or on the title
function Renderer.enter(view)
    Home.reset(view)
    Modal.reset()
end

-- Something else happens now, so the sparks of what was before are over
function Renderer.endEffects(view)
    if effects(view) > 0 then Particles.clear() end
end

function Renderer.update(view, dt)
    if view.grid ~= lastGrid then
        lastGrid = view.grid
        litHoles, opened = {}, true
        for hole in pairs(litAt) do litAt[hole] = nil end
        for hole in pairs(tookAt) do tookAt[hole], tookFor[hole] = nil, nil end
        Particles.clear()
        UI.reset()
    end
    FinaleView.opened(view, dt)
    UI.update(view, dt)
    Grip.update(view, dt)
    Home.update(view, dt)
    if view.screen == "title" and view.door then          -- the puzzle on the title is alive as well
        findCollisions(view.door)
        known, view.door.prefs = view.door, view.prefs
        -- How large it will be drawn, see Mini.draw: before its first picture it doesn't know, and would begin with too few motes
        local door, r = view.door, view.layout.door
        if r then door.cam.cs = math.min(r.w / door.w, r.h / door.h) end
        followBeats(door)
        Energy.update(view.door, dt, meeting)
    end
    Ready.update(view, dt, Home.amount() == (view.screen and 1 or 0))
    if view.screen or view.layout.turned then return end
    Particles.update(dt)
    Style.swells(Energy.swells(view))
    findCollisions(view)
    known = view
    followBeats(view)                      -- before motes and the light of the room ask for it
    Energy.update(view, dt, meeting)
    local k = effects(view)
    -- While a piece is being turned or set, nothing is final: a ring answers with the note, once it is let go of
    if not view.turn and not view.adjust then
        for _, hole in ipairs(view.grid:getHoles()) do
            local lit = Goals.state(hole, view.beams) == "lit"
            -- One answer each, and one for every change: what a machine lights again and again isn't news, nor what was lit
            -- when the board was opened. What counts one by one fills a part of its ring, and that is enough
            if lit and not litHoles[hole] and not opened and not hole.flashes and not hole.order and tookFor[hole] ~= (view.edits or 0) then
                tookAt[hole], tookFor[hole] = view.time, view.edits or 0
            end
            litHoles[hole] = lit
        end
        opened = false
    end
    -- Solved: every ring lights up once more, each when the light gets there
    FinaleView.update(view, dt)
    if view.won and view.won ~= celebrated and view.won.score then
        for _, hole in ipairs(view.grid:getHoles()) do litAt[hole] = view.won.t + FinaleView.ringAt(hole) end
    end
    celebrated = view.won
end

-- The way on has been pressed, on the board that is still there
function Renderer.open(view) FinaleView.open(view) end

-- How far light can be followed from the middle of a square, in cells: to the next piece, ring, edge or light coming the
-- other way, and no further than limit. p: the beam there
local function reach(view, p, limit)
    local grid, q = view.grid, p
    for i = 0, math.ceil(limit) do
        if i > 0 and (grid.cells[q.cell] or not grid:isInBounds(q.x, q.y) or grid:getHole(q.x, q.y)) then return math.min(limit, i - 0.47) end
        if q.met == boards then return math.min(limit, i + q.stop) end
        q = parseKey(q.next)
    end
    return limit
end

-- A mirror was just set down or turned: along the way that light takes now its color runs over the table under the
-- beam, and is gone. The beam itself is there at once and stays as it is. A way that ends right at the next piece needs none,
-- and if that is what makes a new mix, the glass says it, see drawMixes.
local WAY_TIME, WAY_LONG, WAY_WIDE, WAY = 0.16, 4.5, 1.55, 0.70
local function drawWay(view)
    local f, k = view.flick, effects(view)
    local t = f and f.t and ((view.time or 0) - f.t) / WAY_TIME
    if not t or t < 0 or t >= 1 or k <= 0 or view.mixes then return end
    local cs, here = view.cam.cs, parseKey(f.x .. "," .. f.y)
    local cx, cy = center(view.cam, f.x, f.y)
    for d, b in pairs(f.exits) do
        local far = reach(view, parseKey(here.out[d]), WAY_LONG)
        if far > 0.6 then
            local dx, dy = Style.dir(d)
            local front, c = far * (1 - (1 - t) ^ 2) * cs, Style.light(b.r, b.g, b.b)
            local x, y, a = cx + dx * front, cy + dy * front, WAY * k * Style.beamAlpha(intensity(b)) * (1 - t * t)
            local ahead = math.min(0.55, far - front / cs) * cs
            Style.glowLine(x, y, cx, cy, cs * WAY_WIDE, c, a, "out")
            if ahead > 0 then Style.glowLine(x, y, x + dx * ahead, y + dy * ahead, cs * WAY_WIDE, c, a, "out") end
            Style.glowDot(cx, cy, cs * (0.8 + t), c, a * (1 - t))
        end
    end
end

-- The player has just made a new color in an Orb, or taken one apart in a Prism: it comes out from under the glass at every point
-- that light leaves by, in the color that leaves there. Under the beams, so that everything going in keeps its own, and laid
-- over the board, not added, so it can't bleach.
local MIX_OPEN, MIX_TIME = 0.088, 0.16
local MIX_FROM, MIX_TO, MIX_AT, MIX_FAR = 0.88, 1.30, 0.28, 0.68
local function drawMixes(view)
    local mixes, k = view.mixes, effects(view)
    local t = mixes and (view.time or 0) - mixes.t
    if not t or t < 0 or t >= MIX_TIME or k <= 0 then return end
    local cs, open = view.cam.cs, 1 - (1 - math.min(1, t / MIX_OPEN)) ^ 3
    for key in pairs(mixes) do
        local cell, p = view.grid.cells[key], parseKey(key)
        if cell then
            local cx, cy = center(view.cam, p.x, p.y)
            for _, f in ipairs(FACES) do
                local b = view.beams[p.out[f]]
                local I = intensity(b)
                if I > 0.012 then
                    local dx, dy = Style.dir(f)
                    local at = math.min(reach(view, parseKey(p.out[f]), 1.15), MIX_AT + (MIX_FAR - MIX_AT) * open) * cs
                    local c, a = Style.light(b.r, b.g, b.b), k * Style.beamAlpha(I) * (1 - t / MIX_TIME) ^ 1.35
                    Style.glowDot(cx + dx * at, cy + dy * at, cs * (MIX_FROM + (MIX_TO - MIX_FROM) * open), c, a)
                    Style.glowLine(cx + dx * at, cy + dy * at, cx, cy, cs * 1.33, c, 0.6 * a, "out")
                end
            end
        end
    end
end

-- The glass is full, by the player's doing: the new strength runs along the beam, all the way to where that ends. A
-- wide glow under the beam, which itself is as strong as it is and no stronger
local SURGE_SPEED, SURGE_LONG, SURGE_EVERY, SURGE_WIDE = 15, 3.0, 0.4, 0.95     -- cells a second, and in cells: its tail, from dot to dot, half its width
local function drawSurges(view)
    local powers, k = view.powers, effects(view)
    if not powers or k <= 0 then return end
    local cs, set = view.cam.cs, false
    for _, e in ipairs(powers) do
        local way, front = e.way, e.over and (view.time - e.over) * SURGE_SPEED
        local beam = way and front < way.long + SURGE_LONG and view.beams[way.key]
        if intensity(beam) > 0.012 then
            if not set then love.graphics.setBlendMode("add"); set = true end
            local c, a, before = Style.light(beam.r, beam.g, beam.b), 0.42 * k * Style.beamAlpha(intensity(beam)), 0
            for _, s in ipairs(way) do
                for i = 0, SURGE_LONG / SURGE_EVERY - 1 do
                    local t = front - i * SURGE_EVERY - before
                    if t >= 0 and t < s.n then
                        local x, y = center(view.cam, s.x, s.y)
                        local fade = 1 - i * SURGE_EVERY / SURGE_LONG
                        Style.glowDot(x + s.dx * t * cs, y + s.dy * t * cs, cs * SURGE_WIDE * (0.6 + 0.4 * fade), c, a * fade)
                    end
                end
                before = before + s.n
            end
        end
    end
    if set then love.graphics.setBlendMode("alpha") end
end

local function drawPlay(view)
    local L = view.layout
    -- Scissors ignore every transform: the safe area main.lua leaves free, and the board
    -- growing out of its tile
    local px, py, qx, qy = L.play.x, L.play.y, L.play.x + L.play.w, L.play.y + L.play.h
    if love.graphics.transformPoint then
        px, py = love.graphics.transformPoint(px, py)
        qx, qy = love.graphics.transformPoint(qx, qy)
    end
    love.graphics.setScissor(px, py, math.max(0, qx - px), math.max(0, qy - py))

    Renderer.drawBoard(view)
    FinaleView.drawRipples(view)
    Renderer.drawFixed(view)
    if known ~= view then findCollisions(view) end          -- what follows the light asks where it stops
    known = view
    drawWay(view)
    drawMixes(view)
    drawSurges(view)
    Renderer.drawBeams(view)
    FinaleView.drawRun(view)
    Renderer.drawGuides(view)
    Renderer.drawHoles(view)
    Renderer.drawPieces(view)
    Energy.draw(view, "glass")
    FinaleView.drawAnswers(view)
    if not (view.prefs and view.prefs.calm) then Particles.draw(view.cam) end
    Renderer.drawHints(view)
    Renderer.drawLock(view)
    drawRefused(view)
    Grip.draw(view)
    Renderer.drawDrag(view)
    love.graphics.setScissor()

    UI.draw(view)
    UI.drawHand(view)
    Renderer.drawHeld(view)
end

function Renderer.draw(view)
    Pieces.shapes = view.prefs and view.prefs.shapes or false
    Light.prepare(view)                        -- before anything is drawn
    love.graphics.push("all")
    love.graphics.setLineStyle("smooth")
    love.graphics.setBlendMode("alpha")
    Style.beginFrame()
    -- A level has the dark of its chapter, everything else the usual one
    local home = Home.amount()
    Style.setChapter(home < 1 and view.level and Levels.chapterOf(view.level.number) or nil)
    Style.clear()
    if home < 1 then
        drawPlay(view)
        if home <= 0 then UI.drawOverlay(view) end
    end
    Style.setChapter(nil)
    if home > 0 then
        Home.draw(view, home)
        UI.drawOverlay(view)
    end
    FinaleView.drawOpening(view)
    love.graphics.pop()
    Ready.draw()
end

return Renderer

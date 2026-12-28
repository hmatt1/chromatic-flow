-- ONLY FOR A TESTFLIGHT BUILD, never for players: what do the light of the room and the particles cost on a real iPhone?
-- To take it out: delete this file and the line marked MEASURE in main.lua.
--
-- Three fingers, held for a second: the measuring screen. It needs no hands for four and a half minutes: three boards that run,
-- each as the game was, with the light, with the particles and with both, then three minutes of both. A tap copies
-- the page as text, another one leads back into the game, where it was. It never writes to the save.
--
-- In ms: picture, from one to the next, the middle of all and the worst (16.7 is 60 a second, 8.3 is 120); Lua, what the
-- processor needs for one; card, what the graphics card needs, from painting it eight times and waiting for that, or
-- Metal's own time if our LÖVE has tools/light/gputime.patch.

local Style    = require "game.style"
local Renderer = require "game.renderer"
local Pieces   = require "game.pieces"
local Solver   = require "game.solver"
local Goals    = require "game.goals"
local Grid     = require "game.grid"
local Board    = require "game.board"
local Levels   = require "game.level_book"
local Light    = require "game.light"
local there, Energy = pcall(require, "game.energy")
if not there then Energy = nil end

local Measure = { FRAMES = 150, SKIP = 20, LONG = 180, EVERY = 6 }     -- pictures for each number, how many before them don't count; seconds

local MINE = "1;10,10,BOOSTER,NSW;10,11,ORB,SE;10,12,BOOSTER,EWN;10,9,SOURCE,RS;11,11,WALL,glass;11,12,SOURCE,GW;5,8,SOURCE,RE;"
    .. "6,12,MIRROR,NE;6,8,BOOSTER,WES;7,10,SOURCE,BE;7,7,WALL,glass;7,8,ORB,EN;7,9,WALL,glass;8,10,BOOSTER,WEN;8,7,SOURCE,GS;8,8,BOOSTER,NSW;"
    .. "8,9,ORB,SW;9,10,ORB,ES;9,11,WALL,glass;9,12,ORB,WS;9,13,WALL,glass;5,14,SOURCE,RE;7,14,ORB,E;7,16,SOURCE,BN;10,14,PRISM,WNES;"
    .. "5,10,WALL,steel;10,7,WALL,steel;11,7,WALL,steel;5,16,ORB,NE;9,16,MIRROR,NW;11,15,ORB,none;5,6,PRISM,WNES;11,9,MIRROR,NE;8,15,WALL,steel"
local BOARDS = { { 30, "Level 30, at rest" }, { 44, "Level 44, a machine" }, { "own", "A large board" } }

local WAYS = { { "today", false, false }, { "light", true, false } }
if Energy then WAYS[3], WAYS[4] = { "particles", false, true }, { "both", true, true } end
local BOTH = WAYS[#WAYS]
local function set(light, energy)
    Light.on = light
    if Energy then Energy.on = energy end
end

local W, H, view, state, page, progress, task, copied, small

-- ── A board of its own ───────────────────────────────────────────────────────

local function newView(which)
    local grid, fixed, cells, x0 = Grid.new(), nil, 8.2, 3.9
    if which == "own" then grid.room = require("game.sandbox").ROOM; Board.decode(MINE, grid)
    else
        Levels.lay(Levels.LIST[which], grid)
        Levels.solve(Levels.LIST[which], grid)
        fixed, cells, x0 = Levels.read(Levels.LIST[which]).fixed, grid.gridW, 0
    end
    local machine, cs = Solver.compile(grid:toLayout()), W / cells
    return { grid = grid, beams = machine.beams, machine = machine, goals = Goals.new(grid.holes), anims = {}, time = 0, fixed = fixed,
        prefs = {}, owed = 0, cam = { play = { x = 0, y = 0, w = W, h = H }, cs = cs, x = -x0 * cs, y = which == "own" and -5 * cs or H / 2 - grid.gridH / 2 * cs } }
end

local STEP = require("game.objects").Rules.STEP
local function run(v, dt)
    v.time, v.owed = v.time + dt, v.owed + math.min(dt, 0.1)
    while v.owed >= STEP do
        v.machine:step(STEP); v.goals:update(v.beams, STEP); v.owed = v.owed - STEP
    end
    if Energy then Energy.update(v, dt) end
end

local function paint(v)
    love.graphics.push("all")
    love.graphics.setLineStyle("smooth")
    love.graphics.setBlendMode("alpha")
    Pieces.shapes = false
    Light.prepare(v)
    Style.beginFrame()
    Style.clear()
    Renderer.drawBoard(v); Renderer.drawFixed(v); Renderer.drawBeams(v); Renderer.drawHoles(v); Renderer.drawPieces(v)
    if Energy then Energy.draw(v, "glass") end
    love.graphics.pop()
end

-- ── Clocks ───────────────────────────────────────────────────────────────────

local last, lua, pictures, luas = nil, 0, {}, {}
local function middle(list)
    if #list == 0 then return 0, 0 end
    table.sort(list)
    return list[math.floor(#list / 2) + 1], list[#list]
end
local function forget() for _, l in ipairs({ pictures, luas }) do for i = #l, 1, -1 do l[i] = nil end end end

local stats = {}
local function metal() love.graphics.getStats(stats); return stats.gputime end      -- seconds so far, or nil
local function heat() love.graphics.getStats(stats); return stats.thermalstate end

local dot, screen
local function wait()
    dot = dot or love.graphics.newCanvas(1, 1, { dpiscale = 1 })
    love.graphics.push("all"); love.graphics.reset(); love.graphics.setCanvas(dot); love.graphics.clear(0, 0, 0); love.graphics.pop()
    love.graphics.readbackTexture(dot)
end
local TIMES = 8
local function painted()
    screen = screen or love.graphics.newCanvas(W, H, { dpiscale = love.graphics.getDPIScale() })
    local function time(n)
        wait()
        love.graphics.push("all"); love.graphics.reset(); love.graphics.setCanvas(screen)
        for i = 1, n do
            if i % 2 == 0 then Light.again(); view.time = view.time + 1 / 30 end      -- a machine wants a new map for every second picture
            if Energy then Energy.update(view, 1 / 60) end
            paint(view)
        end
        love.graphics.pop()
        love.graphics.flushBatch()
        local t = love.timer.getTime()
        wait()
        return (love.timer.getTime() - t) * 1000
    end
    local all, none = {}, {}
    for i = 1, 5 do none[i], all[i] = time(0), time(TIMES) end
    return math.max(0, (middle(all)) - (middle(none))) / TIMES
end

-- ── What happens, one after the other ────────────────────────────────────────

local function numbers(n)                -- of the next pictures, and then of the card
    for _ = 1, Measure.SKIP do coroutine.yield() end
    forget()
    local before, count = metal(), 0
    local from = love.timer.getTime()
    while count < n and love.timer.getTime() - from < Measure.EVERY do coroutine.yield(); count = count + 1 end
    local r = {}
    r.picture, r.worst = middle(pictures)
    r.lua = middle(luas)
    r.card = before and (metal() - before) * 1000 / count or painted()
    r.heat, last = heat(), nil           -- what this took doesn't count as a picture
    return r
end

local function everything()
    local out = { boards = {}, long = {} }
    local done, whole = 0, #BOARDS * #WAYS * (Measure.FRAMES + Measure.SKIP) / 60 + Measure.LONG
    local _, power = love.system.getPowerInfo()
    out.power, out.heat = power, heat()
    for _, which in ipairs(BOARDS) do
        view = newView(which[1])
        for _ = 1, 60 do run(view, 1 / 60) end
        local rows = { name = which[2] }
        out.boards[#out.boards + 1] = rows
        for _, way in ipairs(WAYS) do
            set(way[2], way[3])
            state = way[1]
            rows[#rows + 1] = numbers(Measure.FRAMES)
            done = done + (Measure.FRAMES + Measure.SKIP) / 60
            progress = done / whole
        end
    end
    view = newView("own")
    set(BOTH[2], BOTH[3])
    state = "three minutes of " .. BOTH[1]
    local start = love.timer.getTime()
    while love.timer.getTime() - start < Measure.LONG do
        local r = numbers(math.huge)
        r.at = love.timer.getTime() - start
        out.long[#out.long + 1] = r
        progress = (done + r.at) / whole
    end
    _, power = love.system.getPowerInfo()
    out.powerAfter, out.native = power, metal() ~= nil
    return out
end

-- ── The page ─────────────────────────────────────────────────────────────────

local HEAT = { [0] = "cool", "warm", "hot", "critical" }
local function header(r)
    local name, version, _, device = love.graphics.getRendererInfo()
    local pw, ph = love.graphics.getPixelDimensions()
    local s = r.native and "card: Metal's own time" or "card: painted eight times"
    if r.power then s = s .. ("   battery %d to %d %%"):format(r.power, r.powerAfter or r.power) end
    if r.heat then s = s .. ("   %s to %s"):format(HEAT[r.heat] or "?", HEAT[r.long[#r.long].heat] or "?") end
    return { ("%s   %s"):format(device, os.date("%Y-%m-%d %H:%M")),
        ("%s %s   %d x %d%s"):format(name, version, pw, ph, Light.ready() and "" or "   can't do the light"), s }
end

local function text(r)
    local out = header(r)
    for _, rows in ipairs(r.boards) do
        out[#out + 1] = ("\n%-20s picture  worst    Lua   card"):format(rows.name)
        for i, n in ipairs(rows) do out[#out + 1] = ("%-20s %7.1f %6.1f %6.2f %6.2f"):format(WAYS[i][1], n.picture, n.worst, n.lua, n.card) end
    end
    out[#out + 1] = ("\nThree minutes of %s, a large board\nseconds  picture  worst    Lua   card"):format(BOTH[1])
    for _, n in ipairs(r.long) do
        out[#out + 1] = ("%7.0f %8.1f %6.1f %6.2f %6.2f %s"):format(n.at, n.picture, n.worst, n.lua, n.card, n.heat and HEAT[n.heat] or "")
    end
    return table.concat(out, "\n")
end

local function left(s, x, y, size, face) if Style.font(size, face) then love.graphics.print(s, x, y) end end
local function right(s, x, y, size)
    local f = Style.font(size)
    if f then love.graphics.print(s, x - f:getWidth(s), y) end
end

local function drawPage(r)
    local y, row, size, x = math.max(select(2, love.window.getSafeArea()), 20) + 4, small and 14 or 18, small and 11 or 13, 16
    love.graphics.clear(Style.bg[1], Style.bg[2], Style.bg[3])
    Style.color(Style.silver)
    for _, line in ipairs(header(r)) do left(line, x, y, size - 1); y = y + row end
    local columns = { W - 154, W - 108, W - 62, W - 16 }
    for _, rows in ipairs(r.boards) do
        y = y + row * 0.5
        Style.color(Style.glyph); left(rows.name, x, y, size, "bold")
        Style.color(Style.mute)
        for i, name in ipairs({ "picture", "worst", "Lua", "card" }) do right(name, columns[i], y, size) end
        y = y + row
        for i, n in ipairs(rows) do
            Style.color(Style.silver); left(WAYS[i][1], x, y, size)
            for k, v in ipairs({ n.picture, n.worst, n.lua, n.card }) do
                Style.color((k <= 2 and v > 17.7 or k > 2 and v > 8) and Style.warn or Style.glyph)      -- a lost picture, or half of the time there is
                right((k <= 2 and "%.1f" or "%.2f"):format(v), columns[k], y, size)
            end
            y = y + row
        end
    end
    -- Three minutes from left to right, 0 to 24 ms from below: white the picture, gray the card, a dot for one that was lost
    y = y + row * 0.5
    Style.color(Style.glyph); left(("Three minutes of %s, a large board"):format(BOTH[1]), x, y, size, "bold")
    y = y + row + 6
    local h = math.max(60, H - y - 76)
    local function at(ms) return y + h - h * math.min(1, ms / 24) end
    local function along(n) return x + 26 + (W - 42 - x) * n.at / math.max(Measure.LONG, r.long[#r.long].at) end
    love.graphics.setLineWidth(1)
    for _, ms in ipairs({ 0, 8.3, 16.7 }) do
        Style.color(Style.mute, 0.4); love.graphics.line(x + 26, at(ms), W - 16, at(ms))
        Style.color(Style.mute); left(("%.0f"):format(ms), x, at(ms) - size * 0.7, size - 1)
    end
    love.graphics.setLineWidth(2)
    for _, one in ipairs({ { "card", Style.silver }, { "picture", Style.glyph } }) do
        local pts = {}
        for _, n in ipairs(r.long) do pts[#pts + 1] = along(n); pts[#pts + 1] = at(n[one[1]]) end
        Style.color(one[2])
        if #pts >= 4 then love.graphics.line(pts) end
    end
    local a, b, most = r.long[1], r.long[#r.long], 0
    Style.color(Style.warn)
    for _, n in ipairs(r.long) do
        most = math.max(most, n.worst)
        if n.worst > 17.7 then love.graphics.circle("fill", along(n), at(n.worst), 2.5) end
    end
    Style.color(Style.silver)
    left(("card %.2f to %.2f   Lua %.2f to %.2f   worst %.1f"):format(a.card, b.card, a.lua, b.lua, most), x, y + h + 6, size)
    Style.color(Style.mute)
    left(copied and "copied. Tap: back to the game" or "Screenshot, or tap to copy it as text", x, y + h + 6 + row, size)
end

-- ── Opening and closing ──────────────────────────────────────────────────────

local HOOKS = { "update", "draw", "touchpressed", "touchmoved", "touchreleased", "touchcancelled", "mousepressed", "mousereleased", "mousemoved",
    "wheelmoved", "keypressed", "focus" }
local saved, was = {}, {}

local function close()
    set(was[1], was[2])
    for _, name in ipairs(HOOKS) do love[name] = saved[name] end
    love.window.setDisplaySleepEnabled(true)
    screen, dot, task, page, view = nil, nil, nil, nil, nil
    if love.focus then love.focus(true) end
end

-- finished: gets the text at the end, for trying this on a computer
function Measure.open(finished)
    if love.focus then love.focus(false) end             -- the game saves, and is quiet
    W, H = love.graphics.getDimensions()
    small, page, copied, progress, last = H < 700, nil, false, 0, nil
    was[1], was[2] = Light.on, Energy and Energy.on
    for _, name in ipairs(HOOKS) do saved[name] = love[name]; love[name] = nil end
    love.window.setDisplaySleepEnabled(false)
    forget()
    task = coroutine.create(everything)
    function love.update(dt)
        if not love.graphics.isActive() then last = nil; return end          -- put away: iOS allows no work for the card then
        local now = love.timer.getTime()
        if last then pictures[#pictures + 1] = (now - last) * 1000 end
        last = now
        if not task then return end
        local ok, result = coroutine.resume(task)
        if not ok then result = { broken = tostring(result) .. "\n" .. debug.traceback(task) } end
        if coroutine.status(task) == "dead" then
            task, page = nil, result
            if finished then finished(page.broken or text(page)) end
            return
        end
        lua = love.timer.getTime()                       -- what this screen does itself doesn't count
        run(view, math.min(dt, 0.1))
    end
    function love.draw()
        if page and page.broken then return love.graphics.printf(page.broken, 16, 80, W - 32) end
        if page then return drawPage(page) end
        if not view then return end                      -- it has just been opened, in the middle of a picture
        paint(view)
        luas[#luas + 1] = (love.timer.getTime() - lua) * 1000
        Style.color(Style.mute); left(state or "", 16, H - 54, 14)
        love.graphics.rectangle("fill", 16, H - 32, (W - 32) * progress, 2)
    end
    local function tap()
        if not page then return end
        if copied or page.broken then return close() end
        love.system.setClipboardText(text(page))
        copied = true
    end
    function love.touchpressed() tap() end
    function love.mousepressed(_, _, _, touch) if not touch then tap() end end
end

-- ── Three fingers ────────────────────────────────────────────────────────────

-- All three come down within a moment, stay where they are and leave together, or stay for a second. The game never hears
-- of the third, and forgets the first two. With one or two fingers, or a third that comes later, all is as ever
local TOGETHER, TAP, HOLD, STRAY = 0.35, 0.6, 1.0, 30
-- How a ring takes its light in when a level is solved: a new way, the sparks, or nothing more. On a solved board it plays again at once
local COMPARED = { "new", "sparks", "none" }
function Measure.compare(scene)
    local FinaleView, Finale = require "game.finale_view", require "game.finale"
    for i, way in ipairs(COMPARED) do if FinaleView.arrival == way then FinaleView.arrival = COMPARED[i % #COMPARED + 1]; break end end
    Measure.said = love.timer.getTime()
    local view = scene and scene.view
    local r = view and view.won and not view.screen and view.layout.next
    if not r then return end
    local won = {}; for k, v in pairs(view.won) do won[k] = v end
    won.score = Finale.compose(scene.grid, scene.goals, { x = r.x + r.w / 2, y = r.y + r.h / 2 }, scene.machine)
    won.quiet, won.played, won.t = nil, 0, view.time
    view.won = won
end
-- For a moment, at the top: three rings, and which of them it is
local function say()
    local t = Measure.said and love.timer.getTime() - Measure.said or 9
    if t > 1.5 then return end
    love.graphics.push("all"); love.graphics.origin(); love.graphics.setLineWidth(1.5)
    love.graphics.setColor(1, 1, 1, math.min(1, (1.5 - t) / 0.4))
    local x, y, now = love.graphics.getWidth() / 2, 58, require("game.finale_view").arrival
    for i, way in ipairs(COMPARED) do love.graphics.circle(now == way and "fill" or "line", x + (i - 2) * 20, y, 5) end
    love.graphics.pop()
end

function Measure.install(scene)
    if not love.touch then return end
    local fingers, count, first, trio = {}, 0, 0, nil             -- trio: "maybe", since the third came down, or "over", until all have left
    local clock = love.timer.getTime
    local down, moved, up, cancelled, update = love.touchpressed, love.touchmoved, love.touchreleased, love.touchcancelled, love.update
    local draw, focus = love.draw, love.focus
    function love.draw() draw(); say() end
    -- Whatever fingers there were are forgotten when something else takes over: some leave without a word
    function love.focus(on) if not on then fingers, count, trio = {}, 0, nil end; if focus then focus(on) end end
    function love.touchpressed(id, x, y, ...)
        if fingers[id] then count = count - 1 end                 -- it had left without a word
        if count <= 0 then count, first, trio, fingers = 0, clock(), nil, {} end
        fingers[id], count = { x, y }, count + 1
        if trio then trio = "over"; return end
        if count == 3 and clock() - first <= TOGETHER then
            trio = "maybe"
            for other in pairs(fingers) do if other ~= id and cancelled then cancelled(other) end end
            return
        end
        return down(id, x, y, ...)
    end
    function love.touchmoved(id, x, y, ...)
        local f = fingers[id]
        if not trio then return moved(id, x, y, ...) end
        if f and math.abs(x - f[1]) + math.abs(y - f[2]) > STRAY then trio = "over" end
    end
    local function gone(id)
        if not fingers[id] then return end
        fingers[id], count = nil, count - 1
        if count == 0 then
            if trio == "maybe" and clock() - first <= TAP then Measure.compare(scene) end
            trio = nil
        end
    end
    function love.touchreleased(id, x, y, ...)
        local ours = trio
        gone(id)
        if not ours then return up(id, x, y, ...) end
    end
    function love.touchcancelled(id, ...)
        local ours = trio
        if ours then trio = "over" end
        gone(id)
        if not ours and cancelled then return cancelled(id, ...) end
    end
    function love.update(dt)
        if trio == "maybe" and count == 3 and clock() - first > HOLD then
            fingers, count, trio = {}, 0, nil
            return Measure.open()
        end
        return update(dt)
    end
end

return Measure

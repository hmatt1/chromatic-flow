-- The measuring screen, for a TestFlight build: what does the light cost on a real iPhone, and what does it cost after
-- three minutes? How to put it into a build is in README.md next to this file.
--
--   Measure.install()      once, after the game has started. Three fingers on the screen for a second open it (F9 on a
--                          computer): nobody does that by accident in a game for one finger. Three that only tap
--                          (F8) change the light of the game itself, to compare while playing: as it is today, glow,
--                          room, far, and today again
--
-- It takes about four and a half minutes and needs no hands. Three real boards run, solved, each with every pass
-- switched on and off; then level 45 runs for three minutes with a new map for every picture, the worst there can be.
-- At the end everything is on one page, large enough for a screenshot. A tap copies it as text, another one leads back
-- into the game, where it was. It has boards of its own and never writes to the save.
--
-- Four numbers each time, in ms:
--   picture   from one picture to the next, the middle of all and the worst. 16.7 is 60 a second, more is a lost picture
--   Lua       what the processor needs for a picture
--   card      what the graphics card needs. With gputime.patch in LÖVE it is Metal's own time of the pictures on the
--             screen; without, the same picture is painted eight times and the wait for the answer is measured

local Style    = require "game.style"
local Renderer = require "game.renderer"
local Pieces   = require "game.pieces"
local Solver   = require "game.solver"
local Goals    = require "game.goals"
local Grid     = require "game.grid"
local Board    = require "game.board"
local Levels   = require "game.level_book"
local found, Light = pcall(require, "game.light")
if not found then Light = require "light" end

local Measure = { FRAMES = 100, SKIP = 10, LONG = 180, EVERY = 6 }     -- pictures for each number, of them not counted; seconds

local MINE = "1;10,10,BOOSTER,NSW;10,11,ORB,SE;10,12,BOOSTER,EWN;10,9,SOURCE,RS;11,11,WALL,glass;11,12,SOURCE,GW;5,8,SOURCE,RE;"
    .. "6,12,MIRROR,NE;6,8,BOOSTER,WES;7,10,SOURCE,BE;7,7,WALL,glass;7,8,ORB,EN;7,9,WALL,glass;8,10,BOOSTER,WEN;8,7,SOURCE,GS;8,8,BOOSTER,NSW;"
    .. "8,9,ORB,SW;9,10,ORB,ES;9,11,WALL,glass;9,12,ORB,WS;9,13,WALL,glass;5,14,SOURCE,RE;7,14,ORB,E;7,16,SOURCE,BN;10,14,PRISM,WNES;"
    .. "5,10,WALL,steel;10,7,WALL,steel;11,7,WALL,steel;5,16,ORB,NE;9,16,MIRROR,NW;11,15,ORB,none;5,6,PRISM,WNES;11,9,MIRROR,NE;8,15,WALL,steel"

-- What is switched on, from nothing to all of it
local WAYS = {
    { "today",               "today" },
    { "glow, at rest",       "glow" },
    { "  only the board",    "glow", edges = false },
    { "  only the edges",    "glow", board = false },
    { "glow, new map",       "glow", always = true },
    { "room, new map",       "room", always = true },
    { "  as fragments",      "room_f", always = true },
    { "far, new map",        "far", always = true },
}
local LONG_WAY = WAYS[5]                 -- glow with a new map for every picture
local function set(way)
    Light.use(way and way[2] or "today")
    Light.board, Light.edges, Light.always = not way or way.board ~= false, not way or way.edges ~= false, way and way.always or false
end

local W, H, view, state, page, progress, task, copied
local saved = {}                         -- the game's own callbacks, while this is open

-- ── A board of its own ───────────────────────────────────────────────────────

local function newView(which)
    local grid, fixed = Grid.new(), nil
    local cells, x0 = 9, 0
    if which == "own" then
        Board.decode(MINE, grid)
        cells, x0 = 8.2, 3.9
    else
        local level = Levels.LIST[which]
        Levels.lay(level, grid)
        Levels.solve(level, grid)
        fixed, cells = Levels.read(level).fixed, grid.gridW
    end
    local machine = Solver.compile(grid:toLayout())
    local cs = W / cells
    return { grid = grid, beams = machine.beams, machine = machine, goals = Goals.new(grid.holes), anims = {}, time = 0, fixed = fixed,
        prefs = {}, owed = 0, cam = { cs = cs, x = -x0 * cs, y = which == "own" and -5 * cs or H / 2 - grid.gridH / 2 * cs } }
end

local STEP = require("game.objects").Rules.STEP
local function run(v, dt)
    v.time = v.time + dt
    v.owed = v.owed + math.min(dt, 0.1)
    while v.owed >= STEP do
        v.machine:step(STEP); v.goals:update(v.beams, STEP); v.owed = v.owed - STEP
    end
end

local function paint(v)
    love.graphics.push("all")
    love.graphics.setLineStyle("smooth")
    love.graphics.setBlendMode("alpha")
    Pieces.shapes = false
    if Light.on then Light.prepare(v) end                     -- before the first thing is drawn, as in the game
    Style.beginFrame()
    Style.clear()
    Renderer.drawBoard(v); Renderer.drawFixed(v); Renderer.drawBeams(v); Renderer.drawHoles(v); Renderer.drawPieces(v)
    love.graphics.pop()
end

-- ── Clocks ───────────────────────────────────────────────────────────────────

local last, lua, pictures, luas, cards = nil, 0, {}, {}, {}
local function middle(list)
    if #list == 0 then return 0, 0 end
    table.sort(list)
    return list[math.floor(#list / 2) + 1], list[#list]
end
local function forget() for _, l in ipairs({ pictures, luas, cards }) do for i = #l, 1, -1 do l[i] = nil end end end

local stats = {}
local function metal()                   -- seconds the card has worked so far, if LÖVE can tell
    love.graphics.getStats(stats)
    return stats.gputime
end

local dot, screen
local function wait()
    dot = dot or love.graphics.newCanvas(1, 1, { dpiscale = 1 })
    love.graphics.push("all"); love.graphics.reset(); love.graphics.setCanvas(dot); love.graphics.clear(0, 0, 0); love.graphics.pop()
    love.graphics.readbackTexture(dot)
end
local TIMES = 8
local function painted()                 -- without Metal's own time: how long eight pictures take the card, one of them
    screen = screen or love.graphics.newCanvas(W, H, { dpiscale = love.graphics.getDPIScale() })
    local function time(n)
        wait()
        love.graphics.push("all"); love.graphics.reset(); love.graphics.setCanvas(screen)
        for _ = 1, n do paint(view) end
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

local function frames(n)
    for i = 1, n do
        coroutine.yield()
        if i == Measure.SKIP then forget() end
    end
end

local function numbers(n)                -- of the next n pictures, and then of the card
    local before = metal()
    local from
    frames(Measure.SKIP)
    from = metal()
    for _ = 1, n do coroutine.yield() end
    local r = {}
    r.picture, r.worst = middle(pictures)
    r.lua = middle(luas)
    r.card = before and (metal() - from) * 1000 / n or painted()
    last = nil
    return r
end

local function heat() love.graphics.getStats(stats); return stats.thermalstate end

local function everything()
    local out = { boards = {}, long = {} }
    local boards, done, whole = { 30, 45, "own" }, 0, 0
    whole = #boards * #WAYS * Measure.FRAMES / 60 + Measure.LONG
    local _, power = love.system.getPowerInfo()
    out.power, out.heat = power, heat()
    -- What a player would wait for once, as the game starts: the shaders, and the first map
    view = newView(boards[1])
    set(LONG_WAY)
    wait()
    local t = love.timer.getTime()
    for _, name in ipairs({ "c_glow", "glow_floor", "glow_rim" }) do Light.shader(name) end
    out.compiled = (love.timer.getTime() - t) * 1000
    paint(view); wait()
    out.first = (love.timer.getTime() - t) * 1000
    for _, which in ipairs(boards) do
        view = newView(which)
        local rows = { which = which }
        out.boards[#out.boards + 1] = rows
        for _, way in ipairs(WAYS) do
            set(way)
            state = way[1]
            rows[#rows + 1] = numbers(Measure.FRAMES)
            done = done + Measure.FRAMES / 60
            progress = done / whole
        end
    end
    view = newView(45)
    set(LONG_WAY)
    state = "three minutes"
    local start = love.timer.getTime()
    while love.timer.getTime() - start < Measure.LONG do
        local t = love.timer.getTime()
        local before, count = metal(), 0
        frames(Measure.SKIP)
        while love.timer.getTime() - t < Measure.EVERY - 0.3 do coroutine.yield(); count = count + 1 end
        local r = { at = love.timer.getTime() - start }
        r.picture, r.worst = middle(pictures)
        r.lua = middle(luas)
        r.card = before and (metal() - before) * 1000 / (count + Measure.SKIP) or painted()
        r.heat = heat()
        last = nil
        out.long[#out.long + 1] = r
        progress = (done + r.at) / whole
    end
    _, power = love.system.getPowerInfo()
    out.powerAfter, out.native = power, metal() ~= nil
    set(nil)
    return out
end

-- ── The page ─────────────────────────────────────────────────────────────────

local HEAT = { [0] = "cool", "warm", "hot", "critical" }
local function header(r)
    local name, version, _, device = love.graphics.getRendererInfo()
    local pw, ph = love.graphics.getPixelDimensions()
    local lines = { ("%s   %s"):format(device, os.date("%Y-%m-%d %H:%M")), ("%s %s   %d x %d   map %d a square"):format(name, version, pw, ph, Light.TEXELS) }
    local s = r.native and "card: Metal's own time" or "card: painted eight times"
    if r.power then s = s .. ("   battery %d to %d %%"):format(r.power, r.powerAfter or r.power) end
    if r.heat then s = s .. ("   %s to %s"):format(HEAT[r.heat] or "?", HEAT[r.long[#r.long].heat] or "?") end
    lines[3] = s
    lines[4] = ("shaders %.0f ms, with the first picture %.0f ms"):format(r.compiled, r.first)
    return lines
end
local NAMES = { [30] = "Level 30", [45] = "Level 45", own = "Own board" }

function Measure.text(r)
    local out = header(r)
    for _, rows in ipairs(r.boards) do
        out[#out + 1] = ("\n%-20s picture  worst    Lua   card"):format(NAMES[rows.which])
        for i, n in ipairs(rows) do out[#out + 1] = ("%-20s %7.1f %6.1f %6.2f %6.2f"):format(WAYS[i][1], n.picture, n.worst, n.lua, n.card) end
    end
    out[#out + 1] = "\nLevel 45, glow, a new map for every picture\nseconds  picture  worst    Lua   card"
    for _, n in ipairs(r.long) do
        out[#out + 1] = ("%7.0f %8.1f %6.1f %6.2f %6.2f %s"):format(n.at, n.picture, n.worst, n.lua, n.card, n.heat and HEAT[n.heat] or "")
    end
    return table.concat(out, "\n")
end

local function right(text, x, y, size, face)
    local f = Style.font(size, face)
    if f then love.graphics.print(text, x - f:getWidth(text), y) end
end
local function left(text, x, y, size, face)
    if Style.font(size, face) then love.graphics.print(text, x, y) end
end

local function drawPage(r)
    local small = H < 700
    local y, row, size, x = math.max(select(2, love.window.getSafeArea()), 20) + 4, small and 12.5 or 15.5, small and 10 or 12, 16
    love.graphics.clear(Style.bg[1], Style.bg[2], Style.bg[3])
    Style.color(Style.silver)
    for i, line in ipairs(header(r)) do left(line, x, y, i == 1 and size + 2 or size - 1); y = y + row + (i == 1 and 2 or 0) end
    local columns = { W - 154, W - 108, W - 62, W - 16 }
    for _, rows in ipairs(r.boards) do
        y = y + row * 0.5
        Style.color(Style.glyph); left(NAMES[rows.which], x, y, size, "bold")
        Style.color(Style.mute)
        for i, name in ipairs({ "picture", "worst", "Lua", "card" }) do right(name, columns[i], y, size) end
        y = y + row
        for i, n in ipairs(rows) do
            Style.color(Style.silver); left(WAYS[i][1], x, y, size)
            for k, v in ipairs({ n.picture, n.worst, n.lua, n.card }) do
                local late = k <= 2 and v > 17.7 or k > 2 and v > 8          -- a lost picture, or half of the time there is
                Style.color(late and Style.warn or Style.glyph)
                right((k <= 2 and "%.1f" or "%.2f"):format(v), columns[k], y, size)
            end
            y = y + row
        end
    end
    -- Three minutes from left to right, 0 to 20 ms from below: white the picture, gray the card, a dot the worst
    y = y + row * 0.5
    Style.color(Style.glyph); left("Three minutes of glow, a new map for every picture", x, y, size, "bold")
    y = y + row + 6
    local h = math.max(60, H - y - 62)
    local function at(ms) return y + h - h * math.min(1, ms / 24) end
    love.graphics.setLineWidth(1)
    for _, ms in ipairs({ 0, 8.3, 16.7 }) do
        Style.color(Style.mute, 0.4); love.graphics.line(x + 26, at(ms), W - 16, at(ms))
        Style.color(Style.mute); left(("%.0f"):format(ms), x, at(ms) - size * 0.7, size - 1)
    end
    local function curve(key, color)
        local pts = {}
        for _, n in ipairs(r.long) do pts[#pts + 1] = x + 26 + (W - 42 - x) * n.at / Measure.LONG; pts[#pts + 1] = at(n[key]) end
        Style.color(color)
        love.graphics.setLineWidth(2)
        if #pts >= 4 then love.graphics.line(pts) end
    end
    curve("card", Style.silver); curve("picture", Style.glyph)
    Style.color(Style.warn)
    for _, n in ipairs(r.long) do if n.worst > 17.7 then love.graphics.circle("fill", x + 26 + (W - 42 - x) * n.at / Measure.LONG, at(n.worst), 2.5) end end
    local a, b = r.long[1], r.long[#r.long]
    if a then
        Style.color(Style.silver)
        left(("card %.2f to %.2f   Lua %.2f to %.2f   worst %.1f"):format(a.card, b.card, a.lua, b.lua,
            (function() local m = 0; for _, n in ipairs(r.long) do m = math.max(m, n.worst) end; return m end)()), x, y + h + 6, size)
    end
    Style.color(Style.mute)
    left(copied and "copied. Tap: back to the game" or "Screenshot, or tap to copy it as text", x, y + h + 6 + row, size)
end

-- ── Opening and closing ──────────────────────────────────────────────────────

local HOOKS = { "update", "draw", "touchpressed", "touchmoved", "touchreleased", "touchcancelled", "mousepressed", "mousereleased", "mousemoved", "wheelmoved", "keypressed", "focus" }
function Measure.close()
    set(nil)
    for _, name in ipairs(HOOKS) do love[name] = saved[name] end
    love.window.setDisplaySleepEnabled(true)
    screen, dot, task, page, view = nil, nil, nil, nil, nil
end

function Measure.open(finished)
    W, H = love.graphics.getDimensions()
    Light.install()
    page, copied, progress, last = nil, false, 0, nil
    for _, name in ipairs(HOOKS) do saved[name] = love[name]; love[name] = nil end
    love.window.setDisplaySleepEnabled(false)
    local was = { Light.on, Light.strength }
    Light.strength = 1
    for _, l in ipairs({ pictures, luas, cards }) do for i = #l, 1, -1 do l[i] = nil end end
    task = coroutine.create(everything)
    function love.update(dt)
        local now = love.timer.getTime()
        if last then pictures[#pictures + 1] = (now - last) * 1000 end
        last, lua = now, now
        if not task then return end
        local ok, result = coroutine.resume(task)
        if not ok then page = { broken = tostring(result) .. "\n" .. debug.traceback(task) }; print(page.broken) end
        if coroutine.status(task) == "dead" then
            task, page = nil, ok and result or page
            if ok then print(Measure.text(page)) end
            if finished then finished(page) end
            return
        end
        lua = love.timer.getTime()                     -- what this screen does itself doesn't count
        run(view, math.min(dt, 0.1))
    end
    function love.draw()
        if page and page.broken then return love.graphics.printf(page.broken, 16, 80, W - 32) end
        if page then return drawPage(page) end
        if not view then return end                    -- it has just been opened, in the middle of a picture
        paint(view)
        luas[#luas + 1] = (love.timer.getTime() - lua) * 1000
        Style.color(Style.mute); left(state or "", 16, H - 54, 14)
        love.graphics.rectangle("fill", 16, H - 32, (W - 32) * progress, 2)
    end
    local function tap()
        if not page then return end
        if copied or page.broken then Light.on, Light.strength = was[1], was[2]; return Measure.close() end
        love.system.setClipboardText(Measure.text(page))
        copied = true
    end
    function love.touchpressed() tap() end
    function love.mousepressed(_, _, _, touch) if not touch then tap() end end
    function love.keypressed(key) if key == "escape" then Measure.close() end end
end

local HOLD, LOOKS = 1, { today = "glow", glow = "room", room = "far", far = "today" }
function Measure.install()
    local since, look = nil, "today"
    Light.install()
    local function wrap(name, fn)
        local before = love[name]
        love[name] = function(...) fn(...); if before then return before(...) end end
    end
    local function change() look = LOOKS[look]; Light.use(look) end
    -- What the game knows of these fingers ends here
    local function letGo() for _, id in ipairs(love.touch.getTouches()) do if love.touchcancelled then love.touchcancelled(id) end end end
    wrap("touchpressed", function() if #love.touch.getTouches() >= 3 and not since then since = love.timer.getTime() end end)
    wrap("touchreleased", function() if since then since = nil; letGo(); change() end end)
    wrap("update", function() if since and love.timer.getTime() - since > HOLD then since = nil; letGo(); Measure.open() end end)
    wrap("keypressed", function(key) if key == "f9" then Measure.open() elseif key == "f8" then change() end end)
end

return Measure

-- The real game with and without the light in the room (game/light.lua): pictures, films and what it costs. From the root
-- of the repo, with the LÖVE of tools/build-love.ps1; $env:PLAY_W and PLAY_H = 375, 667 for a small phone:
--   lovec tools/light shots <folder> [scene,scene]    each as <scene>-off.png and <scene>-on.png, three pixels a point; then sheet.py
--   lovec tools/light film <folder> beat|drag1|drag12|win [on|off]     60 pictures a second, needs ffmpeg; then flicker.py
--   lovec tools/light bench                           milliseconds of the graphics card and of Lua
--   lovec tools/light measure <folder> [seconds]      the measuring screen of the TestFlight build, and a picture of its page
-- Scenes: the number of a level, solved and running; title, sandbox, sandbox-far, select, hold, reset, clear, shapes, calm, hint

if love.setDeprecationOutput then love.setDeprecationOutput(false) end
io.stdout:setvbuf("no")
local repo, here = love.filesystem.getWorkingDirectory(), love.filesystem.getSource()
assert(love.filesystem.mountFullPath(repo, "", "read", true))
package.path = repo .. "/?.lua;" .. here .. "/?.lua;" .. package.path
assert(loadfile(repo .. "/main.lua"))()
love.window.setMode = function() return true end
love.window.hasFocus = function() return true end

local Screen, Save, Scene = require "game.screen", require "game.save", require "game.scene"
local Levels, Board, Light = require "game.level_book", require "game.board", require "game.light"
local W, H = tonumber(os.getenv("PLAY_W") or 390), tonumber(os.getenv("PLAY_H") or 844)
local scene

-- ── The boards ───────────────────────────────────────────────────────────────

-- Three lights that chase each other, and around them glass, steel and mirrors with no light of their own
local MINE = "1;10,10,BOOSTER,NSW;10,11,ORB,SE;10,12,BOOSTER,EWN;10,9,SOURCE,RS;11,11,WALL,glass;11,12,SOURCE,GW;5,8,SOURCE,RE;"
    .. "6,12,MIRROR,NE;6,8,BOOSTER,WES;7,10,SOURCE,BE;7,7,WALL,glass;7,8,ORB,EN;7,9,WALL,glass;8,10,BOOSTER,WEN;8,7,SOURCE,GS;8,8,BOOSTER,NSW;"
    .. "8,9,ORB,SW;9,10,ORB,ES;9,11,WALL,glass;9,12,ORB,WS;9,13,WALL,glass;5,14,SOURCE,RE;7,14,ORB,E;7,16,SOURCE,BN;10,14,PRISM,WNES;"
    .. "5,10,WALL,steel;10,7,WALL,steel;11,7,WALL,steel;5,16,ORB,NE;9,16,MIRROR,NW;11,15,ORB,none;5,6,PRISM,WNES;11,9,MIRROR,NE;8,15,WALL,steel"

local function frames(n) for _ = 1, n do scene:update(1 / 60) end end
local function open(what) Save.set("open", what); scene:load() end
local function solved(n)
    local level = Levels.LIST[n]
    open("level:" .. level.id); frames(2)
    Levels.solve(level, scene.grid); scene:_edited(); frames(150)
    scene.view.won, scene.goals.solved, scene.view.selected = nil, true, nil
end
local function touch(what, x, y) scene["touch" .. what](scene, 1, x, y) end
local function middle(r) return r.x + r.w / 2, r.y + r.h / 2 end
local function tap(x, y) touch("pressed", x, y); frames(3); touch("released", x, y); frames(6) end

local SCENES = {}
function SCENES.mine(cs, x, y)
    Save.set("board", MINE); Save.set("camera", "")
    open("mine"); frames(5)
    scene.grid:clear(); Board.decode(MINE, scene.grid); scene:_edited()
    if cs then scene.cam.cs, scene.cam.x, scene.cam.y = cs, x, y end
    frames(150); scene.view.selected = nil
end
function SCENES.sandbox() SCENES.mine(48, -186, -178) end
-- As much light as there can be
function SCENES.full()
    SCENES.mine()
    scene.grid:clear()
    local t = {}
    for y = 1, scene.grid.gridH do
        t[#t + 1] = ("1,%d,SOURCE,%sE"):format(y, ("RGB"):sub(y % 3 + 1, y % 3 + 1))
        if y % 2 == 0 then t[#t + 1] = ("%d,%d,WALL,glass"):format(scene.grid.gridW, y) end
    end
    for x = 3, scene.grid.gridW - 1, 3 do t[#t + 1] = ("%d,%d,ORB,E"):format(x, x) end
    Board.decode("1;" .. table.concat(t, ";"), scene.grid); scene:_edited()
    scene.cam:zoomAt(W / 2, H / 2, 1, 0.01); frames(60)
end
SCENES["sandbox-far"] = function() SCENES.mine(); scene.cam:zoomAt(W / 2, H / 2, 1, 0.01); frames(30) end
function SCENES.title() Save.set("board", MINE); solved(45); scene:_goto("title"); frames(150) end
function SCENES.select() solved(44); scene:_select(4, 5); frames(30) end
function SCENES.hold() solved(12); local x, y = scene.cam:cellCentre(4, 6); local r = scene.view.layout.tray[1]; local x0, y0 = middle(r)
    touch("pressed", x0, y0); for i = 1, 20 do touch("moved", x0 + (x - x0) * i / 20, y0 + (y + 44 - y0) * i / 20); frames(1) end; frames(20) end
function SCENES.reset() solved(44); tap(middle(scene.view.layout.reset)); frames(40) end
function SCENES.clear() SCENES.sandbox(); tap(middle(scene.view.layout.reset)); frames(40) end
function SCENES.shapes() Save.set("shapes", 1); solved(30) end
function SCENES.calm() Save.set("reduce_motion", 1); solved(44) end
function SCENES.hint() open("level:" .. Levels.LIST[12].id); frames(30); for _ = 1, 3 do tap(middle(scene.view.layout.hint)); frames(200) end end
local function go(name)
    for _, key in ipairs({ "shapes", "reduce_motion" }) do Save.set(key, 0) end
    Save.set("known", "place,select,mirror,ring,turn,flip,fill,color,arrow_on,arrow_off,across,run,move_start,place_MIRROR,place_ORB,place_BOOSTER,place_PRISM,place_SOURCE,place_WALL")
    local done = {}
    for i = 1, 43 do done[i] = Levels.LIST[i].id end
    Save.set("solved", table.concat(done, ",")); Save.set("unveiled", "SOURCE,MIRROR,ORB,WALL,PRISM,BOOSTER"); Save.set("board", "")
    if tonumber(name) then solved(tonumber(name)) else assert(SCENES[name], name)() end
end

-- ── Into a picture ───────────────────────────────────────────────────────────

local pictures, ratio = {}, love.graphics.getDPIScale
local function canvas(scale)
    pictures[scale] = pictures[scale] or love.graphics.newCanvas(W, H, { dpiscale = scale, format = "rgba8" })
    return pictures[scale]
end
-- The light needs some pictures: one map for each, and its strength comes slowly
local function paint(scale)
    love.graphics.getDPIScale = function() return scale end
    love.graphics.push("all"); love.graphics.reset()
    love.graphics.setCanvas(canvas(scale))
    love.graphics.translate(Screen.left, Screen.top)
    scene:draw()
    love.graphics.pop()
    love.graphics.getDPIScale = ratio
end
local function shots(folder, names)
    for name in (names or "1,12,21,30,44,47,title,sandbox,sandbox-far,select,hold,reset,clear,shapes,calm,hint"):gmatch("[^,]+") do
        Light.on = false
        go(name)
        paint(3)
        local before = love.graphics.readbackTexture(canvas(3))
        Light.on = true
        paint(3)
        -- The same moment, but as if the light had been there all the time
        local time = scene.view.time
        for i = 1, 8 do paint(3) end
        if Light.settle then Light.settle(); paint(3) end
        scene.view.time = time
        for state, image in pairs({ off = before, on = love.graphics.readbackTexture(canvas(3)) }) do
            local f = assert(io.open(("%s/%s-%s.png"):format(folder, name, state), "wb"))
            f:write(image:encode("png"):getString()); f:close()
        end
        print("scene " .. name)
    end
end

-- ── Films ────────────────────────────────────────────────────────────────────

local FILMS = {}
FILMS.beat = function(film) go("44"); film(nil, 480) end
local function drag(level, solve, points)
    return function(film)
        go("1")
        if solve then solved(level) else open("level:" .. Levels.LIST[level].id); frames(30) end
        film(nil, 30)
        local x, y = middle(scene.view.layout.tray[1])
        touch("pressed", x, y)
        for _, p in ipairs(points) do
            local x1, y1 = scene.cam:cellCentre(p[1], p[2])
            local x0, y0 = x, y
            film(function(t) t = t * t * (3 - 2 * t); x, y = x0 + (x1 - x0) * t, y0 + (y1 + 44 - y0) * t; touch("moved", x, y) end, p[3])
            film(nil, 6)
            if p.drop then
                touch("released", x, y); film(nil, 45)
                scene.view.won, scene.goals.solved = nil, true
                if p.again then y = y - 44; touch("pressed", x, y) end
            end
        end
        film(nil, 60)
    end
end
FILMS.drag1 = drag(1, false, { { 2, 4, 40 }, { 2, 6, 30, drop = true, again = true }, { 4, 6, 45, drop = true, again = true }, { 3, 6, 30, drop = true, again = true }, { 4, 6, 30, drop = true } })
FILMS.drag12 = drag(12, true, { { 2, 6, 40, drop = true, again = true }, { 4, 4, 45, drop = true, again = true }, { 5, 6, 45, drop = true, again = true }, { 5, 8, 30, drop = true } })
FILMS.win = function(film)
    go("1"); open("level:" .. Levels.LIST[21].id); frames(30); film(nil, 20)
    Levels.solve(Levels.LIST[21], scene.grid); scene:_edited(); film(nil, 260)
end
local function film(folder, name, state)
    local scale, count = 2, 0
    Light.on = state ~= "off"
    local pipe = assert(io.popen(('ffmpeg -y -loglevel error -f rawvideo -pix_fmt rgba -s %dx%d -r 60 -i - -c:v libx264 -crf 14 -pix_fmt yuv420p "%s/%s-%s.mp4"')
        :format(canvas(scale):getPixelWidth(), canvas(scale):getPixelHeight(), folder, name, state or "on"), "wb"))
    FILMS[name](function(fn, n)
        for i = 1, n do
            if fn then fn(i / n) end
            frames(1); paint(scale); count = count + 1
            pipe:write(love.graphics.readbackTexture(canvas(scale)):getString())
        end
    end)
    pipe:close()
    print(("film %s-%s: %d pictures"):format(name, state or "on", count))
end

-- ── What it costs ────────────────────────────────────────────────────────────

local function bench()
    local dot = love.graphics.newCanvas(1, 1, { dpiscale = 1 })
    local function wait() love.graphics.push("all"); love.graphics.reset(); love.graphics.setCanvas(dot); love.graphics.clear(0, 0, 0); love.graphics.pop(); love.graphics.readbackTexture(dot) end
    -- LÖVE hands everything over when something is read back (Vulkan), so the wait for the answer is the time of the card
    local function card(fn, times)
        local all = {}
        for r = 1, 25 do
            local t = { 0, 0 }
            for k = 1, 2 do
                wait()
                if k == 2 then for _ = 1, times do fn() end end
                love.graphics.flushBatch()
                local from = love.timer.getTime()
                wait(); t[k] = love.timer.getTime() - from
            end
            all[r] = (t[2] - t[1]) * 1000 / times
        end
        table.sort(all)
        return all[13]
    end
    local function lua(fn, times)
        local all = {}
        for r = 1, 9 do
            collectgarbage(); collectgarbage("stop")
            local kb, from = collectgarbage("count"), love.timer.getTime()
            for _ = 1, times do fn() end
            all[r] = { (love.timer.getTime() - from) * 1000 / times, (collectgarbage("count") - kb) / times }
            collectgarbage("restart"); wait()
        end
        table.sort(all, function(a, b) return a[1] < b[1] end)
        return all[5][1], all[5][2]
    end
    local step = 0
    local function map() step = step + 1; scene.view.time = scene.view.time + 0.03; Light.again(); Light.prepare(scene.view) end
    local function rest() Light.prepare(scene.view) end
    if jit then jit.off() end
    print("scene        texels lights colors |  card, ms: new map  picture off  on  | Lua, ms (KB of garbage): new map  at rest | maps in 10 s")
    for _, name in ipairs({ "12", "21", "30", "44", "47", "sandbox", "full" }) do
        Light.on = true
        go(name); paint(1)
        local s = Light.state()
        local a = card(map, 40)
        Light.on = false; local off = card(function() paint(1179 / 390) end, 8)
        Light.on = true; local on = card(function() paint(1179 / 390) end, 8)
        local new, kb1 = lua(map, 60)
        local still, kb2 = lua(rest, 300)
        local before = Light.made
        for _ = 1, 600 do frames(1); paint(1) end
        print(("%-12s %4d %6d %6d  | %16.4f %12.4f %8.4f | %14.4f (%.2f) %8.4f (%.2f) | %d of 600"):format(name, s[1], s[2], s[3], a, off, on, new, kb1, still, kb2, Light.made - before))
    end
end

love.update, love.draw = function() end, function() end

-- ── Start ────────────────────────────────────────────────────────────────────

local load, stay = love.load, false
local function measure(folder, seconds)
    local Measure = require "game.measure"
    Measure.LONG, stay = tonumber(seconds) or Measure.LONG, true
    if seconds then Measure.EVERY = 2 end
    Measure.open(function(text)
        print(text)
        local draw = love.draw
        function love.draw()
            love.graphics.captureScreenshot(function(image)
                local f = assert(io.open(folder .. "/measure.png", "wb")); f:write(image:encode("png"):getString()); f:close()
                love.event.quit(0)
            end)
            draw()
            love.draw = draw
        end
    end)
end
function love.load(args)
    for _, file in ipairs({ "save.txt", "save-before.txt" }) do love.filesystem.remove(file) end
    local first = Scene.load
    Scene.load = function(self, ...) scene = self; return first(self, ...) end
    Screen.update = function() local top = H > 800 and 44 or 20; Screen.left, Screen.top, Screen.w, Screen.h = 0, top, W, H - top - (H > 800 and 34 or 0) end
    love.audio.setVolume(0)
    local from = love.timer.getTime()
    load({})
    print(("started in %.0f ms, light %s"):format((love.timer.getTime() - from) * 1000, tostring(Light.ready())))
    if args[1] == "shots" then shots(args[2], args[3]) elseif args[1] == "film" then film(args[2], args[3], args[4])
    elseif args[1] == "measure" then return measure(args[2], args[3]) else bench() end
    love.event.quit(0)
end
function love.errorhandler(message)
    print("ERROR " .. tostring(message) .. "\n" .. debug.traceback())
    return function() return 1 end
end

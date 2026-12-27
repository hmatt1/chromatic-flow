-- Would compute shaders make the board one lit place, and is it worth it? A small program around the real game: its
-- boards, its solver, its drawing, and light.lua on top. From the root of the repo:
--   lovec tools/light shots <folder> [scene,scene]     every scene as it is today, near in three strengths, far
--   lovec tools/light film <folder> beat|drag1|drag12 [look]
--   lovec tools/light check <folder>                   measures pictures against m/light.md, see check.lua
--   lovec tools/light bench <folder>                   what it costs, see bench.lua
--   lovec tools/light measure [quick]                  the measuring screen for the iPhone, see measure.lua
--   lovec tools/light hold                             tries out the way into it, with pretended fingers
--   lovec tools/light watch [scene] [method]           to look at it; 1 today, 2 near, 3 glow, 4 room, 5 far, up and down for the strength
-- $env:LIGHT_RENDERER = "vulkan" for another backend, $env:TEXELS = 8 for another size of the map

if love.setDeprecationOutput then love.setDeprecationOutput(false) end
io.stdout:setvbuf("no")
local repo, here = love.filesystem.getWorkingDirectory(), love.filesystem.getSource()
assert(love.filesystem.mountFullPath(repo, "", "read", true))
package.path = repo .. "/?.lua;" .. here .. "/?.lua;" .. package.path
assert(loadfile(repo .. "/main.lua"))()
love.window.setMode = function() return true end
love.window.hasFocus = function() return true end

local Screen, Save, Scene = require "game.screen", require "game.save", require "game.scene"
local Levels, Board, Shaders = require "game.level_book", require "game.board", require "game.shaders"
local Light = require "light"
Light.TEXELS = tonumber(os.getenv("TEXELS") or Light.TEXELS)

local L = { Light = Light, W = 390, H = 844 }
local scene

-- ── The boards ───────────────────────────────────────────────────────────────

-- Three lights that chase each other, and around them glass, steel and mirrors with no light of their own
local MINE = "1;10,10,BOOSTER,NSW;10,11,ORB,SE;10,12,BOOSTER,EWN;10,9,SOURCE,RS;11,11,WALL,glass;11,12,SOURCE,GW;5,8,SOURCE,RE;"
    .. "6,12,MIRROR,NE;6,8,BOOSTER,WES;7,10,SOURCE,BE;7,7,WALL,glass;7,8,ORB,EN;7,9,WALL,glass;8,10,BOOSTER,WEN;8,7,SOURCE,GS;8,8,BOOSTER,NSW;"
    .. "8,9,ORB,SW;9,10,ORB,ES;9,11,WALL,glass;9,12,ORB,WS;9,13,WALL,glass;"
    .. "5,14,SOURCE,RE;7,14,ORB,E;7,16,SOURCE,BN;10,14,PRISM,WNES;5,10,WALL,steel;10,7,WALL,steel;11,7,WALL,steel;5,16,ORB,NE;9,16,MIRROR,NW;"
    .. "11,15,ORB,none;5,6,PRISM,WNES;11,9,MIRROR,NE;8,15,WALL,steel"

local function open(what) Save.set("open", what); scene:load() end
local function frames(n) for _ = 1, n do scene:update(1 / 60) end end
function L.solved(n)
    local level = Levels.LIST[n]
    open("level:" .. level.id)
    frames(2)
    Levels.solve(level, scene.grid); scene:_edited(); frames(150)
    scene.view.won, scene.goals.solved = nil, true
    scene.view.selected = nil
end

L.SCENES = { "12", "21", "30", "45", "title", "sandbox" }           -- or the number of any other level
function L.go(name)
    Save.set("known", "place,select,mirror,ring,turn,flip,fill,color,arrow_on,arrow_off,across,run,move_start,place_MIRROR,place_ORB,place_BOOSTER,place_PRISM,place_SOURCE,place_WALL")
    Save.set("board", "")
    if tonumber(name) then return L.solved(tonumber(name)) end
    local done = {}
    for i = 1, 44 do done[i] = Levels.LIST[i].id end
    Save.set("solved", table.concat(done, ","))
    Save.set("unveiled", "SOURCE,MIRROR,ORB,WALL,PRISM,BOOSTER")
    Save.set("board", MINE)
    if name == "sandbox" then
        Save.set("camera", "")
        open("mine")
        frames(5)
        scene.grid:clear()
        Board.decode(MINE, scene.grid)
        scene:_edited()
        scene.cam.cs = 48; scene.cam.x, scene.cam.y = -186, -178
        frames(150)
    else                               -- the title, with level 45 running behind its door
        L.solved(45)
        scene:_goto("title")
        frames(150)
    end
end
-- A board of one's own, seen so large and from there. As text, the way board.lua saves one
function L.board(text, cs, x, y)
    Save.set("board", ""); Save.set("camera", "")
    open("mine")
    scene.grid:clear()
    Board.decode(text, scene.grid)
    scene:_edited()
    frames(2)
    scene.view.selected = nil
    scene.cam.cs, scene.cam.x, scene.cam.y = cs, x, y
end
function L.view() return scene.view end
function L.step() frames(1) end

-- ── Into a picture ───────────────────────────────────────────────────────────

local pictures = {}
-- scale: pixels per point, as LÖVE has it on a phone
function L.canvas(scale)
    pictures[scale] = pictures[scale] or love.graphics.newCanvas(L.W, L.H, { dpiscale = scale, format = "rgba8" })
    return pictures[scale]
end
local ratio = love.graphics.getDPIScale
function L.paint(scale)
    love.graphics.getDPIScale = function() return scale end
    love.graphics.push("all")
    love.graphics.reset()
    love.graphics.setCanvas(L.canvas(scale))
    love.graphics.translate(Screen.left, Screen.top)
    scene:draw()
    love.graphics.pop()
    love.graphics.getDPIScale = ratio
end
function L.save(scale, path)
    local f = assert(io.open(path, "wb"))
    f:write(love.graphics.readbackTexture(L.canvas(scale)):encode("png"):getString())
    f:close()
end

-- $env:ONLY = "today-1,glow-1,": only these looks
local function shots(folder, only)
    local wanted = os.getenv("ONLY")
    local names = L.SCENES
    if only then
        names = {}
        for name in only:gmatch("[^,]+") do names[#names + 1] = name end
    end
    for _, name in ipairs(names) do
        do
            Light.use("today")
            L.go(name)
            -- In Astra's worktree with $env:MOMENTS = 5 "today" is her study without compute
            local cheap = os.getenv("MOMENTS") and { { "today", "cheap", 1 } }
            for _, v in ipairs(cheap or { { "today", "today", 1 }, { "near", "near", 0.5 }, { "near", "near", 1 }, { "near", "near", 2 },
                { "near_f", "near_f", 1 },
                { "room", "room", 0.5 }, { "room", "room", 1 }, { "room", "room", 2 }, { "room_f", "room_f", 1 }, { "far", "far", 1 }, { "far_f", "far_f", 1 },
                { "glow", "glow", 0.6 }, { "glow", "glow", 1 } }) do
                if not wanted or wanted:find(v[2] .. "-" .. v[3] .. ",", 1, true) then
                Light.use(v[1]); Light.strength = v[3]
                L.paint(3)
                L.save(3, ("%s/%s-%s-%s.png"):format(folder, name, v[2], v[3]))
                end
            end
            Light.strength = 1
            print("scene " .. name .. " " .. Light.updates)
        end
    end
end

-- ── Films ───────────────────────────────────────────────────────────────────

-- 60 pictures a second at two pixels a point, straight into ffmpeg; and how much the board flickers, see flicker.py
local FILMS = {}
function L.touch(what, x, y) scene["touch" .. what](scene, 1, x, y) end
-- frame() is called for each picture; go(fn, n) films n of them, fn(t) first with t from 0 to 1
FILMS.beat = function(go) L.go("44"); go(nil, 480) end
local function drag(level, kind, points)
    return function(go)
        local def = Levels.LIST[level]
        Save.set("known", "place,select,mirror,ring,turn,flip,fill,color,arrow_on,arrow_off,across,run,move_start,place_MIRROR,place_ORB")
        open("level:" .. def.id); frames(30)
        if level == 12 then Levels.solve(def, scene.grid); scene:_edited(); frames(60); scene.view.won, scene.goals.solved, scene.view.selected = nil, true, nil end
        local x, y
        go(nil, 30)
        for _, r in ipairs(scene.view.layout.tray) do if r.type == kind then x, y = r.x + r.w / 2, r.y + r.h / 2 end end
        L.touch("pressed", x, y)
        for _, p in ipairs(points) do
            local x1, y1 = scene.cam:cellCentre(p[1], p[2])
            y1 = y1 + 44
            local x0, y0 = x, y
            go(function(t) t = t * t * (3 - 2 * t); x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t; L.touch("moved", x, y) end, p[3])
            go(nil, p[4] or 6)
            if p.drop then
                L.touch("released", x, y); go(nil, 45)
                scene.view.won, scene.goals.solved = nil, true
                if p.again then L.touch("pressed", x, y - 44); y = y - 44 end
            end
        end
        go(nil, 60)
    end
end
FILMS.drag1 = drag(1, "MIRROR", { { 2, 4, 40 }, { 2, 6, 30, drop = true, again = true }, { 4, 6, 45, drop = true, again = true }, { 3, 6, 30, drop = true, again = true }, { 4, 6, 30, drop = true } })
FILMS.drag12 = drag(12, "MIRROR", { { 2, 6, 40, drop = true, again = true }, { 4, 4, 45, drop = true, again = true }, { 5, 6, 45, drop = true, again = true }, { 5, 8, 30, drop = true } })
local function film(folder, name, look)
    local scale = 2
    Light.use("today")
    local size = L.canvas(scale)
    local pipe = assert(io.popen(('ffmpeg -y -loglevel error -f rawvideo -pix_fmt rgba -s %dx%d -r 60 -i - -c:v libx264 -crf 14 -pix_fmt yuv420p "%s/%s-%s.mp4"')
        :format(size:getPixelWidth(), size:getPixelHeight(), folder, name, look), "wb"))
    local made, count, first = Light.updates, 0, true
    FILMS[name](function(fn, n)
        for i = 1, n do
            if fn then fn(i / n) end
            Light.use(look)
            frames(1)
            L.paint(scale)
            pipe:write(love.graphics.readbackTexture(L.canvas(scale)):getString())
            count = count + 1
        end
    end)
    pipe:close()
    print(("film %s-%s: %d pictures, a new map for %.0f %%"):format(name, look, count, (Light.updates - made) / count * 100))
end

-- ── Start ────────────────────────────────────────────────────────────────────

local watching
local load = love.load
function love.load(args)
    args = args or {}
    for _, file in ipairs({ "save.txt", "save-before.txt" }) do love.filesystem.remove(file) end
    local first = Scene.load
    Scene.load = function(self, ...) scene = self; return first(self, ...) end
    Screen.update = function() Screen.left, Screen.top, Screen.w, Screen.h = 0, 44, L.W, L.H - 44 - 34 end
    love.audio.setVolume(0)
    load({})
    Light.install()
    print(love.graphics.getRendererInfo())
    local what = args[1] or "watch"
    if what == "shots" then shots(args[2], args[3]); love.event.quit(0)
    elseif what == "film" then film(args[2], args[3], args[4] or "glow"); love.event.quit(0)
    elseif what == "check" then require("check")(L, args[2]); love.event.quit(0)
    elseif what == "bench" then require("bench")(L, args[2]); love.event.quit(0)
    elseif what == "hold" then
        local Measure, fingers, n, ended = require "measure", {}, 0, 0
        Measure.FRAMES, Measure.LONG, Measure.EVERY = 12, 1.5, 0.5
        L.go("45")
        watching = "45"
        love.touch.getTouches = function() return fingers end
        local cancelled = love.touchcancelled
        love.touchcancelled = function(id) ended = ended + 1; cancelled(id) end
        Measure.install()
        local before, update, was = love.filesystem.read("save.txt"), love.update, nil
        local function three() for i = 1, 3 do fingers[i] = i; love.touchpressed(i, 40 * i, 500) end end
        local function none() for id = 1, 3 do table.remove(fingers, 1); if love.touchreleased then love.touchreleased(id, 0, 0) end end end
        local run = coroutine.wrap(function()
            local function pause(t) local e = love.timer.getTime() + t; while love.timer.getTime() < e do coroutine.yield() end end
            for _, look in ipairs({ "glow", "room", "far", "off" }) do
                three(); pause(0.2); none(); pause(0.1)
                print(((Light.on and Light.look or "off") == look and "ok    " or "WRONG ") .. "a tap with three fingers: " .. look)
            end
            print((ended == 8 and "ok    " or "WRONG ") .. "the game lets go of the fingers")
            ended = 0; was = love.draw
            three(); pause(1.3); none()
            print((love.draw ~= was and "ok    " or "WRONG ") .. "holding them opens the screen")
            pause(20)
            love.mousepressed(9, 9, 1, false); print((love.system.getClipboardText():find("Level 45") and "ok    " or "WRONG ") .. "the first tap copies it")
            love.mousepressed(9, 9, 1, false); pause(0.2)
            print((love.draw == was and not Light.on and "ok    " or "WRONG ") .. "the second one leads back into the game, as it was")
            print((love.filesystem.read("save.txt") == before and "ok    " or "WRONG ") .. "the save is the same")
            love.event.quit(0)
        end)
        local pump = love.event.pump
        love.event.pump = function(...) pump(...); run() end      -- goes on whoever has the callbacks
    elseif what == "measure" then
        local Measure = require "measure"
        if args[2] == "quick" then Measure.FRAMES, Measure.LONG, Measure.EVERY = 30, 12, 2 end
        L.go("45")
        watching = "45"
        Measure.open(args[3] and function(page)          -- a folder: the page as a picture, and out
            local text = page.broken or Measure.text(page)
            local f = assert(io.open(args[3] .. "/measure-screen.txt", "w")); f:write(text, "\n"); f:close()
            local n, draw = 0, love.draw
            love.draw = function()
                draw(); n = n + 1
                if n == 3 then love.graphics.captureScreenshot(function(image)
                    local p = assert(io.open(args[3] .. "/measure-screen.png", "wb")); p:write(image:encode("png"):getString()); p:close()
                    love.event.quit(0)
                end) end
            end
        end)
    else watching = args[2] or "45"; L.go(watching); Light.use(args[3] or "near") end
end

function love.update(dt)
    if watching then scene:update(math.min(dt, 1 / 20)) end
end
function love.draw()
    if not watching then return end
    love.graphics.translate(Screen.left, Screen.top)
    scene:draw()
end
function love.keypressed(key)
    local m = ({ ["1"] = "today", ["2"] = "near", ["3"] = "glow", ["4"] = "room", ["5"] = "far" })[key]
    if m then Light.use(m)
    elseif key == "up" then Light.strength = Light.strength * 1.25
    elseif key == "down" then Light.strength = Light.strength / 1.25
    elseif key == "escape" then love.event.quit(0) end
end
function love.errorhandler(message)
    print("LIGHT ERROR " .. tostring(message) .. "\n" .. debug.traceback())
    return function() return 1 end
end

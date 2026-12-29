-- Plays the real game with a finger that follows a script, and takes pictures. Use play.ps1.
-- Needs LÖVE 12, for mounting the repo. The scripts are in scripts.lua.

if love.setDeprecationOutput then love.setDeprecationOutput(false) end
io.stdout:setvbuf("no")
local repo, here = love.filesystem.getWorkingDirectory(), love.filesystem.getSource()
assert(love.filesystem.mountFullPath(repo, "", "read", true))
package.path = repo .. "/?.lua;" .. here .. "/?.lua;" .. package.path
love.window.setMode = function() return true end
love.window.hasFocus = function() return true end

-- $env:TRIAL = 1: with the chapter of game/trial.lua as well. The scripts only know the 50
if not os.getenv("TRIAL") then package.preload["game.trial"] = function() return { install = function() end } end end
assert(loadfile(repo .. "/main.lua"))()
local Screen, Save, Scene = require "game.screen", require "game.save", require "game.scene"
-- $env:PLAY_SCALE = 2: as many pixels for a point as an iPhone SE has. The window is that much larger then
local SCALE = tonumber(os.getenv("PLAY_SCALE") or 1)
if SCALE ~= 1 then
    Screen.update = function() Screen.w, Screen.h, Screen.left, Screen.top = love.graphics.getWidth() / SCALE, love.graphics.getHeight() / SCALE, 0, 0 end
    -- What a small board cuts off is measured in points there
    local Mini, scissor = require "game.miniature", love.graphics.setScissor
    require "game.renderer"
    local paint = Mini.paint
    Mini.paint = function(mini)
        love.graphics.setScissor = function(x, y, w, h) if x then scissor(x, y, w * SCALE, h * SCALE) else scissor() end end
        paint(mini)
        love.graphics.setScissor = scissor
    end
end
local Layout, Levels = require "game.layout", require "game.level_book"

local folder, scene, picture, count
local P = { Save = Save, Levels = Levels, Layout = Layout }

function P.wait(n) for _ = 1, n or 1 do coroutine.yield() end end
function P.view() return scene.view end
P.SCALE = SCALE
function P.scene() return scene end
function P.check(ok, what) print((ok and "ok    " or "WRONG ") .. what) end

-- A picture, after some frames
function P.shot(frames)
    P.wait(frames or 20)
    count = (count or 0) + 1
    picture = ("%03d"):format(count)
    P.wait(2)
    return count
end

-- The finger. Coordinates are the scene's, without notch and margins
function P.down(x, y) love.touchpressed(1, x + Screen.left, y + Screen.top) end
function P.up(x, y) love.touchreleased(1, x + Screen.left, y + Screen.top) end
function P.move(x0, y0, x1, y1, frames)
    for i = 1, frames or 18 do
        local t = i / (frames or 18)
        t = t * t * (3 - 2 * t)
        love.touchmoved(1, x0 + (x1 - x0) * t + Screen.left, y0 + (y1 - y0) * t + Screen.top)
        P.wait()
    end
end
function P.tap(x, y) P.down(x, y); P.wait(3); P.up(x, y); P.wait(6) end

-- Things to tap: a square of the board, a button of the layout ("home", or "rings", 3), a handle
function P.cell(x, y) return scene.cam:cellCentre(x, y) end
function P.button(name, i)
    local r = scene.view.layout[name]
    if i then r = r[i] end
    return r.x + r.w / 2, r.y + r.h / 2
end
function P.press(name, i) P.tap(P.button(name, i)); P.wait(16) end
function P.handle(id)
    for _, h in ipairs(Layout.gripOf(scene.view).handles) do if h.id == id then return h.x, h.y end end
    error("no handle " .. id)
end

-- Drags a new piece from the tray to a square; the piece floats above the finger
function P.place(kind, x, y)
    local x0, y0
    for _, r in ipairs(scene.view.layout.tray) do if r.type == kind then x0, y0 = r.x + r.w / 2, r.y + r.h / 2 end end
    local x1, y1 = P.cell(x, y)
    P.down(x0, y0); P.wait(2); P.move(x0, y0, x1, y1 + 44); P.wait(8); P.up(x1, y1 + 44); P.wait(12)
    P.check((scene.grid:get(x, y) or {}).type == kind, "placed " .. kind)
end
-- Drags a piece off the board
function P.remove(x, y)
    local x0, y0 = P.cell(x, y)
    local y1 = scene.view.layout.dock.y + 62
    P.down(x0, y0); P.wait(2); P.move(x0, y0, x0, y1); P.wait(3); P.up(x0, y1); P.wait(4)
    P.check(not scene.grid:get(x, y), "removed")
end

-- what: "level:<id>" or "mine"
function P.open(what) Save.set("open", what); scene:load(); P.wait(2) end
-- As somebody who knows all the controls
function P.knowsAll()
    Save.set("known", "place,select,mirror,ring,turn,flip,fill,color,arrow_on,arrow_off,across,run,"
        .. "place_MIRROR,place_ORB,place_BOOSTER,place_PRISM,place_SOURCE,place_WALL")
end

local run
local realLoad, realUpdate, realDraw = love.load, love.update, love.draw
function love.load(args)
    local script = require("scripts")[args[1]]
    folder = args[2]
    if not script then
        print("scripts:"); for name in pairs(require "scripts") do print("  " .. name) end
        return love.event.quit(1)
    end
    local load = Scene.load
    Scene.load = function(self, ...) scene = self; return load(self, ...) end
    for _, file in ipairs({ "save.txt", "save-before.txt" }) do love.filesystem.remove(file) end
    realLoad(args)
    run = coroutine.create(function() P.wait(10); script(P); love.event.quit(0) end)
end
function love.update()
    if not run then return end
    realUpdate(1 / 60)
    if coroutine.status(run) ~= "dead" then
        local ok, err = coroutine.resume(run)
        if not ok then print("SCRIPT ERROR " .. tostring(err), debug.traceback(run)); love.event.quit(1) end
    end
end
function love.draw()
    if not scene then return end
    love.graphics.scale(SCALE)
    realDraw()
    if not picture then return end
    local path = folder .. "/" .. picture .. ".png"
    picture = nil
    love.graphics.captureScreenshot(function(image)
        local f = assert(io.open(path, "wb"))
        f:write(image:encode("png"):getString()); f:close()
    end)
end
function love.errorhandler(message)
    print("LÖVE ERROR " .. tostring(message) .. "\n" .. debug.traceback())
    return function() return 1 end
end
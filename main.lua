-- Starts the game and passes everything that happens on to it. There is one scene, scene.lua.

require("game.trial").install()          -- TRIAL: ten levels to try, see there

local Screen = require "game.screen"
local Save   = require "game.save"
local Scene  = require "game.scene"
local Levels = require "game.level_book"
local Shaders = require "game.shaders"

local scene

function love.load(args)
    for _, a in ipairs(args or {}) do if a == "--all" then Levels.allOpen = true end end      -- play.bat, for trying things
    if love.system.getOS() == "iOS" or love.system.getOS() == "Android" then
        love.window.setMode(0, 0, { resizable = true, usedpiscale = true, borderless = true, stencil = false })
    else                               -- a window as large as a phone, if the screen has room for that
        local w, h = love.graphics.getDimensions()
        local _, most = love.window.getDesktopDimensions()
        if h > most - 90 then love.window.setMode(w, math.max(568, most - 90), { resizable = true, usedpiscale = true, stencil = false }) end
    end
    Shaders.compile()
    Screen.update()
    Save.load()
    scene = setmetatable({}, { __index = Scene })
    scene:start()
    require("game.measure").install(scene)          -- MEASURE: for this TestFlight build only, goes with game/measure.lua
end

function love.update(dt)
    scene:update(dt)
    Save.update(dt)
end

function love.draw()
    love.graphics.translate(Screen.left, Screen.top)
    scene:draw()
end

function love.resize()
    Screen.update()
    scene:onResize(Screen.w, Screen.h)
end

-- iOS can suspend the app right after this and may never wake it again
function love.focus(focused)
    if scene then scene:focus(focused) end
end

function love.quit()
    if scene then scene:focus(false) end
end

-- The scene counts from the corner of the part of the screen that is free of notches

function love.touchpressed(id, x, y)  scene:touchpressed(id, x - Screen.left, y - Screen.top) end
function love.touchmoved(id, x, y)    scene:touchmoved(id, x - Screen.left, y - Screen.top) end
function love.touchreleased(id, x, y) scene:touchreleased(id, x - Screen.left, y - Screen.top) end
function love.touchcancelled(id)      scene:touchcancelled(id) end        -- only our own LÖVE sends it

function love.mousepressed(x, y, button, istouch)
    scene:mousepressed(x - Screen.left, y - Screen.top, button, istouch)
end
function love.mousereleased(x, y, button, istouch)
    scene:mousereleased(x - Screen.left, y - Screen.top, button, istouch)
end
function love.mousemoved(x, y, dx, dy, istouch)
    scene:mousemoved(x - Screen.left, y - Screen.top, dx, dy, istouch)
end
function love.wheelmoved(dx, dy) scene:wheelmoved(dx, dy) end

function love.keypressed(key)
    if key == "escape" then scene:back()
    elseif key == "delete" or key == "backspace" then scene:deleteSelected() end
end

-- There is no console on a phone, so a mistake shows on the screen. Everything is saved, and a tap starts the game
-- again. What has gone wrong is counted, so that a board that does it every time can be put aside, see CF:crashed
function love.errorhandler(message)
    local text = tostring(message) .. "\n\n" .. debug.traceback("", 2)
    print(text)
    pcall(Scene.crashed, scene)
    pcall(Save.flush)
    return function()
        love.event.pump()
        for name in love.event.poll() do
            if name == "quit" then return 1 end
            if name == "touchreleased" or name == "mousereleased" or name == "keyreleased" then return "restart" end
        end
        if love.graphics.isActive() then
            love.graphics.reset()
            love.graphics.clear(0.08, 0.02, 0.03)
            local x = love.graphics.getWidth() / 2          -- the way on, as everywhere: a tap goes on
            love.graphics.setLineWidth(2)
            love.graphics.arc("line", "open", x, 130, 42, -math.pi * 0.86, math.pi * 0.86, 64)
            love.graphics.polygon("fill", x - 48, 119, x - 48, 141, x - 26, 130)
            love.graphics.setColor(1, 1, 1, 0.5)
            love.graphics.printf(text, 24, 210, love.graphics.getWidth() - 48)
            love.graphics.present()
        end
        love.timer.sleep(0.05)
    end
end
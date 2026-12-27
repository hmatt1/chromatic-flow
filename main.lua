-- Starts the game and passes everything that happens on to it. There is one scene, scene.lua.

local Screen = require "game.screen"
local Save   = require "game.save"
local Scene  = require "game.scene"
local Levels = require "game.level_book"

local scene

function love.load(args)
    for _, a in ipairs(args or {}) do if a == "--all" then Levels.allOpen = true end end      -- play.bat, for trying things
    if love.system.getOS() == "iOS" or love.system.getOS() == "Android" then
        love.window.setMode(0, 0, { resizable = true, usedpiscale = true, borderless = true, highdpi = love._version_major < 12 or nil })
    end
    love.graphics.setBackgroundColor(0.027, 0.031, 0.051)
    Screen.update()
    Save.load()
    scene = setmetatable({}, { __index = Scene })
    scene:start()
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

-- There is no console on a phone, so a mistake shows on the screen
function love.errorhandler(message)
    local text = tostring(message) .. "\n\n" .. debug.traceback("", 2)
    print(text)
    pcall(Save.flush)
    return function()
        love.event.pump()
        for name in love.event.poll() do if name == "quit" then return 1 end end
        if love.graphics.isActive() then
            love.graphics.reset()
            love.graphics.clear(0.08, 0.02, 0.03)
            love.graphics.printf(text, 24, 80, love.graphics.getWidth() - 48)
            love.graphics.present()
        end
        love.timer.sleep(0.05)
    end
end
-- The part of the screen the game may use: not under a notch, nor under the line at the bottom.
-- All in points, not pixels.

local Screen = { left = 0, top = 0, w = 390, h = 844 }

-- A tall phone has a notch or an island, whether or not it says so. Tall is how long it is for its width: with larger text it has fewer points
local TALL, TOP, BOTTOM = 2, 44, 34

function Screen.update()
    local w, h = love.graphics.getDimensions()
    local x, y, sw, sh = love.window.getSafeArea()
    local right, bottom = w - (x + sw), h - (y + sh)
    if h > w * TALL then y, bottom = math.max(y, TOP), math.max(bottom, BOTTOM) end
    Screen.left, Screen.top = x, y
    Screen.w, Screen.h = w - x - right, h - y - bottom
end

return Screen
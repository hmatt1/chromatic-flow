function love.conf(t)
    t.identity = "chromatic-flow"
    t.window.title = "Chromatic Flow"
    -- The size of a phone, to try it on a computer; on a phone it fills the screen
    t.window.width, t.window.height = 390, 844
    t.window.resizable = true
    t.window.highdpi = true
    t.window.usedpiscale = true
    -- Nothing here needs these, and starting without them is quicker
    t.modules.physics, t.modules.video, t.modules.joystick = false, false, false
end
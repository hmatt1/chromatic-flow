function love.conf(t)
    t.identity = "chromatic-flow"
    t.window.title = "Chromatic Flow"
    -- The size of a phone, to try it on a computer; on a phone it fills the screen
    t.window.width, t.window.height = 390, 844
    t.window.resizable = true
    t.window.usedpiscale = true
    t.highdpi = true
    -- Nothing here needs these. A stencil is as large as the screen, and starting without modules is quicker
    t.window.stencil = false
    t.modules.physics, t.modules.video, t.modules.joystick, t.modules.sensor = false, false, false, false
end
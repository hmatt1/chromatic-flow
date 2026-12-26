function love.conf(t)
    t.identity = "chromatic-flow"
    t.window.title = "Chromatic Flow"
    -- The size of a phone, to try it on a computer; on a phone it fills the screen
    t.window.width, t.window.height = 390, 844
    t.window.resizable = true
    t.window.usedpiscale = true
    t.highdpi = true
    if love._version_major < 12 then t.window.highdpi = true end
    -- Nothing here needs these, and starting without them is quicker
    t.modules.physics, t.modules.video, t.modules.joystick = false, false, false
end
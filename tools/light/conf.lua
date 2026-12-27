function love.conf(t)
    t.identity = "chromatic-flow-light-lab"          -- never the real save
    t.window.title = "light"
    t.window.width, t.window.height = 390, 844
    t.window.borderless, t.window.vsync, t.highdpi = true, 0, false
    t.window.stencil = false
    t.modules.physics, t.modules.video, t.modules.joystick, t.modules.sensor = false, false, false, false
    local wanted = os.getenv and os.getenv("LIGHT_RENDERER")
    if wanted then t.graphics = t.graphics or {}; t.graphics.renderers = { wanted } end
end

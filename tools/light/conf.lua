function love.conf(t)
    t.identity = "chromatic-flow-light-lab"          -- never the real save
    t.window.width, t.window.height = 390, 844
    t.window.borderless, t.window.vsync, t.highdpi, t.window.stencil = true, 0, false, false
    if os.getenv("LIGHT_RENDERER") then t.graphics = t.graphics or {}; t.graphics.renderers = { os.getenv("LIGHT_RENDERER") } end
end

function love.conf(t)
    t.identity = os.getenv("PLAY_NAME") or "chromatic-flow-play"          -- never the real save
    t.window.width = tonumber(os.getenv("PLAY_W") or 390)
    t.window.height = tonumber(os.getenv("PLAY_H") or 844)
    t.window.borderless, t.window.vsync, t.highdpi = true, 0, false
end
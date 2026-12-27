-- Measures finished pictures against the art director's target (m/light.md): lovec tools/light check <folder>
-- All values are code values of 255, brightest channel, above the same picture without any light. 65 points a square,
-- 1 pixel a point, as she measured. In her worktree with $env:MOMENTS = 5 "today" is her study without compute.

return function(L, folder)
    local Light, out = L.Light, {}
    local function say(...) out[#out + 1] = string.format(...); print(out[#out]) end
    local CS, X, Y = 65, -40, 40                        -- where square 1, 1 is
    local function picture(board, method, strength)
        L.board(board, CS, X, Y)
        Light.use(method); Light.strength = strength or 1
        L.view().prefs.calm = true                      -- even beams: away from crests
        L.paint(1)
        local d = love.graphics.readbackTexture(L.canvas(1))
        L.view().prefs.calm = false
        return d
    end
    -- The mean over a few pixels around a place in squares (the middle of square 1, 1 is 0.5, 0.5)
    local function at(d, x, y, along, across)
        local px, py, r, g, b, n = X + x * CS, Y + 44 + y * CS, 0, 0, 0, 0
        for i = -(along or 3), along or 3 do for j = -(across or 0), across or 0 do
            local cr, cg, cb = d:getPixel(math.floor(px + i), math.floor(py + j))
            r, g, b, n = r + cr, g + cg, b + cb, n + 1
        end end
        return r / n * 255, g / n * 255, b / n * 255
    end
    local function above(d, empty, x, y, along, across)
        local r, g, b = at(d, x, y, along, across)
        local r0, g0, b0 = at(empty, x, y, along, across)
        return math.max(r - r0, g - g0, b - b0)
    end

    local cheap = os.getenv("MOMENTS")
    local methods = cheap and { { "today", 1, "her study" } } or
        { { "today", 1, "today" }, { "near", 0.5, "near .5" }, { "near", 1, "near 1" }, { "near", 2, "near 2" }, { "room", 1, "room 1" }, { "glow", 0.6, "glow .6" }, { "glow", 1, "glow 1" }, { "far", 1, "far" } }
    local none = picture("1", "today")

    say("Next to a beam of brightness 1 (2.7 squares from its Light), by distance from its axis")
    say("%-16s   .20    .25    .40    .55    .75   1.00   1.35", "")
    say("%-16s  42     30     14      7     3-4    1-2      0", "target")
    for _, color in ipairs({ "R", "G", "B" }) do
        for _, m in ipairs(methods) do
            local d = picture("1;2,5,SOURCE," .. color .. "E", m[1], m[2])
            local line = {}
            for _, off in ipairs({ 0.20, 0.25, 0.40, 0.55, 0.75, 1.00, 1.35 }) do
                line[#line + 1] = ("%6.1f"):format((above(d, none, 4.2, 4.5 - off, 5) + above(d, none, 4.2, 4.5 + off, 5)) / 2)
            end
            say("%-2s %-13s %s", color, m[3], table.concat(line, " "))
        end
    end

    say("\nAround glass that keeps red light, from its middle, away from the beam. Target 12, 5, 1, 0")
    say("%-16s   .45    .75   1.15   1.40", "")
    for _, m in ipairs(methods) do
        local d = picture("1;2,5,SOURCE,RE;4,5,ORB,none", m[1], m[2])
        local line = {}
        for _, off in ipairs({ 0.45, 0.75, 1.15, 1.40 }) do line[#line + 1] = ("%6.1f"):format(above(d, none, 3.5 + off, 4.5, 1, 2)) end
        say("%-16s %s", m[3], table.concat(line, " "))
    end

    -- What stands one square above a red beam. Its lower edge, against the same piece with no light
    say("\nThe brightest spot on the edge towards a red beam one square away (%s)", "about .6 squares from the beam; target there 22 glass, 15 steel and mirror")
    for _, p in ipairs({ { "a clear Block", "4,4,WALL,glass" }, { "a clear Orb", "4,4,ORB,E" }, { "steel", "4,4,WALL,steel" }, { "a Mirror", "4,4,MIRROR,NW" } }) do
        local alone, line = picture("1;" .. p[2], "today"), {}
        for _, m in ipairs(methods) do
            local d, best = picture("1;2,5,SOURCE,RE;" .. p[2], m[1], m[2]), 0
            for ix = -28, 28 do for iy = 3, 27 do
                best = math.max(best, above(d, alone, 3.5 + ix / CS, 3.5 + iy / CS, 0))
            end end
            line[#line + 1] = ("%s %.0f"):format(m[3], best)
        end
        say("  %-14s %s", p[1], table.concat(line, "   "))
    end

    if not cheap then
        -- What shadows are worth: the same picture with and without them
        say("\nWhat shadows change in a picture at three pixels a point: the largest difference, pixels that differ by more than 2 and by more than 5")
        for _, name in ipairs(L.SCENES) do
            for _, m in ipairs({ { "near", 1 }, { "near", 2 }, { "room", 1 }, { "room", 2 }, { "glow", 1 } }) do
                Light.use("today"); L.go(name)
                Light.use(m[1]); Light.strength, Light.always = m[2], true
                local two = {}
                for i = 1, 2 do
                    Light.shadows = i == 1
                    L.paint(3)
                    two[i] = love.graphics.readbackTexture(L.canvas(3))
                end
                Light.shadows, Light.always = true, false
                local a, b, n = two[1]:getString(), two[2]:getString(), 0
                local most, over2, over5 = 0, 0, 0
                for i = 1, #a - 3, 4 do
                    if a:sub(i, i + 2) ~= b:sub(i, i + 2) then
                        local d = math.max(math.abs(a:byte(i) - b:byte(i)), math.abs(a:byte(i + 1) - b:byte(i + 1)), math.abs(a:byte(i + 2) - b:byte(i + 2)))
                        most = math.max(most, d)
                        if d > 2 then over2 = over2 + 1 end
                        if d > 5 then over5 = over5 + 1 end
                    end
                    n = n + 1
                end
                say("  %-8s %s %g   largest %3d   over 2: %5.2f %%   over 5: %5.2f %%", name, m[1], m[2], most, over2 / n * 100, over5 / n * 100)
            end
        end
    end
    Light.strength = 1
    if folder then
        local f = assert(io.open(folder .. "/" .. (cheap and "check-cheap" or "check") .. ".txt", "w"))
        f:write(table.concat(out, "\n"), "\n"); f:close()
    end
end

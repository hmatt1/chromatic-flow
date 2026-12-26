-- What the finger does. P is described in main.lua.

local S = {}

-- The first minutes of somebody new
function S.start(P)
    P.shot(60); P.shot(130); P.shot(400)
    P.press("hint"); P.shot(5); P.press("hint"); P.shot(5)
    P.place("MIRROR", 4, 6); P.wait(110); P.shot(); P.check(P.view().won ~= nil, "level 1 solved")
    P.press("won", 2); P.place("MIRROR", 4, 2); P.shot(100); P.shot(250); P.tap(P.cell(4, 2)); P.shot()
end

-- What there is around every piece
function S.controls(P)
    P.knowsAll()
    P.open("level:share"); P.place("ORB", 4, 5); P.shot(30); P.tap(P.handle("out_S")); P.shot(30)
    P.open("level:below"); P.place("BOOSTER", 4, 3); P.shot(30)
    local x, y = P.handle("bolt")
    P.down(x, y); P.move(x, y, x, y + 100, 14); P.shot(3); P.up(x, y + 100); P.shot(30)
    P.open("level:yourlight"); P.place("SOURCE", 4, 8); P.tap(P.handle("color_B")); P.shot(30)
    P.open("level:rainbow"); P.place("PRISM", 6, 4); P.shot(30); P.remove(6, 4)
    P.open("mine"); P.place("ORB", 16, 3); P.shot(30); P.place("SOURCE", 3, 18); P.shot(30); P.place("BOOSTER", 8, 9); P.shot(30)
end

-- The controls where they are most in the way: crowded levels, solved and running
function S.crowded(P)
    P.knowsAll()
    for _, at in ipairs({ { "common", 3, 4 }, { "orange", 4, 5 }, { "takeout", 4, 4 }, { "strongred", 5, 5 },
        { "round", 6, 3 }, { "five", 4, 3 }, { "onebeam", 3, 4 }, { "yours", 6, 4 } }) do
        P.open("level:" .. at[1])
        local s, level = P.scene(), P.Levels.get(at[1])
        P.Levels.solve(level, s.grid); s:_edited(); P.wait(100)
        s.view.won, s.goals.solved = nil, true
        -- The piece of the solution with the most around it
        local best, most
        for _, p in ipairs(P.Levels.read(level).solution) do
            local n = 0
            for key in pairs(s.grid.cells) do
                local x, y = key:match("(%d+),(%d+)")
                if math.abs(x - p.x) <= 2 and math.abs(y - p.y) <= 2 then n = n + 1 end
            end
            if p.type ~= "MIRROR" and p.type ~= "WALL" and n > (most or 0) then best, most = p, n end
        end
        s:_select(best.x, best.y); P.shot(25)
    end
end

-- Home, the settings, and asking before a reset
function S.menus(P)
    P.knowsAll()
    local solved = {}
    for i = 1, 14 do if i ~= 9 then solved[#solved + 1] = P.Levels.LIST[i].id end end
    P.Save.set("solved", table.concat(solved, ","))
    P.open("level:twice"); P.shot(60); P.tap(P.button("home")); P.shot(1); P.shot(30)
    P.press("levels", 31); P.shot(2); P.press("tabs", 2); P.shot(); P.press("gear"); P.shot(); P.press("helpTabs", 2); P.shot()
    P.press("back"); P.press("boards", 7); P.shot(40); P.press("home"); P.press("boards", 1)
    P.place("ORB", 8, 9); P.press("reset"); P.shot(); P.press("confirm", 2)
    P.check(next(P.scene().grid.cells) == nil, "cleared")
end

-- The two levels that remember
function S.memory(P)
    P.knowsAll()
    P.open("level:memory"); P.shot(200)
    P.place("WALL", 2, 4); P.shot(360); P.remove(2, 4); P.shot(100)
    P.place("WALL", 5, 4); P.shot(400); P.remove(5, 4); P.shot(150); P.check(P.view().won ~= nil, "41 solved")
    P.open("level:wake"); P.shot(200); P.place("WALL", 2, 5); P.shot(500); P.remove(2, 5); P.shot(840)
    P.check(P.view().won ~= nil, "49 solved")
end

-- What happens when a mirror is flipped, frame by frame
function S.flip(P)
    P.knowsAll()
    P.open("level:turns"); P.place("MIRROR", 4, 2); P.wait(60)
    P.down(P.cell(4, 2)); P.wait(2); P.up(P.cell(4, 2))
    for _ = 1, 9 do P.shot(1) end
end

-- Levels with spare Mirrors: as they come, and solved in another way than ours
function S.own(P)
    P.knowsAll()
    for _, at in ipairs({ { "wall", { 2, 6, "/" }, { 2, 2, "/" }, { 5, 2, "\\" }, { 5, 3, "\\" }, { 6, 3, "\\" } },
        { "corner", { 1, 4, "\\" }, { 4, 4, "/" }, { 3, 6, "/" }, { 4, 1, "\\" }, { 3, 9, "/" } },
        { "mix", { 3, 4, "/" }, { 4, 4, "/" }, { 3, 5 } } }) do
        P.open("level:" .. at[1]); P.shot(40)
        for i = 2, #at do
            local p = at[i]
            P.scene():_place(p[1], p[2], p[3] and "MIRROR" or "ORB", p[3] and { orient = p[3] == "/" and "NW" or "NE" } or { outputs = { "E" } })
        end
        P.scene().view.selected = nil; P.wait(130); P.shot()
        P.check(P.view().won ~= nil, at[1] .. " solved another way")
    end
end

return S
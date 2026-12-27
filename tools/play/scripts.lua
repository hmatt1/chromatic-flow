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
    P.open("level:below"); P.place("BOOSTER", 4, 1); P.shot(30)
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

-- Levels with spare pieces: as they come, and solved in another way than ours. S.own1 to S.own5: by chapter
local function own(chapter)
    return function(P)
        P.knowsAll()
        local ways = require "spec.own_ways"
        for i, level in ipairs(P.Levels.LIST) do
            if ways[level.id] and P.Levels.chapterOf(i) == chapter then
                P.open("level:" .. level.id); P.shot(40)
                for _, p in ipairs(P.Levels.pieces(ways[level.id])) do P.scene():_place(p.x, p.y, p.type, p.config) end
                P.scene().view.selected = nil
                for _ = 1, 80 do if not P.view().won then P.wait(30) end end
                P.shot()
                P.check(P.view().won ~= nil, level.id .. " solved another way")
            end
        end
    end
end
for chapter = 1, 5 do S["own" .. chapter] = own(chapter) end

-- Beams that meet head-on, twisting and in the straight lanes they had before
function S.twist(P)
    P.knowsAll()
    local Renderer, Board = require "game.renderer", require "game.board"
    local s, TWIST = P.scene(), Renderer.TWIST
    local function show(board, x, y, cs, shapes)
        P.open("mine")
        for key in pairs(s.grid.cells) do s.grid.cells[key] = nil end
        Board.decode(board, s.grid); s:_edited()
        s.view.selected, s.view.prefs.shapes = nil, shapes
        if cs then
            local play = s.cam.play
            s.cam.cs, s.cam.x, s.cam.y = cs, play.x + play.w / 2 - (x - 0.5) * cs, play.y + play.h / 2 - (y - 0.5) * cs
        else s.cam:fit() end
        Renderer.TWIST = false; P.shot(20)
        Renderer.TWIST = TWIST; P.shot(20)
    end
    -- Two strong; a weak one, from an Orb with three ways out; one with little left after
    -- another Orb; 1 and 2 cells; magenta against yellow, with a third beam across
    local rows = "1;5,3,SOURCE,RE;12,3,SOURCE,GW;"
        .. "5,5,SOURCE,RE;12,5,ORB,NSW;13,5,SOURCE,BW;"
        .. "5,8,SOURCE,GE;12,8,ORB,NSW;13,8,ORB,NSW;14,8,SOURCE,RW;"
        .. "5,11,SOURCE,RE;7,11,SOURCE,BW;9,11,SOURCE,GE;12,11,SOURCE,RW;"
        .. "4,14,SOURCE,RE;5,14,ORB,E;5,15,SOURCE,BN;12,14,ORB,W;13,14,SOURCE,RW;12,13,SOURCE,GS;8,16,SOURCE,GN"
    local mirrors = "1;5,4,SOURCE,RE;11,4,MIRROR,NE;11,12,MIRROR,NW;5,12,SOURCE,BE;5,8,SOURCE,GE;8,1,SOURCE,RS;8,16,SOURCE,GN"
    show(rows, 8.5, 6, 42); show(rows, 8.5, 12, 42); show(rows, 8.5, 6, 42, true)
    show(mirrors, 8.5, 8, 42); show(rows)
    s.view.prefs.shapes = false
end

-- What answers the hand and the light, frame by frame. $env:FEEL = "0", "0.55" or "calm" for a
-- comparison; $env:FEEL_PART = "hold" and so on for only one of them
local feel = {}
function S.feel(P)
    local how, part = os.getenv("FEEL") or "1", os.getenv("FEEL_PART")
    love.math.setRandomSeed(1)          -- the same sparks every time
    P.knowsAll()
    P.Save.set("effects", tonumber(how) or 1); P.Save.set("reduce_motion", how == "calm" and 1 or 0)
    for _, f in ipairs(feel) do
        if not part or part == f[1] then
            P.Save.set("board_level_turns", ""); P.Save.set("board", "")       -- as nobody has touched it
            f[2](P)
        end
    end
end
-- n pictures, one for every frame of the game: a picture takes three, so time goes slower meanwhile
local function show(P, n)
    local s = P.scene()
    local update = s.update
    s.update = function(self, dt) update(self, dt / 3) end
    P.wait(2)
    for _ = 1, n do P.shot(1) end
    s.update = update
end

-- A square closes in on the piece
feel[#feel + 1] = { "hold", function(P)
    P.open("level:turns"); P.place("MIRROR", 4, 2)
    local x0, y0 = P.cell(4, 2)
    local x1, y1 = P.cell(3, 4)
    P.down(x0, y0); P.wait(2); P.move(x0, y0, x1, y1 + 44); P.wait(10)
    local x2 = P.cell(2, 4)
    P.scene():touchmoved(1, x2, y1 + 44); show(P, 6); P.wait(10); P.up(x2, y1 + 44)
end }

-- A piece let go over the dock
feel[#feel + 1] = { "gone", function(P)
    P.open("level:turns"); P.place("MIRROR", 4, 2)
    local x, y0 = P.cell(4, 2)
    local y1 = P.view().layout.dock.y + 80
    P.down(x, y0); P.wait(2); P.move(x, y0, x, y1); P.wait(12); P.shot(1)
    P.up(x, y1); show(P, 8)
end }

-- A ring accepts light, and then the level is solved
feel[#feel + 1] = { "ring", function(P)
    P.open("level:turns"); P.place("MIRROR", 4, 2); P.place("MIRROR", 4, 6); P.tap(P.cell(4, 6)); P.wait(60)
    local s = P.scene()
    s:_rotate(4, 2); show(P, 24)
    s:_rotate(4, 6); P.wait(30); s:_rotate(4, 6)
    for _ = 1, 200 do if P.view().won then break end P.wait() end
    P.check(P.view().won ~= nil, "solved"); show(P, 30)
end }

-- Light lands on the back of a source, on its sides, and a mix on one near its own color
feel[#feel + 1] = { "source", function(P)
    P.open("mine")
    local s = P.scene()
    local function put(x, y, kind, config) s:_place(x, y, kind, config) end
    for i, c in ipairs({ { "B", "R", "E" }, { "G", "B", "N" }, { "R", "G", "S" }, { "G", "G", "E" } }) do
        local y = 5 + i * 2
        put(4, y, "SOURCE", { color = c[1], dir = "E" }); put(6, y, "WALL", {}); put(8, y, "SOURCE", { color = c[2], dir = c[3] })
    end
    s.grid:place(5, 11, { type = "ORB", config = { outputs = { "E" } } }); put(5, 12, "SOURCE", { color = "B", dir = "N" })
    s.view.selected = nil
    local x, y = P.cell(7, 10)
    s.cam:zoomAt(x, y, 60, 0.01); P.wait(60)
    for i = 7, 13, 2 do s.grid:remove(6, i) end
    s:_edited(); show(P, 16); P.wait(40); P.shot(1)
end }

-- A new mix in an Orb, and a new rainbow in a Prism
feel[#feel + 1] = { "orb", function(P)
    P.open("level:mix"); P.wait(60)
    P.scene():_place(4, 5, "ORB", { outputs = { "E" } }); show(P, 13)
end }
feel[#feel + 1] = { "prism", function(P)
    P.open("level:rainbow"); P.wait(60)
    P.scene():_place(6, 4, "PRISM", { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" }); show(P, 13)
end }

-- The last level of a chapter is solved: its ten rings
feel[#feel + 1] = { "chapter", function(P)
    local solved = {}
    for i = 1, 10 do if i ~= 2 then solved[#solved + 1] = P.Levels.LIST[i].id end end
    P.Save.set("solved", table.concat(solved, ","))
    P.open("level:turns"); P.place("MIRROR", 4, 2); P.tap(P.cell(4, 2)); P.place("MIRROR", 4, 6)
    for _ = 1, 200 do if P.view().won then break end P.wait() end
    P.check(P.view().won and P.view().won.chapter == 1, "chapter finished")
    P.wait(35); show(P, 26)
end }

-- The same on crowded boards: the last piece of the solution goes in, comes out and goes back
for _, id in ipairs({ "takeout", "yours" }) do
    feel[#feel + 1] = { id, function(P)
        P.open("level:" .. id)
        local s, level = P.scene(), P.Levels.get(id)
        P.Levels.solve(level, s.grid)
        local first
        for _, p in ipairs(P.Levels.read(level).solution) do if p.type == "ORB" or p.type == "PRISM" then first = p; break end end
        s.grid:remove(first.x, first.y); s:_edited(); P.wait(60)
        s:_place(first.x, first.y, first.type, first.config); show(P, 6)
        P.wait(id == "takeout" and 72 or 900); show(P, 6)
        P.remove(first.x, first.y); P.shot(1)
    end }
end

-- The icon of the app, drawn by the game itself: a Prism takes white apart. It is tools/ios/icon.png: PLAY_W and PLAY_H are 1024
function S.icon(P)
    local Renderer, Style, Board = require "game.renderer", require "game.style", require "game.board"
    P.open("mine")
    local s = P.scene()
    Board.decode("1;2,6,SOURCE,RE;3,5,SOURCE,GS;3,7,SOURCE,BN;3,6,ORB,E;6,6,PRISM,WNES", s.grid)
    s:_edited()
    s.draw = function()
        local g, view = love.graphics, s.view
        local w, cam = g.getWidth(), view.cam
        g.push("all"); g.origin(); g.setLineStyle("smooth")
        Style.color(Style.bg); g.rectangle("fill", 0, 0, w, w)
        view.cam = setmetatable({ cs = w * 0.62 }, { __index = cam })
        view.cam.x, view.cam.y = w * 0.47 - 5.5 * view.cam.cs, w * 0.5 - 5.5 * view.cam.cs
        Style.beginFrame()
        Renderer.drawBeams(view); Renderer.drawPieces(view)
        view.cam = cam
        g.pop()
    end
    P.wait(60); P.shot(47)
end

return S

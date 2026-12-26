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
                for _ = 1, 40 do if not P.view().won then P.wait(30) end end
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

return S
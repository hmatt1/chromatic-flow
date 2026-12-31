-- The player's own board has to be earned, and so do the pieces on it: it has those that were in a level the
-- player has solved. All of that follows from the solved levels. Only what the title has unveiled already is
-- saved, so that it happens once.

local Layout = require "game.layout"
local Levels = require "game.level_book"

local Sandbox = {}

Sandbox.FROM = "share"                   -- the level that opens it. Whoever leaves that one out gets it with any later one

-- Squares around the middle of it on every side, see grid.lua: so it is 32 across and 36 down
Sandbox.ROOM = 8

function Sandbox.isOpen(solved)
    if Levels.allOpen then return true end
    for n = Levels.number(Levels.get(Sandbox.FROM)), #Levels.LIST do
        if solved[Levels.LIST[n].id] then return true end
    end
    -- Levels that are gone count as well, but for those of the first chapter: what has been earned stays
    for chapter = 2, #Levels.CHAPTERS do
        if Levels.goneIn(chapter, solved) > 0 then return true end
    end
    -- Up to build 228 it came with Mix, which was in the second chapter then. Who has been there has also solved levels of the first that are gone
    if solved.mix and Levels.goneIn(1, solved) > 0 or solved.shared or solved.either then return true end          -- and these two were behind it in 229
    return false
end

-- What there was to meet in levels that are gone, besides Mirrors and Lights. With ~ it was only on the board
local MET = { wall = "~WALL", tangle = "~WALL", either = "~WALL", keepout = "~ORB WALL", firstcome = "ORB", white = "ORB", twice = "ORB", middle = "ORB",
    pair = "~ORB PRISM", orange = "SOURCE ORB PRISM", takeout = "ORB PRISM ~WALL", recipe = "ORB PRISM", order = "~ORB PRISM ~WALL", nogreen = "ORB PRISM", yourlight = "SOURCE ~ORB PRISM",
    twocolors = "~ORB BOOSTER", sum = "ORB BOOSTER", g_white = "~BOOSTER", below = "BOOSTER", letblue = "ORB ~BOOSTER", g_three = "ORB BOOSTER", five = "~ORB BOOSTER", yours = "ORB BOOSTER" }

-- The pieces the player has met in a level that is solved, as a set. mine in it: those they have had in their own hand. And what they have seen a
-- board do: beats, with a ring that wants that, and remembers, which is what the chapter Memory is about
local MEMORY = 4
function Sandbox.known(solved)
    local known, mine = {}, {}
    known.mine = mine
    for n, level in ipairs(Levels.LIST) do
        if solved[level.id] or Levels.allOpen then
            local l = Levels.read(level)
            for _, p in pairs(l.fixed) do known[p.type] = true end
            for kind in pairs(l.give) do known[kind], mine[kind] = true, true end
            if Levels.flashes(level) then known.beats = true end
            if Levels.chapterOf(n) == MEMORY then known.remembers = true end
        end
    end
    for id, kinds in pairs(MET) do if solved[id] then for seen, kind in kinds:gmatch("(~?)(%S+)") do known[kind] = true; if seen == "" then mine[kind] = true end end end end
    return known
end

-- And in the order of the tray
function Sandbox.pieces(solved)
    if Levels.allOpen or not Sandbox.isOpen(solved) then return Layout.TRAY_TYPES end       -- nobody gets there before
    local known, out = Sandbox.known(solved), {}
    for _, kind in ipairs(Layout.TRAY_TYPES) do if known[kind] then out[#out + 1] = kind end end
    return out
end

-- What the title has to unveil, or nil: { pieces, whole, t }. shown: a set of the pieces it has unveiled before.
-- whole: the board itself is new, and all of its pieces with it. t: how far on it is, see unveil.lua
function Sandbox.news(solved, shown)
    if Levels.allOpen or not Sandbox.isOpen(solved) then return nil end
    local new = {}
    for _, kind in ipairs(Sandbox.pieces(solved)) do if not shown[kind] then new[#new + 1] = kind end end
    return #new > 0 and { pieces = new, whole = next(shown) == nil, t = 0 } or nil
end

return Sandbox

-- The player's own board has to be earned, and so do the pieces on it: it has those that were in a level the
-- player has solved. All of that follows from the solved levels. Only what the title has unveiled already is
-- saved, so that it happens once.

local Layout = require "game.layout"
local Levels = require "game.level_book"

local Sandbox = {}

Sandbox.FROM = "mix"                     -- the level that opens it. Whoever leaves that one out gets it with any later one

-- Squares around the middle of it on every side, see grid.lua: so it is 32 across and 36 down
Sandbox.ROOM = 8

function Sandbox.isOpen(solved)
    if Levels.allOpen then return true end
    for n = Levels.number(Levels.get(Sandbox.FROM)), #Levels.LIST do
        if solved[Levels.LIST[n].id] then return true end
    end
    -- Levels that are gone count as well: what has been earned stays
    for chapter = Levels.chapterOf(Levels.number(Levels.get(Sandbox.FROM))), #Levels.CHAPTERS do
        if Levels.goneIn(chapter, solved) > 0 then return true end
    end
    return false
end

-- The pieces the player knows, in the order of the tray
function Sandbox.pieces(solved)
    if Levels.allOpen or not Sandbox.isOpen(solved) then return Layout.TRAY_TYPES end       -- nobody gets there before
    local known, out = {}, {}
    for _, level in ipairs(Levels.LIST) do
        if solved[level.id] then
            local l = Levels.read(level)
            for _, p in pairs(l.fixed) do known[p.type] = true end
            for kind in pairs(l.give) do known[kind] = true end
        end
    end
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

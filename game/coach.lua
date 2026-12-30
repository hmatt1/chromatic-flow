-- Helps players find the controls, in any level and any order. It shows how to do something,
-- never what to do: which button there is, not which way to set it.
--
-- Players come first: only if they hesitate does a hand come and show it, see ui.lua and
-- snippets.lua. A lesson is over for good once the player
-- has done the thing, but for the first levels: see STUCK in ui.lua. What they have done is in view.known, a set the scene saves. A lesson
-- only comes up in a level whose solution needs that control.

local Objects = require "game.objects"
local Levels  = require "game.level_book"

local Coach = {}

local ORDER = { "MIRROR", "ORB", "WALL", "PRISM", "SOURCE", "BOOSTER" }

-- turn stands for the round arrows next to the piece
local TURN, BOLT = { turn = true }, { bolt = true }
local COLORS = { color_R = true, color_G = true, color_B = true }

-- The handles of an orb's sides that have an arrow, or that don't
local function sides(config, arrows)
    local out = { out_N = not arrows, out_E = not arrows, out_S = not arrows, out_W = not arrows }
    for _, f in ipairs(config.outputs) do out["out_" .. f] = arrows end
    return out
end

-- What there is to learn about each piece: its name in view.known, the buttons
-- (without buttons it is about the piece itself)
local turning = { "turn", TURN }
local CONTROLS = {
    MIRROR  = { { "mirror" } },
    ORB     = {
        { "arrow_on", function(c) return sides(c, false) end },
        { "arrow_off", function(c) return sides(c, true) end },
    },
    PRISM   = { turning },
    SOURCE  = { { "color", COLORS }, turning },
    BOOSTER = { { "flip", BOLT }, turning },
}

-- Which controls the solution of a level takes, starting from pieces as they come out of the
-- tray: "/", arrows up and right, a prism and a booster facing left, a red source facing right.
-- By piece, since turning is one lesson for all of them.
local needs = {}
local function needed(level)
    local out = needs[level]
    if out then return out end
    out = { MIRROR = {}, ORB = {}, WALL = {}, PRISM = {}, SOURCE = {}, BOOSTER = {} }
    needs[level] = out
    for _, p in ipairs(Levels.read(level).solution) do
        local c, n = p.config, out[p.type]
        if p.type == "MIRROR" then n.mirror = n.mirror or c.orient ~= "NW"
        elseif p.type == "PRISM" then n.turn = n.turn or c.inputFace ~= "W"
        elseif p.type == "SOURCE" then
            n.color = n.color or c.color ~= "R"
            n.turn = n.turn or c.dir ~= "E"
        elseif p.type == "BOOSTER" then
            n.flip = n.flip or c.feedFace ~= Objects.Dir.rotateRight(c.passFace)
            n.turn = n.turn or c.passFace ~= "W"
        elseif p.type == "ORB" then
            local on = sides(c, true)
            n.arrow_off = n.arrow_off or not (on.out_N and on.out_E)
            n.arrow_on = n.arrow_on or on.out_S or on.out_W
        end
    end
    return out
end

-- Where a control is what the level is about, there is more time to find it out
local IDEA = { sides = { mirror = true }, share = { arrow_on = true, arrow_off = true }, yourlight = { color = true }, below = { flip = true } }

-- The cells of the pieces the player has put on the board, of one type or all
local function placed(view, kind)
    local fixed, cells, any = view.level.fixed, {}, nil
    for key, cell in pairs(view.grid.cells) do
        if not fixed[key] and (not kind or cell.type == kind) then cells[key], any = true, cell end
    end
    return any and cells, any
end

local function intensity(b) return b and b.r + b.g + b.b or 0 end

-- A beam goes through a booster of the player's, but nothing feeds it
local function unfed(view, key, cell)
    local g = cell.glass
    if g and g.r + g.g + g.b > 0.1 then return false end
    local x, y = key:match("^(-?%d+),(-?%d+)$")
    local from = cell.config.passFace
    local dx, dy = Objects.Dir.toVector(from)
    return intensity(view.beams[(x + dx) .. "," .. (y + dy) .. "," .. Objects.Dir.opposite(from)]) > 0.05
end

-- What to teach now, or nil: { key, buttons = set of ids, cells = set of "x,y", hand, first, idea }. hand: may a hand show it? If not,
-- the player knows how, and what comes after it waits. first: nothing was ever placed, so the hand comes sooner. idea: it is what the
-- level is about, so it comes later
-- known: what the player can do, if not all they have ever done
function Coach.next(view, known)
    local l, goals = view.level, view.goals
    known = known or view.known
    if not l or not known or not goals or view.won or view.drag or view.turn or view.adjust or view.screen or view.modal or view.armed then return nil end
    local def, left = l.def, l.left

    local sel = view.selected
    local selKey = sel and sel.x .. "," .. sel.y
    local selCell = selKey and not l.fixed[selKey] and view.grid.cells[selKey] or nil
    local takes = needed(def)
    for _, kind in ipairs(ORDER) do
        local n = left[kind]
        if n then
            local cells = placed(view, kind)
            if not cells then
                if n > 0 and not known["place_" .. kind] then
                    return { key = "place_" .. kind, hand = not known.place, first = not known.place,
                        buttons = { ["tray_" .. kind] = true } }
                end
            else
                for _, control in ipairs(CONTROLS[kind] or {}) do
                    if takes[kind][control[1]] and not known[control[1]] then
                        if kind == "MIRROR" then              -- a tap flips it, whatever is selected
                            return { key = "mirror", hand = true, idea = IDEA[def.id] and IDEA[def.id].mirror, cells = cells }
                        end
                        if selCell and selCell.type == kind then
                            local buttons = control[2]
                            if type(buttons) == "function" then buttons = buttons(selCell.config) end
                            return { key = control[1], hand = true, idea = IDEA[def.id] and IDEA[def.id][control[1]], buttons = buttons, cells = not buttons and { [selKey] = true } or nil }
                        elseif not sel then
                            return { key = "select_" .. kind, cells = cells,
                                hand = not known.select }
                        end
                    end
                end
            end
        end
    end

    if not known.fill then
        for key, cell in pairs(view.grid.cells) do
            if cell.type == "BOOSTER" and not l.fixed[key] and unfed(view, key, cell) then
                return { key = "fill", hand = true, cells = { [key] = true } }
            end
        end
    end
end

return Coach
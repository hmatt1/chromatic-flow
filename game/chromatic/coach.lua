-- Helps players find the controls, in any level and any order. It shows how to do something,
-- never what to do: which button there is, not which way to set it.
--
-- It points first and speaks later: ui.lua outlines the button or piece after a moment, and
-- only if nothing happens do the few words come up. A lesson is over for good once the player
-- has done the thing. What they have done is in view.known, a set the scene saves. A lesson
-- only comes up in a level whose solution needs that control.

local Objects = require "game.chromatic.objects"
local Levels  = require "game.chromatic.level_book"
local Goals   = require "game.chromatic.goals"

local Coach = {}

local ORDER = { "MIRROR", "ORB", "WALL", "PRISM", "SOURCE", "BOOSTER" }

-- turn stands for the round arrows next to the piece
local TURN, FLIP = { turn = true }, { flip = true }
local COLORS = { color_R = true, color_G = true, color_B = true }

-- The buttons of an orb's sides that have an arrow, or that don't
local function sides(config, arrows)
    local out = { out_N = not arrows, out_E = not arrows, out_S = not arrows, out_W = not arrows }
    for _, f in ipairs(config.outputs) do out["out_" .. f] = arrows end
    return out
end

-- What there is to learn about each piece: its name in view.known, the words, the buttons
local turning = { "turn", "Tap or drag to turn.", TURN }
local CONTROLS = {
    MIRROR  = { turning },
    ORB     = {
        { "arrow_off", "Tap an arrow to make it flat.", function(c) return sides(c, true) end },
        { "arrow_on", "Tap a flat side to add an arrow.", function(c) return sides(c, false) end },
    },
    PRISM   = { turning },
    SOURCE  = { { "color", "Choose a color.", COLORS }, turning },
    BOOSTER = { { "flip", "Flip moves the bolt to the other side.", FLIP }, turning },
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
    if level.start then return out end          -- pieces that are there already are set right
    for _, p in ipairs(Levels.read(level).solution) do
        local c, n = p.config, out[p.type]
        if p.type == "MIRROR" then n.turn = n.turn or c.orient ~= "NW"
        elseif p.type == "PRISM" then n.turn = n.turn or c.inputFace ~= "W"
        elseif p.type == "SOURCE" then
            n.color = n.color or c.color ~= "R"
            n.turn = n.turn or c.dir ~= "E"
        elseif p.type == "BOOSTER" then
            n.flip = n.flip or c.feedFace ~= Objects.Dir.rotateRight(c.passFace)
            n.turn = n.turn or c.passFace ~= "W"
        elseif p.type == "ORB" then
            -- Two arrows next to each other can be had by turning it
            local count = #c.outputs
            local across = count == 2 and Objects.Dir.opposite(c.outputs[1]) == c.outputs[2]
            n.arrow_off = n.arrow_off or count == 1 or across
            n.arrow_on = n.arrow_on or count == 3 or across
        end
    end
    return out
end

-- The cells of the pieces the player has put on the board, of one type or all
local function placed(view, kind)
    local fixed, cells, any = view.level.fixed, {}, nil
    for key, cell in pairs(view.grid.cells) do
        if not fixed[key] and (not kind or cell.type == kind) then cells[key], any = true, cell end
    end
    return any and cells, any
end

-- Has the machine done what the piece that must come off again was put there for?
function Coach.changed(view)
    local goals = view.goals
    for _, ring in ipairs(view.grid.holes) do
        if ring.flashes then
            if goals:count(ring) == 0 then return false end
        elseif not goals.on[ring] then return false end
    end
    return true
end

local function intensity(b) return b and b.r + b.g + b.b or 0 end

-- A beam goes through a booster of the player's, but nothing feeds it
local function unfed(view, key, cell)
    local g = cell.glass
    if g and g.r + g.g + g.b > 0.1 then return false end
    local x, y = key:match("^(%d+),(%d+)$")
    local from = cell.config.passFace
    local dx, dy = Objects.Dir.toVector(from)
    return intensity(view.beams[(x + dx) .. "," .. (y + dy) .. "," .. Objects.Dir.opposite(from)]) > 0.05
end

-- What to teach now: { key, text, buttons = set of ids, cells = set of "x,y", now = don't wait
-- before pointing }, or nil. text may be nil, if pointing says enough.
function Coach.next(view)
    local l, known, goals = view.level, view.known, view.goals
    if not l or not known or not goals or view.won or view.drag or view.turn or view.screen or view.confirm or view.armed then return nil end
    local def, left = l.def, l.left

    if def.tidy then
        local cells = placed(view)
        if cells and Coach.changed(view) then
            local buttons = { delete = true }           -- in the edit menu; else its place in the tray
            for key in pairs(cells) do buttons["tray_" .. view.grid.cells[key].type] = true end
            return { key = "back", text = "Drag it back to the tray.", cells = cells, buttons = buttons, now = true }
        end
    end
    if def.start and not known.move_start then
        local cells = placed(view)
        if cells then return { key = "move", text = "You can move these.", cells = cells } end
    end

    local sel = view.selected
    local selKey = sel and sel.x .. "," .. sel.y
    local selCell = selKey and not l.fixed[selKey] and view.grid.cells[selKey] or nil
    local takes = needed(def)
    for _, kind in ipairs(ORDER) do
        local n = left[kind]
        if n then
            local cells = placed(view, kind)
            if not cells then
                if n > 0 and not known["place_" .. kind] and not sel then
                    return { key = "place_" .. kind, text = not known.place and "Drag a piece onto the board." or nil,
                        buttons = { ["tray_" .. kind] = true } }
                end
            else
                for _, control in ipairs(CONTROLS[kind] or {}) do
                    if takes[kind][control[1]] and not known[control[1]] then
                        if selCell and selCell.type == kind then
                            local buttons = control[3]
                            if type(buttons) == "function" then buttons = buttons(selCell.config) end
                            return { key = control[1], text = control[2], buttons = buttons }
                        elseif not sel then
                            return { key = "select_" .. kind, cells = cells,
                                text = not known.select and "Tap a piece to see its controls." or nil }
                        end
                    end
                end
            end
        end
    end

    -- The tray is behind the buttons of the selected piece
    if sel and not known.tray then
        for _, n in pairs(left) do
            if n > 0 then return { key = "tray", text = "Tap an empty square to go back." } end
        end
    end
    if not known.fill and not sel then
        for key, cell in pairs(view.grid.cells) do
            if cell.type == "BOOSTER" and not l.fixed[key] and unfed(view, key, cell) then
                return { key = "fill", text = "The bolt fills the glass.", cells = { [key] = true } }
            end
        end
    end
    if not known.ring and not sel then
        for _, ring in ipairs(view.grid.holes) do
            local state = Goals.state(ring, view.beams)
            if state == "wrong_color" or state == "wrong_side" then
                return { key = "ring", text = "Tap a ring to look closer.", cells = { [ring.x .. "," .. ring.y] = true } }
            end
        end
    end
end

return Coach
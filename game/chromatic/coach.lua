-- Shows players a control at the moment they need it, in any level and any order: what to do
-- next in a few words, and which button or piece to point at.
--
-- A lesson is over once the player has done the thing, not once they have read about it.
-- What they have done is kept in view.known, a set the scene saves. A lesson only comes up in
-- a level whose solution needs that control. It says how to use it, never what to set.

local Objects = require "game.chromatic.objects"
local Levels  = require "game.chromatic.level_book"

local Coach = {}

local ORDER = { "MIRROR", "ORB", "WALL", "PRISM", "SOURCE", "BOOSTER" }

local FIRST = {
    MIRROR  = "Drag the Mirror into the beam",
    ORB     = "Drag the Orb into the beam",
    WALL    = "Drag the Block into a beam",
    PRISM   = "Drag the Prism into the beam",
    SOURCE  = "Drag a Light onto the board",
    BOOSTER = "Drag the Boost into the beam",
}
local LOOK = {
    MIRROR  = "Tap your Mirror to select it",
    ORB     = "Tap your Orb to see its buttons",
    PRISM   = "Tap your Prism to see its buttons",
    SOURCE  = "Tap your Light to see its buttons",
    BOOSTER = "Tap your Boost to see its buttons",
}

-- turn stands for the round arrows next to the piece
local ROTATE, FLIP = { turn = true }, { flip = true }
local TURN = "Tap or drag a round arrow to turn it"
local COLORS = { color_R = true, color_G = true, color_B = true }

-- The buttons of an orb's sides that have an arrow, or that don't
local function sides(config, arrows)
    local out = { out_N = not arrows, out_E = not arrows, out_S = not arrows, out_W = not arrows }
    for _, f in ipairs(config.outputs) do out["out_" .. f] = arrows end
    return out
end

-- What there is to learn about each piece, in order: what it is called in view.known, what to
-- say, and the buttons to point at
local CONTROLS = {
    MIRROR  = { { "turn_MIRROR", TURN, ROTATE } },
    ORB     = {
        { "arrow_off", "Tap an arrow below to make it flat", function(c) return sides(c, true) end },
        { "arrow_on", "Tap a flat side below to add an arrow", function(c) return sides(c, false) end },
    },
    PRISM   = { { "turn_PRISM", TURN, ROTATE } },
    SOURCE  = {
        { "color", "Tap a color below to change the Light", COLORS },
        { "turn_SOURCE", TURN, ROTATE },
    },
    BOOSTER = {
        { "flip", "Tap Flip to move the bolt across", FLIP },
        { "turn_BOOSTER", TURN, ROTATE },
    },
}

-- Which controls the solution of a level takes, starting from pieces as they come out of the
-- tray: "/", arrows up and right, a prism and a booster facing left, a red light facing right
local needs = {}
local function needed(level)
    local out = needs[level]
    if out then return out end
    out = {}
    needs[level] = out
    if level.start then return out end          -- pieces that are there already are set right
    for _, p in ipairs(Levels.read(level).solution) do
        local c = p.config
        if p.type == "MIRROR" then out.turn_MIRROR = out.turn_MIRROR or c.orient ~= "NW"
        elseif p.type == "PRISM" then out.turn_PRISM = out.turn_PRISM or c.inputFace ~= "W"
        elseif p.type == "SOURCE" then
            out.color = out.color or c.color ~= "R"
            out.turn_SOURCE = out.turn_SOURCE or c.dir ~= "E"
        elseif p.type == "BOOSTER" then
            out.flip = out.flip or c.feedFace ~= Objects.Dir.rotateRight(c.passFace)
            out.turn_BOOSTER = out.turn_BOOSTER or c.passFace ~= "W"
        elseif p.type == "ORB" then
            -- Two arrows next to each other can be had by turning it; anything else can't
            local a, b = c.outputs[1], c.outputs[2]
            if #c.outputs ~= 2 or Objects.Dir.opposite(a) == b then out.arrow_off, out.arrow_on = true, true end
        end
    end
    return out
end
Coach.needed = needed

-- A piece of this type (or any) that the player has put on the board: its cell and its key
local function placed(view, kind)
    local fixed = view.level.fixed
    for key, cell in pairs(view.grid.cells) do
        if not fixed[key] and (not kind or cell.type == kind) then return cell, key end
    end
end

-- Has the light done what a Block was put there for?
local function changed(view)
    local goals = view.goals
    for _, ring in ipairs(view.grid.holes) do
        if ring.flashes then
            if goals:count(ring) == 0 then return false end
        elseif not goals.on[ring] then return false end
    end
    return true
end

-- What to say now, and what to point at: { buttons = set of ids, cell = "x,y" }. nil if there
-- is nothing to teach.
function Coach.next(view)
    local l, known, goals = view.level, view.known, view.goals
    if not l or not known or not goals or view.won or view.drag or view.paused or view.armed then return nil end
    local def, left = l.def, l.left

    if def.tidy then
        local _, key = placed(view)
        if key and changed(view) then return "Drag your Block back to the tray", nil, key end
    end
    if def.start and not known.move then
        local _, key = placed(view)
        if key then return "These Lights can move. Drag one", nil, key end
    end

    local sel = view.selected
    local selKey = sel and sel.x .. "," .. sel.y
    local selCell = selKey and not l.fixed[selKey] and view.grid.cells[selKey] or nil
    local takes = needed(def)
    for _, kind in ipairs(ORDER) do
        local n = left[kind]
        if n then
            local cell, key = placed(view, kind)
            if not cell then
                if n > 0 and not known["place_" .. kind] then
                    return FIRST[kind], { ["tray_" .. kind] = true }
                end
            else
                for _, control in ipairs(CONTROLS[kind] or {}) do
                    if takes[control[1]] and not known[control[1]] then
                        if selCell and selCell.type == kind then
                            local buttons = control[3]
                            if type(buttons) == "function" then buttons = buttons(selCell.config) end
                            return control[2], buttons
                        end
                        return LOOK[kind], nil, key
                    end
                end
            end
        end
    end

    -- The tray is behind the buttons of the selected piece
    if sel and not known.tray then
        for _, n in pairs(left) do
            if n > 0 then return "Tap an empty square to see the tray" end
        end
    end
end

-- Things worth knowing once light is on its way. They give way to everything else.
function Coach.remark(view)
    local l, known, goals = view.level, view.known, view.goals
    if not l or not known or not goals or view.won then return nil end
    local lit, dark, steady = 0, 0, 0
    for _, ring in ipairs(view.grid.holes) do
        if ring.flashes then
            if not known.run and goals:count(ring) > 0 then return "Let it run. Changes restart the count" end
        else
            steady = steady + 1
            if goals.on[ring] then lit = lit + 1 else dark = dark + 1 end
        end
    end
    if steady > 1 and lit > 0 and dark > 0 and not known.together then return "All rings must be lit at the same time" end
end

return Coach
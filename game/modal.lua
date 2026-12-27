-- The one way the game asks something: a cut piece of glass over the board, which goes dark but
-- runs on. It asks with small boards, not with a sentence. view.modal says what it is about:
-- { kind = "reset" | "clear", now, after }, the board as it is and as it would be: a tap on one of them
-- takes it.
-- layout.lua knows where the answers are, scene.lua what they do.

local Glass  = require "game.glass"
local Layout = require "game.layout"
local Mini   = require "game.miniature"
local Style  = require "game.style"
local W      = require "game.widgets"

local Modal = {}

local VEIL = 0.62
local UNIT = 64                              -- the glass is made in cells of this size
local CUT  = 18                              -- how much of each corner is cut off
local TINT = { 0.30, 0.36, 0.51 }
Modal.TINT = TINT

-- What is there, or was a moment ago; how much of it, 0 to 1, where that started from, and how far on it is
local shown, amount, from, t = nil, 0, 0, 1
local panes = {}                             -- by size

function Modal.reset() shown, amount, from, t = nil, 0, 0, 1 end

local there = false
function Modal.update(view, dt)
    local now = view.modal
    if now and now ~= shown then shown, there = now, false end
    if not shown then return end
    if there ~= (now ~= nil) then there, from, t = now ~= nil, amount, 0 end
    t = math.min(1, t + dt / Layout.fade(view, not now))
    amount = from + ((now and 1 or 0) - from) * Layout.ease(t)
    if not now and t == 1 then shown = nil end
end

local function pane(p)
    local key = p.w * 10000 + p.h
    if not panes[key] then
        local x, y, c = p.w / 2, p.h / 2, CUT
        local pts = { -x + c, -y, x - c, -y, x, -y + c, x, y - c, x - c, y, -x + c, y, -x, y - c, -x, -y + c }
        for i, v in ipairs(pts) do pts[i] = v / UNIT end
        panes[key] = Glass.new(pts, 0, 0)
    end
    return panes[key]
end

-- Which one do you want? The board as it is, or as it would be, with the sign of the button that asked
local FOOT = 34
local place = { x = 0, y = 0, w = 0, h = 0 }
local function drawChoice(view, mini, r)
    place.x, place.y, place.w, place.h = r.x, r.y, r.w, r.h - FOOT
    mini.time = view.time or 0
    Mini.draw(mini, view.prefs, place)
    W.around(mini, r.id)
end
local function drawAnswers(view, modal, L)
    local no, yes = L.ask[1], L.ask[2]
    drawChoice(view, modal.now, no)
    drawChoice(view, modal.after, yes)
    local x, y = yes.x + yes.w / 2, yes.y + yes.h - 12
    if modal.kind == "reset" then return W.reload(x, y, Style.danger) end
    Style.color(Style.danger)
    Style.icon("delete", x, y, 24)
end

function Modal.draw(view)
    if not shown or amount <= 0 then return end
    local L = view.layout
    local a, p = amount, L.ask.panel
    W.background(L, VEIL * a)
    Style.withAlpha(a, function()
        love.graphics.push()
        love.graphics.translate(p.x + p.w / 2, p.y + p.h / 2)
        Glass.drawBody(pane(p), UNIT, TINT)
        Glass.drawShine(pane(p), UNIT, nil, 0.34)
        love.graphics.pop()
        drawAnswers(view, shown, L)
    end)
end

return Modal

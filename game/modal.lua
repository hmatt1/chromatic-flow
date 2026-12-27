-- The one way the game asks something: a cut piece of glass over the board, which goes dark but
-- runs on. view.modal says what it is about: { kind = "reset" | "clear" | "flashes" }, and for the
-- last one demo, a small board. layout.lua knows where the answers are, scene.lua what they do.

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

local ASKS = {
    reset = { "Reset this level?", "reset", "Reset" },
    clear = { "Clear this board?", "delete", "Clear" },
}

local function drawAnswers(kind, L, cx)
    local ask, no, yes = ASKS[kind], L.ask[1], L.ask[2]
    local y = no.y + no.h / 2
    Style.color(Style.glyph)
    Style.textC(ask[1], cx, L.ask.panel.y + 44, Style.fitSize(ask[1], 26, L.ask.panel.w - 48, "book"), "book")
    W.slash(cx, y, 7, Style.mute)
    local x = no.x + no.w / 2
    W.touched(no.id, x, y, 40, 21)
    Style.color(Style.glyph)
    Style.textC("Cancel", x, y, 18, "bold")
    x = yes.x + yes.w / 2
    W.touched(yes.id, x - 1, y, 54, 21)
    Style.color(Style.danger)
    Style.icon(ask[2], x - 36, y, 20)
    Style.textC(ask[3], x + 13, y, 18, "bold")
end

-- Rings in parts count flashes. With reduced motion, three rings side by side show the same thing
-- standing still.
local function drawCard(view, demo, L, cx)
    local b, play = L.cardBoard, L.card[1]
    local y = play.y + play.h / 2
    if W.calm(view) then
        local ry = b.y + b.h / 2 - 2
        for i = 1, 3 do
            local x = cx + (i - 2) * 80
            for part = 0, 2 do
                local from = math.pi + 0.5 + part * 1.86
                W.arc(x, ry, 20, part < i and Style.R or Style.mute, part < i and 6 or 2, from, from + 1.62)
            end
            if i < 3 then W.chevron(x + 40, ry, 1, Style.silver) end
        end
    else Mini.draw(demo, view.prefs, b) end
    Style.color(Style.glyph)
    Style.textC("Each flash fills one part.", cx, y - 87, 20, "book")
    Style.color(Style.silver)
    Style.textC("Changes restart the count.", cx, y - 62, 16)
    W.touched(play.id, cx + 5, y, 44, 21)
    Style.color(Style.glyph)
    Style.textC("Play", cx - 8, y, 18, "bold")
    W.chevron(cx + 25, y, 1)
end

function Modal.draw(view)
    if not shown or amount <= 0 then return end
    local L = view.layout
    local a, answers = amount, shown.kind == "flashes" and L.card or L.ask
    local p, cx = answers.panel, L.sw / 2
    W.background(L, VEIL * a)
    Style.withAlpha(a, function()
        love.graphics.push()
        love.graphics.translate(p.x + p.w / 2, p.y + p.h / 2)
        Glass.drawBody(pane(p), UNIT, TINT)
        Glass.drawShine(pane(p), UNIT, nil, 0.34)
        love.graphics.pop()
        local y = answers[1].y - 6
        Style.color(Style.mute)
        love.graphics.setLineWidth(1)
        love.graphics.line(p.x + 24, y, p.x + p.w - 24, y)
        if shown.kind == "flashes" then drawCard(view, shown.demo, L, cx) else drawAnswers(shown.kind, L, cx) end
    end)
end

return Modal

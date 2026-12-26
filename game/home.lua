-- The two places next to the board. Home is a full screen with two tabs, the levels and the
-- sandbox; Settings, behind the gear, also has the help. There is no pausing: the player puts a
-- board down, looks through the others and picks one up. The board waits as it was left.

local Style    = require "game.style"
local Pieces   = require "game.pieces"
local Examples = require "game.examples"
local Levels   = require "game.level_book"
local W        = require "game.widgets"

local Home = {}

local LEAVE, ENTER, SWITCH, PAGE, CALM = 0.22, 0.20, 0.13, 0.18, 0.10      -- seconds each way of moving takes

-- 0 to 1: from the board to Home, from the levels to the sandbox, from Home to the settings
local homeT, tabT, pageT = 0, 0, 0

function Home.reset() homeT, tabT, pageT = 0, 0, 0 end

local function toward(t, target, dt, time)
    if t < target then return math.min(target, t + dt / time) end
    return math.max(target, t - dt / time)
end

local function ease(t) return 1 - (1 - t) ^ 3 end

function Home.update(view, dt)
    local on, calm = view.screen ~= nil and view.screen ~= "card", W.calm(view)
    if homeT == 0 then tabT, pageT = view.tab == "sandbox" and 1 or 0, 0 end      -- nothing to see yet
    homeT = toward(homeT, on and 1 or 0, dt, calm and CALM or on and LEAVE or ENTER)
    if not on then return end
    tabT = toward(tabT, view.tab == "sandbox" and 1 or 0, dt, calm and CALM or SWITCH)
    pageT = toward(pageT, view.screen == "settings" and 1 or 0, dt, calm and CALM or PAGE)
end

-- How much of Home there is, 0 to 1, and the point the board goes to and comes from
function Home.amount(view)
    if homeT <= 0 or homeT >= 1 then return homeT end
    local L = view.layout
    local r = view.level and L.levels[view.level.number] or L.boards[1]
    for _, b in ipairs(not view.level and L.boards or {}) do
        if view.example and b.id == "open_" .. view.example.id then r = b end
    end
    return W.calm(view) and homeT or ease(homeT), r.x + r.w / 2, r.y + r.h / 2
end

local function title(L, str)
    Style.color(Style.glyph)
    Style.textC(str, L.sw / 2, L.homeTop / 2, 18)
end

-- The tile of the board that is open stands out, and settles into its place
local function tile(view, r, here, open, fn)
    W.button(r, function(w, h)
        if here and not W.calm(view) then love.graphics.scale(1 + 0.08 * (1 - ease(homeT))) end
        W.plate(w, h, here and Style.tile_hi or open and Style.button or Style.dock, 12,
            not here and (open and Style.button_edge or Style.tile) or nil)
        fn(w, h)
        if here then
            Style.color(Style.glyph)
            love.graphics.setLineWidth(2)
            love.graphics.rectangle("line", -w / 2, -h / 2, w, h, 12, 12)
        end
    end)
end

-- A level is a ring in the color of its first ring once it is solved
local function drawLevels(view)
    local L, solved = view.layout, view.solved
    for i, r in ipairs(L.chapters) do
        Style.color(Style.silver)
        Style.textL(Levels.CHAPTERS[i], r.x + 2, r.y + r.h / 2, 15)
        local lock = view.lock and view.lock.chapter == i and view.lock.text
        local str = lock or Levels.chapterOpen(i, solved) and Levels.solvedIn(i, solved) .. " / " .. Levels.PER_CHAPTER
        if str then
            local size = Style.fitSize(str, 13, r.w - 96)
            local f = Style.font(size)
            Style.color(lock and Style.glyph or Style.mute)
            Style.textL(str, r.x + r.w - 2 - (f and f:getWidth(str) or 0), r.y + r.h / 2, size)
        end
    end
    for i, r in ipairs(L.levels) do
        local level = Levels.LIST[i]
        local here = view.level and view.level.number == i
        local open = here or Levels.isOpen(i, solved)
        tile(view, r, here, open, function(w, h)
            if solved[level.id] then
                local t = Levels.read(level).rings[1].target
                local c, rad = Style.light(t.r, t.g, t.b), math.min(17, h * 0.42)
                Style.glowSpot(0, 0, rad * 1.8, c, 0.35)
                Style.color(c, 0.22)
                love.graphics.circle("fill", 0, 0, rad, 40)
                Style.color(c)
                love.graphics.setLineWidth(2.5)
                love.graphics.circle("line", 0, 0, rad, 40)
            end
            Style.color(Style.glyph, open and 1 or 0.40)
            Style.textC(tostring(i), 0, 0, 16)
            if not open then
                Style.color(Style.mute, 0.55)
                Style.icon("lock", w / 2 - 9, -h / 2 + 10, 10)
            end
        end)
    end
end

local function drawSandbox(view)
    local L = view.layout
    Style.color(Style.silver)
    Style.textL("Examples", L.examples.x + 2, L.examples.y + L.examples.h / 2, 15)
    local open = view.example and view.example.id or not view.level and "mine"
    for _, r in ipairs(L.boards) do
        local id = r.id:match("^open_(.+)$")
        local e = Examples.get(id)
        local label = e and e.name or "My board"
        tile(view, r, id == open, true, function(w)
            Style.color(Style.glyph)
            Style.textC(label, 0, 0, Style.fitSize(label, e and 15 or 18, w - 12))
        end)
    end
end

local TAB_NAMES = { tab_levels = "Levels", tab_sandbox = "Sandbox" }
local function drawTabs(view)
    local n = view.layout.nav
    Style.color(Style.dock)
    love.graphics.rectangle("fill", n.x, n.y, n.w, n.h, n.h / 2, n.h / 2)
    Style.color(Style.button_edge)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", n.x, n.y, n.w, n.h, n.h / 2, n.h / 2)
    local k = W.calm(view) and (view.tab == "sandbox" and 1 or 0) or ease(tabT)
    local w, h = n.w / 2 - 6, n.h - 6
    Style.color(Style.glyph)
    love.graphics.rectangle("fill", n.x + 3 + (n.w / 2) * k, n.y + 3, w, h, h / 2, h / 2)
    for i, r in ipairs(view.layout.tabs) do
        local here = i == 1 and 1 - k or k
        W.button(r, function()
            Style.color(Style.silver, 1 - here)
            Style.textC(TAB_NAMES[r.id], 0, 0, 16)
            Style.color(Style.bg, here)
            Style.textC(TAB_NAMES[r.id], 0, 0, 16)
        end)
    end
end

local function drawHome(view)
    local L = view.layout
    title(L, "Chromatic Flow")
    W.button(L.gear, function()
        Style.color(Style.glyph, 0.85)
        Style.icon("settings", 0, 0, 25)
    end)
    if tabT < 1 then Style.withAlpha(1 - tabT, function() drawLevels(view) end) end
    if tabT > 0 then Style.withAlpha(tabT, function() drawSandbox(view) end) end
    drawTabs(view)
end
local TOGGLES = {
    toggle_sound  = { "Sound", "sound" },
    toggle_shapes = { "Shapes on beams", "shapes" },
    toggle_calm   = { "Reduce motion", "calm" },
}

local function drawToggle(r, label, on)
    W.button(r, function(w)
        Style.color(Style.glyph)
        Style.textL(label, -w / 2 + 4, 0, 16)
        local tw, th, x = 48, 28, w / 2 - 50
        Style.color(on and Style.glyph or Style.button)
        love.graphics.rectangle("fill", x, -th / 2, tw, th, th / 2, th / 2)
        Style.color(on and Style.glyph or Style.button_edge)
        love.graphics.setLineWidth(1.5)
        love.graphics.rectangle("line", x, -th / 2, tw, th, th / 2, th / 2)
        Style.color(on and Style.bg or Style.mute)
        love.graphics.circle("fill", on and x + tw - 14 or x + 14, 0, 10)
    end)
end

-- A reference, not a lesson: a picture from the game and one short line each
local function fingertip(x, y)
    Style.color(Style.white, 0.25)
    love.graphics.circle("fill", x, y, 8)
    Style.color(Style.white, 0.8)
    love.graphics.setLineWidth(1.5)
    love.graphics.circle("line", x, y, 8)
end
local HELP = {
    controls = {
        { "Drag a piece onto the board.", function(x, y)
            Pieces.draw("MIRROR", { orient = "NW" }, x, y - 3, 36)
            fingertip(x + 6, y + 9)
        end },
        { "Tap a selected piece to turn or flip it.", function(x, y)
            Pieces.draw("MIRROR", { orient = "NW" }, x, y, 34)
            fingertip(x, y)
        end },
        { "Tap or drag the controls around a piece.", function(x, y)
            Pieces.draw("ORB", { outputs = { "N", "E" } }, x - 5, y + 4, 34)
            Style.color(Style.glyph)
            love.graphics.setLineWidth(1.5)
            love.graphics.circle("fill", x + 19, y + 4, 6, 24)
            love.graphics.circle("fill", x - 5, y - 20, 6, 24)
        end },
        { "Drag a piece down to delete it.", function(x, y)
            Style.color(Style.danger)
            Style.icon("delete", x, y, 28)
        end },
        { "Pinch or double-tap to zoom.", function(x, y)
            fingertip(x - 10, y + 7)
            fingertip(x + 10, y - 7)
        end },
        { "Tap a ring to see what it wants.", function(x, y)
            W.miniRing(x, y, { entryDir = "E" }, Style.G)
        end },
    },
    -- These start with the piece's name
    pieces = {
        { "Beams fade with distance.", function(x, y) Pieces.draw("SOURCE", { color = "R", dir = "E" }, x, y, 40) end, "Source" },
        { "Both sides turn a beam.", function(x, y) Pieces.draw("MIRROR", { orient = "NW" }, x, y, 38) end, "Mirror" },
        { "Flat sides let beams in. Arrows share the mix.", function(x, y) Pieces.draw("ORB", { outputs = { "N", "E" } }, x, y, 40) end, "Orb" },
        { "Each color has its own way out.", function(x, y)
            Pieces.draw("PRISM", { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" }, x, y, 40)
        end, "Prism" },
        { "The bolt fills the glass. Matching colors grow stronger. Others fade.", function(x, y)
            Pieces.draw("BOOSTER", { passFace = "W", feedFace = "N", exitFace = "E" }, x, y, 40, { glass = { r = 0, g = 0.8, b = 0 } })
        end, "Boost" },
        { "Stops a beam.", function(x, y) Pieces.draw("WALL", {}, x, y, 38) end, "Block" },
        { "Each flash fills one part. Changes restart the count.", function(x, y)
            W.miniRing(x, y, { entryDir = "E", flashes = 3 }, Style.B)
        end, "Flashing ring" },
    },
}

local function drawSettings(view)
    local L = view.layout
    W.button(L.back, function() W.chevron(0, 0) end)
    title(L, "Settings")
    local ok, version = pcall(require, "version")
    if ok then
        local major, minor = 12, 0
        if love.getVersion then major, minor = love.getVersion() end
        local str = ("Build %d, LÖVE %d.%d"):format(version.build, major, minor)
        local prefs = view.prefs or {}
        local show = view.showEffects or (prefs.effects or 1) ~= 1
        local function right(text, y)
            local f = Style.font(11)
            Style.textL(text, L.build.x + L.build.w - 2 - (f and f:getWidth(text) or 0), y, 11)
        end
        W.button(L.build, function() end)
        Style.color(Style.mute)
        right(str, L.homeTop / 2 - (show and 7 or 0))
        if show then right(("Effects %d %%"):format((prefs.effects or 1) * 100), L.homeTop / 2 + 8) end
    end
    for _, r in ipairs(L.toggles) do
        drawToggle(r, TOGGLES[r.id][1], view.prefs and view.prefs[TOGGLES[r.id][2]])
    end
    local page, area = view.helpPage or "controls", L.helpRows
    Style.color(Style.silver)
    Style.textL("How to play", L.helpTitle.x + 4, L.helpTitle.y + L.helpTitle.h / 2, 15)
    for _, r in ipairs(L.helpTabs) do
        local here = r.id == "help_" .. page
        W.button(r, function(w, h)
            W.plate(w, h, here and Style.tile_hi or Style.dock, 12, here and Style.glyph or Style.button_edge)
            Style.color(here and Style.glyph or Style.silver)
            Style.textC(r.id == "help_controls" and "Controls" or "Pieces", 0, 0, 15)
        end)
    end
    local rows = HELP[page]
    local rowH = area.h / #rows
    for i, row in ipairs(rows) do
        local cy, w = area.y + (i - 0.5) * rowH, area.w - 70
        row[2](area.x + 26, cy)
        local size, lines, lineH = W.twoLines(row[1], row[3] and 13 or 15, w)
        local top = cy - (lines * lineH + (row[3] and 18 or 0)) / 2
        if row[3] then
            Style.color(Style.glyph)
            Style.textL(row[3], area.x + 66, top + 8, 15)
            top = top + 18
        end
        Style.color(row[3] and Style.silver or Style.glyph, 0.92)
        Style.textWrap(row[1], area.x + 66, top, w, size)
    end
end

-- k: how much of it to show
function Home.draw(view, k)
    local L = view.layout
    W.background(L, k)
    Style.withAlpha(k, function()
        if W.calm(view) then
            if pageT < 1 then Style.withAlpha(1 - pageT, function() drawHome(view) end) end
            if pageT > 0 then Style.withAlpha(pageT, function() drawSettings(view) end) end
            return
        end
        local p = ease(pageT)
        if p < 1 then
            love.graphics.push()
            love.graphics.translate(-0.3 * L.sw * p, 0)
            Style.withAlpha(1 - p, function() drawHome(view) end)
            love.graphics.pop()
        end
        if p > 0 then
            love.graphics.push()
            love.graphics.translate(L.sw * (1 - p), 0)
            drawSettings(view)
            love.graphics.pop()
        end
    end)
end

return Home
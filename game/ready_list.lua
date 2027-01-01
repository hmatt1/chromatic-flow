-- What the game gets ready before it is needed, see ready.lua: the glass of all pieces, however they are set, and
-- the letters of the menus. What belongs to one part of the game alone is said there, as in finale_view.lua.

local Endless  = require "game.endless"
local Glass    = require "game.glass"
local Levels   = require "game.level_book"
local Pieces   = require "game.pieces"
local Ready    = require "game.ready"
local Snippets = require "game.snippets"
local Style    = require "game.style"

-- ── The menus ────────────────────────────────────────────────────────────────

local DIGITS = "0123456789"
for _, one in ipairs({
    { "Chromatic Flow", 48, "book" }, { "puzzle game", 23, "book" }, { table.concat(Levels.CHAPTERS) .. "Endless", 40, "book" },
    { "EasyMediumHardExpert", 20, "book" }, { "PrivacySupportLicenses", 28, "book" },
    { DIGITS, 17, "text" }, { DIGITS, 17, "bold" }, { DIGITS, 23, "bold" }, { DIGITS, 14, "bold" },
}) do Ready.use(Ready.MENU, function() Style.textC(one[1], 0, 0, one[2], one[3]) end) end
for _, one in ipairs({ { "settings", 24 }, { "info", 24 }, { "lock", 17 }, { "lock", 32 } }) do
    Ready.use(Ready.MENU, function() Style.icon(one[1], 0, 0, one[2]) end)
end

Ready.make(Ready.MENU, Endless.load)

-- ── The pieces ───────────────────────────────────────────────────────────────

local FACES = { "N", "E", "S", "W" }
local RIGHT, ACROSS = { N = "E", E = "S", S = "W", W = "N" }, { N = "S", E = "W", S = "N", W = "E" }

-- Its outline first, and then one layer after the other
local function shape(kind, config, rank)
    Ready.make(rank, function() Pieces.shape(kind, config) end)
    for _, layer in ipairs(Glass.LAYERS) do Ready.make(rank, function() return Pieces.shape(kind, config)[layer] end) end
    if kind == "BOOSTER" then Ready.make(rank, function() return Glass.belly(Pieces.shape(kind, config), config.exitFace) end) end
end
-- And once as it is on a board, with light in it: that takes its small parts, and a shader of its own
local WHITE = { r = 1, g = 1, b = 1 }
local function lit(kind, config, into, out, glass)
    local o = { light = { into = {}, out = {}, flow = 0 }, glass = glass }
    for _, f in ipairs(into) do o.light.into[f] = WHITE end
    for _, f in ipairs(out) do o.light.out[f] = WHITE end
    Ready.use(Ready.PIECES, function() Pieces.draw(kind, config, 0, 0, 1, o) end)
end

local ORB, PRISM = { outputs = { "N", "E" } }, { inputFace = "W", outputR = "N", outputG = "E", outputB = "S" }
local BOOSTER = { passFace = "W", exitFace = "E", feedFace = "N" }
for _, f in ipairs(FACES) do shape("SOURCE", { dir = f }, Ready.PIECES) end
Ready.make(Ready.PIECES, Pieces.well)
shape("WALL", {}, Ready.PIECES)
shape("ORB", ORB, Ready.PIECES)
lit("ORB", ORB, { "W" }, { "N", "E" })
lit("ORB", ORB, { "S", "W" }, { "N", "E" })          -- and where colors come together
shape("PRISM", PRISM, Ready.PIECES)
for i = 1, 3 do Ready.make(Ready.PIECES, function() Pieces.fan(i) end) end
lit("PRISM", PRISM, { "W" }, { "N", "E", "S" })
shape("BOOSTER", BOOSTER, Ready.PIECES)
Ready.use(Ready.PIECES, function() Glass.drawFill(Pieces.shape("BOOSTER", BOOSTER), 1, Style.white, 0.5, "E") end)
Ready.use(Ready.PIECES, function() Glass.ringPool(0, 0, 1, 1, 0, Style.white, 1) end)
Ready.use(Ready.PIECES, function() Style.beamThrough(1, 0, -0.1, 0.1, 1, 1, Style.white, 1, Style.white, nil, 0) end)
lit("BOOSTER", BOOSTER, { "W", "N" }, { "E" }, { r = 0.5, g = 0, b = 0 })
Ready.use(Ready.PIECES, function() Snippets.finger(0, 0, 0, 1) end)

-- All the other ways they can be set
for _, f in ipairs(FACES) do
    for _, feed in ipairs({ RIGHT[f], ACROSS[RIGHT[f]] }) do
        local config = { passFace = f, exitFace = ACROSS[f], feedFace = feed }
        shape("BOOSTER", config, Ready.REST)
        Ready.make(Ready.REST, function() return Pieces.outside(Pieces.shape("BOOSTER", config), f) end)          -- for what it turns away
    end
    shape("PRISM", { inputFace = f, outputR = RIGHT[f], outputG = ACROSS[f], outputB = ACROSS[RIGHT[f]] }, Ready.REST)
end
for mask = 0, 15 do
    local outputs = {}
    for i, f in ipairs(FACES) do if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then outputs[#outputs + 1] = f end end
    shape("ORB", { outputs = outputs }, Ready.REST)
end

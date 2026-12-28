-- What is made before it is needed: one thing in a picture, nothing of it to be seen, nothing twice, and only while nothing happens.

local STEP = 1 / 60
-- The game's own files as they are when it starts, with a graphics card that only takes notes; and everything back afterwards
local function fresh(fn)
    local kept, graphics, data = {}, love.graphics, love.data
    for name, module in pairs(package.loaded) do if name:find("^game%.") then kept[name] = module end end
    for name in pairs(kept) do package.loaded[name] = nil end
    local card = { meshes = 0, fonts = 0, draws = {}, size = { 1 }, using = nil }
    local size, shaders = card.size, {}
    local function mesh() card.meshes = card.meshes + 1; return { setVertexMap = function() end } end
    local function draw() card.draws[#card.draws + 1] = { size = size[#size], shader = card.using and card.using.name } end
    local font = { getWidth = function(_, s) return #s * 7 end, getHeight = function() return 14 end }
    love.graphics = setmetatable({
        push = function() size[#size + 1], shaders[#shaders + 1] = size[#size], card.using or false end,
        pop = function() size[#size], card.using, shaders[#shaders] = nil, shaders[#shaders] or nil, nil end,
        scale = function(k) size[#size] = size[#size] * k end,
        newMesh = mesh, newFont = function() card.fonts = card.fonts + 1; return font end,
        draw = draw, drawInstanced = draw, print = draw, polygon = draw, circle = draw, line = draw, arc = draw, rectangle = draw,
        setShader = function(s) card.using = s end, getShader = function() return card.using end,
        getDPIScale = function() return 1 end, getSupported = function() return { lighten = true } end,
        transformPoint = function(x, y) return x, y end, getWidth = function() return 390 end, getHeight = function() return 766 end,
        newShader = function(code) return { name = code, send = function() end } end,
    }, { __index = function() return function() end end })
    love.data = { newByteData = function() return { setFloat = function() end } end }
    local ok, err = pcall(fn, card)
    for name in pairs(package.loaded) do if name:find("^game%.") then package.loaded[name] = nil end end
    for name, module in pairs(kept) do package.loaded[name] = module end
    love.graphics, love.data = graphics, data
    assert(ok, err)
end
local function quiet() return { anims = {} } end

-- Every way a piece can be set
local function settings()
    local out, faces, right, across = {}, { "N", "E", "S", "W" }, { N = "E", E = "S", S = "W", W = "N" }, { N = "S", E = "W", S = "N", W = "E" }
    for _, f in ipairs(faces) do
        out[#out + 1] = { "SOURCE", { color = "R", dir = f } }
        out[#out + 1] = { "PRISM", { inputFace = f, outputR = right[f], outputG = across[f], outputB = across[right[f]] } }
        for _, feed in ipairs({ right[f], across[right[f]] }) do out[#out + 1] = { "BOOSTER", { passFace = f, exitFace = across[f], feedFace = feed } } end
    end
    for mask = 0, 15 do
        local outputs = {}
        for i, f in ipairs(faces) do if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then outputs[#outputs + 1] = f end end
        out[#out + 1] = { "ORB", { outputs = outputs } }
    end
    out[#out + 1] = { "WALL", {} }
    return out
end

describe("What is ready before it is needed", function()

    it("comes one in a picture and in its order, a moment after the last touch, and once", function()
        fresh(function()
            local Ready, done = require "game.ready", {}
            local function thing(name) return function() done[#done + 1] = name end end
            Ready.make(Ready.REST, thing("d")); Ready.use(Ready.PIECES, thing("c")); Ready.make(Ready.WIN, thing("a")); Ready.make(Ready.WIN, thing("b"))
            local function picture(view, shown) local n = #done; Ready.update(view, STEP, shown ~= false); Ready.draw(); assert(#done - n <= 1, "two in one"); return #done - n end
            for _ = 1, 13 do assert.equal(0, picture(quiet())) end
            for _ = 1, 3 do if #done == 0 then picture(quiet()) end end; assert.equal(1, #done)
            -- Whatever goes on stops it, and then it waits again
            for _, what in ipairs({ { touching = true }, { drag = {} }, { turn = {} }, { adjust = {} }, { modal = {} }, { hand = {} }, { unveil = {} }, { screen = "levels" }, { screen = "settings" },
                { won = { score = {} } }, { level = { snippet = {} } }, { anims = { ["1,1"] = {} } } }) do
                what.anims = what.anims or {}
                for _ = 1, 20 do assert.equal(0, picture(what)) end
                for _ = 1, 10 do assert.equal(0, picture(quiet())) end
            end
            for _ = 1, 40 do assert.equal(0, picture(quiet(), false)) end                  -- one screen still comes over another
            local title = quiet(); title.screen = "title"
            for _ = 1, 40 do picture(title) end
            assert.equal("a b c d", table.concat(done, " ")); assert.is_true(Ready.isDone())
        end)
    end)

    it("is never more than one small thing in a picture, nothing of it can be seen, and afterwards nothing is made any more", function()
        fresh(function(card)
            require("game.style").beginFrame(); require "game.renderer"
            local Ready, Pieces, Glass, Shaders = require "game.ready", require "game.pieces", require "game.glass", require "game.shaders"
            local most, pictures, used = 0, 0, {}
            while not Ready.isDone() do
                local meshes, fonts = card.meshes, card.fonts
                card.draws = {}
                Ready.update(quiet(), STEP, true); assert.equal(0, #card.draws, "draws between two pictures")
                Ready.draw()
                for _, e in ipairs(card.draws) do assert.equal(0, e.size, "can be seen"); if e.shader then used[e.shader] = true end end
                assert.equal(1, #card.size); assert.is_nil(card.using)
                most, pictures = math.max(most, card.meshes - meshes), pictures + 1
                assert(card.fonts - fonts <= 1, "two sizes of letters")
                assert(pictures < 400, "takes too long")
            end
            assert(most <= 9, most .. " meshes in one picture")                       -- those are the small parts of a piece, not its glass
            for _, name in ipairs({ "run", "ripple", "stream", "well", "opening", "fill", "beam_boost", "beam_one" }) do assert(used[Shaders.get(name).name], name .. " isn't used") end
            local made = card.meshes; assert(made > 100, made)
            for _, s in ipairs(settings()) do
                Pieces.draw(s[1], s[2], 0, 0, 40)
                for _, layer in ipairs(Glass.LAYERS) do assert(Pieces.shape(s[1], s[2])[layer]) end
            end
            assert.equal(made, card.meshes)
        end)
    end)

    it("what is needed sooner is made then, and not again", function()
        local all
        fresh(function(card)
            require("game.style").beginFrame(); require "game.renderer"; local Ready = require "game.ready"
            while not Ready.isDone() do Ready.update(quiet(), STEP, true); Ready.draw() end
            all = card.meshes
        end)
        for _, after in ipairs({ 0, 20, 45, 90 }) do
            fresh(function(card)
                require("game.style").beginFrame(); require "game.renderer"; local Ready, Pieces = require "game.ready", require "game.pieces"
                for _ = 1, after do Ready.update(quiet(), STEP, true); Ready.draw() end
                for _, s in ipairs(settings()) do Pieces.draw(s[1], s[2], 0, 0, 40) end
                while not Ready.isDone() do Ready.update(quiet(), STEP, true); Ready.draw() end
                assert.equal(all, card.meshes)
            end)
        end
    end)
end)

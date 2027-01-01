-- Saving: what is read is what was written, and a write that was cut off loses nothing.

local Save = require "game.save"

local files, before, rename = {}, love.filesystem, os.rename
-- room: how many letters fit on the disk. steps: after so many changes to it the app is killed.
-- noRename: a system that can't. overwrites: false on Windows, where nothing is renamed onto a file
local function disk(content, how)
    files, how = content or {}, how or {}
    local function used(except) local n = 0; for name, text in pairs(files) do if name ~= except then n = n + #text end end; return n end
    local function step()
        if not how.steps then return end
        how.steps = how.steps - 1
        if how.steps < 0 then error("killed", 0) end
    end
    love.filesystem = {
        read = function(name) return files[name] end,
        write = function(name, text)
            step(); files[name] = ""                    -- opening it empties it
            if how.steps then files[name] = text:sub(1, math.floor(#text / 2)) end
            step()
            local room = (how.room or math.huge) - used(name)
            files[name] = text:sub(1, math.max(0, math.min(#text, room)))
            return #files[name] == #text
        end,
        remove = function(name) step(); local was = files[name]; files[name] = nil; return was ~= nil end,
        getSaveDirectory = function() return "nowhere" end,
    }
    os.rename = function(from, to)
        step()
        from, to = from:match("^nowhere/(.+)$"), to:match("^nowhere/(.+)$")
        if how.noRename or not files[from] or how.overwrites == false and files[to] then return nil, "no" end
        files[to], files[from] = files[from], nil
        return true
    end
    Save.load()
end
local function names(n) local t = {}; for i = 1, n do t[i] = "level" .. i end; return table.concat(t, ",") end

describe("Save", function()

    it("remembers names, numbers and boards, and writes only after a moment", function()
        disk()
        Save.set("open", "level:first"); Save.set("sound", 0); Save.set("board", "1;5,5,ORB,NE;6,5,SOURCE,RE = #")
        Save.update(0.3); assert.is_nil(files["save.txt"])
        Save.set("solved", ""); Save.update(0.3); assert.is_nil(files["save.txt"])
        for _ = 1, 8 do Save.update(1 / 60) end; assert.is_nil(files["save.txt"])
        for _ = 1, 14 do Save.update(1 / 60) end; assert.is_not_nil(files["save.txt"])
        disk(files)
        assert.equal("level:first", Save.get("open")); assert.equal(0, Save.get("sound")); assert.equal("", Save.get("solved"))
        assert.equal("1;5,5,ORB,NE;6,5,SOURCE,RE = #", Save.get("board")); assert.is_nil(Save.get("nothing"))
    end)

    it("uses the save before if the last one was cut off", function()
        disk()
        Save.set("solved", "first"); Save.flush(); Save.set("solved", "first,turns"); Save.flush()
        files["save.txt"] = files["save.txt"]:sub(1, 12)
        disk(files); assert.equal("first", Save.get("solved"))
        Save.set("solved", "first,sides"); Save.flush()              -- and a broken one doesn't become the one before
        files["save.txt"] = ""
        disk(files); assert.equal("first", Save.get("solved"))
    end)

    it("never loses more than the last moment, whenever the app is killed", function()
        for _, how in ipairs({ {}, { overwrites = false }, { noRename = true } }) do
            for steps = 0, 14 do
                disk({}, {}); Save.set("solved", names(39)); Save.flush(); Save.set("solved", names(40)); Save.flush()
                disk(files, { steps = steps, overwrites = how.overwrites, noRename = how.noRename })
                Save.set("solved", names(41))
                pcall(Save.flush)
                disk(files)
                local got = Save.get("solved")
                assert(got == names(41) or got == names(40), "killed after " .. steps .. ": " .. tostring(got and #got))
            end
        end
    end)

    it("writes a bit in every picture, and is as safe as at once: killed anywhere, changed or called away in the middle", function()
        for _, how in ipairs({ {}, { overwrites = false }, { noRename = true } }) do
            for steps = 0, 14 do for pictures = 1, 9 do
                disk({}, {}); Save.set("solved", names(39)); Save.flush(); Save.set("solved", names(40)); Save.flush()
                disk(files, { steps = steps, overwrites = how.overwrites, noRename = how.noRename })
                Save.set("solved", names(41)); Save.soon()
                for _ = 1, pictures do pcall(Save.update, 1 / 60) end
                Save.set("solved", names(42)); pcall(Save.flush)
                disk(files)
                local got = Save.get("solved")
                assert(got == names(40) or got == names(41) or got == names(42), "killed after " .. steps .. ": " .. tostring(got and #got))
            end end
            for pictures = 1, 9 do                    -- nothing goes wrong: all is there, and the one before is whole
                disk({}, {}); Save.set("solved", names(40)); Save.flush()
                disk(files, { overwrites = how.overwrites, noRename = how.noRename })
                Save.set("solved", names(41)); Save.soon(); for _ = 1, pictures do Save.update(1 / 60) end
                Save.set("solved", names(42)); assert(Save.flush()); local kept = files
                disk({ ["save.txt"] = kept["save.txt"] }); assert.equal(names(42), Save.get("solved"))
                disk({ ["save-before.txt"] = kept["save-before.txt"] }); local before = Save.get("solved"); assert(before == names(40) or before == names(41))
            end
        end
        -- Never more than one thing that takes time in one picture
        disk({}); Save.set("solved", names(40)); Save.flush(); Save.set("solved", names(41)); Save.soon()
        local fs, n, most = love.filesystem, 0, 0
        for _, k in ipairs({ "read", "write" }) do local f = fs[k]; fs[k] = function(name, ...) if name == "save-next.txt" then n = n + 1 end; return f(name, ...) end end
        for _ = 1, 12 do n = 0; Save.update(1 / 60); most = math.max(most, n) end
        assert.equal(1, most); disk(files); assert.equal(names(41), Save.get("solved"))
    end)

    it("a full disk costs nothing that was saved, and saving goes on once there is room", function()
        for _, how in ipairs({ {}, { overwrites = false }, { noRename = true } }) do
            for room = 0, 2600, 65 do
                disk({}, {}); Save.set("solved", names(39)); Save.flush(); Save.set("solved", names(40)); Save.flush()
                disk(files, { room = room, overwrites = how.overwrites, noRename = how.noRename })
                Save.set("solved", names(41)); local done = Save.flush()
                local kept = files
                disk(kept); local got = Save.get("solved")
                assert(got == names(41) or not done and got == names(40), "room for " .. room)
                Save.set("solved", names(42)); assert(Save.flush()); disk(files); assert.equal(names(42), Save.get("solved"))
            end
        end
    end)

    it("a crash before anything was read doesn't write nothing over everything", function()
        disk({}); Save.set("solved", names(40)); Save.flush()
        local kept = files["save.txt"]
        package.loaded["game.save"] = nil
        local fresh = require "game.save"
        package.loaded["game.save"] = Save
        assert(not fresh.flush()); assert.equal(kept, files["save.txt"])
        -- And where it has happened already, the one before is used
        disk({ ["save.txt"] = "end\n", ["save-before.txt"] = kept }); assert.equal(names(40), Save.get("solved"))
    end)

    it("doesn't trust a damaged file, but takes from it what it can if there is no other", function()
        disk({}); Save.set("open", "level:first"); Save.set("solved", names(3)); Save.flush()
        local good = files["save.txt"]
        local cut = "open = level:blend\n"                    -- ends with "end" as well
        disk({ ["save.txt"] = cut, ["save-before.txt"] = good }); assert.equal(names(3), Save.get("solved"))
        disk({ ["save.txt"] = good:gsub("solved =", "solv\1\2"), ["save-before.txt"] = good }); assert.equal(names(3), Save.get("solved"))
        disk({ ["save.txt"] = (good:gsub("\n", "\r\n")) }); assert.equal(names(3), Save.get("solved"))
        disk({ ["save.txt"] = good:sub(1, -3) }); assert.equal(names(3), Save.get("solved"))
        Save.set("open", "a\nend\nb"); Save.flush(); disk(files); assert.equal("a end b", Save.get("open")); assert.equal(names(3), Save.get("solved"))
    end)

    it("doesn't write what is there already", function()
        disk({}); Save.set("sound", 0); Save.flush()
        disk(files, { steps = 0 }); assert(Save.flush())
    end)
end)

love.filesystem, os.rename = before, rename

describe("Lights of every color", function()
    local Objects, Solver, Grid, Board = require "game.objects", require "game.solver", require "game.grid", require "game.board"

    it("are equally strong, are saved, and a Prism finds in them what is there", function()
        local n = 0
        for color, share in pairs(Objects.LIGHTS) do
            n = n + 1
            local g = Grid.new(); Board.decode("1;4,6,SOURCE," .. color .. "E;6,6,PRISM,WNES", g)
            assert.equal("1;4,6,SOURCE," .. color .. "E;6,6,PRISM,WNES", Board.encode(g))
            local m = Solver.compile(g:toLayout())
            local b = m.beams["4,6,E"]; assert(math.abs(b.r + b.g + b.b - Solver.LAMP) < 1e-9, color)
            for i, way in ipairs({ "N", "E", "S" }) do
                local out = m.beams["6,6," .. way]
                assert((out.r + out.g + out.b > 0) == (share[i] > 0), color .. way)
            end
        end
        assert.equal(9, n)
        local g = Grid.new(); Board.decode("1;4,6,SOURCE,XE", g); assert.is_nil(g:get(4, 6))
    end)
end)

describe("The game", function()
    it("can't reach a network, and opens nothing outside of itself but its three pages, which say nothing about who opens them", function()
        local files = { "main.lua", "conf.lua" }
        for line in assert(io.open("game/scene.lua")):read("*a"):gmatch('require "(game%.[%w_]+)"') do files[#files + 1] = line:gsub("%.", "/") .. ".lua" end
        for _, name in ipairs({ "energy", "light", "finale_view", "home", "ui", "widgets", "snippets", "pages" }) do files[#files + 1] = "game/" .. name .. ".lua" end
        assert(#files > 20)
        for _, file in ipairs(files) do
            local f = not file:find("pages") and io.open(file); if f then
                local text = f:read("*a"); f:close()
                for _, no in ipairs({ "socket", "https?:", '"https"', "openURL", "enet" }) do assert(not text:find(no), file .. " has " .. no) end
            end
        end
        local Pages, system, opened = require "game.pages", love.system, {}
        love.system = { openURL = function(url) opened[#opened + 1] = url; return true end }
        for _, page in ipairs(Pages.LIST) do assert.is_true(Pages.open(page.id)); assert.equal(page.url, opened[#opened]); assert(page.url:find("^https://hmatt1%.github%.io/chromatic%-flow%-support/%l*%.?h?t?m?l?$"), page.url) end
        assert.is_false(Pages.open("page_other")); assert.equal(3, #opened)
        love.system = { openURL = function() error("no browser") end }; assert.is_false(Pages.open("page_support")); love.system = system
    end)
end)

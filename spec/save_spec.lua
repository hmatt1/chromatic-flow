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
        Save.update(0.3); assert.is_not_nil(files["save.txt"])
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

    it("forgets the boards of the examples there used to be, and nothing else", function()
        disk()
        local names = { "board", "board_split", "board_level_split", "board_level_first", "solved" }
        for _, name in ipairs(names) do Save.set(name, name) end
        Save.flush(); Save.forget("^board_%a+$"); Save.update(1)
        disk(files); assert.is_nil(Save.get("board_split"))
        for i, name in ipairs(names) do if i ~= 2 then assert.equal(name, Save.get(name)) end end
    end)

    it("takes over what was played in the old app", function()
        local old = Save.fromOldApp('{"theme":"dark","cf_solved":"first,turns","cf_sound":0,"sfxVolume":1.0,"cf_board_level_first":"1;4,6,MIRROR,NW"}')
        assert.same({ solved = "first,turns", sound = 0, board_level_first = "1;4,6,MIRROR,NW" }, old)
        assert.is_nil(Save.fromOldApp('{"theme":"dark"}'))
    end)
end)

love.filesystem, os.rename = before, rename
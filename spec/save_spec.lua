-- Saving: what is read is what was written, and a write that was cut off loses nothing.

local Save = require "game.save"

local files, before = {}, love.filesystem
local function disk(content)
    files = content or {}
    love.filesystem = {
        read = function(name) return files[name] end,
        write = function(name, text) files[name] = text; return true end,
        getSaveDirectory = function() return "nowhere" end,
    }
    Save.load()
end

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

    it("takes over what was played in the old app", function()
        local old = Save.fromOldApp('{"theme":"dark","cf_solved":"first,turns","cf_sound":0,"sfxVolume":1.0,"cf_board_level_first":"1;4,6,MIRROR,NW"}')
        assert.same({ solved = "first,turns", sound = 0, board_level_first = "1;4,6,MIRROR,NW" }, old)
        assert.is_nil(Save.fromOldApp('{"theme":"dark"}'))
    end)
end)

love.filesystem = before
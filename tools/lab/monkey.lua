-- The monkey of spec/monkey.lua without graphics: lua tools/lab/main.lua monkey <seed> <how many seeds> <steps>
local files = {}
love.filesystem = { read = function(n) return files[n] end, write = function(n, t) files[n] = t; return true end, remove = function(n) files[n] = nil; return true end, getSaveDirectory = function() return "nowhere" end }
love.timer = { getTime = function() return os.clock() end }
love.system = { getOS = function() return "iOS" end }
package.loaded["game.renderer"] = { update = function() end, draw = function() end }

local Screen, Save, Sounds, Levels = require "game.screen", require "game.save", require "game.sounds", require "game.level_book"
Sounds.play = function(n) assert(Sounds.EVENTS[n] or n == "unlock", "no such sound: " .. tostring(n)) end
local CF, Monkey = require "game.scene", require "spec.monkey"

return setmetatable({}, { __call = function(_, a)
    local from, count, steps, bad, seen = tonumber(a[2] or 1), tonumber(a[3] or 1), tonumber(a[4] or 1000), 0, {}
    for seed = from, from + count - 1 do
        local scene
        local function start() Save.load(); scene = setmetatable({}, { __index = CF }); scene:start() end
        for name in pairs(files) do files[name] = nil end
        Screen.w, Screen.h = 375, 667
        Save.load(); for k, v in pairs(Monkey.save(seed)) do Save.set(k, v) end; assert(Save.flush())
        start()
        local world = { scene = function() return scene end, update = function(dt) scene:update(dt); Save.update(dt) end, restart = start,
            resize = function(w, h) Screen.w, Screen.h = w, h; scene:onResize(w, h) end }
        local m = Monkey.new(world, seed)
        local wrong = m:play(steps)
        if wrong then bad = bad + 1; print("WRONG " .. wrong .. "\n") end
        for k, n in pairs(m.seen) do seen[k] = (seen[k] or 0) + n end
    end
    local where = {}; for k, n in pairs(seen) do where[#where + 1] = k .. " " .. n end; table.sort(where)
    print(("%d monkeys, %d wrong. Where they were: %s"):format(count, bad, table.concat(where, ", ")))
end })
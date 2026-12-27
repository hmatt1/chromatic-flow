-- What the game remembers: boards, solved levels, settings. Names and values, one per line.
--
-- set() is cheap: writing waits until things have been quiet for a moment. flush() writes now.
--
-- Whatever happens in between, a call, a crash or a full phone, one complete file is always there:
-- the new one is written next to the last one and read again, and only then takes its place. Every
-- file ends with a line that says so, and one that is cut off or damaged isn't used.

local Save = {}

local FILE, NEXT, BEFORE, LAST_LINE = "save.txt", "save-next.txt", "save-before.txt", "end"
local WAIT = 0.5

local values, waiting, written = {}, nil, nil
local loaded = false          -- before that there is nothing to write, only something to lose

local function encode()
    local names, lines = {}, {}
    for name in pairs(values) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local v = values[name]
        lines[#lines + 1] = name .. (type(v) == "number" and " # " or " = ") .. tostring(v):gsub("[\r\n]+", " ")
    end
    lines[#lines + 1] = LAST_LINE
    return table.concat(lines, "\n") .. "\n"
end

-- damaged: take what can still be read
local function decode(text, damaged)
    if not text then return nil end
    text = text:gsub("\r\n", "\n")
    if not damaged and ("\n" .. text):sub(-#LAST_LINE - 2) ~= "\n" .. LAST_LINE .. "\n" then return nil end
    local out, count = {}, 0
    for line in text:gmatch("[^\n]+") do
        local name, kind, value = line:match("^(%S+) ([#=]) (.*)$")
        if kind == "#" then value = tonumber(value) end
        if name and value then out[name], count = value, count + 1
        elseif line ~= LAST_LINE and not damaged then return nil end
    end
    return out, count
end
Save.encode, Save.decode = encode, decode

-- Chromatic Flow began inside another app, love2d-iphone, which kept all its settings in one
-- JSON file. If that one is on this device, what was played there comes along, once.
local OLD_APP = { "love2d-iphone", "love2d-iphone-fresh" }

function Save.fromOldApp(json)
    local out = {}
    for name, value in json:gmatch('"cf_([%w_]+)"%s*:%s*"([^"]*)"') do out[name] = value end
    for name, value in json:gmatch('"cf_([%w_]+)"%s*:%s*(%-?[%d%.]+)') do out[name] = tonumber(value) end
    return next(out) and out or nil
end

local function findOldApp()
    for _, name in ipairs(OLD_APP) do
        local ok, file = pcall(io.open, love.filesystem.getSaveDirectory() .. "/../" .. name .. "/settings.json", "rb")
        if ok and file then
            local found = Save.fromOldApp(file:read("*a") or "")
            file:close()
            if found then return found end
        end
    end
end

-- The newest file that is complete and has something in it. If there is none, whatever can be
-- saved from the one with the most in it.
local function find()
    local best, most = nil, 0
    for _, damaged in ipairs({ false, true }) do
        for _, name in ipairs({ FILE, NEXT, BEFORE }) do
            local text = love.filesystem.read(name)
            local out, count = decode(text, damaged)
            if out and count > most then
                if not damaged then return out, name == FILE and text or nil end
                best, most = out, count
            end
        end
    end
    return best
end

function Save.load()
    values, written = find()
    values = values or findOldApp() or {}
    waiting, loaded = nil, true
end

function Save.get(name) return values[name] end

function Save.set(name, value)
    if values[name] == value then return end
    values[name] = value
    waiting = WAIT
end

-- Drops everything whose name matches a pattern
function Save.forget(pattern)
    for name in pairs(values) do
        if name:find(pattern) then values[name], waiting = nil, WAIT end
    end
end

function Save.update(dt)
    if not waiting then return end
    waiting = waiting - dt
    if waiting <= 0 then Save.flush() end
end

local function rename(from, to)
    local ok, done = pcall(function()
        local folder = love.filesystem.getSaveDirectory() .. "/"
        return os.rename(folder .. from, folder .. to)
    end)
    return ok and done
end

-- Returns whether everything is on the disk now
function Save.flush()
    if not loaded then return false end
    waiting = nil
    local text = encode()
    if text == written then return true end
    -- On a full disk this is where it ends, and the others are as they were
    if not love.filesystem.write(NEXT, text) or love.filesystem.read(NEXT) ~= text then return false end
    local last = love.filesystem.read(FILE)
    if decode(last) then
        -- Windows doesn't rename onto a file that is there
        if not rename(FILE, BEFORE) then
            love.filesystem.remove(BEFORE)
            if not rename(FILE, BEFORE) then love.filesystem.write(BEFORE, last) end
        end
    end
    if love.filesystem.read(FILE) then love.filesystem.remove(FILE) end
    if not rename(NEXT, FILE) then
        if not love.filesystem.write(FILE, text) or love.filesystem.read(FILE) ~= text then
            love.filesystem.remove(FILE)          -- NEXT stays, and is found
            return false
        end
        love.filesystem.remove(NEXT)
    end
    written = text
    return true
end

return Save
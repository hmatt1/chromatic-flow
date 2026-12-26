-- What the game remembers: boards, solved levels, settings. Names and values, one per line.
--
-- set() is cheap: writing waits until things have been quiet for a moment. flush() writes now.
-- The file ends with a line that says so. If the last one is cut off, because the app was
-- stopped while writing, the one before it is used.

local Save = {}

local FILE, BEFORE, LAST_LINE = "save.txt", "save-before.txt", "end"
local WAIT = 0.5

local values, waiting, written = {}, nil, nil

local function encode()
    local names, lines = {}, {}
    for name in pairs(values) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local v = values[name]
        lines[#lines + 1] = name .. (type(v) == "number" and " # " or " = ") .. tostring(v)
    end
    lines[#lines + 1] = LAST_LINE
    return table.concat(lines, "\n") .. "\n"
end

local function decode(text)
    if not text or not text:find("\n?" .. LAST_LINE .. "\n$") then return nil end
    local out = {}
    for line in text:gmatch("[^\n]+") do
        local name, kind, value = line:match("^(%S+) ([#=]) (.*)$")
        if name then out[name] = kind == "#" and tonumber(value) or value end
    end
    return out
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

function Save.load()
    values = decode(love.filesystem.read(FILE)) or decode(love.filesystem.read(BEFORE)) or findOldApp() or {}
    waiting = nil
end

function Save.get(name) return values[name] end

function Save.set(name, value)
    if values[name] == value then return end
    values[name] = value
    waiting = WAIT
end

function Save.update(dt)
    if not waiting then return end
    waiting = waiting - dt
    if waiting <= 0 then Save.flush() end
end

function Save.flush()
    waiting = nil
    local text = encode()
    if text == written then return end
    local last = love.filesystem.read(FILE)
    if decode(last) then love.filesystem.write(BEFORE, last) end
    if love.filesystem.write(FILE, text) then written = text end
end

return Save
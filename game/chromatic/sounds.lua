-- The sounds of Chromatic Flow: "glass and current". Hands make percussion, light makes music.
--
-- Handling pieces gives short, dry sounds, each material its own: glass, mirror, steel. Light
-- arriving gives notes, and every color has one. Red, green and blue are the root, third and
-- fifth of one major chord, so mixes are intervals, white is the whole chord, and whatever a
-- player builds is in tune. A machine that flashes plays its rhythm for a while and then goes
-- quiet: nothing ever hums on just because it is there.
--
-- Rendered once by Foley (engine/audio/foley.lua), played here with limits on how many sound
-- at once, so dragging a piece about never becomes a racket.

local Sounds = {}

Sounds.PEAK = 0.16                              -- loudest sample of every cue
local MAX_AT_ONCE = { hand = 2, note = 5, reward = 1 }      -- a chord, and most of the one before

-- ── What they are made of ────────────────────────────────────────────────────

local F = 349.228                               -- red. High enough for a phone's speaker
local A, C = F * 1.25, F * 1.5                  -- green and blue, tuned pure

-- Times in milliseconds
local function tone(f, attack, decay, peak, at)
    return { kind = "tone", wave = "sine", f = f, a = attack / 1000, d = decay / 1000, peak = peak, at = (at or 0) / 1000 }
end
local function noise(f, q, decay, peak, seed, at)
    return { kind = "noise", filter = "bandpass", f = f, q = q, a = 0.001, d = decay / 1000, peak = peak, seed = seed, at = (at or 0) / 1000 }
end

Sounds.SPECS = {
    -- Materials. The partials that aren't whole multiples are what makes them objects, not notes.
    glass  = { tone(F, 1.5, 122, 0.150), tone(F * 2.71, 1, 58, 0.053), tone(F * 5.13, 1, 30, 0.018), noise(1770, 2, 15, 0.048, 13) },
    mirror = { tone(2 * F, 1, 89, 0.140), tone(F * 5.43, 1, 46, 0.043), noise(2650, 2.3, 16, 0.084, 17) },
    steel  = { tone(F, 1, 70, 0.120), tone(F * 1.87, 1, 38, 0.060), noise(1180, 1.1, 29, 0.210, 23) },
    light  = { tone(2 * F, 4, 109, 0.140), tone(4 * F, 3, 47, 0.025, 3) },
    -- A tooth of a ratchet, and its small second contact
    pawl   = { tone(2 * F, 1, 39, 0.120), noise(1460, 1.7, 21, 0.160, 31), noise(2190, 2, 17, 0.103, 37, 10) },
    -- A steel cap coming off and seating on the other side
    flip   = { tone(C, 1, 62, 0.120), noise(1230, 1.3, 29, 0.170, 41), tone(F, 1, 79, 0.150, 31), noise(1780, 1.8, 17, 0.140, 43, 31) },
    open   = { tone(C, 2, 63, 0.120), tone(2 * F, 3, 96, 0.130, 29) },
    close  = { tone(2 * F, 2, 60, 0.110), tone(C, 2, 80, 0.130, 29) },
    -- Something meeting a cushion: no, but kindly
    felt   = { tone(C, 2, 71, 0.090), tone(F, 3, 105, 0.140, 25), noise(850, 1, 38, 0.090, 53) },
    -- Light reaching a ring: the glass speaks for a moment and leaves the pure note
    bloom  = { tone(F, 7, 490, 0.160), tone(2 * F, 5, 224, 0.042), tone(F * 2.71, 2, 72, 0.019), tone(4 * F, 8, 156, 0.012, 14) },
    full   = { tone(F, 13, 196, 0.122), tone(C, 18, 233, 0.095, 22), tone(2 * F, 12, 184, 0.064, 48) },
    hint   = { tone(A, 6, 205, 0.120), tone(C, 7, 254, 0.130, 81), tone(2 * C, 4, 93, 0.028, 81) },
    unlock = { tone(C, 4, 168, 0.120), tone(2 * F, 5, 198, 0.115, 56), tone(2 * A, 6, 242, 0.094, 113) },
    -- The chord comes to rest on its root, and the octave opens above it
    solved = { tone(C, 7, 306, 0.126), tone(A, 8, 401, 0.110, 76), tone(F, 8, 680, 0.153, 156), tone(2 * F, 11, 602, 0.083, 166), tone(2 * C, 7, 332, 0.034, 194) },
}

-- event = cue (false: by material), pitch, volume, seconds before it may sound again,
-- importance (a more important sound takes the place of a lesser one), whether it varies a little
local EVENTS = {
    pickup   = { false,    1.50, 0.46, 0.065, 2, true },
    snap     = { false,    2.00, 0.15, 0.095, 1, true },
    drop     = { false,    1.00, 0.77, 0.038, 4, true },
    select   = { "glass",  1.25, 0.36, 0.060, 2, true },
    deselect = { "glass",  1.00, 0.23, 0.060, 2, true },
    rotate   = { "pawl",   1.00, 0.77, 0.035, 3, true },
    ratchet  = { "pawl",   1.25, 0.52, 0.055, 2, true },
    flip     = { "flip",   1.00, 0.74, 0.065, 3, true },
    open     = { "open",   1.00, 0.60, 0.055, 3, true },
    close    = { "close",  1.00, 0.60, 0.055, 3, true },
    color    = { "light",  1.00, 0.55, 0.055, 3, false },
    look     = { false,    1.00, 0.63, 0.080, 3, true },
    reject   = { "felt",   1.00, 0.53, 0.250, 3, false },
    delete   = { "close",  1.00, 0.63, 0.100, 4, false },
    button   = { "pawl",   1.50, 0.34, 0.065, 2, true },
    hint     = { "hint",   1.00, 0.57, 0.400, 4, false },
    unlock   = { "unlock", 1.00, 0.65, 0.500, 4, false },
    full     = { "full",   1.00, 0.36, 1.200, 1, false },
    solved   = { "solved", 1.00, 0.96, 1.000, 5, false },
}
Sounds.EVENTS = EVENTS

local NOTE = { R = 1, G = 1.25, B = 1.5 }       -- a color's pitch
local VARY = { 1.00, 0.962, 0.986, 0.946, 0.994, 0.971, 0.953 }    -- loudness only: pitch means color

local function material(kind, config)
    if kind == "SOURCE" then return "light"
    elseif kind == "MIRROR" then return "mirror"
    elseif kind == "BOOSTER" then return "steel"
    elseif kind == "WALL" then return config and config.look == "glass" and "glass" or "steel" end
    return "glass"
end

-- ── Playing ──────────────────────────────────────────────────────────────────

local bank, ready = {}, false
local playing, last = {}, {}                    -- what sounds now; when each event last did
local volume, clock, turn = 1, 0, 0

-- Renders everything, once. Returns whether there are sounds; if not, the game uses Foley's.
function Sounds.init(foley)
    if ready then return true end
    if not (foley and foley.renderCompact and love.audio and love.audio.newSource and love.sound) then return false end
    local start, made = love.timer.getTime(), {}
    for name, spec in pairs(Sounds.SPECS) do
        local ok, source = pcall(function() return love.audio.newSource(foley.renderCompact(spec, Sounds.PEAK)) end)
        if not ok then
            if _G.log then _G.log.warn("chromatic sound " .. name .. ": " .. tostring(source)) end
            return false
        end
        made[name] = source
    end
    bank, ready = made, true
    if _G.log then _G.log.info(string.format("chromatic sounds ready in %.0f ms", 1000 * (love.timer.getTime() - start))) end
    return true
end

function Sounds.stop()
    for i = #playing, 1, -1 do
        playing[i].source:stop()
        playing[i] = nil
    end
end

-- 0 to 1; 0 is off
function Sounds.setVolume(v)
    volume = math.max(0, math.min(1, v))
    if volume == 0 then return Sounds.stop() end
    for _, p in ipairs(playing) do p.source:setVolume(p.gain * volume) end
end

function Sounds.update(dt) clock = clock + dt end

local function fire(group, key, cue, pitch, gain, gap, importance)
    if not ready or volume == 0 or gain <= 0 or clock - (last[key] or -100) < gap then return false end
    local count, least = 0, nil
    for i = #playing, 1, -1 do
        if not playing[i].source:isPlaying() then table.remove(playing, i) end
    end
    for i, p in ipairs(playing) do
        if p.group == group then
            count = count + 1
            if p.importance < importance and (not least or p.importance < playing[least].importance) then least = i end
        end
    end
    if count >= MAX_AT_ONCE[group] then
        if group ~= "hand" or not least then return false end      -- a ringing note is never cut off
        playing[least].source:stop()
        table.remove(playing, least)
    end
    local source = bank[cue]
    if source:isPlaying() then source = source:clone() end
    source:setPitch(pitch)
    source:setVolume(math.min(1, gain) * volume)
    source:play()
    last[key] = clock
    playing[#playing + 1] = { source = source, group = group, gain = math.min(1, gain), importance = importance }
    return true
end

-- event: see EVENTS. kind, config: the piece it is about; for "color", kind is the color.
function Sounds.play(event, kind, config)
    local e = EVENTS[event]
    if not e then return false end
    -- The ticks of squares passed under a piece mustn't blur into picking it up or putting it down
    if event == "snap" and (clock - (last.pickup or -100) < 0.10 or clock - (last.drop or -100) < 0.09) then return false end
    local gain = e[3]
    if e[6] then
        turn = turn % #VARY + 1
        gain = gain * VARY[turn]
    end
    local key = (event == "open" or event == "close") and "orb" or event
    return fire(event == "solved" and "reward" or "hand", key, e[1] or material(kind, config),
        event == "color" and NOTE[kind] or e[2], gain, e[4], e[5])
end

-- ── Listening to the machine ─────────────────────────────────────────────────

local RATIO, CHANNELS = { 1, 1.25, 1.5 }, { "r", "g", "b" }
local JOIN = 0.30                               -- how loud rings that are lit already join a new one
local FLASH = 0.42                              -- how loud a flash is, compared to a ring lighting up

local wasLit, flashes = {}, {}
local wasFull = setmetatable({}, { __mode = "k" })       -- by the glass of a booster, which moves with it
local toldFull = setmetatable({}, { __mode = "k" })
local first, edited = true, false
local steady, brief = { 0, 0, 0 }, { 0, 0, 0 }

-- A flashing ring steps back once its rhythm is clear
local function flashGain(n) return n <= 3 and 1 or n <= 5 and 0.60 or n <= 8 and 0.30 or 0 end

-- Adds the notes of a color to a chord: equally much sound for one color as for a mix
local function add(chord, t, gain)
    local length = math.sqrt(t.r ^ 2 + t.g ^ 2 + t.b ^ 2)
    for i = 1, 3 do chord[i] = math.max(chord[i], gain * t[CHANNELS[i]] / length) end
end

local function sing(chord, limit, gap)
    local sum = chord[1] ^ 2 + chord[2] ^ 2 + chord[3] ^ 2
    if sum == 0 then return false end
    local k = math.min(1, limit / math.sqrt(sum))        -- more rings sound richer, not louder
    for i = 1, 3 do
        if chord[i] > 0 then fire("note", "note" .. i, "bloom", RATIO[i], chord[i] * k, gap, 3) end
        chord[i] = 0
    end
    return true
end

-- Another board is open, or this one was reset: what is lit now is not news. What still sounds
-- may ring out, like the chord of a level that was solved.
function Sounds.board()
    last, wasLit, flashes = {}, {}, {}
    wasFull, toldFull = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
    first, edited = true, false
end

-- After every change by the player: a rhythm may be heard from the start again
function Sounds.edited()
    flashes, toldFull, edited = {}, setmetatable({}, { __mode = "k" }), true
end

-- After every step of the machine. goals: of a level, or nil. hear: false to only keep up.
function Sounds.observe(grid, goals, hear)
    hear = hear and not first
    local sang = false
    if goals then
        local news = false
        for _, ring in ipairs(goals.rings) do
            local on = goals.on[ring] == true
            if hear and on and wasLit[ring] == false then
                if not ring.flashes then
                    news = true
                    add(steady, ring.target, 0.80)
                elseif not edited then                   -- the light just after a change is no flash
                    flashes[ring] = (flashes[ring] or 0) + 1
                    add(brief, ring.target, 0.80 * FLASH * flashGain(flashes[ring]))
                end
            end
            wasLit[ring] = on
        end
        if news then
            for _, ring in ipairs(goals.rings) do
                if not ring.flashes and wasLit[ring] then add(steady, ring.target, 0.80 * JOIN) end
            end
        end
        sang = sing(steady, 0.90, 0.22)
        sang = sing(brief, 0.42, 0.30) or sang
    end
    for _, cell in pairs(grid.cells) do
        local g = cell.type == "BOOSTER" and cell.glass
        if g then
            local was, much = wasFull[g], g.r + g.g + g.b
            local full = much >= 0.98 or (was or false) and much >= 0.72
            wasFull[g] = full
            if hear and full and was == false and not toldFull[g] then
                toldFull[g] = true
                if not sang then Sounds.play("full") end
            end
        end
    end
    first, edited = false, false
end

return Sounds
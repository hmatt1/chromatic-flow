-- Makes sounds out of tones and noise, so there are no sound files. Sounds as lists of layers, the
-- filtered noise, clusters of grains and the send to a room come from
-- foley.js 2.10.0 (MIT license, https://github.com/eakbulut/foley); see THIRD-PARTY.md.
--
-- foley leans on Web Audio, which LÖVE doesn't have. What stands in for it is made to be cheap, since
-- everything is made while the game starts, on phones without a JIT:
--   a tone is a point going round a circle that shrinks: no sine and no exponential per sample;
--   a bow keeps feeding the string after the attack, at first enough to sustain it, then less;
--   the room is a late, diffuse return of that same pitch. No chorus: even a long chord stays pure.

local Synth = {}

Synth.RATE = 22050
local MAX_SECONDS = 3
local TWO_PI = math.pi * 2
local SILENT = 0.0001                           -- where a decay ends, as in foley
local ROOM = { late = 0.033, a = 0.085, d = 1.0 }

-- Numbers from 0 to 1, always the same for a seed
local function random(seed)
    local s = seed * 7919 % 2 ^ 32
    return function()
        s = (s * 1664525 + 1013904223) % 2 ^ 32
        return s / 2 ^ 32
    end
end

-- All noise is read from here, from a place that depends on the layer. None may be longer than LONGEST
local NOISE, LONGEST, white = 12288, 8192, nil
local function makeNoise()
    local rnd = random(1)
    white = {}
    for i = 0, NOISE - 1 do white[i] = rnd() * 2 - 1 end
end

-- Up to its peak softly, so that not even a fast attack clicks
local function rise(t) return t * t * (3 - 2 * t) end

-- { f, f2, glide, a, d, peak }: a decaying sine that may glide from f to f2
local function tone(buf, rate, at, l)
    local first, peak = math.floor(at * rate) + 1, l.peak
    local attack = math.max(1, math.floor(l.a * rate))
    local last = math.min(#buf, first + attack + math.floor(l.d * rate) - 1)
    local shrink = math.exp(math.log(SILENT / peak) / (l.d * rate))
    local w = TWO_PI * l.f / rate
    local c, s = math.cos(w), math.sin(w)
    local x, y, i = peak, 0, first
    if l.f2 then
        local steps, env = math.max(1, math.floor(l.glide * rate / 16)), 1
        local k = (l.f2 / l.f) ^ (1 / steps)
        for _ = 1, steps do
            for j = i, math.min(last, i + 15) do
                if j - first < attack then buf[j] = buf[j] + y * rise((j - first) / attack)
                else buf[j] = buf[j] + y * env; env = env * shrink end
                x, y = x * c - y * s, x * s + y * c
            end
            i, w = i + 16, w * k
            c, s = math.cos(w), math.sin(w)
        end
        x, y = x * env, y * env
    end
    for j = i, math.min(last, first + attack - 1) do
        buf[j] = buf[j] + y * rise((j - first) / attack)
        x, y = x * c - y * s, x * s + y * c
    end
    i = math.max(i, first + attack)
    if l.bow then
        -- The string falls away in an arc, not a line: add a little damping on each
        -- turn until the bow comes away. Same final level as an unbowed note.
        local n = math.floor(l.bow * rate)
        local fall = math.exp(math.log(SILENT / peak) / ((last - i + 1 - (n + 1) / 2) * n))
        for j = i, math.min(last, i + n - 1) do
            buf[j] = buf[j] + y
            x, y = x * c - y * s, x * s + y * c
            c, s = c * fall, s * fall
        end
        i = i + n
    else
        c, s = c * shrink, s * shrink
    end
    for j = i, last do
        buf[j] = buf[j] + y
        x, y = x * c - y * s, x * s + y * c
    end
end

-- { f, f2, glide, q, a, d, peak, seed }: noise through a band around f, which may glide to f2
local function noise(buf, rate, at, l)
    if not white then makeNoise() end
    local first, peak = math.floor(at * rate) + 1, l.peak
    local attack = math.max(1, math.floor(l.a * rate))
    local last = math.min(#buf, first + attack + math.floor(l.d * rate) - 1)
    assert(last - first < LONGEST, "too much noise")
    local shrink = math.exp(math.log(SILENT / peak) / (l.d * rate))
    local env = peak
    local from = l.seed * 2741 % (NOISE - LONGEST)
    local z1, z2, f = 0, 0, l.f
    local block = l.f2 and 64 or last - first + 1
    local k = l.f2 and (l.f2 / l.f) ^ (64 / (l.glide * rate)) or 1
    for i = first, last, block do
        local w = TWO_PI * math.min(f, rate * 0.45) / rate
        local alpha = math.sin(w) / (2 * l.q)
        local b, a1, a2 = alpha / (1 + alpha), -2 * math.cos(w) / (1 + alpha), (1 - alpha) / (1 + alpha)
        for j = i, math.min(last, i + block - 1) do
            local v = b * white[from]
            from = from + 1
            local out = v + z1
            z1, z2 = z2 - a1 * out, -v - a2 * out
            if j - first < attack then buf[j] = buf[j] + out * env * rise((j - first) / attack)
            else buf[j] = buf[j] + out * env; env = env * shrink end
        end
        if (i - first + block) <= (l.glide or 0) * rate then f = f * k end
    end
end

local function seconds(l)
    local long = (l.at or 0) + l.a + l.d
    if l.kind == "cluster" then return long + l.n * l.step end
    if l.send then return math.max(long, (l.at or 0) + ROOM.late + 1 / l.f + ROOM.a + (l.room or ROOM.d)) end
    return long
end

local function play(buf, rate, l)
    local at = l.at or 0
    if l.kind == "noise" then return noise(buf, rate, at, l) end
    if l.kind == "cluster" then
        -- Grains of l.notes, not of any pitch as in foley: here they are heard over a chord
        local rnd = random(l.seed)
        for i = 0, l.n - 1 do
            local f = l.notes[math.floor(rnd() * #l.notes) + 1]
            local peak = l.peak * (0.45 + 0.55 * rnd()) * (1 - 0.6 * i / l.n)
            tone(buf, rate, at + (i + 0.7 * rnd()) * l.step, { f = f, a = l.a, d = l.d, peak = peak })
        end
        return
    end
    tone(buf, rate, at, l)
    if l.send then
        local f = l.f2 or l.f
        local late = math.ceil(ROOM.late * f) / f
        local d = l.room or ROOM.d
        tone(buf, rate, at + late, { f = f, a = ROOM.a, bow = d * 0.31, d = d, peak = l.peak * l.send })
    end
end

-- The same thing struck once more, a little elsewhere: its partials answer differently, but it
-- stays in tune. Take 1 is as written.
local function struck(l, rnd)
    local new = {}
    for k, v in pairs(l) do new[k] = v end
    if l.kind == "noise" then
        new.f, new.seed = l.f * (0.90 + 0.20 * rnd()), l.seed + math.floor(1 + 90 * rnd())
        new.peak = l.peak * (0.85 + 0.30 * rnd())
    else
        new.d, new.peak = l.d * (0.90 + 0.20 * rnd()), l.peak * (0.75 + 0.50 * rnd())
    end
    return new
end

-- spec: a list of layers { kind = "tone" | "noise" | "cluster", at, a, d, peak, ... } in seconds, with
-- rate for a sound that needs less than Synth.RATE. Always the same samples for the same spec and
-- take, only as long as it needs to be, and at its loudest exactly as loud as peak.
function Synth.render(spec, peak, take)
    local rate, long = spec.rate or Synth.RATE, 0
    for _, l in ipairs(spec) do
        assert(l.kind == "tone" or l.kind == "noise" or l.kind == "cluster", "sounds are made of tones, noise and clusters")
        long = math.max(long, seconds(l))
    end
    local n = math.ceil(math.min(MAX_SECONDS, long) * rate) + 1
    local buf = {}
    for i = 1, n do buf[i] = 0 end
    local rnd = take and take > 1 and random(take)
    for _, l in ipairs(spec) do play(buf, rate, rnd and struck(l, rnd) or l) end
    -- End on exactly nothing, or there would be a click
    local fade, top = math.floor(0.004 * rate), 1e-6
    for i = math.max(1, n - fade), n do buf[i] = buf[i] * (n - i) / fade end
    for i = 1, n do
        local v = buf[i]
        if v < 0 then v = -v end
        if v > top then top = v end
    end
    local sd, k = love.sound.newSoundData(n, rate, 16, 1), (peak or 0.12) / top
    local set = sd.setSample
    for i = 1, n do set(sd, i - 1, buf[i] * k) end
    return sd
end

return Synth

-- Makes sounds out of tones and noise, so there are no sound files. The way a tone and a burst
-- of noise are made comes from foley.js (MIT license, https://github.com/eakbulut/foley).

local Synth = {}

local SAMPLE_RATE = 44100
local MAX_SAMPLES = math.floor(1.5 * SAMPLE_RATE)
local TWO_PI = math.pi * 2

local function make_rng(seed)
    local s = seed or 1
    return function()
        s = (s * 1664525 + 1013904223) % (2 ^ 32)
        return s / (2 ^ 32)
    end
end

-- Compute normalized biquad coefficients (Transposed Direct Form II).
-- Returns b0, b1, b2, a1, a2 (all divided by a0).
local function biquad_coeffs(ftype, freq, q)
    freq = math.max(20, math.min(freq, SAMPLE_RATE * 0.499))
    local w0    = TWO_PI * freq / SAMPLE_RATE
    local sw0   = math.sin(w0)
    local cw0   = math.cos(w0)
    local alpha = sw0 / (2 * math.max(0.01, q))
    local b0, b1, b2, a0, a1, a2
    if ftype == "bandpass" then
        b0 = alpha;       b1 = 0;           b2 = -alpha
        a0 = 1 + alpha;   a1 = -2 * cw0;   a2 = 1 - alpha
    elseif ftype == "lowpass" then
        b0 = (1 - cw0) / 2; b1 = 1 - cw0; b2 = (1 - cw0) / 2
        a0 = 1 + alpha;     a1 = -2 * cw0; a2 = 1 - alpha
    else -- highpass
        b0 = (1 + cw0) / 2; b1 = -(1 + cw0); b2 = (1 + cw0) / 2
        a0 = 1 + alpha;      a1 = -2 * cw0;   a2 = 1 - alpha
    end
    return b0/a0, b1/a0, b2/a0, a1/a0, a2/a0
end

local function render_tone(buf, layer)
    local at_i  = math.floor((layer.at or 0) * SAMPLE_RATE)
    local a     = layer.a or 0.004
    local d     = layer.d or 0.15
    local peak  = layer.peak or 0.18
    local f     = layer.f
    local f2    = layer.f2
    local glide = layer.glide or 0.06
    local wave  = layer.wave or "sine"

    -- decay exponent: peak * k^(n/d_samps) = 0.0001  →  k = (0.0001/peak)^(1/d_samps)
    local a_samps = math.floor(a * SAMPLE_RATE)
    local d_samps = math.floor(d * SAMPLE_RATE)
    local total   = a_samps + d_samps
    local log_f_ratio = (f2 and f > 0) and math.log(f2 / f) or 0
    local glide_samps = math.floor(glide * SAMPLE_RATE)

    local phase = 0
    for i = 0, total - 1 do
        local idx = at_i + i + 1
        if idx > MAX_SAMPLES then break end

        -- frequency with exponential glide
        local freq
        if f2 and i < glide_samps then
            freq = f * math.exp(log_f_ratio * i / glide_samps)
        else
            freq = f2 or f
        end

        -- envelope
        local env
        if i < a_samps then
            env = 0.0001 + (peak - 0.0001) * (i / a_samps)
        else
            local td = i - a_samps
            env = peak * math.exp(math.log(0.0001 / peak) * td / d_samps)
        end

        -- waveform
        local p = phase % 1
        local s
        if wave == "sine" then
            s = math.sin(p * TWO_PI)
        elseif wave == "triangle" then
            s = p < 0.5 and (4 * p - 1) or (3 - 4 * p)
        elseif wave == "square" then
            s = p < 0.5 and 1 or -1
        else -- sawtooth
            s = 2 * p - 1
        end

        buf[idx] = buf[idx] + s * env
        phase = phase + freq / SAMPLE_RATE
    end
end

-- rng: where the noise comes from
local function render_noise(buf, layer, rng)
    local at_i  = math.floor((layer.at or 0) * SAMPLE_RATE)
    local a     = layer.a or 0.002
    local d     = layer.d or 0.05
    local peak  = layer.peak or 0.15
    local ftype = layer.filter or "bandpass"
    local f     = layer.f or 2000
    local f2    = layer.f2
    local glide = layer.glide or 0.1
    local q     = layer.q or 1

    local a_samps     = math.floor(a * SAMPLE_RATE)
    local d_samps     = math.floor(d * SAMPLE_RATE)
    local total       = a_samps + d_samps
    local glide_samps = math.floor(glide * SAMPLE_RATE)
    local log_f_ratio = (f2 and f > 0) and math.log(f2 / f) or 0

    -- biquad state (Transposed Direct Form II)
    local b0, b1, b2, a1, a2 = biquad_coeffs(ftype, f, q)
    local z1, z2 = 0, 0
    local cur_f = f

    for i = 0, total - 1 do
        local idx = at_i + i + 1
        if idx > MAX_SAMPLES then break end

        -- update filter coefficients during glide
        if f2 and i <= glide_samps then
            local new_f = f * math.exp(log_f_ratio * i / glide_samps)
            if math.abs(new_f - cur_f) > 0.5 then
                cur_f = new_f
                b0, b1, b2, a1, a2 = biquad_coeffs(ftype, cur_f, q)
            end
        end

        -- white noise → biquad filter
        local x  = rng() * 2 - 1
        local y  = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y

        -- envelope
        local env
        if i < a_samps then
            env = 0.0001 + (peak - 0.0001) * (i / a_samps)
        else
            local td = i - a_samps
            env = peak * math.exp(math.log(0.0001 / peak) * td / d_samps)
        end

        buf[idx] = buf[idx] + y * env
    end
end

-- spec: a list of { kind = "tone" | "noise", at, a, d, peak, f, ... }. Always the same samples for the
-- same spec, only as long as it needs to be, and at its loudest exactly as loud as peak.
function Synth.render(spec, peak)
    local seconds = 0
    for _, l in ipairs(spec) do
        assert(l.kind == "tone" or l.kind == "noise", "sounds are made of tones and noise")
        seconds = math.max(seconds, (l.at or 0) + l.a + l.d)
    end
    local n = math.min(MAX_SAMPLES, math.ceil(seconds * SAMPLE_RATE) + 1)
    local buf = {}
    for i = 1, n do buf[i] = 0 end
    for i, l in ipairs(spec) do
        if l.kind == "tone" then render_tone(buf, l) else render_noise(buf, l, make_rng(l.seed or 7919 + i)) end
    end
    -- End on exactly nothing, or there would be a click
    local fade, top = math.floor(0.003 * SAMPLE_RATE), 0
    for i = 1, n do
        buf[i] = buf[i] * math.min(1, (n - i) / fade)
        top = math.max(top, math.abs(buf[i]))
    end
    local sd = love.sound.newSoundData(n, SAMPLE_RATE, 16, 1)
    for i = 1, n do sd:setSample(i - 1, buf[i] * (peak or 0.12) / math.max(top, 1e-6)) end
    return sd
end

return Synth

-- What the light costs. Numbers go to the console and to <folder>/numbers-<backend>.txt.
-- GPU time: on OpenGL with timestamps of the card itself. On Vulkan LÖVE records everything and hands it over when
-- something is read back, so the time from there until the answer comes is what the card needed; what an empty round
-- trip takes is subtracted. Each value is the median of ROUNDS rounds of REPEAT times the same work, because a
-- single pass is too short and the card would slow down in between.
-- CPU time: without the JIT compiler, as on an iPhone, but on this computer.

local ROUNDS, REPEAT = 15, 60
local SCALE = 1179 / 390                -- pixels per point: 1179 x 2551 of them

return function(L, folder)
    local Light, Solver = L.Light, require "game.solver"
    local backend = love.graphics.getRendererInfo()
    local out = {}
    local function say(...)
        local line = string.format(...)
        out[#out + 1] = line
        print(line)
    end
    local function median(list) table.sort(list); return list[math.floor(#list / 2) + 1], list[1], list[#list] end

    -- ── Clocks ──
    local pixel = love.graphics.newCanvas(1, 1, { dpiscale = 1 })
    local function wait()
        love.graphics.push("all"); love.graphics.reset(); love.graphics.setCanvas(pixel); love.graphics.clear(0, 0, 0); love.graphics.pop()
        love.graphics.readbackTexture(pixel)
    end
    local gpu
    if backend:find("OpenGL") then
        local ffi = require "ffi"
        ffi.cdef [[ void* wglGetProcAddress(const char*); ]]
        local wgl = ffi.load("opengl32")
        local function get(name, kind) return ffi.cast(kind, wgl.wglGetProcAddress(name)) end
        local gen = get("glGenQueries", "void(__stdcall*)(int, unsigned int*)")
        local stamp = get("glQueryCounter", "void(__stdcall*)(unsigned int, unsigned int)")
        local read = get("glGetQueryObjectui64v", "void(__stdcall*)(unsigned int, unsigned int, uint64_t*)")
        local ids, a, b = ffi.new("unsigned int[2]"), ffi.new("uint64_t[1]"), ffi.new("uint64_t[1]")
        gen(2, ids)
        function gpu(fn)
            love.graphics.flushBatch(); stamp(ids[0], 0x8E28)
            fn()
            love.graphics.flushBatch(); stamp(ids[1], 0x8E28)
            wait()
            read(ids[0], 0x8866, a); read(ids[1], 0x8866, b)
            return tonumber(b[0] - a[0]) / 1e6
        end
    else
        function gpu(fn)
            wait()
            fn()
            love.graphics.flushBatch()
            local t = love.timer.getTime()
            wait()
            return (love.timer.getTime() - t) * 1000
        end
    end
    local function measure(fn, times)
        times = times or REPEAT
        local all, empty = {}, {}
        for r = 1, ROUNDS do
            empty[r] = gpu(function() end)
            all[r] = gpu(function() for _ = 1, times do fn() end end)
        end
        local none = median(empty)
        local mid, least, most = median(all)
        return math.max(0, mid - none) / times, math.max(0, least - none) / times, math.max(0, most - none) / times
    end
    local function row(name, fn, times)
        local mid, least, most = measure(fn, times)
        say("  %-46s %8.4f ms   (%.4f to %.4f)", name, mid, least, most)
        return mid
    end

    say("%s", table.concat({ love.graphics.getRendererInfo() }, " | "))
    local limits, f = love.graphics.getSystemLimits(), love.graphics.getSupported()
    say("glsl4 %s, texels per cell %d, threadgroups %s, storage buffer %s", tostring(f.glsl4), Light.TEXELS, limits.threadgroupsx, limits.shaderstoragebuffersize)

    -- ── Start-up: before anything else has compiled them ──
    say("\nCompiling, ms (this computer, driver cache may help)")
    for _, name in ipairs({ "c_near", "f_near", "floor", "rim", "c_glow", "glow_floor", "glow_rim", "c_scene", "c_cascade", "c_together" }) do
        local t = love.timer.getTime()
        Light.shader(name)
        say("  %-46s %8.1f", name, (love.timer.getTime() - t) * 1000)
    end

    -- ── GPU ──
    for _, name in ipairs({ "44", "30", "sandbox" }) do
        Light.use("today"); Light.strength = 1
        L.go(name)
        local view = L.view()
        say("\nScene %s, GPU", name)
        local kinds, times = { "today" }, { today = {} }
        for _, method in ipairs({ "near", "near_f", "room", "room_f", "glow", "far", "far_f" }) do
            Light.use(method)
            local bytes, w, h = Light.memory(view)
            Light.make(view)
            row(("%-7s map %d x %d, %.1f MB"):format(method, w, h, bytes / 1048576), function() Light.make(view, "spread") end)
            if method == "room" or method == "near" or method == "glow" then
                for _, k in ipairs({ method, method .. "+" }) do kinds[#kinds + 1] = k; times[k] = {} end
            end
        end
        for r = 1, 41 do
            for _, kind in ipairs(kinds) do
                Light.use(kind:match("^%a+")); Light.always = kind:find("+", 1, true) and true or false
                L.paint(SCALE)                        -- a map of this kind is there
                times[kind][r] = (gpu(function() for _ = 1, 8 do L.paint(SCALE) end end) - gpu(function() end)) / 8
            end
        end
        Light.always = false
        local base
        for _, kind in ipairs(kinds) do
            table.sort(times[kind])
            local q1, mid = times[kind][11], times[kind][21]
            base = base or { q1, mid }
            say("  whole picture %-6s  quarter %.4f, median %.4f ms; more than today: %+.4f, %+.4f", kind, q1, mid, q1 - base[1], mid - base[2])
        end
    end

    -- ── CPU ──
    if jit then jit.off(); jit.flush() end
    local function cpu(name, fn, times)
        times = times or 200
        local all = {}
        for r = 1, 9 do
            collectgarbage(); collectgarbage("stop")
            local t = love.timer.getTime()
            for _ = 1, times do fn() end
            all[r] = (love.timer.getTime() - t) * 1000 / times
            collectgarbage("restart")
            love.graphics.flushBatch(); wait()
        end
        local mid = median(all)
        say("  %-46s %8.4f ms", name, mid)
        return mid
    end
    say("\nHow often a running board needs a new map, in 20 s at 60 pictures a second")
    for _, look in ipairs({ "room", "glow" }) do for _, name in ipairs({ "12", "21", "30", "40", "43", "44", "45", "50", "sandbox" }) do
        Light.use(look)
        L.go(name)
        L.paint(1)
        local before = Light.updates
        for _ = 1, 1200 do L.step(); L.paint(1) end
        say("  %s, scene %-8s %5.1f %% of the pictures", look, name, (Light.updates - before) / 12)
    end end

    say("\nCPU, no JIT, this computer")
    for _, name in ipairs({ "44", "sandbox" }) do
        Light.use("today")
        L.go(name)
        local view = L.view()
        say(" scene %s: %d stretches of beam", name, (function() local n = 0; for _, b in pairs(view.beams) do if b.r + b.g + b.b > 0.012 then n = n + 1 end end; return n end)())
        cpu("draw, today", function() L.paint(1) end, 40)
        love.graphics.origin()
        love.graphics.push("all"); love.graphics.setCanvas(L.canvas(1))
        cpu("of that the beams and their glow", function() Light.original.drawBeams(view) end, 40)
        love.graphics.pop()
        local grid = view.grid:toLayout()
        cpu("solver, new board (compile and light)", function() Solver.compile(grid) end, 40)
        local machine = Solver.compile(grid)
        cpu("solver, one step of a running board", function() machine:step(1 / 60) end, 200)
        for _, method in ipairs({ "near", "room", "glow" }) do
            Light.use(method)
            Light.make(view)
            cpu(method .. ": new map", function() Light.make(view) end, 40)
            cpu(method .. ": draw, light has not changed", function() L.paint(1) end, 40)
        end
    end

    -- ── How long the CPU waits for an answer from a compute shader: what a solver on the GPU would cost at least ──
    if f.glsl4 then
        local buffer = love.graphics.newBuffer("float", 1024, { shaderstorage = true })
        local s = love.graphics.newComputeShader([[
layout(local_size_x = 64) in;
buffer Data { float data[]; };
void computemain() { data[gl_GlobalInvocationID.x] += 1.0; }]])
        s:send("Data", buffer)
        local all = {}
        for i = 1, 300 do
            local t = love.timer.getTime()
            love.graphics.dispatchThreadgroups(s, 16)
            love.graphics.readbackBuffer(buffer)
            all[i] = (love.timer.getTime() - t) * 1000
        end
        local mid, least, most = median(all)
        say("\nA tiny compute shader and its answer: %.3f ms (%.3f to %.3f), with nothing else for the card to do", mid, least, most)
    end

    if folder then
        local file = assert(io.open(folder .. "/numbers-" .. backend:lower() .. "-" .. Light.TEXELS .. ".txt", "w"))
        file:write(table.concat(out, "\n"), "\n")
        file:close()
    end
end

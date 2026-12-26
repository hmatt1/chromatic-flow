package.path = "./?.lua;./spec/?.lua;" .. package.path
io.stdout:setvbuf("no")
-- Simple test runner for busted-style specs
local passed = 0
local failed = 0
local current_describe = ""

local function out(msg)
    print(msg or "")
    io.stdout:flush()
end

local describe_stack = {}

function _G.describe(name, fn)
    current_describe = name
    local parent_before_each = #describe_stack > 0 and describe_stack[#describe_stack].before_each or nil
    table.insert(describe_stack, { name = name, before_each = parent_before_each })
    out("\n--- " .. name .. " ---")
    fn()
    table.remove(describe_stack)
end

function _G.before_each(fn)
    if #describe_stack > 0 then
        describe_stack[#describe_stack].before_each = fn
    end
end

function _G.it(name, fn)
    local active_before_each = #describe_stack > 0 and describe_stack[#describe_stack].before_each or nil
    if active_before_each then pcall(active_before_each) end
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        out("  ✓ " .. name)
    else
        failed = failed + 1
        out("  ✗ " .. name .. "\n    " .. tostring(err))
    end
end

local old_assert = assert
local assert_table = setmetatable({
    equal = function(expected, actual)
        if expected ~= actual then
            error("Expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
        end
    end,
    not_equal = function(expected, actual)
        if expected == actual then
            error("Expected " .. tostring(expected) .. " to not equal " .. tostring(actual), 2)
        end
    end,
    is_true = function(val)
        if val ~= true then
            error("Expected true, got " .. tostring(val), 2)
        end
    end,
    is_false = function(val)
        if val ~= false then
            error("Expected false, got " .. tostring(val), 2)
        end
    end,
    is_nil = function(val)
        if val ~= nil then
            error("Expected nil, got " .. tostring(val), 2)
        end
    end,
    is_not_nil = function(val)
        if val == nil then
            error("Expected non-nil value", 2)
        end
    end,
    truthy = function(val)
        if not val then
            error("Expected truthy, got " .. tostring(val), 2)
        end
    end,
    falsy = function(val)
        if val then
            error("Expected falsy, got " .. tostring(val), 2)
        end
    end,
    same = function(a, b)
        if type(a) == "table" and type(b) == "table" then
            for k, v in pairs(a) do if b[k] ~= v then error("Mismatch at " .. tostring(k) .. ": expected " .. tostring(v) .. ", got " .. tostring(b[k]), 2) end end
            for k, v in pairs(b) do if a[k] ~= v then error("Mismatch at " .. tostring(k) .. ": expected " .. tostring(v) .. ", got " .. tostring(b[k]), 2) end end
        elseif a ~= b then
            error("Expected " .. tostring(a) .. " == " .. tostring(b), 2)
        end
    end,
}, {
    __call = function(_, cond, msg)
        if not cond then
            error(msg or "assertion failed!", 2)
        end
        return cond
    end
})
_G.assert = assert_table

local spec_files = _G.SPEC_FILE and { _G.SPEC_FILE } or {
    "spec/aabb_spec.lua",
    "spec/debounce_queue_spec.lua",
    "spec/ring_buffer_spec.lua",
    "spec/table_utils_spec.lua",
    "spec/hitbox_spec.lua",
    "spec/agent_model_spec.lua",
    "spec/agent_scene_spec.lua",
    "spec/template_manager_spec.lua",
    "spec/template_editor_spec.lua",
    "spec/clay_spec.lua",
    "spec/demo_shader_star_spec.lua",
    "spec/loop_model_spec.lua",
    "spec/server_agent_spec.lua",
    "spec/server_loops_spec.lua",
    "spec/touch_handler_spec.lua",
    "spec/chromatic_camera_spec.lua",
    "spec/chromatic_gestures_spec.lua",
    "spec/chromatic_flow_drag_spec.lua",
    "spec/chromatic_levels_spec.lua",
    "spec/chromatic_sounds_spec.lua",
    "spec/chromatic_renderer_spec.lua",
    "spec/loop_detail_keyboard_spec.lua",
    "spec/loop_scene_keyboard_spec.lua",
    "spec/create_loop_scene_spec.lua",
    "spec/text_spec.lua",
    "spec/surface_spec.lua",
    "spec/button_spec.lua",
    "spec/gesture_hint_strip_spec.lua",
}

for _, file in ipairs(spec_files) do
    out("\n--- FILE: " .. file .. " ---")
    local f, err = loadfile(file)
    if not f then
        out("Failed to load " .. file .. ": " .. tostring(err))
        failed = failed + 1
    else
        local ok, exec_err = pcall(f)
        if not ok then
            out("Error running " .. file .. ": " .. tostring(exec_err))
            failed = failed + 1
        end
    end
end

out(string.format("\n==============================\nPassed: %d, Failed: %d\n==============================", passed, failed))
if failed > 0 then os.exit(1) end

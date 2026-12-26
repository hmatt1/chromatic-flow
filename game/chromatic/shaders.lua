-- The two shaders of Chromatic Flow. Each is compiled the first time it is needed. If a
-- phone can't, get() returns nil and the piece is drawn in a plainer way instead.

local Shaders = {}

local CODE = {}

-- Light filling the glass of a booster like a liquid. Drawn on a glass mesh, in cells.
-- up points from the far side of the glass to the bolt; level is how full it is, 0 to 1.
CODE.fill = [[
varying vec2 at;

#ifdef VERTEX
vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    at = vertex_position.xy;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec2 up;
uniform float level;

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    float along = dot(at, up);
    float across = dot(at, vec2(-up.y, up.x));
    // 0 at the bottom of the glass, 1 just under the cap; it creeps up the sides a little
    float d = (along + 0.35) / 0.55 - 0.9 * across * across;
    float top = mix(-0.10, 1.10, level);
    float fill = 1.0 - smoothstep(top - 0.07, top + 0.07, d);
    float surface = exp(-pow((d - top + 0.07) / 0.09, 2.0)) * (1.0 - smoothstep(0.85, 1.0, level));
    color.rgb *= 1.0 + 0.9 * surface;
    color.a *= fill;
    return color;
}
#endif
]]

-- Heat in the groove of a steel wall. Texture coordinates run across the groove, -1 to 1.
-- Each spot is x, y and strength of light landing nearby, in cells; tints are their colours.
CODE.heat = [[
varying vec2 at;

#ifdef VERTEX
vec4 position(mat4 transform_projection, vec4 vertex_position)
{
    at = vertex_position.xy;
    return transform_projection * vertex_position;
}
#endif

#ifdef PIXEL
uniform vec3 spots[6];
uniform vec3 tints[6];

vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords)
{
    vec3 sum = vec3(0.0);
    float heat = 0.0;
    for (int i = 0; i < 6; i++)
    {
        vec2 away = (at - spots[i].xy) / 0.62;
        float h = spots[i].z * exp(-dot(away, away));
        sum += tints[i] * h;
        heat += h;
    }
    float x = abs(texture_coords.x);
    float line = 1.0 - smoothstep(0.24, 0.40, x);
    float halo = 0.38 * (1.0 - x) * (1.0 - x);
    color.rgb *= sum / max(heat, 0.001);
    color.a *= min(1.0, heat) * max(line, halo);
    return color;
}
#endif
]]

local compiled = {}
function Shaders.get(name)
    if compiled[name] == nil then
        local ok, shader = pcall(function() return love.graphics.newShader(CODE[name]) end)
        compiled[name] = ok and shader or false
        if not ok and love.graphics.newShader then print("[Chromatic Flow] no " .. name .. " shader: " .. tostring(shader)) end
    end
    return compiled[name] or nil
end

return Shaders

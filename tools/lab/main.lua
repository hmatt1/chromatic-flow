-- For making levels. From the root of the repo, with LuaJIT if possible, it is much faster:
--
--   lua tools/lab/main.lua check                        does every solution work, and how bright is it?
--   lua tools/lab/main.lua check search <id> <nodes>    all solutions of a level, and any with fewer pieces
--   lua tools/lab/main.lua spare <id> <nodes>           what do spare pieces do to a level?
--   lua tools/lab/main.lua lesson <id> <nodes> [spare]  can spare Mirrors get around what it teaches?
--   lua tools/lab/main.lua audit                        is every Prism and Orb used for what it is for?
--   lua tools/lab/main.lua series <id> <secs> <step>    the light at every ring over time
--   lua tools/lab/main.lua gen ...                      random boards worth a look; see gen.lua
--
-- sim.lua is a quick tracer of its own for the search. It leaves out what changes over time, so
-- levels with flashing rings can't be searched.

package.path = "./?.lua;./tools/lab/?.lua;" .. package.path
love = love or { graphics = {} }
local what = arg[1] or "check"
arg[1] = what
require(what)(arg)
-- For making levels. From the root of the repo, with LuaJIT if possible, it is much faster:
--
--   lua tools/lab/main.lua check                        does every solution work, and how bright is it?
--   lua tools/lab/main.lua check search <id> <nodes>    all solutions of a level, and any with fewer pieces
--   lua tools/lab/main.lua spare <id> <nodes>           what do spare pieces do to a level?
--   lua tools/lab/main.lua lesson <id> <nodes> [spare]  can spare Mirrors get around what it teaches?
--   lua tools/lab/main.lua paths <id> [extra] [show]     every solution of a level with only Mirrors, and who shares or crosses
--   lua tools/lab/main.lua machines <id> ...            the same search for boards that change over time; see machines.lua
--   lua tools/lab/main.lua back <id> [nodes]            every answer of a level that stands still, from the rings backwards
--   lua tools/lab/main.lua answers [most]               makes game/answers_data.lua, for the hints; see answers.lua
--   lua tools/lab/main.lua room <id> <squares>          does it stay the same with more room around it? see room.lua
--   lua tools/lab/main.lua lift <id> <squares>          for a Block that is put there and taken off again; see lift.lua
--   lua tools/lab/main.lua moves <id>                   where the order counts: how many moves, and how many ways; see moves.lua
--   lua tools/lab/main.lua endless ...                  makes and checks the endless puzzles, and rates levels; see endless.lua
--   lua tools/lab/main.lua audit                        is every Prism and Orb used for what it is for?
--   lua tools/lab/main.lua series <id> <secs> <step>    the light at every ring over time
--   lua tools/lab/main.lua blink <id> ["x,y piece ..."]  how evenly a ring gets its two colors in turn
--   lua tools/lab/main.lua gen ...                      random boards worth a look; see gen.lua
--
-- sim.lua is a quick tracer of its own for the search. It leaves out what changes over time, so
-- levels with flashing rings are for machines.lua.

package.path = "./?.lua;./tools/lab/?.lua;" .. package.path
love = love or { graphics = {} }
local what = arg[1] or "check"
arg[1] = what
require(what)(arg)
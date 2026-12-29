-- TRIAL: ten new levels to try on a phone, as a chapter of their own behind the others, open from the start. What comes of them is in
-- docs/ideas.md. main.lua asks for this before anything else, so tests and tools only know the 50. To take it out: this file, spec/trial_spec.lua, the line in main.lua, and
-- what says TRIAL in level_book.lua.
--
-- Not one can be solved with one piece, but the two that are about doing things one after the other.
-- first: the idea most people will have first, and why it fails. idea: what the first hint shows, from here or snippets.lua.
-- steps: where the order counts, a piece, and the glass that has to hold a color before it goes on, see Answers.step

local List = require "game.levels"
local Trial = { CHAPTER = "Glass" }

-- The same board as One too many: it is too good to be the 43rd
local function three() for _, l in ipairs(List.LEVELS) do if l.id == "toomany" then return l.map end end end

Trial.LEVELS = {

{ id = "g_white", name = "White turns", idea = "dye",
  learn = "The color on the glass decides what white becomes.",
  first = "Blue is right there: one Mirror, and white turns blue. The ring wants red.",
  map = [[
    B>   .    .    .    .    .    .
    .    .    .    ?/   .    .    ?\
    .    .    .    .    .    .    .
    W>   .    .    +WN  .    *R>  .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    R^
  ]] },

{ id = "g_culprit", name = "The culprit is useful", idea = "wash", give = { MIRROR = 2, WALL = 1 },
  learn = "What holds one beam back is what the other one needs.",
  first = "Green stops red, so stop green with the Block. Then nothing makes yellow green.",
  map = [[
    .    .    Gv   .    .    Rv   .    .
    .    .    .    .    .    .    .    .
    .    .    ?\   .    .    ?\   .    .
    .    .    .    .    .    .    .    .
    R>   .    +WNG .    .    .    .    *R>
    .    .    .    .    .    .    .    .
    Y>   .    .    .    .    +WNR .    *G>
    .    .    .    .    .    .    .    .
  ]] },

{ id = "g_chain", name = "Hold back what holds you back", idea = "chain", give = { MIRROR = 2, WALL = 1 },
  learn = "Stop the light that stops your light.",
  first = "Help blue. But it stands wall to wall with what holds it back, and nothing gets in between.",
  map = [[
    .    .    Bv   .    .    .
    .    ?/   .    .    .    ?\
    G>   +WN  +NW  .    .    .
    .    .    *Bv  .    .    .
    .    .    .    .    .    .
    .    .    .    .    .    R^
  ]] },

{ id = "g_orange", name = "Twice red, once green", idea = "double",
  learn = "An Orb adds light up, and how much of each makes the color.",
  first = "The Orb where red and green cross. That is yellow.",
  map = [[
    .    .    .    Gv   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    R>   .    .    ?@E  .    .    *O>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    R>   .    ?/   .    .    .
  ]] },

{ id = "g_common", name = "Green out of nowhere", idea = "common", give = { MIRROR = 1, BOOSTER = 1, ORB = 1 },
  learn = "An Orb gives all of both. Glass lets through only what both have.",
  first = "Mix them in the Orb, as in the last level. That is nearly white.",
  map = [[
    C>   .    .    ?\   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    Y>   .    .    ?+WN .    .    *G>
    .    .    .    .    .    .    .
  ]] },

{ id = "g_word", name = "A word for yourself", idea = "opens",
  learn = "Half of a beam can open the way for the other half.",
  first = "Lead red to the glass. Then the glass is right, and there is no red left to go through.",
  map = [[
    .    .    .    .    .    .
    R>   ?@ES .    +WSG *R>  .
    .    .    G>   @N   .    .
    .    ?\   .    ?/   .    .
    .    .    .    .    .    .
  ]] },

{ id = "g_remember", name = "It remembers", idea = "keep",
  learn = "Glass alone forgets. White light that shines on its own glass keeps filling it with the last color it was shown.",
  first = "The Mirror in the corner leads the beam to the ring. It is white.",
  steps = { { "3,5 /", "3,2 B" } },
  map = [[
    .    .    .    .    .    .    .
    W>   .    +WS  @ES  .    ?\   .
    .    .    @N   /    .    .    .
    .    .    .    .    .    *Bv  .
    B>   .    .    .    .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "g_lock", name = "The lock", idea = "lock",
  learn = "What light remembers that feeds its own glass can open the way to another.",
  first = "Show it blue, as before. But green stands in the way, and it comes out green.",
  steps = { { "3,6 /", "3,2 R" }, { "2,4 /", "7,3 B" } },
  map = [[
    .    .    .    .    Gv   .    .    .    .
    .    W>   +WSG @ES  +NW  .    .    .    .
    .    #    @N   /    .    W>   +WSG @ES  ?\
    .    .    .    .    +WN  .    @N   /    .
    .    .    .    .    .    .    .    .    *Bv
    R>   .    .    .    .    .    .    .    .
    .    B^   .    .    .    .    .    .    .
  ]] },

{ id = "g_three", name = "One too many", idea = "four", spare = { BOOSTER = 1 }, flashes = 2,
  learn = "Three that hold each other back never come to rest. Four do.",
  first = "Four beams cross in four squares, and there are four Boosts. They come to rest, and it is still.",
  map = three() },

{ id = "g_stays", name = "It stays", idea = "keep", flashes = 2,
  learn = "Light that feeds its own glass remembers, and turns a beat into light that stays, and the machine goes on.",
  first = "Dye white with the beat. Then it blinks as well.",
  map = [[
    .    .    .    *R^~ .    Gv   .    .
    .    R>   +WS  @EN  .    +NW  .    .
    .    .    .    .    .    @SE  .    .
    .    .    .    .    .    .    .    .
    .    .    \    .    @WS  +EN  B<   .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    ?@S  ?\   .    .
    .    .    .    W>   ?+WN ?@NE .    *B>
    .    .    .    .    .    .    .    .
  ]] },
}

-- Small machines for the first hint: the idea, in other colors and another shape. See snippets.lua
Trial.SNIPPETS = {
-- White takes the color its glass is shown
dye = { acts = { "put 4,1" }, hold = 1.3, map = [[
    G>   .    .    ?\   .    .    .
    W>   .    .    +WN  .    .    *G>
    .    .    .    .    .    .    .   ]] },
-- One of each is magenta. A second blue makes it violet
double = { acts = { "put 4,3" }, map = [[
    .    .    .    Rv   .    .    .
    *V<  .    .    @W   .    .    B<
    .    .    .    ?B^  .    .    .   ]] },
-- Magenta and cyan have only blue in common
common = { acts = { "put 4,1" }, hold = 1.3, map = [[
    C>   .    .    ?\   .    .    .
    M>   .    .    +WN  .    .    *B>
    .    .    .    .    .    .    .   ]] },
-- It was shown red for a moment, and stays red
keep = { acts = { "put 1,2", "take 1,2" }, hold = 1.5, map = [[
    W>   .    +WS  @ES  .    .    *R>
    ?R>  .    @N   /    .    .    .
    .    .    .    .    .    .    .   ]] },
-- What it remembers opens the way for another beam, or keeps it shut
lock = { acts = { "put 1,2", "take 1,2" }, hold = 1.6, map = [[
    W>   .    +WSR @ES  .    \    .    .
    ?B>  .    @N   /    .    .    .    .
    B>   .    .    .    .    +WN  .    *B>   ]] },
}

-- Puts them behind the others. Before level_book.lua is read for the first time
function Trial.install()
    if List.TRIAL then return end
    List.CHAPTERS[#List.CHAPTERS + 1] = Trial.CHAPTER
    List.TRIAL = #List.CHAPTERS
    for _, level in ipairs(Trial.LEVELS) do List.LEVELS[#List.LEVELS + 1] = level end
    local Snippets = require "game.snippets"
    for name, def in pairs(Trial.SNIPPETS) do def.id = name; Snippets.LIST[name] = def end
    for _, level in ipairs(Trial.LEVELS) do Snippets.OF[level.id] = level.idea end
end

return Trial
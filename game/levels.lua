-- The levels. How to read a map is at the top of level_book.lua.
--
-- Players see a number, a board and a few pieces, and nothing else: the board has to say what
-- it wants, and trying things out has to show how it works. learn is for us: the one thing
-- this level is there for, a new idea or a known one with a twist. If a level has none, it shouldn't be here. What the first hint
-- of a level shows is in snippets.lua. name is only for talking about a level; it is never shown.
--
-- Spare pieces are there for another idea, or as a trap. If they only allow the same idea with a
-- detour, leave them out (V4 in docs/rules.md; many levels still have such ones). The first level
-- about something stays tight, and so does one where a Mirror would get around the idea;
-- tools/lab/main.lua lesson tells.
--
-- Chapters are about ideas, not pieces:
--   Light     what can light do?
--   Color     what is a color made of?
--   Glass     what does glass let through?
--   Memory    what does light remember?
--   Machines  what does a board do by itself?
-- Each has the same arc: an idea is met, then it does something one didn't expect, then the first thing one tries fails, and the last level is what all of it was for.

local Levels = {}

Levels.CHAPTERS = { "Light", "Color", "Glass", "Memory", "Machines" }

Levels.LEVELS = {

-- ── Light ─────────────────────────────────────────────────────────────────────

{ id = "first", name = "First light",
  learn = "A Mirror turns a beam. The ring is open on one side.",
  map = [[
    .    .    .    .    .    .
    .    .    .    *R^  .    .
    .    .    .    .    .    .
    .    .    .    .    .    .
    .    .    .    .    .    .
    R>   .    .    ?/   .    .
    .    .    .    .    .    .
  ]] },

-- As it comes out of the tray an Orb has its points up and to the right: put it where the two meet, and both rings are lit. Nothing has to be set yet
{ id = "mix", name = "Mix",
  learn = "Where two colors meet in an Orb they become a new one.",
  map = [[
    .    .    .    .    .    .
    .    .    .    *Y^  .    .
    .    .    .    .    .    .
    .    .    .    .    .    .
    R>   .    .    ?@NE .    *Y>
    .    .    .    .    .    .
    .    .    .    .    .    .
    .    .    .    G^   .    .
  ]] },

-- Whoever leads green to its ring sets red free as well, and sees it break through
{ id = "held", name = "Held back",
  learn = "Light can hold other light back, in glass. Take it away, and the other one gets through.",
  map = [[
    .    .    .    Gv   .    .
    .    .    .    .    .    .
    .    .    .    .    .    .
    *G<  .    .    ?/   .    .
    .    .    .    .    .    .
    .    .    .    .    .    .
    R>   .    .    +WNG .    *R>
    .    .    .    .    .    .
  ]] },

{ id = "sides", name = "Both sides",
  learn = "A Mirror works on both sides.",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    *M^  .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    G>   .    .    ?\   .    .    M<
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    *Gv  .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "again", name = "The same Mirror again",
  learn = "One beam can meet the same Mirror twice, once on each side.",
  map = [[
    .    .    .    .    .    .
    .    .    ?/   .    ?\   .
    .    .    .    .    .    .
    .    .    .    .    .    .
    .    G>   /    .    ?/   .
    .    .    *Gv  .    .    .
    .    .    .    .    .    .
  ]] },

-- Green is right there: one Mirror, and yellow comes out green
{ id = "dye", name = "Only its own",
  learn = "The color on the glass decides what gets through: out of yellow it can take green, or red.",
  map = [[
    G>   .    .    .    .    .    .
    .    .    .    ?/   .    .    ?\
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    Y>   .    .    +WN  .    *R>  .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    R^
  ]] },

{ id = "share", name = "Share",
  learn = "An Orb shares a beam between its arrows. Its sides can be changed.",
  map = [[
    .    .    .    .    .    .
    .    .    .    *R^  .    .
    .    .    .    .    .    .
    .    .    .    .    .    .
    R>   .    .    ?@NS .    .
    .    .    .    .    .    .
    .    .    .    .    .    .
    .    .    .    *Rv  .    .
    .    .    .    .    .    .
  ]] },

{ id = "loop", name = "Around the back",
  learn = "What comes out of an Orb can come back to a Mirror from behind: one Mirror for the way in and for the way out.",
  map = [[
    .    .    .    .    .    .    .
    .    .    *Y^  .    .    .    .
    .    .    .    .    .    .    .
    ?/   .    ?@NW .    .    .    G<
    .    .    .    .    .    .    .
    ?\   .    \    .    .    .    R<
    .    .    .    .    .    .    .
    .    .    *Yv  .    .    .    .
    .    .    .    .    .    .    .
  ]] },

-- Leading green to its ring is the first idea. There is only one way in, and red is in it
{ id = "welcome", name = "Its own color",
  learn = "What glass holds back gets through once the color of the glass is mixed into it.",
  map = [[
    .    .    .    *G^  .    .
    .    .    .    .    .    .
    .    .    .    +SE  .    G<
    .    .    .    .    .    .
    .    .    .    .    .    .
    .    .    ?/   ?@NW .    G<
    .    .    .    .    .    .
    *Y<  .    ?/   R^   .    .
  ]] },

-- Red and green come about as far, or their yellow would look orange
{ id = "friend", name = "In the way, and wanted",
  learn = "What holds a beam back can be just what it is missing.",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    Gv   .    .    .
    .    .    .    ?\   .    ?\   .
    .    .    .    .    .    .    .
    R>   .    .    +WNG .    ?@ES *Y>
    .    .    .    .    .    .    .
    .    .    .    .    .    *Yv  .
    .    .    .    .    .    .    .
  ]] },

-- ── Color ─────────────────────────────────────────────────────────────────────

-- A Prism is there to split light: at least two of the colors it takes apart must be needed.
-- With a single color going in it would only be a Mirror in disguise. The tests check this.

-- Half of the blue one is as much as there is of red and of green in the yellow one, and the ways are as long: so it is white and not nearly
{ id = "enough", name = "Two are enough", spare = { MIRROR = 2 },
  learn = "Yellow is red and green already: blue is all it takes to make it white.",
  map = [[
    .    .    .    .    .    .    .
    .    .    *B^  .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    B>   .    ?@NE .    ?@E  .    *W>
    .    .    .    .    .    .    .
    .    .    Y>   .    ?/   .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "g_orange", name = "Twice red, once green",
  learn = "An Orb adds light up, and how much of each makes the color.",
  map = [[
    .    .    .    Gv   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    R>   .    .    ?@E  .    .    *O>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    R>   .    ?/   .    .    .
  ]] },

{ id = "common", name = "In common", spare = { MIRROR = 2 },
  learn = "Two different mixes can need the same color.",
  map = [[
    .    *C^  .    Bv   .    *M^  .
    .    .    .    .    .    .    .
    .    ?@N  .    ?@EW .    ?@N  .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    G^   .    .    .    R^   .
  ]] },

{ id = "rainbow", name = "Taken apart",
  learn = "A Prism takes light apart: every color in it leaves by its own way.",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    .    *R^  .    .
    .    .    .    .    .    .    .
    W>   .    .    .    ?%W  .    *G>
    .    .    .    .    .    .    .
    .    .    .    .    *Bv  .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "apart", name = "Both ways",
  learn = "One half of a mix goes to its ring, and the other half is taken apart again.",
  map = [[
    .    .    .    Bv   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    ?/   .    .    *B>  .
    *G<  .    ?%E  ?@EW .    .    *C>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    G^   .    .    .
  ]] },

{ id = "snow", name = "What is missing",
  learn = "What one mix lacks can be taken out of another one.",
  map = [[
    .    .    Mv   .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    *W<  .    .    .    ?\   .    .
    ?/   .    ?%S  .    ?@NE .    *W>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    *Rv  .    M^   .    Y^   .    .
  ]] },

{ id = "behind", name = "From the other side", spare = { MIRROR = 2 },
  learn = "A Prism always sends its colors the same way round: to swap two of them, light has to come from the other side.",
  map = [[
    .    .    .    .    .    .
    .    .    .    .    .    .
    .    .    .    *B^  .    .
    .    .    .    ?%E  .    ?\
    M>   .    .    .    .    ?/
    .    .    .    .    .    .
    .    .    .    *Rv  .    .
    .    .    .    .    .    .
  ]] },

{ id = "crossroads", name = "Crossroads", spare = { MIRROR = 3 },
  learn = "One corner can serve a mix and a color.",
  map = [[
    .    .    .    *M^  .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    /    ?@NW .    .    R<
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    *M<  .    ?/   ?\   .    .    B<
    .    .    .    G^   .    .    .
    .    .    *Gv  .    .    .    .
  ]] },

{ id = "more", name = "One of them twice",
  learn = "A color can be taken out of a mix and put back into it: then there is more of it.",
  map = [[
    .    .    Rv   .    .    .    .
    .    .    .    .    .    .    .
    G>   .    ?@ES .    ?\   .    .
    .    .    ?%N  .    @E   .    *O>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    *Gv  .    .    .    .
  ]] },

{ id = "everything", name = "All out of white", spare = { MIRROR = 2 },
  learn = "Everything is in white, orange too: red with half as much green.",
  map = [[
    .    .    .    .    .    .
    .    ?/   .    ?@E  .    *O>
    .    .    .    .    .    .
    W>   ?%W  .    ?@NE .    *G>
    .    .    .    .    .    .
    .    *Bv  .    .    .    .
    .    .    .    .    .    .
  ]] },

-- ── Glass ─────────────────────────────────────────────────────────────────────

-- The Light of the bolt is that far away on purpose, or the glass is full before anybody sees it fill
{ id = "brighter", name = "Brighter",
  learn = "Color on the bolt fills a Boost, and the beam comes out stronger.",
  map = [[
    .    .    .    Rv   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    R>   .    .    ?+WN .    .    *R>!
    .    .    .    .    .    .    .
  ]] },

{ id = "g_culprit", name = "The culprit is useful", give = { MIRROR = 2, WALL = 1 },
  learn = "What holds one beam back is what the other one needs.",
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

-- Both red Lights are the player's, and so is their color. The ring is right behind the Boost, so that nothing gets there but
-- through it; green, Orb and Boost stand side by side, so that nothing comes between them and green stays on the bolt.
-- The beam is above, for hints go from top to bottom: the Light that joins green comes last.
-- Up to build 214 green, Orb and Boost stood on other squares: boards of that time don't fit and start fresh, see Levels.fill
{ id = "company", name = "Good company", spare = { MIRROR = 1 },
  learn = "What can't be taken off the bolt can be mixed: a mix lets every color through that is in it.",
  map = [[
    .    .    .    .    .
    ?R>  .    +WSG *R>  .
    .    G>   @N   .    .
    .    .    .    .    .
    .    .    ?R^  .    .
  ]] },

{ id = "g_chain", name = "Hold back what holds you back", give = { MIRROR = 2, WALL = 1 },
  learn = "Stop the light that stops your light.",
  map = [[
    .    .    Bv   .    .    .
    .    ?/   .    .    .    ?\
    G>   +WN  +NW  .    .    .
    .    .    *Bv  .    .    .
    .    .    .    .    .    .
    .    .    .    .    .    R^
  ]] },

{ id = "g_common", name = "Green out of nowhere", give = { MIRROR = 1, BOOSTER = 1, ORB = 1 },
  learn = "An Orb gives all of both. Glass lets through only what both have.",
  map = [[
    C>   .    .    ?\   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    Y>   .    .    ?+WN .    .    *G>
    .    .    .    .    .    .    .
  ]] },

{ id = "standin", name = "Instead of it",
  learn = "White becomes what is shown to it, a mix as well: so one beam can stand in for another that is busy.",
  map = [[
    .    .    .    Mv   .    .    .
    .    .    .    .    .    .    .
    .    .    ?/   .    *B>  .    .
    .    .    .    .    .    .    .
    B>   .    ?/   ?+EN .    .    W<
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    *Mv  .    .    .    .
  ]] },

{ id = "g_word", name = "A word for yourself",
  learn = "Half of a beam can open the way for the other half.",
  map = [[
    .    .    .    .    .    .
    R>   ?@ES .    +WSG *R>  .
    .    .    G>   @N   .    .
    .    ?\   .    ?/   .    .
    .    .    .    .    .    .
  ]] },

-- Every way there leads through the Boost: without it even both red ones together leave the ring half empty
{ id = "ember", name = "More of the red", bright = 2.2, spare = { MIRROR = 2 },
  learn = "A Boost changes a mix as well: make one part of it stronger before they meet, and it is another color.",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    .    Gv   .    .
    .    .    .    .    .    .    .
    R>   .    ?+WS .    ?@E  .    *O>!
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    R>   .    ?/   .    .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "key", name = "One opens the other",
  learn = "What one glass lets through can be what the next one is waiting for.",
  map = [[
    *G<  .    .    @NEW .    *G>
    .    .    .    .    .    .
    .    .    .    .    .    .
    .    .    .    .    .    .
    Y>   .    ?+WS ?+SW .    .
    .    .    .    .    .    .
    .    .    G^   .    .    .
    .    .    .    Y^   .    .
  ]] },

{ id = "evenmore", name = "Brighter than white", bright = 0.8, spare = { MIRROR = 1 },
  learn = "Boosts in a row: the first picks a color out of the light, and the next makes more of it than there was.",
  map = [[
    .    .    Bv   .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    ?@ES .    ?\   .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    W>   .    ?+WN .    ?+WN .    *B>! .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
  ]] },

-- ── Memory ────────────────────────────────────────────────────────────────────

{ id = "wash", name = "Let it fade", spare = { MIRROR = 1 },
  learn = "Another color holds the beam back, but only as long as it shines on the glass: what is left in there fades by itself.",
  map = [[
    .    .    .    Bv   .    .    .
    .    .    .    .    .    .    .
    .    .    .    ?#   .    .    .
    R>   .    .    +WNB .    .    *R>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "itself", name = "One little Light", bright = 0.75,
  learn = "A beam can feed the Boost it goes through.",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    ?/   .    ?\   .    .    .
    .    .    .    .    .    .    .
    R>   ?@NE .    ?+WN .    .    *R>!
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
  ]] },

-- White light that shines on its own glass keeps the color it was shown last. It comes with blue in it
{ id = "mind", name = "It changes its mind",
  learn = "Light that feeds its own glass keeps the last color it was shown, also when that is gone.",
  map = [[
    .    .    .    .    .    .
    W>   .    +WSB @ES  .    *R>
    .    .    @N   /    .    .
    .    .    .    .    .    .
    R>   .    ?/   .    .    .
    .    .    .    .    .    .
  ]] },

{ id = "g_remember", name = "It remembers",
  learn = "Glass alone forgets. White light that shines on its own glass keeps filling it with the last color it was shown.",
  steps = { { "3,5 /", "3,2 B" } },
  map = [[
    .    .    .    .    .    .    .
    W>   .    +WS  @ES  .    ?\   .
    .    .    @N   /    .    .    .
    .    .    .    .    .    *Bv  .
    B>   .    .    .    .    .    .
    .    .    .    .    .    .    .
  ]] },

-- The Orb writes the mix into the glass, and then the same Orb is needed to read it
{ id = "both", name = "Two at once",
  steps = { { "2,2 @S", "2,5 M" } },
  learn = "It keeps only what it was shown last. For a mix both have to come at the same time.",
  map = [[
    .    .    .    .    .    .
    R>   .    .    .    .    B<
    .    .    .    .    *M^  .
    .    @S   \    .    .    .
    W>   +WN  @EN  .    ?@NS .
    .    .    .    .    .    .
    .    .    .    .    *Mv  .
  ]] },

-- Red goes through the one and holds green back in the other. There is only one square where a Block can stop it, and green has to
-- pass there on its way to the ring, which is right behind it: so the Block has to come off again, and by then green has to hold red back.
-- Glass alone forgets within a second. The two together don't, for the one that has won keeps the other from ever filling its glass again.
-- The Orb belongs to the board: a player's own could stand where the Block goes, stop red and let green through, and nothing had to be remembered
{ id = "winner", name = "Who was first", spare = { MIRROR = 2 },
  learn = "Two that hold each other back remember: who has won stays, also when what helped it is gone.",
  map = [[
    .    *G^  .    Gv   .
    R>   -#   +WS  +NWR .
    .    .    .    .    .
    .    ?\   @NW  ?/   .
    .    .    .    .    .
  ]] },

-- The Blocks see to it that no color gets to the second glass but through the first one, and the ring stands right behind the square where it is passed on.
-- tools/lab/main.lua moves: three moves, and only one way to do it
{ id = "copy", name = "Passed on",
  steps = { { "2,1 \\", "2,4 R" }, { "4,4 \\", "4,7 R" } },
  learn = "What one glass remembers can be shown to another one, and then the first is free for something else.",
  map = [[
    R>   .    #    .    .    .
    B>   ?\   #    .    .    .
    .    @S   \    .    .    .
    W>   +WN  @EN  .    *B>  .
    .    .    .    .    .    .
    .    .    .    @S   \    .
    .    .    W>   +WN  @EN  *R>
  ]] },

{ id = "g_lock", name = "The lock",
  learn = "What light remembers that feeds its own glass can open the way to another.",
  steps = { pure = 0.9996, { "3,6 /", "3,2 R" }, { "2,4 /", "7,3 B" } },
  map = [[
    .    .    .    .    Gv   .    .    .    .
    .    W>   +WSG @ES  +NW  .    .    .    .
    .    #    @N   /    .    W>   +WSG @ES  ?\
    .    .    .    .    +WN  .    @N   /    .
    .    .    .    .    .    .    .    .    *Bv
    R>   .    .    .    .    .    .    .    .
    .    B^   .    .    .    .    .    .    .
  ]] },

-- Six moves of one Mirror. Whoever begins with the nearest ring has to begin again. A ring one square further to the right, and a glass can be left out
{ id = "stack", name = "First in, furthest on",
  steps = { { "2,1 \\", "2,5 R" }, { "4,5 \\", "4,8 R" }, { "6,8 \\", "6,11 R" }, { "2,2 \\", "2,5 G  6,11 R" }, { "4,5 \\", "4,8 G  6,11 R" } },
  learn = "Passed on from glass to glass, what is shown first gets the furthest: so the last color has to be the first.",
  map = [[
    R>   .    #    .    .    .    .    .
    G>   .    #    .    .    .    .    .
    B>   ?\   #    .    .    .    .    .
    .    @S   \    .    .    .    .    .
    W>   +WN  @EN  .    *B>  .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    @S   \    .    .    .
    .    .    W>   +WN  @EN  .    *G>  .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    @S   \    .
    .    .    .    .    W>   +WN  @EN  *R>
  ]] },

-- Four glasses, the same one turned three times, and in the fourth there is nothing yet. Four moves of one Mirror, and there is only this one order: any other one
-- shows a color to a glass that is still needed, and that is gone then. It can't be got back, so the bulb leads to a new beginning (steps.keep)
{ id = "wheel", name = "Everybody one further",
  steps = { keep = "RGB", pure = 0.975, { "2,6 \\", "3,4 B" }, { "7,7 /", "5,6 G  3,4 B" }, { "8,2 \\", "7,4 R  5,6 G  3,4 B" } },
  learn = "Where every glass is full but one, that one comes first.",
  map = [[
    .    .    ?/   .    @S   \    .    .    .
    .    .    .    W>   +WNR @EN  .    .    *B>
    .    /    @NW  .    .    .    Wv   .    .
    .    @E   +SW  .    .    .    +NEG @W   .
    .    .    W^   .    .    .    @SE  /    .
    *G<  .    .    @SW  +ESB W<   .    .    .
    .    .    .    \    @N   .    .    .    .
    .    .    .    .    .    .    *Rv  .    .
  ]] },

-- ── Machines ──────────────────────────────────────────────────────────────────

{ id = "heartbeat", name = "Heartbeat", flashes = 2,
  learn = "Three that hold each other back never come to rest.",
  map = [[
    .    .    .    .    .    .    .    .
    .    .    .    *R^~ .    Gv   .    .
    .    R>   ?+WS @EN  .    +NW  .    .
    .    .    .    .    .    @SE  *G>~ .
    .    .    .    .    .    .    .    .
    .    .    \    .    ?@WS ?+EN ?B<  .
    .    .    .    .    *Bv~ .    .    .
    .    .    .    .    .    .    .    .
  ]] },

-- It beats as it comes, but too slowly, and the ring forgets. Two Lights stand beside their Boosts and shine away from them: every
-- cut makes the way shorter, the light stronger and the beat faster, 2.1 s, 1.8 or 2.0 with one, 1.5 with both. One isn't enough.
-- 2.1 s is as slow as such a circle gets, for light that rests fades by itself: with either way two squares longer it comes to rest.
-- Whoever moves something here has to try them all
{ id = "faster", name = "Faster", spare = { MIRROR = 2 }, flashes = 2, within = 1.65,
  learn = "The shorter the way of a beam, the stronger it is, and the faster it makes a machine.",
  map = [[
    .    .    .    /    \    .    .    .    .
    .    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .    .
    .    .    *R^~ ?/   ?\   .    .    .    .
    R>   +WS  @EN  +NW  G^   .    .    .    .
    .    \    .    +EN  ?\   .    .    \    .
    .    .    .    B>   ?/   .    .    /    .
    .    .    .    .    .    .    .    .    .
  ]] },

-- Four beams cross in four squares, and there are four Boosts. Whichever way round, they come to rest, and only two answers beat:
-- three Boosts, with the Mirror in the place of one of the red ones. Two flashes: of 1.5 million random games 28 were won by four on their
-- way to rest, and that isn't worth 1.4 s of waiting for everybody
{ id = "toomany", name = "One too many", spare = { BOOSTER = 1 }, flashes = 2,
  learn = "Four that hold each other back come to rest. One less, and they beat.",
  map = [[
    .    .    .    .    .
    .    .    .    Gv   .
    R>   ?+WS .    ?+NW .
    .    .    *G<~ @SW  .
    .    ?+SE .    ?/   R<
    .    B^   .    .    .
    .    .    .    .    .
  ]] },

-- The circle only keeps time for the beam on the right, once the player has closed it. Behind the second Boost that one is red for
-- 1.00 s and blue for 1.00, over and over. The change takes 0.15 s, 0.08 of it look purple, and it never goes dark
-- (tools/lab/main.lua blink blink). Three things do that. The beam is always both colors, so there is light at every moment.
-- Green joins red on its way to the bolt, and its turn is before red: it lets nothing through itself, but it stops blue that is still in
-- the beam, so red is there at once when it comes. (With blue it would keep blue going far too long.) And the lengths make both last as
-- long: whoever moves something here has to measure again
{ id = "blink", name = "Red, blue, red, blue", flashes = 2,
  learn = "What beats on the bolts of a beam makes it change its color in time.",
  map = [[
    .    .    .    .    .    .    .    .
    .    Rv   .    .    .    .    .    .
    .    ?+NE .    .    \    .    *RB^~ .
    .    ?@ES .    .    .    @E   ?+SW .
    .    .    B>   +WS  @NE  .    ?+SW .
    G>   +WN  .    @NE  .    /    .    .
    .    .    .    .    B>   .    ?@N  .
    .    .    .    .    .    .    R^   .
    .    .    .    .    .    .    .    .
  ]] },

-- The red Light on the bolt holds green back for good. Only where green joins it does yellow let it through. Without that
-- mix this circle of four rests. No spare Orb: with one, a mix beside the machine flashes twice before
-- everything comes to rest, and that would do
-- The red Light is that far away on purpose, or the mix would look orange
{ id = "round", name = "Round they go", spare = { MIRROR = 2 }, flashes = 2,
  learn = "What one color holds back, its mix lets through: a mix can be a part of the circle.",
  map = [[
    .    .    .    .    .    Rv   .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    *Y<~ .    .    .    .    ?@SW ?+ES G<
    .    .    .    Bv   .    .    .    .
    .    .    .    +NE  .    ?+EN .    G<
    .    .    R>   +WN  .    .    ?/   .
    .    .    .    .    .    .    .    .
  ]] },

{ id = "onebeam", name = "One beam, three colors", spare = { MIRROR = 2 }, flashes = 2,
  learn = "Colors that take turns can share one path and be split at the end.",
  map = [[
    .    *R^~ .    *G^~ .    *B^~ .
    .    .    .    .    .    .    .
    .    ?\   .    ?%S  .    ?/   .
    .    .    .    .    .    .    .
    .    .    .    .    Rv   .    .
    .    .    /    .    +NW  .    .
    .    .    @NE  ?@N  @SW  .    .
    .    .    ?+SE @NW  +EN  G<   .
    .    .    B^   .    .    .    .
  ]] },

-- The machine runs as it comes. Its three beams are as strong as each other where they come together, and each is only gone once the next one is there:
-- so between two of them there is their mix, and never white
{ id = "colors", name = "All of them", flashes = 1,
  learn = "Where one beat fades into the next they mix: three colors that take turns are all the colors there are.",
  map = [[
    .    .    ?/   .    .    .    ?\   .
    .    .    .    .    Gv   .    .    .
    R>   +WS  @EN  .    +NW  .    .    .
    .    .    .    .    @SE  .    ?@E  *CYM>~
    .    .    .    .    .    .    .    .
    .    \    .    @WS  +EN  B<   .    .
    .    .    .    .    .    .    .    .
    .    .    .    ?\   .    .    ?/   .
  ]] },

-- The same two below, which remember as in the last level, and above them a circle of three that has only two of its lights. Green is the third: it gets there on the one
-- square where the Block was. No free square on the way of any light into its
-- Boost: with one there, another Boost makes a circle with the lower two, and nothing has to be remembered
{ id = "awake", name = "Wake it up", spare = { MIRROR = 1 }, flashes = 2,
  learn = "What remembers can switch something on.",
  map = [[
    .    .    Bv   .
    R>   +WS  +NW  .
    .    .    @SE  *B>~
    .    ?+SE ?/   Gv
    R>   -#   +WS  +NWR
    .    ?\   @NW  ?/
    .    .    .    .
  ]] },

{ id = "g_stays", name = "It stays", flashes = 2,
  learn = "Light that feeds its own glass remembers, and turns a beat into light that stays, and the machine goes on.",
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

-- The last one. Three colors that take turns go up one beam and become all of them, and five glasses of white light pass them on, each a moment later: nobody touches it,
-- and the colors run up the stairs. The first glass has to be near the machine, or it is never full and what goes up is pale
{ id = "stairs", name = "Up the stairs", flashes = 1,
  learn = "All of it: a machine that keeps going by itself, all colors out of three, and glass that passes on what it is shown.",
  map = [[
    .    .    .    .    W>   +WS  *CYM>~
    .    .    .    .    .    .    .
    .    .    W>   +WS  .    +SW  .
    .    .    Rv   .    .    W^   .
    W>   +WS  .    +SW  .    .    .
    ?/   .    ?+NW W^   .    .    .
    @NE  ?@N  ?@SW .    .    .    .
    ?+SE @NW  ?+EN G<   .    .    .
    B^   .    .    .    .    .    .
  ]] },
}

return Levels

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
--   Bounce   where can a beam go?
--   Mix      what can be shared and combined?
--   Split    what is inside a mix?
--   Boost    how can one beam change another?
--   Logic    what does a board do by itself?

local Levels = {}

Levels.CHAPTERS = { "Bounce", "Mix", "Split", "Boost", "Logic" }

Levels.LEVELS = {

-- ── Bounce ──────────────────────────────────────────────────────────────────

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

{ id = "turns", name = "Two turns",
  learn = "Pieces can be turned. Two turns move a path sideways.",
  map = [[
    .    .    .    .    .    .
    Y>   .    .    ?\   .    .
    .    .    .    .    .    .
    .    .    .    .    .    .
    .    .    .    .    .    .
    .    .    .    ?\   .    *Y>
    .    .    .    .    .    .
  ]] },

{ id = "sides", name = "Both sides",
  learn = "A Mirror works on both sides.",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    *V^  .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    V>   .    .    ?/   .    .    G<
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    *Gv  .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "crossing", name = "Crossing", spare = { MIRROR = 2 },
  learn = "Beams cross without touching.",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    .    .    *B^  .
    R>   .    .    ?\   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    B>   .    .    .    .    ?/   .
    .    .    .    .    .    .    .
    .    .    .    *Rv  .    .    .
  ]] },

{ id = "wall", name = "Over the wall", spare = { MIRROR = 2 },
  learn = "A Block stops a beam. Plan a way around.",
  map = [[
    .    .    .    .    .    .    .
    .    .    ?/   .    .    ?\   .
    .    .    .    .    .    .    .
    .    .    .    #    .    .    .
    .    .    .    #    .    .    .
    O>   .    ?/   #    .    .    .
    .    .    .    #    .    .    .
    .    .    .    #    .    *Ov  .
    .    .    .    #    .    .    .
  ]] },

{ id = "shared", name = "Shared corner", spare = { MIRROR = 2 },
  learn = "One Mirror can serve two paths.",
  map = [[
    .    .    .    Bv   .    .    .
    .    .    Y>   ?\   .    .    *B>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    ?\   .    .    *Y>
    .    .    .    .    .    .    .
  ]] },

{ id = "again", name = "The same Mirror again", spare = { MIRROR = 2 },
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

{ id = "corner", name = "Wrong-way blue", spare = { MIRROR = 2 },
  learn = "A source can face away from its ring: plan a way back.",
  map = [[
    *B^  .    B>   ?\   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    ?\   .    .    ?/   O<   .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    *O<  .    .    ?/   .    .    .
    .    .    .    .    .    .    .
  ]] },

-- One ring is lit as the level comes. The only free square the second Light reaches lies in the other one's beam: so it can do
-- nothing but take that one's place
{ id = "either", name = "Either one", spare = { MIRROR = 2 },
  learn = "Beams of one color are alike: one can take the place of the other.",
  map = [[
    .    .    Vv   .    .    .    .
    .    .    .    .    .    *V^  .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    ?\   .    .    ?/   .
    .    .    .    .    .    .    .
    .    #    ?/   V<   .    .    .
    .    .    .    .    .    .    .
    .    .    *Vv  .    .    .    .
  ]] },

{ id = "tangle", name = "Tangle", spare = { MIRROR = 2 },
  learn = "Everything about paths together: trace backwards, share, cross.",
  map = [[
    .    .    .    .    .    *B^  .
    .    .    .    .    .    .    .
    .    .    .    *R^  .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    Bv   .    .    .    .    .
    .    .    #    .    .    .    .
    G>   ?\   .    .    .    ?/   .
    .    ?\   .    ?\   R<   .    .
    .    .    .    .    .    .    .
    .    .    .    *Gv  .    .    .
  ]] },

-- ── Mix ────────────────────────────────────────────────────────────────────────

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

{ id = "mix", name = "Mix", spare = { MIRROR = 2 },
  learn = "What enters an Orb together leaves as one mix.",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    Gv   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    R>   .    .    ?@E  .    .    *Y>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
  ]] },

-- The far ring is 12 squares away, and there is no shorter way: half of the light is enough there, a third fills it to 83 %, a
-- quarter to 62. One Orb after the other along the beam leaves it that quarter
{ id = "firstcome", name = "First come", spare = { MIRROR = 2 },
  learn = "Who shares first gives more: half of a half isn't enough for the one that is far away.",
  map = [[
    .    .    *G^  .    *G^  .    .
    .    .    ?\   .    ?@NW .    .
    G>   .    .    .    ?@NE .    ?\
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    *Gv
  ]] },

{ id = "white", name = "White", spare = { MIRROR = 1, ORB = 1 },
  learn = "Three colors make a new one.",
  map = [[
    .    .    G>   .    ?\   .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    ?/   .    .    ?@E  .    *W>
    .    .    .    .    .    .    .
    .    B^   .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    R^   .    .
  ]] },

{ id = "twice", name = "Mix and share", spare = { MIRROR = 2 },
  learn = "Mix once, use it twice.",
  map = [[
    .    .    .    Bv   .    .    .
    .    .    .    .    .    .    .
    .    R>   .    ?@ES .    ?\   .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    *M<  .    .    ?/   .    .    .
    .    .    .    .    .    *Mv  .
  ]] },

{ id = "keepout", name = "Keep out",
  learn = "Taking a color away changes a mix too.",
  map = [[
    .    .    .    Rv   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    B>   .    ?#   @E   .    .    *Y>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    G^   .    .    .
  ]] },

{ id = "middle", name = "A delicate mix", spare = { MIRROR = 3 },
  learn = "Beams fade on their way, so distance changes a mix.",
  map = [[
    .    .    Rv   .    .    .    .
    .    .    .    .    .    *V^  .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    ?@E  .    .    ?/   .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    B^   .    .    .    .
  ]] },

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

-- A Prism is there to split light: at least two of the colors it takes apart must be needed.
-- With a single color going in it would only be a Mirror in disguise. The tests check this.

-- ── Split ───────────────────────────────────────────────────────────────────────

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

{ id = "pair", name = "Inside yellow", spare = { MIRROR = 2 },
  learn = "A mix of two only has two colors in it.",
  map = [[
    .    .    .    .    .    *R^  .    .
    .    .    .    ?/   G<   .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    R>   @E   .    ?%W  .    *G>
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
  ]] },

{ id = "recipe", name = "Share and split", spare = { MIRROR = 2 },
  learn = "One half can stay a mix while the other is split.",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    Bv   .    .    .
    *B^  .    .    .    .    .    *M^
    .    .    .    .    .    .    .
    ?%E  .    .    ?@EW .    .    /
    .    .    .    .    .    .    .
    *Rv  .    .    .    .    .    .
    .    .    .    R^   .    .    .
    .    .    .    .    .    .    .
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

{ id = "order", name = "In another order", spare = { MIRROR = 2 },
  learn = "Choose what goes through the Prism and what goes around it.",
  map = [[
    .    .    .    .    *B^  .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    Bv
    .    .    .    #    ?%E  @W   .    ?/
    .    .    .    .    *Rv  .    .    .
    R>   .    .    .    .    ?/   .    G<
    .    .    .    .    .    ?\   .    *G>
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
  ]] },


{ id = "yourlight", name = "Your own Light", spare = { MIRROR = 2 },
  learn = "A Light can be placed too: its color is up to the player.",
  map = [[
    .    .    .    .    .    .    .    .
    .    .    .    *W^  .    .    .    .
    .    .    .    .    .    *R^  .    .
    .    Gv   .    .    .    .    .    .
    R>   @E   .    @NE  .    ?%W  .    *G>
    .    .    .    .    .    .    .    .
    .    .    .    .    .    *Bv  .    .
    .    .    .    ?B^  .    .    .    .
    .    .    .    .    .    .    .    .
  ]] },

{ id = "orange", name = "Orange", spare = { MIRROR = 2 },
  learn = "Unequal amounts make new colors.",
  map = [[
    .    .    .    .    .    .    .    .    .
    .    .    .    *R^  .    .    .    .    .
    .    Gv   .    .    .    ?Rv  .    .    .
    .    .    .    .    .    .    .    .    .
    R>   @E   .    ?%W  .    ?@E  .    .    *O>
    .    B^   .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .    .
    .    .    .    *Bv  .    .    .    .    .
    .    .    .    .    .    .    .    .    .
  ]] },

{ id = "nogreen", name = "Trade a color", spare = { MIRROR = 2 },
  learn = "Split a mix, then give one part a new partner.",
  map = [[
    .    .    .    .    .    .    .
    .    ?/   .    ?@NE .    .    *C>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    *R<  .    .    ?%S  .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    B^   G>   @N   R<   .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "takeout", name = "Magenta again", spare = { MIRROR = 1 },
  learn = "Split, leave one out, and put the rest back together.",
  map = [[
    .    .    .    Wv   .    .    .
    .    .    .    .    .    .    .
    .    ?/   .    ?%N  .    ?\   .
    .    .    .    #    .    .    .
    .    .    .    .    .    .    .
    .    ?\   .    ?@S  .    ?/   .
    .    .    .    .    .    .    .
    .    .    .    *Mv  .    .    .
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

-- ── Boost ──────────────────────────────────────────────────────────────────────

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

{ id = "below", name = "From below", spare = { MIRROR = 2 },
  learn = "The bolt's side and the beam's way are separate choices.",
  map = [[
    G>   .    .    ?+WS .    .    *G>!
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    G>   .    .    ?/   .    .    .
    .    .    .    .    .    .    .
  ]] },

-- Twice the same crossing, a strong beam and a faint one, both red. The one ring is on the way of the strong one, the other on
-- the way of the faint one. An Orb adds the two up, a Boost makes the one that goes through it three times as strong: the wrong
-- way round the rings are 71 and 62 % full, the right way 166 and 107. No spare pieces: there is one answer
{ id = "sum", name = "Add or multiply", bright = 1.1,
  learn = "An Orb adds light up. A Boost makes more of one beam, and a little on the bolt is enough.",
  map = [[
    .    *R^! .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    ?+SE .    @EW  .    ?@E  *R>!
    .    .    .    .    .    .    .
    .    .    .    .    .    R^   .
    .    R^   .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    R^   .    .    .
  ]] },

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

{ id = "twocolors", name = "Two from one", bright = 1, spare = { MIRROR = 2 },
  learn = "A Boost keeps its own color and weakens the others.",
  map = [[
    .    .    .    *R^! .    .    .
    .    .    .    .    .    .    .
    G>   .    .    ?+SE .    .    R<
    .    .    .    .    .    .    .
    .    .    G>   @NS  R<   .    .
    .    .    .    .    .    .    .
    G>   .    .    ?+NW .    .    R<
    .    .    .    .    .    .    .
    .    .    .    *Gv! .    .    .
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

{ id = "letblue", name = "Let blue through", spare = { MIRROR = 2 },
  learn = "Hold back what holds you back.",
  map = [[
    .    .    .    .    .    .    .
    R>   ?@ES .    ?\   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    G>   +WN  @S   +EN  G<   .    .
    B>   .    +WN  .    .    *B>  .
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

-- ── Logic ────────────────────────────────────────────────────────────────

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

-- A stair of five, and the way back. One stands there and shows how it goes on. Which one matters: with this one no Mirrors can leave
-- two of them out, for three would beat as well. Only one ring: with five of them it took 7 seconds until all had flashed
{ id = "five", name = "Five in a circle", spare = { MIRROR = 2 }, flashes = 2,
  learn = "Five beat as well: it isn't about fewer, it is about odd.",
  map = [[
    .    .    *R^~ Gv   .    .
    R>   ?+WS @EN  ?+NW Rv   .
    .    .    B>   ?+WN +NW  .
    .    ?\   .    .    ?+EN G<
    .    .    .    .    .    .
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

-- Red goes through the one and holds green back in the other. There is only one square where a Block can stop it, and green has to
-- pass there on its way to the ring, which is right behind it: so the Block has to come off again, and by then green has to hold red back.
-- Glass alone forgets within a second. The two together don't, for the one that has won keeps the other from ever filling its glass again
{ id = "winner", name = "It remembers", spare = { MIRROR = 2 },
  learn = "Two that hold each other back remember: who has won stays, also when what helped it is gone.",
  map = [[
    .    *G^  .    Gv   .
    R>   -#   +WS  +NWR .
    .    .    .    .    .
    .    ?\   ?@NW ?/   .
    .    .    .    .    .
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
    .    ?\   ?@NW ?/
    .    .    .    .
  ]] },

-- A circle only beats while it is short, a dozen squares or so all the way around. Lights further
-- away hardly matter for that, so ours is as small as can be, and the room is around it.
{ id = "yours", name = "Your own rhythm", spare = { MIRROR = 2, ORB = 1 }, flashes = 2,
  learn = "Build a whole machine from what you know.",
  map = [[
    .    .    .    .    Gv   .    .    .
    .    .    .    .    .    .    .    .
    .    .    ?/   .    ?+NW .    .    .
    *B<~ .    ?@NW .    ?@ES .    *G>~ .
    .    .    ?+SE ?@SW ?+EN .    .    R<
    .    .    .    .    .    .    .    .
    .    .    B^   *Rv~ .    .    .    .
    .    .    .    .    .    .    .    .
  ]] },
}

return Levels
-- The levels. How to read a map is at the top of level_book.lua.
--
-- Players see a number, a board and a few pieces, and nothing else: the board has to say what
-- it wants, and trying things out has to show how it works. learn is for us: the one thing
-- this level is there for. If a level has none, it shouldn't be here. hint is what the first
-- tap on Hint asks: a question that points at the idea, not at the answer. After that, the
-- game shows the solution piece by piece. name is only for talking about a level; it is never shown.
--
-- Exactly the pieces of one answer make a level a blank to fill in. Where the board alone sees to
-- it that the idea is needed, spare Mirrors (two, one changes next to nothing) let players find a
-- way of their own. The first level about something stays tight, and so does one where a Mirror
-- would get around the idea; tools/lab/main.lua lesson tells.
--
-- hold: a Boost that is moved or turned keeps the color in its glass, and that can light a ring for
-- a while. Where this could pass for an answer, the rings have to stay lit for longer than it lasts.
--
-- Chapters are about ideas, not pieces:
--   Paths      where can a beam go?
--   Mixing     what can be shared and combined?
--   Splitting  what is inside a mix?
--   Strength   how can one beam change another?
--   Machines   what does a board do by itself?

local Levels = {}

Levels.CHAPTERS = { "Paths", "Mixing", "Splitting", "Strength", "Machines" }

Levels.LEVELS = {

-- ── Paths ──────────────────────────────────────────────────────────────────

{ id = "first", name = "First light",
  learn = "A Mirror turns a beam. The ring is open on one side.",
  hint = "Which way does the ring open?",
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
  hint = "Can you reach the ring's row first?",
  map = [[
    .    .    .    .    .    .
    G>   .    .    ?\   .    .
    .    .    .    .    .    .
    .    .    .    .    .    .
    .    .    .    .    .    .
    .    .    .    ?\   .    *G>
    .    .    .    .    .    .
  ]] },

{ id = "sides", name = "Both sides",
  learn = "A Mirror works on both sides.",
  hint = "What happens on the other side?",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    *R^  .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    R>   .    .    ?/   .    .    B<
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    *Bv  .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "crossing", name = "Crossing", spare = { MIRROR = 2 },
  learn = "Beams cross without touching.",
  hint = "Do the two paths need to avoid each other?",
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
  learn = "Steel stops a beam. Plan a way around.",
  hint = "Where does the wall end?",
  map = [[
    .    .    .    .    .    .    .
    .    .    ?/   .    .    ?\   .
    .    .    .    .    .    .    .
    .    .    .    #    .    .    .
    .    .    .    #    .    .    .
    G>   .    ?/   #    .    .    .
    .    .    .    #    .    .    .
    .    .    .    #    .    *Gv  .
    .    .    .    #    .    .    .
  ]] },

{ id = "shared", name = "Shared corner", spare = { MIRROR = 2 },
  learn = "One Mirror can serve two paths.",
  hint = "Could one corner do two jobs?",
  map = [[
    .    .    .    Bv   .    .    .
    .    .    R>   ?\   .    .    *B>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    ?\   .    .    *R>
    .    .    .    .    .    .    .
  ]] },

{ id = "detour", name = "Far from home", spare = { MIRROR = 2 },
  learn = "Sharing a corner far from one of the rings.",
  hint = "What if you start at the rings and go back?",
  map = [[
    .    .    Rv   .    .    .    .
    *G<  .    ?\   .    ?\   .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    #    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    G>   ?/   .    *Rv  .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "corner", name = "Wrong-way blue", spare = { MIRROR = 2 },
  learn = "A source can face away from its ring: plan a way back.",
  hint = "How could the top path come back?",
  map = [[
    *B^  .    B>   ?\   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    ?\   .    .    ?/   R<   .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    *R<  .    .    ?/   .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "three", name = "Three at once", spare = { MIRROR = 2 },
  learn = "Three paths, more than one shared corner.",
  hint = "Which corners could be shared?",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    *B^  .    .    .
    .    .    .    .    ?/   G<   .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    *R<  .    ?\   ?\   *G>  .
    .    .    .    .    .    .    .
    .    .    .    R^   B^   .    .
  ]] },

{ id = "tangle", name = "Tangle", spare = { MIRROR = 2 },
  learn = "Everything about paths together: trace backwards, share, cross.",
  hint = "Where could two paths turn together?",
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

-- ── Mixing ─────────────────────────────────────────────────────────────────────

{ id = "share", name = "Share",
  learn = "An Orb shares a beam between its arrows. Its sides can be changed.",
  hint = "Which sides should let it out?",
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
  hint = "Where could the two become one?",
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

{ id = "threeways", name = "Three ways", spare = { MIRROR = 2 },
  learn = "The number of arrows is up to you.",
  hint = "Could there be another way out?",
  map = [[
    .    .    *R^  .    .    .    .
    *R<  .    .    ?\   .    .    .
    .    .    ?\   ?@NEW .   .    *R>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    R^   .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "white", name = "White", spare = { MIRROR = 1, ORB = 1 },
  learn = "Three colors make a new one.",
  hint = "Can all three meet in the same place?",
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
  hint = "Could both rings share the same mix?",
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
  hint = "Is there something extra in the mix?",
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
  hint = "Do both paths travel equally far?",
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

{ id = "passon", name = "Pass it on", spare = { MIRROR = 3 },
  learn = "Share first, then mix one of the halves.",
  hint = "Which ring needs no mixing at all?",
  map = [[
    .    .    .    .    .    .    .
    .    *G^  .    .    *Y^  .    .
    .    .    .    .    .    .    .
    G>   ?@NE .    .    ?@NE .    *Y>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    R>   .    .    ?/   B<   .
  ]] },

{ id = "common", name = "In common", spare = { MIRROR = 2 },
  learn = "Two different mixes can need the same color.",
  hint = "What do the two mixes have in common?",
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
  learn = "Mirrors carry mixes like anything else.",
  hint = "Can a beam and a mix share a corner?",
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

-- ── Splitting ───────────────────────────────────────────────────────────────────

{ id = "rainbow", name = "Taken apart",
  learn = "A Prism undoes a mix: every color leaves by its own way.",
  hint = "What is inside that single beam?",
  map = [[
    .    .    .    .    .    .    .    .
    .    .    .    .    .    *R^  .    .
    .    Gv   .    .    .    .    .    .
    R>   @E   .    .    .    ?%W  .    *G>
    .    B^   .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    *Bv  .    .
    .    .    .    .    .    .    .    .
  ]] },

{ id = "pair", name = "Inside yellow", spare = { MIRROR = 2 },
  learn = "A mix of two only has two colors in it.",
  hint = "What has to meet before it can split?",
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
  hint = "Which ring wants the mix unchanged?",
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

{ id = "sieve", name = "Two Prisms", spare = { MIRROR = 2 },
  learn = "The same mix can be split in two places.",
  hint = "Do both branches carry the same mix?",
  map = [[
    .    .    .    .    Rv   .    .
    .    .    *B^  .    .    .    *R^
    .    .    .    .    .    .    .
    .    .    ?%E  .    @EW  .    ?%W
    .    .    .    .    .    .    .
    .    .    .    .    B^   .    .
    .    *B<  .    .    .    .    ?/
    .    .    .    .    .    .    .
    .    .    *Rv  .    .    .    .
  ]] },

{ id = "order", name = "In another order", spare = { MIRROR = 2 },
  learn = "Choose what goes through the Prism and what goes around it.",
  hint = "Does every path need to be split?",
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
  learn = "Sources can be placed too, in any color and direction.",
  hint = "What's missing from the mix?",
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
  hint = "Does the mix need equal amounts?",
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
  hint = "Which part can go straight to its ring?",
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

{ id = "twomix", name = "A second helping", spare = { MIRROR = 2 },
  learn = "A mix can go to a ring and into another mix.",
  hint = "Can a finished mix be used again?",
  map = [[
    .    *M^  .    .    .    .    .    .
    .    .    .    .    .    Gv   .    .
    R>   ?@NE .    .    .    @S   .    .
    .    .    .    .    #    ?%N  .    *R>
    .    B^   .    .    .    .    .    .
    .    .    .    .    .    ?\   .    *G>
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
  ]] },

{ id = "takeout", name = "Magenta again", spare = { MIRROR = 1 },
  learn = "Split, leave one out, and put the rest back together.",
  hint = "How far does each part travel?",
  map = [[
    .    .    .    Gv   .    .    .
    .    .    R>   @S   B<   .    .
    .    .    .    .    .    .    .
    .    ?/   .    ?%N  .    ?\   .
    .    .    .    .    .    .    .
    .    .    .    #    .    .    .
    .    .    .    .    .    .    .
    .    ?\   .    ?@S  .    ?/   .
    .    .    .    .    .    .    .
    .    .    .    *Mv  .    .    .
  ]] },

-- ── Strength ───────────────────────────────────────────────────────────────────

{ id = "brighter", name = "Brighter",
  learn = "Color on the bolt fills a Boost, and the beam comes out stronger.",
  hint = "What happens when a beam hits the bolt?",
  map = [[
    .    .    .    Rv   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    R>   .    .    ?+WN .    .    *R>!
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "below", name = "From below", spare = { MIRROR = 2 },
  learn = "The bolt's side and the beam's way are separate choices.",
  hint = "Can the bolt move while the path stays?",
  map = [[
    G>   .    .    ?+WS .    .    *G>!
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    G>   .    .    ?/   .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "wash", name = "Wash it out", spare = { MIRROR = 1 },
  learn = "Another color holds the beam back, and the beam washes the glass clear.",
  hint = "What keeps the glass full?",
  map = [[
    .    .    .    Bv   .    .    .
    .    .    .    .    .    .    .
    .    .    .    ?#   .    .    .
    R>   .    .    +WNB .    .    *R>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "twocolors", name = "Two from one", bright = 1, hold = 2, spare = { MIRROR = 2 },
  learn = "A Boost keeps its own color and weakens the others.",
  hint = "What changes when you feed the other side?",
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

{ id = "itself", name = "One little Light", bright = 0.75, hold = 4,
  learn = "A beam can feed the Boost it goes through.",
  hint = "Could one source do both jobs?",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    ?/   .    ?\   .    .    .
    .    .    .    .    .    .    .
    R>   ?@NE .    ?+WN .    .    *R>!
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "strongred", name = "Strong red", bright = 1.2, hold = 1.5, spare = { MIRROR = 2 },
  learn = "Use what is already there to feed a Boost.",
  hint = "Is there a spare path already?",
  map = [[
    .    *G^  .    .    .    .    .    .
    .    .    .    .    *R^! .    Gv   .
    .    ?\   .    .    .    .    ?/   .
    .    .    .    .    ?+SE .    @NEW .
    .    .    .    .    .    .    R^   .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    R^   .    .    .
  ]] },

{ id = "cyan", name = "Cool colors", bright = 1.2, spare = { MIRROR = 2 },
  learn = "A mix on the bolt keeps every color that is in it.",
  hint = "Can the bolt take a mix too?",
  map = [[
    .    .    G>   .    ?@S  .    .    B<
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    Gv   .    .    .    .    .    .
    R>   @E   .    .    ?+WN .    .    *C>!
    .    B^   .    .    .    .    .    .
  ]] },

{ id = "tight", name = "Too faint", bright = 0.3, hold = 3, spare = { MIRROR = 2 },
  learn = "Bring back a beam that got too weak on its way.",
  hint = "Where is the path losing strength?",
  map = [[
    .    .    *B^! .    .    .    .    .
    .    .    .    .    .    .    .    Gv
    .    .    .    .    #    .    .    .
    .    .    ?+SE .    .    .    .    ?\
    .    R>   ?\   .    .    .    .    @NEW
    .    .    .    .    .    .    .    B^
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    *Rv  .    .    .    .    .
  ]] },

{ id = "letblue", name = "Let blue through", spare = { MIRROR = 2 },
  learn = "Hold back what holds you back.",
  hint = "What keeps the last glass full?",
  map = [[
    .    .    .    .    .    .    .
    R>   ?@ES .    ?\   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    G>   +WN  @S   +EN  G<   .    .
    B>   .    +WN  .    .    *B>  .
  ]] },

{ id = "evenmore", name = "Brighter still", bright = 2.45, hold = 3, spare = { MIRROR = 1 },
  learn = "Boosts in a row add up.",
  hint = "Can you make it stronger more than once?",
  map = [[
    .    .    Rv   .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    ?@ES .    ?\   .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    R>   .    ?+WN .    ?+WN .    *R>! .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
  ]] },

-- ── Machines ─────────────────────────────────────────────────────────────

{ id = "heartbeat", name = "Heartbeat", flashes = 2,
  learn = "Three that hold each other back never come to rest.",
  hint = "What could make each path take a turn?",
  map = [[
    .    .    .    .    .    .    .    .
    .    .    .    *R^~ .    Gv   .    .
    .    R>   ?+WS @EN  .    +NW  .    .
    .    .    .    .    .    @SE  *G>~ .
    .    .    .    .    .    .    .    .
    .    .    \    .    @WS  +EN  B<   .
    .    .    .    .    *Bv~ .    .    .
    .    .    .    .    .    .    .    .
  ]] },

{ id = "stuck", name = "Stuck",
  learn = "One steady beam can stop a whole machine.",
  hint = "Is anything holding the machine still?",
  map = [[
    .    .    .    .    .    .    .    .
    .    .    .    *R^~ .    Gv   .    .
    .    R>   +WS  @EN  .    +NW  .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    \    @W   .    +EN  B<   .
    .    .    .    ?#   .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    B^   .    .    .    .
  ]] },

{ id = "round", name = "Round they go", spare = { MIRROR = 1, ORB = 1 }, flashes = 2,
  learn = "Rebuild the circle: each one acts on the next.",
  hint = "Which path should affect the next one?",
  map = [[
    .    .    .    .    .    .    .    .
    .    .    .    .    .    Gv   .    .
    .    .    ?/   .    .    +NW  .    .
    .    .    .    .    .    @ES  *G>~ .
    .    *R<~ @NW  .    .    .    .    .
    .    .    +SE  .    ?@SW ?+EN B<   .
    .    .    R^   .    *Bv~ .    .    .
    .    .    .    .    .    .    .    .
  ]] },

{ id = "faster", name = "Faster", flashes = 3, within = 9,
  learn = "Stronger beams make a machine run faster.",
  hint = "4 flashes in 14 seconds.\nWhat makes the glass fill faster?",
  start = "1;1,4,SOURCE,RE;7,1,SOURCE,GS;10,8,SOURCE,BW",
  map = [[
    .    .    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .    .    .
    .    .    .    .    *R^~ .    ?Gv  .    .    .
    .    .    ?R>  +WS  @EN  .    +NW  .    .    .
    .    .    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .    .    .
    .    .    .    \    .    .    +EN  ?B<  .    .
    .    .    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .    .    .
  ]] },

{ id = "five", name = "Five in a circle", flashes = 2,
  learn = "The circle works with five as well.",
  hint = "Can you follow it all the way around?",
  map = [[
    .    .    .    .    .    .    .
    .    .    *R^~ Gv   .    .    .
    R>   +WS  @EN  ?+NW .    .    .
    .    .    *G<~ @SW  .    Rv   .
    .    .    B>   ?+WN @ES  +NW  .
    .    .    .    .    *Bv~ @SE  *R>~
    .    \    .    .    @WS  +EN  G<
    .    .    .    .    *Gv~ .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "loud", name = "Loud and clear", bright = 0.6, spare = { MIRROR = 1, ORB = 1 },
  learn = "A machine's output can be boosted.",
  hint = "Are the flashes strong enough?",
  map = [[
    .    .    .    .    .    .    .    .
    .    .    .    *R^~! .   .    .    .
    .    .    .    .    .    .    .    .
    .    R>   .    ?+SW .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    Gv   .    .
    .    R>   +WS  @EN  .    ?+NW .    .
    .    .    .    .    .    @S   .    .
    .    .    .    .    .    .    .    .
    .    .    ?\   .    .    +EN  B<   .
    .    .    .    .    .    .    .    .
  ]] },

{ id = "onebeam", name = "One beam, three colors", spare = { MIRROR = 2 }, flashes = 2,
  learn = "Colors that take turns can share one path and be split at the end.",
  hint = "Do the three need separate paths?",
  map = [[
    .    *R^~ .    *G^~ .    *B^~ .
    .    .    .    .    .    .    .
    .    ?\   .    ?%S  .    ?/   .
    .    .    .    .    .    .    .
    .    .    .    .    Rv   .    .
    .    .    /    .    +NW  .    .
    .    .    @NE  ?@N  @SW  .    .
    .    .    +SE  @NW  +EN  G<   .
    .    .    B^   .    .    .    .
  ]] },

{ id = "memory", name = "It remembers", steps = { "G", "R" }, give = { WALL = 1 },
  learn = "A board can remember, either way: the winner stays after you let go.",
  hint = "What if the Block doesn't stay?",
  map = [[
    .    .    .    *RGR^ .   .    .
    .    /    .    @N   .    \    .
    .    .    .    .    Gv   .    .
    R>   ?#   +WS  @ES  ?#   /    .
    .    \    @WN  +ENR /    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "wake", name = "Wake it up", steps = {},
  learn = "A machine that remembers can switch another one on.",
  hint = "What connects the two machines?",
  map = [[
    .    /    .    .    \    .    Gv   .
    .    .    R>   +WSB @EN  .    +NW  .
    .    .    .    .    .    .    .    .
    .    .    .    \    @W   .    +EN  B<
    B>   ?#   +WS  @ES  /    .    .    .
    .    *Rv~ @N   +ENB G<   .    .    .
    .    .    .    .    .    .    .    .
  ]] },
-- A circle only beats while it is short, a dozen squares or so all the way around. Lights further
-- away hardly matter for that, so ours is as small as can be, and the room is around it.
{ id = "yours", name = "Your own rhythm", spare = { MIRROR = 2, ORB = 1 }, flashes = 2,
  learn = "Build a whole machine from what you know.",
  hint = "How could the last path affect the first?",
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
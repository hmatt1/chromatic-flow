-- The levels. How to read a map is at the top of level_book.lua.
--
-- goal is what the player must do. tip is a fact about light that this level needs; how to
-- use the controls is taught by coach.lua. hint is a
-- nudge in the right direction; after that, the game shows the solution piece by piece.
-- unlock names a piece the player gets here for the first time. after is what a hint says
-- once the player has taken their Block off the board again.

local Levels = {}

Levels.CHAPTERS = { "Mirrors", "Orbs", "Prisms", "Boosts", "Living light" }

Levels.LEVELS = {

-- ── Mirrors ──────────────────────────────────────────────────────────────────

{ id = "first", name = "First light", unlock = "MIRROR",
  goal = "Send the red light into the ring.",
  tip = "Light enters where the ring opens",
  hint = "The ring is open at the bottom. Put the Mirror right below it.",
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
  goal = "Light the green ring.",
  hint = "One Mirror sends the light down, the other sends it across.",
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
  goal = "Light both rings with one Mirror.",
  hint = "Look straight down from the red ring and straight up from the blue one.",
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

{ id = "crossing", name = "Crossing",
  goal = "Light both rings.",
  tip = "Beams cross without mixing",
  hint = "Beams pass straight through each other, so let them cross.",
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

{ id = "wall", name = "Over the wall",
  goal = "Get the green light past the steel.",
  tip = "Steel stops light",
  hint = "Light can't go through steel. Go up, across and down again.",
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

{ id = "shared", name = "Shared corner",
  goal = "Light both rings with two Mirrors.",
  hint = "One Mirror has to turn both beams.",
  map = [[
    .    .    .    .    Bv   .    .
    .    R>   .    .    ?\   .    *B>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    ?\   .    *R>
    .    .    .    .    .    .    .
  ]] },

{ id = "detour", name = "Far from home",
  goal = "Light both rings.",
  hint = "Put a Mirror right below the red Light. It can turn both beams.",
  map = [[
    .    .    Rv   .    .    .    .
    *G<  .    ?\   .    .    .    ?\
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    *Rv
    .    G>   ?/   .    .    .    .
  ]] },

{ id = "three", name = "Three at once",
  goal = "Light all three rings.",
  hint = "Two of the Mirrors turn two beams each. One of them is above the red Light.",
  map = [[
    .    .    .    *B^  .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    ?/   ?/   .    G<   .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    *R<  .    ?\   .    *G>  .
    .    .    .    .    .    .    .
    .    .    B^   R^   .    .    .
  ]] },

{ id = "corner", name = "Wrong-way blue",
  goal = "Light both rings.",
  hint = "Blue goes down first. It meets red next to the red Light.",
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

{ id = "tangle", name = "Tangle",
  goal = "Light all three rings.",
  hint = "Follow each ring's light backwards. Which two beams could share a Mirror?",
  map = [[
    .    .    .    .    .    .    *B^
    .    .    .    .    .    .    .
    .    .    .    *R^  .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    Bv   .    .    .    .    .
    .    .    .    .    .    .    .
    G>   ?\   .    .    .    .    ?/
    .    ?\   .    ?\   R<   .    .
    .    .    .    .    .    .    .
    .    .    .    *Gv  .    .    .
  ]] },

-- ── Orbs ─────────────────────────────────────────────────────────────────────

{ id = "share", name = "Share", unlock = "ORB",
  goal = "Light both rings with one Light.",
  tip = "Light goes in at flat sides, out at arrows",
  hint = "Which two sides of the Orb have to send light out?",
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

{ id = "mix", name = "Mix",
  goal = "Make yellow from red and green.",
  hint = "Beams can cross without mixing. Which piece can bring them together?",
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

{ id = "threeways", name = "Three ways",
  goal = "Light all three rings with one Light.",
  hint = "Give the Orb three arrows. One of its beams already points at a ring.",
  map = [[
    .    .    *R^  .    .    .    .
    *R<  .    .    ?\   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    ?\   ?@NEW .   .    *R>
    .    .    .    R^   .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "white", name = "White",
  goal = "Make white from red, green and blue.",
  hint = "Bring all three into one Orb. Red already points at the right spot.",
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

{ id = "twice", name = "Mix and share",
  goal = "Light both rings magenta.",
  hint = "One Orb can mix two colors and send the mix two ways.",
  map = [[
    .    .    .    Bv   .    .    .
    .    .    R>   ?@ES .    ?\   .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    *M<  .    .    ?/   .    *Mv  .
    .    .    .    .    .    .    .
  ]] },

{ id = "keepout", name = "Keep out", unlock = "WALL",
  goal = "Make the ring yellow, not white.",
  hint = "Red and green make yellow. Which color is too much?",
  map = [[
    .    .    .    Rv   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    B>   .    ?#   @E   .    .    *Y>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    G^   .    .    .
  ]] },

{ id = "middle", name = "A delicate mix",
  goal = "Light the yellow ring.",
  tip = "Light gets weaker as it travels",
  hint = "Light fades on its way. Mix red and green where both are equally strong.",
  map = [[
    .    .    .    .    .    .    .    .    .
    .    *Y<  .    .    ?\   .    .    .    .
    .    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .    .
    R>   .    .    .    ?@N  .    .    .    G<
    .    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .    .
  ]] },

{ id = "passon", name = "Pass it on",
  goal = "Light all three rings.",
  hint = "Split the green light first, then add red to one half.",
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

{ id = "leftover", name = "A little extra",
  goal = "Light the blue ring and both magenta rings.",
  hint = "Split the blue in two. One half goes up to a Mirror, the other goes left to the red.",
  map = [[
    .    .    Rv   .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    ?/   .    *B>
    .    .    .    .    .    .    .
    *M<  .    ?@SW .    ?@NW .    .
    .    .    .    .    .    .    .
    .    .    *Mv  .    B^   .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "crossroads", name = "Crossroads",
  goal = "Light all three rings.",
  hint = "Use both sides of a Mirror to turn blue up and green down.",
  map = [[
    .    .    .    *M^  .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    /    ?@NW .    .    R<
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    *M<  .    ?/   ?\   B<   .    .
    .    .    .    .    .    .    .
    .    .    G^   *Gv  .    .    .
  ]] },

-- A Prism is there to split light: at least two of the colors it takes apart must be needed.
-- With a single color going in it would only be a Mirror in disguise. The tests check this.

-- ── Prisms ───────────────────────────────────────────────────────────────────

{ id = "rainbow", name = "Taken apart", unlock = "PRISM",
  goal = "Split white light into its three colors.",
  tip = "Light enters the Prism at its flat side",
  hint = "Light goes into a Prism at its flat side. Red, green and blue leave by the others.",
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

{ id = "pair", name = "Inside yellow",
  goal = "Split yellow light into red and green.",
  tip = "Yellow is red and green together",
  hint = "First bring green to the Orb to make yellow. Then the Prism can take it apart.",
  map = [[
    .    .    .    .    .    *R^  .    .
    .    .    .    ?/   G<   .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    R>   .    .    @E   .    ?%W  .    *G>
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
  ]] },

{ id = "recipe", name = "Share and split",
  goal = "Light the magenta ring, and split the rest into red and blue.",
  hint = "Mix once and send it both ways. One half stays magenta, the other half goes through the Prism.",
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

{ id = "sieve", name = "Two Prisms",
  goal = "Light all four rings.",
  hint = "The Orb sends magenta both ways, and each half holds red and blue. One blue beam still needs a turn.",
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

{ id = "order", name = "In another order",
  goal = "Light all three rings.",
  hint = "Only red and blue go through the Prism. Green gets to its ring by Mirrors alone.",
  map = [[
    .    .    .    .    *B^  .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    Bv
    .    .    .    .    ?%E  @W   .    ?/
    .    .    .    .    .    .    .    .
    R>   .    .    .    .    ?/   .    G<
    .    .    .    .    .    ?\   .    *G>
    .    .    .    .    *Rv  .    .    .
    .    .    .    .    .    .    .    .
  ]] },


{ id = "yourlight", name = "Your own Light", unlock = "SOURCE",
  goal = "Make white, and split it into its three colors.",
  hint = "Yellow is already there. Which color makes it white? Shine it into the free side of the Orb.",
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

{ id = "orange", name = "Orange",
  goal = "Split the white light, and turn its green part orange.",
  tip = "Orange is red with half as much green",
  hint = "Catch the green beam in an Orb and add red. A Light of your own is stronger than the split green.",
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

{ id = "nogreen", name = "Trade a color",
  goal = "Split the yellow. Red has a ring, green must become cyan.",
  hint = "Turn the Prism so that green goes straight on to an Orb. Blue can meet it there.",
  map = [[
    .    .    .    .    .    .    .
    .    ?/   .    ?@NE .    .    *C>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    *R<  .    .    ?%S  .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    B^   G>   @N   .    R<   .
    .    .    .    .    .    .    .
  ]] },

{ id = "twomix", name = "A second helping",
  goal = "Light the magenta, the red and the green ring.",
  hint = "Mix magenta and share it. One half meets green on its way, and a Prism can take that mix apart.",
  map = [[
    .    *M^  .    .    .    Gv   .    .
    .    .    .    .    .    .    .    .
    R>   ?@NE .    .    .    @S   .    .
    .    .    .    .    .    ?%N  .    *R>
    .    B^   .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    ?\   .    *G>
    .    .    .    .    .    .    .    .
  ]] },

{ id = "takeout", name = "Magenta again",
  goal = "Turn white light into magenta.",
  hint = "Red and blue must travel equally far before they mix again. Count the squares.",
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

-- ── Boosts ───────────────────────────────────────────────────────────────────

{ id = "brighter", name = "Brighter", unlock = "BOOSTER",
  goal = "The thick ring needs bright light.",
  tip = "Light on the bolt fills a Boost",
  hint = "One beam has to go straight through. The other has to reach the bolt.",
  map = [[
    .    .    .    Rv   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    R>   .    .    ?+WN .    .    *R>!
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "below", name = "From below",
  goal = "Fill the Boost from the other side.",
  tip = "The bolt must face the light that fills it",
  hint = "The lower Light can fill the Boost. Which way must the bolt face?",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    G>   .    .    ?+WS .    .    *G>!
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    G>   .    .    ?/   .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "wash", name = "Wash it out",
  goal = "Clear the blue out of the Boost and light the red ring.",
  tip = "A beam slowly washes a Boost clear",
  hint = "The red beam washes blue away. What keeps the Boost blue?",
  map = [[
    .    .    .    Bv   .    .    .
    .    .    .    .    .    .    .
    .    .    .    ?#   .    .    .
    R>   .    .    +WNB .    .    *R>
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "twocolors", name = "Two from one",
  goal = "Turn yellow into red on the left and green on the right.",
  hint = "Yellow is red and green. Each Boost can keep one and weaken the other.",
  map = [[
    .    .    Rv   .    .    .    Rv   .    .
    .    .    .    .    Rv   .    .    .    .
    .    .    .    .    .    .    .    .    .
    *R<  .    ?+EN .    @EW  .    ?+WS .    *G>
    .    .    .    .    .    .    .    .    .
    .    .    .    .    G^   .    .    .    .
    .    .    G^   .    .    .    G^   .    .
  ]] },

{ id = "itself", name = "One little Light", bright = 0.75,
  goal = "One Light is enough for a bright ring.",
  hint = "Split off some of the light and use it to fill the Boost.",
  map = [[
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    ?/   .    ?\   .    .    .
    .    .    .    .    .    .    .
    R>   ?@NE .    ?+WN .    .    *R>!
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
  ]] },

{ id = "strongred", name = "Strong red",
  goal = "Light the green ring, and the red one brightly.",
  hint = "The Orb on the right already sends red to the left. That can fill the Boost.",
  map = [[
    .    *G^  .    .    .    .    .
    .    .    .    .    *R^! .    Gv
    .    ?\   .    .    .    .    ?/
    .    .    .    .    ?+SE .    @NEW
    .    .    .    .    R^   .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    R^
  ]] },

{ id = "cyan", name = "Cool colors",
  goal = "Turn white light into cyan.",
  hint = "Cyan is green mixed with blue. What could you shine onto the bolt?",
  map = [[
    .    .    .    .    .    .    .    .
    .    .    G>   .    ?@S  .    .    B<
    .    .    .    .    .    .    .    .
    .    Gv   .    .    .    .    .    .
    R>   @E   .    .    ?+WN .    .    *C>
    .    B^   .    .    .    .    .    .
    .    .    .    .    .    .    .    .
  ]] },

{ id = "tight", name = "Too faint", bright = 0.18,
  goal = "Light both rings, the thick one brightly.",
  hint = "One Mirror turns red down and blue up. The blue is too faint, so fill a Boost with blue as well.",
  map = [[
    .    .    *B^! .    .    .    .    .
    .    .    .    .    .    .    .    Gv
    .    .    .    .    #    .    .    .
    .    .    ?+SE .    .    .    .    ?\
    .    R>   ?\   .    .    .    .    @NEW
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    B^
    .    .    .    .    .    .    .    .
    .    .    *Rv  .    .    .    .    .
  ]] },

{ id = "evenmore", name = "Brighter still", bright = 3,
  goal = "This ring needs more than one Boost.",
  hint = "Both Boosts need light on their bolts, but only one Light shines from above.",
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

{ id = "letblue", name = "Let blue through",
  goal = "Green is holding blue back. Set blue free.",
  hint = "Blue shines once both green beams are dimmed. Red on their bolts does that.",
  map = [[
    .    .    .    .    .    .    .
    R>   ?@ES .    ?\   .    .    .
    .    .    .    .    .    .    .
    .    .    .    .    .    .    .
    G>   +WN  @S   +EN  G<   .    .
    B>   .    +WN  .    .    *B>  .
    .    .    .    .    .    .    .
  ]] },

-- ── Living light ─────────────────────────────────────────────────────────────

{ id = "memory", name = "It remembers", tidy = true, hold = 3,
  goal = "Make green win, then take your Block away.",
  hint = "Red keeps green dark. Block the red beam for a few seconds, then drag the Block back.",
  after = "Watch the green ring. Does it stay lit without the Block?",
  map = [[
    .    .    .    .    .    .    .    .
    .    .    .    o    .    .    .    .
    .    R>   +WS  @EN  ?#   .    \    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    \    .    .    @WS  +ENR G<
    .    .    .    .    .    .    .    .
    .    .    .    .    .    *Gv  .    .
  ]] },

{ id = "heartbeat", name = "Heartbeat",
  goal = "Make each ring flash three times.",
  hint = "Follow blue from its Orb. Which color should it switch off?",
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
  goal = "Get this machine going again: the red ring must flash 3 times.",
  hint = "The lowest blue Light never lets red shine. Keep it out.",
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

{ id = "round", name = "Round they go",
  goal = "Make all three rings flash, one after the other.",
  hint = "Red dims green, green dims blue, and blue has to get back to red.",
  map = [[
    .    .    .    .    .    .    .    .
    .    .    .    *R^~ .    Gv   .    .
    .    R>   +WS  @EN  .    ?+NW .    .
    .    .    .    .    .    ?@SE *G>~ .
    .    .    .    .    .    .    .    .
    .    .    ?\   .    @WS  +EN  B<   .
    .    .    .    .    *Bv~ .    .    .
    .    .    .    .    .    .    .    .
  ]] },

{ id = "faster", name = "Faster", flashes = 4, within = 14,
  goal = "Make the red ring flash 4 times in 14 seconds.",
  tip = "Every change restarts the count",
  hint = "Brighter light fills and clears a Boost faster. Bring the Lights closer.",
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

{ id = "five", name = "Five in a circle",
  goal = "Make all five rings flash.",
  hint = "Two Lights have no Boost yet. Which beam should reach each bolt?",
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

{ id = "loud", name = "Loud and clear", bright = 0.6,
  goal = "Make the thick ring flash brightly.",
  hint = "First get the machine going, then boost the beam on its way to the ring.",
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

{ id = "onebeam", name = "One beam, three colors",
  goal = "Make all three rings flash.",
  hint = "The three colors take turns. Could they share one way to the rings?",
  map = [[
    .    .    .    .    .    .    .    .
    .    .    *B^~ .    .    .    Gv   .
    .    .    .    R>   +WS  @ES  +NW  .
    *G<~ .    ?%E  .    .    ?@W  @SW  .
    .    .    .    .    \    @WN  +EN  B<
    .    .    *Rv~ .    .    .    .    .
    .    .    .    .    .    .    .    .
  ]] },

{ id = "wake", name = "Wake it up", tidy = true,
  goal = "Start the upper machine, then take your Block away.",
  hint = "The lower blue beam keeps red off. Help green take over in the lower machine.",
  after = "Watch the red ring. Let the upper machine run",
  map = [[
    .    .    .    *R^~ .    .    .    .
    .    .    .    .    .    Gv   .    .
    .    R>   +WS  @EN  .    +NW  .    .
    .    .    .    .    .    .    .    .
    .    .    \    @W   .    +EN  B<   .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    B>   +WS  @EN  ?#   .    \    .
    .    .    .    .    .    .    .    .
    .    .    .    .    .    .    .    .
    .    .    \    .    .    @WS  +ENB G<
    .    .    .    .    .    o    .    .
  ]] },
{ id = "yours", name = "Your own rhythm",
  goal = "Build a machine that makes all three rings flash.",
  hint = "Each Orb sends light to a ring and on to the next Boost. Make a loop.",
  map = [[
    .    .    .    .    .    .    .    .
    .    .    .    .    .    Gv   .    .
    .    .    ?/   .    .    ?+NW .    .
    .    .    .    .    .    ?@ES *G>~ .
    .    *B<~ ?@NW .    .    .    .    .
    .    .    ?+SE ?@SW .    ?+EN R<   .
    .    .    B^   *Rv~ .    .    .    .
    .    .    .    .    .    .    .    .
  ]] },
}

return Levels
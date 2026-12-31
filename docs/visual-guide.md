# Visual guide

A quiet instrument made of glass and light. The player builds something beautiful and
understands why it works. (By Astra, the game's art director.)

## Engine and limits
- Lua and LÖVE, on an iPhone in portrait. Also playable on a computer.
- 60 fps on the phone: 16.67 ms for the entire frame.
- Measure the board in cells, the interface in points, time in seconds.
- Check the smallest phone and a crowded machine, not just level 1.
- Reuse meshes, textures and particles. Keep beams batched.
- What is new to the graphics card or takes a while to make is made before it is needed: see game/ready.lua.
- No full-screen effects or new render targets for small interactions.
- Every shader needs a readable fallback.
- The simulation is independent of drawing; glass advances at 60 Hz.
- Never change the rules, input timing or sound timing for an effect.

## Color and readability (values are in game/style.lua)
- Saturated color means light. Everything the player touches is neutral.
- Controls on the board are thin, flat, open lines in ivory with a dark edge. They are always at the piece itself,
  on its frame and just outside, and as large as a finger needs however small the squares are.
- What is around a selected piece steps back, as far as its controls go and softly beyond: pieces and slabs to 0.28,
  rings to 0.30, lines to a quarter. Light never does, nor what is lit in a ring: it is the answer. No plate, no
  circle. Not for what has no controls, nor while something is in the hand or a hint shows.
- The two arrows take the side with the most room: of a Boost across from its neck, of a Light with its colors
  across from them and none on its beam, red first. There they stay while the piece is turned. At the edge of
  the screen everything moves inwards, nothing is cut off. Under an arrow or a color no other piece takes the tap.
- A Light can have any color a ring can. All are equally strong: a white one gives a third of each color. A color that is on the
  board before it can be made (yellow, violet, orange) is a promise that a later level keeps. The player's own Light has red, green and blue.
- A beam is one solid color. No white streaks or white impact flashes.
- Two beams that run into each other head-on open like trumpets and are pressed flat against each other, each in its
  own color, and its motes are flung aside. They never overlap or mix, nor do their glows, for by the
  rules nothing mixes there. The brighter one pushes the other back.
- An effect takes its color from the light that caused it.
- A ring says why not. From the wrong side: the light lies on its outside, the arrow still shows the way in. Another color:
  it stands at the gate, next to the one that is wanted. Both have one amber cross, but not on a ring that has all its beats: what comes between them isn't wrong. Too weak: it goes in, ends before the middle,
  and fills the ring as far as it is enough. A ring that wants beats: light that only stays gathers at its gate, and the middle is
  dark. Only a beat gets there, and fills its part.
- Nothing on a board breathes. Only light moves.
- Keep every color connected to its origin, including inside glass.
- **One law for all glass:**
  1. Light goes in at a flat side and out at a point.
  2. It looks for a way out. If there is none it comes to rest, and the glass lights up with it: a Block, an Orb without points, the belly of a Boost.
  3. Colors that share a way out become one (Orb). Where each has a way out of its own they part (Prism).
  4. Light that rests carries its own colors along and stops the others (Boost). It fades by itself in half a second unless more comes in.
  5. Light that can't get in, or can't go on, spreads over the surface and fades. It is never a solid thing.
- **So light in glass has three looks, the same in every piece:**
  - **It flows:** strands and motes from the way in to the way out. **In an Orb one sees the colors combine.** Each comes in at its flat side as its beam and
    opens there like a spotlight, the wider the stronger it is, with soft edges and clear glass around. Where they lie over each other their light is
    added up for real, and that is the new color: red and green are yellow from the middle of the glass on, and three are white in the
    middle, with yellow, magenta and cyan where only two meet. It gathers again and leaves at the point, or at each of them, as wide as the beam outside. At 44 points one
    sees three things at a glance: one color at its side, the other at its own, and the new one between them. No line between two colors, no whirl, no
    ball. For that an Orb is nearly as large as a Block: its flat sides are 0.36 of a square from the middle (a Block 0.375, the flat side of a Boost 0.27),
    its points reach to 0.49. The new color is the largest thing in it, and there is clear glass in the corners. The strands follow the light, each with one bend to the point, slower where it is wide and quicker as it gathers: a texture in it, never the thing itself.
    One color alone runs straight on or round one bend, and parts to several points side by side. In a Prism each color goes to its own
    point. The same shows with the motes still or gone, and without shaders.
  - **It rests:** the beam pours into a pool. One light, never a beam and a dot. It crosses the edge as bright and wide as it was outside,
    fans out, slows and dissolves. It collects against the far wall and along the rim. **A full pool fills the glass completely**, up to every
    edge and corner, also beside the way in: no dark space is left. That light flows in and collects is shown by more light on top of the pool, never by
    darkness beside it: the stream is brighter, the wall across the brightest, and the quietest place still has two thirds of that. Depth comes from soft
    shades, rim and shine. White is white, without a tint: where it is quieter it stays nearly as bright, for less of it would be gray. Until it is full (a tenth of a second or two, or with hardly any
    light) it rises from the way in and the wall across. With several, each color is its own at its mouth, a faint one at a small one, and from the middle on they are what
    they make together, added up as in an Orb with a point: brightest where they lie over each other, never brown or gray, and no border around it. When nothing more comes in
    A ring takes light into its heart this way, as far as it can go. It is full too, but its arcs are always brighter, and in one that counts there is a thin dark
    line between the two: one sees at a glance how many are missing. A Light is the same seen backwards: a pool in the bulb
    that runs together into the beam. In a Prism the beam pours over the bevel and parts there, with no dot where it divides.
  - **It is turned away:** brightest where it meets the glass, from there it runs along the curve to both sides, thinner and thinner, and is gone. One sees
    through it, and its motes move outwards. It is a sheen that follows the outside closely, never a cap, a filling or a round glow, and has the color of
    what doesn't go on. The beam keeps its own color up to the glass. On a Light there is less of it, and it is gone before a quarter of the way
    round: it must never look as if the Light shone in that color. On a ring it is smaller too, for a ring has signs of its own.
- In the sandbox a tap turns a Block to steel, and back.
- A beam already glows: its own edge, about 0.7 cells wide, and beyond that the light of the room. An effect next to one has
  to be clearly more than that or nobody sees it: compare pictures with and without it. Where there is no light of the room (small
  boards) the glow is 1.1 to 1.8 cells wide instead.
- Width means strength, in proportion: what a beam is wider than the faintest one is its light. Never fake strength to
  celebrate a move.
- A beam begins at the point of a piece, not under it. One that is wider than the opening of a piece flows in and out like through a neck: on half a square it gets as
  narrow as a point (0.23 of a square and a little more) or a flat side (0.30) and has its width again after that, side by side on what room there is.
  The light of a single Light is never that wide. Nothing narrows at a Mirror, a ring, a Block, or where light is turned away.
- **A Boost** is one flask of clear glass, as plain in the tray as on the board. What pours down the neck fills the neck and the whole belly
  up to where the point begins, and the point stays clear: it can't leave. A beam from the flat side runs through clear glass unchanged. Where its own color rests,
  it opens into that light, gets stronger and gathers again at the point, wider than it came in. Other colors are turned away at the mouth.
  Of a mix only the part they have in common goes in, thin at first. When the glass is full and the player has done it, a glow runs along the
  new beam once (15 cells/s). It is heard and felt as long as the glass takes, winding up or leaning on it. What a machine does to its Boosts is heard for a few rounds after a touch, as glass and light, and then it is silent, and the first time it goes on by itself is a moment (A3).
- Amber warns, and says "not here". Pink-red is only for what is lost for good, a reset or an empty board, not for
  putting a piece back.
- Red is a triangle, green a square, blue a circle, for whoever turns on Shapes.

## The light in the room (game/light.lua)
Beams and lit glass shine on the board around them, and what has no light of its own catches some on the edge that faces it.
So the board is a place, and a piece stands in it. It may be what one remembers of this game: how strong it is and how far it goes is
open, and the numbers below are only how it is now. The limit is reading: one still sees at a glance where every beam goes, what
a ring wants and what is too weak.

- **Only light that is there.** From beams as far as they go, glass and rings that are lit. Never from arrows, wanted colors, hints,
  a selection, sparks or a glow that runs along a beam. It changes in the same picture as the light.
- **Every spot has one color or none.** The nearest light wins, and where two are as near it is dark: colors mix in an Orb and
  nowhere else. The light rises slowly out of that dark, or it would be a line, a ray or a diamond.
- More light of one color reaches further, it isn't brighter: a full sandbox doesn't become fog. Black stays black
  where no light is near.
- It lies under the beams and never changes them, a ring or a control. Lit glass keeps its own color. Steel, Mirrors and glass throw
  a soft shadow that is gone after three squares.
- What steps back around a selected piece does so with its edges. The light on the board doesn't.
- Strength: 0.85 at rest and for all the player does, 0.60 while a machine changes by itself, 1.5 s from one to the
  other. While a solved level plays it goes down to 0.40 in 0.2 s and comes back with the last ring in 0.45 s.
- What a machine does it follows a little later (0.16 s to come, 0.34 s to go), or a board that beats would flash. With reduced motion
  it doesn't, everything else is the same.
- Half a square beside a strong beam it is about 50 of 255, 28 at one square, 9 at one and a half, nothing after five. Squares smaller than 26 points lose
  the light on edges, at 20 it is gone. Around the running puzzle of the title it ends sooner and softly, without a border.
- Not in the small boards of the dial and the hints, nor in the tray: nobody would see more than a haze.
- Of Astra's limits these hold: only actual light, one hue in each spot and dark between two, under everything that counts,
  no light into the interface, the same with reduced motion, no border on the title. Two don't, because the light that goes further was chosen:
  she ends it after 1.35 squares and has at most 16 of 255 beyond 0.4.
- Cost: a map of 6 texels for each square (4 on a large board), made only when light changes, at most every second picture for a
  machine, and never two in one picture. A phone that can't do it has the board without it.

## Motion
- Light changes immediately. The response to that change may linger.
- The answer to a finger is there in the next frame. What happens often is done in 0.10 s, only
  rare rewards take longer, and nothing blocks the next touch.
- A tapped Mirror is on its new side at once. Only the last 30° turn into place, centred, in 0.065 s ease out, even on a second tap. With reduced motion it is there at once.
- 0.08 s: touch and snap, the bin opens. A piece falls in, lands at 0.088 s for the eye, the ear and the hand, and the tray is back at 0.18 s. A press on a slot brings it back at once, under the finger.
- The marks come with the corners, at full size. Only their opacity rises, 0.08 s ease out, at once with reduced motion. What is around them steps back in 0.08 s (0.10 s to come again).
- 0.08 s: the mark, the point or the color that was used gives a little (0.06 of a square, 3 points at most). Only that, never
  the whole piece, and the same whether it was tapped or slid.
- 0.10 s: settle and release. 0.12 s: a part of a ring fills. 0.14 s: a double tap zooms.
- 0.16 s: light that has just changed. 0.25 s: a square refuses a piece.
- Ease out for contact: 1-(1-t)^3. Smoothstep for a soft change. Fade light with (1-t)^2.
- Springs only for physical pieces, and the dial of the levels. What belongs to the level stands still.
- What shows under a piece in the hand is what happens if it is let go of now: its square, amber, the bin or nothing.
- Missed, returned and lost are three things. Only a square that is taken says no, and amber corners show which, after a tap
  and after a drag. Without a square a piece is just back where it was. A reset is lower and wider than the bin.
- One answer to each event: a flash fills its part of a ring, and the whole ring stays quiet. It is heard because it
  counts, on the frame its part fills, never because something is bright.
- **What the light answers.** A Mirror set down, moved or turned: the color of the new way runs over the table under
  the beam, 4.5 cells at most, never past what stops it. An Orb that makes a new color, or a Prism that takes one apart: it
  comes out at the points, in place of that. Only the first one the light comes to. A ring: the light around it swells until that
  reflection is there, 0.105 s, once for every change and never because a machine lights it again. A second ring around it is the end of a level.
- **A solved level plays what the player has built** (finale.lua, finale_view.lua). Light runs once more from every Light,
  what it passes answers, the rings keep it until the last one has its own. Then all let go together, and it comes home
  into the way on. Where the pieces stand is the rhythm, the colors are the melody: another answer is another piece of
  music. 1.2 to 2.4 s, only out of the light that is there. From the rings to the lens takes 0.54 s. It starts filling on arrival
  (0.22 s ease out), the tail still coming for 0.133 s. With reduced motion, only the fill, 0.25 s smoothstep.
  Nobody waits for it: the way on works from the first frame.
- A finished chapter adds its ten rings around the way on, the last level of all the rings of every chapter. Once.
- Beam flow: 2.6 cells/s (Style.FLOW). Never restart it on an edit.
- A beam is even: its width is its strength and nothing else, and the light around it is a still, narrow edge. What flows are its
  motes. No waves: two things for one job, and many beams side by side looked frayed. Where there are no motes (the small boards of the hints and the dial, a phone that
  can't make them, a board seen from far away) it still swells gently, or it would stand still. Between 32 and 20 points a square one goes softly over into the other.
- **A beam is made of motes** (game/energy.lua), so fine that one sees threads that flow and never a dot: lighter and darker shades of
  its own color, more of them the stronger it is, at the speed of the flow. In glass they show what a piece does: they take on the
  new color where the light does in an Orb, part in a Prism, go out of the glass into the beam in a Boost, get slower and are gone where light comes to
  rest, run along the outside where it is turned away, fan out in a ring. The light itself still changes at once. What was on its way when the player took its way comes apart like a wisp, thinner from the
  first picture on, and the last of it is gone after 0.45 s: that is the only thing that remembers. It never looks like a beam, and where
  there is light of another color now nothing of the old one stays. Only what is on the screen has motes, as many as in a
  level however full the board is; if that is too much, all have fewer, evenly. Strength 1; more looks like hair. Nothing in them may look like a flash to count.
  None with reduced motion or Shapes, and none on small boards but the title's running puzzle.
- No two swells in a row are alike, and no two Lights near each other swell in step. Never in groups: those look like
  flashes to count.
- Motion explains direction, cause, material or progress. Otherwise stop.
- Reduce motion removes embellishment, never information or the state of a machine. Beams are
  flat then, without pulses.

## The hand (haptics.lua)
- A change of resistance, not a notification. Lifting goes from soft to sharp, landing from sharp to soft; a notch has no tail, a
  no has no edge. Every material as it sounds, on the same clock.
- Only what the player does, and the first ring that answers it within 0.45 s, once. Nothing for buttons, and nothing a machine
  goes on doing. The next change ends what still answers the last one. Of what comes together the most important counts: home, a
  piece, a ring, a notch.

## Interface
- White (Style.glyph) is what a tap does something with. Gray (silver, or mute for what is closed) only says something:
  the number in the bar, how many of a piece, a chapter's name. The name of the game is the one exception.
- The interface is made of what is on the board: rings, corners, a mirror's slash, glass. No plates,
  no boxes, no lines around things. Nothing stands under the tray, the bar or a line of text.
- Everything is one of four things, and looks and works the same wherever it is:
  - **A ring.** Open on one side it waits: a level to solve, a chapter with something left in it. Closed
    always means solved, in the light of the first ring that wants a mix, or else of the first. What can't be
    reached yet is a small filled dot, never a ring.
  - **The way on** is an arrow into a ring: back to the board, to the next level, to the one in a chapter
    that is next. The number says which; without one it is the player's own board. A closed ring has no way in, so
    there the arrow stops just outside. On a solved board this ring is a lens of glass, with the light of the level moving in it:
    every color its rings wanted, and no other. It gives under the finger like a thing, and let go its light opens over
    the screen into what comes next. What is left in the tray moves aside for it.
  - **A door** is a small picture of the place it leads to: a board, or the circle of the levels. The title
    always has the puzzle the player was at last, running, and under it, from left to right, the levels, the way back into
    that puzzle and the player's own board. They never change places, wherever one comes from; until it is earned the last
    place is empty. Before a reset there are two, the board as it is and as it would be: a tap takes one of them.
  - **A switch** is a small way of light. Off, its ring waits at the lamp and dots show where it can go. On,
    it is on the other side and light runs into it. All beams on that screen do what the switches say:
    without motion they lie still, with shapes on they carry them, still moving, and the rings show them too. The
    lamp is a soft light, not a thing. The sign for motion is a short beam: a swell runs along it, or it is flat.
- Color in the menus is only ever light from a board: the ring of a solved level, a board behind a door. The
  light of a switch, and of a chapter that is all solved, is white: it belongs to no one level. The only
  others are the three shapes, in the colors they stand for, and pink-red for what removes.
- What can be seen isn't said as well: no heading over a screen, no count beside rings, no number under a
  single piece. What has nothing to do right now isn't there.
- What is closed shows what is missing for it: those rings light up themselves, and stay open. A second ring
  around one only ever means that it is touched. A closed chapter has as many rings around its lock as it takes to
  open it, and nothing else.
- **The levels are a dial.** It turns one to one with a finger, with a notch for each; the arrow at the top stands
  still, and the board of the level there is in the middle. A tap on a ring turns it to the arrow, one there or in the middle
  plays it. Every level that comes to the middle is one tooth, heard, felt and seen on the arrow; what only goes by on the way to a
  tap is none, and a closed one only says no. The small turn with which it comes to rest when the screen opens is all that says so.
- A chapter that has just opened lights up along its ring, once, on the next visit to the levels, when the circle has come to
  rest (0.24 s). Its ring is open, and can be touched, from the first frame.
- The player's own board is 32 squares across and 36 down, and there is no home on it: a double tap goes far, shows all of it and comes near again, always
  where the finger is. It is seen from where it was left. The first time a square is 44 points on a phone of 390.
- The sandbox comes with level 12, with the pieces of the levels that are solved. Nothing hints at it before. The next
  time on the title light goes on out of the board there, over Mirrors, to its place, and the pieces come along: once, 1.5 s.
  A new piece comes the same way.
- When the last level is solved the endless puzzles come, behind the last chapter. Nothing hints at them before: no dot, no lock, and the chapters are in the middle. On the way
  from that level to the levels their sign draws itself, once, in 0.9 s, with a glint at its tip. Their page has ∞ for its mark. On their boards the ring in the bar is empty, and an arrow on beside it
  goes past a puzzle.
- Familiar signs stay where a new one would only slow people down: back, the gear, the bulb, two arrows in a
  circle, the can, the lock, the loudspeaker. The bulb has a screw of steel, and is lit as
  long as what it brought is there. It rings for the first hint; the next ones are a touch, and asking for the same again is silent.
- What is on the board as a level comes belongs to the board, and stands on a slab. What is the player's is in the tray, all of it:
  a piece that is there already doesn't look as if it could be moved.
- While a piece that lay on the board is in the hand, the tray is a bin, from the first frame on: it opens and lights up
  under the piece, which gets smaller there, and takes it. Then the tray is back, in a level with that piece. It is white,
  not pink-red: nothing is lost. A piece that is just being taken out leaves the tray as it is, with corners at its place.
- Four corners: this is what your finger is on, or what the next tap is about. Something round gets
  a ring instead. They are there in the frame of the touch.
- Glass asks, and only before something is lost for good. Nothing explains a level before it is played. It is the only thing that covers the board, which goes dark and runs on. No is on the
  left. Next to the glass is no, and so is back.
- Lines are 2 points, thin ones 1, rings in their light 3. Ivory-white is for what counts now, silver for
  what only says something, mute for what is closed or used up, the darkest for what does nothing right now.
- Newsreader for the names of the game (48, and 23 for the line under it), its chapters (40) and the sandbox (20), never italic. Space Grotesk for what is read at a glance: numbers 14 to 23. Nothing under 11.
- Touch targets are at least 44 points and never overlap. Icons are 24.
- Around the puzzle of a level are two more squares on every side, for a way of one's own; only level 4 has none, where that
  would lead around its idea. They are board like the rest.
- Every chapter has a world of its own, in its levels only, which one knows at a glance (L1). It may be lighter than the usual dark, as
  long as nothing is harder to read. Now it is only a dark of its own (Style.setChapter). Menus and the sandbox have the usual one.
- Nobody waits. A tap acts when the finger lifts, and the new screen takes the next one in its first
  frame. Only a finger that was down before does nothing there.
- Coming takes 0.12 s, going, a switch and another chapter 0.10 s: 1-(1-t)^3 both ways, so most of it is in the
  first frames. A new board is simply there. Reduce motion: a fade of 0.08 s.
- A piece in the tray gives by 7% under the finger. Let go, it comes back in 0.08 s, linearly like the other buttons.
- A switch turned back halfway takes the same 0.10 s from where its ring is now. With reduced motion the ring goes across at once.
- What is there but closed only says no, and shows why. It doesn't give under the finger.

## Words
- Show it first. A word is for what no picture can say, and there is none on or around the board.
- The only ones left are the names of the game and its chapters, "Endless" with its four difficulties, and "Sandbox", the first time it is there. One that has to come sounds like a friend who
  sits next to you, never like a manual. No questions, no warnings, no praise.
- An idea is shown by a small real machine in the place of the tray (game/snippets.lua): how it is, one
  thing a hand does, what the light makes of it. Real rules, other colors than the level, not its answer.
- A hand on the board shows only what to do, never what comes of it. It looks like a real one at work,
  comes when somebody hesitates, and is gone with a touch: 3 s without one for the very first move and with a
  piece of the tray picked, 4.5 s for everything else, and 10 s where the control is what the level is about. In levels 1 to 5
  it also comes to whoever gets nowhere for 8 s, however much they tap and whatever they knew before: it brings a piece, then it taps
  one, and a Mirror leans under it the way it would turn. Until then nothing points: corners only mark what is selected.
- Dots run where light is wanted, into a ring or the neck of a Boost, always the way light would go.
- Dots from a piece in hand are what the light will do if it is let go of here, in its color, worked out by the rules, for every
  piece alike. No light, no dots. A piece that lies there has none: its light says it.
- What the board shows already, or what needs nothing from the player, isn't shown again.
- Try every new picture on somebody who doesn't know the game. If they need a word, change the picture.

## References: take the qualities, not the looks
- LYNE: the board explains itself; almost nothing competes with the path.
- Mini Metro: editing a live network and watching it answer immediately.
- Osmos: luminous material, movement with purpose, generous darkness.
- Monument Valley: the little satisfaction of moving a precise mechanism.

## Moments, in order of importance
1. A turn or placement changes the path of light.
2. A piece comes into the hand, finds a square and settles.
3. Light reaches a ring and the ring accepts it.
4. Glass mixes, separates, stores or releases light.
5. A machine finds its rhythm.
6. The player solves a level or finishes a chapter.
7. A piece is refused, removed or returned.

## Never
- Shake the screen, stop time, kick the camera or animate the background.
- Hide, dim or pause a working machine to celebrate it.
- Add decoration merely to fill a quiet moment.
- Reward a correct move before the board itself establishes it.
- Add several effects at once. Tune one, on the phone, first. New ones are multiplied by
  prefs.effects, which a script can set, to compare.

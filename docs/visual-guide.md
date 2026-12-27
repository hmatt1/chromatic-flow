# Visual guide

A quiet instrument made of glass and light. The player builds something beautiful and
understands why it works. (By Astra, the game's art director.)

## Engine and limits
- Lua and LÖVE, on an iPhone in portrait. Also playable on a computer.
- 60 fps on the phone: 16.67 ms for the entire frame.
- Measure the board in cells, the interface in points, time in seconds.
- Check the smallest phone and a crowded machine, not just level 1.
- Reuse meshes, textures and particles. Keep beams batched.
- No full-screen effects or new render targets for small interactions.
- Every shader needs a readable fallback.
- The simulation is independent of drawing; glass advances at 30 Hz.
- Never change the rules, input timing or sound timing for an effect.

## Color and readability (values are in game/style.lua)
- Saturated color means light. Everything the player touches is neutral.
- Controls on the board are thin, flat, open lines in ivory with a dark edge. They never
  cover a piece, the opening of a ring, or the place where a beam goes in or out.
- A beam is one solid color. No white streaks or white impact flashes.
- Two beams that run into each other head-on stop there and spray out to the sides, each in its
  own color. They never overlap. The brighter one pushes the other back.
- An effect takes its color from the light that caused it.
- Keep every color connected to its origin, including inside glass.
- A beam already glows. An effect next to one has to be wider than that glow (about 1.1 cells)
  or nobody sees it: compare pictures with and without it.
- Width means strength. Never fake strength to celebrate a move.
- Amber warns; pink-red removes.
- Red is a triangle, green a square, blue a circle, for whoever turns on Shapes.

## Motion
- Light changes immediately. The response to that change may linger.
- 0.08 s: touch and snap. 0.16 s: optical response and small interface parts.
- 0.12 s: a square takes hold, a piece in the trash shrinks away.
- 0.24 s: settle and release. 0.35 s: a ring accepts light.
- Ease out for contact: 1-(1-t)^3. Smoothstep for a soft change. Fade light with (1-t)^2.
- Springs only for physical pieces.
- Beam flow: 1.6 cells/s. Never restart it on an edit.
- No two swells of a beam in a row are alike, in height, length or the space between them, and no
  two Lights near each other swell in step. Never in groups: those look like flashes to count.
- Motion explains direction, cause, material or progress. Otherwise stop.
- Reduce motion removes embellishment, never information or the state of a machine. Beams are
  flat then, without pulses.

## Interface
- The interface is made of what is on the board: rings, corners, a mirror's slash, glass. No plates,
  no boxes, no lines around things. Nothing stands under the tray, the bar or a line of text.
- A ring open on one side waits: a level to solve, Continue, the chapter that shows. A closed ring in
  the light of a level's first target is solved. A small arrow points into the ring that is next.
- Four corners: this is what your finger is on, or what the next tap is about. Something round gets
  a ring instead. They are there in the frame of the touch.
- Glass asks. It is the only thing that covers the board, which goes dark and runs on. The answers are
  always at the same height, no on the left. Next to the glass is no, and so is back.
- Lines are 2 points, thin ones 1, rings in their light 3. Ivory-white is for what counts now, silver for
  what is there, mute for what is closed or used up, the darkest for what does nothing right now.
- Newsreader for names and places (40, 21 to 26), italic for the way on (Play, Next). Space Grotesk for
  what is read at a glance: numbers 14 to 17, hints 15, answers 18 bold. The name of a screen is in
  capitals, 12 bold, spaced by 2. Nothing under 11.
- Touch targets are at least 44 points and never overlap. Icons are 24.
- Every chapter has its own dark, in its levels only (Style.setChapter). It is never lighter than the
  usual one. Menus and the sandbox have the usual one.
- Nobody waits. A tap acts when the finger lifts, and the new screen takes the next one in its first
  frame. Only a finger that was down before does nothing there.
- Coming takes 0.12 s, going, a switch and another chapter 0.10 s, a button let go 0.08 s: 1-(1-t)^3 both
  ways, so most of it is in the first frames. A new board is simply there. Reduce motion: a fade of 0.08 s.
- What can't be used right now doesn't answer the finger, it only says no. The reason is at the finger.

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
  prefs.effects, which a tap on the build number in Settings changes, to compare.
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
- Motion explains direction, cause, material or progress. Otherwise stop.
- Reduce motion removes embellishment, never information or the state of a machine. Beams are
  flat then, without pulses.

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
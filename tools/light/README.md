# The light in the room: to look at it and to measure it

`game/light.lua` is the light itself, `docs/visual-guide.md` says what it should be. Nothing here belongs to the game.

| | |
|---|---|
| `main.lua` | Runs the real game with and without the light: `shots`, `film`, `bench`, `measure`. How is at its top |
| `sheet.py` | Pictures of `shots` next to each other |
| `truth.py` | After `shots <folder> 12,21,30,44`: does it show colors that nobody made, and can the faint beam still be seen? `truth.py <folder> on` |
| `flicker.py` | How calm a board is while a machine beats: `film <folder> beat on` and `off`, then `flicker.py <film> <film>` |
| `gputime.patch` | For our LÖVE: Metal's own GPU time and the heat of the phone, in `love.graphics.getStats()`. **Never compiled** so far, since that takes a Mac |

## On a phone

Only in a TestFlight build with `game/measure.lua` and the line marked MEASURE in `main.lua`. To take it out, delete both.

- **Tap with three fingers:** the light goes off, or on again.
- **Hold three fingers for a second:** it measures for four minutes, with nothing to do. Unplug the phone, brightness as when playing, no
  low-power mode. Then make a screenshot, or tap to copy it as text. The next tap leads back into the game.
- What to look for: amber numbers (a lost picture), `card` of "light" less "today", and whether the lines of the three minutes rise.

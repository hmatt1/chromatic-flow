# The light in the room: to look at it and to measure it

`game/light.lua` is the light itself, `docs/visual-guide.md` says what it should be. Nothing here belongs to the game.

| | |
|---|---|
| `main.lua` | Runs the real game with and without the light: `shots`, `film`, `bench`. How is at its top |
| `sheet.py` | Pictures of `shots` next to each other |
| `truth.py` | After `shots <folder> 12,21,30,44`: does it show colors that nobody made, and can the faint beam still be seen? `truth.py <folder> on` |
| `flicker.py` | How calm a board is while a machine beats: `film <folder> beat on` and `off`, then `flicker.py <film> <film>` |
| `gputime.patch` | For our LÖVE: Metal's own GPU time and the heat of the phone, in `love.graphics.getStats()`. **Never compiled** so far, since that takes a Mac |

## On a phone

There was a measuring screen for TestFlight builds (three fingers), up to build 233. Before the release it was taken out; `git show 4a7900a:game/measure.lua` has it, and the line for
`main.lua` is in the same commit.

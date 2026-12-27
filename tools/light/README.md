# The board as one lit place: prototype and measuring screen

Nothing in `game/` knows about this. `light.lua` wraps the drawing functions of the renderer from outside.

| | |
|---|---|
| `glow.lua` | The look `glow`: light that goes on for 5 squares, and every spot has the color of one light. A list of lights, eased in time; one compute pass to a map of color and distance; the board and the edges lit from it |
| `light.lua` | What all looks share, how they get into the renderer, and the other three: `near` (Astra's target), `room` (3 squares, within her limits), `far` (radiance cascades, to compare) |
| `measure.lua` | The measuring screen for a TestFlight build |
| `gputime.patch` | For our LÖVE: Metal's own GPU time and the heat of the phone, in `love.graphics.getStats()` |
| `main.lua`, `run.ps1` | `run.ps1 watch 45` to look at it (keys 1 to 5, up, down), `shots <folder>`, `check <folder>`, `bench <folder>`, `measure`, `hold` |
| `check.lua` | Measures pictures against the table in `m/light.md` |
| `bench.lua` | What each pass costs on this computer |
| `sheet.py` | Pictures next to each other |
| `truth.py`, `flicker.py` | Whether a look shows colors that nobody made; how calm it is while a machine beats. `run.ps1 film <folder> beat` makes the film for that (needs ffmpeg) |

## Into a TestFlight build

1. Copy `light.lua`, `glow.lua` and `measure.lua` into `game/` (`tools/ios/prepare.py` packs everything in there).
2. In `main.lua`, at the end of `love.load`: `require("game.measure").install()`
3. If the card's time is to come from Metal itself: apply `gputime.patch` to the fork (`git apply --ignore-whitespace`, made for
   its commit 2d69e3ad), push it, and put the new commit into `LOVE` in `.github/workflows/ios.yml`. Without the patch the
   screen measures in its own way, by painting a picture eight times and waiting for it. **The patch has never been compiled**, since
   that takes a Mac: run `gh workflow run ios.yml` for the simulator first.
4. Take them out again before a build for players.

## On the phone

- **Tap with three fingers:** the light of the game itself changes: today, glow, room, far, today. To judge it while playing.
- **Hold three fingers for a second:** it measures, for about four and a half minutes, with nothing to do. Unplug the phone first, set the
  brightness as when playing, no low-power mode. Then make a screenshot, or tap to copy it as text; the next tap leads back.
- It has boards of its own and never writes to the save.

What the numbers mean stands at the top of `measure.lua`. What to look for: `worst` above 17.7 (a lost picture, in amber), `card` of
"glow, new map" less "today" (the price of the light while a machine runs), "glow, at rest" less "today" (its price on a
quiet board), and whether the lines of the three minutes rise.

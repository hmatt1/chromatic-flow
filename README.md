# Chromatic Flow

A game about playing with color. Beams of red, green and blue run across a board; mirrors turn
them, orbs mix and share them, prisms take mixes apart, and boosts let one beam change another,
until small machines blink, remember and keep going by themselves. 50 levels, and a sandbox.

Made with [LÖVE](https://love2d.org) for the iPhone, in portrait. It runs on a computer too.

## Playing it

- **iPhone:** clone this repository with Working Copy and open it with the LÖVE app, as before
  with love2d-iphone. What was played there comes along the first time, if it is on the same phone
  under its old name. Settings, behind the gear on the title, shows
  the build number at the top right.
- **Windows:** double-click `play.bat`. Every level is open there. A click is a finger, the wheel
  zooms, Escape goes back, Delete removes the selected piece.

It is made for LÖVE 12, which isn't released yet: `tools/build-love.ps1` builds it from source for
Windows. It still runs on 11.5 too, the LÖVE app of the App Store. The places that care are in
`conf.lua`, `main.lua`, `style.lua` and `shaders.lua`; they can go once the phone is on 12.

## Where things are

| | |
|---|---|
| `main.lua`, `conf.lua` | Starts the game and passes events on |
| `game/scene.lua` | Everything a player does: touches, editing, hints, moving between screens |
| `game/solver.lua`, `objects.lua`, `grid.lua` | How light behaves. No drawing, no input |
| `game/goals.lua` | What the rings want |
| `game/levels.lua`, `level_book.lua` | The 50 levels as maps, and how they are read and unlocked |
| `game/coach.lua` | Points out a control the first time a level needs it |
| `game/layout.lua`, `camera.lua`, `gestures.lua` | Where everything is on the screen, and what a finger means |
| `game/renderer.lua`, `pieces.lua`, `glass.lua`, `grip.lua`, `turn_arrow.lua`, `shaders.lua`, `particles.lua`, `style.lua` | Drawing the board |
| `game/ui.lua`, `widgets.lua` | The bar and the tray around a board, hints, the way on |
| `game/home.lua`, `miniature.lua` | The title, the levels, the settings, and the small boards on them |
| `game/modal.lua` | The glass that asks before a reset, and shows the first flashing ring |
| `game/sounds.lua`, `synth.lua` | Sounds, made from tones and noise when the game starts |
| `game/save.lua`, `screen.lua` | Saving, and the part of the screen without a notch |
| `spec/` | Tests: `lua spec/run_tests.lua` (or `luajit`), about a minute |
| `tools/build-love.ps1` | Builds LÖVE 12 |
| `tools/play.ps1` | Plays the real game by script and puts pictures of it on a sheet |
| `tools/ios/`, `.github/workflows/ios.yml` | The iPhone app: LÖVE 12 with the game inside. `gh workflow run ios.yml` tries it in the simulator, with `-f upload=true` it goes to TestFlight |
| `tools/lab/` | For making levels: finds every solution of a board, checks brightness |
| `spec/boards.lua` | Machines the tests run |
| `spec/own_ways.lua` | For each level with spare pieces, an answer that isn't ours; the tests play them |
| `docs/vision.md` | Where the game is going |
| `docs/visual-guide.md` | How it looks and moves, and what it never does |

## License

MIT, see [LICENSE](LICENSE). What others made, the fonts and a part of the sounds, is in
[THIRD-PARTY.md](THIRD-PARTY.md).

This started inside love2d-iphone, a private collection of prototypes, and moved here at build 75.

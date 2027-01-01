# Chromatic Flow

A game about playing with color. Beams of colored light run across a board; mirrors turn
them, orbs mix and share them, prisms take mixes apart, and boosts let one beam change another,
until small machines blink, remember and keep going by themselves. 50 levels, puzzles without
end, and a sandbox.

Made with [LÖVE](https://love2d.org) for the iPhone, in portrait. It runs on a computer too.

## Playing it

- **iPhone:** our own app, from TestFlight: see `tools/ios/` below. The LÖVE app of the App Store is
  11.5 and can't run it. TestFlight shows the build number; the game itself doesn't.
- **Linux:** the file under [Releases](https://github.com/hmatt1/chromatic-flow/releases): make it executable and start it.
  `gh workflow run linux.yml -f release=true` makes a new one.
- **Windows:** double-click `play.bat`. Every level is open there. A click is a finger, the wheel
  zooms, Escape goes back, Delete removes the selected piece.

It needs LÖVE 12, which isn't released yet: `tools/build-love.ps1` builds it from source for
Windows.

## Where things are

| | |
|---|---|
| `main.lua`, `conf.lua` | Starts the game and passes events on |
| `game/scene.lua` | Everything a player does: touches, editing, hints, moving between screens |
| `game/solver.lua`, `objects.lua`, `grid.lua` | How light behaves. No drawing, no input |
| `game/power.lua` | What a Boost does to its beam, and which of it the player has just brought about: for the eye, the ear and the hand |
| `game/goals.lua` | What the rings want |
| `game/levels.lua`, `level_book.lua` | The 50 levels as maps, and how they are read and unlocked |
| `game/coach.lua` | Knows what players have done already, and what a hand should show them next |
| `game/layout.lua`, `camera.lua`, `gestures.lua` | Where everything is on the screen, and what a finger means |
| `game/renderer.lua`, `pieces.lua`, `glass.lua`, `grip.lua`, `turn_arrow.lua`, `shaders.lua`, `particles.lua`, `style.lua` | Drawing the board |
| `game/light.lua` | The light in the room: the board as one lit place, from one map that a compute shader makes when light changes |
| `game/energy.lua` | The motes in beams and glass: the solver says where light goes, a compute shader moves them |
| `game/ready.lua`, `ready_list.lua` | What is made or used once before it is needed, one small thing in a picture, so that nothing stumbles |
| `game/ui.lua`, `widgets.lua` | The bar and the tray around a board, hints, the way on |
| `game/snippets.lua` | What is shown instead of said: small machines for hints, dots, a hand on the board |
| `game/finale.lua`, `finale_view.lua` | A solved level plays what the player has built: the score of it, how it looks, and the way on |
| `game/home.lua`, `dial.lua`, `miniature.lua` | The title, the levels, the settings, how the circle of levels turns, and the small boards |
| `game/sandbox.lua`, `unveil.lua` | What of the player's own board is earned, and how it comes to the title |
| `game/endless.lua`, `endless_data.lua`, `endless_expert.lua` | Puzzles without end: which one comes next, and the boards, made by `tools/lab/endless.lua` and `expert.lua` |
| `game/modal.lua` | The glass that asks before a reset |
| `game/sounds.lua`, `synth.lua`, `haptics.lua` | Sounds, made from tones and noise when the game starts, and what is felt |
| `game/save.lua`, `screen.lua` | Saving, and the part of the screen without a notch |
| `spec/` | Tests: `lua spec/run_tests.lua` (or `luajit`), about a minute |
| `tools/build-love.ps1` | Builds LÖVE 12 |
| `tools/play.ps1` | Plays the real game by script and puts pictures of it on a sheet |
| `spec/monkey.lua`, `tools/lab/monkey.lua` | Plays at random and looks whether anything breaks: `tools/lab/main.lua monkey <seed> <how many> <steps>`, or with all that is drawn `tools/play.ps1 monkey` |
| `docs/store.md`, `tools/store.ps1`, `tools/ios/appstore.py` | The App Store page: all texts, the pictures, and what enters them at Apple |
| `tools/ios/`, `.github/workflows/ios.yml` | The iPhone app: LÖVE 12 with the game inside. `gh workflow run ios.yml` tries it in the simulator, with `-f upload=true` it goes to TestFlight |
| `tools/ios/icon/` | Makes the icon: `python tools/ios/icon/make.py` |
| `tools/linux/`, `.github/workflows/linux.yml` | The file for Linux, tried out on GitHub before it is released |
| `tools/lab/` | For making levels: finds every solution of a board, checks brightness |
| `spec/boards.lua` | Machines the tests run |
| `spec/own_ways.lua` | For each level with spare pieces, an answer that isn't ours; the tests play them |
| `docs/vision.md` | Where the game is going |
| `docs/visual-guide.md` | How it looks and moves, and what it never does |
| `docs/problems.md` | What is wrong right now, the most important first |
| `docs/ideas.md` | What we are trying out, what came of it, and what is on the shelf |

## License

MIT, see [LICENSE](LICENSE). What others made, the fonts and a part of the sounds, is in
[THIRD-PARTY.md](THIRD-PARTY.md).

This started inside love2d-iphone, a private collection of prototypes, and moved here at build 75.

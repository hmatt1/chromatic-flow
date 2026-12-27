# Notes for agents

- Before a commit that will be pushed: `scripts/stamp.sh`, then `git add version.lua` with the
  rest. Settings then shows the number of that commit, so the owner can see on the phone which
  build it is. Tell them the number.
- Run `lua spec/run_tests.lua` and look at the game with `tools/play.ps1 <script>` before saying
  something works. `-Small` is an iPhone SE.
- The rules of the design, from the owner: this game is minimal, so every detail matters. Players
  play with symbols and color and should never feel they are reading. The board says what it
  wants; if something seems to need a sentence, first try to show it. Every level teaches one
  thing (`learn` in `levels.lua`), and players discover it.
- `docs/pillars.md` is the measure for every idea: everything has a purpose, or it isn't there.
- Read `docs/visual-guide.md` before changing how anything looks or moves. One effect at a time.
- A Prism in a level always splits light; it is never a Mirror.
- `docs/vision.md` holds the owner's ideas. They are ideas, not tasks.
# Notes for agents

- Before a commit that will be pushed: `scripts/stamp.sh`, then `git add version.lua` with the
  rest. The iPhone app gets the number of that commit, and TestFlight shows it, so the owner can see
  which build it is. The game itself doesn't show it. Tell them the number.
- Run `lua spec/run_tests.lua` and look at the game with `tools/play.ps1 <script>` before saying
  something works. `-Small` is an iPhone SE.
- The rules of the design, from the owner: this game is minimal, so every detail matters. Players
  play with symbols and color and should never feel they are reading. The board says what it
  wants; if something seems to need a sentence, first try to show it. Every level asks
  something no other level asks (`learn` in `levels.lua`): a new idea, or a known one with a twist.
  Players discover it.
- `docs/problems.md` is what is wrong right now, the most important first. Work from the top.
- `docs/rules.md` lists every rule that has to hold everywhere, and what holds it. Check a change against it; a new rule from the
  owner goes in there the same day, with a test if it can have one.
- The rules of wonder in it (W1 to W5) come first: a level that only follows the others isn't good enough. Only people who
  play can say if they hold, so never write that they do because a model thinks so.
- `docs/ideas.md` is what we are trying out, and the shelf. Nothing in it is decided.
- `docs/pillars.md` is the measure for every idea: everything has a purpose, or it isn't there.
- Read `docs/visual-guide.md` before changing how anything looks or moves. One effect at a time.
- A Prism in a level always splits light; it is never a Mirror.
- `docs/vision.md` holds the owner's ideas. They are ideas, not tasks.
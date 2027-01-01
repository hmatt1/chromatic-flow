# What is wrong right now

As of 2026-12-28, commit f9b4622. The owner rates the game 3 of 10 and wants a 10. This is what stands between, the most important first.
**Since 2026-12-30 all five chapters are new** (Light, Color, Glass, Memory, Machines): each has a story and an ending, ideas come back once with a consequence, twice the same idea is
out. Memory ends with the wheel (40), Machines and the game with a rainbow that runs up the stairs (50). Numbers in the rows below are those of build 228. 1 and 2, the cheats in 48 and 49,
are solved; 4 to 7 and 15 are better, which only players can confirm. **So 3 is first now: five people who don't know it.** What to watch: do they get what glass does in 3, is 29 fair, do
they wait for the glass in 37 to 40, and what do they do at the end.
It lists problems, not solutions. A problem goes when its last column is true, not when something was changed.

**How sure**
- **Checked**: run in the real game or with its own rules, or read in the code.
- **Judged**: the opinion of AI critics who solved the levels on paper or looked at still pictures. Nobody of them played. A good guess, no more.

**Order**: A before B before C. First what is broken or makes everything else guesswork, then whether the puzzles are good, then whether they can be read, then how
it looks and sounds. A new look can't save a puzzle that isn't fun.

**Sweep for bugs before the release** (2026-12-31, build 234): 6200 random players with 9 million actions without graphics (`tools/lab/main.lua monkey`), 8 in the real game (`tools/play.ps1 monkey`), the bulb
from 39 372 random boards, and four reviewers who read the code. What they found is fixed, but for one thing: in the sandbox a loop with a full Boost can keep itself lit after its Light is
blocked, until something is changed or the app is opened again (L2, B2). Rare, and nothing is lost.

## A. First
| | Problem | What we know | Solved when |
|---|---|---|---|
| 3 | **As far as we can find, nobody but the owner has played it.** The "blind testers" in our notes were AI models looking at stills. All we believe about difficulty, fun and what can be read is a guess. | Checked in `.opencode/work`. If somebody has played, write down here what they did. | Five people who don't know it have played while somebody watched and said nothing |

## B. The puzzles
| | Problem | What we know | Solved when |
|---|---|---|---|
| 4 | **The board gives the answer away.** The piece goes where the lines cross, and the first idea works. No wrong idea is tempting, so there is nothing to find out. | Checked: in 12 the Orb works on one square only, the crossing one sees. 2 can be solved in 4 columns and 32 in 5, all the same idea. Judged: 29 of 50 levels have an insight of 2 or less of 5. | Most levels have a first idea that fails, and failing shows why |
| 5 | **The best idea comes last and is hardly used.** Color decides what gets through, and glass remembers, so the same board can be solved or not, depending on how it was built. | Checked: a Boost first at 31, a machine that beats at 41, memory only in 48 and 49, and both leak (1). Judged: the first real "aha" is 24; two critics found independently that the good part comes too late. | A new player meets light that holds light back in the first minutes, and memory is more than two levels |
| 6 | **Ideas are introduced and then dropped.** Every level had to teach something new, so none asks what follows from what one knows. | Judged: a beam that feeds its own Boost is in 37 and never comes back with a twist; the same for light from behind in 24. Difficulty falls to nothing at 21 and 31. | Each idea comes back at least once in a way that surprises |
| 7 | **Machines are completed, not invented.** The player fills gaps in a machine that is there. | Judged: 41, 44, 45, 47. In 44 the stair already shows how it goes on. 45 depends on timing nobody can work out. | Somebody who solved one can say why it runs |
| 8 | **Spare pieces are often noise.** They hide what the tray could tell, and most of the answers they allow are ours with a detour. | Checked: 39 of 50 levels have some. Judged: that it hurts. The critics want exact counts; we don't think that is right everywhere: in 43 the spare Boost is the trap. | In each level the spare ones are a trap, or allow another idea, or are gone |

## C. Reading it
| | Problem | What we know | Solved when |
|---|---|---|---|
| 9 | **A Boost does two opposite things and shows one.** It makes more of its color and holds others back. The bolt only said "more", and all of Logic needs the other half. Against P2. | Changed on 2026-12-28: no bolt, the Boost is a flask of glass. Color goes in at its neck, and what it holds back piles up where the beam comes in, in its own color. Nobody who doesn't know the game has seen it. | Players say what another color will do before they try it |
| 10 | **Some levels hang on numbers nobody can see.** Light fades slowly, and then suddenly it isn't enough. | Checked: a whole Light fills a ring up to 18 squares away, half of one 12, a third 9. Rings that want bright light have six different limits (0.75 to 2.2). 17 works in two rows. In 33 the wrong way round is just too weak, so one swaps the two. | No level is decided by a number that can't be seen or compared |
| 11 | **A ring that wants beats looks nearly like any other.** | Judged: a critic saw the second gap only when zooming in. | Players know it before they build |
| 12 | **Nothing says that the Light in the tray can have another color.** It is red as it comes, 41 needs blue. | Checked: it starts red. Judged: that it confuses. A hand shows it if one hesitates. | Players change it without help |

## D. What one remembers
| | Problem | What we know | Solved when |
|---|---|---|---|
| 13 | **It looks like every other game with lasers.** Glowing lines on a black grid. | Judged by two critics independently: no picture would be known as this game. The genre is full and hardly noticed; Beam Time (2025) has beams that make oscillators and memory too. | Somebody who saw one picture knows the next one |
| 14 | **Machines with a rhythm fell silent.** The owner wants no tune, but sounds that come from what one builds. | Changed on 2026-12-28: glass that takes a color and light that lands are heard. First for as long as a machine ran: the owner found that it repeats too much. Now a machine answers a touch for a few rounds and is silent then. All notes are still one chord, A flat major, in all 50 levels. | A machine sounds like something one built, and wants to hear again |
| 15 | **Nothing grows.** Level 45 feels like level 5. | Checked: the chapters differ only in a dark of at most 29 of 255, and the last is the grayest. Judged: solving a level is rewarded nicely, but always alike. | Each chapter is known at a glance, and the end is the high point |

## Rules that were in the way
Changed on 2026-12-28, with the owner's yes. The game itself is still as it was.
- **V1**: a level may ask for a known idea with a twist, not only for a new one. For 6.
- **V4**: spare pieces only for another idea or as a trap. For 8.
- **A3** and **A8**: a machine is heard at work, as glass and light, never as a tune of ours. For 14.
- **V6** and **V10**: a way around that is as clever as ours may stay, and the last level of a chapter has to amaze. For 4 and 6.
- **A3** and **A4**: a machine that comes alive is a moment, and the end of a level is as big as what was solved. For 15.
- **W1** to **W5**, new: rules that ask for fun, held by watching people play. For 3 and 4.
- **L1** and the visual guide: a chapter may have a world of its own, and the light in the room may be strong, as long as all can be read. For 13 and 15.

Until 4 and 5 are better and people have played (3), no more work on effects.

## Said, but not right
- "The last level ends like any other": it has an ending of its own, with the rings of every chapter (`finale_view.lua`, `drawAll`). If it is enough is another question.
- "90 % have left before 41": nobody has measured that.

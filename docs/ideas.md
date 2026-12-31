# Ideas we are trying out

Nothing here is decided. An idea is tried in the cheapest way there is, what came of it is written down, and only then is it kept, changed or shelved.
What is wrong with the game today is in `problems.md`.

**What an idea has to serve** (the owner, 2026-12-28): playing with colors and combining them (green with some red, and it is another color), playing with
logic (memory, gates, maybe a whole computer made of light), puzzles, music in the flow of the colors, and a game one remembers. An idea that needs
another game goes to the shelf.

## Trying now
| Idea | What we know | Still open |
|---|---|---|
| **Colors are numbers.** Red is 0 and green is 1. A Boost compares two colors, an Orb counts. | In today's rules, without a change: one Boost lets light through only if beam and bolt have the same color. Red and green in an Orb count: all red, orange, lime, all green are 0, 1, 2 and 3 greens of three. Two Boosts and an Orb add two bits. Two Boosts, two Orbs and a Mirror work out the carry of three bits, right in all 8 cases. A signal is as strong after 8 Boosts as after one. So gates, memory (48) and a clock (41) are all there. | If it is fun without knowing about bits. How much fits on a phone: a whole computer hasn't been tried |
| **Glass that remembers its color.** White light that shines on its own Boost keeps the last color it was shown. | In today's rules: one Boost, one Orb with its light led back to the bolt. Shown blue for 0.15 s it stays blue, and red, green and blue can take turns; each was still there 30 s later. Since light that rests fades in half a second (P4), only light that feeds itself is remembered: a Boost alone forgets. A lock of two of them opens only for red, then blue. A beat led into one becomes light that stays. No Block needed, so it may be the cure for 48 | If players see why. Ten levels with it to play: the chapter "Glass", behind the others (`game/trial.lua`) |
| **Sharing.** Glass lets through what both colors have: yellow through cyan is green, an Orb gives all of both. | In today's rules, one level each in the ten | If people can say beforehand what comes out |
| **Glass only.** A Boost never makes light stronger, it only lets its own colors through, and light doesn't fade. | Tried by an AI critic in a copy of the rules, not by us: most of the ten work, the heartbeat needs a beat to begin | Seven levels that want bright light would go |
| **A music box one writes in colors**, instead of a CPU as the goal. A row of colored Lights is the tune, the machine reads and plays it. | Not tried | If it can be small. A real computer is for the sandbox |
| **Tick and tock.** Glass changes on a beat: the squares of a checkerboard take turns, one half on the tick, the other on the tock. Light stays instant. | Tried on 31 to 50 with our answers: all 20 still work. Machines go round in 4, 8 or 12 beats, so they fit together. Four Boosts in 43 still rest, 48 still needs its Block, and no answer works with a piece less. | 42 is solved before one begins, for distance doesn't change the speed any more. If one sees which square is tick and which is tock. How it feels and sounds |
| **The fuse.** Instead of tick and tock: a Boost changes after as many beats as the last stretch of light into its bolt has squares. A round is twice the bolts of the circle added up. | Tried on 31 to 50, pieces laid in 30 orders each: 18 of 20 work, always with the same round. 41 has 14 beats (its rings come in 5, 4 and 5 beats apart), 43 and 44 have 12, 46 has 16, 47, 49 and 50 have 8. Tick and tock makes 43, 47 and 50 the same piece of music, and moving a piece by one square flips a half nobody sees. | 42 and 45 fail. In 42 the answer changes nothing, 16 beats with it and without, for only the last stretch counts and not the whole way. 41 takes 30 beats until it is solved, over 8 s, and 31 waits 10 beats for its glass: too long. How it sounds: `.opencode/work/listen/` |
| **Light one can count.** No fading, or in whole steps. | Today 14 % are lost with every square, and nobody can work with that. | Not tried. 13, 17 and 42 live on distance |
| **Afterglow.** Light leaves a glow for some beats, so colors mix across time. | Not tried. | If one plans it or only pokes |

**In the game since** (2026-12-30): glass that remembers its color (chapter Memory); three colors that take turns fade into each other and are all six, pure and without end (`colors`), and
glass lit by white passes them on, each a moment later (`stairs`). Tried and no good: all four glasses of the wheel passing on at once (it becomes white), memories that add up (glass keeps
the last color only).

**Puzzles without end** (2026-12-30, four models asked, see `.opencode/work/endless/`): boards were never the limit, ideas were: 20 500 boards had 145 different ways of the light, ten of
them made up 88 %. A search that collects ideas and not boards, and makes the rarest have children, found over 800. Making them on the phone while somebody plays would work for easy and
medium ones (about a second or two each on a PC without its compiler, not tried on a phone), but not for hard ones; a thousand of each is simpler and enough.
What is there now (2026-12-31): Easy 753, Medium and Hard 1000 each, Expert 621, together about 1650 ideas. Easy and Expert have fewer because there were no more good ones, not for lack of searching.
From the first version that has them on, `pick` must not write these lists anew: whatever comes later goes behind a `---` at the end (B5). `pick` can't do that yet.

Not as good: all glass on the same beat (machines of any size only blink in twos, 45 fails, and 44 works with a piece less); one Boost after the other (39 and 45 fail).

## Shelf: maybe another game
| Idea | Why it is here |
|---|---|
| **Same puts out same.** Where beams cross, the colors they share go out in both. | A strong rule: memory and rhythm without any extra piece, and it isn't chaos. But it has no shades like orange, no Boost and no instant light, and hardly a level would stay |
| **Every turn changes the color.** Right is one color on, left one back. | Clever, but no logic, no memory, and it may turn into counting |
| **Glass one dyes.** Clear glass takes the color of the light it is held in. | Charming, but only eight kinds of glass, and no machines. Maybe a piece in this game |

## Rules we could change next
All 73 rules were gone through, asking which aren't fun. A3, A4, V6 and V10 are changed since, and the rules of wonder, W1 to W5, are new: see `rules.md`.
These are left until something new can be played.

| Rule | Now | Could be |
|---|---|---|
| V5 | At least two pieces, four in Logic | The player builds the part the idea is in, and nothing on the board shows the shape of the answer |
| L7 | Light fades on its way | It fades in steps one can see and count |
| S1 | Hardly any words | The name of a level, small, once it is solved. A matter of taste, and it bends a rule of the owner's |
| A8 | Only light moves | What light or a finger touches may answer it too |

**Never give up**: light is instant and only glass remembers (L2); nothing explains a level (V2); an answer of one's own counts (V4); what shows under a piece is what happens (H4);
the ending is made of what was built (A5); no ads, no account, no internet (E8).

**Careful with H4**: as one sees at once what light will do, one can sweep a piece over the board until something lights up. A level with one piece can't be hard that way.

## The look: what is it one holds?
Open. So far:
- **A music box for light**: black lacquer, brass and thick colored glass. There was a real light organ like it a hundred years ago, the Clavilux. Danger: brass puzzle boxes
  are well known, and all that material can make a full board hard to read.
- **A creature in the deep sea** that thinks in light, a glass sponge. Danger: soft bodies and straight beams don't go together easily.
- A bell tower with stained glass, a crystal split open, an old observatory, a synthesizer from the seventies, a table with stained glass in the sun, a darkroom.

Good in any of them, neither is tried yet:
- **A Boost is a door that takes the color of its bolt.** The same color opens it, another finds it shut. No sign has to be learned. For problem 9.
- **All one has solved is one big machine.** Every solved board goes on running, and at the end one sees and hears them together. With tick and tock they are
  in time, for circles last 4, 8 or 12 beats. For problem 15.

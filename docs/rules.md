# The rules of this game

Everything that has to be true everywhere, in one place, so that it can be checked. Why is in `pillars.md`, how it looks in
`visual-guide.md`. If a rule and the game differ, one of them is wrong: decide which, and change it. L1, V1, V4, V6, V10, A3, A4 and A8 were changed on
2026-12-28 because they held the game back, and W1 to W5 are new. The game doesn't follow them everywhere yet: what is missing is in `problems.md`.

**From**: ★ the owner said it; · it follows from that, or was decided on the way. **Held by**: *test* fails if it is broken; *eye* means
that only somebody who looks notices, so those come first in every check. A number belongs to its rule for good: new ones go on counting.

## 1. Light: the same everywhere
| | Rule | From | Held by |
|---|---|---|---|
| L1 | Color is light and means something. What isn't light has no color, unless it says which light is meant (a ring that waits, a point of a Prism, a color to choose). Exceptions: amber warns "not here", pink-red "this is lost for good", and every chapter has a world of its own, which one knows at a glance. That is never taken for light, and no beam, ring or control is harder to read in it. | ★ | eye |
| L2 | Light is instant. Only glass takes time, and only glass remembers. | ★ | test |
| L3 | Colors mix in an Orb and nowhere else, and one sees it: each opens into the glass from its side, and where they lie over each other they are the new color, before it leaves. Beams cross without touching. Where two run into each other, both end. | · | test; the glow around them too, but on small boards: eye |
| L4 | A beam is one solid color, at most a little paler. White only for white light. At the front of the light that runs when a level is solved it is paler. | ★ | test on the board |
| L5 | Width means strength, and nothing else changes it, but where a beam wider than the opening of a piece goes in or out: there it narrows to that, over half a square at most. Where a beam has no motes to show its flow (small boards, a board seen from far away) it swells gently. | ★ | test, where a beam has motes |
| L6 | Light never just ends: something takes it in, stops it, or it spreads along the outside. | ★ | test |
| L7 | Light fades on its way: the nearer, the stronger. | · | test |
| L8 | Every Light is equally strong, whatever its color. | · | test |
| L9 | An effect takes its color from the light that caused it, and is only where light is. The soft edge around a piece in the hand is no light: it only lifts it off the board. | · | test for light in the room and motes; the rest eye |
| L10 | The same rules hold in small boards, hints, the title and the menus. | ★ | test |

## 2. Pieces
| | Rule | From | Held by |
|---|---|---|---|
| P1 | Flat side: light goes in. Point: light comes out. Round: nothing happens there. | ★ | test, how it looks: eye |
| P2 | A piece shows what it does and what it holds. No signs on it that have to be learned. | ★ | eye |
| P3 | A Mirror reflects on both sides. A Prism always splits: it is never a Mirror in disguise. | ★ | test |
| P4 | One law for all glass. Light goes in at a flat side and looks for a way out, a point. Without one it **comes to rest**, and the glass lights up (a Block, an Orb without points, the neck of a Boost). Colors that share a way out become one (Orb); where each has its own they part (Prism). Light that rests carries its own colors along, up to three times as strong, and stops the others (Boost); it fades by itself in half a second, unless more comes in. What can't get in or go on spreads over the surface and fades, and is never a solid thing. | ★ | test for what light does; its three looks (flowing, resting, turned away), the same in every piece: eye |
| P5 | Each piece behaves the same in every level. No level changes a rule. Only in the sandbox a tap turns a Block to steel and back to glass. | · | eye |
| P6 | Glass is clear and deep: one sees light go in, do its work and come out. It never becomes a bright blob. | ★ | eye |
| P7 | A beam that is made stronger, or held back, is seen at a glance, at the size of a level. | ★ | eye |

## 3. Levels
| | Rule | From | Held by |
|---|---|---|---|
| V1 | Every level asks something that no other level asks: a new idea, or one the player knows with a consequence they haven't seen. If it has none, it isn't there. An idea that is worth a level comes back. The last one of a chapter is the exception: see V10. | ★ | eye (audits) |
| V2 | The board says what it wants. Nothing explains a level before it is played. | ★ | test that nothing is asked; if it can be read: eye, players |
| V3 | What is on the board belongs to the board. All that is the player's is in the tray. | ★ | test |
| V4 | An answer of one's own counts, whatever it is. Spare pieces are there for another idea, or as a trap. If they only allow the same idea with a detour, there are none, and none where a piece or an idea is met for the first time. | ★ | test; one answer only where something is met (1 to 4, 12, 14, 21, 24, 33, 34) and in hard ones (16, 19, 26, 29, 35, 37 to 40) |
| V5 | The player builds a real part of it: not one last piece in a finished machine. | ★ | test: at least two pieces, four in Machines; one only where something is met: 1 to 4, 7, 14, 21, 31, 33; that it is a real part: eye |
| V6 | No way around is easier than the idea. One that is as clever as ours stays in, and we are glad of it. Every piece of our answer is needed. | ★ | search in tools/lab, test |
| V7 | A color that is on the board before it can be made is a promise that a later level keeps: there the player makes it. | · | test |
| V8 | A level is won when its rings have what they want, at once. Nothing makes players wait but the beat of their own machine, and that is counted no more often than it takes to see it. | ★ | test: at most 5 s after the last piece, for our answers |
| V9 | Three unsolved levels are open, a chapter opens with 8 of 10: being stuck is fine, being locked out isn't. | ★ | test |
| V10 | The last level of a chapter is its high point: it does something with its ideas that players didn't think possible. It is the one they tell others about. | ★ | eye |
| V18 | Difficulty climbs within a chapter: something is met, it does something unexpected, the first idea fails, and the last level is what all of it was for. | · | `tools/lab/main.lua endless rate` for levels that stand still, `moves` where the order counts; eye |
| V11 | A level brings at most one new piece. | · | test |
| V12 | Help never shows the answer unless it is asked for more: first the idea on another board, then where light has to come in, then piece by piece. | ★ | test |
| V13 | A solved level stays solved, what is open stays open, and every board stays as it was left. An update takes nothing away. | · | test |
| V14 | A change on the board starts beats over. | · | test |
| V15 | A ring shows what is missing: another color, the wrong side, too weak, or light that stays where beats are wanted. | ★ | test |
| V16 | In the first five levels nobody is left alone with the controls: whoever gets nowhere is shown how to bring a piece and how to turn it. A hand shows how, never where. | ★ | test |
| V17 | No two colors in a level are hard to tell apart. | · | test |

## 4. The hand
| | Rule | From | Held by |
|---|---|---|---|
| H1 | One finger is enough for everything: a double tap in the sandbox goes far, shows all of it, and comes near again. Two only zoom more freely. | ★ | test for the sandbox; eye |
| H2 | Every control is at least 44 points, is on the screen, and nothing lies over it. Only the side of an Orb next to another piece may have 34. Squares can be smaller: a touch takes the nearest piece. | · | test |
| H3 | The answer to a finger is there in the next picture. | ★ | test |
| H4 | What shows under a piece in hand is what happens if it is let go of. | ★ | test |
| H5 | Controls are at the piece itself, always the same way, never somewhere else. | ★ | test |
| H6 | A tap does one thing for each piece: Mirror flips, Boost sends its neck across, Orb opens a side, Prism and Light turn, and in the sandbox a Block is steel or glass. A Mirror and a Block do it at once, for there is only one thing to them (on a solved board a Mirror waits for a second tap, so a stray one takes no win away); the others have to be selected first, and one just put down is. Whatever a piece can do besides has its own mark. | ★ | test |
| H7 | Dragging a piece to the tray takes it off. The tray is a bin only then. | ★ | test |
| H8 | Nothing is lost by accident. Only a reset asks, for only that takes more than one piece. A double tap on what opens something doesn't count for what is there then, and a tap on a board that was left solved only selects. | ★ | test |
| H9 | What is new in the hand is set as the last one of its kind was, and a piece that has just been put down is selected. | · | test |
| H10 | What is closed or fixed doesn't give under the finger. It says no, and shows why. | · | eye |

## 5. Answers: eye, ear and hand
| | Rule | From | Held by |
|---|---|---|---|
| A1 | One event, one answer: seen, heard and felt in the same moment, once. | · | test for sounds and haptics; with the picture: eye |
| A2 | Every effect does a job that nothing else does. If two do the same, one goes. | ★ | eye |
| A3 | Only what the player does is answered. So is the first time in a level that a machine they built runs or remembers by itself: once, seen, heard and felt. After that there is no effect for it and nothing in the hand. **Sound comes from a change, not from going on:** a machine that somebody touches is heard for a few rounds, softer and softer, and then it is silent, however long it runs. Only the one that was touched, and a tap on any part of it is enough. It is the sound of what happens on the board, glass and light, never a tune of ours and never a signal. | ★ | test for effects, the hand and how it is heard; that first time is only heard so far, not yet seen or felt; if it stays lovely: ear |
| A4 | The end of a level is as big as what was solved: a small one is quick and quiet, the last one of a chapter fills the room. A discovery on the way may be stronger. The way on is then what one sees first, and wants to be pressed. | ★ | test for haptics; eye |
| A5 | It is made of what the player has built: another answer, another piece of music. | ★ | test |
| A6 | Nobody waits for an effect. The next touch always works. | ★ | test |
| A7 | Nothing makes the board darker to celebrate. The light in the room steps back a little for the light that runs. | · | eye |
| A8 | Nothing moves just because it is there. Only light moves. What is heard is the sound of what happens on the board, glass and light, never a tune of ours, and it never covers the answer to a finger. | ★ | test for boards; menus: eye |
| A9 | A piece sounds and feels like what it is made of. Every sound was made for this game. | · | test |

## 6. Screens and words
| | Rule | From | Held by |
|---|---|---|---|
| S1 | Players never feel they are reading. Words: the name of the game with "puzzle game" under it, the chapters, "Sandbox", and "Endless" with "Easy", "Medium", "Hard" and "Expert". Behind the settings, because Apple and the licenses ask for it, "Privacy", "Support" and "Licenses", each a page on the web. Everything else is numbers or is shown. | ★ | test |
| S2 | White can be tapped. Gray only says something. A dot for a closed chapter can be tapped too: it shows what is missing. | ★ | test |
| S3 | In the bar and the menus an open ring waits, a closed ring is solved, a dot is closed, and a lock stands where it goes no further. On the board every ring keeps its opening: that is where light goes in. | · | test |
| S4 | Nothing changes its place. Only the tray moves aside for the way on, and never under a finger. | ★ | test on the title; eye |
| S5 | What has nothing to do right now isn't there. | · | test |
| S6 | The title shows the puzzle the player is at in the chapters, never the sandbox or an endless one. | ★ | test |
| S7 | Everything that is centered is in the middle: numbers, icons, boards. | ★ | test for the numbers in rings; eye |
| S8 | Things that do the same look the same. | ★ | eye |
| S9 | Back goes one step up: from a level to the levels, from the sandbox and the levels to the title. | · | test |
| S10 | The interface is made of what is on the board: rings, corners, glass, light. | · | eye |

## 7. The sandbox
| | Rule | From | Held by |
|---|---|---|---|
| B1 | It is earned, comes with a moment of its own on the title, and has only pieces the player knows. | ★ | test |
| B2 | As many pieces as one likes, a large board, and it stays as it was left: pieces, light in the glass, where one looked. The first time it is seen from near. | ★ | test |

### The endless puzzles
Expert has what takes time: colors to remember and to pass on in the right order, machines that beat. The other three stand still. All four come when the last level is solved, whatever was left out on the way: they are what one gets for it, and nothing hints at them before. Whoever had them with the second chapter, up to build 232, has them still (V13).

| | Rule | From | Held by |
|---|---|---|---|
| B3 | It is just for fun: one picks a difficulty and plays, one after the other. No rating, no number, no count, no time. Skipping costs nothing. | ★ | test |
| B4 | Its boards keep the rules of the levels that can be tested (L, P3, V3, V6, V17), have only pieces the player has met, and in the tray only those they have had in their hand, and change nothing in the chapters. | · | test, `tools/lab/main.lua endless check`; if they are fun: players |
| B5 | One never has the feeling of having had this one before: an idea has at most ten boards, no two of them alike, even with longer ways. It comes one to three times in a row, a little harder each time, and then not for a long while. In some what looks best is right, or one learns not to trust one's eyes. An update brings new ones at the end and nobody gets one twice. | ★ | test for the order; `tools/lab/main.lua endless pick`; if it is so: players |
| B6 | An easy one looks easy as well: few things, hardly any piece that is there already. It takes one thought, or two with two pieces at most. Mixes are even: white is white, not cream or pink, and yellow is neither lime nor gold. A wall of Blocks is only there if it is in the way of something: without it there would be another way or an easier one. | ★ | `tools/lab/main.lua endless pick` and `check` |

## 8. For everybody
| | Rule | From | Held by |
|---|---|---|---|
| E1 | Whoever has asked the phone for less motion has it here too. With reduced motion everything stands still that is only motion, and nothing is missing to solve a level. | · | test |
| E2 | With Shapes, color is never the only sign. | · | test |
| E3 | Nothing flashes more than three times a second. | · | test for every ring and glass of every level with rings that beat. A machine of the player's own may beat as fast as it likes: what beats too quickly is **shown** as one even glow (`steady.lua`), and goes on beating for the rules: test |
| E4 | Switched off is off: sound, haptics. The phone on silent is silent. The game gives way to calls and to other music. | · | test, on a phone: eye |
| E5 | 60 pictures a second on the phone, and it is there at once when it is opened. | ★ | only a phone can tell |
| E6 | Nothing is ever lost, whatever happens to the app. | · | test |
| E7 | It is made for the iPhone, upright, in one look. No other device decides how it is. | ★ | eye |
| E8 | No ads, no account, no internet: it is all there, and works anywhere. | ★ | test that nothing in the game can reach a network |

## 9. Wonder
What the game is for. All other rules keep mistakes away; a level can follow every one of them and still bore everybody. These ask for more, and only somebody who plays can say if
they hold: watch five people who don't know the game, and say nothing. How many of them it takes is a first guess.

| | Rule | From | Held by |
|---|---|---|---|
| W1 | In the first two minutes light does something one didn't expect: they stop, say something, or do it again. | ★ | watching: 4 of 5 |
| W2 | In most levels the first idea fails, and failing is interesting: they try something else and don't reach for the bulb. | ★ | watching |
| W3 | Playing with light is fun without a goal: they go on when nothing asks them to. | ★ | watching: 3 of 5, on a solved board or in the sandbox |
| W4 | Every chapter has a moment one wants to show: the next day they tell of it without looking. | ★ | asking: 3 of 5 |
| W5 | One builds one's own: the last level of a chapter is solved in ways that look different. | ★ | comparing boards: at least 2 of 5 |

## Never
Text that explains. Tutorials that have to be sat through. Shaking the screen. Stopping time. Decoration in a quiet moment. Hiding or dimming a working machine to
celebrate it. Waiting. A timer, a score, stars, lives. Undo (the owner's decision: there is nothing a level can lose).

## How to check
1. `lua spec/run_tests.lua`, and every play script on both sizes.
2. Every rule that is held by **eye**, for every level and every screen, by somebody who didn't build it. Write down where it is broken,
   not that it is fine.
3. The rules of wonder with people who play, before a chapter counts as done.
4. Whatever breaks a rule becomes a test, if it can. A rule moves from *eye* to *test*, never the other way.

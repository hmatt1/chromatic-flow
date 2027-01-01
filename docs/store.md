# The App Store page

What goes into App Store Connect, field by field. The lengths are checked. The pictures are made by `tools/store.ps1 <folder>`.

## Name

```text
Chromatic Flow - Puzzle Game
```

## Subtitle

```text
Light, glass and color puzzles
```

## Promotional text

```text
Bend light, mix it, take it apart, and build machines out of glass that remember and beat. 50 handmade puzzles, one finger, and not a word to read.
```

## Keywords

```text
laser,mirror,prism,beam,logic,brain,relax,minimal,physics,optics,sandbox,machine,calm,offline,zen
```

## Description

```text
A beam of red. A ring that waits for it. And one mirror.

That is how Chromatic Flow begins. Nobody explains anything, because nobody has to: you put a piece down, and the light shows you what it does.

Then red meets green in a block of glass, and yellow comes out. White falls apart into all its colors. Glass takes on a color and lets nothing else through. It remembers what you showed it. And one day something you have built begins to beat by itself.

50 PUZZLES, MADE BY HAND
Five chapters: Light, Color, Glass, Memory and Machines. Every puzzle asks something no other one asks. Many have more than one answer, and yours counts.

NOTHING TO READ
No tutorial, no text, no timer, no score. You learn by trying, and you can always start again.

A SANDBOX OF YOUR OWN
Soon you get an empty board, and all the pieces you have met. Build something beautiful, or something that should not be possible.

HINTS THAT DON'T SPOIL IT
Stuck? The bulb gives you a nudge first, and the answer only if you keep asking.

MADE FOR IPHONE
Played with one finger. What you build can be heard, and felt in your hand.

FOR EVERYBODY
Every color can have a shape as well, so you can play without telling colors apart. Motion can be reduced.

No ads. No in-app purchases. No account. No internet needed. The game collects no data about you.
```

## Review notes

```text
Chromatic Flow is a puzzle game for iPhone that works offline. There is no account, no purchase, no ad and no network use, so nothing is needed to review it.

How to play: drag the piece from the bar at the bottom onto the board so that the light reaches the ring. Level 1: put the mirror where the red beam passes under the ring. The bulb at the top gives hints, step by step, up to the full solution.

Later chapters open when 8 of the 10 levels of the chapter before are solved. The sandbox comes with level 12. After the last level, 50, a page with more puzzles of the same kind appears next to the chapters.

Privacy policy, support and licenses: gear on the title, then the "i" at the top right. They open in the browser.

The app contains texts for the use of Bluetooth and the camera only because a library in it (SDL) has code for both. The game uses neither and never asks for them.
```

## The other fields

| Field | What to enter |
|---|---|
| Category | Games, with Puzzle; second one Casual |
| Support URL | https://hmatt1.github.io/chromatic-flow-support/ |
| Privacy Policy URL | https://hmatt1.github.io/chromatic-flow-support/privacy.html |
| Marketing URL | empty |
| Version | 1.0 |
| Copyright | 2027 and the name of whoever owns it |
| App Privacy | Data Not Collected |
| Age rating | No or None to every question: no violence, no gambling, no chat, no web browser inside the app, nothing other players have made. That should come out as the lowest one. Not "Made for Kids", that has rules of its own |
| Encryption | already answered in the app (`ITSAppUsesNonExemptEncryption`) |
| Sign-in needed for the review | No |
| Release | by hand, so that it isn't out in the middle of the night |

## What is entered

`tools/ios/appstore.py --write` has entered all of the above on 2026-12-31, with build 235, free, in all 175 regions. Apple made it 4+. Run it again after a
change here; without `--write` it only says what would change. It never submits anything.

Only on Apple's site: App Privacy (Data Not Collected), trader or not in the EU (Digital Services Act), and the contact for the review. China asks for an
approval number for games and Vietnam for a license, so it may not be out there.

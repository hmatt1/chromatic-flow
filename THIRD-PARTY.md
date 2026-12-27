# Made by others

## Material Icons

The font `assets/MaterialIcons-Regular.ttf` is by Google, under the Apache License 2.0:
`assets/MaterialIcons-LICENSE.txt`.

## Newsreader and Space Grotesk

The text is set in two typefaces under the SIL Open Font License 1.1. Both are cut down to Latin letters,
numbers and signs, and Newsreader to one weight and size of its variable font.

- [Newsreader](https://github.com/productiontype/Newsreader), by the Newsreader Project Authors:
  `assets/Newsreader-Regular.ttf` and `Newsreader-Italic.ttf`, license in `assets/Newsreader-OFL.txt`.
- [Space Grotesk](https://github.com/floriankarsten/space-grotesk), by the Space Grotesk Project Authors:
  `assets/SpaceGrotesk-Medium.ttf` and `SpaceGrotesk-Bold.ttf`, license in `assets/SpaceGrotesk-OFL.txt`.

## In the web page

`tools/web/build.py` builds [LÖVE](https://github.com/love2d/love) 12 (zlib license) for browsers, changed by
`tools/web/love.patch`. In it are, among others, [SDL](https://libsdl.org) and [zlib](https://zlib.net) (zlib license),
[Lua](https://lua.org) and [HarfBuzz](https://harfbuzz.github.io) (MIT), [FreeType](https://freetype.org) (FreeType
License), libogg, libvorbis and glslang (BSD), and parts of [Emscripten](https://emscripten.org) (MIT). Nothing of it is in this
repository. All of their licenses are on the page itself, in `LICENSES.txt`. What had to change in LÖVE was
found out with the help of [rozenmad's port](https://github.com/rozenmad/love-web).

## foley.js

The game's sounds are its own, but how they are made comes from
[foley.js](https://github.com/eakbulut/foley), version 2.10.0 (commit `57e7dc4`), rewritten in Lua. In
`game/synth.lua`: sounds as lists of layers, a tone and a band of noise that may glide, decays that end
at 0.0001, clusters of grains and the send to a room. In `game/sounds.lua`: the partials of a struck bar
(2.76, 5.40, 8.93), a glide with moving air for a screen that comes and goes, and that a cue sounds a
little different each time. foley's license:

```text
MIT License

Copyright (c) 2026 eakbulut and Foley contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

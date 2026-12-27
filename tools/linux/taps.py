"""Where to tap to solve level 1 in a window of this size: taps.py <width> <height>. For linux.yml.
The Mirror in the tray, then the square it belongs on. As layout.lua and screen.lua work it out."""
import sys

w, h = int(sys.argv[1]), int(sys.argv[2])
top, bottom = (44, 34) if h > 800 and h > w else (0, 0)
HUD, DOCK, STRIP, ACROSS, DOWN = 56, 96, 52, 6, 7
sh = h - top - bottom
play = sh - HUD - DOCK - STRIP
cell = min(w / ACROSS, play / DOWN)
x0, y0 = (w - ACROSS * cell) / 2, HUD + (play - DOWN * cell) / 2
print(round(w / 2), round(top + sh - DOCK - 4 + 43))
print(round(x0 + 3.5 * cell), round(top + y0 + 5.5 * cell))

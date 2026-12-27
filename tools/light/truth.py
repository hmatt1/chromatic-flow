"""Is the light on the board true? truth.py <folder of `main.lua shots`> <look> [<look> ...], after today-1
For levels 12, 21, 30 and 44, on every pixel of the board that is bare ground today:
- of what a look adds there (10 of 255 or more), how much has a color that no light in the level has;
- how much of the board stays as dark as today, and how bright it is on average.
And in 44: does the blue ring that waits keep its color, and how well does the faint green beam stand out?"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image

folder, looks = Path(sys.argv[1]), sys.argv[2:]
HUES = {"R": (1, .14, .18), "G": (.14, .92, .18), "B": (.14, .42, 1), "Y": (1, .92, .18), "M": (1, .42, 1), "W": (1, 1, 1)}
LEVELS = {"12": "RGY", "21": "RGBW", "30": "RGBMW", "44": "RGB"}


def load(level, look):
    return np.asarray(Image.open(folder / f"{level}-{look}.png").convert("RGB")).astype(float)[312:1974]     # the board, three pixels a point


for level, has in LEVELS.items():
    today = load(level, "today-1")
    ground = np.median(today[:, :].reshape(-1, 3), axis=0)
    bare = np.abs(today - ground).max(-1) <= 2
    print(f"{level}: {bare.mean() * 100:.0f} % of the board is bare ground today")
    known = np.array([np.array(HUES[h]) / max(HUES[h]) for h in has])
    for look in looks:
        more = load(level, look)[bare] - ground
        most = more.max(-1)
        lit = most >= 10
        hue = np.clip(more[lit], 0, None) / most[lit][:, None]
        wrong = np.abs(hue[:, None] - known[None]).max(-1).min(1) > 0.2
        print(f"   {look:9} added {np.clip(most, 0, None).mean():5.1f} of 255 on average, as dark as today (2 or less): {(most <= 2).mean() * 100:3.0f} %,"
              f" of the lit ground in nobody's color: {wrong.mean() * 100 if len(wrong) else 0:4.1f} %")

today = load("44", "today-1")
cx, cy, r = 250 * 3, (461 - 24 - 104) * 3 + 0, 0.38 * 55.7 * 3
y, x = np.mgrid[: today.shape[0], : today.shape[1]]
stroke = (today[..., 2] > 180) & (today[..., 0] < 60) & (np.hypot(x - cx, y - cy) < r + 8)
print(f"44, the blue ring that waits, {stroke.sum()} pixels; and the faint green beam against the board .3 to .45 squares beside it")


def luminance(c):
    c = c / 255
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4) @ np.array([.2126, .7152, .0722])


for look in ["today-1", *looks]:
    p = load("44", look)
    rows = slice((400 - 24 - 104) * 3, (440 - 24 - 104) * 3)
    core = luminance(p[rows, 82 * 3: 85 * 3].reshape(-1, 3)).mean()
    side = luminance(np.concatenate([p[rows, (83 - 25) * 3: (83 - 17) * 3].reshape(-1, 3), p[rows, (83 + 17) * 3: (83 + 25) * 3].reshape(-1, 3)])).mean()
    print(f"   {look:9} ring differs by {np.abs(p - today)[stroke].max(-1).mean():.1f} on average, {np.abs(p - today)[stroke].max():.0f} at most;"
          f" beam contrast {(core + .05) / (side + .05):.2f}")

"""How calm is the board while a machine beats? flicker.py <film.mp4> [<film.mp4> ...]
Looks at the board of a film of main.lua (780 x 1688, 60 pictures a second), averaged over fields of 32 x 32 pixels.
Relative luminance as in WCAG 2.3.1: a general flash is a pair of opposite changes of 0.10 or more, seen on a quarter
of the picture, more than three times a second. Here: the largest change within a third of a second, anywhere and as the
mean of the whole board, and how much of the board changes by more than 0.02 at once"""
import subprocess
import sys
import numpy as np

W, H, TOP, BOTTOM = 780, 1688, 200, 1324
for film in sys.argv[1:]:
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", film, "-vf", f"crop={W}:{BOTTOM - TOP}:0:{TOP},scale={W // 32}:{(BOTTOM - TOP) // 32}:flags=area",
                          "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True, check=True).stdout
    a = np.frombuffer(raw, np.uint8).reshape(-1, (BOTTOM - TOP) // 32, W // 32, 3) / 255.0
    linear = np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)
    y = linear @ np.array([0.2126, 0.7152, 0.0722])
    n = 20
    third = np.stack([np.abs(y[k:] - y[:-k])[: len(y) - n] for k in range(1, n + 1)]).max(0)
    mean = y.mean((1, 2))
    code = a.max(-1) * 255
    print(f"{film.split(chr(92))[-1]:18} mean of the board {mean.mean():.4f}, moves between {mean.min():.4f} and {mean.max():.4f};"
          f" largest change in 1/3 s: one field {third.max():.3f}, whole board {max(np.abs(mean[k:] - mean[:-k]).max() for k in range(1, n + 1)):.4f};"
          f" most of the board changing by over 0.02: {(third > 0.02).mean((1, 2)).max() * 100:.0f} %, over 0.10: {(third > 0.10).mean((1, 2)).max() * 100:.0f} %;"
          f" steepest between two pictures {np.abs(np.diff(code, axis=0)).max():.0f}/255 in a field")

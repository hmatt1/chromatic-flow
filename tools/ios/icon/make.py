#!/usr/bin/env python3
"""The icon of the app, played by the rules of the game: white light comes in on the left, and the whole square is the inside of a
Prism. Red leaves above, green on the right, blue below. Only numbers go in, so it is the same every time.

  python tools/ios/icon/make.py          makes icon.png, icon-dark.png and icon-tinted.png beside this folder, half a minute

numpy, scipy and Pillow. How light and glass are worked out is in light.py and field.py."""
from pathlib import Path

from PIL import Image

from field import *

HERE = Path(__file__).resolve().parent.parent


def strands(v, s, seed=0.0, folds=1.15, low=0.50, threads=1.0):
    """How bright a wide beam is at v across and s along it: broad swells, and in them threads that are brighter"""
    p = v * folds + 0.10 * np.sin(1.5 * s + seed) + 0.05 * np.sin(2.1 * v - 2.2 * s + 2 * seed) + 0.37 * seed
    q = p + 0.06 * np.sin(3.1 * s - 1.7 * seed)
    return (low + 0.50 * crest(p, 1.3) + threads * (0.55 * crest(2.0 * q + 0.21 * seed + 0.06, 5.0)
            + 0.16 * crest(5.3 * q + 0.4 * seed, 3.0) + 0.09 * crest(11.7 * q, 2.0)))


def prism(x, y, px, colors=(R, G, B), at=-0.34, thin=0.17, back=False):
    """White comes in on the left. In the glass it opens: red leaves above, green on the right, blue below. back: the other way
    round, an Orb: three lights come in over three sides, and white leaves"""
    if back:
        x = -x
    red, green, blue = colors
    x = x - at
    r = np.hypot(x, y)
    soft = np.hypot(r, 0.10)
    way = np.arctan2(y, x) * (1 + 0.42 / (soft + 0.10))                                  # every line of light leaves the beam softly
    k = np.abs(way)
    to_red, to_blue = step(0.42, 1.38, -way), step(0.42, 1.38, way)
    color = green * (1 - to_red - to_blue)[..., None] + (red * to_red[..., None] + blue * to_blue[..., None])
    color = color / color.max(-1, keepdims=True)
    lines = strands(way * 0.60, 0.8 * r, 0.75, low=0.44, threads=step(0.1, 0.6, r))
    much = lines * (1.10 - 0.72 * step(1.5, 3.6, k)) * (1.18 - 0.30 * r) + 0.45 * bell(r, 0.55)
    c = lit(color, much)
    # the beam: its edge gets softer until it is only a glow, and the colors come out of that
    k = step(-0.75, 0.10, x)
    half = thin * (1 + 0.30 * step(-0.1, -0.8, x)) * (1 - 0.40 * k)
    e = 0.014 + 0.115 * k
    out = np.hypot(np.maximum(x, 0), np.maximum(np.abs(y) - half, 0))
    left = step(0.15, -0.25, x)
    c = c + lit(color, 1.15 * left * np.exp(-out / 0.17) + 0.55 * (1 - left) * bell(r, 0.42))                               # bright color beside it, or white over it is dusty
    c = add(c, 0.75 * np.exp(-out / 0.034) * left + 1.9 * bell(np.hypot(0.80 * (x + 0.02), 1.25 * y), 0.165)
            + 0.16 * bell(r, 0.30) * (0.6 + 0.4 * lines) * (1 - 0.85 * left), WHITE)
    # red and blue never touch: between them it is still white
    c = blend(c, lit(WHITE, 1.45 + 0 * x), bell(y, 0.030 + 0.075 * step(0.06, -0.30, x)) * step(0.075, -0.10, x))
    body = step(e, -e, np.abs(y) - half) * step(0.10, -0.22, x)
    return blend(c, lit(WHITE, 1.35 + 0.5 * bell(y, thin * 0.6)), body)


def deeper(im):
    """For a dark Home Screen: the same light, less of it. The colors stay"""
    c = np.asarray(im, float) / 255
    m = c.max(-1, keepdims=True)
    return Image.fromarray((c * m ** 0.95 * 255 + 0.5).astype(np.uint8))


def tinted(im):
    """Gray, for a tinted one. Red counts more than it looks, or red and blue would be the same"""
    c = (np.asarray(im, float) / 255) ** 1.15 @ np.array([0.46, 0.34, 0.20])
    low, high = np.percentile(c, (2, 99.5))
    return Image.fromarray((np.clip(0.06 + 0.94 * (c - low) / (high - low), 0, 1) * 255 + 0.5).astype(np.uint8), "L")


if __name__ == "__main__":
    icon = render(prism)
    icon.save(HERE / "icon.png", optimize=True)
    deeper(icon).save(HERE / "icon-dark.png", optimize=True)
    tinted(icon).save(HERE / "icon-tinted.png", optimize=True)

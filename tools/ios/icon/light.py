"""Light and glass worked out point by point: numpy, no pictures as input, nothing random that isn't seeded.

An icon is a function (x, y) -> light, x and y from -1 to 1 (y down), light linear and as bright as it likes.
render() works it out at 4096, adds the bloom of a lens, and scales it down to 1024."""
from concurrent.futures import ThreadPoolExecutor
import os

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom

F = np.float32
BACK = np.array([6, 7, 13], F) / 255                  # Style.bg


def lin(c):
    c = np.asarray(c, F)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(F)


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


R, G, B = lin([1.00, 0.20, 0.25]), lin([0.14, 0.95, 0.38]), lin([0.18, 0.48, 1.00])   # the game's three, as light
WHITE = np.array([1.0, 0.98, 0.95], F)
MIX = lin([1.00, 0.20, 0.86])                         # red and blue


# -- shapes: how far outside of it a point is ---------------------------------------------------------------

def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cover(d, px):
    """1 inside, 0 outside, one point of the picture wide in between"""
    return np.clip(0.5 - d / px, 0, 1)


def segment(x, y, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    t = np.clip(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
    return np.hypot(x - ax - t * dx, y - ay - t * dy)


def arc(x, y, radius, opening, half):
    """The middle line of a ring that is open around the angle `opening`, by `half` each way. Distance, and the
    direction to it"""
    a = np.arctan2(y, x) - opening
    a = (a + np.pi) % (2 * np.pi) - np.pi
    a = np.where(np.abs(a) < half, np.where(a < 0, -half, half), a) + opening
    cx, cy = radius * np.cos(a), radius * np.sin(a)
    dx, dy = x - cx, y - cy
    return np.hypot(dx, dy), dx, dy, a


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def turned(x, y, degrees):
    a = np.radians(degrees)
    c, s = np.cos(a), np.sin(a)
    return x * c + y * s, -x * s + y * c


# -- glass --------------------------------------------------------------------------------------------------

def fresnel(nz, f0=0.045):
    return f0 + (1 - f0) * (1 - np.clip(nz, 0, 1)) ** 5


def room(nx, ny, nz, soft=1.0):
    """What glass mirrors: a dark room with one large window above on the left, and a faint one below on the right"""
    rx, ry, rz = 2 * nz * nx, 2 * nz * ny, 2 * nz * nz - 1
    a = -0.54 * rx - 0.80 * ry + 0.26 * rz
    b = 0.55 * rx + 0.70 * ry + 0.45 * rz
    return 1.0 * step(0.86 - 0.10 * soft, 0.90 + 0.06 * soft, a) + 0.22 * step(0.80, 0.98, b)


def add(light, amount, color):
    return light + amount[..., None] * color


def over(light, on, k):
    return light * (1 - k[..., None]) + on * k[..., None]


# -- the picture --------------------------------------------------------------------------------------------

def tone(c):
    """As bright as a screen can be, in the color it has: only what is far brighter turns towards white"""
    m = np.maximum(c.max(-1, keepdims=True), 1e-6)
    v = 1 - np.exp(-1.35 * m)
    white = 0.45 * (1 - np.exp(-0.28 * np.clip(m - 1.9, 0, None)))
    return v * (c / m * (1 - white) + white)


def work_out(shade, size):
    px = 2 / size
    axis = ((np.arange(size, dtype=F) + 0.5) * px - 1).astype(F)
    out = np.empty((size, size, 3), F)
    n = max(1, size // 64)

    def band(rows):
        x, y = np.meshgrid(axis, axis[rows])
        out[rows] = shade(x, y, px)
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        list(pool.map(band, [slice(i, min(size, i + n)) for i in range(0, size, n)]))
    return out


def smaller(a, n):
    k = a.shape[0] // n
    return a if k <= 1 else a.reshape(n, k, n, k, -1).mean((1, 3))


def bloom(c, amount):
    n = min(512, c.shape[0])
    s = np.pad(smaller(np.minimum(c, 6), n), ((n // 4,) * 2, (n // 4,) * 2, (0, 0)), mode="edge")
    b = sum(w * gaussian_filter(s, (sig * n / 512, sig * n / 512, 0)) for w, sig in ((0.5, 5), (0.3, 16), (0.2, 48)))
    b = b[n // 4:-(n // 4), n // 4:-(n // 4)]
    k = c.shape[0] // n
    return c + amount * (b if k == 1 else np.stack([zoom(b[..., i], k, order=1, grid_mode=True, mode="nearest") for i in range(3)], -1))


def render(shade, size=1024, fine=4, glow=0.20):
    """Linear light at size * fine, bloom, tone, down to size. Returns 8 bit, with a grain below what can be seen:
    dark runs would have steps otherwise"""
    c = bloom(work_out(shade, size * fine), glow)
    c = smaller(tone(c), size)
    noise = np.random.default_rng(1).random((2, size, size, 1))
    return Image.fromarray(np.clip(srgb(c) * 255 + 0.5 + (noise[0] - noise[1]) * 0.7, 0, 255).astype(np.uint8))

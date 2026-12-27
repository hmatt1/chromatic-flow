"""Light that fills the whole icon: sheets of it that flow, and glass that bends them."""
from light import *

NAVY = lin([0.030, 0.036, 0.075])
YELLOW, CYAN, MAGENTA = R + 0.66 * G, 0.85 * G + B, R + 0.80 * B


def bell(v, w):
    return np.exp(-(v / w) ** 2)


def crest(p, soft=1.0):
    """A wave from 0 to 1, its top narrower than its valley"""
    return (0.5 + 0.5 * np.cos(2 * np.pi * p)) ** soft


def silk(v, s, seed=0.0, folds=1.35, deep=0.42):
    """How bright a wide beam is: v across it, s along it. Folds that run with the light, no two alike, as a ribbon has"""
    p = v * folds + 0.16 * np.sin(1.9 * s + seed) + 0.10 * np.sin(2.3 * v - 2.6 * s + 2 * seed) + 0.37 * seed
    a = crest(p, 1.5)
    b = crest(1.83 * p + 0.22 * np.sin(1.3 * s - seed) + 0.31 * seed, 2.4)
    return deep + 0.95 * a + 0.42 * b


def lit(color, much):
    """Light of a color. Little of it is deeper, much of it paler, as a color is on a screen"""
    c = np.asarray(color, F)
    top = c.max(-1, keepdims=True)
    k = np.clip(2.1 - 1.05 * much, 0.74, 2.0)[..., None]
    mixed = 1.0 + 1.9 * np.clip(1 - c.min(-1, keepdims=True) / top / 0.3, 0, 1)           # the dark of yellow is amber, not olive
    k = np.where(k > 1, 1 + (k - 1) * mixed, k)
    return top * np.maximum(c / top, 1e-4) ** k * much[..., None]


def blend(a, b, k):
    return a * (1 - k[..., None]) + b * k[..., None]

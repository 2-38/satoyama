"""A continuous 192 mm tile for the *interior* colours of the cheek.

No portraits or photographic textures. RGB encodes two coloured fields
around 0.5 and irregular positive foci. Surface height lives in dermis.
Run from the repo root with Python, NumPy, SciPy and Pillow.
"""
from pathlib import Path

import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from PIL import Image

rng = np.random.default_rng(72129813)
size = 2048
side = 192.0
scale = size / side
shape = (size, size)


def field(length):
    # Cubic reconstruction from a periodic coarse lattice. Length in mm.
    n = round(side / length)
    base = rng.standard_normal((n, n)).astype(np.float32)
    t = np.arange(size, dtype=np.float32) * (n / size)
    return map_coordinates(base, np.meshgrid(t, t), mode="grid-wrap", order=3)


def blur(f, radius):
    return gaussian_filter(f, radius * scale, mode="wrap")


def mark(f, x, y, a, b, angle, strength, sharpness):
    # Deposit a soft ellipse, including any opposite-edge fragments.
    dx = np.arange(int(x * scale) - int(2 * a * scale) - 1,
                   int(x * scale) + int(2 * a * scale) + 3)
    dy = np.arange(int(y * scale) - int(2 * a * scale) - 1,
                   int(y * scale) + int(2 * a * scale) + 3)
    s, c = np.sin(angle), np.cos(angle)
    xx = (dx / scale - x)[None, :]
    yy = (dy / scale - y)[:, None]
    r2 = ((xx * c + yy * s) / a)**2 + ((yy * c - xx * s) / b)**2
    k = np.ix_(dy % size, dx % size)
    f[k] = np.maximum(f[k], strength * np.exp(-(r2**sharpness)))


def branch(f, x, y, phase, length, hue, forks):
    count = max(3, round(length / .185))
    turn = rng.normal(0, .08)
    fork = int(rng.uniform(.31, .67) * count)
    for j in range(count):
        phase += turn + rng.normal(0, .175)
        turn = turn * .91 + rng.normal(0, .024)
        pressure = np.sin(np.pi * (.09 + .91 * (j + .5) / count))**.61
        mark(f, x, y, .21, .089 * (.52 + pressure), phase, hue * pressure, 1.)
        x += .185 * np.cos(phase)
        y += .185 * np.sin(phase)
        if j == fork and forks:
            branch(f, x, y, phase + rng.choice((-1., 1.)) * rng.uniform(.52, 1.39),
                   length * rng.uniform(.33, .63), hue * .8, forks - 1)


def fields():
    melanin = .50 + .103*field(10.) + .093*field(3.74) + .064*field(1.12)
    melanin += .047*field(.53) + .033*field(.23)
    blood = .50 + .09*field(6.1) + .082*field(2.51) + .073*field(.88)
    blood += .039*field(.31)
    vessels = np.zeros(shape, np.float32)
    for i in range(582):
        branch(vessels, *rng.uniform(0, side, 2), rng.uniform(-np.pi, np.pi),
               rng.uniform(2.5, 12.), rng.uniform(.61, 1.0), 2)
    blood += .366 * blur(vessels, .113) + .117 * blur(vessels, .48)
    foci = np.zeros_like(vessels)
    for i in range(638):
        x, y = rng.uniform(0, side, 2)
        # Small scattered freckles. A minority of larger, compound islands.
        a = np.clip(rng.lognormal(-.86, .59), .16, 2.20)
        deep = rng.uniform(.34, .94)
        for j in range(1 + int(a * 2.4)):
            xx, yy = rng.normal((x, y), a * .49)
            mark(foci, xx, yy, a, a*rng.uniform(.48, .91), rng.uniform(-3., 3.),
                 deep*rng.uniform(.72, 1.08), rng.uniform(1., 2.3))
        if i % 4 == 0:
            for j in range(6):
                xx, yy = rng.normal((x, y), 2.2)
                radius = rng.uniform(.13, .45)
                mark(foci, xx, yy, radius, radius*.71, rng.uniform(-3., 3.),
                     rng.uniform(.16, .73), 1.25)
    foci = blur(foci * (1. + .21*field(.24) + .139*field(.68)), .069)
    return np.stack([melanin, blood, foci], axis=2)


if __name__ == "__main__":
    rgb = np.rint(np.clip(fields(), 0, 1) * 255.).astype("uint8")
    target = Path("Assets/pigment.png")
    Image.fromarray(rgb).save(target, compress_level=7)
    print(target, "mean", rgb.mean(axis=(0, 1)), "sd", rgb.std(axis=(0, 1)))

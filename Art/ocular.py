"""Original metric eye fields for Scene.msl. Numpy, scipy and Pillow.

R covers a 35.52 x 17.76 mm rectangle centred on the pupil. G and B
contain two square iris charts side by side, each extending to 1.12 radii.
No input photographs. Run python3 Art/ocular.py in the repository root.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates


N = 1024
rng = np.random.default_rng(77301)
pick = rng.uniform
unit = N / 17.76


def ramp(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0., 1.)
    return t * t * (3 - 2 * t)


def vessels():
    """Sparse superficial branches that narrow approaching the limbus."""
    sheets = np.zeros((3, N, N * 2), 'f')

    def ribbon(theta, r0, r1, span, width, alpha, depth):
        # Displace the angular coordinate across five scales, retaining
        # both end points. Split children off at existing centre samples.
        n = max(33, int((r0 - r1) * unit * 2.7))
        s = np.linspace(0., 1., n)
        r = r0 + s * (r1 - r0)
        a = theta + span * s
        for k in [3, 6, 12, 24, 48]:
            noise = rng.normal(size=k + 1)
            noise[[0, -1]] = 0.
            t = np.linspace(0., k, n)
            jiggle = map_coordinates(noise, [t], order=3)
            a += (r0 - r1) * .216 / (k ** 1.19) * jiggle / r
        x = r * np.cos(a) * unit + N - .5
        y = r * np.sin(a) * unit + N * .5 - .5
        speed = np.hypot(np.gradient(x), np.gradient(y))
        w = width * (1. - .46 * s)
        # Deposit integrated optical density before the point spread.
        ink = speed * unit * w * alpha * ramp(r1, r1 + .55, r)
        i, j = np.floor(x).astype(int), np.floor(y).astype(int)
        level = int(width > .047) + int(width > .088)
        for dx in [0, 1]:
            for dy in [0, 1]:
                u, v = i + dx, j + dy
                mask = (u >= 0) & (u < 2 * N) & (v >= 0) & (v < N)
                wt = (1 - np.abs(x - u)) * (1 - np.abs(y - v))
                np.add.at(sheets[level], (v[mask], u[mask]), (ink * wt)[mask])
        if depth == 0:
            return
        sign = 1 if pick() < .5 else -1
        for g in [.17, .44, .68]:
            h = int(n * (g + pick(-.09, .085)))
            stop = max(5.62 + pick(0., 1.36), r[h] - pick(.32, .89) * (r[h] - r1 + 2.35))
            if r[h] - stop > .96:
                ribbon(a[h], r[h], stop, sign * pick(.07, .214),
                       w[h] * pick(.54, .84), alpha * pick(.7, .97), depth - 1)
            sign *= -1

    for j in range(30):
        ribbon((j + pick(-.32, .36)) * 2 * np.pi / 30,
               pick(16.8, 19.3), pick(5.96, 9.74), pick(-.58, .58),
               pick(.059, .146), pick(.42, .96), 2)
    dense = sum(gaussian_filter(s, r) for s, r in zip(sheets, [1.03, 1.59, 2.27]))
    wash = gaussian_filter(dense, 5.94)
    return np.clip(dense * .882 + .674 * wash, 0., 1.)


def iris():
    y, x = (np.indices((N, N), dtype='f') + .5 - N * .5) * (2.24 / N)
    radius = np.hypot(x, y)
    t = (radius - .28) / .72
    a = np.arctan2(y, x) / (2 * np.pi) + .5

    def strands(angle, cols, rows):
        # Wrap the seam even after moving the strands apart.
        noise = rng.uniform(-1., 1., (rows, cols)).astype('f')
        return map_coordinates(noise, [t * (rows - 2) + 1, angle * cols],
                               order=3, mode='grid-wrap')

    # Bundles fan out and meet, leaving narrow recesses. Both the
    # pigment and the relief travel with the open part of the iris.
    flow = a + .0036 * strands(a, 47, 5) + .00163 * strands(a, 137, 10)
    split = flow + .00092 * strands(flow, 243, 17)
    main = strands(flow, 109, 6)
    thread = strands(split, 450, 10)
    fine = strands(split, 1044, 23)
    dust = strands(split, 1265, 113)
    radial = strands(a, 34, 6)
    fibers = .172 * main + .135 * thread + .069 * fine + .067 * dust
    pigment = .469 + fibers + .132 * radial + .079 * strands(a, 17, 4)

    # An incomplete chain around the collarette with small windows
    # between the fibres. Occasional larger crypts are farther out.
    arch = .274 + .084 * strands(flow, 37, 3) + .043 * thread + .029 * main
    rim = np.exp(-((t - arch) / .032) ** 2)
    pigment += .104 * rim + .067 * ramp(.08, .24, t)
    pits = np.zeros_like(pigment)
    for j in range(43):
        theta = pick(0., 1.)
        small = j < 35
        gap = pick(.17, .36) if small else pick(.36, .71)
        loc = (split - theta + .5) % 1. - .5
        u = loc / pick(.0024, .0086)
        v = (t - gap) / pick(.058, .173)
        d = u * u + v * v + .446 * thread + .279 * fine
        pits += pick(.38, .96) * (ramp(1., -.12, d) - .225 * np.exp(-((d - 1.) / .34) ** 2))

    # Tangential furrows don't usually trace an entire circle.
    folds = np.zeros_like(pigment)
    curve = .026 * strands(a, 8, 3) + .0094 * strands(a, 34, 3)
    for r in [.596, .641, .729, .775, .867]:
        arc = ramp(-.32, .61, strands(a, 11, 4))
        shift = .017 * strands(a, 11, 3)
        h = t + curve + shift - r + .0021 * thread
        folds += arc * (np.exp(-(h / .0073) ** 2) - .585 * np.exp(-((h - .011) / .0069) ** 2))
    mask = ramp(-.08, .016, t) * ramp(1.073, .958, t)
    grain = .5 + (pigment - .5) * mask
    relief = .5 + (.393 * pits + .253 * folds - .081 * rim - .211 * fibers) * mask
    return [grain, relief]


left = iris()
right = iris()
fields = np.stack((vessels(), *(np.hstack(pair) for pair in zip(left, right))), -1)
assert np.isfinite(fields).all() and np.quantile(fields[..., 0], .998) > .31
data = np.round(255 * np.clip(fields, 0., 1.)).astype('uint8')
Image.fromarray(data).save(Path('Assets/ocular.png'), compress_level=7)

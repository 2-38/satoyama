"""Generate the periodic skin tile from an original point field.

Run python3 Art/dermis.py at the repository root (numpy, scipy, Pillow).
Linear RGB contains a signed elevation and its two slopes. Pixel centres
cover a 24 mm square. No image of a person is used in the synthesis.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import Delaunay, cKDTree


N = 1024
mm = N / 24
rng = np.random.default_rng(27433)


def field(sigma):
    p = gaussian_filter(rng.normal(size=(N, N)), sigma, mode='wrap')
    return p / p.std()


def scatter(n):
    # Remove very short edges, including neighbours on opposing borders.
    p = rng.random((n, 2))*N
    close = cKDTree(p, boxsize=N).query_pairs(N/np.sqrt(n)*.355, output_type='ndarray')
    return np.delete(p, np.unique(close[:, 1]), 0)


def margins(p, depth, radius, keep):
    # Periodic triangulation. Retain one directed copy of each connection.
    copies = np.array([(x, y) for x in (0, -1, 1) for y in (0, -1, 1)])*N
    q = (p[None, ...]+copies[:, None, :]).reshape(-1, 2)
    tri = Delaunay(q).simplices
    edges = np.stack((tri, np.roll(tri, -1, axis=1)), -1).reshape(-1, 2)
    edges = np.unique(edges[(edges[:, 0] < len(p)) &
                            (edges[:, 0] < edges[:, 1] % len(p))], axis=0)
    delta = q[edges[:, 1]]-q[edges[:, 0]]
    d = np.linalg.norm(delta, axis=1)
    # Prefer the local tension axis. Many of the short lines fade out
    # before meeting the next follicle. Do not make a uniform lattice.
    w = np.abs(delta[:, 0]/d)
    chosen = np.flatnonzero(rng.random(len(edges)) < keep*(.45+.76*w))
    out = np.zeros((N, N))
    h = int(np.ceil(3*radius))
    for k in chosen:
        a = q[edges[k, 0]]
        b = a+delta[k]
        x0, y0 = np.floor(np.minimum(a, b)).astype(int)-h
        x1, y1 = np.ceil(np.maximum(a, b)).astype(int)+h
        x = np.arange(x0, x1)
        y = np.arange(y0, y1)[:, None]
        dx, dy = delta[k]/d[k]
        t = np.clip(((x-a[0])*dx+(y-a[1])*dy)/d[k], 0, 1)
        arc = np.sin(t*np.pi)*rng.uniform(-.067, .067)*d[k]
        rx = x-a[0]-delta[k, 0]*t+arc*dy
        ry = y-a[1]-delta[k, 1]*t-arc*dx
        size = radius*rng.uniform(.73, 1.52)
        cut = depth*rng.uniform(.22, 1.38)*np.exp(-(rx*rx+ry*ry)/size**2)
        cut *= .57+.43*np.cos(np.pi*(t-rng.random()))
        idx = y % N, x % N
        out[idx] = np.maximum(out[idx], cut)
    return out


def openings(p):
    # Slightly elongated pits with a sloping wall and raised, broken lip.
    y, x = np.mgrid[:N, :N]
    grid = np.stack((x, y), axis=-1)
    dist, i = cKDTree(p, boxsize=N).query(grid)
    q = (grid-p[i]+N/2) % N - N/2
    phi = rng.normal(0, .39, len(p))[i]
    u = q[..., 0]*np.cos(phi)+q[..., 1]*np.sin(phi)
    v = q[..., 1]*np.cos(phi)-q[..., 0]*np.sin(phi)
    radius = mm*rng.uniform(.067, .18, len(p))[i]
    r = np.hypot(u*.832, v*1.209)/radius
    r *= 1+.086*field(1.6)
    pit = np.exp(-np.square(.966*r))
    bank = np.exp(-np.square((r-1.21)*2.69))*(.171+.069*field(4.8))
    return (bank-pit)*rng.uniform(.018, .118, len(p))[i]*np.clip(3.7-dist/radius, 0, 1)


def tile():
    primary = scatter(1197)
    secondary = scatter(9678)
    h = openings(primary)
    h -= margins(primary, .035, 1.09, .682)
    h -= margins(secondary, .017, .86, .71)
    h += field(7.7)*.0081+field(2.8)*.0043+field(.74)*.0026
    h = gaussian_filter(h, .523, mode='wrap')
    h -= h.mean()
    # Periodic central differences use physical units for the slope.
    def tilt(axis):
        return (np.roll(h, -1, axis)-np.roll(h, 1, axis))*(mm*.5)
    out = np.stack((.71+h/.19, .5+tilt(1)*.5, .5+tilt(0)*.5), -1)
    raw = np.clip(np.rint(out*255), 0, 255).astype('u1')
    print('follicles', len(primary), 'mm height', np.percentile(h, [0, 1, 50, 99, 100]),
          'rms slope', tilt(0).std(), tilt(1).std(), 'clipped', np.sum(np.abs(out-.5)>.5))
    return raw


if __name__ == '__main__':
    Image.fromarray(tile()).save(Path('Assets')/'dermis.png', compress_level=7)

"""Bake neutral diffuse accessibility and a thin-shell mask, in millimetres.

Run from the project root after planes.py, with numpy and embreex.
Each lookup belongs to one rest vertex, with no atlas seams or extra
per-frame ray casts. The calculation is a local approximation. The
renderer still handles moving lights, hair, eyelids and shadows.
"""
from pathlib import Path

import numpy as np
from embreex.rtcore_scene import EmbreeScene
from embreex.mesh_construction import TriangleMesh

from planes import shape, ramp


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1.e-9)


def evaluate(points, indices, normals):
    scene = EmbreeScene()
    mesh = TriangleMesh(scene, points.astype('f'), indices.astype('i'))
    # Cosine-weighted disc lifted to the local hemisphere. Fix the
    # azimuth in head space, including the position of the polar cap.
    n = unit(normals)
    east = unit(np.cross(n, np.where(np.abs(n[:, 1:2]) > .94, [1., 0., 0.], [0., 1., 0.])))
    north = np.cross(n, east)
    directions = 256
    depth = np.zeros(len(n))
    thin = np.zeros(len(n))
    for i in range(directions):
        ring = np.sqrt((i+.5)/directions)
        azimuth = i*(np.pi*(3.-np.sqrt(5.)))
        plane = (np.cos(azimuth)*east+np.sin(azimuth)*north)*ring
        normal = np.sqrt(1.-ring*ring)*n
        # Trace through the actual curved surfaces, attenuating the
        # contribution of the more distant cheek and the far ear.
        d = scene.run((points+.127*n).astype('f'), (normal+plane).astype('f'),
                      query='DISTANCE')
        depth += np.maximum(0., 1.-d/16.5)**1.5
        if i < 32:
            d = scene.run((points-.098*n).astype('f'), (plane-normal).astype('f'),
                          query='DISTANCE')
            thin += ramp(.18, 1.06, d)*ramp(8.6, 2.37, d)
    del mesh
    return np.column_stack((depth / directions, thin / 32.))


def bake(name):
    data = Path('Assets', name+'.mesh').read_bytes()
    size = int.from_bytes(data[:4], 'little')
    v = np.frombuffer(data, '<f4', size*12, offset=8).reshape(-1, 12)
    tri = np.frombuffer(data, '<u4', offset=8+48*size).reshape(-1, 3)
    p = v[:, :3].astype(float)*1000.
    # Use the same quantised displacements as Surface.relief.
    table = np.fromfile(Path('Assets', name+'.form'), '<i2')
    assert size == table[0] and int(table[1])*7+2 == len(table)
    rows = table[2:].reshape(-1, 7)
    q = p.copy()
    n = v[:, 4:7].astype(float)
    q[rows[:, 0]] += rows[:, 1:4]*.001
    n[rows[:, 0]] = rows[:, 4:7] / 32764.
    assert abs(p + shape(p, name.startswith('female')) - q).max() < .00051
    visibility = evaluate(q, tri, n)
    # Leave the cut neck, eyes and mobile lip seam to their own shaders.
    x, y, z = p.T
    near = ramp(-106., -77., y)*ramp(94., 46., y)
    lip = ramp(34., 19., abs(x))*ramp(20., 5., abs(y+72.))*ramp(0., 17., z)
    lid = ramp(26., 15., abs(abs(x)-32.))*ramp(12., 5., abs(y))*ramp(-17., 0., z)
    visibility[:, 0] *= near*(1.-.8*lip)*(1.-.7*lid)
    visibility[:, 1] *= ramp(60., 76., abs(x))*ramp(47., 25., abs(y+18.))
    assert np.isfinite(visibility).all() and np.min(visibility) >= 0
    assert np.max(visibility) <= 1.
    Path('Assets', name+'.shade').write_bytes(np.rint(visibility*255.).astype('u1').tobytes())
    print(name, len(visibility), np.round(np.percentile(visibility, [50, 90, 99], axis=0), 4))


if __name__ == '__main__':
    for key in ('male', 'female', 'maleLow', 'femaleLow'):
        bake(key)

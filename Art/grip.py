#!/usr/bin/env python3
"""Bake ceramic cup grips. Positions during solving are in mm, Y up.
uv run --no-project --with numpy==2.5.5 --with scipy==1.18.1 Art/grip.py
"""

from pathlib import Path

import numpy as np

repo = Path(__file__).resolve().parents[1]


def mesh(k):
    g = (repo / "Assets" / (k + "Hand.mesh")).read_bytes()
    n = int.from_bytes(g[:4], "little")
    return np.frombuffer(g, dtype="<f4", count=n * 12, offset=8).reshape(n, 12)[
        :, :3
    ].astype(float) * 880, np.frombuffer(g, dtype="<u4", offset=8 + n * 48).reshape(
        -1, 3
    )


def self_hits(q):
    from scipy.spatial import cKDTree

    _i, _j = f[:, 0], f[:, 1]
    edges = np.unique(
        np.sort(np.concatenate([f[:, (0, 1)], f[:, (1, 2)], f[:, (0, 2)]]), axis=1),
        axis=0,
    )
    center = q[f].mean(1)
    maxr = np.linalg.norm(q[f] - center[:, None], axis=2).max()
    mid = q[edges].mean(1)
    length = np.linalg.norm(q[edges[:, 0]] - mid, axis=1)
    idx = cKDTree(center).query_ball_point(mid, r=length + maxr)
    x = np.repeat(np.arange(len(idx)), list(map(len, idx)))
    y = np.concatenate(idx).astype(int)
    mask = ~(edges[x, :, None] == f[y, None, :]).any((1, 2))
    line = edges[x[mask]]
    tri = f[y[mask]]
    a, b, c = q[tri].transpose(1, 0, 2)
    s, t = q[line].transpose(1, 0, 2)
    mat = np.stack((s - t, b - a, c - a), axis=2)
    ok = abs(np.linalg.det(mat)) > 1.0e-10
    dist = np.linalg.solve(mat[ok], (s - a)[ok, :, None])[:, :, 0]
    fl = (dist > 0).all(1) & (dist[:, 0] < 1) & (dist[:, 1:].sum(1) < 1)
    return np.column_stack((line[ok][fl], tri[ok][fl]))


v, f = mesh("male")


def smooth(a, b, x):
    u = np.clip((x - a) / (b - a), 0.0, 1.0)
    return u * u * (3 - 2 * u)


# The two CC0 MPFB hands share one indexing. Fit guide arcs in the
# male reference chart, but preserve lengths on *each* original mesh.
assert v.shape == (1669, 3) and f.shape == (3316, 3)
x, y, z = v.T
d = -y
m = smooth(-22, -12, z)
r = smooth(4, 10, z)
p = smooth(21, 29, z)


def mix(a, b, q):
    return a + (b - a) * q


def wall(h):
    return np.where(
        h < 30,
        34 + (h + 45) * 14 / 75,
        np.where(h < 36, 48 + (h - 30) / 6, 49 + (h - 36) * 0.25),
    )


palmar = mix(7, 13, smooth(99, 147, d))
palmar = mix(palmar, mix(0.4, 3.1, smooth(118, 164, d)), m)
palmar = mix(palmar, mix(-5.1, -3.6, smooth(119, 154, d)), r)
palmar = mix(palmar, mix(-5.8, -2.6, smooth(92, 122, d)), p)
thumb = smooth(-7, 34, x) * smooth(12, 49, -z) * smooth(112, 74, d)
thumb[768:890] = 1
thumb[1481:1491] = 1
thumb[:768] = 0
t = 0.705 * x + 0.709 * d
depth = -z - (30 + 17.5 * smooth(40, 89, t))
arc = d * 0.0159
angle = mix(-0.488 + arc, 0.39 - 0.0147 * (t - 18), thumb)
for key in ["male", "female"]:
    original, topology = mesh(key)
    assert np.array_equal(topology, f)
    scale = 1 if key == "male" else 0.828
    spread = -original[:, 2] * 0.92 + 2
    h = mix(spread, (0.7 * d - 0.71 * x - 8) * scale, thumb) - 33 * smooth(96, 1, d)
    thick = mix(
        71 - original[:, 0] * 0.77,
        wall(h)
        + mix(palmar - x, depth, thumb) * scale * 0.87
        + 10 * thumb * (1 - thumb),
        smooth(25, 86, d),
    )
    thick = np.maximum(wall(h) + 0.39, thick)

    q = np.array([np.cos(angle) * thick, h, np.sin(angle) * thick]).T

    # Projective local-global solve, one rotation per vertex. Weak material
    # attachments stabilize the palm, firm padded targets press the fingertips.
    import scipy.sparse as sp
    from scipy.sparse.linalg import factorized

    e = np.concatenate((f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]))
    e = np.unique(np.sort(e, axis=1), axis=0)
    adj = sp.csr_matrix((np.ones(len(e)), e.T), shape=(len(q), len(q)))
    adj = adj + adj.T
    step = adj @ adj @ adj + adj @ adj + adj
    E = np.column_stack(sp.triu(step, k=1).nonzero())
    di = np.linalg.norm(original[E[:, 0]] - original[E[:, 1]], axis=1)
    # retain all contact edges and distribute additional shear constraints
    e = E[di < 24]
    i, j = e.T
    target = q.copy()
    edges = original[i] - original[j]
    rev = np.append(i, j)
    n = len(v)
    A = sp.csr_matrix(
        (np.repeat([1.0, -1.0], len(i)), (np.tile(np.arange(len(i)), 2), rev)),
        shape=(len(i), n),
    )
    direct = adj[i, j].A1
    weight = np.where(
        direct > 0, np.minimum(5, (5 / np.linalg.norm(edges, axis=1)) ** 1.3), 0.12
    )
    W = A.T @ sp.diags(weight)
    cov = sp.csr_matrix(
        (weight.tolist() * 2, (rev, np.tile(np.arange(len(i)), 2))), shape=(n, len(i))
    )

    def angleGap(q):
        return np.hypot(q[:, 0], q[:, 2]) - wall(q[:, 1])

    idx = np.arange(n)
    pads = np.zeros(n)
    for k in range(5):
        finger = (idx >= k * 192) & (idx < min(k * 192 + 192, 890))
        distal = (d > (129, 136, 124, 109, 0)[k]) if k != 4 else t > 87
        pads[finger & distal] = smooth(6, 0.38, angleGap(q)[finger & distal])

    strength = (
        0.004 + 0.069 * smooth(70, 141, d) + 1.03 * pads + 0.43 * smooth(43, 10, d)
    )[:, None]
    stiffness = 0.36
    solve = factorized((W @ A + sp.diags(strength.ravel() + stiffness)).tocsc())

    def outside(p):
        proj = p.copy()
        proj[:, [0, 2]] *= np.maximum(
            1, (wall(p[:, 1]) + 0.48) / np.hypot(p[:, 0], p[:, 2])
        )[:, None]
        return proj

    # Begin with an open palm oriented to the cylinder. Bend gradually.

    X, Y, Z = original.T
    q = np.array([68 - X, -0.85 * Z - 33 - 0.28 * Y, -Y - 18]).T

    q[:, [0, 2]] *= np.minimum(1, 90 / np.hypot(q[:, 0], q[:, 2]))[:, None]
    for iteration in range(147):
        curr = q[i] - q[j]
        B = (cov @ (curr[:, :, None] * edges[:, None, :]).reshape(-1, 9)).reshape(
            -1, 3, 3
        )
        U, S, V = np.linalg.svd(B, full_matrices=False)
        U[:, :, 2] *= np.sign(np.linalg.det(U @ V))[:, None]
        R = U @ V
        grad = np.einsum("nij,nj->ni", (R[i] + R[j]) * 0.5, edges)
        q = solve(W @ grad + strength * target + stiffness * outside(q))
    q = outside(q)
    mins = angleGap((q[i] + q[j]) / 2) + 999 * (direct < 1)

    tri = q[f]

    def unit(a):
        return a / np.linalg.norm(a, axis=1)[:, None]

    rec = unit(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]))
    ref = unit(
        np.cross(
            original[f[:, 1]] - original[f[:, 0]], original[f[:, 2]] - original[f[:, 0]]
        )
    )
    dots = np.sum(rec * np.einsum("nij,nj->ni", R[f].mean(1), ref), axis=1)

    assert dots.min() > 0.15 and mins.min() > 0.025 and not len(self_hits(q))
    # Report each *distal* pad separately. Discard the wrist and hand web.
    gaps = []
    for k in range(5):
        finger = (idx >= k * 192) & (idx < min(k * 192 + 192, 890))
        distal = (d > (129, 136, 124, 109, 0)[k]) if k != 4 else t > 87
        gaps.append(np.min(angleGap(q)[finger & distal & (np.abs(q[:, 1]) < 43)]))
    print(key, "minimum edge-midpoint gap", mins.min(), "pads", np.round(gaps, 3))
    assert max(gaps) < 0.8
    normals = np.zeros_like(q)
    for t0 in f.T:
        np.add.at(normals, t0, rec)
    data = (repo / "Assets" / (key + "Hand.mesh")).read_bytes()
    chunk = (
        np.frombuffer(data, dtype="<f4", count=n * 12, offset=8).copy().reshape(n, 12)
    )
    chunk[:, :3] = q * 0.001
    chunk[:, 4:7] = unit(normals)
    (repo / "Assets" / (key + "Grip.mesh")).write_bytes(
        data[:8] + chunk.tobytes() + data[8 + n * 48 :]
    )

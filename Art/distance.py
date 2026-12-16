"""Generate the small heads from the complete high-resolution rest meshes.

Run from the project root after human.py. Requires libigl, NumPy, SciPy,
fast-simplification, trimesh and embreex. Positions below are in mm.
"""
from pathlib import Path

import fast_simplification
import igl
import numpy as np
from scipy.sparse import diags
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree
import trimesh

from common import export
import planes
import visibility


def exterior(points, faces, female):
    # Remove the oral chamber *before* simplifying. Otherwise a few
    # very long edges from inside the mouth can protrude through a cheek
    # as soon as the head turns. Cut across the opening, then walk back
    # to the lip seam along the original edges.
    x, y, z = points.T
    cut = (14 < z) & (z < 22) & (abs(x) < 30) & (abs(y + (65 if female else 74)) < 23)
    detached = ~cut[faces].any(1)
    _, labels = igl.facet_components(faces[detached])
    chamber = np.argsort(np.bincount(labels))[-2]
    detached[detached] = labels == chamber
    seeds = np.unique(faces[detached])
    assert len(seeds) > 500 and points[seeds, 2].min() < -60
    steps = dijkstra(igl.adjacency_matrix(faces), indices=seeds,
                     min_only=True, unweighted=True)
    skin = faces[steps[faces].min(1) >= 12]
    rim, = [np.asarray(r) for r in igl.boundary_loop_all(skin)
            if points[r, 1].mean() > -104]
    assert len(rim) > 50 and points[rim, 2].min() > 10
    tip = points[rim].mean(0)
    tip[2] = points[rim, 2].max() - .45
    cap = np.column_stack((np.roll(rim, -1), rim, np.full(len(rim), len(points))))
    ids, reduced = np.unique(np.vstack((skin, cap)), return_inverse=True)
    surface = np.vstack((points, tip))[ids]
    tris = reduced.reshape(-1, 3)
    # Relax the new seam without rounding off the nose, eyes or ears.
    graph = igl.adjacency_matrix(tris).astype(float)
    mean = diags(1 / graph.sum(axis=1).A1) @ graph
    near = np.r_[steps, 0][ids] < 16
    for _ in range(4):
        delta = mean @ surface - surface
        surface[near] += .46 * delta[near]
    return surface, tris


def bake(name, budget=1000):
    source = Path("Assets", name+".mesh").read_bytes()
    n = int.from_bytes(source[:4], 'little')
    vertices = np.frombuffer(source, '<f4', 12*n, offset=8).reshape(-1, 12)
    faces = np.frombuffer(source, '<u4', offset=8+48*n).reshape(-1, 3).astype('i8')
    original = vertices[:, :3].astype(float)*1000
    p, f = exterior(original, faces, name == "female")
    p, f = fast_simplification.simplify(p.copy(), f.astype("i4"), target_count=budget)
    f = f.astype('i8')
    graph = igl.adjacency_matrix(f).astype(float)
    mean = diags(1 / graph.sum(axis=1).A1) @ graph
    p += .19 * (mean @ p - p)
    # Keep an open, consistently wound seam for the articulated neck.
    neck, = igl.boundary_loop_all(f)
    assert len(neck) >= 10 and p[neck, 1].max() < -120
    assert igl.is_edge_manifold(f)
    # Carry soft per-vertex pigment over to the distance model.
    d, j = cKDTree(original).query(p, k=5)
    w = 1 / (d*d + .19)
    pigment = np.sum(vertices[j, 8:11]*w[..., None], axis=1) / w.sum(1, keepdims=True)
    mesh = trimesh.Trimesh(p*.001, f, process=False)
    low = name + 'Low'
    export(low, mesh, pigment, 20)
    planes.bake(low)
    visibility.bake(low)


if __name__ == '__main__':
    for sex in ('male', 'female'):
        bake(sex)

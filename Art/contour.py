"""Carve the nasal vestibules, bake occlusion of the conchae and nasal wings.

Run as part of human.py, immediately after export. Operate on the exported
float32 head without changing its layout, index order or expression bindings.
Lengths within this file are millimetres.
"""
from pathlib import Path
import numpy as np

def ramp(a, b, val):
    t = np.clip((val - a) / (b - a), 0., 1.)
    return t * t * (3. - 2. * t)

def unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=1)[:, None], 1e-15)

def shape(name, vertices):
    f = name == 'female'
    x, y, z = vertices.T
    axis = np.array([0., -.940, .341])
    up = np.array([0., .341, .940])
    center = np.array([0., -43., 26.8]) if f else np.array([0., -47.2, 27.8])
    h = (vertices - center) @ axis
    v = (vertices - center) @ up
    side = np.abs(x) - (8.87 if f else 9.48)
    # Pear shaped apertures with a fuller sill at the lateral edge.
    t = v + .51 + side * .23
    lateral = side - .145 * t
    r = (lateral / (4.06 + .25 * np.tanh(side))) ** 2 + (t / 3.0) ** 2
    inner = ramp(1.04, .07, r)
    rim = np.exp(-((r - 1.41) / .56) ** 2)
    # Do not pull the far side of the nose through the palate.
    gate = ramp(-8., -4.7, h) * ramp(5.7, 3., h)
    offset = (rim * .39 - inner * (3.54 if f else 5.27)) * gate
    return vertices + offset[:, None] * axis, inner * gate


def pinna(name, p):
    # Carry the ridges into both walls of the cartilage, maintaining a
    # shell instead of pressing the bowl through the back of the ear.
    # Landmarks only: Hunter et al., 2009, doi:10.1002/ajmg.a.32599.
    x, y, z = p.T
    short = name == 'female'
    size = .915 if short else 1.
    s = (z + (73. if short else 84.)) / size
    h = (y + 13.) / size
    lateral = np.abs(x) + (3. if short else 0.)
    def bump(center, height, wide, tall):
        return np.exp(-np.square((s-center)/wide)-np.square((h-height)/tall))

    # From the antitragus along the curved Y-shaped antihelix.
    r = (h+7.4)/12.
    ridge = -3.2 + 2.15*r*r
    fold = 1.14*bump(ridge, -5., 2.85, 10.6)
    groove = -1.03*bump(ridge-2.59, -3., 1.82, 12.1)
    # Broader posterior and sharply bent anterior limb.
    upper = 1.31*bump(-.43+.24*(h-4), 5.46, 2.24, 6.9)
    lower = 1.74*bump(3., 2.3+.28*s, 5.9, 1.66)
    fossa = -1.82*bump(5., 5.6+.30*s, 2.62, 2.88)
    bowl = -1.32*bump(5.6, -1.2+.16*s, 4.75, 2.47)
    root = 1.12*bump(8.7, -8.1+.15*s, 4.8, 1.57)
    tragus = 1.65*bump(13., -12., 2.3, 3.6)
    notch = -.96*bump(11.1, -16.91+.085*s, 2.14, 2.85)
    low = 1.13*bump(6.3, -16.34, 3., 3.75)
    mask = ramp(61., 77., lateral)*ramp(29., 19., np.abs(s))
    delta = fold+groove+upper+lower+fossa+bowl+root+tragus+notch+low
    d = np.clip(size * mask * delta, -2.5, 2.5)
    q = p.copy()
    q[:,0] += np.sign(x) * d
    return q

def normals(vertices, faces):
    a,b,c = vertices[faces].transpose(1,0,2)
    n = np.cross(b-a, c-a)
    areas = np.zeros_like(vertices)
    for index in faces.T:
        np.add.at(areas, index, n)
    return unit(areas)

def ambient(p, f, n, which):
    from embreex.rtcore_scene import EmbreeScene
    from embreex.mesh_construction import TriangleMesh
    scene = EmbreeScene()
    actor = TriangleMesh(scene, p.astype('<f4'), f.astype('<i4'))
    count = 256
    w = n[which]
    u = unit(np.cross(w, np.where((np.abs(w[:,1]) > .84)[:, None],
                                   [1.,0.,0.], [0.,1.,0.])))
    v = np.cross(w,u)
    start = np.ascontiguousarray(p[which] + w * .08, np.float32)
    score = np.zeros(len(start))
    # Uniform sampling of the unit disc gives cosine-weighted directions.
    for j in range(count):
        t = (j + .5) / count
        phi = j * 2.399963229728653
        direction = w * np.sqrt(1. - t) + np.sqrt(t) * (np.cos(phi)*u + np.sin(phi)*v)
        distance = scene.run(start, direction.astype('<f4'), query='DISTANCE')
        score += ramp(15., 1., np.minimum(distance, 50.))
    return score / count

def carve(name, data):
    count = int.from_bytes(data[:4], 'little')
    v = np.frombuffer(data, dtype='<f4', count=12*count, offset=8).reshape(count, 12)
    f = np.frombuffer(data, dtype='<u4', offset=8+count*48).reshape(-1, 3)
    p = v[:,:3].astype(float)*1000
    q, hollow = shape(name, p)
    q = pinna(name,q)
    n = v[:,4:7].astype(float)
    # Restrict the normal update to the changed faces. Preserve all capture
    # deltas used by the lash, lips, jaw and brow rigs.
    touched = np.unique(f[(np.linalg.norm(q-p,axis=1)[f] > .00005).any(axis=1)])
    n[touched] = normals(q,f)[touched]
    x,y,z = p.T
    a = np.abs(x)
    cheek = ramp(33., 21., a) * ramp(25., 13., np.abs(y+43.)) * ramp(10., 19., z)
    ear = ramp(58., 70., a) * ramp(42., 32., np.abs(y+14.)) * ramp(-38., -60., z)
    mask = np.maximum(ear, cheek)
    idx = np.flatnonzero(mask > 0)
    occlusion = np.zeros(len(p))
    occlusion[idx] = ambient(q, f, n, idx)
    t = mask * np.clip((occlusion-.021)*1.21, 0., .98)
    t = 1. - (1.-t)*(1.-hollow*.45)
    color = v[:,8:11] * (1.-t[:,None] * [0.85, 0.936, 0.961])
    assert np.isfinite(q).all() and np.isfinite(n).all()
    assert np.all(np.linalg.norm(n[touched],axis=1)>.99)
    v[:,8:11] = color
    v[touched,:3] = q[touched] / 1000
    v[touched,4:7] = n[touched]
    return data

def finish(name):
    dest = Path('Assets', name+'.mesh')
    dest.write_bytes(carve(name, bytearray(dest.read_bytes())))

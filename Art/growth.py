"""Bake a symmetric displacement volume for different ages.

Supply the same MPFB2 release as Art/human.py plus the child and old
targets. Only the head region is sampled. See Research/Portraits.md.
"""

import sys
from hashlib import sha256
from pathlib import Path

import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree


def source(root):
    v = []
    groups = {}
    with open(root / "base.obj") as f:
        for line in f:
            fields = line.split()
            if not fields:
                continue
            if fields[0] == "v":
                v.append(list(map(float, fields[1:4])))
            if fields[0] == "g":
                group = groups.setdefault(fields[1], [])
            if fields[0] == "f":
                ids = [int(q.split("/")[0]) - 1 for q in fields[1:]]
                for j in range(1, len(ids) - 1):
                    group.append([ids[0], ids[j], ids[j + 1]])
    pts = np.array(v)
    eye = np.unique(groups["joint-l-eye"])
    body = np.unique(groups["body"])

    def target(sex, age):
        p = pts.copy()
        d = np.loadtxt(root / f"asian-{sex}-{age}.target.gz")
        p[d[:, 0].astype(int)] += d[:, 1:4]
        center = p[eye].mean(axis=0)
        center[0] = 0
        q = (p - center) * (104.5 if sex == "male" else 109.0)
        return q[body], p[eye].mean(axis=0)[0]

    return target


def fade(start, end, profile):
    t = np.clip((profile - start) / (end - start), 0, 1)
    return t * t * (3 - 2 * t)


def field(fetch, sex, age):
    young, reference = fetch(sex, "young")
    other, span = fetch(sex, age)
    # Register around both centres of the eyes before taking a residual.
    # Game code owns body stature, skull proportions and expression.
    delta = other * (reference / span) - young
    j = (young[:, 1] > -153) & (young[:, 1] < 72) & (young[:, 2] > -93)
    samples = young[j]
    offsets = delta[j]
    mirror = np.array([-1.0, 1.0, 1.0])
    # Average the two sides. Keep expression asymmetry in the moving mesh.
    tree = cKDTree(np.vstack((samples, samples * mirror)))
    offsets = np.vstack((offsets, offsets * mirror))
    z, y, x = np.mgrid[-70:56:5, -135:46:5, 0:101:5]
    points = np.stack((x, y, z), axis=-1)
    dist, ix = tree.query(points, k=84)
    weight = np.exp(-(dist**2 - dist[..., 0, None] ** 2) / (2 * 7.8**2))
    average = np.einsum("ijka,ijkab->ijkb", weight, offsets[ix]) / weight.sum(
        axis=-1, keepdims=True
    )
    offset = gaussian_filter(average, (0.9, 0.86, 0.88, 0))
    # Soften the target near the nose separately from the final edits.
    offset[..., 0] *= fade(0, 9, x)
    inner = fade(70, 45, -z)
    side = fade(100, 76, x)
    vertical = fade(-135, -109, y) * fade(45, 21, y)
    mask = inner * side * vertical
    # Do not move the tear line, the moving eyelid or the optical pole.
    orbit = np.hypot((x - 32) / 21.0, y / 10.0)
    mask *= fade(0.94, 1.86, orbit)
    # The volume extends into the head, so the teeth, mouth lining and
    # skin share the same world coordinates through every speech pose.
    # Anchor the centre where a resident drinks from the ceramic cup.
    mouth = np.hypot(x / 14.5, (y + (76 if sex == "male" else 69)) / 12.0)
    mask *= fade(0.91, 2.34, mouth)
    ear = fade(41, 60, x) * fade(18, 51, -z)
    mask *= 1.0 - 0.76 * ear
    # Art direction in mm. Most of the shape comes from the target;
    # preserve the height of the orbit and limit the nasal displacement.
    u = np.abs(x)

    def oval(a, b, w, h):
        return np.exp(-(((u - a) / w) ** 2) - ((y - b) / h) ** 2)

    cheek = oval(42, -39, 20, 19)
    jowl = oval(42, -78, 16, 21)
    jaw = oval(42, -97, 18, 19)
    if age == "old":
        offset *= [0.63, 0.54, 0.50]
        offset[..., 1] -= 1.96 * cheek + 1.43 * jowl + 1.01 * jaw
        offset[..., 0] += 1.33 * jowl + 0.62 * jaw
        offset[..., 2] += -1.21 * oval(46, -28, 16, 15) + 1.04 * oval(26, -54, 12, 14)
        offset[..., 2] += 1.24 * oval(35, -13, 14, 7) - 0.71 * oval(30, -21, 13, 7)
    else:
        offset *= [0.68, 0.41, 0.63]
        offset[..., 0] += 1.86 * cheek - 1.18 * jaw
        offset[..., 1] += 0.82 * cheek + 0.57 * jowl
        offset[..., 2] += 1.23 * cheek + 0.93 * oval(34, -15, 16, 11)
    shoulder = fade(-44, -21, z) + fade(-44, -66, z)
    mask *= 1.0 - 0.67 * fade(-67, -109, y) * (1.0 - shoulder)
    # Keep the two mirrored halves together on the sagittal plane.
    offset[..., 0] *= fade(0, 9, x)
    offset *= mask[..., None]
    length = np.linalg.norm(offset, axis=-1, keepdims=True)
    offset *= (1.0 + (length / 6.0) ** 4) ** (-0.25)
    offset = np.rint(offset * 1000).astype("<i2")
    # Bound the gradients over the interiors of *all* trilinear cells,
    # not just at mesh vertices. Each partial derivative of this field
    # is a convex combination of the four parallel edge differences.
    d = offset.astype(float)
    bounds = []
    for axis in range(3):
        column = np.linalg.norm(np.diff(d, axis=axis), axis=-1)
        bounds.append(column.max() / 5000.0)
    bound = np.linalg.norm(bounds)
    print(
        sex,
        age,
        "peak mm",
        round(np.linalg.norm(d, axis=-1).max() / 1000.0, 3),
        "gradient",
        np.round(bounds, 4),
        "upper bound",
        round(bound, 4),
    )
    assert np.isfinite(d).all() and bound < 0.95
    assert (d[..., 0, 0] == 0).all()
    assert not np.any(d[:, (0, -1)]) and not np.any(d[0]) and not np.any(d[:, :, -1])
    return offset.tobytes()


if __name__ == "__main__":
    root = Path(sys.argv[1])
    fetch = source(root)
    body = b"".join(
        field(fetch, sex, age) for sex in ("male", "female") for age in ("old", "child")
    )
    print("bytes", len(body), sha256(body).hexdigest())
    Path(sys.argv[2]).write_bytes(body)

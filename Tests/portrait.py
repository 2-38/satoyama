"""Check portraitMS triangle ownership and all possible coarse neighbours.

Run with python3 Tests/portrait.py. The Metal study uses the real mesh stage.
This complementary check spans every edge pattern and vertex numbering,
including the midpoint ties, with exact integer coordinates.
"""
from itertools import permutations
from math import sqrt


def lattice(factor, steps):
    for tile in range(factor * factor):
        band = 2 if tile >= 4 else int(tile > 0)
        j = tile - band * band
        reverse = j & 1
        sign = 1 - 2 * reverse
        vertices = []
        for k in range((steps + 1) * (steps + 2) // 2):
            row = int(sqrt(2 * k + 0.25) - 0.499)
            col = k - row * (row + 1) // 2
            x = (band + reverse) * steps + sign * row
            y = (j // 2 + reverse) * steps + sign * col
            assert 0 <= y <= x <= factor * steps
            vertices.append((x, y))
        indices = [None] * (steps * steps)
        for row in range(steps):
            for col in range(row + 1):
                k = row * (row + 1) // 2 + col
                i = row * row + 2 * col
                indices[i] = (k, k + row + 1, k + row + 2)
                if col < row:
                    indices[i + 1] = (k, k + row + 2, k + 1)
        assert len(vertices) <= 136 and len(indices) <= 225
        for tri in indices:
            yield tuple(vertices[k] for k in tri)


def check(factor, steps, edges, order, triangles):
    count = steps * factor

    def mapped(x, y):
        w = [count - x, x - y, y]
        if 0 in w:
            a, b = int(x == count), 2 if y else 1
            if order[a] > order[b]:
                a, b = b, a
            if edges & (1 << (3 - a - b)):
                bias = (factor - int(w[a] < w[b])) // 2
                w[a] = (w[a] + bias) // factor * factor
                w[b] = count - w[a]
        return count - w[0], w[2]

    total = 0
    arcs = set()
    for tri in triangles:
        a, b, c = [mapped(*p) for p in tri]
        if a == b or a == c or b == c:
            continue
        area = ((b[0] - a[0]) * (c[1] - a[1])
                - (b[1] - a[1]) * (c[0] - a[0]))
        assert area > 0
        total += area
        for edge in ((a, b), (b, c), (c, a)):
            assert edge not in arcs
            arcs.add(edge)
    assert total == count * count
    assert not edges or factor > 1
    boundary = arcs - {(b, a) for a, b in arcs}
    expected = set()
    for i, point in enumerate((lambda k: (count, k), lambda k: (k, k), lambda k: (k, 0))):
        stride = factor if edges & (1 << i) else 1
        for k in range(0, count, stride):
            pair = (point(k), point(k + stride))
            expected.add(pair[::-1] if i == 1 else pair)
    assert boundary == expected


if __name__ == "__main__":
    cases = 0
    for factor in (1, 2, 3):
        for steps in range(2, 16):
            triangles = list(lattice(factor, steps))
            assert len(triangles) == (factor * steps) ** 2
            for edges in range(8 if factor > 1 else 1):
                for order in permutations(range(3)):
                    check(factor, steps, edges, order, triangles)
                    cases += 1
    print(cases, "portrait lattices, consistent winding and shared edges")

# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""Shapes as Papermon's renderer reads them: 16 numbers for each corner, and three corners for each triangle."""

import math

import numpy as np

# The kinds of surface that light.glsl knows and this tool uses
TINT, SOLID, LEAF, WATER, FAN, GROUND, WALL, FOAM, PANE = -1, 0, 1, 2, 3, 5, 10, 13, 14
DEEP, ICE, LAVA, LAVA_FALL = 19, 25, 41, 42
# Plants that move: flowers sway, lilies float, and a breeze passes through the crowns of trees and what hangs in them
FLOWER, CROWN, AFLOAT, HANGING = 43, 44, 45, 46
TAU = 2 * math.pi
WHITE = np.ones(3)


def unit(n):
    return n / max(1e-9, np.linalg.norm(n))


def rgb(r, g, b):
    return np.array((r, g, b)) / 255


def ring(r, y, turn, x=0, z=0):
    """A point on a level circle round (x, z)."""
    return x + r * math.cos(turn), y, z + r * math.sin(turn)


class Mesh:
    """
    Corners and triangles. A corner holds its place (0 to 2), its place in the picture (3, 4), which way it faces (5 to
    7), its kind (8), its colour (9 to 11) and the part of the picture it may show (12 to 15).
    """

    def __init__(self):
        self.corners, self.triangles, self.count = [], [], 0

    def add(self, points, facing, kind, tint, uv=None, part=(0, 0, 1, 1)):
        """A flat piece of three or four corners."""
        k = len(points)
        a = np.zeros((k, 16), "f4")
        a[:, :3], a[:, 5:8], a[:, 8], a[:, 9:12], a[:, 12:16] = points, facing, kind, tint, part
        if uv is not None:
            a[:, 3:5] = uv
        self.join(a, np.array([0, 1, 2] if k == 3 else [0, 1, 2, 0, 2, 3], "u4"))

    def join(self, corners, triangles):
        self.corners.append(corners)
        self.triangles.append(triangles + self.count)
        self.count += len(corners)

    def quad(self, points, tint, up=False):
        """A plain painted face, from its top left corner round to its bottom left."""
        a, b, c, d = map(np.array, points)
        n = unit(np.cross(c - a, b - d).astype(float))  # across both diagonals, as two corners may be one point
        self.add([a, b, c, d], -n if up and n[1] < 0 else n, TINT, tint)

    def tri(self, points, tint, up=False, out=None):
        """A plain painted triangle that faces up, or away from the point `out`."""
        a, b, c = map(np.array, points)
        n = unit(np.cross(c - a, b - a).astype(float))
        if (up and n[1] < 0) or (out is not None and np.dot(n, (a + b + c) / 3 - np.array(out)) < 0):
            n = -n
        self.add([a, b, c], n, TINT, tint)

    def box(self, low, high, tint):
        """A painted box between two corners, without its underside."""
        (x0, y0, z0), (x1, y1, z1) = low, high
        self.quad([(x0, y1, z1), (x1, y1, z1), (x1, y0, z1), (x0, y0, z1)], tint)
        self.quad([(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)], tint)
        for x, a, b in ((x0, z0, z1), (x1, z1, z0)):
            self.quad([(x, y1, a), (x, y1, b), (x, y0, b), (x, y0, a)], tint)
        self.quad([(x1, y1, z0), (x0, y1, z0), (x0, y0, z0), (x1, y0, z0)], tint)

    def arrays(self):
        return np.concatenate(self.corners), np.concatenate(self.triangles)


class Made:
    """Corners and triangles that are ready."""

    def __init__(self, corners, triangles):
        self.pair = corners, triangles

    def arrays(self):
        return self.pair


def trunk(m, path, radii, colours, sides=7):
    """A round stem along a path of points, with a radius at each."""
    turns = np.linspace(0, TAU, sides, endpoint=False)
    rings = [[np.array(ring(r, y, a, x, z)) for a in turns] for (x, y, z), r in zip(path, radii, strict=True)]
    for k, (low, high) in enumerate(zip(rings, rings[1:], strict=False)):
        middle, c = (np.array(path[k]) + path[k + 1]) / 2, colours[k % len(colours)]
        for i in range(sides):
            j = (i + 1) % sides
            m.tri((low[i], low[j], high[j]), c, out=middle)
            m.tri((low[i], high[j], high[i]), c, out=middle)


def white(_down, _chance):
    return WHITE


def ball(m, at, r, colour=white, squash=1.0, rough=0.0, seed=0, grid=(5, 9), half=False):
    """
    A ball, or the upper half of one. `colour` gets how far down a face is and a random number. `rough` moves its points
    in and out, and `grid` is how many rows and columns of faces it has.
    """
    rows, cols = grid
    rng, at, points = np.random.default_rng(seed), np.array(at, float), {}
    for i in range(rows + 1):
        t = (math.pi / 2 if half else math.pi) * i / rows
        pole = i in (0, rows) and not (half and i == rows)
        for j in range(cols):
            f = 1 if pole else 1 + rough * (rng.random() - 0.5)
            a = TAU * (j + 0.5 * (i % 2)) / cols
            points[i, j] = at + r * f * np.array(
                (math.sin(t) * math.cos(a), math.cos(t) * squash, math.sin(t) * math.sin(a))
            )
    for i in range(rows):
        for j in range(cols):
            k, c = (j + 1) % cols, colour(i / rows, rng.random())
            a, b, d, e = points[i, j], points[i, k], points[i + 1, k], points[i + 1, j]
            if i:
                m.tri((a, b, d), c, out=at)
            m.tri((a, d, e), c, out=at)

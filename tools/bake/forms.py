# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""The bare forms of plants, rocks and small things, before they wear their pictures."""

import math

import numpy as np

from mesh import TAU, WHITE, Mesh, ball, rgb, ring, trunk


def frond(m, at, turn, size, colours, parts=5):
    """A long leaf that rises and hangs over. `size` is its length, rise, droop and width."""
    length, rise, droop, width = size
    along, across = np.array((math.cos(turn), 0, math.sin(turn))), np.array((-math.sin(turn), 0, math.cos(turn)))
    steps = np.linspace(0, 1, parts + 1)
    line = [np.array(at) + along * length * t + np.array((0, rise * t - droop * t * t, 0)) for t in steps]
    wide = [width * math.sin(math.pi * (0.12 + 0.86 * t)) ** 0.8 for t in steps]
    for i in range(parts):
        for side, colour in zip((1, -1), colours, strict=True):
            edge = [line[j] + across * side * wide[j] - np.array((0, 0.45 * wide[j], 0)) for j in (i, i + 1)]
            m.quad((line[i], line[i + 1], edge[1], edge[0]), colour * (0.86 + 0.2 * i / parts), up=True)


def palm_shape():
    m, top = Mesh(), (0.2, 1.95, 0.03)
    bark = [rgb(150, 112, 70), rgb(128, 92, 56), rgb(150, 112, 70)]
    trunk(m, [(0, 0, 0), (0.05, 0.6, 0), (0.13, 1.25, 0.02), top], [0.2, 0.13, 0.11, 0.1], bark)
    for i in range(10):
        size = (1.02, 0.75, 1.15, 0.23) if i % 2 else (1.14, 0.4, 1.15, 0.23)
        frond(m, top, i * TAU / 10 + 0.2, size, (rgb(98, 190, 52), rgb(40, 124, 52)))
    return m


def broad_palm_shape():
    m, top = Mesh(), (0, 1.55, 0)
    bark = [rgb(140, 100, 62), rgb(118, 82, 50), rgb(140, 100, 62)]
    trunk(m, [(0, 0, 0), (0, 0.25, 0), (0, 1, 0), top], [0.34, 0.2, 0.16, 0.14], bark)
    for i in range(11):
        size = (1.12, 0.95, 1.2, 0.3) if i % 2 else (1.22, 0.5, 1.2, 0.3)
        frond(m, top, i * TAU / 11, size, (rgb(96, 196, 56), rgb(38, 122, 52)))
    return m


def reeds_shape():
    """Tall leaves in a long trough, three rows of them, the highest at the back."""
    m = Mesh()
    m.box((-1.45, 0, -0.38), (1.45, 0.5, 0.38), WHITE)
    m.box((-1.5, 0.44, -0.43), (1.5, 0.56, 0.43), WHITE)
    for row, (z, tall) in enumerate(((-0.26, 1.75), (0, 1.5), (0.26, 1.15))):
        for i in range(13):
            x = -1.32 + 2.64 * (i + 0.5 * (row % 2)) / 12.5
            high = tall * (0.82 + 0.18 * math.sin(i * 2.4 + row)) * (1 - 0.3 * (abs(x) / 1.4) ** 3)
            turn = TAU * ((i * 0.37 + row * 0.21) % 1)
            frond(m, (x, 0.45, z), turn, (0.34, high, high * 0.3, 0.15), (WHITE, WHITE), 4)
    return m


def banana_shape():
    m, top = Mesh(), (0.03, 1.35, 0)
    trunk(m, [(0, 0, 0), (0.02, 0.7, 0), top], [0.19, 0.16, 0.12], [WHITE])
    for i in range(8):
        frond(m, top, i * TAU / 8, (1.25, 1.15 if i % 2 else 0.8, 1.35, 0.27), (WHITE, WHITE), 6)
    for k in range(3):
        ball(m, (-0.22, 1.2 - 0.16 * k, 0.16), 0.13, squash=0.7, grid=(3, 6))
    return m


def big_leaf_shape():
    m = Mesh()
    for i in range(9):
        frond(m, (0, 0.02, 0), i * TAU / 9, (0.8, 1.05 if i % 2 else 0.6, 0.85, 0.24), (WHITE, WHITE), 4)
    return m


def lump(parts, rough, grid=(7, 14), squash=1.0):
    """Half balls on the ground: (x, y, z, radius)."""

    def build():
        m = Mesh()
        for k, (x, y, z, r) in enumerate(parts):
            ball(m, (x, y, z), r, squash=squash, rough=rough, seed=k + 1, grid=grid, half=True)
        return m

    return build


def umbrella_shape():
    m, n = Mesh(), 12
    trunk(m, [(0, 0, 0), (0, 1.75, 0)], [0.045, 0.045], [WHITE])
    for i in range(n):
        a, b = TAU * i / n, TAU * (i + 1) / n
        m.tri(((0, 1.86, 0), ring(0.6, 1.66, a), ring(0.6, 1.66, b)), WHITE, up=True)
        m.quad((ring(0.6, 1.66, a), ring(0.6, 1.66, b), ring(1.02, 1.26, b), ring(1.02, 1.26, a)), WHITE, up=True)
    return m


def castle_shape():
    m = Mesh()
    m.box((-0.55, 0, -0.45), (0.55, 0.5, 0.45), WHITE)
    for x in (-0.62, 0.62):
        for z in (-0.5, 0.5):
            trunk(m, [(x, 0, z), (x, 0.82, z)], [0.2, 0.16], [WHITE], 8)
            ball(m, (x, 0.82, z), 0.17, squash=1.2, grid=(3, 8), half=True)
    return m


def fence_shape():
    m = Mesh()
    for x, tall in ((-0.27, 0.8), (0.2, 0.74)):
        trunk(m, [(x, 0, 0), (x, tall, 0)], [0.17, 0.165], [WHITE], 9)
        for i in range(9):
            m.tri(
                ((x, tall, 0), ring(0.165, tall, TAU * i / 9, x), ring(0.165, tall, TAU * (i + 1) / 9, x)),
                WHITE,
                up=True,
            )
    return m


def bench_shape():
    m = Mesh()
    for k in range(3):
        m.box((-0.92, 0.36, -0.2 + 0.15 * k), (0.92, 0.42, -0.08 + 0.15 * k), WHITE)
    for y in (0.56, 0.74):
        m.box((-0.92, y, -0.3), (0.92, y + 0.12, -0.24), WHITE)
    for x in (-0.75, 0.67):
        m.box((x, 0, -0.22), (x + 0.08, 0.36, 0.2), WHITE)
        m.box((x, 0.36, -0.34), (x + 0.08, 0.86, -0.29), WHITE)
    return m


def deck_chair_shape():
    """A lounger seen from its foot, with its back up."""
    m = Mesh()
    for x in (-0.38, 0.28):
        for z in (-0.75, 0.3):
            m.box((x, 0, z), (x + 0.1, 0.26, z + 0.1), WHITE)
    m.box((-0.42, 0.26, -0.85), (0.42, 0.34, 0.45), WHITE)
    low, high = [(-0.42, 0.34, -0.8), (0.42, 0.34, -0.8)], [(0.42, 0.86, -1.3), (-0.42, 0.86, -1.3)]
    m.quad([high[1], high[0], low[1], low[0]], WHITE, up=True)
    m.quad([(-0.42, 0.24, -0.86), (0.42, 0.24, -0.86), (0.42, 0.78, -1.36), (-0.42, 0.78, -1.36)], WHITE)
    m.quad([(-0.42, 0.78, -1.36), (0.42, 0.78, -1.36), high[0], high[1]], WHITE, up=True)
    return m


def log_shape():
    """A log on its side, a little thicker at its near end."""
    m, n = Mesh(), 12
    ends = [
        [(x, r + r * math.sin(TAU * i / n), 0.05 + r * math.cos(TAU * i / n)) for i in range(n)]
        for x, r in ((-0.9, 0.36), (0.9, 0.33))
    ]
    for i in range(n):
        j = (i + 1) % n
        m.tri((ends[0][i], ends[0][j], ends[1][j]), WHITE, out=(0, 0.35, 0.05))
        m.tri((ends[0][i], ends[1][j], ends[1][i]), WHITE, out=(0, 0.35, 0.05))
        for end, x in zip(ends, (-0.9, 0.9), strict=True):
            m.tri(((x, 0.35, 0.05), end[i], end[j]), WHITE, out=(0, 0.35, 0.05))
    return m


def stump_shape():
    """A wide stump, cut level, with roots round its foot."""
    m, n = Mesh(), 14
    trunk(m, [(0, 0, 0), (0, 0.3, 0), (0, 0.62, 0)], [0.8, 0.66, 0.7], [WHITE], n)
    for i in range(n):
        m.tri(((0, 0.62, 0), ring(0.7, 0.62, TAU * i / n), ring(0.7, 0.62, TAU * (i + 1) / n)), WHITE, up=True)
    for i in range(6):
        x, _, z = ring(0.72, 0, TAU * (i + 0.5) / 6)
        ball(m, (x, -0.02, z), 0.24, rough=0.12, seed=i + 1, grid=(4, 8), half=True)
    return m

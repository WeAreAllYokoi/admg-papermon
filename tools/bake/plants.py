# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""
Plants, rocks and small things, made the way Papermon makes its own: a solid shape wears the pixels of its own 2D
picture, seen from the game's camera, so the pixels stay square and the colours are the picture's. The jungle tree,
round bush and white sea rock are Papermon's own shapes. Wild plants are in `wild.py`.
"""

import math

import numpy as np

from forms import (
    banana_shape,
    bench_shape,
    big_leaf_shape,
    broad_palm_shape,
    castle_shape,
    deck_chair_shape,
    fence_shape,
    log_shape,
    lump,
    palm_shape,
    reeds_shape,
    stump_shape,
    umbrella_shape,
)
from mesh import FAN, FOAM, LEAF, SOLID, TAU, WHITE, Mesh, ball, rgb, ring, trunk, unit
from sheet import TILE

CAMERA = 0.773, -0.633  # how far up the screen a thing's height and depth put it
SOFT = 0.47  # how much of a face's own direction is kept: the rest makes light run round the whole thing
SIDES = (0, 1), (0, -1), (1, 0), (-1, 0)
DARK = rgb(9, 9, 12)  # inside a cave's mouth
# Papermon's three jungle trees: how many corners each has, and the box it fills
JUNGLE = (
    (1296, -1.065, 0, -0.96, 1.104, 3.454, 1.016),
    (1296, -1.041, 0, -0.984, 1.091, 3.447, 0.97),
    (1296, -1.06, 0, -0.986, 1.046, 3.455, 1.045),
)


def bare(pixels):
    """A picture without the grass it was drawn on, and without half-clear shadows."""
    a = pixels.astype(int)
    a[a[..., 3] < 255] = 0
    red, green, blue, there = np.moveaxis(a, 2, 0)
    grass = (there > 0) & (green > 170) & (red > 70) & (red < 130) & (blue > 80) & (blue < 140)
    if grass[0, 0] or grass[0, -1] or grass[-1, 0]:
        reached = np.zeros_like(grass)
        reached[0], reached[-1], reached[:, 0], reached[:, -1] = grass[0], grass[-1], grass[:, 0], grass[:, -1]
        while True:  # from the picture's edge inwards
            wide = np.pad(reached, 1)
            more = grass & (reached | wide[:-2, 1:-1] | wide[2:, 1:-1] | wide[1:-1, :-2] | wide[1:-1, 2:])
            if (more == reached).all():
                break
            reached = more
        a[reached] = 0
    return a.astype("u1")


def filled(pixels, rows=(0, None)):
    """
    Every clear pixel takes the nearest solid one's colour, so a shape can never show a hole. The dark outline is left
    out. Also gives the box round what's solid: left, top, right, bottom.
    """
    a = pixels.copy()
    a[: rows[0]] = 0
    if rows[1] is not None:
        a[rows[1] :] = 0
    there = a[..., 3] > 0
    core = there.copy()
    for side in SIDES:
        core &= np.roll(there, side, (0, 1))
    core[0], core[-1], core[:, 0], core[:, -1] = False, False, False, False
    if not there.any():
        raise ValueError(f"pixel rows {rows[0]} to {rows[1] or len(a)} of its picture are clear or ground-coloured")
    if not core.any():  # too thin to have an inside
        core = there
    a = nearest(a, core, ~core)
    ys, xs = np.nonzero(core)
    return a, (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)


def nearest(pixels, source, target):
    """The pixels of `target` in the colour of the nearest one of `source`."""
    out = pixels.copy()
    ys, xs = np.nonzero(source)
    for y, x in zip(*np.nonzero(target), strict=True):
        k = np.argmin((ys - y) ** 2 + (xs - x) ** 2)
        out[y, x] = pixels[ys[k], xs[k]]
    out[..., 3] = 255
    return out


def dress(corners, box, picture, middle, soft=SOFT):
    """
    Gives corners their place in the picture, straight through it from the camera. Light runs round the point `middle`.
    """
    v = corners.copy()
    p = v[:, :3]
    up = CAMERA[0] * p[:, 1] + CAMERA[1] * p[:, 2]
    left, top, right, bottom = box
    v[:, 3] = (
        np.clip(left + (p[:, 0] - p[:, 0].min()) / np.ptp(p[:, 0]) * (right - left), left + 0.4, right - 0.4) / TILE
    )
    v[:, 4] = np.clip(bottom - (up - up.min()) / np.ptp(up) * (bottom - top), top + 0.4, bottom - 0.4) / TILE
    v[:, 8], v[:, 9:12] = SOLID, 1
    v[:, 12:16] = 0, 0, picture.shape[1] / TILE, picture.shape[0] / TILE
    away = p - np.array(middle)
    n = np.where((v[:, 5:8] * away).sum(1)[:, None] < -0.1, -v[:, 5:8], v[:, 5:8])
    n = soft * n + away * np.array((1, 0.47, 1)) + np.array((0, 0.24, 0)) * (soft < 1)
    v[:, 5:8] = n / np.linalg.norm(n, axis=1)[:, None]
    return v


# Every maker below gives a function from a thing's picture to the picture it wears and its shapes, one or more to
# choose from.


def solid(shapes, middle, rows=(0, None), soft=SOFT):
    """Shapes of our own that wear the whole picture."""

    def make(pixels):
        picture, box = filled(pixels, rows)
        made = [shape().arrays() for shape in shapes]
        return picture, [(dress(v, box, picture, middle, soft), i) for v, i in made]

    return make


def tree(models, shapes, rows):
    """Papermon's trees in the colours of this one."""

    def make(pixels):
        picture, box = filled(pixels, rows)
        made = []
        for shape in shapes:
            v, i = models.read(*shape)
            leaf = v[:, 8] == LEAF
            worn = dress(v[leaf], box, picture, (0, 1.64, 0))
            worn[:, 8], worn[:, 9:12] = LEAF, v[leaf, 9:12]
            v[leaf] = worn
            made.append((v, i))
        return picture, made

    return make


def as_papermon(models, shape):
    """One of Papermon's own shapes, which already has its place in a picture this size."""

    def make(pixels):
        v, i = models.read(*shape)
        return filled(pixels)[0] if v[0, 8] == LEAF else pixels, [(v, i)]

    return make


def palm(shape, crown, foot, tall):
    """
    Leaves from the crown of the picture and the trunk from below it. `crown` is the row the leaves end at, `foot` the
    one the trunk ends at, and `tall` how high the leaves start.
    """

    def make(pixels):
        picture, box = filled(pixels, (0, crown))
        low, base = filled(pixels, (crown, foot))
        picture[crown:] = low[crown:]
        v, i = shape().arrays()
        v = v.copy()
        green = v[:, 10] > v[:, 9] * 1.15
        leaves = dress(v[green], box, picture, (0, tall - 0.5, 0))
        leaves[:, 8], leaves[:, 9:12] = LEAF, 1.25  # leaves this low are shaded as the underside of a tree
        v[green], v[~green] = leaves, dress(v[~green], base, picture, (0, tall / 2, 0))
        return picture, [(v, i)]

    return make


def cards(pixels):
    """Low flowers and sprouts: each one drawn stands up from its own place on the ground."""
    high, wide = pixels.shape[:2]
    left, m = set(zip(*np.nonzero(pixels[..., 3] > 0), strict=True)), Mesh()
    while left:
        todo, one = [left.pop()], []
        while todo:
            y, x = todo.pop()
            one.append((y, x))
            near = {(y + j, x + i) for j in (-1, 0, 1) for i in (-1, 0, 1)} & left
            left -= near
            todo += near
        (top, first), (bottom, last) = np.min(one, 0), np.max(one, 0) + 1
        tall, z = (bottom - top) / TILE, bottom / TILE - 0.5
        up, back = tall * 0.95 + 0.06, tall * 0.42
        x0, x1 = (first - wide / 2) / TILE, (last - wide / 2) / TILE
        box = first / TILE, top / TILE, last / TILE, bottom / TILE
        uv = [(box[0], box[1]), (box[2], box[1]), (box[2], box[3]), (box[0], box[3])]
        points = [(x0, up, z - back), (x1, up, z - back), (x1, 0.02, z), (x0, 0.02, z)]
        m.add(points, unit(np.array((0, 0.8, 0.6))), FAN, WHITE, uv, box)
    return pixels, [m.arrays()]


def stony(make):
    """A rock's picture without the grass drawn round its foot."""

    def bared(pixels):
        a = pixels.copy()
        red, green, blue = np.moveaxis(pixels[..., :3].astype(int), 2, 0)
        grass = (green > red * 1.12) & (green > blue * 1.05)
        a[8:][grass[8:]] = 0
        return make(a)

    return bared


def foam(make, r):
    """Papermon's live foam round a rock's waterline."""

    def more(pixels):
        picture, made = make(pixels)
        m = Mesh()
        n = max(16, round(r * 32))
        for i in range(n):
            a, b = TAU * i / n, TAU * (i + 1) / n
            # neighbours share their corners, or the edge would have teeth
            outer = [ring(r * (1.13 + 0.04 * math.sin(3 * at + 1)), 0.03, at) for at in (a, b)]
            face = [*outer, ring(r * 0.94, 0.03, b), ring(r * 0.94, 0.03, a)]
            m.add(face, (0, 1, 0), FOAM, WHITE)
        v, i = m.arrays()
        return picture, [(np.concatenate([a, v]), np.concatenate([b, i + len(a)])) for a, b in made]

    return more


def cave(tint):
    """A dark opening under an arch of rocks, which wear the picture without its darkness."""

    def make(pixels):
        a = pixels.copy()
        red, _, blue = np.moveaxis(pixels[..., :3].astype(int), 2, 0)
        light = pixels[..., :3].astype(int).sum(2)
        a[(light < 110) | ((blue > red + 30) & (light < 230) & (tint[2] > 0.1))] = 0
        picture, box = filled(a)
        arch, opening, rng = Mesh(), Mesh(), np.random.default_rng(8)
        for x in (-1.02, 1.02):
            ball(arch, (x, 0.1, 0.12), 0.42, squash=1.1, rough=0.12, seed=int(9 + x), grid=(6, 10))
        for i, t in enumerate(np.linspace(0.12, math.pi - 0.12, 9)):
            at = -0.95 * math.cos(t), 0.35 + 1.15 * math.sin(t), -0.12
            ball(arch, at, 0.36 + 0.05 * rng.random(), rough=0.12, seed=i + 3, grid=(6, 10))
        ball(arch, (0, 0.1, -1.0), 0.9, squash=1.05, rough=0.1, seed=21, grid=(7, 12))
        opening.box((-0.72, 0, -0.5), (0.72, 1.2, 0.14), tint)
        whole, (v, i) = Mesh(), arch.arrays()
        whole.join(dress(v, box, picture, (0, 0.4, -0.4)), i)
        whole.join(*opening.arrays())
        return picture, [whole.arrays()]

    return make


def potted(trough, leaves):
    """
    Plants in a trough or a pot. The trough keeps hard edges and the leaves are round, and one picture runs over both.
    """

    def make(pixels):
        picture, box = filled(pixels)
        hard, soft = Mesh(), Mesh()
        wide, tall, deep, foot = trough  # `foot` is how much narrower it is at the ground
        top = [(-wide, tall, -deep), (wide, tall, -deep), (wide, tall, deep), (-wide, tall, deep)]
        low = [(x * foot, 0, z * foot) for x, _, z in top]
        hard.quad(top, WHITE, up=True)
        for i in range(4):
            j = (i + 1) % 4
            hard.tri((top[i], top[j], low[j]), WHITE, out=(0, tall / 2, 0))
            hard.tri((top[i], low[j], low[i]), WHITE, out=(0, tall / 2, 0))
        for n, (x, y, z, r, squash) in enumerate(leaves):
            ball(soft, (x, y, z), r, squash=squash, rough=0.1, seed=n + 1, grid=(7, 12))
        whole = Mesh()
        whole.join(*hard.arrays())
        whole.join(*soft.arrays())
        v, i = whole.arrays()
        worn = dress(v, box, picture, (0, 0.3, 0))
        worn[: hard.count, 5:8] = v[: hard.count, 5:8]
        return picture, [(worn, i)]

    return make


def lifebuoy_post(pixels):
    """A post with a board and a lifebuoy, painted: its picture is too thin to wear."""
    m = Mesh()
    trunk(m, [(0, 0, 0), (0, 1.9, 0)], [0.12, 0.11], [rgb(150, 104, 96)])
    m.box((-0.42, 1.42, 0.06), (0.42, 1.58, 0.16), rgb(126, 84, 78))

    def at(r, turn, z):
        return r * math.cos(turn), 0.95 + r * math.sin(turn), z

    for i in range(16):
        a, b = TAU * i / 16, TAU * (i + 1) / 16
        colour = rgb(226, 74, 78) if i % 4 == 0 else rgb(246, 246, 250)
        m.quad((at(0.4, a, 0.15), at(0.4, b, 0.15), at(0.2, b, 0.22), at(0.2, a, 0.22)), colour)
    return pixels, [m.arrays()]


def makers(models):
    """What each thing is made of, by its name in the scene's notes. `models` holds Papermon's own shapes."""
    small = solid([lump([(0, -0.05, 0, 0.47)], 0.16), lump([(0, -0.05, 0, 0.46)], 0.2)], (0, 0, 0))
    big = solid([lump([(0, -0.08, -0.05, 0.9), (-0.5, -0.06, 0.3, 0.45), (0.5, -0.06, 0.25, 0.42)], 0.13)], (0, 0, 0))
    around = [(-0.45, 0.62, 0.02, 0.46, 0.8), (0.45, 0.62, 0.02, 0.46, 0.8), (0, 0.74, -0.05, 0.5, 0.85)]
    around += [(-0.3, 0.42, 0.3, 0.2, 0.9), (0.3, 0.42, 0.3, 0.2, 0.9)]
    return {
        "Jungle tree": tree(models, JUNGLE, (0, 41)),
        "Palm tree": palm(palm_shape, 32, 44, 1.95),
        "Broad palm tree": palm(broad_palm_shape, 27, 42, 1.55),
        "Banana plant": solid([banana_shape], (0, 1.2, 0), (0, 42)),
        "Big-leaf plant": solid([big_leaf_shape], (0, -0.4, 0), (0, 28)),
        "Hibiscus": solid([lump([(0, 0.3, 0, 0.88)], 0.06, (8, 18), 0.85)], (0, 0, 0)),
        "Round bush": as_papermon(models, (288, -0.452, 0.042, -0.432, 0.452, 0.911, 0.472)),
        "White rock in the sea": as_papermon(models, (676, -0.508, -0.025, -0.478, 0.508, 0.457, 0.478)),
        "Sprouts": cards,
        "Small flowers": cards,
        "Meadow flowers": cards,
        "Bush with pink flowers": solid([lump([(0, 0.24, 0, 0.4)], 0.08, (6, 12), 0.85)], (0, 0, 0)),
        "Rock": stony(small),
        "Boulder": big,
        "Rock in the sea": foam(small, 0.5),
        "Boulder in the sea": foam(big, 1.0),
        "Blue cave mouth": cave(rgb(24, 32, 74)),
        "Planter with a bush": potted((0.94, 0.42, 0.35, 1), around),
        "Flowers in a pot": potted(
            (0.24, 0.24, 0.22, 0.72), [(0, 0.5, 0, 0.4, 0.75), (-0.12, 0.92, 0, 0.2, 0.9), (0.18, 0.7, 0.22, 0.2, 0.9)]
        ),
        "Long planter": potted((1.42, 0.4, 0.33, 1), [(x, 0.62, 0, 0.47, 1.15) for x in (-0.95, 0, 0.95)]),
        "Wide planter": solid([reeds_shape], (0, 0.3, 0)),
        "Umbrella": solid([umbrella_shape], (0, 0.6, 0), (0, 29)),
        "Sandcastle": solid([castle_shape], (0, 0.2, 0), soft=1.5),
        "Fence": solid([fence_shape], (0, 0.2, 0), soft=1.5),
        "Bench": solid([bench_shape], (0, 0.2, 0), soft=1.5),
        "Post with a lifebuoy": lifebuoy_post,
        "Deck chair": solid([deck_chair_shape], (0, -1.5, -1), soft=1.5),
        "Log": solid([log_shape], (0, 0.35, 0.05)),
        "Tree stump": stony(solid([stump_shape], (0, 0.2, 0), soft=1.5)),
    }

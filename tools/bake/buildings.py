# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""
Buildings and street furniture. Each is built on its own 2D picture: x runs from the picture's left edge in squares, z =
0 is the foot of its front wall, and y is up. A part of a picture is (left, top, width, height) in its pixels.
"""

import collections
import math

import numpy as np

from mesh import PANE, SOLID, TAU, TINT, WALL, WHITE, Made, Mesh, ball, rgb, ring, trunk, unit
from plants import CAMERA, SIDES, nearest
from sheet import LAMP, SIZE, TILE

DARK, PALE, RED = rgb(58, 60, 74), rgb(240, 240, 246), rgb(206, 46, 46)


class House(Mesh):
    """A mesh with a picture, whose top left corner is at `at` on the sheet."""

    def __init__(self, at):
        super().__init__()
        self.at = np.array(at, float)

    def skin(self, points, uv, kind=SOLID, up=False, out=None):
        """
        A flat piece with the picture on it: `uv` is the pixel at each corner. It faces up, or away from the point
        `out`.
        """
        p, uv = [np.array(q, float) for q in points], np.array(uv, float)
        n, middle = unit(np.cross(p[-1] - p[0], p[1] - p[0])), sum(p) / len(p)
        if (up and n[1] < 0) or (out is not None and np.dot(n, middle - np.array(out, float)) < 0):
            n = -n
        t = (uv + self.at) / SIZE
        for k in range(1, len(p) - 1):
            self.add([p[0], p[k], p[k + 1]], n, kind, WHITE, [t[0], t[k], t[k + 1]], (*t.min(0), *t.max(0)))

    def picture(self, points, part, kind=WALL, up=False, out=None):
        x, y, w, h = part
        self.skin(points, [(x, y), (x + w, y), (x + w, y + h), (x, y + h)], kind, up, out)

    def block(self, low, high, paint, front=None, side=None, lid=None):
        """A box between two corners. `front` and `side` are parts of the picture; `lid` is a part of it or a colour."""
        (x0, y0, z0), (x1, y1, z1) = low, high
        middle, paint = (np.array(low) + high) / 2, np.array(paint)
        for a, b, part, shade in (
            ((x0, z1), (x1, z1), front, 1),
            ((x1, z0), (x0, z0), side, 0.9),
            ((x0, z0), (x0, z1), side, 0.92),
            ((x1, z1), (x1, z0), side, 0.92),
        ):
            face = [(a[0], y1, a[1]), (b[0], y1, b[1]), (b[0], y0, b[1]), (a[0], y0, a[1])]
            if part is None:
                self.quad(face, paint * shade)
            else:
                self.picture(face, part, out=middle)
        top = [(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)]
        if lid is not None and len(lid) == 4:
            self.picture(top, lid, SOLID, True)
        else:
            self.quad(top, paint if lid is None else lid, up=True)

    def rod(self, at, tall, radii, colour, sides=10):
        """An upright post, or a cone, from height tall[0] to tall[1]."""
        trunk(self, [(at[0], y, at[1]) for y in tall], radii, [np.array(colour)], sides)

    def rim(self, low, high, thick, paint):
        """A low wall round a flat roof."""
        (x0, y0, z0), (x1, y1, z1) = low, high
        for a, b, c, d in (
            (x0, x1, z1 - thick, z1),
            (x0, x1, z0, z0 + thick),
            (x0, x0 + thick, z0, z1),
            (x1 - thick, x1, z0, z1),
        ):
            self.block((a, y0, c), (b, y1, d), paint)


def beach_shop(m):
    clay, brown = rgb(238, 132, 110), rgb(134, 72, 56)
    m.block((0.15, 0, -2.6), (3.8, 1.42, -0.05), rgb(176, 184, 180), (3, 44, 54, 18))
    m.block((0.15, 1.42, -2.6), (3.8, 2.1, -0.05), rgb(176, 184, 180), lid=rgb(200, 200, 200))
    m.rim((0.1, 2.1, -2.65), (3.9, 2.4, -0.35), 0.22, PALE)
    left, right, front, back = 0.02, 3.98, 0.1, -0.38
    m.block((left, 1.85, back), (right, 2.6, front), brown, (2, 19, 60, 15), lid=clay)
    # The round sign over the door: its own outline in the picture, 20 pixels to one unit of height
    outline = [(19, 19), (21, 16), (23, 13), (30, 11), (36, 11), (41, 13), (43, 16), (45, 19)]
    rise = [(left + (u - 2) * 0.066, 2.6 + (19 - v) / 20) for u, v in outline]
    m.skin([(x, y, front + 0.01) for x, y in rise], [(u + 0.5, v + 0.5) for u, v in outline], WALL, out=(2, 2.6, back))
    m.skin([(x, y, back) for x, y in rise], [(u + 0.5, 25) for u, _ in outline], WALL, out=(2, 2.6, front))
    for (x0, y0), (x1, y1) in zip(rise, rise[1:], strict=False):
        m.quad([(x0, y0, back), (x1, y1, back), (x1, y1, front + 0.01), (x0, y0, front + 0.01)], clay, up=True)
    awning = [(left, 1.87, front), (right, 1.87, front), (right, 1.5, 0.4), (left, 1.5, 0.4)]
    m.picture(awning, (2, 34, 60, 8), SOLID, up=True)
    m.picture(
        [(left, 1.5, 0.4), (right, 1.5, 0.4), (right, 1.38, 0.4), (left, 1.38, 0.4)],
        (2, 41, 60, 2),
        SOLID,
        out=(2, 1.4, -1),
    )
    for x in (left, right):  # the awning's two ends
        m.tri([(x, 1.87, front), (x, 1.5, 0.4), (x, 1.5, front)], clay * 0.8, out=(2, 1.6, front))


def school(m):
    cream, brown, tan = rgb(188, 180, 152), rgb(112, 88, 68), rgb(156, 144, 116)
    m.block((0.2, 0, -5.2), (6.8, 2.4, -0.25), rgb(142, 136, 138), (3, 103, 106, 37), (68, 103, 41, 37))
    m.block((0, 2.4, -5.4), (7, 2.95, -0.1), brown, (1, 93, 110, 9), (1, 93, 80, 9), cream)
    m.quad([(0.35, 2.96, -5.05), (6.65, 2.96, -5.05), (6.65, 2.96, -0.45), (0.35, 2.96, -0.45)], tan, up=True)
    dome = [(2.96, 2.0), (3.45, 2.05), (3.95, 1.75), (4.4, 1.05), (4.6, 0.02)]
    paint = rgb(74, 112, 138), rgb(214, 208, 204), rgb(228, 226, 220), rgb(236, 238, 232)
    for i in range(8):
        a, b = TAU * (i + 0.5) / 8, TAU * (i + 1.5) / 8
        lit = 0.84 + 0.16 * max(0, math.sin((a + b) / 2)) + (0.04 if i % 2 else 0)
        for (low, r0), (high, r1), colour in zip(dome, dome[1:], paint, strict=False):
            face = [ring(r, y, t, 3.5, -2.75) for r, y, t in ((r0, low, a), (r0, low, b), (r1, high, b), (r1, high, a))]
            m.quad(face, colour * lit, up=True)
    for x in (0.62, 6.38):
        for z in (-4.75, -0.75):
            m.rod((x, z), (2.95, 3.25), (0.34, 0.3), rgb(84, 88, 94))
            m.rod((x, z), (3.25, 3.65), (0.26, 0.22), rgb(100, 104, 110))
            ball(m, (x, 3.88, z), 0.32, lambda t, _: rgb(222, 180, 108) * (1.1 - 0.3 * t), grid=(5, 10))
    m.block((2.35, 0, -0.25), (4.65, 1.15, 0), rgb(100, 98, 102), (38, 128, 36, 16))
    m.block((2.25, 1.15, -0.25), (4.75, 1.55, 0.22), rgb(226, 230, 224), (37, 120, 38, 7))


def pokemon_center(m):
    x, z = 2.5, -2.45
    grey, slate, pale = rgb(120, 118, 130), rgb(86, 84, 100), rgb(190, 206, 220)
    m.rod((x, z), (0, 0.1), (2.45, 2.38), grey, 24)
    for i in range(24):
        a, b = TAU * i / 24, TAU * (i + 1) / 24
        m.tri(((x, 0.1, z), ring(2.38, 0.1, a, x, z), ring(2.38, 0.1, b, x, z)), rgb(128, 126, 136), up=True)
    for i in range(20):  # the glass room
        (px, _, pz), (qx, _, qz) = ring(1.75, 0, TAU * i / 20, x, z), ring(1.75, 0, TAU * (i + 1) / 20, x, z)
        face = [(px, 1.55, pz), (qx, 1.55, qz), (qx, 0.1, qz), (px, 0.1, pz)]
        m.picture(face, (34, 50, 12, 11), PANE, out=(x, 0.8, z))
    f = z + 1.8
    door = [(x - 0.52, 1.32, f), (x + 0.52, 1.32, f), (x + 0.52, 0.1, f), (x - 0.52, 0.1, f)]
    m.picture(door, (32, 48, 17, 14), PANE, out=(x, 0.8, z))
    for i in range(10):
        px, _, pz = ring(2.06, 0, TAU * (i + 0.5) / 10 + TAU / 4, x, z)
        m.rod((px, pz), (0.1, 1.6), (0.16, 0.13), pale, 8)
    for tall, radii, colour in (
        ((1.5, 1.82), (2.4, 2.45), slate),
        ((1.82, 1.98), (2.45, 1.75), rgb(88, 86, 102)),
        ((1.98, 2.02), (1.75, 1.3), rgb(58, 62, 80)),
        ((2.02, 2.35), (1.22, 1.3), pale),
    ):
        m.rod((x, z), tall, radii, colour, 28)
    ball(m, (x, 2.35, z), 1.28, lambda t, _: rgb(206, 68, 62) * (1.12 - 0.3 * t), 0.82, grid=(6, 22), half=True)
    _button(m, x, z)
    edge = z + 2.47  # the red cross on the roof's edge
    m.block((x - 0.09, 1.44, edge - 0.1), (x + 0.09, 2.0, edge + 0.03), RED)
    m.block((x - 0.28, 1.63, edge - 0.1), (x + 0.28, 1.81, edge + 0.035), RED)


def _button(m, x, z):
    """The button on the front of the roof's ball. Its rim stands on the dome."""
    front = z + 1.31
    for i in range(18):
        a, b = TAU * i / 18, TAU * (i + 1) / 18
        for r, out, colour in (
            (0.5, 0, rgb(62, 62, 74)),
            (0.42, 0.05, rgb(130, 130, 142)),
            (0.26, 0.1, rgb(214, 226, 240)),
        ):
            rim = [(x + r * math.cos(t), 2.42 + r * math.sin(t), front + out) for t in (a, b)]
            m.tri(((x, 2.42, front + out), *rim), colour, out=(x, 2.4, z))
        ends = ((a, front), (b, front), (b, front - 0.7), (a, front - 0.7))
        m.quad([(x + 0.5 * math.cos(t), 2.42 + 0.5 * math.sin(t), d) for t, d in ends], rgb(74, 74, 88))


def hill_house(m):
    """A log house with a steep roof whose ridge runs front to back."""
    wood, white, over = rgb(180, 138, 84), rgb(212, 208, 226), 0.3
    x0, x1, y, top, c = 0.35, 4.65, 1.45, 3.45, 2.5
    m.block((x0, 0, -3), (x1, y, 0), wood, (6, 74, 68, 20), (36, 80, 32, 12))
    for side, edge in ((1, x0 - over), (-1, x1 + over)):
        roof = [(39, 3), (39, 37), (4, 72), (4, 30)]
        uv = roof if side > 0 else [(79 - u, v) for u, v in roof]
        m.skin([(c, top, -3 - over), (c, top, over), (edge, y, over), (edge, y, -3 - over)], uv, up=True)
        z = over + 0.01
        m.quad([(c, top + 0.04, z), (edge, y + 0.04, z), (edge, y - 0.12, z), (c, top - 0.14, z)], white)
    peak = y + (top - y) * 0.96
    m.skin([(x0, y, 0), (x1, y, 0), (c, peak, 0)], [(6, 73), (74, 73), (40, 50)], WALL, out=(c, y, -3))
    m.tri([(x0, y, -3), (x1, y, -3), (c, peak, -3)], DARK, out=(c, y, 0))
    m.block((0.25, 1.36, -0.02), (4.75, 1.52, 0.12), wood * 1.05)


def garden_house(m):
    """A tall stone house with a green roof and a gable over its door."""
    stone, trim = rgb(108, 114, 130), (6, 57, 10, 2)
    x0, x1, wall, top, back, over = 0.19, 4.88, 3.3, 4.95, -3.1, 0.14
    middle = back / 2
    m.block((x0, 0, back), (x1, 3.05, 0), stone, (3, 60, 75, 50), (9, 60, 62, 29))
    m.block((x0, 3.05, back), (x1, wall, 0), stone * 0.8)
    # Each side of the roof is the clean left and right of the picture, with plain roof between them, because the
    # picture has a gable drawn on its middle
    for eave in (over, back - over):
        for a, b, part in ((0, 1.25, (0, 13, 20, 47)), (1.25, 3.75, (10, 13, 10, 47)), (3.75, 5, (60, 13, 20, 47))):
            m.picture([(a, top, middle), (b, top, middle), (b, wall, eave), (a, wall, eave)], part, SOLID, up=True)
        edge = [(0, wall, eave), (5, wall, eave), (5, wall - 0.08, eave), (0, wall - 0.08, eave)]
        m.picture(edge, trim, SOLID, out=(2.5, wall, middle))
    under = wall - 0.08
    m.quad([(0, under, back - over), (5, under, back - over), (5, under, over), (0, under, over)], DARK)
    for x in (x0, x1):
        m.tri([(x, wall, back), (x, wall, 0), (x, top - 0.1, middle)], stone * 0.92, out=(2.5, wall, middle))
    # The gable, wearing the one that's drawn
    c, peak, face, front = 2.52, wall + 1.25, over + 0.03, over + 0.2
    m.skin(
        [(c - 1.2, wall - 0.08, face), (c + 1.2, wall - 0.08, face), (c, peak - 0.1, face)],
        [(24, 60), (57, 60), (40.5, 43)],
        WALL,
        out=(c, wall, back),
    )
    for side in (-1, 1):
        x = c + side * 1.42
        roof = [(c, peak, -1.0), (c, peak, front), (x, wall, front), (x, wall, over)]
        m.skin(roof, [(40.5 + side * d, v) for d, v in ((2, 21), (2, 37), (17, 50), (15, 45))], up=True)
        m.picture(
            [(c, peak, front), (x, wall, front), (x, wall - 0.17, front), (c, peak - 0.2, front)],
            trim,
            out=(c, wall, back),
        )


def stone_face(m):
    m.block((0.06, 0, -0.75), (0.94, 1.75, -0.08), rgb(92, 116, 100), (1, 2, 14, 28), (3, 20, 5, 9), rgb(150, 166, 160))


def street_lamp(m):
    iron, grey, x, z = rgb(50, 58, 55), rgb(94, 94, 104), 0.5, -0.55
    m.rod((x, z), (0, 0.38), (0.17, 0.15), iron, 8)
    m.rod((x, z), (0.38, 0.46), (0.15, 0.07), grey, 8)
    m.rod((x, z), (0.46, 1.2), (0.065, 0.06), grey * 0.85, 7)
    m.rod((x, z), (1.2, 1.26, 1.32), (0.07, 0.15, 0.07), iron, 8)
    ball(m, (x - 0.1, 1.27, z + 0.1), 0.045, lambda *_: rgb(214, 222, 236), grid=(3, 6))
    glass = LAMP[0] + 2 - m.at[0], LAMP[1] + 2 - m.at[1], 12, 12
    for i in range(8):
        a, b = TAU * i / 8, TAU * (i + 1) / 8
        face = [ring(r, y, t, x, z) for r, y, t in ((0.25, 1.62, a), (0.25, 1.62, b), (0.11, 1.38, b), (0.11, 1.38, a))]
        m.picture(face, glass, PANE, out=(x, 1.5, z))
    path = [(x, y, z) for y in (1.62, 1.7, 1.86, 1.96)]
    trunk(m, path, [0.29, 0.36, 0.24, 0.05], [iron, grey, iron], 10)
    ball(m, (x, 1.99, z), 0.055, lambda *_: rgb(206, 214, 228), grid=(3, 6))


def sign(m):
    """A board with its picture, on two legs."""
    wood = rgb(150, 112, 70)
    m.block((0.05, 0.32, -0.46), (0.95, 0.98, -0.34), wood, (1, 1, 14, 9))
    for x in (0.2, 0.72):
        m.block((x, 0, -0.45), (x + 0.1, 0.34, -0.36), rgb(110, 78, 52))


# By the picture's file, as one name can have several pictures
BUILDINGS = {
    "beach_shop.png": beach_shop,
    "school.png": school,
    "center.png": pokemon_center,
    "home.png": hill_house,
    "garden_house.png": garden_house,
    "stone_face.png": stone_face,
    "lamp.png": street_lamp,
}
PAINTED = {"center.png", "lamp.png"}  # round shapes, whose pictures don't fall in place on their faces


def whole(pixels):
    """A building's picture with the nearest colour wherever it's clear, and without its dark outline."""
    there = pixels[..., 3] > 0
    core = there & (pixels[..., :3].astype(int).sum(2) > 190)
    inner = there.copy()
    for a, b in SIDES:
        core &= np.roll(there, (a, b), (0, 1))
        inner &= np.roll(there, (2 * a, 2 * b), (0, 1))
    return nearest(pixels, core, ~core & ~inner)


def wear(mesh, pixels, filled, at):
    """Plain faces that the camera sees take their pixels from the picture, where the picture has about that colour."""
    v, i = mesh.arrays()
    v = v.copy()
    rows = np.nonzero((pixels[..., 3] > 0).any(1))[0]
    up = CAMERA[0] * v[:, 1] + CAMERA[1] * v[:, 2]
    foot, high = rows[-1] + 1, up.max()
    place = np.stack([v[:, 0] * TILE, foot - up / high * (foot - rows[0])], 1)
    faces, first = collections.defaultdict(set), {}
    for t in i.reshape(-1, 3).tolist():  # the triangles of one flat piece share corners
        k = first.get(t[0], t[0])
        for c in t:
            first.setdefault(c, k)
            faces[k].add(c)
    tall, wide = pixels.shape[:2]
    for c in map(sorted, faces.values()):
        paint, seen = np.clip(v[c[0], 9:12], 0, 1) * 255, v[c[0], 5:8] @ np.array((0, 0.66, 0.75)) >= 0.2
        if v[c[0], 8] == TINT and seen and _suits(place[c], paint, pixels, filled):
            v[c, 3:5] = (np.clip(place[c], 0.3, (wide - 0.3, tall - 0.3)) + at) / SIZE
            v[c, 8], v[c, 9:12] = SOLID, 1
            v[c, 12:16] = *(np.array(at) / SIZE), *((np.array(at) + (wide, tall)) / SIZE)
    return Made(v, i)


def _suits(place, paint, pixels, filled):
    """
    Whether the part of the picture that falls on a face is of one colour, near the face's own, with few dark lines.
    """
    left, top = np.maximum(place.min(0), 0).astype(int)
    right, bottom = np.minimum(np.ceil(place.max(0)), pixels.shape[1::-1]).astype(int)
    here = np.s_[top:bottom, left:right]
    part = pixels[here].reshape(-1, 4)
    part = part[part[:, 3] > 0][:, :3].astype(float)
    if len(part) < 6 or (filled[here][..., :3].astype(int).sum(2) < 150).mean() > 0.12:
        return False
    middle = np.median(part, 0)
    return np.linalg.norm(middle - paint) <= 70 and (np.linalg.norm(part - middle, axis=1) > 110).mean() <= 0.3

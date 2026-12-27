# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""Land that nobody has touched: great trees with their roots, palms, ferns, flower beds, water plants and rocks."""

import math

import numpy as np

from forms import frond
from mesh import AFLOAT, CROWN, FAN, FLOWER, HANGING, LEAF, TAU, TINT, WHITE, Mesh, ball, rgb, ring, trunk, unit
from plants import CAMERA, DARK, as_papermon, cards, cave, dress, filled, foam, nearest, solid
from sheet import TILE

GRASS = 312, -0.5, 0.008, -0.156, 0.5, 0.735, 0.423  # Papermon's tall grass: its corners and its box
EARTHY = 1.14, 1.0, 0.84  # what brown rock is multiplied by, against the blue of shade
RUDDY = 1.06, 1.0, 0.92  # the same for rock that's redder as drawn
ROSY = np.array((1.2, 1.04, 1.0))  # and for a red shell, and pink and red flowers in a bed
CAMERA_UP = 0.773  # how much of a thing's height is seen from the game's camera


def without(pixels, start, hue):
    """A picture without the ground drawn round a thing's foot: from row `start` down, every pixel `hue` picks."""
    a = pixels.copy()
    red, green, blue = np.moveaxis(pixels[start:, :, :3].astype(int), 2, 0)
    a[start:][hue(red, green, blue)] = 0
    return a


def limbless(pixels, crown):
    """
    A picture without the limbs drawn in front of its leaves above row `crown`: what's more red than green there. A
    crown that's mostly such colours, as in autumn, stays whole.
    """
    red, green = pixels[:crown, :, 0].astype(int), pixels[:crown, :, 1].astype(int)
    solid = pixels[:crown, :, 3] > 0
    limbs = solid & (red > green)
    if limbs.sum() > solid.sum() / 3:
        return pixels
    a = pixels.copy()
    a[:crown][limbs] = 0
    return a


def uninked(pixels, crown):
    """
    The leaves above row `crown` without the dark lines drawn round them, which would be wide patches on leaves that
    spread. The darkest 30% of the picture counts as lines, or the darkest of the leaves if that would take all of them.
    """
    light, solid = pixels[..., :3].astype(int).sum(2), pixels[..., 3] > 0
    leaf = solid.copy()
    leaf[crown:] = False
    if not leaf.any():
        return pixels.copy()
    ink = leaf & (light <= np.quantile(light[solid], 0.3))
    if not (leaf & ~ink).any():
        ink = leaf & (light < np.quantile(light[leaf], 0.3))
    a = nearest(pixels, leaf & ~ink, ink)
    a[..., 3] = pixels[..., 3]
    return a


def unwooded(red, green, blue):
    return (green > red) | (blue > red)


def join(*meshes):
    whole = Mesh()
    for m in meshes:
        whole.join(*(m if isinstance(m, tuple) else m.arrays()))
    return whole.arrays()


def balls(parts, rough=0.1, grid=(6, 11)):
    """Whole balls: x, y, z, radius and how flat. What lies inside another ball is left out."""
    whole = Mesh()
    for n, (x, y, z, r, squash) in enumerate(parts):
        m = Mesh()
        ball(m, (x, y, z), r, squash=squash, rough=rough, seed=n + 1, grid=grid)
        v, i = m.arrays()
        p, hidden = v[i.reshape(-1, 3), :3], np.zeros(len(i) // 3, bool)
        for k, (a, b, c, far, flat) in enumerate(parts):
            if k != n:
                away = (p - np.array((a, b, c))) / np.array((far, far * flat, far))
                hidden |= (np.linalg.norm(away, axis=2) < 1 - rough / 2).all(1)
        keep = i.reshape(-1, 3)[~hidden].ravel()
        whole.join(v[keep], np.arange(len(keep), dtype="u4"))
    return whole


def heaped(parts, rough):
    """Rocks: balls that lie on their side, so no seams meet at a rock's top."""

    def build():
        v, i = balls([(z, x, y, r, 1 / flat if flat > 1 else 1) for x, y, z, r, flat in parts], rough, (8, 13)).arrays()
        v = v.copy()
        v[:, :3], v[:, 5:8] = v[:, [1, 2, 0]], v[:, [6, 7, 5]]
        v[:, 1] = np.maximum(v[:, 1], -0.05)
        m = Mesh()
        m.join(v, i)
        return m

    return build


def ragged(parts, rough, tips, seed=0, plain=False):
    """
    A crown of leaves: balls with a craggy skin, and `tips` that hang over the edge of each lower one, as Papermon's own
    trees have. `plain` leaves out the small leaves, for a picture that already has them pixel by pixel,
    or for a crown that gets them later.
    """
    whole, rng = balls(parts, rough), np.random.default_rng(seed)
    for x, y, z, r, squash in parts:
        far = math.hypot(x, z)
        if far < 0.3:
            continue
        out = np.array((x / far, 0, z / far))
        side = np.array((-out[2], 0, out[0]))
        for k in range(tips):
            turn = (k + 0.5) / tips * 2.6 - 1.3 + rng.uniform(-0.12, 0.12)
            to = out * math.cos(turn) + side * math.sin(turn)
            across = np.array((-to[2], 0, to[0])) * r * rng.uniform(0.2, 0.3)
            top = np.array((x, y - r * squash * 0.12, z)) + to * r * 0.93
            low = np.array((x, y - r * squash * rng.uniform(0.62, 0.86), z)) + to * r * rng.uniform(0.98, 1.1)
            if not any(
                np.linalg.norm((low - (a, b, c)) / (far_, far_ * flat, far_)) < 0.94
                for a, b, c, far_, flat in parts
                if (a, b, c) != (x, y, z)
            ):
                whole.tri((top - across, top + across, low), WHITE, out=(x, y, z))
    return whole if plain else leafed(whole, rng)


def shallower(crown, share):
    """Makes a crown a `share` as deep, front to back, so that the camera sees the trunk under it."""
    for corners in crown.corners:
        corners[:, 2] *= share
        corners[:, 7] /= share
        corners[:, 5:8] /= np.maximum(np.linalg.norm(corners[:, 5:8], axis=1), 1e-9)[:, None]
    return crown


def leafed(crown, rng, size=0.4, each=0.1):
    """
    A crown with small leaves over all of it that the camera sees, one for every `each` of a square. No two catch the
    light quite alike, which is what makes foliage look like leaves and not like a surface.
    """
    v, i = crown.arrays()
    v, m = v.copy(), Mesh()
    corners = v[i.reshape(-1, 3)]
    a, b, c, n = corners[:, 0, :3], corners[:, 1, :3], corners[:, 2, :3], corners[:, 0, 5:8]
    v[:, 9:12] *= np.repeat(rng.uniform(0.86, 1.1, len(i) // 3), 3)[:, None] if len(v) == len(i) else 1
    m.join(v, i)
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2 * (n @ np.array((0, 0.77, 0.63)) > -0.1)
    count = int(area.sum() / each)
    for face in rng.choice(len(area), count, p=area / area.sum()):
        s, t = np.sort(rng.random(2))
        at, out = a[face] * s + b[face] * (t - s) + c[face] * (1 - t), n[face]
        down = np.array((rng.uniform(-0.7, 0.7), -1.0, rng.uniform(-0.2, 0.7)))
        down = unit(down - out * (down @ out))
        long, side = size * rng.uniform(0.75, 1.3), np.cross(out, down) * size * rng.uniform(0.38, 0.52)
        root = at + out * 0.02 - down * long * 0.4
        middle = root + down * long * 0.42 + out * 0.07
        points = (root, middle - side, root + down * long + out * 0.05, middle + side)
        m.add(points, unit(out + rng.uniform(-0.5, 0.5, 3)), TINT, WHITE * rng.uniform(0.84, 1.17))
    return m


def around(count, far, y, r, squash=0.9, turn=0.0):
    """Balls in a ring, for a crown."""
    return [
        (far * math.cos(TAU * i / count + turn), y, far * math.sin(TAU * i / count + turn), r, squash)
        for i in range(count)
    ]


def roots(count, top, foot, tall, thick):
    """A trunk that spreads into roots: `top` and `foot` are its half widths, and `thick` that of one root."""
    m = Mesh()
    trunk(m, [(0, 0, 0), (0, tall * 0.35, 0), (0, tall, 0)], [foot * 0.62, top, top * 0.92], [WHITE], 10)
    for i in range(count):
        a, long = TAU * (i + 0.25) / count, foot * (1 if i % 2 else 0.86)
        line = [
            ring(r, y, a + 0.12 * k)
            for k, (r, y) in enumerate(
                ((top * 0.75, tall * 0.85), (top + 0.08, tall * 0.5), (long * 0.86, tall * 0.17), (long, -0.03))
            )
        ]
        trunk(m, line, [thick * 0.8, thick, thick * 0.9, thick * 0.45], [WHITE], 6)
    return m


def tree(crown, wood, rows, middle, low=(), foot_hue=unwooded, tint=None, limbs=False):
    """
    A crown over a trunk. `rows` are a picture's height and its rows where the crown ends and where the wood starts and
    ends. A picture of another height is divided the same way.
    `middle` is the height the light runs round, and `low` has leaves at the foot, worn from the same rows. A crown
    with a `tint` keeps the colours of its picture better, and `limbs` says that the picture has some over its leaves.
    """

    def make(pixels):
        scale = pixels.shape[0] / rows[0]
        crown_end, wood_start, wood_end = (round(row * scale) for row in rows[1:])
        picture, box = filled(limbless(pixels, crown_end) if limbs else pixels, (0, crown_end))
        bark, base = filled(without(pixels, wood_start, foot_hue), (wood_start, wood_end))
        v, i = crown().arrays()
        leaves = dress(v, box, picture, (0, middle, 0), 0.6)
        # the renderer cools and darkens what it knows as leaves
        leaves[:, 8], leaves[:, 9:12] = LEAF if tint is None else CROWN, v[:, 9:12] * (tint or 1.12)
        picture = np.concatenate([picture, bark])
        w, j = wood().arrays()
        stem = dress(w, base, bark, (0, middle * 0.3, 0), 0.8)
        parts = [(leaves, i), (stem, j)]
        if low:
            u, k = leafed(balls(low, 0.35, (5, 9)), np.random.default_rng(3), 0.22, 0.04).arrays()
            left, _, right, bottom = box
            part = [left + 6 * scale, bottom - 12 * scale, right - 6 * scale, bottom - 2 * scale]
            shrub = dress(u, part, picture[: pixels.shape[0]], (0, -0.3, 0))
            shrub[:, 9:12] = u[:, 9:12] * 0.86
            parts.append((shrub, k))
        for corners, _ in parts:
            corners[:, 15] = 2 * pixels.shape[0] / TILE
        stem[:, 4] += pixels.shape[0] / TILE
        return picture, [join(*parts)]

    return make


def bush(crown, hue):
    """A crown on the ground in its picture's greens: what `hue` picks gives way to the leaves beside it."""

    def make(pixels):
        there = pixels[..., 3] > 0
        other = there & hue(*np.moveaxis(pixels[..., :3].astype(int), 2, 0))
        if there.any() and not (there & ~other).any():
            raise ValueError("its picture has no leaves, only the colours of flowers")
        green = nearest(pixels, there & ~other, other)
        green[..., 3] = pixels[..., 3]
        picture, box = filled(uninked(green, len(green)))
        v, i = crown().arrays()
        leaves = dress(v, box, picture, (0, 0.2, 0), 0.6)
        # the picture's dark outline is gone, so the leaves are a deeper green, or they'd melt into the grass
        leaves[:, 8], leaves[:, 9:12] = LEAF, v[:, 9:12] * (0.62, 1.0, 0.8)
        return picture, [(leaves, i)]

    return make


def fruit(colour, r):
    def grow(m, at, _facing, seed):
        ball(m, at, r, lambda down, _chance: colour * (1.12 - 0.42 * down), seed=seed, grid=(5, 8))

    return grow


def blossom(petal, heart, r):
    """Five pointed petals round a heart, facing out of the leaves."""

    def grow(m, at, facing, _seed):
        side = unit(np.cross(facing, (0.0, 1.0, 0.0)))
        up = np.cross(side, facing)
        for i in range(5):
            a = [TAU * (i + k) / 5 for k in (-0.42, 0, 0.42)]
            left, end, right = (
                at + (side * math.cos(t) + up * math.sin(t)) * r * far
                for t, far in zip(a, (0.85, 1.25, 0.85), strict=True)
            )
            m.quad((at, left, end + facing * r * 0.25, right), petal * (0.88 + 0.12 * (i % 2)))
            m.corners[-1][:, 5:8] = unit(facing + np.array((0, 0.6, 0)))
        ball(m, at + facing * r * 0.12, r * 0.34, lambda _down, _chance: heart, grid=(3, 6))

    return grow


def pictured(size, tint):
    """A flower as it's drawn, pixel by pixel, that stands off the leaves and faces the camera like a shallow bowl."""

    def grow(m, at, _facing, box):
        left, top, right, bottom = (k / TILE for k in box)
        near, half = np.array((0, -CAMERA[1], CAMERA[0])), (right - left) * size / 2
        part, tall = (left, top, right, bottom), (bottom - top) * size / 2

        def edge(x, y, out):
            place = at + near * (0.1 + out) + np.array((half * x, CAMERA[0] * tall * y, CAMERA[1] * tall * y))
            return place, (left + (right - left) * (1 + x) / 2, top + (bottom - top) * (1 - y) / 2)

        heart = edge(0, 0, 0)
        rim = [edge(x, y, 0.09) for x, y in ((-1, 1), (0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0))]
        for i in range(0, 8, 2):
            points, shown = zip(rim[i - 1], rim[i], rim[i + 1], heart, strict=True)
            facing = unit(np.cross(points[2] - points[0], points[1] - points[3]))
            facing = unit(facing * (1 if facing @ near > 0 else -1) + np.array((0, 0.5, 0)))
            m.add(points, facing, CROWN, np.array(tint), shown, part)

    return grow


def hang(make, hue, grow, sink=0.1, least=6, drawn=False):
    """
    Fruit or blossoms, each made by `grow` on the leaf it's drawn on. `hue` picks their pixels by their colour, and
    fewer than `least` of them together are only a bud. With `drawn`, `grow` gets the place of those pixels.
    """

    def more(pixels):
        picture, made = make(pixels)
        there = hue(*np.moveaxis(pixels[..., :3].astype(int), 2, 0)) & (pixels[..., 3] > 0)
        todo, spots = set(zip(*np.nonzero(there), strict=True)), []
        while todo:
            one = np.array(_piece(todo))[:, ::-1]
            if len(one) >= least:
                spots.append((one.mean(0) + 0.5, np.concatenate([one.min(0), one.max(0) + 1])))
        if not spots:
            return picture, made
        for (x, y), _ in spots:  # what's drawn there gives way to the leaves beside it
            ys, xs = np.ogrid[: picture.shape[0], : picture.shape[1]]
            near = np.maximum(abs(ys + 0.5 - y), abs(xs + 0.5 - x))
            picture = nearest(picture, (near > 4.5) & (near < 7), near <= 4.5)
        above = len(picture)
        if drawn:  # the flowers and buds alone come below the rest
            picture = np.concatenate([picture, np.where(there[..., None], pixels, 0)])
        out = []
        for v, i in made:
            m = Mesh()
            leaf = v[v[:, 8] == LEAF]
            for n, ((x, y), box) in enumerate(spots):
                far = np.hypot(leaf[:, 3] * TILE - x, leaf[:, 4] * TILE - y)
                near = leaf[far < far.min() + 2.5]
                at = near[np.argmax(near[:, 1] * 0.63 + near[:, 2] * 0.77)]
                p = at[:3] - at[5:8] * sink + np.array((0, 0.02, 0.05))
                facing = unit(at[5:8] + np.array((0, 0.1, 0.5)))
                grow(m, p, facing, box + (0, above, 0, above) if drawn else n)
            for corners in m.corners:
                corners[corners[:, 8] == TINT, 8] = HANGING
            out.append(join((v, i), m))
        return picture, out

    return more


def warmed(make, tint):
    """Something red or brown, which the blue light of shade and caves would turn purple or grey."""

    def more(pixels):
        picture, made = make(pixels)
        out = []
        for v, i in made:
            v = v.copy()
            v[:, 9:12] *= tint
            out.append((v, i))
        return picture, out

    return more


def mottled(make, far=3 / 32):
    """
    Leaves that each take their colour from a spot beside them, up to `far` of the picture's height each way. A picture
    that shades smoothly would otherwise make a crown look like one smooth skin.
    """

    def more(pixels):
        picture, made = make(pixels)
        out = []
        for v, i in made:
            v, faces, rng = v.copy(), i.reshape(-1, 3).astype(int), np.random.default_rng(len(v))
            # Corners that belong together lie one after another
            first = faces.min(1) > np.maximum.accumulate(np.r_[-1, faces.max(1)[:-1]])
            group = np.zeros(len(v), int)
            group[faces] = np.cumsum(first)[:, None]
            leaf = v[:, 8] == LEAF
            most = far * len(pixels) / TILE
            shift = rng.uniform(-most, most, (group.max() + 1, 2))
            low, high = np.full_like(shift, np.inf), np.full_like(shift, -np.inf)
            np.minimum.at(low, group[leaf], v[leaf, 3:5])
            np.maximum.at(high, group[leaf], v[leaf, 3:5])
            # A leaf stays whole, and inside the crown's part of the picture
            shift = np.clip(shift, v[leaf, 3:5].min(0) - low, v[leaf, 3:5].max(0) - high)
            v[leaf, 3:5] += shift[group[leaf]]
            out.append((v, i))
        return picture, out

    return more


def tall_palm(tall, reach, lean=0.0, count=11, wide=0.34, thick=0.2):
    """A palm: how high its leaves start, how far they reach, and how far its trunk leans."""

    def build():
        m, top = Mesh(), (lean, tall, 0.02)
        line = [(0, -0.02, 0), (lean * 0.12, tall * 0.2, 0), (lean * 0.45, tall * 0.6, 0.01), top]
        trunk(m, line, [thick * 1.7, thick * 1.05, thick * 0.86, thick * 0.8], [WHITE], 9)
        stem = m.count
        for i in range(count):
            rise, droop = ((0.72, 1.15), (0.36, 1.05), (1.02, 1.1))[i % 3]
            _feather(m, top, i * TAU / count + 0.2, (reach * (1 if i % 3 else 0.9), rise * reach, droop * reach, wide))
        return m, stem

    return build


def _feather(m, at, turn, size, leaves=9):
    """A palm leaf: narrow leaflets on both sides of a rib that rises and hangs over."""
    length, rise, droop, wide = size
    along, across = np.array((math.cos(turn), 0, math.sin(turn))), np.array((-math.sin(turn), 0, math.cos(turn)))

    def rib(t):
        return np.array(at) + along * length * t + np.array((0, rise * t - droop * t * t, 0))

    step = 0.94 / leaves
    for i in range(leaves):
        t = 0.06 + step * i
        out = wide * (0.55 + 0.75 * math.sin(math.pi * (0.1 + 0.8 * t))) * (1 - 0.55 * t * t)
        for side in (1, -1):
            tip = rib(t + step) + across * side * out + along * out * 0.75 - np.array((0, 0.34 * out, 0))
            m.tri((rib(t), rib(min(t + step * 1.25, 1)), tip), WHITE * (0.92 if side > 0 else 0.8), up=True)
    m.tri((rib(0.9) + across * 0.07, rib(0.9) - across * 0.07, rib(1.08)), WHITE * 0.9, up=True)


def palm(shape, rows, tall):
    """`rows` are a picture's height and its rows where the trunk starts, the leaves end and the trunk ends."""

    def make(pixels):
        start, crown, foot = (round(row * pixels.shape[0] / rows[0]) for row in rows[1:])
        m, stem = shape()
        v, i = m.arrays()
        picture, box = filled(uninked(without(pixels, start - 1, lambda r, g, b: r > g), crown), (0, crown))
        bark, base = filled(without(pixels, start, unwooded), (start, foot))
        leaves = dress(v[stem:], box, picture, (0, tall - 0.6, 0))
        leaves[:, 8], leaves[:, 9:12] = LEAF, v[stem:, 9:12] * 1.55
        wood = dress(v[:stem], base, bark, (0, tall / 2, 0))
        wood[:, 4] += pixels.shape[0] / TILE
        worn = np.concatenate([wood, leaves])
        worn[:, 15] = 2 * pixels.shape[0] / TILE
        return np.concatenate([picture, bark]), [(worn, i)]

    return make


def rosette(count, long, rise, width):
    """Leaves that spread from one point. They sway, and part round a walker's feet."""
    lengths = 3

    def make(pixels):
        m = Mesh()
        for k, (n, far, up) in enumerate(((count, 1, 1), (count - 3, 0.55, 1.35))):
            for i in range(n):
                turn = TAU * (i + 0.5 * k) / n
                frond(m, (0, 0.01, 0), turn, (long * far, rise * up, rise * up * 0.95, width), (WHITE, WHITE), lengths)
        v, i = m.arrays()
        picture = leaf_strip(pixels)
        worn = dress(v, (0, 0, TILE, TILE), picture, (0, -0.4, 0))
        # `frond` gives each length of a leaf two faces, one for each side of its rib, from the rib out to the edge
        face, corner = np.divmod(np.arange(len(v)), 4)
        along = (face // 2 % lengths + np.isin(corner, (1, 2))) / lengths
        worn[:, 3] = (np.where(face % 2, 8, 0) + np.where(corner < 2, 0.05, 1.95)) / TILE
        worn[:, 4] = (15.6 - 12 * along) / TILE  # the renderer holds a leaf still at its picture's lowest row
        worn[:, 8] = FAN
        return picture, [(worn, i)]

    return make


def leaf_strip(pixels):
    """
    One leaf in four of a picture's greens, from its root in the lowest row up to its tip: a bright side in the left
    half and a shaded one in the right, each with its rib first and then its edge. A plant's own picture has all its
    leaves at once, and would put pieces of several on each.
    """
    red, green, blue = np.moveaxis(pixels[..., :3].astype(int), 2, 0)
    colours = pixels[(pixels[..., 3] > 0) & (green > red) & (green > blue)]
    if not len(colours):
        raise ValueError("its picture has no green in it")
    colours = colours[np.argsort(colours[:, :3].astype(int).sum(1), kind="stable")]
    dark, deep, light, bright = colours[[round(q * (len(colours) - 1)) for q in (0.15, 0.5, 0.75, 0.95)]]
    strip = np.zeros((TILE, TILE, 4), "u1")
    for low, high, *sides in (
        (11, 16, dark, dark, dark, dark),
        (9, 11, light, deep, deep, dark),
        (5, 9, bright, light, light, dark),
        (0, 5, bright, light, deep, deep),
    ):
        # the shaded rib starts a column early, as the renderer blends across a pixel's border
        strip[low:high] = np.repeat(sides, (1, 6, 2, 7), axis=0)
    strip[..., 3] = 255
    return strip


def taller(make, by):
    def more(pixels):
        picture, made = make(pixels)
        for v, _ in made:
            v[:, 1] *= by
        return picture, made

    return more


def bigger(make, by):
    def more(pixels):
        picture, made = make(pixels)
        for v, _ in made:
            v[:, :3] *= by
        return picture, made

    return more


def bed(pixels):
    """A bed of flowers: every head stands on its own stem over low leaves."""
    m, high, wide = Mesh(), *pixels.shape[:2]
    red, green, blue = np.moveaxis(pixels[..., :3].astype(int), 2, 0)
    there = pixels[..., 3] > 0
    leaf = there & (green > red + 8) & (green > blue)
    todo = set(zip(*np.nonzero(there & ~leaf), strict=True))
    while todo:
        ys, xs = zip(*_piece(todo), strict=True)
        if len(ys) < 5:
            continue
        x0, x1, y0, y1 = min(xs), max(xs) + 1, min(ys), min(max(ys) + 3, high)
        z, tall = y1 / TILE - high / TILE / 2, (y1 - y0) / TILE * 0.95 + 0.12
        red, green, blue = pixels[ys, xs, :3].mean(0)
        tint = ROSY if red > max(green, blue) + 45 else WHITE
        _card(m, (x0, y0, x1, y1), wide, z, (tall, tall * 0.35), FLOWER, tint)
    for y in range(2, high - 2, 6):  # the leaves, in low rows one behind another
        z = (y + 6) / TILE - high / TILE / 2
        for x in range(0, wide, 8):
            if leaf[y : y + 6, x : x + 8].sum() > 8:
                _card(m, (x, y, x + 8, y + 6), wide, z, (0.2, 0.16), FLOWER)
    shown = pixels.copy()
    return shown, [m.arrays()]


def _piece(todo):
    """Takes one group of touching pixels out of `todo`."""
    new, one = [todo.pop()], []
    while new:
        y, x = new.pop()
        one.append((y, x))
        near = {(y + j, x + i) for j, i in ((0, 1), (0, -1), (1, 0), (-1, 0))} & todo
        todo -= near
        new += near
    return one


def _card(m, box, wide, z, size, kind, tint=WHITE):
    """A part of a picture that stands up. `size` is how high it is and how far it leans back."""
    tall, back = size
    x0, y0, x1, y1 = box
    left, right = x0 / TILE - wide / TILE / 2, x1 / TILE - wide / TILE / 2
    points = [(left, tall, z - back), (right, tall, z - back), (right, 0.015, z), (left, 0.015, z)]
    part = tuple(k / TILE for k in box)
    uv = [(part[0], part[1]), (part[2], part[1]), (part[2], part[3]), (part[0], part[3])]
    m.add(points, unit(np.array((0, 0.85, 0.5))), kind, tint, uv, part)


def afloat(pixels):
    """Leaves flat on the water, and the flowers among them standing up, pixel by pixel as they're drawn."""
    red, green, blue = np.moveaxis(pixels[..., :3].astype(int), 2, 0)
    a = pixels.copy()
    a[(blue > green) & (blue > red)] = 0
    a[..., 3] = np.where(a[..., 3] > 127, 255, 0)
    high, wide = a.shape[:2]
    m, w, h = Mesh(), wide / TILE / 2, high / TILE / 2
    flat = [(-w, 0.035, -h), (w, 0.035, -h), (w, 0.035, h), (-w, 0.035, h)]
    m.add(flat, (0, 1, 0), AFLOAT, WHITE, [(0, 0), (2 * w, 0), (2 * w, 2 * h), (0, 2 * h)], (0, 0, 2 * w, 2 * h))
    flower = (a[..., 3] > 0) & (red > green + 20)
    todo, boxes, stands = set(zip(*np.nonzero(flower), strict=True)), [], np.zeros_like(flower)
    while todo:
        ys, xs = map(np.array, zip(*_piece(todo), strict=True))
        if len(ys) > 12:  # fewer are a bud, which stays on the leaves
            boxes.append((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
            stands[ys, xs] = True
    if not boxes:
        return a, [m.arrays()]
    # the picture has the leaves alone, and below them the flowers alone
    leaf, leaves, flowers = (a[..., 3] > 0) & ~stands, a.copy(), a.copy()
    leaves[stands], flowers[~stands] = nearest(a, leaf, stands)[stands] if leaf.any() else 0, 0
    for box in boxes:
        cupped(m, box, (wide, high))
    return np.concatenate([leaves, flowers]), [m.arrays()]


def cupped(m, box, size):
    """
    A flower pixel by pixel as it's drawn, bent into a cup. Every part moves only along the camera's view, so its
    outline stays. It's in the picture below the first one, and `size` is how wide and high that is.
    """
    (left, top, right, bottom), (wide, high) = box, size
    foot = (bottom - high / 2) / TILE + 0.02  # so that its lower edge is where it's drawn on the leaves
    part = left / TILE, (high + top) / TILE, right / TILE, (high + bottom) / TILE

    def at(i, k):
        across, down = i / 2 - 1, k / 4
        x, up = (left + (right - left) * i / 4 - wide / 2) / TILE, (bottom - top) * (1 - down) / TILE
        deep = 0.26 * down - 0.1 - 0.16 * math.sin(math.pi * down) * (1 - across**2) + 0.05 * across**2
        return x, 0.05 + (up - CAMERA[1] * deep) / CAMERA[0], foot + deep

    for i in range(4):
        for k in range(4):
            points = np.array([at(i, k), at(i + 1, k), at(i + 1, k + 1), at(i, k + 1)])
            uv = [
                (part[0] + (part[2] - part[0]) * a / 4, part[1] + (part[3] - part[1]) * b / 4)
                for a, b in ((i, k), (i + 1, k), (i + 1, k + 1), (i, k + 1))
            ]
            facing = unit(np.cross(points[3] - points[1], points[2] - points[0]))
            facing = unit(facing * (1 if facing[2] + facing[1] >= 0 else -1) + np.array((0, 0.7, 0.2)))
            # the blue light of shade would turn its reds purple
            m.add(points, facing, AFLOAT, np.array((1.3, 1.1, 1.0)), uv, part)


def through(spot, at, picture, above=0):
    """
    Where points show a picture, straight through it from the camera and a pixel for each sixteenth of a square. The
    point `at` shows the pixel `spot`. There are `above` rows of other pictures over this one.
    """
    high, wide = picture.shape[:2]

    def place(points):
        p = np.asarray(points, float)[:, :3] - np.array(at)
        x = spot[0] + p[:, 0] * TILE
        y = spot[1] - (CAMERA[0] * p[:, 1] + CAMERA[1] * p[:, 2]) * TILE
        return np.stack((np.clip(x, 0.1, wide - 0.1), above + np.clip(y, 0.1, high - 0.1)), 1) / TILE

    return place


def faced(m, part):
    """Gives a function that adds faces to a mesh, with the picture where `at` places it. `up` lights them more."""

    def face(points, tint, at, up=(0, 0, 0)):
        a, b, c = np.array(points[:3])
        facing = unit(np.cross(c - a, b - a))
        facing = unit(facing * (1 if facing[1] >= 0 else -1) + np.array(up))
        m.add(points, facing, AFLOAT, WHITE * tint, at(points), part)

    return face


def petals(face, at, shape, shown):
    """A ring of pointed petals: how many, how far they reach and rise, how far the ring is turned, and their tint."""
    count, far, tall, turn, tint = shape
    x, y, z = at
    for i in range(count):
        a = TAU * i / count + turn
        root, tip = np.array(ring(0.03, y, a, x, z)), np.array(ring(far, y + tall, a, x, z))
        side = np.array((-math.sin(a), 0, math.cos(a))) * far * 0.36
        middle = root + (tip - root) * 0.55
        face((root, middle - side, tip, middle + side), tint, shown, (0, 0.8, 0.3))


def lily(pixels):
    """
    A giant water lily: a round leaf with a raised rim, and a flower on it. The leaf mixes the brightest of the
    picture's greens with a middle one, the rim that one with a darker one, and the flower has the brightest of its
    yellows. Outlines and foam are drawn too, and stay out.
    """
    red, green, blue = np.moveaxis(pixels[..., :3].astype(int), 2, 0)
    there = pixels[..., 3] > 0
    # foam is nearly as blue as it's green
    leafy = there & (green > red) & (green > 1.15 * blue)
    yellow = there & (red > green)
    missing = [name for name, found in (("green leaf", leafy), ("yellow or red flower", yellow)) if not found.any()]
    if missing:
        raise ValueError(f"its picture has no {' and no '.join(missing)}")
    light = pixels[..., :3].astype(int).sum(2)
    high, wide = pixels.shape[:2]
    dark, green, pale = (_pick(pixels, leafy, share) for share in (0.4, 0.6, 1))
    # pixels of two greens over leaf and rim, with more of the darker one toward the edge
    ys, xs = np.ogrid[:high, :wide]
    far = np.hypot((xs + 0.5 - wide / 2) / TILE, (ys + 0.5 - high / 2) / TILE / -CAMERA[1])
    chance = np.random.default_rng(5).random((high, wide))
    leaf = np.where((chance < 0.08 + 1.6 * far**3)[..., None], green, pale)
    edge = np.where((chance < 0.35)[..., None], green, dark)
    petal = yellow & (light >= int(_pick(pixels, yellow, 0.7)[:3].astype(int).sum()))
    layers = [leaf, edge, nearest(pixels, petal, ~petal)]
    m, n, middle = Mesh(), 20, (wide / 2, high / 2)
    part = 0, 0, wide / TILE, 3 * high / TILE
    ys, xs = np.nonzero(yellow)
    floor, rim = (through(middle, (0, 0.05, 0), pixels, k * high) for k in (0, 1))
    shown = through((xs.mean() + 0.5, ys.mean() + 0.5), (0, 0.2, -0.06), pixels, 2 * high)
    face = faced(m, part)

    def oval(r, y, turn):
        x, y, z = ring(r, y, turn)
        return x, y, z * 0.86

    for i in range(n):
        a, b, light = TAU * i / n, TAU * (i + 1) / n, 0.93 if i % 2 else 1.05
        face((oval(0.6, 0.05, a), oval(0.6, 0.05, b), (0, 0.04, 0)), light, floor, (0, 1, 0))
        face((oval(0.6, 0.05, a), oval(0.6, 0.05, b), oval(0.7, 0.17, b), oval(0.7, 0.17, a)), light * 0.92, rim)
        outer = oval(0.74, 0.17, a), oval(0.74, 0.17, b), oval(0.68, -0.06, b), oval(0.68, -0.06, a)  # in the water
        face((oval(0.7, 0.17, a), oval(0.7, 0.17, b), *outer[1::-1]), 1.25, rim, (0, 1, 0))
        # lit as if it leaned back, or it would be dark all round
        out = np.array((math.cos((a + b) / 2), 0.35, math.sin((a + b) / 2)))
        m.add(outer, unit(out), AFLOAT, WHITE * 0.95, rim(outer), part)
    golden = np.array((1.12, 1.0, 0.72))  # a stronger yellow than the picture's, which is pale beside the leaf
    for count, far, tall, turn, tint in ((8, 0.3, 0.14, 0, 0.88), (6, 0.2, 0.24, 0.3, 1.0), (4, 0.09, 0.28, 0, 1.12)):
        petals(face, (0, 0.08, -0.06), (count, far, tall, turn, golden * tint), shown)
    corners, triangles = m.arrays()
    corners[:, :3] *= 0.93  # as wide as it's drawn
    return np.concatenate(layers), [(corners, triangles)]


def _pick(pixels, choice, share):
    """The colour of one of the pixels in `choice`, from the darkest (0) to the brightest (1)."""
    some = pixels[choice]
    return some[np.argsort(some[:, :3].astype(int).sum(1), kind="stable")[round(share * (len(some) - 1))]]


def snag(pixels):
    """What's left of a dead tree: a crooked trunk that spreads at its foot, with broken branches."""
    m = Mesh()

    def at(x, y, z=0.0):
        return (x - 8) / TILE, (27 - y) / TILE / CAMERA_UP, z

    trunk(m, [at(8, 28), at(8, 22), at(8.5, 16), at(8, 12)], [0.34, 0.23, 0.2, 0.16], [WHITE], 8)
    for line in (
        [(8, 14), (5.5, 10, 0.05), (5.5, 5, 0.1), (6.5, 1, 0.05)],
        [(8, 13), (10.5, 9, -0.08), (11.5, 5, -0.1), (14, 1, -0.05)],
        [(8, 17), (4, 14.5, 0.16), (0.5, 14.5, 0.22)],
        [(5.5, 9, 0.06), (3, 7, 0.12), (1.5, 2, 0.1)],
        [(8.5, 18), (12, 16, 0.14), (15.5, 16, 0.2)],
        [(8, 21), (4, 21, 0.14), (1.5, 19.5, 0.16)],
        [(9, 22), (12, 21, 0.08), (14, 23, 0.1)],
        [(10.5, 9, -0.08), (13, 9, 0.1), (14.5, 6, 0.14)],
    ):
        trunk(m, [at(*p) for p in line], np.linspace(0.13, 0.035, len(line)), [WHITE], 6)
    for a in (0.4, 1.6, 2.9, 4.1, 5.4):
        x, _, z = ring(0.52, 0, a)
        trunk(m, [(x * 0.3, 0.26, z * 0.3), (x, -0.03, z)], [0.15, 0.05], [WHITE], 5)
    v, i = m.arrays()
    picture, box = filled(without(pixels, 22, lambda r, g, b: g > r - 4))
    return picture, [(dress(v, box, picture, (0, 0.8, 0), 0.8), i)]


def dead(pixels):
    """A bare tree: a trunk with its roots, and boughs along the ones it's drawn with."""
    if pixels.shape[1] < 32:
        return snag(pixels)
    m = Mesh()

    def at(x, y, z=0.0):
        return (x - 21) / TILE, (43 - y) / TILE / CAMERA_UP + z * 0.6, z

    trunk(m, [at(20, 43), at(19, 36), at(18, 27), at(18, 21)], [0.36, 0.24, 0.24, 0.27], [WHITE], 9)
    for a, far in ((0.3, 0.75), (1.5, 0.62), (2.7, 0.8), (3.9, 0.6), (5.2, 0.66)):
        x, _, z = ring(far, 0, a)
        trunk(
            m,
            [(-0.08 + x * 0.2, 0.42, z * 0.2), (x * 0.6 - 0.05, 0.14, z * 0.6), (x, -0.03, z)],
            [0.17, 0.13, 0.05],
            [WHITE],
            6,
        )
    for line in (
        [(16, 23), (11, 17, 0.1), (7, 13, 0.2), (2, 10, 0.25)],
        [(10, 16, 0.12), (9, 9, 0), (11, 3, -0.15)],
        [(19, 22), (22, 14, -0.25), (22, 7, -0.4), (26, 1, -0.5)],
        [(21, 24), (27, 18, 0.15), (30, 10, 0.1), (34, 4, 0.0)],
        [(28, 17, 0.16), (34, 15, 0.35), (39, 12, 0.45)],
        [(18, 22), (17, 14, 0.35), (15, 8, 0.6)],
    ):
        k = len(line)
        trunk(m, [at(*p) for p in line], np.linspace(0.16 if k > 3 else 0.11, 0.035, k), [WHITE], 6)
    v, i = m.arrays()
    picture, box = filled(without(pixels, 34, unwooded))
    return picture, [(dress(v, box, picture, (0, 0.9, 0), 0.8), i)]


def below(make, row):
    """Without what's drawn above a row, as the grass or snow over a cave."""

    def more(pixels):
        a = pixels.copy()
        a[:row] = 0
        return make(a)

    return more


def cactus():
    m = Mesh()

    def at(x, y, z=0.0):
        return (x - 16) / TILE, (43 - y) / TILE / CAMERA_UP, z

    for line, thick in (
        ([at(16, 44), at(16, 30), at(16, 12), at(16, 6)], (0.27, 0.27, 0.25, 0.16)),
        (
            [at(14, 27), at(7, 25, 0.05), at(4, 20, 0.08), at(4, 9, 0.08), at(4, 6, 0.08)],
            (0.15, 0.16, 0.17, 0.16, 0.08),
        ),
        (
            [at(18, 25), at(25, 24, -0.05), at(28, 19, -0.08), at(28, 12, -0.08), at(28, 9, -0.08)],
            (0.15, 0.16, 0.17, 0.16, 0.08),
        ),
        ([at(15, 36), at(8, 35, 0.15), at(6, 31, 0.2), at(6, 28, 0.2)], (0.13, 0.15, 0.14, 0.07)),
        ([at(18, 34), at(23, 33, 0.18), at(25, 29, 0.22), at(25, 26, 0.22)], (0.13, 0.15, 0.14, 0.07)),
    ):
        trunk(m, line, thick, [WHITE], 9)
        ball(m, line[-1], thick[-1] * 1.15, grid=(4, 8))
    return m


def mushrooms(pixels):
    """
    Three mushrooms that wear their picture pixel by pixel. Its pale pixels would run together on the caps, so each cap
    has a copy of the reds with single pale pixels spread over it.
    """
    red, green, blue = np.moveaxis(pixels[..., :3].astype(int), 2, 0)
    there = pixels[..., 3] > 0
    picture, box = filled(pixels)
    m, caps, high = Mesh(), [], len(pixels)
    for x, z, tall, r in ((-0.17, 0.05, 0.3, 0.24), (0.2, -0.05, 0.42, 0.26), (0.02, 0.24, 0.2, 0.15)):
        trunk(m, [(x, 0, z), (x, tall, z)], [0.09, 0.07], [WHITE], 7)
        first = m.count
        ball(m, (x, tall, z), r, squash=0.8, grid=(5, 10), half=True)
        caps.append(slice(first, m.count))
        for i in range(10):
            m.tri(
                ((x, tall + 0.02, z), ring(r, tall, TAU * i / 10, x, z), ring(r, tall, TAU * (i + 1) / 10, x, z)),
                WHITE,
                out=(x, tall + 1, z),
            )
    v, i = m.arrays()
    worn = dress(v, box, picture, (0, 0.1, 0), 0.8)
    reds = there & (red > 1.5 * green) & (red > 1.5 * blue)
    rows = np.flatnonzero((reds & (red > 180)).any(1))  # the outline is a dark red, whatever the cap's colour
    pale = there & (blue >= red) & (green > 150)
    if len(rows):
        pale[rows[-1] + 1 :] = False
    if not pale.any() or not len(rows):
        return picture, [(worn, i)]
    dot, bare = pixels[pale][pixels[pale][:, :3].astype(int).sum(1).argmax()], nearest(pixels, reds, ~reds)
    middle = np.nonzero(reds)[0].mean() / TILE
    layers = [picture]
    for cap in caps:
        at = worn[cap, 3:5]
        down = (at[:, 1].min() + at[:, 1].max()) / 2
        if down > middle + 0.15:  # a low one would show the stems' part of the picture
            at[:, 1] += middle - down
        left, top = np.floor((at.min(0) + at.max(0)) / 2 * TILE).astype(int)
        layer = bare.copy()
        for x, y in ((-2, -1), (1, -2), (0, 1), (3, 0), (-3, 2), (-1, -3), (2, 3)):
            if 0 <= top + y < high and 0 <= left + x < layer.shape[1]:
                layer[top + y, left + x] = dot
        at[:, 1] += len(layers) * high / TILE
        worn[cap, 3:5], worn[cap, 13], worn[cap, 15] = at, len(layers) * high / TILE, (len(layers) + 1) * high / TILE
        layers.append(layer)
    return np.concatenate(layers), [(worn, i)]


def driftwood():
    """A bent branch that stands on both its ends."""
    m, sides = Mesh(), 10
    line = np.array([(-0.86, 0.06), (-0.7, 0.36), (-0.25, 0.54), (0.3, 0.46), (0.7, 0.28), (0.9, 0.05)])
    deep, thick = (0.14, 0.06, 0, 0, 0.05, 0.12), (0.12, 0.13, 0.14, 0.13, 0.12, 0.1)
    middles, rings = [np.array((x, y, z)) for (x, y), z in zip(line, deep, strict=True)], []
    for middle, (along, up), r in zip(middles, np.gradient(line, axis=0), thick, strict=True):
        # square to the branch: the level rings of `trunk` would leave it flat where it lies level
        across = unit(np.array((-up, along, 0)))
        turns = np.linspace(0, TAU, sides, endpoint=False)
        rings.append([middle + r * (across * math.cos(a) + np.array((0, 0, math.sin(a)))) for a in turns])
    for i in range(sides):
        j = (i + 1) % sides
        for k in range(len(rings) - 1):
            left, right, inside = rings[k], rings[k + 1], (middles[k] + middles[k + 1]) / 2
            m.tri((left[i], left[j], right[j]), WHITE, out=inside)
            m.tri((left[i], right[j], right[i]), WHITE, out=inside)
        for end, beside in ((0, 1), (-1, -2)):
            m.tri((middles[end], rings[end][i], rings[end][j]), WHITE, out=middles[beside])
    trunk(m, [(-0.2, 0.52, 0), (-0.02, 0.74, -0.08)], [0.07, 0.035], [WHITE], 6)
    return m


def starfish():
    """Five arms, each with a ridge that runs down from the middle."""
    m, top = Mesh(), np.array((0, 0.17, 0))
    for i in range(5):
        a = TAU * (i / 5 - 0.25)
        tip = np.array(ring(0.62, 0.02, a))
        for side in (-1, 1):
            m.tri((top, np.array(ring(0.23, 0.02, a + side * TAU / 10)), tip), WHITE, up=True)
    return m


def scallop():
    """A shell that lies on its open side: a ribbed fan that widens to the front, with two ears at its hinge."""
    m, across = Mesh(), 14
    rows = (
        (-0.34, 0.24, 0.15),
        (-0.2, 0.28, 0.23),
        (-0.04, 0.39, 0.29),
        (0.12, 0.47, 0.29),
        (0.26, 0.47, 0.22),
        (0.36, 0.41, 0.11),
        (0.4, 0.36, 0.0),
    )
    fan = []
    for z, half, high in rows:
        turns = [math.pi * i / across for i in range(across + 1)]
        # every other point lies lower, which makes the ribs, but not at the hinge, where the ears close the shell
        fan.append(
            [
                (
                    -half * math.cos(a),
                    high * math.sin(a) * (0.72 if i % 2 and z > -0.3 else 1),
                    z + 0.1 * math.sin(a) * (z > 0),
                )
                for i, a in enumerate(turns)
            ]
        )
    for near, far in zip(fan, fan[1:], strict=False):
        for i in range(across):
            m.tri((near[i], near[i + 1], far[i + 1]), WHITE, up=True)
            m.tri((near[i], far[i + 1], far[i]), WHITE, up=True)
    top, back = (0, 0.15, -0.32), (0, 0.1, -0.52)
    for side in (-1, 1):
        neck, tip, end = (side * 0.23, 0.08, -0.3), (side * 0.43, 0.02, -0.38), (side * 0.36, 0.02, -0.5)
        for corners in ((top, neck, tip), (top, tip, end), (top, end, back)):
            m.tri(corners, WHITE, up=True)
    for corners in m.corners:
        corners[:, 2] *= 1.1
    return m


def not_sand(red, green, blue):
    """The colours of a shell or a starfish, with the ink it's drawn in."""
    return (blue > red + 10) | (green > red + 10) | (red > green + 20)


def washed(make, hue):
    """
    Something on a beach, without the sand and the shadow drawn round it. `hue` picks its pixels by their colour. A
    picture in quite other colours is worn whole.
    """

    def more(pixels):
        there = hue(*np.moveaxis(pixels[..., :3].astype(int), 2, 0)) & (pixels[..., 3] > 0)
        a = pixels.copy()
        if there.any():
            a[~there] = 0
        return make(a)

    return more


def unfoamed(make):
    """A rock in the sea without the foam that's drawn round it: the renderer has its own."""

    def more(pixels):
        a = pixels.copy()
        red, _, blue = np.moveaxis(pixels[..., :3].astype(int), 2, 0)
        a[(pixels[..., :3].astype(int).sum(2) > 520) & (blue > red + 15)] = 0
        return make(a)

    return more


def makers(models):
    """What each wild thing is made of, by its name in the scene's notes."""
    grass = as_papermon(models, GRASS)

    def dome():
        crown = ragged(
            [
                (0, 3.35, 0, 0.92, 0.82),
                *around(6, 0.62, 2.85, 0.78, 0.85),
                *around(9, 0.86, 2.2, 0.68, 0.82, 0.3),
                (0, 2.3, 0, 1.0, 0.7),
            ],
            0.13,
            4,
            plain=True,
        )
        return leafed(shallower(crown, 0.72), np.random.default_rng(0))

    def propped():
        """A trunk of roots, and two limbs that reach up round the front of the crown."""
        m = roots(11, 0.5, 1.06, 1.75, 0.17)
        for side in (-1, 1):
            trunk(
                m,
                [
                    (side * 0.45, 1.2, 0.35),
                    (side * 0.8, 1.65, 0.75),
                    (side * 1.12, 2.1, 0.85),
                    (side * 1.14, 2.14, 0.84),
                ],
                [0.2, 0.17, 0.1, 0.01],
                [WHITE],
                7,
            )
        return m

    def table():
        """Two thin shelves, the lower one nearer the camera. They're shallow, or from above they'd look like a ball."""
        shelves = ragged(
            [
                (0, 2.7, -0.25, 1.15, 0.2),
                *[(x, 2.66, z - 0.15, 0.66, 0.24) for x, _, z, *_ in around(9, 0.84, 0, 0)],
                *[(x, 2.26, z + 0.35, 0.54, 0.24) for x, _, z, *_ in around(8, 0.78, 0, 0, turn=0.2)],
                (0, 2.28, 0.35, 0.8, 0.18),
            ],
            0.1,
            5,
            plain=True,
        )
        return leafed(shallower(shelves, 0.56), np.random.default_rng(0), 0.2, 0.04)

    def forked():
        """A short trunk with four limbs that reach out under the crown."""
        m = roots(6, 0.2, 0.42, 1.2, 0.09)
        for x, z in ((-0.95, 0.3), (0.95, 0.3), (-0.45, -0.3), (0.45, 0.35)):
            trunk(m, [(x * 0.08, 0.95, z * 0.08), (x * 0.5, 1.5, z * 0.6), (x, 2.2, z)], [0.18, 0.13, 0.08], [WHITE], 7)
        return m

    def full():
        return ragged(
            [
                (0.05, 2.85, -0.05, 0.86, 0.86),
                *around(5, 0.62, 2.3, 0.74, 0.86, 0.5),
                *around(7, 0.78, 1.6, 0.66, 0.84, 0.2),
                (0, 1.7, 0, 0.9, 0.7),
            ],
            0.2,
            4,
        )

    def globe():
        return ragged([(0, 1.85, 0, 1.12, 1.02), *around(7, 0.62, 1.45, 0.68, 0.86), (0, 2.6, 0, 0.55, 0.8)], 0.13, 4)

    def great():
        parts = [
            (0, 4.75, 0, 1.0, 0.85),
            *around(7, 0.95, 4.05, 1.0, 0.85),
            *around(9, 1.35, 3.05, 0.92, 0.82, 0.3),
            *around(9, 1.3, 2.2, 0.78, 0.78),
            (0, 2.9, 0, 1.6, 0.8),
        ]
        return ragged(parts, 0.17, 5)

    rooted = tree(dome, propped, (64, 43, 43, 60), 2.3, limbs=True)
    laden = tree(
        great, lambda: roots(10, 0.72, 1.42, 1.9, 0.24), (80, 63, 62, 79), 3.0, foot_hue=lambda r, g, b: g > r + 4
    )
    flat = tree(table, forked, (64, 42, 42, 53), 1.9, around(8, 0.95, 0.1, 0.34, 0.75), tint=(1.0, 1.04, 0.92))
    leafy = tree(full, lambda: roots(6, 0.26, 0.6, 1.3, 0.14), (64, 54, 53, 62), 1.9)
    pink = tree(globe, lambda: roots(6, 0.24, 0.52, 1.0, 0.13), (48, 38, 37, 44), 1.5)

    def cone():
        parts = [(0, 3.75, 0, 0.62, 0.95), *around(6, 0.42, 3.15, 0.6, 0.85), *around(8, 0.68, 2.45, 0.6, 0.8, 0.3)]
        return ragged([*parts, *around(9, 0.9, 1.72, 0.58, 0.8), (0, 2.2, 0, 0.95, 0.9)], 0.14, 5, plain=True)

    def globe_low():
        return ragged([(0, 1.9, 0, 1.1, 1.0), *around(7, 0.62, 1.4, 0.66, 0.84), (0, 2.6, 0, 0.6, 0.85)], 0.13, 4)

    def low():
        return ragged([(0, 0.26, 0, 0.7, 0.95), *around(7, 0.37, 0.24, 0.43, 0.9), (0, 0.62, 0, 0.4, 0.8)], 0.13, 3)

    def reddish(r, g, b):
        return r > g

    def conical(tint):
        return tree(cone, lambda: roots(7, 0.24, 0.62, 1.35, 0.14), (64, 49, 48, 59), 2.2, tint=tint)

    red = tree(globe_low, lambda: roots(6, 0.24, 0.52, 1.0, 0.13), (48, 37, 36, 44), 1.5)
    sea_rock = heaped(
        [
            (0, 0, 0, 0.72, 1),
            (0.05, 0.4, -0.08, 0.5, 1.05),
            (-0.36, 0, 0.18, 0.48, 1),
            (0.38, 0, 0.14, 0.46, 1),
            (0.02, 0.78, -0.12, 0.26, 1.1),
        ],
        0.13,
    )
    grey = heaped(
        [(0, 0.05, 0, 0.78, 1), (0.02, 0.5, -0.1, 0.5, 1), (-0.4, 0, 0.2, 0.46, 1), (0.42, 0, 0.18, 0.44, 1)], 0.14
    )
    small = heaped(
        [
            (0, 0, 0, 0.74, 0.9),
            (0.02, 0.42, -0.02, 0.52, 1),
            (-0.03, 0.8, -0.05, 0.33, 1.15),
            (-0.02, 1.08, -0.06, 0.17, 1.2),
        ],
        0.12,
    )
    round_rock = heaped(
        [(0, 0.05, 0, 0.92, 1.1), (-0.38, 0, 0.28, 0.6, 1), (0.42, 0, 0.22, 0.6, 1.05), (0.03, 0.75, -0.1, 0.45, 0.9)],
        0.13,
    )
    heap = heaped(
        [
            (0.05, 0.2, -0.15, 1.0, 1.05),
            (-0.6, 0, 0.18, 0.66, 1.1),
            (0.66, 0, 0.16, 0.68, 1.15),
            (0.1, 0, 0.5, 0.62, 0.8),
            (-0.95, 0, 0.72, 0.3, 0.9),
            (0.32, 0, 1.02, 0.23, 0.9),
        ],
        0.13,
    )
    shell = washed(solid([scallop], (0, -0.4, 0), soft=0.9), not_sand)
    return {
        "Giant rooted tree": rooted,
        "Tree standing in water": foam(rooted, 1.0),
        "Great tree with yellow fruit": hang(
            laden, lambda r, g, b: (r > 150) & (r > b + 90), fruit(rgb(236, 206, 34), 0.24), -0.12
        ),
        "Flat-topped tree": flat,
        "Leafy tree": leafy,
        "Tree with pink flowers": mottled(
            hang(
                pink,
                lambda r, g, b: (r > g + 20) & (b > g) & (r > 150),
                blossom(rgb(255, 150, 196) * (1.3, 1.12, 1.05), rgb(255, 236, 130) * 1.15, 0.19),
                0.0,
            )
        ),
        "Tall palm": palm(tall_palm(3.1, 1.6), (64, 30, 38, 59), 3.1),
        "Beach palm": palm(tall_palm(3.1, 1.6, 0.35), (64, 30, 38, 59), 3.1),
        "Bright palm": palm(tall_palm(1.9, 1.62, 0.0, 12, 0.36, 0.24), (48, 27, 35, 46), 1.9),
        "Fern": rosette(8, 0.62, 1.55, 0.14),
        "Forest fern": rosette(8, 0.58, 1.75, 0.14),
        "Tall fern": taller(grass, 1.65),
        "Tall grass": grass,
        "Blades of grass": cards,
        **{f"{colour} flowers": bed for colour in ("White", "Pink", "Red", "Yellow", "Purple")},
        "Water lilies": afloat,
        "Lily pad with a flower": lily,
        "Brown boulder": warmed(solid([heap], (0, 0, 0)), EARTHY),
        "Pointed rock": warmed(solid([small], (0, 0, 0)), RUDDY),
        "Rounded rock": warmed(solid([round_rock], (0, 0, 0)), EARTHY),
        "Autumn tree": conical((1.2, 1.0, 0.8)),
        "Snowy tree": conical((0.9, 0.94, 1)),
        "Tree with red fruit": mottled(hang(red, lambda r, g, b: r > g + 60, fruit(rgb(226, 48, 44), 0.15), -0.1)),
        "Hibiscus": mottled(hang(bush(low, reddish), reddish, pictured(0.85, (1.25, 1, 1)), 0, 20, drawn=True)),
        "Cactus": solid([cactus], (0, 0.9, 0), (0, 44), 0.7),
        "Red mushrooms": warmed(mushrooms, (1.36, 1.1, 1.0)),
        "Driftwood": washed(solid([driftwood], (0, 0, 0), soft=0.8), lambda r, g, b: (r > g + 6) & (g < b + 12)),
        "Green shell": shell,
        "Red shell": warmed(shell, ROSY),
        "Starfish": washed(solid([starfish], (0, -0.5, 0), soft=0.9), not_sand),
        "Brown rock in the sea": unfoamed(foam(warmed(solid([sea_rock], (0, 0, 0)), RUDDY), 0.8)),
        "Grey rock in the sea": unfoamed(foam(solid([sea_rock], (0, 0, 0)), 0.8)),
        "Grey boulder": solid([grey], (0, 0, 0)),
        "Dead tree": dead,
        "Dark dead tree": dead,
        "Cave mouth": bigger(cave(DARK), 1.12),
        "Cave mouth in a cliff": below(bigger(cave(DARK), 1.12), 7),
    }


# Half the width of each thing's soft shadow, or half its width and half its depth
FEET = {
    "Hibiscus": 1.05,
    "Giant rooted tree": 1.5,
    "Great tree with yellow fruit": 2.2,
    "Flat-topped tree": 1.4,
    "Leafy tree": 1.35,
    "Tree with pink flowers": 1.2,
    "Tall palm": 1.0,
    "Beach palm": 1.0,
    "Bright palm": 1.1,
    "Brown boulder": 1.35,
    "Pointed rock": 0.95,
    "Rounded rock": 1.2,
    "Dead tree": 0.9,
    "Dark dead tree": 0.9,
    "Autumn tree": 1.25,
    "Snowy tree": 1.25,
    "Tree with red fruit": 1.2,
    "Cactus": 0.6,
    "Red mushrooms": 0.45,
    "Driftwood": (0.95, 0.4),
    "Green shell": 0.35,
    "Starfish": 0.45,
    "Red shell": 0.35,
    "Grey boulder": 0.95,
    "Fern": 0.5,
    "Forest fern": 0.5,
    "Tall fern": 0.55,
}
FAINT = {f"{colour} flowers" for colour in ("White", "Pink", "Red", "Yellow", "Purple")}
FAINT |= {
    "Brown rock in the sea",
    "Grey rock in the sea",
    "Water lilies",
    "Lily pad with a flower",
    "Tree standing in water",
}
# How far each thing's middle is from the front edge of its picture
BACK = {
    "Hibiscus": 0.95,
    "Giant rooted tree": 0.8,
    "Tree standing in water": 0.8,
    "Great tree with yellow fruit": 1.15,
    "Flat-topped tree": 0.75,
    "Leafy tree": 0.7,
    "Tree with pink flowers": 0.7,
    "Autumn tree": 0.75,
    "Snowy tree": 0.75,
    "Tree with red fruit": 0.7,
    "Cactus": 0.6,
    "Driftwood": 0.4,
    "Brown rock in the sea": 0.75,
    "Grey rock in the sea": 0.75,
    "Grey boulder": 0.75,
    "Tall palm": 0.7,
    "Beach palm": 0.7,
    "Brown boulder": 1.0,
    "Pointed rock": 0.8,
    "Rounded rock": 0.85,
    "Water lilies": 1.0,
    "Lily pad with a flower": 1.25,
    **{f"{colour} flowers": 1.0 for colour in ("White", "Pink", "Red", "Yellow", "Purple")},
}

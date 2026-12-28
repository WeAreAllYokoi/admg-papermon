# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""The files the mod reads: a map as named blocks of numbers, and Papermon's own shapes in the same form."""

import functools
import hashlib
import json
import pathlib
import struct
import zlib

import numpy as np

from mesh import DEEP
from scene import NAME
from sheet import SIZE

SHARP = 12  # soft shadows are drawn this many points to a square
EVERYWHERE = -1e6, 1e6, -1e6, 1e6, -1e6, 1e6
FEET = 0.5, 0.014, 0.55  # where the mod sets a thing down in its square
LARGEST = 510  # pixels that a moving thing's picture can have each way
VIEW = 0.751033704  # the slope of Papermon's camera


def read(path):
    data, blocks, at = zlib.decompress(pathlib.Path(path).read_bytes()), {}, 0
    while at < len(data):
        (size,) = struct.unpack_from("<I", data, at + 4)
        blocks[data[at : at + 4].decode()] = data[at + 8 : at + 8 + size]
        at += 8 + size
    return blocks


def save(path, blocks):
    path.write_bytes(zlib.compress(b"".join(k.encode() + struct.pack("<I", len(b)) + b for k, b in blocks.items())))


class Models:
    """The shapes that Papermon's setup made from an author's own game, in the `models` folder of its files."""

    def __init__(self, folder):
        self.folder = pathlib.Path(folder)

    @functools.cached_property
    def all(self):
        blocks = [read(path) for path in sorted(self.folder.glob("*.model"))]
        return [(np.frombuffer(b["VERT"], "f4").reshape(-1, 16), np.frombuffer(b["INDX"], "u4")) for b in blocks]

    def read(self, count, *box):
        """
        Corners and triangles of the shape with this many corners in this box: least x, y and z, then most. The files'
        own names can't be used, because the last digits of a shape's numbers, and so its name, differ between two
        setups.
        """
        for corners, triangles in self.all:
            p = corners[:, :3]
            if len(p) == count and np.abs(np.concatenate([p.min(0), p.max(0)]) - box).max() < 0.002:
                return corners.copy(), triangles.copy()
        raise FileNotFoundError(f"{self.folder} doesn't have Papermon's shape with {count} corners in the box {box}.")


def write(folder, name, ground, things, area, marks):
    """
    Writes `<name>.field` and the shapes it uses. `area` is the map itself inside the ground's box: left, top, width,
    height.
    """
    folder = pathlib.Path(folder)
    (folder / "models").mkdir(parents=True, exist_ok=True)
    left, top, wide, deep = area
    x0, z0 = ground.box[0] - left, ground.box[1] - top
    w, h = ground.box[2] - ground.box[0], ground.box[3] - ground.box[1]
    corners, triangles = ground.mesh.arrays()
    corners[:, 0] -= left
    corners[:, 2] -= top
    uses, places = [], []
    for key, spots in things.placed.items():
        uses.append(dict(_model(folder, things.shapes[key]), count=len(spots)))
        places += [(x - left, y, z - top, *rest) for x, y, z, *rest in spots]
    reach, low, raised = _shadows(ground, things.shadows)
    heights = np.array(ground.heights, "f4").reshape(-1, 34)
    heights[:, :2] -= left, top
    water = dict(x=x0, z=z0, X=x0 + w - 1, Z=z0 + h - 1, low=0, high=0)
    meta = dict(map=name, x0=x0, z0=z0, x1=x0 + w - 1, z1=z0 + h - 1, originX=0, originZ=0, width=wide, height=deep)
    cave = bool(ground.scene.marks["cave"])
    lights = _lights(ground) if cave else np.zeros((0, 8), "f4")
    meta |= dict(
        mapType=4 if cave else 3,
        outdoor=not cave,
        cave=cave,
        lit=cave,
        shade=ground.scene.marks["shade"],
        things=ground.scene.marks["moving"],
        climb=True,
        contactHeight=reach,
        datum=0,
        streetDepth=0,
        viewDepth=VIEW,
    )
    meta |= dict(textureWidth=int(SIZE[0]), textureHeight=int(SIZE[1]), pictures=[[0, 0, *SIZE.tolist()]])
    meta |= dict(models=uses, pairs=[], water=water)
    blocks = {
        "META": json.dumps(meta).encode(),
        "VERT": corners,
        "INDX": triangles,
        "RUNS": struct.pack("<9f", 0, len(triangles), 0, *EVERYWHERE),
        "INST": np.array(places, "f4"),
        "PICS": ground.sheet.image,
        "CONT": low,
        "RAIS": raised,
        "GLOW": lights,
        "SHOR": _shore(ground),
        "CELL": marks,
        "HIGH": heights,
    }
    path = folder / f"{name}.field"
    save(path, {k: b if isinstance(b, bytes) else b.tobytes() for k, b in blocks.items()})
    return path


def write_moving(folder, name, mesh, picture):
    """
    Writes `things/<name>.object`, a solid thing that its mod moves about a map. The mesh stands where it is when the
    mod says 0, 0: x and z from the top left corner of that square, y from the ground. `picture` is what it wears, as
    rows of RGBA pixels, and the places in it that the mesh's corners name are pixels too.
    """
    picture = np.asarray(picture, "u1")
    height, width = picture.shape[:2]
    if picture.shape != (height, width, 4) or not (0 < height <= LARGEST and 0 < width <= LARGEST):
        raise ValueError(f"The picture of {name} must be RGBA and at most {LARGEST} pixels wide and high.")
    if not NAME.fullmatch(name):
        raise ValueError(f"The name {name} can only have letters, digits, dots, hyphens and underscores.")
    folder = pathlib.Path(folder) / "things"
    folder.mkdir(parents=True, exist_ok=True)
    corners, triangles = mesh.arrays()
    corners = corners.astype("f4")
    corners[:, :3] -= FEET
    about = dict(key=name, width=width, height=height, shadow=0, ship=False)
    path = folder / f"{name}.object"
    blocks = {
        "META": json.dumps(about).encode(),
        "VERT": corners.tobytes(),
        "INDX": triangles.astype("u4").tobytes(),
        "ARTS": picture.tobytes(),
    }
    save(path, blocks)
    return path


def _model(folder, mesh):
    """Keeps a shape under a name made from what's in it, so maps that use the same one share it."""
    corners, triangles = mesh.arrays()
    name = hashlib.md5(corners.tobytes() + triangles.tobytes(), usedforsecurity=False).hexdigest()
    save(folder / "models" / f"{name}.model", {"VERT": corners.tobytes(), "INDX": triangles.tobytes()})
    p = corners[:, :3]
    return dict(name=name, bounds=[*p.min(0).tolist(), *p.max(0).tolist()])


def _shadows(ground, shadows):
    """
    Soft shadows on the lowest ground and on raised ground, as the mod stamps them, and the height they're measured by.
    """
    low, raised = [], []
    for x, z, size, dark in shadows:
        y = ground.terrain.at(x, z)
        size = size if isinstance(size, tuple) else (size, size)
        (low if y <= 0.024 else raised).append((y if y > 0.024 else 0, dark, x, z, *size))
    reach = max([2.0, *(q[0] for q in raised)])

    def stamps(rows):
        a = np.array(rows, "f4").reshape(-1, 6)
        place = (a[:, 2:4] - ground.box[:2]) * SHARP
        return np.column_stack([np.zeros((len(a), 2)), a[:, 0] / reach, a[:, 1], place, a[:, 4:6] / 2]).astype("f4")

    return reach, stamps(low), stamps(raised)


def _lights(ground):
    """
    What lights a cave: the day outside at each way out, its lamps, still water a little, and lava a lot. Colour, 1, the
    place on a map six points to a square, and the size: a light of size 1 reaches four squares.
    """
    left, top = ground.box[:2]
    rows = [(0.47, 0.35, 0.16, 1, x, y, 1.1, 0.8) for x, y in ground.scene.marks["ways_out"]]
    rows += [(*colour, 1, x, y, wide / 4, deep / 4) for x, y, wide, deep, *colour in ground.scene.marks["lamps"]]
    lava, water, ice = (0.62, 0.21, 0.03), (0.02, 0.07, 0.13), (0.05, 0.1, 0.14)
    for kind, colour in (("lava", lava), ("water", water), ("high water", water), ("ice", ice)):
        todo = {(x, y) for x, y in ground.look if ground.scene.ground[y][x] == kind}
        while todo:
            new, pool = [todo.pop()], []
            while new:
                x, y = new.pop()
                pool.append((x, y))
                near = {(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)} & todo
                todo -= near
                new += near
            (x0, y0), (x1, y1) = np.min(pool, 0), np.max(pool, 0) + 1
            rows.append((*colour, 1, (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 8 + 0.9, (y1 - y0) / 8 + 0.8))
    lights = np.array(rows, "f4").reshape(-1, 8)
    lights[:, 4:6] = (lights[:, 4:6] - (left, top)) * 6
    return lights


def _shore(ground):
    """How far each square of water is from land, up to five squares."""
    left, top, right, bottom = ground.box
    wet = np.ones((bottom - top, right - left), bool)
    for x, y in ground.look:
        wet[y - top, x - left] = ground.terrain.wet[y, x] or ground.terrain.high[y, x]
    h, w = wet.shape
    deep = np.zeros((h, w), bool)
    for (x, y), (kind, *_) in ground.look.items():
        deep[y - top, x - left] = kind == DEEP
    shore = np.zeros((h, w, 4), "u1")
    shore[..., 0], shore[..., 3] = _inside(wet) / 5 * 255, _inside(deep) / 5 * 255
    for fall in ground.scene.marks["falls"]:  # the renderer turns the edge of the pool above a fall into its lip
        if fall["what"] == "water":
            x, y = fall["x"] - left, fall["y"] + 1 - top
            shore[max(y, 0) : max(y + fall["h"] - 2, 0), max(x, 0) : max(x + fall["w"], 0), 1] = 255
    return shore


def _inside(area):
    """How far each square of an area is from its edge, up to five squares."""
    h, w = area.shape
    far = np.where(area, 5.0, 0.0)
    for _ in range(6):
        p = np.pad(far, 1, constant_values=5)
        for a, b in ((0, 1), (2, 1), (1, 0), (1, 2), (0, 0), (0, 2), (2, 0), (2, 2)):
            step = 1 if 1 in (a, b) else 1.414
            far = np.minimum(far, np.where(area, p[a : a + h, b : b + w] + step, 0))
    return far

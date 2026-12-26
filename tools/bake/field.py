# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""The files the mod reads: a map as named blocks of numbers, and Papermon's own shapes in the same form."""

import functools
import hashlib
import json
import pathlib
import struct
import zlib

import numpy as np

from sheet import SIZE

SHARP = 12  # soft shadows are drawn this many points to a square
EVERYWHERE = -1e6, 1e6, -1e6, 1e6, -1e6, 1e6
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
    meta = dict(
        map=name, x0=x0, z0=z0, x1=x0 + w - 1, z1=z0 + h - 1, originX=0, originZ=0, width=wide, height=deep, mapType=3
    )
    meta |= dict(outdoor=True, climb=True, contactHeight=reach, datum=0, streetDepth=0, viewDepth=VIEW)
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
        "SHOR": _shore(ground),
        "CELL": marks,
        "HIGH": heights,
    }
    path = folder / f"{name}.field"
    save(path, {k: b if isinstance(b, bytes) else b.tobytes() for k, b in blocks.items()})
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


def _shore(ground):
    """How far each square of water is from land, up to five squares."""
    left, top, right, bottom = ground.box
    wet = np.ones((bottom - top, right - left), bool)
    for x, y in ground.look:
        wet[y - top, x - left] = ground.terrain.wet[y, x]
    h, w = wet.shape
    far = np.where(wet, 5.0, 0.0)
    for _ in range(6):
        p = np.pad(far, 1, constant_values=5)
        for a, b in ((0, 1), (2, 1), (1, 0), (1, 2), (0, 0), (0, 2), (2, 0), (2, 2)):
            step = 1 if 1 in (a, b) else 1.414
            far = np.minimum(far, np.where(wet, p[a : a + h, b : b + w] + step, 0))
    shore = np.zeros((h, w, 4), "u1")
    shore[..., 0] = far / 5 * 255
    return shore

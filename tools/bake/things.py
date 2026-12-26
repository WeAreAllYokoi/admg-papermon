# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""Puts a scene's things on its ground."""

import collections
import itertools

import numpy as np

import wild
from buildings import BUILDINGS, PAINTED, House, sign, wear, whole
from mesh import SOLID, Made
from plants import bare, makers
from sheet import TILE

SAME = {"Grey rock": "Rock"}  # one shape in two colours
FEET = {  # half the width of a thing's soft shadow, or half its width and half its depth
    "Planter with a bush": (1.2, 0.75),
    "Long planter": (1.7, 0.75),
    "Wide planter": (1.8, 0.85),
    "Bush with pink flowers": 0.7,
    "Flowers in a pot": 0.55,
    "Jungle tree": 1.3,
    "Boulder": 1.1,
    "Hibiscus": 1.05,
    "Tall grass": 0.6,
    "Bench": 1.0,
    "Deck chair": (0.75, 1.4),
    "Log": (1.7, 0.7),
    "Tree stump": 1.5,
}
FAINT = {"Sprouts", "Blades of grass", "Small flowers", "Meadow flowers"}  # too thin for a shadow
STILL = {
    "Fence",
    "Bench",
    "Deck chair",
    "Log",
    "Tree stump",
    "Planter with a bush",
    "Long planter",
    "Wide planter",
    "Cave mouth",
    "Blue cave mouth",
    "Cave mouth in a cliff",
}  # always one size and one way round
BACK = {
    "Hibiscus": 0.85,
    "Big-leaf plant": 0.85,
    "Boulder": 0.9,
    "Rock": 0.5,
    "Rock in the sea": 0.5,
    "White rock in the sea": 1,
}

FEET |= wild.FEET
BACK |= wild.BACK
FAINT |= wild.FAINT

HIDES = 4  # squares: a cliff about this high covers a player further north of it than a mark of 8 reaches


class Things:
    """
    `placed` has every shape with the places it stands, `shadows` the soft shadows on the ground: x, z, half the width
    (or half the width and half the depth), and how dark it is. Buildings go into the ground's own mesh, as the renderer
    gives repeated shapes no picture for each wall.
    """

    def __init__(self, ground, models):
        self.ground, self.scene, self.terrain, self.sheet = ground, ground.scene, ground.terrain, ground.sheet
        self.make, self.worn, self.houses = makers(models) | wild.makers(models), {}, {}
        self.placed, self.shadows, unknown = collections.defaultdict(list), [], set()
        self.shapes = {}
        for thing in self.scene.things:
            if not self._built(thing):
                continue
            file, name = self.scene.file_of(thing), self._name(thing)
            if file in BUILDINGS:
                self._stand_building(thing, file)
            elif thing["kind"] == "flat":
                self._lay(thing)
            elif thing["kind"] == "sign":
                self._stand_sign(thing)
            elif name in self.make:
                self._stand(thing, name)
            else:
                unknown.add((thing["name"], file))
        if unknown:
            raise ValueError(f"No shape for: {sorted(unknown)}")

    def _built(self, o):
        left, top, right, bottom = self.ground.box
        return o["x"] + o["w"] > left and o["x"] < right and o["y"] + o["h"] > top and o["y"] < bottom

    def _name(self, o):
        if o["kind"] == "cave mouth":
            if self.scene.file_of(o) == "mound.png":
                return "Blue cave mouth"
            return "Cave mouth in a cliff" if o["h"] == 2 and o["w"] == 3 else "Cave mouth"
        return SAME.get(o["name"], o["name"])

    def _in_sea(self, x, z):
        return bool(self.terrain.wet[min(int(z), self.terrain.deep - 1), min(int(x), self.terrain.wide - 1)])

    def _picture(self, o):
        """A thing's picture. Half-clear pixels are a shadow or a sheen in the art: solid here."""
        a = self.scene.picture(o).copy()
        a[..., 3] = np.where(a[..., 3] > 0, 255, 0)
        return a

    def _merge(self, mesh, at):
        corners, triangles = mesh.arrays()
        corners = corners.copy()
        corners[:, :3] += np.array(at, "f4")
        self.ground.mesh.join(corners, triangles)

    def _stand_building(self, o, file):
        middle, front = o["x"] + o["w"] / 2, o["y"] + o["h"]
        if file not in self.houses:
            picture = self._picture(o)
            house = House(self.sheet.add(picture))
            BUILDINGS[file](house)
            if file not in PAINTED:
                filled = whole(picture)
                house = wear(house, picture, filled, self.sheet.add(filled))
            self.houses[file] = house
        foot = 0
        if o["kind"] == "building":
            # it stands where its picture's foot is: some pictures stop short of their bottom square
            solid = np.nonzero((self.scene.picture(o)[..., 3] == 255).any(1))[0]
            foot = (solid.max() + 1) / TILE - o["h"]
            self.shadows.append((middle, front - 1.0, (o["w"] / 2 + 1.4, 1.7), 0.7))
        elif o["kind"] == "lamp":
            self.shadows.append((middle, front - 0.55, 0.75, 0.75))
        else:
            self.shadows.append((middle, front - 0.5 * min(o["h"], 2), (o["w"] * 0.7, min(o["h"], 2) * 0.55), 0.7))
        out = 0 if o["kind"] == "lamp" else -0.04
        self._merge(self.houses[file], (o["x"], self.terrain.at(middle, front - 0.5), front + out + foot))

    def _lay(self, o):
        """Flat on the ground, as its own picture."""
        house = House(self.sheet.add(self._picture(o)))
        w, h = o["w"], o["h"]
        y = self.terrain.at(o["x"] + w / 2, o["y"] + h / 2 + 0.1) + 0.03
        house.picture([(0, y, 0), (w, y, 0), (w, y, h), (0, y, h)], (0, 0, w * TILE, h * TILE), SOLID, True)
        self._merge(house, (o["x"], 0, o["y"]))

    def _stand_sign(self, o):
        middle, front = o["x"] + o["w"] / 2, o["y"] + o["h"]
        house = House(self.sheet.add(self._picture(o)))
        sign(house)
        self._merge(house, (o["x"], self.terrain.at(middle, front - 0.4), front - 0.04))
        self.shadows.append((middle, front - 0.4, 0.8, 0.6))

    def _stand(self, o, name):
        x, front = o["x"] + o["w"] / 2, o["y"] + o["h"]
        chance = 0 if name in STILL else some(o["x"], front)
        wet = self._in_sea(x, front - 1)
        z, reach = front - BACK.get(name, 0.55), 0
        if o["kind"] == "cave mouth":
            z, reach = front + (0.12 if (int(x), front - 1) in self.terrain.cliffs else -0.75), 0.6
        shape = f"{name} in the sea" if wet and name in ("Rock", "Boulder") else name
        forms, at = self._wear(o, shape)
        key = forms[min(int(chance * len(forms)), len(forms) - 1)]
        size = 1 if name in STILL else 0.94 + 0.14 * chance
        y = 0 if self._in_sea(x, z) else self.terrain.at(x, z + reach)
        shade = 0.95 + 0.1 * some(front, o["x"])
        self.placed[key].append((x, y, z, shade, -size if chance > 0.5 else size, size, size, *at))
        if name not in FAINT:
            self.shadows.append((x, z, FEET.get(name, 0.75), 0.75))

    def _wear(self, o, name):
        """The shapes that wear a thing's picture, by key, and where on the sheet the picture is, in squares."""
        picture = bare(self.scene.picture(o))
        look = name, picture.shape, picture.tobytes()
        if look not in self.worn:
            try:
                worn, made = self.make[name](picture)
            except ValueError as problem:
                raise ValueError(f"{o['name']} at {o['x']}, {o['y']} can't be shaped: {problem}") from problem
            keys = []
            for shape in made:
                keys.append(len(self.shapes))
                self.shapes[keys[-1]] = Made(*shape)
            x, y = self.sheet.add(worn)
            self.worn[look] = keys, (x / TILE, y / TILE)
        return self.worn[look]


def some(x, z):
    """A number from 0 to 1 that looks random and is always the same for one place."""
    return ((x * 73856093 ^ z * 19349663) >> 3) % 1000 / 1000


def in_front(ground):
    """
    What can hide a player who stands north of it. A square marked 8 does so from near by, as trees, things and most
    cliffs do. One marked 4 does so from further off: buildings, and cliffs that stand high above the ground north of
    them.
    """
    scene, height, (left, top, right, bottom) = ground.scene, ground.terrain.height, ground.box
    marks = np.zeros((bottom - top, right - left), "u1")
    squares = []
    for (x, y), (_, place) in ground.terrain.cliffs.items():
        if place and (x, y) not in ground.terrain.stairs:
            squares.append(((x, y), 4 if height[y, x] - height[max(y - 1, 0), x] > HIDES else 8))
    for o in scene.things:
        if o["kind"] not in ("flat", "bridge"):
            here = itertools.product(range(o["x"], o["x"] + o["w"]), range(o["y"], o["y"] + o["h"]))
            squares += [(q, 4 if o["kind"] == "building" else 8) for q in here]
    for (x, y), mark in squares:
        if left <= x < right and top <= y < bottom:
            marks[y - top, x - left] |= mark
    return marks

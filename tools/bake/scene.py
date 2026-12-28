# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""
Reads a map drawn as a Godot scene, from the notes beside it: what each square shows, what stands where, and how high.
"""

import collections
import json
import pathlib
import re

import numpy as np
from PIL import Image

TILE = 16
WAYS = "up", "left", "right"  # which way stairs can climb
NAME = re.compile(r"[A-Za-z0-9._-]+")  # what a moving thing can be called: part of a key and of a file name


class Scene:
    """
    A folder with `plan.json` (the tile on each square of each layer), `<name>.marks.json` (the ground, cliffs, stairs
    and things), `<name>.height.json` (a height for each square) and the pictures in `sheets`.
    """

    def __init__(self, folder):
        self.folder = pathlib.Path(folder)
        self.name = next(self.folder.glob("*.marks.json")).name.removesuffix(".marks.json")
        self.plan, self.marks, height = (
            json.loads((self.folder / f).read_text(encoding="utf8"))
            for f in ("plan.json", f"{self.name}.marks.json", f"{self.name}.height.json")
        )
        self.wide, self.deep = self.marks["size"]
        self.marks = {
            "cliff_tiles": {},
            "changes_of_height": [],
            "falls": [],
            "ramps": [],
            "exact": False,
            "cave": False,
            "ways_out": [],
            "shade": [0, 0, 0],
            "lamps": [],
            "moving": [],
            **self.marks,
        }
        for what, rows in (("heights", height), ("ground", self.marks["ground"])):
            if [len(row) for row in rows] != [self.wide] * self.deep:
                raise ValueError(f"The {what} must be {self.deep} rows of {self.wide} squares, the scene's size.")
        self.height = np.array(height, float)
        self.ground, self.things = self.marks["ground"], self.marks["objects"]
        self.art = [Image.open(self.folder / "sheets" / q["file"]).convert("RGBA") for q in self.plan["sheets"]]
        self.layers = {q["name"]: {(c[0], c[1]): tuple(c[2:5]) for c in q["cells"]} for q in self.plan["layers"]}
        self._check()

    def _check(self):
        """Names cliffs, stairs and things that can't be built where the notes and layers put them, all at once."""
        wrong = [] if self.layer("Sea") or self.marks["cave"] else ["there's no layer Sea"]
        for o in self.things:
            if not any(
                (o["x"] + x, o["y"] + y) in self.layer(o["layer"]) for y in range(o["h"]) for x in range(o["w"])
            ):
                wrong.append(f"{o['name']} at {o['x']}, {o['y']} has no tiles on the layer {o['layer']}")
        for x, y in self.layer("Cliffs"):
            if not (0 <= x < self.wide and 0 <= y < self.deep):
                wrong.append(f"the cliff tile at {x}, {y} is outside the scene")
        for x, y, change, way in self.marks["changes_of_height"]:
            if change == "stairs" and way not in WAYS:
                wrong.append(f"the stairs at {x}, {y} climb {way}, and only {', '.join(WAYS)} can be built")
            elif change == "stairs" and (x, y) not in self.layer("Cliffs"):
                wrong.append(f"the stairs at {x}, {y} have no tile on the layer Cliffs")
        if not self.marks["cave"]:
            wrong += [f"{name} only works in a cave" for name in ("shade", "lamps") if np.any(self.marks[name])]
        wrong += self._wrong_streams() + self._wrong_room()
        if wrong:
            raise ValueError("The scene can't be built: " + "; ".join(wrong))

    def _wrong_room(self):
        """What can't be used of a cave's shade and lamps, and of the names of moving things."""
        shade, wrong = self.marks["shade"], []
        if np.shape(shade) != (3,) or not all(0 <= part <= 1 for part in shade):
            wrong.append(f"the shade {shade} isn't three numbers from 0 to 1")
        wrong += [f"the lamp {lamp} isn't seven numbers" for lamp in self.marks["lamps"] if np.shape(lamp) != (7,)]
        if not isinstance(self.marks["moving"], list):
            return [*wrong, "moving isn't a list of names"]
        return wrong + [
            f"the moving thing {name} can only have letters, digits, dots, hyphens and underscores in its name"
            for name in self.marks["moving"]
            if not NAME.fullmatch(name)
        ]

    def _wrong_streams(self):
        """What can't be built of the deep sea, lava, falls and slopes."""
        wrong, lava = [], any("lava" in row for row in self.ground)
        if self.layer("Deep sea") and not self.layer("Sea"):
            wrong.append("there's a layer Deep sea but no layer Sea")
        for fall in self.marks["falls"]:
            x, y, what = fall["x"], fall["y"], fall.get("what")
            lava |= what == "lava"
            if what not in ("water", "lava"):
                wrong.append(f"the fall at {x}, {y} pours {what}, and only water and lava can fall")
            if not (0 <= x <= self.wide - fall["w"] and 0 <= y <= self.deep - fall["h"]):
                wrong.append(f"the fall at {x}, {y} runs out of the scene")
        for x, y, *_ in self.marks["ramps"]:
            if not (0 <= x < self.wide and 0 <= y < self.deep):
                wrong.append(f"the slope at {x}, {y} is outside the scene")
        if lava and not self.layer("Lava"):
            wrong.append("there's lava but no layer Lava, which gives it its picture")
        return wrong

    def layer(self, name):
        """The tiles of a layer by square. A layer the scene doesn't have is empty."""
        return self.layers.get(name, {})

    def tile(self, key):
        sheet, a, b = key
        return self.art[sheet].crop((a * TILE, b * TILE, (a + 1) * TILE, (b + 1) * TILE))

    def pixels(self, key):
        return np.asarray(self.tile(key))

    def file(self, key):
        """The name of the picture a tile is from."""
        return self.plan["sheets"][key[0]]["file"]

    def cells_of(self, thing):
        """A thing's squares and their tiles, row by row."""
        tiles = self.layers[thing["layer"]]
        for y in range(thing["h"]):
            for x in range(thing["w"]):
                if key := tiles.get((thing["x"] + x, thing["y"] + y)):
                    yield x, y, key

    def file_of(self, thing):
        return self.file(next(self.cells_of(thing))[2])

    def picture(self, thing):
        whole = Image.new("RGBA", (thing["w"] * TILE, thing["h"] * TILE))
        for x, y, key in self.cells_of(thing):
            whole.paste(self.tile(key), (x * TILE, y * TILE))
        return np.asarray(whole)

    def pools(self, name):
        """The squares of a layer that share a side, group by group, with their tiles."""
        left = dict(self.layer(name))
        while left:
            todo, pool = [next(iter(left))], {}
            while todo:
                x, y = todo.pop()
                if key := left.pop((x, y), None):
                    pool[x, y] = key
                    todo += (x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)
            yield pool

    def common(self, name):
        """The tiles of a layer, the most used first."""
        return [key for key, _ in collections.Counter(self.layer(name).values()).most_common()]

# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""python -m unittest discover tools/bake: builds a small made-up island with one hill and checks what comes out."""

import json
import pathlib
import tempfile
import unittest

import numpy as np
from PIL import Image

import bake
import field
from ground import Ground
from scene import Scene
from sheet import Sheet
from terrain import Terrain, place_of

WIDE, DEEP = 40, 30
COLOURS = [(60, 130, 230), (90, 190, 90), (150, 100, 60), (120, 120, 130)]  # sea, grass, cliff, rock
HILL = range(10, 21), range(8, 15)  # its columns and rows, the cliff round it included
EDGES = [  # by row, then column: the hill's far side, its middle and its front
    ["top-left corner", "top edge", "top-right corner"],
    ["left side", None, "right side"],
    ["bottom-left corner", "front face", "bottom-right corner"],
]
NAMES = [name for row in EDGES for name in row if name]
SHEETS = ["ground.png", "ground.png", "cliffs.png", "rocks.png"]


def thing(name, kind, x, y):
    return dict(name=name, kind=kind, layer="Rocks", x=x, y=y, w=2, h=2)


def cell(x, y, tile):
    return [x, y, SHEETS.index(SHEETS[tile]), tile, 0]


def edge(x, y):
    """The name of a square of the hill's cliff, if it's one."""
    columns, rows = HILL
    if x not in columns or y not in rows:
        return None
    return EDGES[(y != rows[0]) + (y == rows[-1])][(x != columns[0]) + (x == columns[-1])]


def on_land(x, y):
    return 3 <= x < WIDE - 3 and 3 <= y < DEEP - 3


def nothing(_plan, _marks, _height):
    pass


def layer(plan, name):
    return next(q["cells"] for q in plan["layers"] if q["name"] == name)


def stairs(x, y, way):
    return lambda _plan, marks, _height: marks.update(changes_of_height=[[x, y, "stairs", way]])


def make_scene(folder, things, change=nothing):
    """The island. `change` can alter its plan, marks and heights before they're written."""
    squares = [(x, y) for y in range(DEEP) for x in range(WIDE)]
    layers = {
        "Sea": [cell(x, y, 0) for x, y in squares],
        "Grass": [cell(x, y, 1) for x, y in squares if on_land(x, y)],
        "Cliffs": [[x, y, 2, NAMES.index(edge(x, y)), 0] for x, y in squares if edge(x, y)],
        "Rocks": [cell(o["x"] + i, o["y"] + j, 3) for o in things for j in range(2) for i in range(2)],
    }
    height = [[int(x in HILL[0] and y in HILL[1]) for x in range(WIDE)] for y in range(DEEP)]
    marks = dict(
        size=[WIDE, DEEP],
        ground=[["grass" if on_land(x, y) else "water" for x in range(WIDE)] for y in range(DEEP)],
        cliff_tiles={"cliffs.png": {f"{i},0": name for i, name in enumerate(NAMES)}},
        changes_of_height=[],
        objects=things,
    )
    plan = dict(
        sheets=[dict(file=f) for f in SHEETS],
        layers=[dict(name=n, cells=c) for n, c in layers.items()],
    )
    change(plan, marks, height)
    (folder / "sheets").mkdir()
    sheet = Image.new("RGBA", (128, 16), (*COLOURS[2], 255))
    for i, colour in enumerate(COLOURS):
        sheet.paste((*colour, 255), (i * 16, 0, i * 16 + 16, 16))
    for file in {q["file"] for q in plan["sheets"]}:
        sheet.save(folder / "sheets" / file)
    for file, content in (("plan", plan), ("isle.marks", marks), ("isle.height", height)):
        (folder / f"{file}.json").write_text(json.dumps(content), encoding="utf8")
    return Scene(folder)


class BakeTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.folder = pathlib.Path(temporary.name)

    def scene(self, *things, change=nothing):
        folder = self.folder / f"scene{len(list(self.folder.iterdir()))}"
        folder.mkdir()
        return make_scene(folder, list(things), change)

    def built(self, scene, name, area=None):
        return field.read(bake.build(scene, name, self.folder, self.folder / "out", area))

    def test_names_give_places(self):
        self.assertEqual(place_of("front face 2 squares tall, row 1 from the top, left end"), "front-left")
        self.assertEqual(place_of("inner corner, lower ground to the bottom right"), "inner-right")
        self.assertEqual(place_of("inner corner, lower ground to the top left"), "top")
        self.assertIsNone(place_of("stairs, middle"))
        self.assertIsNone(place_of(None))

    def test_hill_stands_above_the_grass(self):
        terrain = Terrain(self.scene())
        self.assertAlmostEqual(terrain.at(15.5, 10.5) - terrain.at(15.5, 20.5), 1, places=3)
        self.assertEqual(terrain.at(0.5, 0.5), 0)

    def test_file_has_what_the_mod_reads(self):
        blocks = self.built(self.scene(thing("Boulder", "rock", 25, 20)), "ISLE")
        meta = json.loads(blocks["META"])
        self.assertEqual((meta["width"], meta["height"]), (WIDE, DEEP))
        self.assertEqual(len(blocks["CELL"]), (WIDE + 48) * (DEEP + 48))
        self.assertEqual(len(blocks["PICS"]), meta["textureWidth"] * meta["textureHeight"] * 4)
        self.assertEqual([use["count"] for use in meta["models"]], [1])
        self.assertTrue((self.folder / "out/models" / f"{meta['models'][0]['name']}.model").exists())
        self.assertFalse(np.isnan(np.frombuffer(blocks["VERT"], "f4")).any())

    def test_neighbours_meet(self):
        """Two maps cut from one island have the same ground where one shows the other's."""
        scene, faces = self.scene(), []
        for left in (0, 20):
            corners = np.frombuffer(self.built(scene, f"PART{left}", (left, 0, 20, DEEP))["VERT"], "f4").reshape(-1, 16)
            points = corners[:, :3] + (left, 0, 0)
            here = (points[:, 0] >= 5) & (points[:, 0] <= 35) & (points[:, 2] >= 0) & (points[:, 2] <= DEEP)
            faces.append(set(map(tuple, points[here].round(3).tolist())))
        self.assertEqual(faces[0], faces[1])

    def test_feet_follow_stairs_each_way(self):
        """
        Down a flight one square long, a character goes from the hill's height to the grass, evenly and without a jump.
        """
        flights = {"up": ((15, 14), (0, 1)), "left": ((20, 11), (1, 0)), "right": ((10, 11), (-1, 0))}
        for way, ((x, y), (a, b)) in flights.items():
            with self.subTest(way):
                scene = self.scene(change=stairs(x, y, way))
                terrain, top = Terrain(scene), (x + (1 - a) / 2, y + (1 - b) / 2)
                line = [terrain.stand(top[0] + a * k / 8, top[1] + b * k / 8) for k in range(1, 8)]
                np.testing.assert_allclose(line, [1 - k / 8 for k in range(1, 8)], atol=0.01)

    def test_heights_are_taken_at_the_feet(self):
        """A character on the stairs' square has its feet 0.78 of the way down it."""
        scene = self.scene(change=stairs(15, 14, "up"))
        rows = np.frombuffer(self.built(scene, "ISLE")["HIGH"], "f4").reshape(-1, 34)
        here = next(row[2:] for row in rows if tuple(row[:2]) == (15, 14))
        self.assertAlmostEqual(float(here[16]), 0.22, places=2)
        self.assertAlmostEqual(float(here[31]), 0, places=2)

    def test_hill_can_be_cut_by_any_edge_of_the_scene(self):
        for dx, dy in ((-20, 0), (-10, 0), (24, 0), (29, 0), (0, -8), (0, -14), (0, 18), (0, 21)):

            def move(plan, marks, height, dx=dx, dy=dy):
                cliffs = layer(plan, "Cliffs")
                cliffs[:] = [[x + dx, y + dy, *q] for x, y, *q in cliffs if 0 <= x + dx < WIDE and 0 <= y + dy < DEEP]
                layer(plan, "Grass")[:] = [cell(x, y, 1) for x in range(WIDE) for y in range(DEEP)]
                marks["ground"] = [["grass"] * WIDE for _ in range(DEEP)]
                height[:] = [[int(x - dx in HILL[0] and y - dy in HILL[1]) for x in range(WIDE)] for y in range(DEEP)]

            with self.subTest((dx, dy)):
                self.built(self.scene(change=move), "ISLE")

    def test_one_side_of_a_scene_leaves_the_other_alone(self):
        def slope(plan, marks, height):
            layer(plan, "Cliffs").clear()
            marks["ground"] = [["grass"] * WIDE for _ in range(DEEP)]
            height[:] = [[2 * (x > 35) for x in range(WIDE)] for _ in range(DEEP)]

        self.assertEqual(Terrain(self.scene(change=slope)).at(0.5, 15.5), 0)

    def test_flat_thing_is_as_large_as_it_is_drawn(self):
        blocks = self.built(self.scene(dict(thing("Mat", "flat", 25, 20))), "ISLE")
        x, _, z = np.frombuffer(blocks["VERT"], "f4").reshape(-1, 16)[-4:, :3].T
        self.assertEqual((x.min(), x.max(), z.min(), z.max()), (25, 27, 20, 22))

    def test_wrong_notes_are_named(self):
        """What can't be built stops the tool with a message that says where or what it is."""

        def without(name):
            return lambda p, _m, _h: layer(p, name).clear()

        def plateau(plan, _marks, height):
            layer(plan, "Cliffs").clear()
            height[:] = [[int(on_land(x, y)) for x in range(WIDE)] for y in range(DEEP)]

        def tile_name(_plan, marks, _height):
            marks["cliff_tiles"]["cliffs.png"]["0,0"] = "topp edge"

        def lava(plan, _marks, _height):
            plan["layers"].append(dict(name="Lava", cells=[cell(20, 20, 3)]))

        cases = {
            "layer Sea": without("Sea"),
            "No ground layer has a tile at 25, 20": lambda p, _m, _h: [
                layer(p, n).remove(cell(25, 20, i)) for i, n in enumerate(("Sea", "Grass"))
            ],
            "gives its rock": plateau,
            "climb down": stairs(15, 8, "down"),
            "no tile on the layer Cliffs": stairs(25, 20, "up"),
            "topp edge": tile_name,
            "The heights must be 30 rows of 40": lambda _p, _m, h: h.pop(),
            "cliff tile at 40, 9 is outside": lambda p, _m, _h: layer(p, "Cliffs").append([40, 9, 2, 0, 0]),
            "Lava": lava,
        }
        for message, change in cases.items():
            with self.subTest(message), self.assertRaisesRegex(ValueError, message):
                self.built(self.scene(change=change), "ISLE")
        with self.assertRaisesRegex(ValueError, "outside the scene"):
            self.built(self.scene(), "ISLE", (200, 200, 5, 5))

    def test_cliff_with_grass_behind_it_shows_no_rock_floor(self):
        def red(plan, marks, _height):
            plan["sheets"][2]["file"], plan["sheets"][3]["file"] = "red_cliffs.png", "red_floor.png"
            marks["cliff_tiles"] = {"red_cliffs.png": marks["cliff_tiles"]["cliffs.png"]}
            plan["layers"].append(dict(name="Rock ground", cells=[cell(30, 22, 3)]))

        scene = self.scene(change=red)
        ground = Ground(scene, Terrain(scene), Sheet(), (0, 0, WIDE, DEEP))
        self.assertNotIn((15, 8), ground.behind)

    def test_unknown_thing_is_named(self):
        with self.assertRaisesRegex(ValueError, "Windmill"):
            self.built(self.scene(thing("Windmill", "prop", 25, 20)), "ISLE")


if __name__ == "__main__":
    unittest.main()

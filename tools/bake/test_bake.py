# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""python -m unittest discover tools/bake: builds a small made-up island with one hill and checks what comes out."""

import itertools
import json
import pathlib
import tempfile
import unittest
from types import SimpleNamespace

import numpy as np
from PIL import Image

import bake
import buildings
import field
import wild
from buildings import House
from ground import BROWN, DAMP, Ground
from mesh import CROWN, FAN, FOAM, GROUND, HANGING, LEAF, SOLID, Mesh
from plants import CAMERA
from rims import raise_rim
from scene import Scene
from sheet import GLASS, LAMP, MOLTEN, SEAS, SIZE, THINGS, TILE, Sheet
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

    def test_hill_has_round_corners(self):
        """Past the curve of a corner lies the lower ground, while the middle of its square stays with the hill."""
        terrain = Terrain(self.scene())
        ends = [(HILL[0][0], HILL[0][-1]), (HILL[1][0], HILL[1][-1])]
        for i, j in ((0, 0), (1, 0), (0, 1), (1, 1)):
            with self.subTest(corner=(i, j)):
                x, y = ends[0][i], ends[1][j]
                self.assertAlmostEqual(terrain.point(x, y, 3 if i else 1, 3 if j else 1), 0, places=3)
                self.assertGreater(terrain.point(x, y, 2, 2), 0.4)
                self.assertGreater(terrain.point(x, y, 1 if i else 3, 1 if j else 3), 0.8)
                self.assertEqual(terrain.outside[x, y], (x + i * 2 - 1, y + j * 2 - 1))

    def test_corner_shows_ground_that_meets_there(self):
        """Past a corner's curve lies what's drawn under the cliff, but never grass with no grass beside it."""
        for kinds, shown in ((("sand", "grass", "sand"), "Grass"), (("water", "water", "sand"), "Sand")):

            def two_kinds(plan, marks, _height, kinds=kinds):
                around = (9, 7), (10, 7), (9, 8)  # the lower squares round the hill's first corner, which is on grass
                for (x, y), kind in zip(around, kinds, strict=True):
                    marks["ground"][y][x] = kind
                plan["layers"].insert(2, dict(name="Sand", cells=[cell(*q, 3) for q in around]))

            with self.subTest(kinds=kinds):
                scene = self.scene(change=two_kinds)
                ground = Ground(scene, Terrain(scene), Sheet(), (0, 0, WIDE, DEEP))
                plain = ground.sheet.square(scene, (ground.plain[shown],))
                self.assertEqual(ground._below(10, 8)[1:], tuple(plain))

    def test_rock_stops_where_the_ground_is_level(self):
        """Past a corner's curve all of the ground is level, or the curve would have teeth, and no rock lies flat."""

        def ledge(_plan, marks, height):
            marks["exact"], marks["ground"] = True, [["grass"] * WIDE for _ in range(DEEP)]
            height[:] = [[1.7] * WIDE for _ in range(DEEP)]
            for y, x in itertools.product(range(8, 16), range(10, 20)):  # a hill's corner at 10, 8 with a pit behind it
                height[y][x] = 0 if x > 10 and y > 8 else 3.4

        corners = list(itertools.product((HILL[0][0], HILL[0][-1]), (HILL[1][0], HILL[1][-1])))
        for change, foot, places in ((nothing, 0, corners), (ledge, 1.7, corners[:1])):
            blocks = self.built(self.scene(change=change), "ISLE")
            v = np.frombuffer(blocks["VERT"], "f4").reshape(-1, 16)
            faces = v[np.frombuffer(blocks["INDX"], "u4").reshape(-1, 3)]
            points, rock = faces[:, :, :3], faces[:, 0, 8] == SOLID
            flat = np.ptp(points[:, :, 1], axis=1) <= 0.02
            if change is nothing:
                self.assertFalse((flat & rock).any())
            low = flat & ~rock & (abs(points[:, 0, 1] - foot) <= 0.02)
            for place in places:
                with self.subTest(change=change.__name__, corner=place):
                    a, b, c = np.moveaxis(points[low & (np.floor(points.mean(1)[:, (0, 2)]) == place).all(1)], 1, 0)
                    sides = np.cross(b - a, c - a)
                    self.assertAlmostEqual(abs(sides[:, 1]).sum() / 2, 4.5 / 16, places=3)  # of its small faces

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

        def fog(plan, _marks, _height):
            plan["layers"].append(dict(name="Fog", cells=[cell(20, 20, 3)]))

        def deep_cave(plan, marks, _height):
            layer(plan, "Sea").clear()
            plan["layers"].append(dict(name="Deep sea", cells=[cell(1, 1, 0)]))
            marks["cave"] = True

        def falls(fall):
            return lambda _plan, marks, _height: marks.update(falls=[fall])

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
            "Fog": fog,
            "no layer Sea": deep_cave,
            "lamps only works in a cave": lambda _plan, marks, _height: marks.update(lamps=[[1, 1, 1, 1, 1, 1, 1]]),
            "shade .* isn't three": lambda _plan, marks, _height: marks.update(cave=True, shade=[0.2]),
            "isn't three numbers from 0 to 1": lambda _plan, marks, _height: marks.update(
                cave=True, shade=[20, 18, 10]
            ),
            "lamp .* isn't seven": lambda _plan, marks, _height: marks.update(
                cave=True, lamps=[[8, 6, 5, 3, 0.5, 0.4]]
            ),
            "moving isn't a list": lambda _plan, marks, _height: marks.update(moving="lift"),
            "moving thing my train": lambda _plan, marks, _height: marks.update(moving=["my train"]),
            "no layer Lava": lambda _p, m, _h: m["ground"][20].__setitem__(20, "lava"),
            "pours None": falls(dict(x=14, y=13, w=2, h=3)),
            "pours Lava": falls(dict(x=14, y=13, w=2, h=3, what="Lava")),
            "fall at 39, 13 runs out": falls(dict(x=39, y=13, w=2, h=3, what="water")),
            "slope at 40, 13 is outside": lambda _p, m, _h: m.update(ramps=[[40, 13, 1, 0.5]]),
            "slope at -1, 13 is outside": lambda _p, m, _h: m.update(ramps=[[-1, 13, 1, 0.5]]),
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

    def test_cliff_shows_no_ground_of_the_next_hill(self):
        """Behind this cliff's edge a higher, sandy hill begins: the edge keeps the ground of its own square."""

        def terrace(plan, marks, height):
            marks["exact"] = True
            plan["layers"].insert(2, dict(name="Sand", cells=[cell(12, y, 3) for y in HILL[1]]))
            for y in HILL[1]:
                marks["ground"][y][12] = "sand"
                height[y][12] = 3
            plan["layers"][3]["cells"].append([11, 11, 2, NAMES.index("left side"), 0])

        for change, sandy in ((terrace, False), (lambda p, m, h: (terrace(p, m, h), h[11].__setitem__(12, 1)), True)):
            with self.subTest(sandy=sandy):
                scene = self.scene(change=change)
                ground = Ground(scene, Terrain(scene), Sheet(), (0, 0, WIDE, DEEP))
                sand = ground.sheet.square(scene, (ground.plain["Sand"],))
                self.assertEqual(ground.behind.get((10, 11)) == sand, sandy)

    def test_grey_rock_stays_grey_in_a_cave(self):
        """A cave's light is blue, so grey rock is toned against it: ground, cliffs, beside stairs and under slopes."""

        def rocky(plan, marks, _height, cave=True):
            marks["cave"], marks["exact"] = cave, True
            marks["ground"] = [["grey rock"] * WIDE for _ in range(DEEP)]
            marks["changes_of_height"] = [[15, 14, "stairs", "up"]]
            marks["ramps"] = [[21 + k, y, 1 - k / 4, 0.75 - k / 4] for k in range(4) for y in (12, 13, 14)]
            squares = itertools.product(range(WIDE), range(DEEP))
            plan["layers"].insert(2, dict(name="Rock ground", cells=[cell(x, y, 3) for x, y in squares]))
            plan["layers"].insert(3, dict(name="Tan earth", cells=[cell(x, 25, 2) for x in range(WIDE)]))
            for q in plan["layers"][4]["cells"]:  # its cliffs wear the grey tile too
                q[2:4] = 3, 3
            marks["cliff_tiles"] = {"rocks.png": {"3,0": "front face"}}
            plan["sheets"].append(dict(file="edges.png"))
            plan["layers"].append(dict(name="Rock edges", cells=[[x, 26, 4, 3, 0] for x in range(WIDE)]))
            plan["layers"].append(dict(name="Snow", cells=[[x, 24, 0, 3, 0] for x in range(WIDE)]))  # bluish, no rock

        def faces(cave):
            scene = self.scene(change=lambda *given: rocky(*given, cave=cave))
            corners, triangles = Ground(scene, Terrain(scene), Sheet(), (0, 0, WIDE, DEEP)).mesh.arrays()
            return corners[triangles.reshape(-1, 3)]

        inside, outside = faces(True), faces(False)
        tone = inside[:, :, 9:12] / outside[:, :, 9:12]
        other = np.isin(np.floor(inside[:, :, 2].mean(1)), (24, 25))  # the rows of snow and earth
        rock = {kind: tone[(inside[:, 0, 8] == kind) & ~other] for kind in (GROUND, SOLID)}
        self.assertLess(abs(rock[GROUND] - DAMP).max(), 0.001)
        self.assertGreater(len(rock[SOLID]), 0)
        # the light comes from the front and the left outdoors, and from behind and the left in a cave
        plain = self.warmth(outside, -1, 0)
        self.assertAlmostEqual(self.warmth(outside, 0, 1), plain, delta=0.06)
        self.assertGreater(self.warmth(outside, 1, 0), plain + 0.2)
        rounded = outside.reshape(-1, 16)
        rounded = rounded[(rounded[:, 8] == SOLID) & (rounded[:, 6] > 0.7) & (rounded[:, 7] > 0.3)]
        front = rounded[abs(rounded[:, 5]) < 0.05]
        self.assertGreater(len(front), 0)
        self.assertLess((front[:, 9] / front[:, 11]).max(), plain + 0.02, "its rounded top goes with it")
        cave = DAMP[0] / DAMP[2] * plain
        self.assertAlmostEqual(self.warmth(inside, -1, 0), cave, delta=0.06)
        for way in ((0, 1), (1, 0)):
            self.assertGreater(self.warmth(inside, *way), cave + 0.2)
        self.assertEqual(set(tone[other].ravel().tolist()), {1})

    def test_brown_rock_stays_brown_in_the_shade(self):
        """Its east side is always in the shade and gets all of the warmth, the west one half of it."""
        scene = self.scene()
        ground = Ground(scene, Terrain(scene), Sheet(), (0, 0, WIDE, DEEP))
        corners, triangles = ground.mesh.arrays()
        faces, (warm,) = corners[triangles.reshape(-1, 3)], ground.warm.values()
        full, half = ((1 + k * warm * BROWN) for k in (1, 0.5))
        wanted = full[0] / full[2] / (half[0] / half[2])
        self.assertGreater(wanted, 1.2)
        self.assertAlmostEqual(self.warmth(faces, 1, 0) / self.warmth(faces, -1, 0), wanted, delta=0.04)

    def warmth(self, faces, x, z):
        """How much redder than blue the steep rock that faces a way is multiplied by."""
        rock = faces[faces[:, 0, 8] == SOLID].reshape(-1, 16)
        steep = rock[rock[:, 5] * x + rock[:, 7] * z > 0.8]
        return float((steep[:, 9] / steep[:, 11]).mean())

    def test_leaves_lose_their_ink(self):
        """Leaves of one colour with few lines, or of two with many, lose only the lines, whatever lies at the foot."""
        ink, dark, light, foot = (10, 40, 10, 255), (40, 120, 40, 255), (60, 180, 60, 255), (90, 200, 140, 255)
        for leaves, apart in (({light}, 4), ({dark, light}, 2)):
            for ground in (False, True):
                picture = np.zeros((64, 32, 4), "u1")
                picture[2:38, 4:28], picture[2:20, 4:28] = light, min(leaves)
                picture[2:38, 4:28:apart] = ink
                picture[38:59, 14:18] = 150, 100, 60, 255
                if ground:
                    picture[50:64, 18:32] = foot
                with self.subTest(leaves=len(leaves), ground=ground):
                    worn, _ = wild.palm(wild.tall_palm(3.1, 1.6), (64, 30, 38, 59), 3.1)(picture)
                    self.assertEqual(set(map(tuple, worn[:38].reshape(-1, 4).tolist())), leaves)

    def test_leaves_of_a_smooth_crown_differ(self):
        """Each leaf moves its place in the picture as a whole, inside the crown's part, and nothing else moves."""
        corners = np.zeros((11, 16), "f4")
        corners[:7, 8] = LEAF
        corners[:, 3:5] = (
            (0, 0),
            (0.1, 0),
            (0, 0.1),
            (2, 2),
            (1.9, 2),
            (1.9, 1.9),
            (2, 1.9),
            (1, 1),
            (1, 1),
            (1, 1),
            (1, 1),
        )
        faces = np.array((0, 1, 2, 3, 4, 5, 3, 5, 6, 7, 8, 9, 7, 9, 10), "u4")
        picture = np.zeros((48, 48, 4), "u1")
        _, [(worn, _)] = wild.mottled(lambda pixels: (pixels, [(corners, faces)]))(picture)
        moved = worn[:, 3:5] - corners[:, 3:5]
        for leaf in (moved[:3], moved[3:7]):
            self.assertLess(abs(leaf - leaf[0]).max(), 1e-6)
        self.assertGreater(abs(moved[:7]).max(), 0)
        self.assertFalse(np.allclose(moved[0], moved[3]))
        self.assertFalse(moved[7:].any())
        self.assertTrue((worn[:, 3:5] > -1e-6).all() and (worn[:, 3:5] < 2 + 1e-6).all())

    def test_flowering_plants_are_leafy(self):
        """Neighbouring leaves differ, though the picture is one smooth shade from left to right."""
        picture = np.zeros((48, 48, 4), "u1")
        picture[1:38, 3:45] = 20, 0, 40, 255
        picture[1:38, 3:45, 1] = np.linspace(80, 220, 42)
        picture[37:44, 20:28] = 110, 70, 40, 255
        picture[14:19, 20:24] = 255, 150, 200, 255
        for name in ("Tree with pink flowers", "Hibiscus"):
            with self.subTest(name):
                _, [(corners, _)] = wild.makers(None)[name](picture)
                leaf = corners[corners[:, 8] == LEAF]
                across = np.polyfit(leaf[:, 0], leaf[:, 3], 1)
                self.assertGreater(abs(np.polyval(across, leaf[:, 0]) - leaf[:, 3]).max() * TILE, 3)
                flower = corners[np.isin(corners[:, 8], (HANGING, CROWN))]
                self.assertTrue(len(flower) and (flower[:, 9] > flower[:, 11] * 1.2).all())

    def test_hibiscus_has_leaves_and_flowers(self):
        """Its two flowers stand on green leaves, and the bud between them is only left out of the leaves' colours."""
        picture = np.zeros((32, 32, 4), "u1")
        picture[2:30, 2:30] = 50, 130, 40, 255
        picture[8:14, 6:12] = picture[8:14, 20:26] = picture[20:22, 15:18] = 210, 40, 50, 255
        worn, [(corners, _)] = wild.makers(None)["Hibiscus"](picture)
        self.assertEqual(set(corners[:, 8].astype(int).tolist()), {LEAF, CROWN})
        self.assertTrue((worn[:-32, :, 1] > worn[:-32, :, 0]).all())
        flower = corners[corners[:, 8] == CROWN]
        self.assertTrue((flower[:, 0] < -0.1).any() and (flower[:, 0] > 0.1).any())
        self.assertGreater(abs(flower[:, 0]).min(), 0.1)
        self.assertGreater(flower[:, 1].min(), 0)
        leaf = corners[corners[:, 8] == LEAF]
        self.assertLess(
            np.hypot(leaf[:, 0], leaf[:, 2]).max(), 0.98
        )  # drawn up to 1.08 as large, over a shadow of 1.05
        self.assertLess(flower[:, 2].max(), 1.05)

    def test_hibiscus_picture_decides_on_flowers_and_leaves(self):
        """Twenty red pixels are a flower and 19 a bud. A picture with only the colours of flowers has no leaves."""
        make = wild.makers(None)["Hibiscus"]
        for count in (19, 20):
            with self.subTest(count=count):
                picture = np.full((32, 32, 4), (50, 130, 40, 255), "u1")
                rows, columns = np.divmod(np.arange(count), 4)
                picture[10 + rows, 10 + columns, :3] = 210, 40, 50
                _, [(corners, _)] = make(picture)
                self.assertEqual((corners[:, 8] == CROWN).any(), count == 20)
        with self.assertRaisesRegex(ValueError, "no leaves"):
            make(np.full((32, 32, 4), (210, 40, 50, 255), "u1"))

    def test_flower_bed_warms_only_its_red_heads(self):
        make = wild.makers(None)["Pink flowers"]
        for colour, warm in (((230, 90, 130), True), ((120, 80, 200), False), ((240, 210, 90), False)):
            with self.subTest(colour=colour):
                picture = np.full((32, 32, 4), (40, 140, 60, 255), "u1")
                picture[8:12, 8:12, :3] = colour
                _, [(corners, _)] = make(picture)
                self.assertEqual(int((corners[:, 9] > 1).sum()), 4 * warm)

    def test_mushrooms_have_single_dots(self):
        """No cap has two pale pixels that touch, each shows a few, and none shows the stems' part of the picture."""
        red, pink, pale, cream = (245, 65, 82), (238, 98, 90), (189, 205, 230), (238, 214, 148)
        picture = np.zeros((16, 16, 4), "u1")
        picture[1:10, 1:15], picture[1:10, 1:15:2], picture[10:15, 3:12] = (*red, 255), (*pink, 255), (*cream, 255)
        picture[3:6, 4:8] = picture[2:5, 10:13] = *pale, 255
        worn, [(corners, triangles)] = wild.makers(None)["Red mushrooms"](picture)
        self.assertEqual(worn.shape, (64, 16, 4))
        self.assertTrue((worn[..., 3] == 255).all())
        self.assertEqual(set(map(tuple, worn[16:, :, :3].reshape(-1, 3).tolist())), {red, pink, pale})
        dots = (worn[..., :3] == pale).all(2)
        for k in (1, 2, 3):
            layer, cap = dots[16 * k : 16 * k + 16], corners[(corners[:, 4] >= k) & (corners[:, 4] < k + 1)]
            self.assertFalse((layer[1:] & layer[:-1]).any() or (layer[:, 1:] & layer[:, :-1]).any())
            (left, top), (right, bottom) = cap[:, 3:5].min(0) * TILE, cap[:, 3:5].max(0) * TILE
            ys, xs = np.nonzero(layer)
            self.assertLess((top + bottom) / 2 - 16 * k, 9, "it wears the caps, not the stems")
            shown = (xs + 1 > left) & (xs < right) & (ys + 16 * k + 1 > top) & (ys + 16 * k < bottom)
            self.assertGreaterEqual(shown.sum(), 2)
            self.assertTrue((cap[:, 13] == k).all() and (cap[:, 15] == k + 1).all())
        layers = (corners[triangles.reshape(-1, 3), 4]).astype(int)
        self.assertTrue((layers == layers[:, :1]).all(), "a face shows one layer")

    def test_mushrooms_of_another_colour_stay_as_drawn(self):
        """Only red or orange caps with pale dots get dots of their own. A brown outline doesn't make a blue cap red."""
        brown, blue, red, pale = (143, 39, 24), (60, 80, 220), (245, 65, 82), (189, 205, 230)
        for cap, dot, layers in ((blue, pale, 1), (red, red, 1), (red, pale, 4), (red, None, 1)):
            with self.subTest(cap=cap, dot=dot):
                picture = np.zeros((16, 16, 4), "u1")
                picture[1:15, 1:15], picture[2:9, 2:14], picture[4, 4:6] = (
                    (*brown, 255),
                    (*cap, 255),
                    (*(dot or red), 255),
                )
                if not dot:  # pale stems aren't dots
                    picture[11:14, 6:9] = *pale, 255
                worn, [(corners, _)] = wild.makers(None)["Red mushrooms"](picture)
                self.assertEqual(len(worn), 16 * layers)
                self.assertEqual((worn[:16, :, :3] == cap).all(2).any(), True)
                self.assertEqual(int(corners[:, 15].max()), layers)

    def test_water_lilies_stand_as_drawn(self):
        """Seen from the camera, each flower has its own pixels and outline. A bud stays on the flat leaves."""
        leaf, coral, bud = (70, 187, 66), (228, 133, 103), (165, 71, 92)
        picture = np.zeros((32, 32, 4), "u1")
        picture[2:30, 2:30], picture[26:28, 4:8] = (*leaf, 255), (*bud, 255)
        boxes = ((6, 6, 14, 14), (18, 16, 26, 26))
        for left, top, right, bottom in boxes:
            picture[top:bottom, left:right] = *coral, 255
            picture[top, left:right:2] = *leaf, 255
        drawn = (picture[..., :3] == coral).all(2)
        worn, [(corners, _)] = wild.makers(None)["Water lilies"](picture)
        self.assertEqual((worn[32:, :, 3] > 0).tolist(), drawn.tolist())
        self.assertFalse((worn[:32, :, :3] == coral).all(2).any())
        self.assertTrue((worn[26:28, 4:8, :3] == bud).all())
        flat, flowers = corners[:4], corners[4:].reshape(2, -1, 16)
        self.assertEqual(flat[0, 12:16].tolist(), [0, 0, 2, 2])
        for flower in flowers:
            box = (flower[0, 12:16] * TILE).astype(int) - (0, 32, 0, 32)
            self.assertIn(tuple(box.tolist()), boxes)
            x, y = flower[:, 3] * TILE, flower[:, 4] * TILE - 32
            up = CAMERA[0] * flower[:, 1] + CAMERA[1] * flower[:, 2]
            self.assertLess(np.ptp(flower[:, 0] * TILE - x), 0.01, "across")
            self.assertLess(np.ptp(up * TILE + y), 0.01, "up the screen")
            self.assertGreater(flower[:, 1].min(), 0.035)
            row = CAMERA[0] * 0.035 + CAMERA[1] * (box[3] / TILE - 1)
            self.assertAlmostEqual(up.min(), row, delta=0.02, msg="its lower edge is where it's drawn on the leaves")
            self.assertTrue((flower[:, 9] > flower[:, 11]).all() and (flower[:, 6] > 0).all())
            slope = np.polyfit(flower[:, 1], flower[:, 2], 1)
            self.assertGreater(abs(np.polyval(slope, flower[:, 1]) - flower[:, 2]).max(), 0.03, "it's bent, not flat")

    def test_water_lilies_without_leaves_still_stand(self):
        picture = np.full((32, 32, 4), (228, 133, 103, 255), "u1")
        worn, [(corners, _)] = wild.makers(None)["Water lilies"](picture)
        self.assertGreater(len(corners), 4)
        self.assertFalse(worn[:32].any())

    def test_hibiscus_shows_its_drawn_flowers(self):
        """Each flower has its pixels and heart, stands in front of its leaves and has nothing of them round it."""
        leaf, red, heart = (50, 130, 40), (210, 40, 50), (248, 208, 104)
        picture = np.full((32, 32, 4), (*leaf, 255), "u1")
        picture[10:18, 12:20], picture[13:15, 15:17] = (*red, 255), (*heart, 255)
        worn, [(corners, _)] = wild.makers(None)["Hibiscus"](picture)
        self.assertEqual(worn[-32:][10:18, 12:20].tolist(), picture[10:18, 12:20].tolist())
        self.assertEqual((worn[-32:, :, 3] > 0).sum(), 64)
        flower = corners[corners[:, 8] == CROWN]
        above = len(worn) - 32
        self.assertEqual((flower[0, 12:16] * TILE).tolist(), [12, above + 10, 20, above + 18])
        self.assertTrue((flower[:, 9] > flower[:, 11]).all())
        up = CAMERA[0] * flower[:, 1] + CAMERA[1] * flower[:, 2]
        for seen, shown in ((flower[:, 0], flower[:, 3]), (up, -flower[:, 4])):
            slope, start = np.polyfit(shown, seen, 1)
            self.assertAlmostEqual(slope, 0.85, delta=0.02)
            self.assertLess(abs(slope * shown + start - seen).max(), 0.01)

    def test_giant_lily_leaves_ink_and_foam_out(self):
        """Its leaf, rim and flower have pixels in the picture's greens and yellow, none in the outline's or foam's."""
        ink, foam, dark, rim, leaf, ochre, petal = (
            (12, 12, 12),
            (173, 223, 214),
            (32, 56, 16),
            (104, 136, 56),
            (80, 200, 90),
            (208, 176, 64),
            (232, 200, 120),
        )
        picture = np.zeros((32, 32, 4), "u1")
        for row, colour in enumerate((ink, foam, dark, rim, rim, leaf, ochre, petal)):
            picture[8 + row, 4:28] = *colour, 255
        worn, [(corners, _)] = wild.makers(None)["Lily pad with a flower"](picture)
        colours = [set(map(tuple, worn[k : k + 32, :, :3].reshape(-1, 3).tolist())) for k in (0, 32, 64)]
        self.assertEqual(colours, [{leaf, rim}, {rim}, {petal}])
        light = (worn[:32, :, :3] == leaf).all(2)
        self.assertGreater(light[12:20, 12:20].mean(), light[:, :4].mean() + 0.2, "darker toward its edge")
        far, layer = np.hypot(corners[:, 0], corners[:, 2]), (corners[:, 4] // 2).astype(int)
        shown = {name: layer == k for k, name in enumerate(("leaf", "rim", "petal"))}
        self.assertTrue(shown["leaf"][far == 0].all() and shown["rim"][far > 0.66].all())
        self.assertTrue(0.6 < far.max() < 0.75)
        leaf_top, rim_top, petal_top = (corners[on, 1].max() for on in shown.values())
        self.assertTrue(leaf_top < rim_top < petal_top)
        self.assertLess(corners[:, 1].min(), 0, "it stands on the water, not in it")

    def test_giant_lily_needs_a_leaf_and_a_flower(self):
        make, picture = wild.makers(None)["Lily pad with a flower"], np.zeros((32, 32, 4), "u1")
        for colour, missing in (
            ((0, 0, 0, 0), "leaf and no .* flower"),
            ((144, 208, 16, 255), "flower"),
            ((232, 200, 120, 255), "leaf"),
        ):
            picture[:] = colour
            with self.subTest(colour), self.assertRaisesRegex(ValueError, missing):
                make(picture)

    def test_bush_is_a_deeper_green_than_its_picture(self):
        """Its leaves lose more red and blue than green, or it would melt into the grass it stands on."""
        picture = np.full((32, 32, 4), (60, 140, 50, 255), "u1")
        crown = wild.Mesh()
        wild.ball(crown, (0, 0.5, 0), 0.5)
        _, [(leaves, _)] = wild.bush(lambda: crown, lambda r, g, b: r > g)(picture)
        self.assertTrue((leaves[:, 9] < leaves[:, 10]).all() and (leaves[:, 11] < leaves[:, 10]).all())
        self.assertLess(leaves[:, 10].max(), 1.1)

    def test_dead_tree_is_as_thick_as_drawn(self):
        """Its trunk is over 6 pixels wide above its foot, its branches and roots are thick, and its roots stay near."""
        picture = np.full((32, 16, 4), (90, 70, 80, 255), "u1")
        _, [(corners, triangles)] = wild.makers(None)["Dead tree"](picture)
        x, y, _ = corners[triangles.reshape(-1)[: 3 * 16 * 3], :3].T  # the trunk comes first: 3 lengths of 8 sides
        between = (y > y.min() + 0.1) & (y < y.max() - 0.1)
        self.assertGreater(np.ptp(x[between]), 0.4)
        self.assertGreater(np.ptp(x[y == y.min()]), 0.6)
        # a stem's faces come in pairs, and the first edge of each pair lies across it
        across = np.linalg.norm(np.diff(corners[triangles.reshape(-1, 3)][::2, :2, :3], axis=1)[:, 0], axis=1)
        branches, roots = across[24:-25], across[-25:]  # the five roots come last, with 10 faces each
        self.assertGreater(branches.max(), 0.12)
        self.assertGreater(roots.max(), 0.15)
        self.assertLess(np.abs(corners[corners[:, 1] < 0.1][:, [0, 2]]).max(), 0.6)

    def test_snow_is_cool_and_autumn_warm(self):
        picture = np.full((64, 48, 4), (200, 200, 200, 255), "u1")
        picture[49:] = 150, 80, 50, 255
        for name, warm in (("Snowy tree", False), ("Autumn tree", True)):
            with self.subTest(name):
                _, [(corners, _)] = wild.makers(None)[name](picture)
                crown = corners[corners[:, 8] == CROWN]
                red, green, blue = crown[:, 9:12].T
                self.assertTrue((red > blue if warm else red < blue).all())
                if warm:  # or its yellow turns green in the shade
                    self.assertTrue((red > 1.1 * green).all() and (blue < 0.9 * green).all())

    def test_reds_and_browns_are_warmed(self):
        picture = np.full((32, 32, 4), 150, "u1")
        picture[..., 3] = 255
        makers = wild.makers(None)
        for name in ("Red mushrooms", "Red shell", "Brown boulder", "Pointed rock", "Rounded rock"):
            with self.subTest(name):
                _, [(corners, _)] = makers[name](picture)
                self.assertTrue((corners[:, 9] > corners[:, 11]).all())
        _, [(corners, _)] = makers["Brown rock in the sea"](picture)
        foam = corners[:, 8] == FOAM
        self.assertTrue((corners[~foam, 9] > corners[~foam, 11]).all() and (corners[foam, 9:12] == 1).all())
        for name in ("Grey boulder", "Green shell"):
            _, [(corners, _)] = makers[name](picture)
            self.assertTrue((corners[:, 9:12] == 1).all(), name)

    def test_cliff_can_stand_in_the_deep_sea(self):
        """Its own ground is what the sea's square shows, as the hill behind it is higher."""
        for cave in (True, False):

            def deep(plan, marks, height, cave=cave):
                marks["cave"], marks["exact"] = cave, True
                squares = [cell(10, y, 0) for y in range(9, 14)]
                plan["layers"].append(dict(name="Deep sea", cells=squares))
                for y in HILL[1]:
                    height[y][11:20] = [3] * 9

            with self.subTest(cave=cave):
                scene = self.scene(change=deep)
                ground = Ground(scene, Terrain(scene), Sheet(), (0, 0, WIDE, DEEP))
                self.assertNotIn((10, 11), ground.behind)

    def test_every_building_can_be_drawn(self):
        """Each shape has its foot at the ground and faces the mod can light."""
        for file, build in buildings.BUILDINGS.items():
            with self.subTest(file):
                house = House((0, 0))
                build(house)
                corners, triangles = house.arrays()
                self.assertTrue(np.isfinite(corners).all())
                self.assertEqual(triangles.max(), len(corners) - 1)
                self.assertLess(abs(corners[:, 1].min()), 0.15)
                self.assertGreater(corners[:, 1].max(), 0.4)
                faces = corners[triangles.reshape(-1, 3)]
                a, b, c = faces[:, 0, :3], faces[:, 1, :3], faces[:, 2, :3]
                seen = np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-6
                self.assertTrue(np.allclose(np.linalg.norm(faces[seen][..., 5:8], axis=2), 1, atol=0.01))

    def test_exact_heights_are_kept(self):
        def exact(_plan, marks, height):
            marks["exact"] = True
            height[:] = [[2.55 * h for h in row] for row in height]

        self.assertAlmostEqual(Terrain(self.scene(change=exact)).at(15.5, 10.5), 2.55, places=3)

    def test_feet_follow_a_slope(self):
        """From the hill's height to the grass over four squares, with rock under the slope's sides."""

        def slope(_plan, marks, _height):
            marks["exact"] = True
            marks["ramps"] = [[21 + k, y, 1 - k / 4, 0.75 - k / 4] for k in range(4) for y in (12, 13, 14)]

        scene = self.scene(change=slope)
        line = [Terrain(scene).stand(21 + k / 2, 13.5) for k in range(8)]
        np.testing.assert_allclose(line, [1 - k / 8 for k in range(8)], atol=0.01)
        corners = np.frombuffer(self.built(scene, "ISLE")["VERT"], "f4").reshape(-1, 16)
        front = corners[
            (corners[:, 0] > 21.1) & (corners[:, 2] > 14) & (corners[:, 2] <= 15) & (corners[:, 8] == SOLID)
        ]
        self.assertGreater(front[:, 1].max(), 0.8)
        self.assertEqual(front[:, 1].min(), 0)
        along = (front[:, 3] - front[:, 12]) * SIZE[0] / TILE  # the rock's picture isn't turned on its side
        np.testing.assert_allclose(along % 1, front[:, 0] % 1, atol=0.01)
        self.assertLess(front[:, 0].max(), 24.8, "level at its foot, with no rock")
        top = corners[(corners[:, 8] == GROUND) & (corners[:, 0] > 21.1) & (corners[:, 0] < 24.7)]
        top = top[(top[:, 2] > 12.1) & (top[:, 2] < 14.4)]
        self.assertTrue((top[:, 5] > 0.05).all(), "all of it is lit as a slope")
        middle = (corners[:, 0] > 21.1) & (corners[:, 0] < 24.9) & (corners[:, 2] > 13.05) & (corners[:, 2] < 14.2)
        self.assertEqual(set(corners[middle & (corners[:, 1] > 0.05), 8].tolist()), {GROUND}, "no rock past its crest")

    def test_sides_of_a_slope_go_on_from_the_cliff(self):
        """They lean back as far as the cliff does where they meet, and narrow with the height down to nothing."""

        def slope(_plan, marks, height):
            marks["exact"] = True
            marks["ramps"] = [[21 + k, y, 1 - k / 4, 0.75 - k / 4] for k in range(4) for y in (12, 13, 14)]
            for y in (12, 13, 14):
                height[y][20] = 1

        land = Terrain(self.scene(change=slope))
        for y, foot in ((12, 0), (14, -1)):
            with self.subTest(row=y):
                for x in (20, 21, 22, 23) if y == 14 else (21, 22, 23):
                    here, there = land.fine[x, y], land.fine[x + 1, y]
                    np.testing.assert_allclose([row[-1] for row in here], [row[0] for row in there], atol=1e-6)
                self.assertEqual(land.fine[21, y][foot][0], 0)
        rows = np.array([[row[0] for row in land.crest[21 + k, 14]] for k in range(4)])
        width = (rows > 0).sum(1).tolist()
        self.assertEqual(width, sorted(width, reverse=True))
        self.assertGreater(width[0], width[3])
        self.assertAlmostEqual(land.stand(21.5, 14.75), 0.875, places=2)

    def test_slope_at_the_edge_of_the_scene(self):
        """What lies past the edge doesn't matter, nor does the far side of the scene."""
        for left, top in ((30, DEEP - 3), (WIDE - 4, 20), (30, 0), (0, 20)):

            def slope(_plan, marks, height, left=left, top=top):
                marks["exact"] = True
                marks["ramps"] = [[left + k, top + j, 1 - k / 4, 0.75 - k / 4] for k in range(4) for j in range(3)]
                if top == 0:
                    height[DEEP - 1][:] = [3] * WIDE

            with self.subTest(left=left, top=top):
                land = Terrain(self.scene(change=slope))
                rows = {y for _, y in land.fine if y in (top, top + 2) and (left, y) in land.fine}
                self.assertEqual(rows, {y for y, past in ((top, top - 1), (top + 2, top + 3)) if 0 <= past < DEEP})

    def test_slope_beside_higher_ground(self):
        """It's never bent up to the ground beside it. Where that's higher, upright rock closes the gap."""

        def slope(_plan, marks, height):
            marks["exact"] = True
            marks["ramps"] = [[24 + k, y, 1 - k / 4, 0.75 - k / 4] for k in range(4) for y in (20, 21, 22)]
            for x in range(24, 28):
                height[23][x], marks["ground"][23][x] = 0.6, "grass"

        scene = self.scene(change=slope)
        land = Terrain(scene)
        for k in range(4):
            for i in range(5):
                self.assertLessEqual(land.point(24 + k, 22, i, 4), 1 - k / 4 - i / 16 + 1e-6)
        corners, triangles = Ground(scene, land, Sheet(), (0, 0, WIDE, DEEP)).mesh.arrays()
        faces = corners[triangles.reshape(-1, 3)]
        wall = faces[(abs(faces[:, :, 2] - 23) < 0.001).all(1) & (faces[:, 0, 8] == SOLID)]
        self.assertGreater(len(wall), 0)
        self.assertTrue((wall[:, :, 0] >= 25).all())
        self.assertAlmostEqual(float(wall[:, :, 1].max()), 0.6, places=3)

    def test_slope_has_the_rock_of_the_cliff_at_its_top(self):
        """However long it is, and whatever other rock is nearer to its foot. Two slopes may meet at a peak."""
        ground = Ground.__new__(Ground)
        ground.sheet = SimpleNamespace(strips={0: 100, 1: 200})
        cliffs = {(9, 5): (1, "front"), (17, 5): (0, "front")}
        ramps = {(10 + k, 5): (1 - k / 6, 1 - (k + 1) / 6) for k in range(6)}
        ground.terrain = SimpleNamespace(cliffs=cliffs, ramps=ramps)
        self.assertEqual([ground.rock(x, 5) for x in range(10, 16)], [200] * 6)
        ground.terrain.ramps = {(10, 5): (0, 1), (11, 5): (1, 0)}
        self.assertIn(ground.rock(10, 5), (100, 200))

    def test_river_falls_from_a_hill(self):
        """A stream on a hill lies at the hill's height, and falls to the grass over its edge."""
        for what, name, kind in (("water", "River", 17), ("lava", "Lava", 42)):

            def stream(plan, marks, _height, what=what, name=name):
                cells = [cell(x, y, 0) for x in (14, 15) for y in range(10, 15)]
                plan["layers"].insert(2, dict(name=name, cells=cells))
                for x, y, *_ in cells:
                    marks["ground"][y][x] = "lava" if what == "lava" else "high water"
                marks["exact"], marks["falls"] = True, [dict(x=14, y=13, w=2, h=3, what=what)]

            with self.subTest(what):
                blocks = self.built(self.scene(change=stream), "ISLE")
                corners = np.frombuffer(blocks["VERT"], "f4").reshape(-1, 16)
                sheet = corners[corners[:, 8] == kind]
                self.assertAlmostEqual(float(sheet[:, 1].max()), 1, delta=0.05)
                self.assertAlmostEqual(float(sheet[:, 1].min()), 0, delta=0.05)
                level = corners[(corners[:, 8] == (41 if what == "lava" else 2)) & (corners[:, 1] > 0.5)]
                self.assertEqual({round(float(y), 2) for y in level[:, 1]}, {1})

    def test_healing_spring_has_a_raised_rim(self):
        """Its water lies level with the ground, on the grass and on the hill, and only the stones round it stand up."""
        for what, left, top, level in (("water", 24, 20, 0), ("high water", 13, 9, 1)):

            def spring(plan, marks, _height, what=what, left=left, top=top):
                squares = [(x, y) for x in range(left, left + 4) for y in range(top, top + 3)]
                pool = [(x, y) for x, y in squares if left < x < left + 3 and y == top + 1]
                cells = [cell(*q, 0 if q in pool else 3) for q in squares]
                plan["layers"].insert(2, dict(name="Healing spring", cells=cells))
                marks["exact"] = True
                for x, y in squares:
                    marks["ground"][y][x] = what

            with self.subTest(what):
                blocks = self.built(self.scene(change=spring), "ISLE")
                corners = np.frombuffer(blocks["VERT"], "f4").reshape(-1, 16)
                x, y, z, kind = corners[:, 0] - left, corners[:, 1] - level, corners[:, 2] - top, corners[:, 8]
                water = (kind == 2) & (x >= 1) & (x <= 3) & (z >= 1) & (z <= 2)
                self.assertTrue(water.any())
                self.assertAlmostEqual(float(np.abs(y[water]).max()), 0, places=2)
                stones = (kind == 0) & (x >= 0) & (x <= 4) & (z >= 0) & (z <= 3)
                self.assertAlmostEqual(float(y[stones].max()), 0.174, places=2)
                self.assertFalse((stones & (x > 1.01) & (x < 2.99) & (z > 1.01) & (z < 1.99)).any())

    def test_rim_follows_the_ground_under_it(self):
        """A pool of any shape, on a slope: each stone stands on the ground at its own place."""

        def spring(plan, marks, height):
            squares = [(x, y) for x in range(24, 29) for y in range(18, 23) if x < 26 or y < 20]
            plan["layers"].insert(2, dict(name="Healing spring", cells=[cell(*q, 3) for q in squares]))
            marks["exact"] = True
            for x, y in squares:
                marks["ground"][y][x] = "high water"
            for y in range(18, 23):
                for x in range(24, 30):
                    height[y][x] = (x - 24) * 0.1

        scene = self.scene(change=spring)
        terrain = Terrain(scene)
        corners = np.frombuffer(self.built(scene, "ISLE")["VERT"], "f4").reshape(-1, 16)
        rim = corners[(corners[:, 8] == 0) & (corners[:, 12] == corners[:, 14])]
        self.assertGreater(np.ptp(rim[:, 1]), 0.3)
        over = [y - terrain.at(x, z) for x, y, z in rim[:, :3]]
        self.assertAlmostEqual(min(over), 0.004, places=2)
        self.assertAlmostEqual(max(over), 0.174, places=2)

    def test_rim_of_partly_clear_stone_is_solid(self):
        """And a picture too wide for the sheet is named as such."""
        sheet, pixels = Sheet(), np.full((TILE, TILE, 4), (117, 141, 147, 200), "u1")
        raise_rim(Mesh(), sheet, pixels, (0, 0), {(0, 0): np.zeros((TILE + 1, TILE + 1))})
        self.assertEqual(np.asarray(sheet.image)[THINGS : THINGS + TILE, :TILE, 3].min(), 255)
        self.assertEqual(pixels[0, 0, 3], 200)
        with self.assertRaisesRegex(ValueError, "128 squares wide"):
            sheet.add(np.zeros((TILE, 129 * TILE, 4), "u1"))

    def test_a_map_has_only_its_own_falls(self):
        """A fall further off than the land round a map isn't built with it."""

        def fall(plan, marks, _height):
            plan["layers"].insert(2, dict(name="River", cells=[cell(x, y, 0) for x in (14, 15) for y in range(10, 15)]))
            marks["exact"], marks["falls"] = True, [dict(x=14, y=13, w=2, h=3, what="water")]

        scene = self.scene(change=fall)
        for left, falls in ((0, True), (20, False)):
            ground = Ground(scene, Terrain(scene), Sheet(), (left, 0, left + 20, DEEP))
            self.assertEqual((ground.mesh.arrays()[0][:, 8] == 17).any(), falls)

    def test_land_covers_the_deep_sea(self):
        def deep(plan, _marks, _height):
            plan["layers"].insert(
                1, dict(name="Deep sea", cells=[cell(x, y, 0) for x in range(WIDE) for y in range(DEEP)])
            )

        corners = np.frombuffer(self.built(self.scene(change=deep), "ISLE")["VERT"], "f4").reshape(-1, 16)
        sea = corners[corners[:, 8] == 19]
        self.assertTrue(len(sea))
        self.assertFalse(((sea[:, 0] > 3) & (sea[:, 0] < WIDE - 3) & (sea[:, 2] > 3) & (sea[:, 2] < DEEP - 3)).any())

    def test_edge_over_the_deep_sea_keeps_its_drawing(self):
        """On raised ground, the water under a half-clear edge gives way to plain ground, and the edge stays."""

        def coast(plan, marks, height):
            plan["layers"].insert(1, dict(name="Deep sea", cells=[cell(20, 20, 0)]))
            plan["layers"].insert(
                2, dict(name="Rock edges", cells=[[20, 20, 3, 7, 0], *(cell(x, 25, 3) for x in (5, 6))])
            )
            layer(plan, "Grass").remove(cell(20, 20, 1))
            marks["exact"], height[20][20] = True, 1

        scene = self.scene(change=coast)
        edge = np.array(scene.art[3])
        edge[:8, 112:], edge[8:, 112:] = (200, 40, 40, 255), 0
        scene.art[3] = Image.fromarray(edge)
        sheet = Sheet()
        x, y = Ground(scene, Terrain(scene), sheet, (0, 0, WIDE, DEEP)).look[20, 20][1:]
        self.assertEqual(sheet.image.getpixel((x + 8, y + 2)), (200, 40, 40, 255))

    def test_ground_squares_leave_the_fixed_ones_alone(self):
        class Plain:
            def tile(self, _key):
                return Image.new("RGBA", (16, 16), (255, 0, 0, 255))

        sheet, places = Sheet(), set()
        with self.assertRaisesRegex(ValueError, "more kinds of ground square"):
            for i in range(10000):
                places.add(sheet.square(Plain(), ((i,),)))
        self.assertFalse(places & {GLASS, LAMP, MOLTEN, SEAS, (SEAS[0] + 16, SEAS[1])})

    def test_two_row_cliff_looks_as_it_is_drawn(self):
        """The rock is its upper tile and then its lower one, without the dark line on the ground."""

        def pair(_plan, marks, _height):
            named = marks["cliff_tiles"]["cliffs.png"]
            named["5,0"], named["0,0"] = [f"front face 2 squares tall, row {k} from the top" for k in (1, 2)]

        def tiles(plan, marks, height):
            pair(plan, marks, height)
            for q in layer(plan, "Cliffs"):
                q[3] = 5 if q[1] < 14 else 0

        scene = self.scene(change=tiles)
        sheet = Sheet()
        Ground(scene, Terrain(scene), sheet, (0, 0, WIDE, DEEP))
        left = next(iter(sheet.strips.values()))
        rock = np.asarray(sheet.image)[:32, left : left + 16, :3]
        np.testing.assert_array_equal(rock[:16], scene.pixels((2, 5, 0))[..., :3])
        np.testing.assert_array_equal(rock[16:30], scene.pixels((2, 0, 0))[:14, :, :3])

    def test_cave_has_its_own_light(self):
        def cave(plan, marks, _height):
            layer(plan, "Sea").clear()
            layer(plan, "Grass")[:] = [cell(x, y, 1) for x in range(WIDE) for y in range(DEEP)]
            marks["ground"] = [["grass"] * WIDE for _ in range(DEEP)]
            for x, y, kind in ((10, 25, "high water"), (30, 20, "lava"), (31, 20, "lava")):
                marks["ground"][y][x] = kind
            plan["layers"].append(dict(name="Lava", cells=[cell(x, 20, 2) for x in (30, 31)]))
            marks["cave"], marks["exact"], marks["ways_out"] = True, True, [[5.5, 29.5]]

        blocks = self.built(self.scene(change=cave), "CAVE")
        meta = json.loads(blocks["META"])
        self.assertEqual((meta["cave"], meta["outdoor"], meta["lit"]), (True, False, True))
        lights = np.frombuffer(blocks["GLOW"], "f4").reshape(-1, 8)
        self.assertEqual(lights[:, 4:6].tolist(), [[29.5 * 6, 53.5 * 6], [55 * 6, 44.5 * 6], [34.5 * 6, 49.5 * 6]])

    def test_cave_can_have_lamps_and_be_darker(self):
        def cave(plan, marks, _height):
            layer(plan, "Sea").clear()
            layer(plan, "Grass")[:] = [cell(x, y, 1) for x in range(WIDE) for y in range(DEEP)]
            marks["ground"] = [["grass"] * WIDE for _ in range(DEEP)]
            marks |= dict(cave=True, exact=True, shade=[0.2, 0.18, 0.1], lamps=[[8.5, 6.4, 5, 3, 0.5, 0.4, 0.3]])

        blocks = self.built(self.scene(change=cave), "CAVE")
        self.assertEqual(json.loads(blocks["META"])["shade"], [0.2, 0.18, 0.1])
        lamp = np.frombuffer(blocks["GLOW"], "f4").tolist()
        np.testing.assert_allclose(lamp, [0.5, 0.4, 0.3, 1, 32.5 * 6, 30.4 * 6, 1.25, 0.75], rtol=1e-6)

    def test_map_names_what_its_mod_moves(self):
        scene = self.scene(change=lambda _plan, marks, _height: marks.update(moving=["lift"]))
        self.assertEqual(json.loads(self.built(scene, "ISLAND")["META"])["things"], ["lift"])

    def test_moving_thing_stands_in_its_square(self):
        mesh = Mesh()
        mesh.box((0, 0, 0), (2, 1, 1), (1, 1, 1))
        path = field.write_moving(self.folder, "lift", mesh, np.full((8, 32, 4), 255, "u1"))
        blocks = field.read(path)
        about = json.loads(blocks["META"])
        self.assertEqual(
            (path.parent.name, about["width"], about["height"], len(blocks["ARTS"])), ("things", 32, 8, 1024)
        )
        corners = np.frombuffer(blocks["VERT"], "f4").reshape(-1, 16)[:, :3]
        np.testing.assert_allclose(corners.min(0) + field.FEET, (0, 0, 0), atol=1e-6)
        np.testing.assert_allclose(corners.max(0) + field.FEET, (2, 1, 1), atol=1e-6)

    def test_moving_thing_needs_a_picture_and_name_the_mod_can_use(self):
        mesh = Mesh()
        mesh.box((0, 0, 0), (2, 1, 1), (1, 1, 1))
        for name, shape in (("lift", (8, 8, 3)), ("lift", (8, 511, 4)), ("lift", (511, 8, 4)), ("my lift", (8, 8, 4))):
            with self.subTest(name, shape=shape), self.assertRaises(ValueError):
                field.write_moving(self.folder, name, mesh, np.zeros(shape, "u1"))

    def test_every_wild_thing_can_be_drawn(self):
        """Each shape reaches the ground, shows only its own picture, and has faces the mod can light."""

        class OneCard:
            def read(self, count, *box):
                corners = np.zeros((3, 16), "f4")
                corners[:, :3], corners[:, 6], corners[:, 15] = [(0, 0, 0), (1, 0, 0), (0, 1, 0)], 1, 1
                return corners, np.arange(3, dtype="u4")

        for wide, high in ((16, 32), (32, 32), (48, 64), (80, 80)):
            picture = np.zeros((high, wide, 4), "u1")
            picture[:, : wide // 2], picture[:, wide // 2 :] = (150, 100, 60, 255), (60, 160, 70, 255)
            for name, make in wild.makers(OneCard()).items():
                if wide == 16 and name != "Dead tree":
                    continue
                with self.subTest(name, wide=wide):
                    worn, shapes = make(picture)
                    for corners, triangles in shapes:
                        a, b, c = np.moveaxis(corners[triangles.reshape(-1, 3), :3], 1, 0)
                        seen = np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-6  # a ball ends in a point
                        lit = corners[triangles.reshape(-1, 3)[seen], 5:8]
                        self.assertTrue(np.allclose(np.linalg.norm(lit, axis=2), 1, atol=0.01))
                        self.assertTrue(np.isfinite(corners).all())
                        self.assertLess(triangles.max(), len(corners))
                        self.assertLess(abs(corners[:, 1].min()), 0.95)
                        self.assertLessEqual(corners[:, 4].max(), worn.shape[0] / 16 + 0.01)

    def test_fruit_and_blossoms_hang_where_they_are_drawn(self):
        """Each spot of colour in a crown becomes one fruit or blossom, and leaves take its place in the picture."""
        trees = {"Great tree with yellow fruit": (236, 206, 34), "Tree with red fruit": (226, 48, 44)}
        trees["Tree with pink flowers"] = (255, 158, 206)
        make = wild.makers(None)
        for name, colour in trees.items():
            with self.subTest(name):
                bare = np.zeros((80, 80, 4), "u1")
                bare[:, :], bare[62:, 30:50] = (60, 160, 70, 255), (150, 100, 60, 255)
                sizes = []
                for spots in ((), ((20, 20),), ((20, 20), (40, 56))):
                    picture = bare.copy()
                    for y, x in spots:
                        picture[y - 2 : y + 2, x - 2 : x + 2, :3] = colour
                    worn, ((corners, _),) = make[name](picture)
                    self.assertFalse((worn[:60, :, :3] == colour).all(2).any())
                    sizes.append(len(corners))
                self.assertGreater(sizes[1], sizes[0])
                self.assertEqual(sizes[2] - sizes[1], sizes[1] - sizes[0])

    def test_plants_that_move_have_a_kind_that_does(self):
        """Flowers sway, lilies float, and fruit moves with the crown it hangs in. A trunk stands still."""
        picture = np.zeros((64, 48, 4), "u1")
        picture[:, :], picture[47:, 16:32], picture[8:16, 8:16] = (
            (60, 160, 70, 255),
            (150, 100, 60, 255),
            (220, 60, 60, 255),
        )
        kinds = {"Red flowers": {43}, "Snowy tree": {0, 44}, "Autumn tree": {0, 44}, "Water lilies": {45}}
        kinds["Lily pad with a flower"] = {45}
        hanging = {
            "Tree with red fruit": (220, 60, 60),
            "Great tree with yellow fruit": (236, 206, 34),
            "Tree with pink flowers": (255, 158, 206),
        }
        kinds.update(dict.fromkeys(hanging, {0, 1, 46}))
        make = wild.makers(None)
        for name, expected in kinds.items():
            with self.subTest(name):
                picture[8:16, 8:16, :3] = hanging.get(name, (220, 60, 60))
                _, ((corners, _),) = make[name](picture)
                self.assertEqual(set(corners[:, 8].astype(int).tolist()), expected)

    def test_fern_leaves_are_lit_from_root_to_tip(self):
        """Each leaf has the picture's greens and no soil: dark at its root, bright along its rib, one side shaded."""
        soil, dark, deep, light, bright = (152, 128, 88), (24, 48, 24), (72, 112, 64), (112, 160, 72), (160, 200, 88)
        picture = np.zeros((16, 16, 4), "u1")
        for row, colour in enumerate((soil, soil, dark, dark, dark, deep, deep, deep, light, light, bright, bright)):
            picture[row + 2, 2:14] = *colour, 255
        for name in ("Fern", "Forest fern"):
            with self.subTest(name):
                worn, [(corners, _)] = wild.makers(None)[name](picture)
                rows = [list(map(tuple, worn[row, (0, 1, 8, 9), :3].tolist())) for row in (15, 10, 7, 3)]
                self.assertEqual(rows[:2], [[dark] * 4, [light, deep, deep, dark]])
                self.assertEqual(rows[2:], [[bright, light, light, dark], [bright, light, deep, deep]])
                self.assertTrue((worn[..., 3] == 255).all() and (corners[:, 8] == FAN).all())
                x, y = (corners[:, 3:5] * TILE).astype(int).T
                far = np.hypot(corners[:, 0], corners[:, 2])
                columns = {}  # by place, away from the root, where opposite leaves share corners
                for place, column in zip(corners[far > 0.15, :3].tolist(), x[far > 0.15].tolist(), strict=True):
                    columns.setdefault(tuple(place), set()).add(column)
                self.assertEqual(
                    set(map(frozenset, columns.values())), {frozenset({0, 8}), frozenset({1}), frozenset({9})}
                )
                rib = np.isin(x, (0, 8)) & (np.arange(len(x)) < 8 * 6 * 4)  # of the eight long leaves
                along = sorted(set(zip(far[rib].round(3).tolist(), y[rib].tolist(), strict=True)))
                self.assertEqual([row for _, row in along], [15, 11, 7, 3])
        with self.assertRaisesRegex(ValueError, "no green"):
            make = wild.makers(None)["Fern"]
            make(np.full((16, 16, 4), (152, 128, 88, 255), "u1"))

    def test_crowns_are_shallow_over_wood_that_shows(self):
        """A crown isn't as deep as it's wide, stays above the wood, and has limbs that reach out in front of it."""
        picture = np.full((64, 48, 4), (90, 180, 70, 255), "u1")
        picture[42:] = 130, 100, 60, 255
        for name, highest, deepest, reach in (
            ("Flat-topped tree", 0.35, 0.75, 1.8),
            ("Giant rooted tree", 0.85, 0.8, 2.2),
            ("Tree standing in water", 0.85, 0.8, 2.2),
        ):
            with self.subTest(name):
                _, [(corners, faces)] = wild.makers(None)[name](picture)
                corners = corners[np.unique(faces)]
                leaves = np.isin(corners[:, 8], (LEAF, CROWN))
                crown, wood = corners[leaves & (corners[:, 1] > 1)], corners[corners[:, 8] == SOLID]
                wide, high, deep = np.ptp(crown[:, :3], axis=0)
                self.assertTrue(high < highest * wide and deep < deepest * wide)
                self.assertGreater(crown[:, 1].min(), 1.4)
                limbs = wood[wood[:, 1] > 1.9]
                self.assertTrue(len(limbs) and np.ptp(limbs[:, 0]) > reach)
                self.assertTrue((limbs[abs(limbs[:, 0]) > 0.8, 2] > 0).all())
                if name == "Flat-topped tree":
                    y, z = crown[:, 1], crown[:, 2]
                    self.assertEqual((np.diff(np.sort(limbs[:, 0])) > 0.2).sum(), 3, "four limbs")
                    self.assertGreater(z[y < 2.35].mean(), z[y > 2.65].mean() + 0.15, "the lower shelf is nearer")
                    self.assertTrue((crown[:, 8] == CROWN).all())

    def test_shallower_crown_turns_its_faces(self):
        """A face still looks straight out of its own plane once the crown is less deep."""
        flat = Mesh()
        flat.tri(((0, 0, 0), (1, 0, 0), (0, 1, 1)), (1, 1, 1))
        [corners] = wild.shallower(flat, 0.5).corners
        a, b, c = corners[:, :3]
        across, facing = np.cross(b - a, c - a), corners[0, 5:8]
        self.assertAlmostEqual(abs(float(facing @ across)) / float(np.linalg.norm(across)), 1, places=5)
        self.assertAlmostEqual(float(np.linalg.norm(facing)), 1, places=5)

    def test_limbs_in_front_of_leaves_are_not_leaves(self):
        """The brown of limbs drawn over a crown stays off its leaves, but an autumn crown keeps its colours."""
        green, brown = (90, 180, 70), (130, 100, 60)
        picture = np.full((64, 48, 4), (*green, 255), "u1")
        picture[34:43, 4:12, :3] = picture[43:, :, :3] = brown
        make = wild.makers(None)["Giant rooted tree"]
        self.assertTrue((make(picture)[0][:64, :, :3] == green).all())
        picture[:43, :, :3] = brown
        self.assertTrue((make(picture)[0][:64, :, :3] == brown).all())

    def test_shell_is_a_ribbed_fan_with_ears(self):
        """It's flat, widest near its front, narrow at its neck, wide again at its two ears, and ribbed."""
        picture = np.full((16, 16, 4), 150, "u1")
        for name in ("Green shell", "Red shell"):
            with self.subTest(name):
                _, [(corners, _)] = wild.makers(None)[name](picture)
                x, y, z = corners[:, :3].T
                spans = ((-0.6, -0.4), (-0.39, -0.3), (0, 0.4))
                ears, neck, fan = (x[(z > low) & (z < high)] for low, high in spans)
                self.assertAlmostEqual(ears.min(), -ears.max(), places=5)
                self.assertTrue(neck.max() < 0.7 * ears.max() and ears.max() < fan.max() < 0.5)
                row = np.isclose(z, -0.044)  # one straight row across the fan
                heights = y[row][np.unique(x[row].round(3), return_index=True)[1]]
                self.assertGreater(np.count_nonzero(np.diff(np.sign(np.diff(heights)))), 5)
                self.assertTrue(y.min() == 0 and y.max() < 0.35)

    def test_shell_has_no_hole_at_its_hinge(self):
        """From the game's camera, every point round the middle of the hinge has a face of the shell over it."""
        v, triangles = wild.scallop().arrays()
        seen = np.stack([v[:, 0], v[:, 1] * CAMERA[0] + v[:, 2] * CAMERA[1]], 1)[triangles.reshape(-1, 3)]
        a, b, c = np.moveaxis(seen, 1, 0)

        def side(p, q, at):
            return (q[:, 0] - p[:, 0]) * (at[1] - p[:, 1]) - (q[:, 1] - p[:, 1]) * (at[0] - p[:, 0])

        for x, up in itertools.product(np.linspace(-0.15, 0.15, 31), np.linspace(0.2, 0.4, 41)):
            turns = np.stack([side(a, b, (x, up)), side(b, c, (x, up)), side(c, a, (x, up))])
            self.assertTrue(((turns >= -1e-9).all(0) | (turns <= 1e-9).all(0)).any(), (x, up))

    def test_beach_finds_leave_the_sand_behind(self):
        """A shell wears its own colours, not the sand round it, and one in other colours is worn whole."""
        sand, green, grey = (184, 176, 152, 255), (144, 216, 200, 255), (90, 90, 90, 255)
        make = wild.makers(None)["Green shell"]
        for shell in (green, grey):
            picture = np.zeros((16, 16, 4), "u1")
            picture[2:14, 2:14], picture[4:11, 4:12] = sand, shell
            worn = make(picture)[0]
            self.assertEqual(tuple(worn[7, 8]), shell)
            self.assertEqual(tuple(worn[12, 8]) == sand, shell == grey)

    def test_tree_with_a_part_missing_is_named(self):
        """Each picture is two tiles by two: the tree has only its upper row, and the palm only brown at its foot."""
        parts = {"Leafy tree": [cell(x, 20, 3) for x in (25, 26)], "Tall palm": [cell(x, 21, 2) for x in (25, 26)]}
        for tree, cells in parts.items():

            def only(plan, _marks, _height, cells=cells):
                layer(plan, "Rocks")[:] = cells

            message = f"{tree} at 25, 20 can't be shaped: pixel rows"
            with self.subTest(tree), self.assertRaisesRegex(ValueError, message):
                self.built(self.scene(thing(tree, "tree", 25, 20), change=only), "ISLE")

    def test_unknown_thing_is_named(self):
        with self.assertRaisesRegex(ValueError, "Windmill"):
            self.built(self.scene(thing("Windmill", "prop", 25, 20)), "ISLE")


if __name__ == "__main__":
    unittest.main()

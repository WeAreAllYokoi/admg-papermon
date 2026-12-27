# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""Lays a map's ground: flat squares, cliffs, stairs and the sea round it, wearing the tiles of its scene."""

import collections
import itertools

import numpy as np

from falls import pour
from mesh import DEEP, GROUND, ICE, LAVA, SOLID, WATER, WHITE, Mesh, rgb, unit
from rims import raise_rim
from sheet import MOLTEN, ROCK, SEAS, SIZE, TILE, part
from terrain import BEHIND, POINTS, UP, place_of

# The layers that make up the ground. They're drawn in the scene's own order.
LAYERS = {
    "Sea",
    "Sand",
    "Grass",
    "Dark grass",
    "Snow",
    "Rock ground",
    "Rock edges",
    "Paths",
    "Paving",
    "Road",
    "Garden paths",
    "Trails",
    "Jungle floor",
    "Red rock",
    "River",
    "Healing spring",
    "Lava",
    "Deep sea",
    "Desert sand",
    "Dry earth",
    "Tan earth",
    "Ice",
}
SHOWN = {
    "dirt": "Paths",
    "sand": "Sand",
    "snow": "Snow",
    "dark grass": "Dark grass",
    "desert sand": "Desert sand",
    "dry earth": "Dry earth",
    "tan earth": "Tan earth",
}  # which layer draws a kind of ground
DAMP = np.array((1.08, 1.0, 0.92))  # takes some of the blue of a cave's light off grey rock
KINDS = {"Grass": "grass", **{layer: kind for kind, layer in SHOWN.items()}}  # and which kind a layer draws
NOT_GROUND = {"Cliffs", "Shadows"}  # used elsewhere, and left out: the light casts its own shadows
FEET = 0.5, 0.78  # where in its square a character at rest has its feet, as the renderer places it
CORNERS = (0, 0), (1, 0), (1, 1), (0, 1)
FAR = 400  # how far the sea goes on past a map
STEPS, LIP = 5, 0.15  # steps in one square of stairs, and how much of each is its tread
GENTLE = 0.35  # how much of its tilt a slope is lit with, so that it goes with the ground it joins
# What rock gains in the shade, whose light is blue: brown rock would turn grey, and grey rock navy
BROWN, GREY = np.array((0.45, 0.08, -0.45)), np.array((0.2, 0.06, -0.1))
TURF, EARTH = rgb(96, 158, 66), rgb(118, 76, 44)  # what closes a small gap and a large one


class Ground:
    """`box` is the part of the scene that's built: left, top, right, bottom, in squares, the last two not included."""

    def __init__(self, scene, terrain, sheet, box):
        self.scene, self.terrain, self.sheet, self.box = scene, terrain, sheet, box
        known = {*LAYERS, *NOT_GROUND, *(o["layer"] for o in scene.things)}
        unknown = {n for n, tiles in scene.layers.items() if tiles} - known
        if unknown:
            raise ValueError(
                f"The layers {sorted(unknown)} aren't known. If they're ground, add them to LAYERS in ground.py."
            )
        self.order = [n for n, tiles in scene.layers.items() if n in LAYERS and tiles]
        self.plain = {n: scene.common(n)[0] for n in self.order}
        self.names = scene.marks["cliff_tiles"]
        self.mesh, self.heights = Mesh(), []
        # Of each rock: how much more light its crest catches, and how much redder than blue it is
        self.shine, self.warm = {}, {}
        # Where the mod's light comes from, seen from above: from behind in a cave, from the front outdoors, always left
        self.sun = unit(np.array((-1.14, 0, -0.69) if scene.marks["cave"] else (-0.84, 0, 0.48), float))
        # The tiles that are rock, and what the ground at each place on the sheet is multiplied by
        self.rocks = {t for n in ("Rock ground", "Rock edges", "Cliffs") for t in scene.layers.get(n, {}).values()}
        self.tones = {}
        self.sea = sheet.square(scene, (self.plain["Sea"],)) if "Sea" in self.plain else None
        if "Deep sea" in self.plain:
            for i, name in enumerate(("Sea", "Deep sea")):
                sheet.image.paste(scene.tile(self.plain[name]), (SEAS[0] + TILE * i, SEAS[1]))
        if "Lava" in self.plain:
            # not the most used tile, which in a narrow stream has the bank on it, but the one that's hottest all over
            self.plain["Lava"] = max(scene.common("Lava"), key=lambda key: _heat(scene.pixels(key)))
            sheet.image.paste(scene.tile(self.plain["Lava"]), MOLTEN)
        self.streams = {
            (fall["x"] + i, fall["y"] + j): fall["what"]
            for fall in scene.marks["falls"]
            for i in range(fall["w"])
            for j in range(fall["h"] - 1)
        }
        self.look = {q: self._look(*q) for q in self._squares()}
        self.behind = {q: k for q in terrain.cliffs if self._built(*q) and (k := self._behind(*q))}
        self._draw_rock()
        self._lay_flat()
        self._lay_cliffs()
        self._close_gaps()
        for (x, y), way in terrain.stairs.items():
            if self._built(x, y):
                Stairs(self, x, y, way).build()
        for fall in scene.marks["falls"]:
            if any(self._built(fall["x"] + i, fall["y"] + j) for i in range(fall["w"]) for j in range(fall["h"])):
                pour(self.mesh, terrain, fall)
        for pool in scene.pools("Healing spring"):
            self._raise_rim(pool)
        if self.sea:
            self._lay_sea()
        self._note_heights()

    def _built(self, x, y):
        left, top, right, bottom = self.box
        return left <= x < right and top <= y < bottom

    def _squares(self):
        left, top, right, bottom = self.box
        for y in range(max(top, 0), min(bottom, self.terrain.deep)):
            for x in range(max(left, 0), min(right, self.terrain.wide)):
                yield x, y

    def _look(self, x, y):
        """A square's kind and its place on the sheet."""
        names = [n for n in self.order if (x, y) in self.scene.layers[n]]
        stack = tuple(self.scene.layers[n][x, y] for n in names)
        terrain = self.terrain
        if not stack:
            raise ValueError(f"No ground layer has a tile at {x}, {y}.")
        if names[-1] == "Deep sea":
            return DEEP, *SEAS
        if kind := {"high water": WATER, "lava": LAVA, "ice": ICE}.get(self.scene.ground[y][x]):
            return kind, *self._square(stack)
        if self.sea and self._blue(stack) and not terrain.wet[y, x] and terrain.height[y, x] > 0.3:
            # An edge drawn over the sea, on ground above it: that ground's own plain square instead of the water
            dry = [n for n in names if n not in ("Sea", "Deep sea")]
            under = self.plain[dry[-1] if dry else "Grass" if "Grass" in self.plain else self.order[-1]]
            stack = (under, *(self.scene.layers[n][x, y] for n in dry))
            if self._blue(stack):
                stack = (under,)
        return WATER if self._blue(stack) else GROUND, *self._square(stack)

    def _blue(self, stack):
        if any("snow" in self.scene.file(key) for key in stack):
            return False
        whole = np.zeros((TILE, TILE, 3), int)
        for key in stack:
            p = self.scene.pixels(key).astype(int)
            whole = np.where(p[..., 3:] > 127, p[..., :3], whole)
        red, green, blue = np.moveaxis(whole, 2, 0)
        return bool(((blue > red + 60) & (blue > green + 10)).any())

    def _behind(self, x, y):
        """
        What a cliff square shows on its flat parts: the ground behind it, as the art has a strip of it along the edge,
        or its own if what's behind is higher or lower.
        """
        tile = self.scene.layer("Cliffs").get((x, y))
        if tile and self._name(tile) == "floor":
            return self._square((tile,))
        a, b = BEHIND.get(self.terrain.cliffs[x, y][1], (0, 0))
        beside = [(x + k * a, y + k * b) for k in (1, 2) if a or b]
        beside = [q for q in beside if self.terrain.inside(*q) and q not in self.terrain.cliffs]
        height = self.terrain.height
        if beside and abs(height[beside[0][1], beside[0][0]] - height[y, x]) > 0.6:
            beside = [(x, y)]  # what's behind it belongs to the next hill, or lies below: this square's own ground
        key = self._plain_ground(*beside[0]) if beside else None
        if not beside and tile and (own := self.scene.file(tile)).endswith("_cliffs.png"):
            # The lower rows of a tall face: that rock's own floor, never the grass far below
            floor = own.replace("_cliffs", "_floor")
            key = next((k for k in self.scene.common("Rock ground") if self.scene.file(k) == floor), None)
        return self._square((key,)) if key else None

    def _plain_ground(self, x, y):
        kind, rock = self.scene.ground[y][x], self.scene.layer("Rock ground")
        if (x, y) in rock and "edge" not in self.scene.file(rock[x, y]):
            return rock[x, y]
        if "rock" in kind:
            same = [q for q in rock if self.scene.ground[q[1]][q[0]] == kind]
            return collections.Counter(rock[q] for q in same).most_common(1)[0][0] if same else None
        return self.plain.get(SHOWN.get(kind))

    def _name(self, key):
        return self.names.get(self.scene.file(key), {}).get(f"{key[1]},{key[2]}")

    def _draw_rock(self):
        """A strip of each cliff sheet's rock, from its light lip down."""
        here = {t for q, t in self.scene.layer("Cliffs").items() if self._built(*q)}
        for number in sorted({key[0] for key in here}):
            tiles, shine = collections.Counter(t for t in self.scene.layer("Cliffs").values() if t[0] == number), 1
            named = {self._name(t): t for t, _ in reversed(tiles.most_common())}
            tall = [named.get(f"front face 3 squares tall, row {k} from the top, middle") for k in (1, 2)]
            if all(tall):  # its own tall face
                rows = [self.scene.pixels(t) for t in tall]
                strip = np.concatenate([rows[0]] + [rows[1]] * (ROCK - 1))
                strip[..., 3] = 255
            elif all(pair := [named.get(f"front face 2 squares tall, row {k} from the top") for k in (1, 2)]):
                strip, shine = as_drawn(*(self.scene.pixels(t) for t in pair)), 0.1
            else:
                names = [(self._name(t) or "", t) for t, _ in tiles.most_common()]
                face = [t for name, t in names if "front face" in name] or [
                    t for name, t in names if place_of(name or None)
                ]
                if not face:
                    continue
                strip = drawn_out(self.scene.pixels(face[0]))
            self.sheet.strip(number, strip)
            self.shine[self.sheet.strips[number]] = shine
            shown = strip.reshape(-1, 4)[:, :3].astype(float)
            red, _, blue = shown.mean(0)
            self.warm[self.sheet.strips[number]] = max(0, 1 - blue / red)

    def rock(self, x, y):
        """Where on the sheet the rock of the cliff at a square is, or of the nearest one."""
        cliffs, strips = self.terrain.cliffs, self.sheet.strips
        if (x, y) in self.terrain.ramps:  # a slope has the rock of the cliff at its top, which can be far off
            left, right = self.terrain.ramps[x, y]
            while (x, y) in self.terrain.ramps:
                x += 1 if right > left else -1
        for far in range(4):
            around = itertools.product(range(x - far, x + far + 1), range(y - far, y + far + 1))
            near = collections.Counter(cliffs[q][0] for q in around if q in cliffs and cliffs[q][0] in strips)
            if near:
                return strips[near.most_common(1)[0][0]]
        if not strips:
            raise ValueError(
                f"The ground drops at {x}, {y}, and no cliff tile with a name in cliff_tiles gives its rock."
            )
        return next(iter(strips.values()))

    def _lay_flat(self):
        """Every square with no drop beside it, all at once."""
        terrain = self.terrain
        flat = [q for q in self.look if q not in terrain.fine and q not in terrain.stairs]
        at, look = np.array(flat), np.array([self.look[q] for q in flat])
        tall = np.array([(terrain.height[y, x],) * 4 if terrain.wet[y, x] else terrain.corners[y][x] for x, y in flat])
        across = (tall[:, 1] - tall[:, 0] + tall[:, 3] - tall[:, 2]) / 2
        down = (tall[:, 2] - tall[:, 0] + tall[:, 3] - tall[:, 1]) / 2
        gentle = np.array([GENTLE if q in terrain.ramps else 1 for q in flat])
        across, down = across * gentle, down * gentle
        up = 1 / np.sqrt(across * across + down * down + 1)
        a = np.zeros((len(flat), 4, 16), "f4")
        for n, (i, j) in enumerate(CORNERS):
            a[:, n, 0], a[:, n, 1], a[:, n, 2] = at[:, 0] + i, tall[:, j * 2 + i], at[:, 1] + j
            a[:, n, 3:5] = (look[:, 1:] + (TILE * i, TILE * j)) / SIZE
        a[:, :, 5:8] = np.stack([-across * up, up, -down * up], 1)[:, None]
        a[:, :, 8], a[:, :, 9:12] = look[:, :1], np.array([self._tone(self.look[q]) for q in flat])[:, None]
        a[:, :, 12:16] = np.concatenate([look[:, 1:] / SIZE, (look[:, 1:] + TILE) / SIZE], 1)[:, None]
        order = np.arange(len(flat), dtype="u4")[:, None] * 4 + np.array([0, 1, 2, 0, 2, 3], "u4")
        self.mesh.join(a.reshape(-1, 16), order.ravel())

    def _lay_cliffs(self):
        """The squares beside a drop: level parts wear the ground, the rest wears rock and is lit as one round face."""
        faces, smooth, ramps = [], collections.defaultdict(lambda: np.zeros(3)), self.terrain.ramps
        for (x, y), rows in self.terrain.fine.items():
            if not self._built(x, y) or (x, y) in self.terrain.stairs:
                continue
            for j, i in itertools.product(range(POINTS), range(POINTS)):
                points = [
                    np.array((x + (i + c) / POINTS, rows[j + d][i + c], y + (j + d) / POINTS)) for c, d in CORNERS
                ]
                n = np.cross(points[3] - points[1], points[2] - points[0])
                n = n if n[1] > 0 else -n
                tall = [p[1] for p in points]
                crest = [self.terrain.crest[x, y][j + d][i + c] for c, d in CORNERS]
                # beside a slope there's no rock past the crest, nor at the foot, where it's nearly level
                high = max(max(row[k] for row in rows) - min(row[k] for row in rows) for k in (i, i + 1))
                bare = (x, y) in ramps and (max(crest) < 0.01 or high < 0.12)
                if bare or max(tall) - min(tall) <= 0.02:
                    self._lay_level(x, y, points)
                    n = n * 4
                else:
                    faces.append((x, y, points, crest))
                for p in points:
                    smooth[_spot(p)] += n
        for face in faces:
            self._lay_rock(*face, smooth)

    def _lay_level(self, x, y, points):
        kind, u, v = self.look[x, y]
        if what := self.streams.get((x, y)):
            kind = LAVA if what == "lava" else WATER
            stack = (self.scene.layers[n][x, y] for n in self.order if (x, y) in self.scene.layers[n])
            u, v = self.sheet.square(self.scene, tuple(stack))
            uv = [((u + (p[0] - x) * TILE) / SIZE[0], (v + (p[2] - y) * TILE) / SIZE[1]) for p in points]
            self.mesh.add(points, (0, 1, 0), kind, WHITE, uv, part(u, v))
            return
        if points[0][1] < self.terrain.height[y, x] - 0.3 and (x, y) in self.terrain.outside:
            kind, u, v = self._below(x, y)
        else:
            u, v = self.behind.get((x, y), (u, v))
            kind = GROUND if kind in (WATER, DEEP) else kind
        uv = [((u + (p[0] - x) * TILE) / SIZE[0], (v + (p[2] - y) * TILE) / SIZE[1]) for p in points]
        left, right = self.terrain.ramps.get((x, y), (0, 0))
        up = unit(np.array(((left - right) * GENTLE, 1, 0)))
        self.mesh.add(points, up, kind, self._tone((kind, u, v)), uv, part(u, v))

    def _tone(self, look):
        """What a place on the sheet is multiplied by when it's ground."""
        kind, *place = look
        return self.tones.get(tuple(place), WHITE) if kind == GROUND else WHITE  # the deep sea has none

    def _square(self, stack):
        """Where a stack of tiles is on the sheet. Bluish rock in a cave is toned, if it's what lies on top."""
        place, top = self.sheet.square(self.scene, stack), stack[-1]
        if place not in self.tones:
            art = self.scene.pixels(top).reshape(-1, 4).astype(float)
            red, _, blue = art[art[:, 3] > 0][:, :3].mean(0) if art[:, 3].any() else (1, 0, 0)
            damp = self.scene.marks["cave"] and top in self.rocks and blue >= red
            self.tones[place] = DAMP if damp else WHITE
        return place

    def rock_tone(self, strip):
        """The same for the rock of a cliff: `warm` is 0 where it's at least as blue as it's red."""
        return DAMP if self.scene.marks["cave"] and not self.warm[strip] else WHITE

    def _below(self, x, y):
        """
        What lies at the foot of a square's rounded corner: plain ground if there's a tile for it, or else the lower
        square as it's drawn.
        """
        a, b = self.terrain.outside[x, y]
        around = {q: self.scene.ground[q[1]][q[0]] for q in ((a, b), (a, y), (x, b))}
        # Where several kinds of ground meet, it's the one that's drawn under the cliff
        drawn = [n for n in self.order if (x, y) in self.scene.layers[n] and KINDS.get(n) in around.values()]
        keys = [self.plain[n] for n in drawn[-1:]] or [
            self.plain.get("Grass") if kind == "grass" else self._plain_ground(*q) for q, kind in around.items()
        ]
        if key := next(filter(None, keys), None):
            return GROUND, *self._square((key,))
        return self.look.get((a, b)) or self._look(a, b)

    def _lay_rock(self, x, y, points, crest, smooth):
        strip, tall = self.rock(x, y), [p[1] for p in points]
        turned = abs(tall[1] + tall[2] - tall[0] - tall[3]) > abs(tall[2] + tall[3] - tall[0] - tall[1])
        along = 2 if turned and (x, y) not in self.terrain.ramps else 0
        start = y if along else x
        if abs(tall[0] - tall[2]) > abs(tall[1] - tall[3]):
            # A face is cut in two from its first corner: turned, the cut follows the slope's edge and leaves no teeth
            points, crest = points[1:] + points[:1], crest[1:] + crest[:1]
        level = [half for half in ((0, 1, 2), (0, 2, 3)) if np.ptp([points[k][1] for k in half]) <= 0.02]
        ends = [np.min(self.terrain.fine[x, y]), np.max(self.terrain.fine[x, y])]
        if low := self.terrain.outside.get((x, y)):  # a corner's foot can stand on a ledge, above the square's lowest
            ends.append(self.terrain.height[low[1], low[0]])
        if level and min(abs(points[level[0][0]][1] - end) for end in ends) <= 0.05:
            # half of it is the ground at the slope's foot or on its top
            self._lay_level(x, y, [points[k] for k in level[0]])
            slope = (0, 2, 3) if level[0] == (0, 1, 2) else (0, 1, 2)
            points, crest = [points[k] for k in slope], [crest[k] for k in slope]
        uv = [
            ((strip + (p[along] - start) * TILE) / SIZE[0], min(e * TILE, ROCK * TILE - 1) / SIZE[1])
            for p, e in zip(points, crest, strict=True)
        ]
        self.mesh.add(points, (0, 1, 0), SOLID, WHITE, uv, part(strip, 0, TILE, ROCK * TILE))
        for corner, p, e in zip(self.mesh.corners[-1], points, crest, strict=True):
            corner[5:8] = facing = unit(smooth[_spot(p)])
            # The crest catches the light
            corner[9:12] = np.array((0.93, 0.97, 1.02)) + self.shine[strip] * np.array((0.26, 0.32, 0.38)) * max(
                0, 1 - abs(e - 0.3) / 0.5
            )
            # a back edge is only seen from above: the line drawn along its rim tells the levels apart
            rim = np.clip((-facing[2] - 0.3) / 0.3, 0, 1) * np.clip(1.6 - e / 0.5, 0, 1)
            corner[9:12] *= 1 - 0.6 * rim
            steep = np.clip(np.hypot(facing[0], facing[2]) / 0.6, 0, 1)
            if warm := self.warm[strip]:
                # East and north sides are always in the shade, and the others are when something stands before them
                corner[9:12] *= 1 + max(np.clip(facing[0] / 0.6, 0, 1), 0.5 * steep) * warm * BROWN
            else:  # its own colour in the sun, so only the sides that face away from it
                toward = facing @ self.sun / max(np.hypot(facing[0], facing[2]), 0.001)
                corner[9:12] *= 1 + steep * np.clip(1 - 2 * toward, 0, 1) * GREY
            corner[9:12] *= self.rock_tone(strip)

    def _raise_rim(self, pool):
        """The stones round a pool, which is a dictionary of its squares and their tiles."""
        pool = {q: key for q, key in pool.items() if self.terrain.inside(*q)}
        if any(self._built(*q) for q in pool):
            left, top = np.min(list(pool), 0).tolist()
            wide, deep = (np.max(list(pool), 0) + 1 - (left, top)).tolist()
            picture, floors = np.zeros((deep * TILE, wide * TILE, 4), "u1"), {}
            for (x, y), key in pool.items():
                i, j = x - left, y - top
                picture[j * TILE : (j + 1) * TILE, i * TILE : (i + 1) * TILE] = self.scene.pixels(key)
                floors[i, j] = self.terrain.floor(x, y, TILE)
            raise_rim(self.mesh, self.sheet, picture, (left, top), floors)

    def _close_gaps(self):
        """Wherever two squares don't meet, rock closes the gap."""
        t = self.terrain
        for x, y in self.look:
            for q, edge in (((x + 1, y), "e"), ((x, y + 1), "s")):
                if q not in self.look or (x, y) in t.stairs or q in t.stairs or (t.wet[y, x] and t.wet[q[1], q[0]]):
                    continue
                points = [(POINTS, k) if edge == "e" else (k, POINTS) for k in range(POINTS + 1)]
                here = [t.point(x, y, i, j) for i, j in points]
                there = [
                    t.point(*q, i % POINTS if edge == "e" else i, j if edge == "e" else j % POINTS) for i, j in points
                ]
                self._close(x, y, edge, here, there)

    def _close(self, x, y, edge, here, there):
        for k in range(POINTS):
            gap = max(abs(here[k] - there[k]), abs(here[k + 1] - there[k + 1]))
            beside = (x + 1, y) if edge == "e" else (x, y + 1)
            if gap > 0.02 and ((x, y) in self.terrain.ramps or beside in self.terrain.ramps):
                self._wall(x, y, edge, (k, k + 1), here, there)
                continue
            if gap > 0.02:
                a, b = k / POINTS, (k + 1) / POINTS
                ends = ((a, here[k]), (b, here[k + 1]), (b, there[k + 1]), (a, there[k]))
                face = [(x + 1, v, y + c) if edge == "e" else (x + c, v, y + 1) for c, v in ends]
                self.mesh.quad(face, TURF if gap < 0.3 else EARTH)

    def _wall(self, x, y, edge, ends, here, there):
        """Upright rock where a slope and the square beside it don't meet."""
        strip, face, uv = self.rock(x, y), [], []
        for k, row in ((ends[0], 0), (ends[1], 0), (ends[1], 1), (ends[0], 1)):
            high, low = max(here[k], there[k]), min(here[k], there[k])
            v, c = low if row else high, k / POINTS
            face.append((x + 1, v, y + c) if edge == "e" else (x + c, v, y + 1))
            uv.append(((strip + c * TILE) / SIZE[0], min((high - v + 0.35) * TILE, ROCK * TILE - 1) / SIZE[1]))
        toward = 1 if here[ends[0]] + here[ends[1]] > there[ends[0]] + there[ends[1]] else -1
        facing = (toward, 0.2, 0) if edge == "e" else (0, 0.2, toward)
        self.mesh.add(
            face, unit(np.array(facing, float)), SOLID, self.rock_tone(strip), uv, part(strip, 0, TILE, ROCK * TILE)
        )

    def _lay_sea(self):
        """The sea past the scene's own edge, square by square inside the box and then plain."""
        left, top, right, bottom = self.box
        uv = [((self.sea[0] + TILE * i) / SIZE[0], (self.sea[1] + TILE * j) / SIZE[1]) for i, j in CORNERS]
        middle = [((self.sea[0] + 8) / SIZE[0], (self.sea[1] + 8) / SIZE[1])] * 4
        for y, x in itertools.product(range(top, bottom), range(left, right)):
            if (x, y) not in self.look:
                self._water((x, y, x + 1, y + 1), uv)
        if top < 0:
            self._water((left - FAR, top - FAR, right + FAR, top), middle)
        if bottom > self.terrain.deep:
            self._water((left - FAR, bottom, right + FAR, bottom + FAR), middle)
        if left < 0:
            self._water((left - FAR, top, left, bottom), middle)
        if right > self.terrain.wide:
            self._water((right, top, right + FAR, bottom), middle)

    def _water(self, box, uv):
        a, b, c, d = box
        self.mesh.add([(a, 0, b), (c, 0, b), (c, 0, d), (a, 0, d)], (0, 1, 0), WATER, WHITE, uv, part(*self.sea))

    def _note_heights(self):
        """
        How high a character stands on its way to the next square east and the next one south, in sixteenths. Squares
        where that is 0 all along are left out.
        """
        t, (u, v) = self.terrain, FEET
        for x, y in self.look:
            east = [t.stand(x + u + k / 16, y + v) for k in range(16)]
            south = [t.stand(x + u, y + v + k / 16) for k in range(16)]
            if max(*east, *south) > 0.001:
                self.heights += [x, y, *east, *south]


class Stairs:
    """One square of stairs: light treads and dark risers in the colours of its tile, with a board on each side."""

    def __init__(self, ground, x, y, way):
        self.ground, self.x, self.y, self.way = ground, x, y, way
        self.mesh, self.terrain = ground.mesh, ground.terrain
        self.back = UP[way]
        pixels = ground.scene.pixels(ground.scene.layers["Cliffs"][x, y]).reshape(-1, 4).astype(float)
        pixels = pixels[pixels[:, 3] > 0][:, :3]
        pixels = pixels[np.argsort(pixels.sum(1))]
        self.tread, self.riser = pixels[int(len(pixels) * 0.88)] / 255, pixels[int(len(pixels) * 0.4)] / 255
        self.high, self.low = self.terrain.flights[x, y]
        self.foot = min(self.high, self.low) - 0.3

    def build(self):
        if (self.x + self.back[0], self.y + self.back[1]) not in self.terrain.stairs:
            self._close_top()
        for i in range(STEPS):
            y = self.high - (self.high - self.low) / STEPS * i
            lip = y - (self.high - self.low) / STEPS * LIP
            self._box(i, (0, 1), (self.foot, lip), self.riser)
            self._box(i, (0.02, 0.98), (lip, y), self.tread, 0.04)
        for side in (-1, 1):
            beside = (self.x + side, self.y) if self.way == "up" else (self.x, self.y + side)
            if beside not in self.terrain.stairs:
                self._bank(beside, side)
                edge = 0.94 if side > 0 else -0.06
                for i in range(STEPS):
                    y = self.high - (self.high - self.low) / STEPS * i + 0.16
                    self._box(i, (edge, edge + 0.12), (self.foot, y), self.riser * 1.15, 0.02)

    def _box(self, step, across, tall, colour, over=0.0):
        """A box on one step. `over` is how far it reaches out over the next."""
        a, b = step / STEPS, (step + 1) / STEPS + over
        if self.way == "right":
            a, b = 1 - b, 1 - a
        x, z = (across, (a, b)) if self.way == "up" else ((a, b), across)
        self.mesh.box((self.x + x[0], tall[0], self.y + z[0]), (self.x + x[1], tall[1], self.y + z[1]), colour)

    def _close_top(self):
        """The ground behind the top step can stand a little higher than it: the riser's colour closes the gap."""
        up = self.x + self.back[0], self.y + self.back[1]
        edge = {"up": lambda k: (k, POINTS), "left": lambda k: (POINTS, k), "right": lambda k: (0, k)}[self.way]
        for k in range(POINTS):
            ends = [
                (up[0] + i / POINTS, self.terrain.point(*up, i, j), up[1] + j / POINTS)
                for i, j in (edge(k), edge(k + 1))
            ]
            self.mesh.quad([*ends, *((x, self.foot, z) for x, _, z in reversed(ends))], self.riser)

    def _bank(self, beside, side):
        """Rock fills whatever stands above the steps on one side."""
        near, strip = 0 if side > 0 else POINTS, self.ground.rock(*beside)
        line = [self.terrain.point(*beside, *((near, k) if self.way == "up" else (k, near))) for k in range(POINTS + 1)]
        if max(line) <= self.foot:
            return
        for k in range(POINTS):
            face = []
            for c, y in ((k, line[k]), (k + 1, line[k + 1]), (k + 1, self.foot), (k, self.foot)):
                along, across = c / POINTS, (side + 1) // 2
                x, z = (across, along) if self.way == "up" else (along, across)
                face.append((self.x + x, y, self.y + z))
            down = [min(max(max(line) - p[1], 0) * TILE, ROCK * TILE - 1) / SIZE[1] for p in face]
            uv = [((strip + 4 * c) / SIZE[0], v) for c, v in zip((k, k + 1, k + 1, k), down, strict=True)]
            facing = (-side, 0, 0) if self.way == "up" else (0, 0, -side)
            self.mesh.add(face, facing, SOLID, self.ground.rock_tone(strip), uv, part(strip, 0, TILE, ROCK * TILE))


def as_drawn(top, foot):
    """A strip from a cliff that's drawn two squares tall: its two tiles, and the lower one over and over below them."""
    foot = foot[: TILE - 2]  # without the dark line on the ground
    rows = [top, foot]
    while sum(map(len, rows)) < ROCK * TILE:
        rows.append(rows[-1][::-1])
    strip = np.concatenate(rows)[: ROCK * TILE].astype(float)
    red, green, blue = np.moveaxis(strip[..., :3], 2, 0)
    # the lip is lit from the front as well as from above: grass there would be brighter than the ground it grows on
    strip[(green > red + 20) & (green > blue + 20), :3] *= 0.74, 0.76, 0.66
    strip[..., 3] = 255
    return strip.astype("u1")


def _heat(tile):
    """How red the least red twentieth of a tile is."""
    art = tile.astype(int)
    return float(np.quantile(np.where(art[..., 3] > 0, art[..., 0] - art[..., 2], 0), 0.05))


def drawn_out(tile):
    """A tall strip of rock from one tile of a cliff's front, without the grass at its top or its dark lines."""
    art = tile.astype(int)
    red, green, blue, there = (art[..., k] for k in range(4))
    light = art[..., :3].sum(2)
    grass = ((green > red + 20) & (green > blue + 20)) | ((red > 150) & (green > 135))
    good = (there > 127) & ~grass & (light >= np.quantile(light[there > 0], 0.12)) & (blue < red)
    strip = np.zeros((ROCK * TILE, TILE, 4), "u1")
    for x in range(TILE):
        rows = np.nonzero(good[:, x])[0].tolist() or [8]
        body = rows[3:] or rows
        both = body + body[::-1]
        line = rows[:3] + both * (ROCK * TILE // len(both) + 1)
        strip[:, x] = tile[line[: ROCK * TILE], x]
    return strip


def _spot(p):
    return round(p[0] * POINTS), round(p[2] * POINTS), round(p[1] * 5)

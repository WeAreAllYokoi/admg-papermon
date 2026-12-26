# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""Lays a map's ground: flat squares, cliffs, stairs and the sea round it, wearing the tiles of its scene."""

import collections
import itertools

import numpy as np

from mesh import GROUND, SOLID, WATER, WHITE, Mesh, rgb, unit
from sheet import ROCK, SIZE, TILE, part
from terrain import BEHIND, POINTS, UP, place_of

# The layers that make up the ground, from the lowest. The drawn shadows are left out: the light casts its own.
LAYERS = (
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
)
SHOWN = {
    "dirt": "Paths",
    "sand": "Sand",
    "snow": "Snow",
    "dark grass": "Dark grass",
}  # which layer draws a kind of ground
NOT_GROUND = {"Cliffs", "Shadows"}  # layers that are known and used elsewhere, or not needed
FEET = 0.5, 0.78  # where in its square a character at rest has its feet, as the renderer places it
CORNERS = (0, 0), (1, 0), (1, 1), (0, 1)
FAR = 400  # how far the sea goes on past a map
STEPS, LIP = 5, 0.15  # steps in one square of stairs, and how much of each is its tread
TURF, EARTH = rgb(96, 158, 66), rgb(118, 76, 44)  # what closes a small gap and a large one


class Ground:
    """`box` is the part of the scene that's built: left, top, right, bottom, in squares, the last two not included."""

    def __init__(self, scene, terrain, sheet, box):
        self.scene, self.terrain, self.sheet, self.box = scene, terrain, sheet, box
        known = {*LAYERS, *NOT_GROUND, *(o["layer"] for o in scene.things)}
        unknown = {n for n, tiles in scene.layers.items() if tiles} - known
        if unknown:
            raise ValueError(
                f"No place in the ground for the layers {sorted(unknown)}. LAYERS in ground.py gives the order."
            )
        self.order = [n for n in LAYERS if scene.layer(n)]
        self.plain = {n: scene.common(n)[0] for n in self.order}
        self.names = scene.marks["cliff_tiles"]
        self.mesh, self.heights = Mesh(), []
        self.sea = sheet.square(scene, (self.plain["Sea"],))
        self.look = {q: self._look(*q) for q in self._squares()}
        self.behind = {q: k for q in terrain.cliffs if self._built(*q) and (k := self._behind(*q))}
        self._draw_rock()
        self._lay_flat()
        self._lay_cliffs()
        self._close_gaps()
        for (x, y), way in terrain.stairs.items():
            if self._built(x, y):
                Stairs(self, x, y, way).build()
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
        if self._blue(stack) and not terrain.wet[y, x] and terrain.height[y, x] > 0.3:
            # An edge drawn over the sea, on ground above it: that ground's own plain square instead of the water
            dry = [n for n in names if n != "Sea"]
            under = self.plain[dry[-1] if dry else "Grass" if "Grass" in self.plain else self.order[-1]]
            stack = (under, *(self.scene.layers[n][x, y] for n in dry))
            if self._blue(stack):
                stack = (under,)
        return WATER if self._blue(stack) else GROUND, *self.sheet.square(self.scene, stack)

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
        What a cliff square shows on its flat parts: the ground behind it, as the art has a strip of it along the edge.
        """
        tile = self.scene.layer("Cliffs").get((x, y))
        if tile and self._name(tile) == "floor":
            return self.sheet.square(self.scene, (tile,))
        a, b = BEHIND.get(self.terrain.cliffs[x, y][1], (0, 0))
        beside = [(x + k * a, y + k * b) for k in (1, 2) if a or b]
        beside = [q for q in beside if self.terrain.inside(*q) and q not in self.terrain.cliffs]
        key = self._plain_ground(*beside[0]) if beside else None
        if not beside and tile and (own := self.scene.file(tile)).endswith("_cliffs.png"):
            # The lower rows of a tall face: that rock's own floor, never the grass far below
            floor = own.replace("_cliffs", "_floor")
            key = next((k for k in self.scene.common("Rock ground") if self.scene.file(k) == floor), None)
        return self.sheet.square(self.scene, (key,)) if key else None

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
            tiles = collections.Counter(t for t in self.scene.layer("Cliffs").values() if t[0] == number)
            named = {self._name(t): t for t, _ in reversed(tiles.most_common())}
            tall = [named.get(f"front face 3 squares tall, row {k} from the top, middle") for k in (1, 2)]
            if all(tall):  # its own tall face
                rows = [self.scene.pixels(t) for t in tall]
                strip = np.concatenate([rows[0]] + [rows[1]] * (ROCK - 1))
                strip[..., 3] = 255
            else:
                names = [(self._name(t) or "", t) for t, _ in tiles.most_common()]
                face = [t for name, t in names if "front face" in name] or [
                    t for name, t in names if place_of(name or None)
                ]
                if not face:
                    continue
                strip = drawn_out(self.scene.pixels(face[0]))
            self.sheet.strip(number, strip)

    def rock(self, x, y):
        """Where on the sheet the rock of the cliff at a square is, or of the nearest one."""
        cliffs, strips = self.terrain.cliffs, self.sheet.strips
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
        up = 1 / np.sqrt(across * across + down * down + 1)
        a = np.zeros((len(flat), 4, 16), "f4")
        for n, (i, j) in enumerate(CORNERS):
            a[:, n, 0], a[:, n, 1], a[:, n, 2] = at[:, 0] + i, tall[:, j * 2 + i], at[:, 1] + j
            a[:, n, 3:5] = (look[:, 1:] + (TILE * i, TILE * j)) / SIZE
        a[:, :, 5:8] = np.stack([-across * up, up, -down * up], 1)[:, None]
        a[:, :, 8], a[:, :, 9:12] = look[:, :1], 1
        a[:, :, 12:16] = np.concatenate([look[:, 1:] / SIZE, (look[:, 1:] + TILE) / SIZE], 1)[:, None]
        order = np.arange(len(flat), dtype="u4")[:, None] * 4 + np.array([0, 1, 2, 0, 2, 3], "u4")
        self.mesh.join(a.reshape(-1, 16), order.ravel())

    def _lay_cliffs(self):
        """The squares beside a drop: level parts wear the ground, the rest wears rock and is lit as one round face."""
        faces, smooth = [], collections.defaultdict(lambda: np.zeros(3))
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
                if max(tall) - min(tall) <= 0.02:
                    self._lay_level(x, y, points)
                    n = n * 4
                else:
                    faces.append((x, y, points, [self.terrain.crest[x, y][j + d][i + c] for c, d in CORNERS]))
                for p in points:
                    smooth[_spot(p)] += n
        for face in faces:
            self._lay_rock(*face, smooth)

    def _lay_level(self, x, y, points):
        kind, u, v = self.look[x, y]
        u, v = self.behind.get((x, y), (u, v))
        uv = [((u + (p[0] - x) * TILE) / SIZE[0], (v + (p[2] - y) * TILE) / SIZE[1]) for p in points]
        self.mesh.add(points, (0, 1, 0), GROUND if kind == WATER else kind, WHITE, uv, part(u, v))

    def _lay_rock(self, x, y, points, crest, smooth):
        strip, tall = self.rock(x, y), [p[1] for p in points]
        along = 2 if abs(tall[1] + tall[2] - tall[0] - tall[3]) > abs(tall[2] + tall[3] - tall[0] - tall[1]) else 0
        start = y if along else x
        uv = [
            ((strip + (p[along] - start) * TILE) / SIZE[0], min(e * TILE, ROCK * TILE - 1) / SIZE[1])
            for p, e in zip(points, crest, strict=True)
        ]
        self.mesh.add(points, (0, 1, 0), SOLID, WHITE, uv, part(strip, 0, TILE, ROCK * TILE))
        for corner, p, e in zip(self.mesh.corners[-1], points, crest, strict=True):
            corner[5:8] = unit(smooth[_spot(p)])
            # The crest catches the light
            corner[9:12] = np.array((0.93, 0.97, 1.02)) + np.array((0.26, 0.32, 0.38)) * max(0, 1 - abs(e - 0.3) / 0.5)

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
            if gap > 0.02:
                a, b = k / POINTS, (k + 1) / POINTS
                ends = ((a, here[k]), (b, here[k + 1]), (b, there[k + 1]), (a, there[k]))
                face = [(x + 1, v, y + c) if edge == "e" else (x + c, v, y + 1) for c, v in ends]
                self.mesh.quad(face, TURF if gap < 0.3 else EARTH)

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
            self.mesh.add(face, facing, SOLID, WHITE, uv, part(strip, 0, TILE, ROCK * TILE))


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

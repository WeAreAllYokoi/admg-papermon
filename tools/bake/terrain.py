# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""How high the ground is, from the heights a map gives, its cliffs and its stairs."""

import collections
import itertools
import math

import numpy as np

# Which way the ground a cliff belongs to lies, from a tile at each place in a hill's edge
BEHIND = {
    "top-left": (1, 1),
    "top": (0, 1),
    "top-right": (-1, 1),
    "left": (1, 0),
    "right": (-1, 0),
    "front-left": (1, -1),
    "front": (0, -1),
    "front-right": (-1, -1),
    "inner-left": (1, 0),
    "inner-right": (-1, 0),
}
# The two cliff squares a corner joins
JOINS = {
    "top-left": ((1, 0), (0, 1)),
    "top-right": ((-1, 0), (0, 1)),
    "front-right": ((-1, 0), (0, -1)),
    "front-left": ((1, 0), (0, -1)),
}
FRONT = {"front-left", "front", "front-right", None}
UP = {"up": (0, -1), "left": (-1, 0), "right": (1, 0)}  # the next square up a flight of stairs
SIDES = ((1, 0), (-1, 0), (0, 1), (0, -1))
POINTS = 4  # a square beside a drop is cut into this many by as many
ROUND = 3.5  # a corner is low ground this many points or more from the middle of its curve
LEAN = (0, 1, 1.42, 2, 2.6), (1, 0.3, 0.2, 0.07, 0)  # how far a cliff has dropped, by the distance from its foot
FIRM, LOOSE, STEP = 100, 0.05, 10  # how strongly the sea, a height as given and a kept step hold


def place_of(name):
    """
    A cliff tile's place in a hill's edge, from its name in the notes. Stairs, floor, caves and unnamed tiles have none.
    """
    if name is None or name.startswith(("stairs", "floor", "cave mouth")):
        return None
    if name.startswith("inner corner"):
        return {"bottom left": "inner-left", "bottom right": "inner-right"}.get(name.partition(" to the ")[2], "top")
    if "front face" in name:
        return "front-left" if name.endswith("left end") else "front-right" if name.endswith("right end") else "front"
    edges = {"top-left corner": "top-left", "top edge": "top", "top-right corner": "top-right", "left side": "left"}
    edges |= {"right side": "right", "bottom-left corner": "front-left", "bottom-right corner": "front-right"}
    if name not in edges:
        raise ValueError(f"No cliff tile is called {name!r}. The README lists the names.")
    return edges[name]


class Terrain:
    """
    `height` has one height for each square and `corners` its four corners. A square beside a drop has five by five
    points in `fine`, and in `crest` how far each is from the top of its cliff. `cliffs` gives a cliff square's sheet
    and place, `stairs` the way up, and `flights` the height at the high and the low edge of each square of stairs.
    """

    def __init__(self, scene):
        self.wide, self.deep = scene.wide, scene.deep
        names = scene.marks["cliff_tiles"]
        self.cliffs = {
            q: (key[0], place_of(names.get(scene.file(key), {}).get(f"{key[1]},{key[2]}")))
            for q, key in scene.layer("Cliffs").items()
        }
        self.stairs = {(x, y): way for x, y, change, way in scene.marks["changes_of_height"] if change == "stairs"}
        self.wet = np.array([[kind == "water" for kind in row] for row in scene.ground])
        self.high = np.array([[kind == "high water" for kind in row] for row in scene.ground])
        self.given = scene.height
        # a slope along the end of a cliff: the height of each square's left and right edge
        self.ramps = {(x, y): (left, right) for x, y, left, right in scene.marks["ramps"]}
        if scene.marks["exact"]:
            self.height = scene.height.copy()
            self._stand_buildings(scene)
        else:
            self.height = _Terraces(self).heights()
            self._stand_buildings(scene)
            self._even(self._open())
            self._stand_cliffs()
            self._lower_corners()
        for (x, y), ends in self.ramps.items():
            self.height[y, x] = sum(ends) / 2
        for x, y in self.stairs:
            self.wet[y, x] = False
        cliff = np.zeros_like(self.wet)
        for x, y in self.cliffs:
            cliff[y, x] = True
        self.height[self.wet & ~cliff] = 0
        self.wet &= self.height < 0.3
        self._raise_ponds()
        self.corners = [[self._corners(x, y) for x in range(self.wide)] for y in range(self.deep)]
        self.fine, self.crest = {}, {}
        self.outside = {}  # of a square with a rounded corner: the lower square its corner belongs to
        self.streams = {
            (f["x"] + i, f["y"] + j) for f in scene.marks["falls"] for i in range(f["w"]) for j in range(f["h"])
        }
        self._cut_cliffs()
        self.flights = {q: self._flight(*q) for q in self.stairs}

    def at(self, x, z):
        """The height of the ground at any point."""
        i, j = min(max(int(x), 0), self.wide - 1), min(max(int(z), 0), self.deep - 1)
        return float(self.plane(i, j, min(max(x - i, 0), 1), min(max(z - j, 0), 1)))

    def stand(self, x, z):
        """
        How high a character's feet are at any point: on stairs, along the slope from the top edge to the bottom one.
        """
        q = i, j = min(max(int(x), 0), self.wide - 1), min(max(int(z), 0), self.deep - 1)
        if q not in self.stairs:
            return self.at(x, z)
        down = {"up": z - j, "left": x - i, "right": i + 1 - x}[self.stairs[q]]
        high, low = self.flights[q]
        return float(high + (low - high) * down)

    def _flight(self, x, y):
        """
        How high the upper and the lower edge of a square of stairs are, from the ground at both ends of its flight.
        """
        (above, most), (below, least) = self._end(x, y, 1), self._end(x, y, -1)
        long = above + below + 1
        return most + (least - most) * above / long, most + (least - most) * (above + 1) / long

    def _end(self, x, y, step):
        """How many more squares of stairs there are up or down from here, and the height of the ground they end at."""
        a, b = UP[self.stairs[x, y]]
        q, count = (x + a * step, y + b * step), 0
        while q in self.stairs:
            q, count = (q[0] + a * step, q[1] + b * step), count + 1
        if not self.inside(*q):
            raise ValueError(f"The stairs at {x}, {y} run out of the scene, so there's no ground at their end.")
        return count, self.height[q[1], q[0]]

    def plane(self, x, y, u, v):
        """The height inside a square, without the drop of a cliff."""
        if self.wet[y, x]:
            return float(self.height[y, x])
        a, b, c, d = self.corners[y][x]
        return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v

    def point(self, x, y, i, j):
        """The height at one of a square's five by five points."""
        return self.fine[x, y][j][i] if (x, y) in self.fine else float(self.plane(x, y, i / POINTS, j / POINTS))

    def floor(self, x, y, parts):
        """The height all over a square, as a grid of `parts` by `parts` even steps."""
        grid = np.array([[self.point(x, y, i, j) for i in range(POINTS + 1)] for j in range(POINTS + 1)])
        at = np.arange(parts + 1) * POINTS / parts
        near = np.minimum(at.astype(int), POINTS - 1)
        far = at - near
        rows = grid[near] * (1 - far)[:, None] + grid[near + 1] * far[:, None]
        return rows[:, near] * (1 - far) + rows[:, near + 1] * far

    def inside(self, x, y):
        return 0 <= x < self.wide and 0 <= y < self.deep

    def _open(self):
        """Dry ground with no cliff or stairs on it."""
        free = ~self.wet
        for x, y in [*self.cliffs, *self.stairs]:
            free[y, x] = False
        return free

    def _stand_buildings(self, scene):
        """Solid ground under every building, as high as the square before its door."""
        for o in (o for o in scene.things if o["kind"] == "building"):
            x, y = min(o["x"] + o["w"] // 2, self.wide - 1), min(o["y"] + o["h"], self.deep) - 1
            for a, b in itertools.product(range(o["x"], o["x"] + o["w"]), range(o["y"], o["y"] + o["h"])):
                if self.inside(a, b) and self.wet[b, a] and (a, b) not in self.cliffs:
                    self.wet[b, a], self.height[b, a] = False, self.height[y, x]

    def _even(self, free):
        """Heights run on smoothly wherever no cliff or stairs is drawn between two squares."""
        # One square is added on every side, because what np.roll moves past one edge comes back in at the other
        h, free = np.pad(self.height, 1), np.pad(free, 1)
        for _ in range(40):
            total, n = h * 1.0, np.ones_like(h)
            for shift in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                beside = np.roll(free, shift, (0, 1)) & free
                total += np.where(beside, np.roll(h, shift, (0, 1)), 0)
                n += beside
            h = np.where(free, total / n, h)
        h, free = h[1:-1, 1:-1], free[1:-1, 1:-1]
        half = np.round(h * 2) / 2
        self.height = np.where(free & (abs(h - half) < 0.07), half, h)

    def _stand_cliffs(self):
        """
        A cliff square stands as high as the ground right behind it. A corner with none goes with those on either side.
        """
        free, sure = self._open(), {}
        flat = [(q, place) for q, (_, place) in self.cliffs.items() if q not in self.stairs]
        for (x, y), place in flat:
            a, b = BEHIND.get(place, (0, 0))
            if (a or b) and self.inside(x + a, y + b) and free[y + b, x + a]:
                sure[x, y] = self.height[y + b, x + a]
        for _ in range(3):
            for (x, y), place in flat:
                near = [sure[x + a, y + b] for a, b in JOINS.get(place, ()) if (x + a, y + b) in sure]
                if (x, y) not in sure and near:
                    sure[x, y] = min(near)
        for (x, y), place in sorted(flat, key=lambda q: q[0][1]):  # the lower rows of a tall face go with its top one
            if (
                (x, y) not in sure
                and place in FRONT
                and (x, y - 1) in sure
                and self.given[y - 1, x] == self.given[y, x]
            ):
                sure[x, y] = sure[x, y - 1]
        for (x, y), v in sure.items():
            self.height[y, x] = v

    def _lower_corners(self):
        """A corner is never higher than both of the cliffs it joins."""
        for _ in range(2):
            for (x, y), (_, place) in self.cliffs.items():
                ends = [self.height[y + b, x + a] for a, b in JOINS.get(place, ()) if (x + a, y + b) in self.cliffs]
                if len(ends) == 2 and max(ends) < self.height[y, x] - 0.4:
                    self.height[y, x] = max(ends)

    def _raise_ponds(self):
        """Water inland with no cliff drawn round it lies level with the ground beside it, not down at the sea."""
        seen = np.zeros_like(self.wet)
        for y, x in zip(*np.nonzero(self.wet), strict=True):
            if seen[y, x]:
                continue
            body, shore, cliffs, sea = self._pond(x, y, seen)
            if not sea and shore and min(shore) > 0.6 and len(shore) >= cliffs:
                for a, b in body:
                    self.height[b, a] = min(shore) - 0.12

    def _pond(self, x, y, seen):
        seen[y, x], todo, body, shore, cliffs, sea = True, [(x, y)], [], [], 0, False
        while todo:
            a, b = todo.pop()
            body.append((a, b))
            for c, d in ((a + i, b + j) for i, j in SIDES):
                if not self.inside(c, d):
                    sea = True
                elif self.wet[d, c]:
                    if not seen[d, c]:
                        seen[d, c] = True
                        todo.append((c, d))
                elif (c, d) in self.cliffs:
                    cliffs += 1
                else:
                    shore.append(self.height[d, c])
        return body, shore, cliffs, sea

    def _corners(self, x, y):
        """
        A square's corners, each shared with the squares it runs on into: top left, top right, bottom left, bottom
        right.
        """
        if (x, y) in self.ramps:
            return self.ramps[x, y] * 2
        me, wet, found = self.height[y, x], self.wet[y, x], []
        for j, i in itertools.product((0, 1), (0, 1)):
            near = [
                q
                for q in itertools.product((y + j - 1, y + j), (x + i - 1, x + i))
                if self.inside(q[1], q[0]) and (q[1], q[0]) not in self.ramps
            ]
            same = [self.height[q] for q in near if abs(self.height[q] - me) <= 0.6 and self.wet[q] == wet]
            found.append(sum(same) / len(same))
        return tuple(found)

    def _cut_cliffs(self):
        """Gives every square beside lower ground its fine points, from the lowest square up."""
        inner = itertools.product(range(1, self.deep - 1), range(1, self.wide - 1))
        for h, y, x in sorted((self.height[y, x], y, x) for y, x in inner if not self.wet[y, x]):
            around = [(x + a, y + b) for b, a in itertools.product((-1, 0, 1), (-1, 0, 1))]
            low = [(a, b) for a, b in around if self.height[b, a] < h - 0.6]
            if low and (x, y) not in self.ramps:
                self._cut(x, y, self._foot(x, y, low) | self._corner(x, y, low))
        for x, y in self.ramps:  # after them, the sides of slopes, which get lower along the way
            beside = [(x, b) for b in (y - 1, y + 1) if self.inside(x, b) and (x, b) not in self.ramps]
            if beside:
                self._cut(x, y, self._foot(x, y, beside))

    def _foot(self, x, y, low):
        """The points on the edge of the lower ground round a square, and its height there."""
        foot, all_points = {}, range(POINTS + 1)
        for (a, b), j, i in itertools.product(low, all_points, all_points):
            p = (a * POINTS + i, b * POINTS + j)
            near = abs(p[0] - x * POINTS - 2) <= 4 and abs(p[1] - y * POINTS - 2) <= 4
            if near and (i in (0, POINTS) or j in (0, POINTS)):
                foot[p] = min(foot.get(p, 99), self.point(a, b, i, j))
        return foot

    def _corner(self, x, y, low):
        """The points of a hill's outer corner that lie past its curve, and the height of the ground there."""
        sides = [(a, b) for a, b in SIDES if (x + a, y + b) in low]
        if len(sides) != 2 or (sides[0][0] and sides[1][0]) or (sides[0][1] and sides[1][1]):
            return {}
        a, b = sides[0][0] or sides[1][0], sides[0][1] or sides[1][1]
        beside = [(x + a, y), (x, y + b), (x + a, y + b)]
        level = [self.height[q[1], q[0]] for q in beside]
        rough = {(x, y), *beside} & (self.streams | self.ramps.keys() | self.stairs.keys())
        if rough or max(level) - min(level) > 0.02:
            return {}
        self.outside[x, y] = beside[2]
        middle = POINTS if a < 0 else 0, POINTS if b < 0 else 0
        inner = itertools.product(range(1, POINTS), range(1, POINTS))
        past = [(i, j) for i, j in inner if math.hypot(i - middle[0], j - middle[1]) >= ROUND]
        return {(x * POINTS + i, y * POINTS + j): level[2] for i, j in past}

    def _cut(self, x, y, foot):
        rows, crest = [], []
        for j in range(POINTS + 1):
            row, far = [], []
            for i in range(POINTS + 1):
                p, top = (x * POINTS + i, y * POINTS + j), self.plane(x, y, i / POINTS, j / POINTS)
                d, base = min((math.hypot(p[0] - a, p[1] - b), q) for (a, b), q in foot.items())
                if (x, y) in self.ramps:
                    base = min(base, top)  # the ground beside a slope can be higher than the lower end of it
                drop = min(top - base, 1)  # it leans back and rounds over at its top, however high it is
                wide = max(drop, 0.01) if (x, y) in self.ramps else 1  # the rock beside a slope narrows to nothing
                d /= wide
                if d == 0:
                    row.append(base)
                    far.append(math.hypot(top - base - 0.3 * drop, 0.25) + 0.62)
                else:
                    row.append(top - drop * float(np.interp(d, *LEAN)))
                    far.append(max(0, 0.62 - (d - 1) * 0.32))
            rows.append(row)
            crest.append(far)
        self.fine[x, y], self.crest[x, y] = rows, crest


class _Terraces:
    """
    A map's notes count a cliff as one step up, however tall it's drawn. Every terrace gets the height that fits the
    cliffs, stairs and slopes round it best. Terrace 0 is all the water, at 0.
    """

    def __init__(self, terrain):
        self.t, self.given = terrain, terrain.given
        self.area, self.count = self._find()

    def heights(self):
        area, given = self.area, self.given
        level = self._solve(self._rules(), self._steps())
        out = np.where(area >= 0, level[area], given)
        self._spread(out)
        return out

    def _find(self):
        """Numbers every piece of open ground of one height. Cliffs and stairs are -1."""
        free, given, n = self.t._open(), self.given, 1
        area = np.full(given.shape, -1)
        area[self.t.wet] = 0
        for x, y in self.t.cliffs:
            area[y, x] = -1
        for y, x in zip(*np.nonzero(free), strict=True):
            if area[y, x] >= 0:
                continue
            area[y, x], todo = n, [(x, y)]
            while todo:
                a, b = todo.pop()
                for c, d in ((a + i, b + j) for i, j in SIDES):
                    if self.t.inside(c, d) and free[d, c] and area[d, c] < 0 and given[d, c] == given[b, a]:
                        area[d, c] = n
                        todo.append((c, d))
            n += 1
        return area, n

    def _rules(self):
        """
        How much higher one terrace is than another, and how much that counts: {(upper, lower, difference): weight}.
        """
        rules = collections.Counter()
        for x in range(self.t.wide):
            y = 1
            while y < self.t.deep - 1:
                if self.area[y, x] >= 0 or self.area[y - 1, x] < 0:
                    y += 1
                    continue
                end = y
                while end < self.t.deep - 1 and self.area[end, x] < 0:
                    end += 1
                self._add_drop(rules, x, y, end)
                y = end
        for y, x in itertools.product(range(self.t.deep), range(self.t.wide - 1)):
            for c, d in ((x + 1, y), (x, y + 1)):  # ground that runs on, with no cliff between
                here, there = self.area[y, x], self.area[d, c] if d < self.t.deep else -1
                if here >= 0 and there >= 0 and here != there:
                    rules[here, there, self.given[y, x] - self.given[d, c]] += 3
        return rules

    def _add_drop(self, rules, x, start, end):
        """A cliff or flight of stairs down a column. Seen from the front it's about as high as it's drawn."""
        above, below = self.area[start - 1, x], self.area[end, x]
        drop = self.given[start - 1, x] - self.given[end, x]
        if above < 0 or below < 0 or above == below or not drop:
            return
        front = drop > 0 and all((x, y) in self.t.stairs or self.t.cliffs[x, y][1] in FRONT for y in range(start, end))
        each = (end - start) / abs(drop)
        rules[above, below, drop * (0.85 * each if front and each >= 1.5 else 1)] += 1 if front else 0.03

    def _steps(self):
        """Pairs of terraces with only cliff between them, and how many steps the notes put between the two."""
        steps, wide, deep = {}, range(self.t.wide), range(self.t.deep)
        for line in [[(x, y) for y in deep] for x in wide] + [[(x, y) for x in wide] for y in deep]:
            last, clear = None, True
            for x, y in line:
                here = self.given[y, x], self.area[y, x]
                if here[1] < 0:
                    clear = clear and (x, y) in self.t.cliffs
                    continue
                if last and clear and last[1] != here[1] and last[0] != here[0]:
                    up, low = max(last, here), min(last, here)
                    steps[up[1], low[1]] = up[0] - low[0]
                last, clear = here, True
        return steps

    def _solve(self, rules, steps):
        """The levels that fit the rules best, with every pair in `steps` at least nine tenths of its steps apart."""
        n = self.count
        a, b = np.zeros((len(rules) + n, n)), np.zeros(len(rules) + n)
        for k, ((up, low, by), w) in enumerate(rules.items()):
            w = math.sqrt(w)
            a[k, up], a[k, low], b[k] = w, -w, w * by
        level = np.zeros(n)
        for y, x in zip(*np.nonzero(self.area >= 0), strict=True):
            level[self.area[y, x]] = self.given[y, x]
        for k in range(n):  # where nothing says otherwise, as given
            hold = LOOSE if k else FIRM
            a[len(rules) + k, k], b[len(rules) + k] = hold, hold * level[k]
        held = set()
        while True:
            new = np.linalg.lstsq(a, b, rcond=None)[0]
            new[0] = 0
            more = [q for q, by in steps.items() if q not in held and new[q[0]] - new[q[1]] < 0.9 * by - 0.02]
            if not more:
                return new
            held.update(more)
            extra = np.zeros((len(more), n))
            for k, (up, low) in enumerate(more):
                extra[k, up], extra[k, low] = STEP, -STEP
            a, b = np.vstack([a, extra]), np.concatenate([b, [0.9 * STEP * steps[q] for q in more]])

    def _spread(self, out):
        """A cliff's squares go with the ground they touch, or else with the nearest that's given the same height."""
        area, given = self.area, self.given
        todo, reached = collections.deque((x, y) for y, x in zip(*np.nonzero(area > 0), strict=True)), set()
        while todo:
            x, y = todo.popleft()
            for c, d in ((x + i, y + j) for i, j in SIDES):
                if self.t.inside(c, d) and area[d, c] < 0 and (c, d) not in reached and given[d, c] == given[y, x]:
                    reached.add((c, d))
                    out[d, c] = out[y, x]
                    todo.append((c, d))
        for y, x in zip(*np.nonzero(area < 0), strict=True):
            if (x, y) not in reached:
                rows, columns = (
                    range(max(0, y - 6), min(self.t.deep, y + 7)),
                    range(max(0, x - 6), min(self.t.wide, x + 7)),
                )
                near = [q for q in itertools.product(rows, columns) if area[q] > 0 and given[q] == given[y, x]]
                out[y, x] = min((((c - x) ** 2 + (d - y) ** 2, out[d, c]) for d, c in near), default=(0, given[y, x]))[
                    1
                ]

# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""Water and lava that fall from one height to another, with the moving surfaces Papermon's own falls have."""

import numpy as np

from mesh import LAVA_FALL, WHITE, unit

FALL, WASH, BEAD = 17, 33, 32  # the falling sheet, the foam at its foot and its spray, as light.glsl knows them
# How far a sheet is from the last row's edge and how much of the drop is behind it, from the lip to the foot
BEND = (-0.75, 0), (-0.5, 0.02), (-0.28, 0.09), (-0.1, 0.24), (0.03, 0.48), (0.11, 0.75), (0.16, 1)
BULGE = 0.07  # the middle of a sheet stands this far out before its banks
BANK = 0.11  # the bank drawn on either side of a stream


def pour(mesh, terrain, fall):
    """
    One fall. `fall` has the square of its left lip, how wide it is, how many rows it's drawn over, and `what` pours.
    """
    left, wide = fall["x"], fall["w"]
    edge = fall["y"] + fall["h"] - 1  # the row where it lands
    top, low = terrain.at(left + 0.5, fall["y"] + 0.4), terrain.at(left + 0.5, edge + 0.6)
    line = [(edge + out, top + 0.012 - (top - low) * down) for out, down in BEND]
    far = np.concatenate([[0], np.cumsum([np.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(line, line[1:])])])
    columns = np.linspace(left + BANK, left + wide - BANK, wide * 4 + 1)
    out = [BULGE * min(1, 2.5 * min(x - columns[0], columns[-1] - x)) for x in columns]
    if fall["what"] == "lava":
        _sheet(mesh, columns, out, line, far, LAVA_FALL)
        return
    _sheet(mesh, columns, out, line, far, FALL)
    for x in range(wide):
        _splash(mesh, columns[0] + x * (wide - 2 * BANK) / wide, low, edge + BEND[-1][0], (wide - 2 * BANK) / wide)


def _sheet(mesh, columns, out, line, far, kind):
    left, right = columns[0], columns[-1]
    for i, (x0, x1) in enumerate(zip(columns, columns[1:])):
        for k in range(len(line) - 1):
            (z0, y0), (z1, y1) = line[k], line[k + 1]
            ends = (x0, y0, z0, out[i], far[k]), (x1, y0, z0, out[i + 1], far[k])
            ends += (x1, y1, z1, out[i + 1], far[k + 1]), (x0, y1, z1, out[i], far[k + 1])
            points = [(x, y, z + bulge * min(1, d * 2)) for x, y, z, bulge, d in ends]
            facing = unit(np.array((0, z1 - z0, y0 - y1)))
            mesh.add(points, facing, kind, WHITE, [(e[4], far[-1]) for e in ends])
            for corner, e in zip(mesh.corners[-1], ends, strict=True):
                corner[12:16] = e[0] - left, right - e[0], 1, 1


def _splash(mesh, x, y, z, wide):
    """Foam that rolls away from the foot of a fall, and drops that leap from it."""
    a, b = z - 0.1, z + 0.62
    foot = [(x, y + 0.035, a), (x + wide, y + 0.035, a), (x + wide, y + 0.014, b), (x, y + 0.014, b)]
    mesh.add(foot, (0, 1, 0), WASH, WHITE, [(0, 0), (1, 0), (1, 1), (0, 1)])
    for i in range(6):
        at, r = (x + wide * (i + 0.5) / 6, y + 0.053, z + 0.05), 0.036
        leap = 0.078 if i % 2 == 0 else -0.078, 0.27 + 0.097 * (i % 3), 0.15 + 0.04 * (i % 4)
        points = [(at[0] + r * i, at[1] + r * j, at[2]) for i, j in ((-1, 1), (1, 1), (1, -1), (-1, -1))]
        mesh.add(points, (0, 0, 1), BEAD, leap, [(-1, 1), (1, 1), (1, -1), (-1, -1)], (at[0], at[2], 1, 0))

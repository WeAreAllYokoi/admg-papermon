# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""The low stone rim round a pool, raised out of the picture it's drawn in."""

import numpy as np

from mesh import SOLID, WHITE, unit
from sheet import TILE

HEIGHTS = np.array((0, 0.12, 0.17))  # in squares, by how many pixels a point is from the rim's edge
WATERY = 40  # how much bluer than red a pixel of water is, at the least


def stone(pixels):
    """Which pixels are the rim's: all that are drawn and aren't water."""
    red, blue = pixels[..., 0].astype(int), pixels[..., 2].astype(int)
    return (pixels[..., 3] > 127) & (blue < red + WATERY)


def raise_rim(mesh, sheet, pixels, at, floors):
    """
    One pool. `pixels` is its whole picture, `at` its top left corner, and `floors` the height of the ground at each
    pixel's corners, square by square.
    """
    rock, pixels = stone(pixels), pixels.copy()
    pixels[rock, 3] = 255
    solid = np.pad(rock, 1)
    deep = np.zeros((solid.shape[0] - 1, solid.shape[1] - 1), int)  # at the corners between pixels
    for step in range(1, len(HEIGHTS)):
        around = np.lib.stride_tricks.sliding_window_view(np.pad(solid, step - 1), (2 * step, 2 * step))
        deep[around.all((2, 3))] = step
    tall = HEIGHTS[deep]
    left, top = sheet.add(pixels)
    slope_z, slope_x = np.gradient(tall * TILE)
    for y, x in zip(*np.nonzero(rock), strict=True):
        corners = [(y, x), (y, x + 1), (y + 1, x + 1), (y + 1, x)]
        across, down = x // TILE, y // TILE
        floor = floors[across, down]
        points = [
            (at[0] + i / TILE, floor[j - down * TILE, i - across * TILE] + tall[j, i] + 0.004, at[1] + j / TILE)
            for j, i in corners
        ]
        middle = (left + x + 0.5) / sheet.image.width, (top + y + 0.5) / sheet.image.height
        mesh.add(points, (0, 1, 0), SOLID, WHITE, [middle] * 4, (*middle, *middle))
        for corner, (j, i) in zip(mesh.corners[-1], corners, strict=True):
            corner[5:8] = unit(np.array((-slope_x[j, i], 1.0, -slope_z[j, i])))

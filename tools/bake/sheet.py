# Based on Nexhas28's Papermon (https://github.com/Nexhas28/papermon). GPL-3.0, see LICENSE and ATTRIBUTION.md.
"""The one picture a map wears: its ground squares, its rock, and the pictures of its things."""

import numpy as np
from PIL import Image

SIZE = np.array((2048, 1024))  # width and height in pixels
TILE = 16
ROWS = 14  # rows of ground squares: 32 to a row on the left, then 85 to a row right of `SEAS`
ROCK = 14  # squares of rock, one above the other: higher than any cliff
STRIPS = 512, 1920, 1936, 1952, 1968, 1984, 2000, 2016, 2032  # where each kind of rock has its strip
GLASS, LAMP = (528, 0), (528, 16)  # a square of window glass and one of pale lamp glass
SEAS = 528, 48  # the plain sea with the plain deep sea right beside it: light.glsl blends from one to the other
MOLTEN = 528, 32  # the plain square of lava that light.glsl moves
THINGS = 256  # the first row of pixels for things


class Sheet:
    def __init__(self):
        self.image = Image.new("RGBA", tuple(SIZE.tolist()))
        self.squares, self.strips = {}, {}
        self._x, self._y, self._row = 0, THINGS, 0
        self.image.paste((158, 206, 244, 255), (*GLASS, GLASS[0] + TILE, GLASS[1] + TILE))
        self.image.paste((186, 212, 252, 255), (*LAMP, LAMP[0] + TILE, LAMP[1] + TILE))

    def square(self, scene, stack):
        """Where a stack of tiles is, drawn as one square."""
        if stack not in self.squares:
            row, column = divmod(len(self.squares), 32)
            if row >= ROWS:
                row, column = divmod(len(self.squares) - ROWS * 32, 85)
                column += 35
            if row >= ROWS:
                raise ValueError("The map has more kinds of ground square than the sheet has room for.")
            whole = Image.new("RGBA", (TILE, TILE))
            for key in stack:
                whole.alpha_composite(scene.tile(key))
            self.squares[stack] = column * TILE, row * TILE
            self.image.paste(whole, self.squares[stack])
        return self.squares[stack]

    def strip(self, name, pixels):
        """Keeps a tall strip of one kind of rock."""
        if len(self.strips) == len(STRIPS):
            raise ValueError(
                f"The map has more than {len(STRIPS)} kinds of cliff picture, which is all the sheet has room for."
            )
        self.strips[name] = STRIPS[len(self.strips)]
        self.image.paste(Image.fromarray(pixels), (self.strips[name], 0))

    def add(self, pixels):
        """Where a thing's picture is."""
        high, wide = pixels.shape[:2]
        if self._x + wide > SIZE[0]:
            self._x, self._y, self._row = 0, self._y + self._row, 0
        if wide > SIZE[0]:
            raise ValueError(
                f"A thing or pool is more than {SIZE[0] // TILE} squares wide, which is all the sheet has room for."
            )
        if self._y + high > SIZE[1]:
            raise ValueError("The map's things and pools have more pictures than the sheet has room for.")
        at = self._x, self._y
        self.image.paste(Image.fromarray(pixels), at)
        self._x, self._row = self._x + wide, max(self._row, high)
        return at


def part(x, y, wide=TILE, high=TILE):
    """A part of the sheet as a corner names it: left, top, right, bottom, from 0 to 1."""
    return x / SIZE[0], y / SIZE[1], (x + wide) / SIZE[0], (y + high) / SIZE[1]

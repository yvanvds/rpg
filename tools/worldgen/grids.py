"""Square grids of the world and the layers on them, for the detailed ground
(build_ground.py). It needs scipy.

Whatever a layer gives at a place depends on that place only, to the last bit,
and not on the grid it is asked for: so two tiles agree on their common edge.
That holds for grids whose places are whole eighths of a metre.
"""

import os
from concurrent.futures import ThreadPoolExecutor

import numpy as np
from scipy import ndimage


def at_once(work, jobs):
    """What [work] gives for each of the [jobs], in their order, a few at the same time: numpy and scipy, which do most of it, let them."""
    with ThreadPoolExecutor(min(8, os.cpu_count())) as pool:
        return list(pool.map(work, jobs))


class Grid:
    """[count] x [count] places, [pixel] metres apart; the first is (x0, z0),
    the north-west one. Row 0 is in the north, as in terrain.py."""

    def __init__(self, x0, z0, pixel, count):
        self.x0, self.z0, self.pixel, self.count = x0, z0, pixel, count
        self.shape = (count, count)
        self._starts = x0, z0, 0, 0

    def axes(self):
        steps = np.arange(self.count) * self.pixel
        return self.x0 + steps, self.z0 + steps

    def has(self, x, z):
        """Whether that place is on it."""
        size = (self.count - 1) * self.pixel
        return self.x0 <= x <= self.x0 + size and self.z0 <= z <= self.z0 + size

    def places(self):
        """(x of every place, z of every place)."""
        return np.meshgrid(*self.axes())

    def rows_columns(self, x, z):
        """The row and the column of each place, with what it is past them. In a part() they are those of the whole to the last bit, but for the whole rows and columns before it."""
        x0, z0, columns, rows = self._starts
        return (z - z0) / self.pixel - rows, (x - x0) / self.pixel - columns

    def part(self, column, row, count):
        """So many places of it, from that column and row on."""
        found = Grid(self.x0 + column * self.pixel, self.z0 + row * self.pixel, self.pixel, count)
        x0, z0, columns, rows = self._starts
        found._starts = x0, z0, columns + column, rows + row
        return found

    def grown(self, margin):
        """The same grid with [margin] metres more on every side."""
        more = round(margin / self.pixel)
        return Grid(self.x0 - more * self.pixel, self.z0 - more * self.pixel, self.pixel, self.count + 2 * more)


def over_world(size, pixel):
    """The middles of the pixels of a map of the whole world, as terrain.py has them."""
    return Grid((pixel - size) / 2, (pixel - size) / 2, pixel, round(size / pixel))


class Layer:
    """Values on a grid, which can be asked for at any other grid."""

    def __init__(self, grid, values):
        self.grid, self.values, self._spline = grid, np.asarray(values, np.float64), None

    def at(self, grid, order=3):
        """The layer at the places of [grid], as 32-bit floats: by a smooth
        curve through its values, or with [order] 1 straight between them. Past
        its edge it goes on level."""
        if order > 1 and self._spline is None:
            # Once for the whole layer: done for a part, its last bits would
            # depend on which part.
            self._spline = ndimage.spline_filter(self.values, order=3, mode="nearest")
        x, z = grid.axes()
        rows, columns = (z - self.grid.z0) / self.grid.pixel, (x - self.grid.x0) / self.grid.pixel
        at = np.meshgrid(rows, columns, indexing="ij")
        return ndimage.map_coordinates(self._spline if order > 1 else self.values, at, output=np.float32,
                                       order=order, mode="nearest", prefilter=False)

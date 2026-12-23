"""Square grids of the world and the layers on them, for the detailed ground
(build_ground.py). It needs scipy.

Whatever a layer gives at a place depends on that place only, to the last bit,
and not on the grid it is asked for: so two tiles agree on their common edge.
That holds for grids whose places are whole eighths of a metre.
"""

import numpy as np
from scipy import ndimage


class Grid:
    """[count] x [count] places, [pixel] metres apart; the first is (x0, z0),
    the north-west one. Row 0 is in the north, as in terrain.py."""

    def __init__(self, x0, z0, pixel, count):
        self.x0, self.z0, self.pixel, self.count = x0, z0, pixel, count
        self.shape = (count, count)

    def axes(self):
        steps = np.arange(self.count) * self.pixel
        return self.x0 + steps, self.z0 + steps

    def places(self):
        """(x of every place, z of every place)."""
        return np.meshgrid(*self.axes())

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

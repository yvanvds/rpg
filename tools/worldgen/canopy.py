"""Where the crowns of the trees cover the sky (docs/design/world-building.md, "The trees"), for finished.py: the map that TreeField reads. It needs numba.

It goes over all trees of the continent in about a second, so a build of a few tiles (#483) makes all of it again. Places are worked out in 32 bits and the rest in 64, and the halves are cut off: as Godot does,
which made the map before that.
"""

import numpy as np
from numba import njit

CELL, MOST = 4.0, 4096  # metres along a place in the map, or more, so that it has at most so many each way
AROUND = 24.0  # metres round the trees that it goes on
COVERS = 0.85  # how much of the sky a crown covers over its middle
COVERS_FROM = 12.0  # and how high a tree is of which it is that much, in metres
NOT_BELOW = 2.5  # metres: what is lower is no roof


def of(table, numbers, crowns):
    """(The map, where it lies: x, z, cell, columns and rows), of the trees in those squares: the [table] and the [numbers] of trees.bin. Of the [crowns] of each kind it is given how far they reach
    and how high they are. Of each place, row by row from the north, the map has how much of the sky is covered, 0 to 1, and how high above the sea the crowns reach, as two 16-bit floats."""
    places = numbers[:, [0, 2]].astype(np.float32)
    first, last = (places.min(axis=0), places.max(axis=0)) if len(places) else (np.zeros(2, np.float32), np.zeros(2, np.float32))
    first, last = first - np.float32(AROUND), last + np.float32(AROUND)
    cell = max(CELL, float(np.ceil(max(float(last[0]) - float(first[0]), float(last[1]) - float(first[1])) / MOST)))
    columns, rows = (int(v) for v in np.ceil((last - first) / np.float32(cell)))
    covered = np.empty((rows, columns, 2), np.float32)
    _cover(covered, table.astype(np.int64), numbers.astype(np.float32), np.asarray(crowns, np.float32), first, cell)
    return _halves(covered), {"x": float(first[0]), "z": float(first[1]), "cell": cell, "columns": columns, "rows": rows}


@njit(nogil=True, cache=True)
def _cover(covered, table, numbers, crowns, first, cell):
    rows, columns = covered.shape[:2]
    is_open, tops = np.ones((rows, columns), np.float32), np.zeros((rows, columns), np.float32)
    small, half = np.float32(cell), np.float32(0.5)
    for square in table:
        wide, high = np.float64(crowns[square[2], 0]), np.float64(crowns[square[2], 1])
        if high < NOT_BELOW:
            continue
        for tree in range(square[4], square[4] + square[5]):
            x = np.float32(np.float32(np.float32(numbers[tree, 0] - first[0]) / small) - half)
            z = np.float32(np.float32(np.float32(numbers[tree, 2] - first[1]) / small) - half)
            size, tall = np.float64(numbers[tree, 4]), np.float64(numbers[tree, 5])
            # As the map is no finer than this, a crown reaches a little farther in it.
            reach = wide * size / cell + 0.5
            covers = COVERS * min(high * tall / COVERS_FROM, 1.0)
            top = np.float64(numbers[tree, 1]) + high * tall
            for row in range(max(int(np.ceil(z - reach)), 0), min(int(np.floor(z + reach)), rows - 1) + 1):
                for column in range(max(int(np.ceil(x - reach)), 0), min(int(np.floor(x + reach)), columns - 1) + 1):
                    off_x, off_z = np.float32(x - np.float32(column)), np.float32(z - np.float32(row))
                    away = np.float64(np.float32(np.sqrt(np.float32(np.float32(off_x * off_x) + np.float32(off_z * off_z))))) / reach
                    if away < 1.0:
                        is_open[row, column] = np.float32(np.float64(is_open[row, column]) * (1.0 - covers * (1.0 - away * away * away)))
                        tops[row, column] = np.float32(max(np.float64(tops[row, column]), top))
    for row in range(rows):
        for column in range(columns):
            cover, top, weight = 0.0, 0.0, 0.0
            # Softened, for light comes in from aside; and beyond the last crown its height goes on.
            for y in range(max(row - 1, 0), min(row + 2, rows)):
                for x in range(max(column - 1, 0), min(column + 2, columns)):
                    share = (1.0 if y == row else 0.5) * (1.0 if x == column else 0.5) / 4.0
                    cover += share * (1.0 - np.float64(is_open[y, x]))
                    if tops[y, x] != 0.0:
                        top += share * np.float64(tops[y, x])
                        weight += share
            covered[row, column, 0] = np.float32(cover)
            covered[row, column, 1] = np.float32(top / weight if weight > 0.0 else 0.0)


def _halves(values):
    """32-bit floats from 0 on as 16-bit ones, cut off, and 0 for what is too small."""
    bits = values.view(np.uint32)
    exponent = bits & np.uint32(0x7F800000)
    return np.where(exponent <= 0x38000000, np.uint32(0), (exponent - np.uint32(0x38000000)) + (bits & np.uint32(0x7FFFFF)) >> np.uint32(13)).astype("<u2")

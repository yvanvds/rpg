"""The detailed ground in files (build_ground.py): which tile is where, how
separately eroded tiles are joined, and reading any part of the ground.

A tile is a square of the world. Its heights are at whole multiples of the
pixel, both of its edges included, so neighbours have their common edge twice.
"""

import json
import os

import numpy as np

import grids
from noise import smoothstep

SIDE = 2048.0  # metres
# Metres past its edges that a tile is eroded and kept: over twice that,
# neighbours are blended into each other.
BLEND = 32.0


class Tiles:
    def __init__(self, folder, size, side, pixel):
        """The tiles of a world of [size] metres, [side] metres each, in the
        directory [folder]."""
        self.folder, self.size, self.side, self.pixel = folder, size, side, pixel
        self.across = round(size / side)

    @classmethod
    def built(cls, folder):
        """(the tiles in [folder], its ground.json)."""
        with open(os.path.join(folder, "ground.json"), encoding="utf-8") as f:
            facts = json.load(f)
        return cls(folder, facts["size"], facts["tile"], facts["pixel"]), facts

    def names(self):
        """Every tile, row by row from the north-west: "x3z5" is the fourth from
        the west and the sixth from the north."""
        return [f"x{column}z{row}" for row in range(self.across) for column in range(self.across)]

    def place(self, name):
        column, row = name[1:].split("z")
        return int(column), int(row)

    def grid(self, name, margin=0.0):
        column, row = self.place(name)
        half = self.size / 2
        return grids.Grid(column * self.side - half, row * self.side - half, self.pixel,
                          round(self.side / self.pixel) + 1).grown(margin)

    def round_about(self, name):
        """The tile and its up to eight neighbours, in the order of names()."""
        column, row = self.place(name)
        return [f"x{c}z{r}" for r in range(row - 1, row + 2) for c in range(column - 1, column + 2)
                if 0 <= r < self.across and 0 <= c < self.across]

    def height_path(self, name):
        return os.path.join(self.folder, f"height_{name}.npy")

    def eroded_path(self, name):
        return os.path.join(self.folder, "eroded", f"{name}.npy")

    def join(self, name, there):
        """The ground of a tile out of what was eroded for it and for those of
        its neighbours that are in [there]. Beside an edge it goes over from one
        tile to the other, so that both have the same heights on it."""
        grid = self.grid(name)
        total, weights = np.zeros(grid.shape), np.zeros(grid.shape)
        step = round(self.side / self.pixel)
        more = round(BLEND / self.pixel)
        full = grid.count + 2 * more
        at = np.arange(full)
        ramp = smoothstep(np.minimum(at, full - 1 - at) / (2 * more))
        column, row = self.place(name)
        for other in self.round_about(name):
            if other not in there:
                continue
            c, r = self.place(other)
            eroded = np.load(self.eroded_path(other), mmap_mode="r")
            # Where the other's first height lies in this tile.
            top, left = (r - row) * step - more, (c - column) * step - more
            rows = slice(max(top, 0), min(top + full, grid.count))
            columns = slice(max(left, 0), min(left + full, grid.count))
            theirs = slice(rows.start - top, rows.stop - top), slice(columns.start - left, columns.stop - left)
            weight = np.outer(ramp[theirs[0]], ramp[theirs[1]])
            total[rows, columns] += weight * eroded[theirs]
            weights[rows, columns] += weight
        return total / weights

    def read(self, grid):
        """The ground at a grid of whole pixels; NaN where no tile is built."""
        found = np.full(grid.shape, np.nan, np.float32)
        every, step = round(grid.pixel / self.pixel), round(self.side / self.pixel)
        first_column, first_row = (round((v + self.size / 2) / self.pixel) for v in (grid.x0, grid.z0))
        rows, columns = first_row + every * np.arange(grid.count), first_column + every * np.arange(grid.count)
        for name in self.names():
            column, row = self.place(name)
            in_rows = (rows >= row * step) & (rows <= (row + 1) * step)
            in_columns = (columns >= column * step) & (columns <= (column + 1) * step)
            if in_rows.any() and in_columns.any() and os.path.exists(self.height_path(name)):
                height = np.load(self.height_path(name), mmap_mode="r")
                found[np.ix_(in_rows, in_columns)] = height[np.ix_(rows[in_rows] - row * step, columns[in_columns] - column * step)]
        return found


def save(path, values):
    """Writes [values] so that an interrupted run leaves no half a file."""
    with open(path + ".part", "wb") as f:
        np.save(f, values)
    os.replace(path + ".part", path)

"""Where the water is on the detailed ground (build_ground.py): the coast, the
lakes and the rivers of the coarse map, and the shape they give the ground.

- **A river** runs along the course that the coarse map traced, without the
  steps of its pixels, at the levels of map.json. Its bed is RIVER_DEPTH below
  that, RIVER_HALF_WIDTH to either side; its banks rise from there, to above
  the water. Where the ground beside it lies lower it is raised, so the
  water always lies between banks.
- **A lake** has its shore where the coarse map has it, and ground above its
  level all round, but for the rivers. It gets deeper away from its shore: where
  the ground under it comes up to its level, that is pressed down to a bed that
  slopes and rolls (#274), and what lies deeper stays as it is.
- **The coast** stays where it is: all land lies above the sea and all sea bed
  below it, but for the rivers' mouths.
"""

import numpy as np
from scipy import ndimage

import grids
import noise
import runoff
import terrain

RIVER_HALF_WIDTH = 7.0  # metres: of the bed, which is level across
RIVER_DEPTH = 1.5
BANK = 0.5  # tangent of a river's banks
BANK_REACH = 120.0  # metres from a river within which it shapes the ground
VALLEY = 30.0  # metres from its bed from where the ground may rise ever more steeply,
STEEPER = 0.012  # by this times the square of the metres past that: no cliff at BANK_REACH
RISE = 0.3  # metres: how far the ground beside water is above it, at least
CROWN = 4.0  # metres: how wide the raised ground beside a river is, more than the 2 m grid can miss
BEHIND_BANK = 0.25  # tangent: how the raised ground beside a river falls off, or steeper by the river's own fall
LAKE_EDGE = 0.4  # metres: how deep a lake is at its shore, at least
# How deep it is away from there, at least: this share of the lake's "depth", from
# this many metres inside its shore. Both roll with noise, whose longest waves are
# this many metres: by up to the second number times as much, more or less.
LAKE_SHARE, LAKE_SLOPE = (0.3, 0.8), (150.0, 0.5)
LAKE_ROLL = 220.0
LAKE_BUMPS = (40.0, 0.9, 3.0)  # and bumps on it: metres long, and high as a share of that depth, up to so many metres
LAKE_SOFT = 0.7  # how gradually the bed goes over into deeper ground, against that depth
SHORE = 24.0  # metres round a lake that are above its water
BEHIND_SHORE = 0.25  # tangent: how the ground may fall off from there,
SHORE_REACH = 200.0  # up to this many metres from the lake
COAST_STEP = 0.05  # metres: how far land is above the sea and sea bed below it, at least
FAST = 0.02  # tangent: a river that falls more than this is fast


def _line(river, world, lines):
    """The points [x, z, level, fall] of a river, about every 8 m. Its level at
    each cell of the coarse map is what map.json has."""
    cells, levels = list(river.cells), list(river.levels)
    row, column = divmod(cells[0], world.size)
    # An outflow starts in its lake, not beside it.
    for beside in ((r, c) for r in range(row - 1, row + 2) for c in range(column - 1, column + 2)):
        number = world.water[beside]
        if number > 0 and abs(world.lake_levels[number] - levels[0]) < 1e-6:
            cells, levels = [beside[0] * world.size + beside[1], *cells], [levels[0], *levels]
            break
    points = np.array([[*world.place_of(cell), level] for cell, level in zip(cells, levels)])
    halfway = np.arange(2 * len(points) - 1) / 2
    points = np.stack([np.interp(halfway, np.arange(len(points)), points[:, i]) for i in range(3)], axis=1)
    if river.joins:
        # The other river's course has been smoothed too: end in it, not beside it.
        other = lines[river.joins.feature["id"]]
        at = np.argmin(np.hypot(*(other[:, :2] - points[-1, :2]).T))
        points[-1, :2] = other[at, :2]
    ends = points[[0, -1], :2].copy()
    points[:, :2] = ndimage.gaussian_filter1d(points[:, :2], 5.0, axis=0, mode="nearest")
    points[[0, -1], :2] = ends
    along = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(points[:, :2], axis=0).T))]) + np.arange(len(points)) * 1e-3
    fall = ndimage.gaussian_filter1d(-np.gradient(points[:, 2], along), 6.0)
    return np.column_stack([points, fall])


class Waters:
    def __init__(self, world):
        """[world] is the coarse terrain.World."""
        self.sea_level, self.seed = world.sea_level, world.seed
        coarse = grids.over_world(world.layout["size"], world.pixel)
        # Metres inland. A hollow by the coast that the sea does not reach is land.
        inland = np.where(world.land, np.maximum(world.shore, 1.0), np.minimum(world.shore, -1.0))
        self._coast = grids.Layer(coarse, np.clip(inland, -200.0, 200.0))
        self.lake_depths = [lake["depth"] for lake in world.lakes]
        self.lakes = [(lake["id"], float(world.lake_levels[number]),
                       grids.Layer(coarse, np.maximum(world.lake_insides[number], -terrain.LAKE_MARGIN)))
                      for number, lake in enumerate(world.lakes, 1)]
        self.rivers = {}
        left = list(world.rivers)
        while left:
            # A river that joins another comes after it.
            river = next(r for r in left if not r.joins or r.joins.feature["id"] in self.rivers)
            self.rivers[river.feature["id"]] = _line(river, world, self.rivers)
            left.remove(river)

    def land(self, grid):
        """Which places of [grid] are land, lakes and rivers included."""
        return self._coast.at(grid) > 0

    def lakes_at(self, grid):
        """For each lake: (its level, metres inside its shore)."""
        return [(level, inside.at(grid)) for _, level, inside in self.lakes]

    def banks(self, grid):
        """How the rivers shape the ground: (what it is at most; what it is at
        least, before it is cut down to the first; how low the streams
        beside it can lie, which is about its bed, and lower beside a river that
        falls fast; which places are beds; and which are beds of slow rivers). A
        bed is at least 1.5 pixels wide."""
        half = max(RIVER_HALF_WIDTH, 0.75 * grid.pixel)
        edge = half + (RIVER_DEPTH + RISE) / BANK
        most = np.full(grid.shape, np.inf)
        least, base = np.full(grid.shape, -np.inf), np.full(grid.shape, -np.inf)
        beds, slow = np.zeros(grid.shape, bool), np.zeros(grid.shape, bool)
        for line in self.rivers.values():
            low, high = line[:, :2].min(axis=0) - BANK_REACH, line[:, :2].max(axis=0) + BANK_REACH
            last = (grid.count - 1) * grid.pixel
            if low[0] > grid.x0 + last or low[1] > grid.z0 + last or high[0] < grid.x0 or high[1] < grid.z0:
                continue
            away, level, fall = runoff.along_line(line, float(grid.x0), float(grid.z0), float(grid.pixel), grid.count, BANK_REACH)
            up = np.maximum(away - half, 0.0)
            bank = level - RIVER_DEPTH + BANK * up + STEEPER * np.maximum(up - VALLEY, 0.0) ** 2
            most = np.minimum(most, bank)
            near = np.isfinite(away)
            raised = np.minimum(bank, level + RISE - (BEHIND_BANK + np.maximum(fall, 0.0)) * np.maximum(away - edge - CROWN, 0.0))[near]
            least[near] = np.maximum(least[near], raised)
            base[near] = np.maximum(base[near], level[near] - RIVER_DEPTH - 2.0 * np.maximum(fall[near], 0.0) * away[near])
            beds |= away <= half
            slow |= (away <= half) & (fall < FAST)
        return most, least, base, beds, slow

    def level_at(self, grid):
        """The level of the water at each place where the layout has any, and
        NaN elsewhere. The ground is under water where it lies below that."""
        level = np.where(self.land(grid), np.nan, self.sea_level)
        for line in self.rivers.values():
            away, river, _ = runoff.along_line(line, float(grid.x0), float(grid.z0), float(grid.pixel), grid.count,
                                               RIVER_HALF_WIDTH + RIVER_DEPTH / BANK)
            level = np.where(np.isfinite(away), np.fmax(level, river), level)
        for lake, inside in self.lakes_at(grid):
            level = np.where(inside > 0, lake, level)
        return level

    def describe(self):
        """What water.json holds."""
        return {
            "river_half_width": RIVER_HALF_WIDTH, "river_depth": RIVER_DEPTH,
            # Metres from a river's line where the ground is above its water, on both sides.
            "river_reach": round(RIVER_HALF_WIDTH + (RIVER_DEPTH + RISE) / BANK + CROWN / 2, 3),
            "rivers": [{"id": name, "points": [[round(float(v), 3) for v in point[:3]] for point in line]}
                       for name, line in sorted(self.rivers.items())],
            "lakes": [{"id": name, "level": round(level, 3)} for name, level, _ in self.lakes],
        }

    def _lake_depth(self, grid, inside, depth, eroded):
        """How deep a lake is, [inside] metres from its shore: [depth] is the
        layout's, and [eroded] how far its level is above the eroded ground. That is
        more than what a lake has there at least, the more so the deeper that ground
        lies, so that nothing in its bed is flat."""
        x, z = grid.places()
        share = LAKE_SHARE[0] * (1.0 + LAKE_SHARE[1] * noise.fractal(x, z, self.seed, "lake_bed", LAKE_ROLL, 6))
        slope = LAKE_SLOPE[0] * (1.0 + LAKE_SLOPE[1] * noise.fractal(x, z, self.seed, "lake_slope", LAKE_ROLL, 2))
        out = np.clip(inside / slope, 0.0, 1.0)
        more = depth * share * (out + noise.smoothstep(out)) / 2
        length, high, most = LAKE_BUMPS
        more += np.minimum(high * more, most) * noise.fractal(x, z, self.seed, "lake_bumps", length, 4)
        soft = np.maximum(LAKE_SOFT * more, 1e-3)
        return LAKE_EDGE + more + soft * np.logaddexp(0.0, (eroded - LAKE_EDGE - more) / soft)

    def shape(self, grid, height):
        """[height] with the coast, the lakes and the rivers in it. What it
        gives at a place depends only on the height there."""
        land = self.land(grid)
        height = np.where(land, np.maximum(height, self.sea_level + COAST_STEP), np.minimum(height, self.sea_level - COAST_STEP))
        lake = np.zeros(grid.shape, bool)
        for depth, (level, inside) in zip(self.lake_depths, self.lakes_at(grid)):
            shore = land & (inside <= 0) & (inside > -SHORE_REACH)
            height = np.where(shore, np.maximum(height, shore_height(level, inside)), height)
            here = inside > 0
            if here.any():
                height = np.where(here, level - self._lake_depth(grid, inside, depth, level - height), height)
            lake |= here
        most, least, *_ = self.banks(grid)
        height = np.where(land & ~lake, np.maximum(height, least), height)
        return np.minimum(height, most).astype(np.float32)


def shore_height(level, inside):
    """How high the ground beside a lake is at least: a low bank all round,
    which falls off to the ground behind it."""
    return level + RISE - BEHIND_SHORE * np.maximum(-inside - SHORE, 0.0)

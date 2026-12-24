"""Where the water is on the detailed ground (build_ground.py): the coast, the
lakes and the rivers of the coarse map, and the shape they give the ground.

- **A river** runs along the course that courses.py gives it, at the levels of map.json,
  and has a width and a depth of its own at each point. Its bed is level across; its banks
  rise from there, to above the water: steep along a small stream, and low along a big slow
  river. Where the ground beside it lies lower it is raised, so the water always lies
  between banks. A stream narrower than the grid can carry has a bed just wide enough to
  have a height in it at every place along it, NARROW pixels to either side: on the 2 m
  grid its water is some 3 m wide.
- **A lake** has its shore where the coarse map has it, and ground above its
  level all round, but for the rivers. It gets deeper away from its shore: where
  the ground under it comes up to its level, that is pressed down to a bed that
  slopes and rolls (#274), and what lies deeper stays as it is.
- **The coast** stays where it is: all land lies above the sea and all sea bed
  below it, but for the rivers' mouths.
"""

import numpy as np
from scipy import ndimage

import courses
import grids
import noise
import runoff
import terrain
from courses import DEPTH, WIDTH

PIXEL = 2.0  # metres: of the detailed ground
# How far a river's bed goes to either side at least, in pixels: more than half the
# diagonal of one, so that the line of a river is never farther from a height in its bed.
NARROW = 0.72
# Tangents of a river's banks: of a big slow river, and of a small stream or one that
# falls fast. A bank can always be walked out of.
LOW_BANK, STEEP_BANK = 0.24, 0.85
SMALL = (3.0, 16.0)  # metres wide: a small stream, and a river that no longer is
STEEP_FOR, VALLEY_SIDE = 4.0, 0.5  # metres from its bed that a bank stays that steep, and how steep it may still be then
STEEP_FALL = 0.12  # tangent: a river that falls so much has the steepest banks
BANK_REACH = 120.0  # metres from its water within which a river shapes the ground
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


FAR = 1e6  # metres to a river that is not near
BANK_SLOPE = 6  # the column of _with_banks()


class Banks:
    """How the rivers shape the ground of a grid: what it is at [most]; what it is at
    [least], before it is cut down to the first; how low the streams beside a river can lie
    ([base]), which is about its bed, and lower beside a river that falls fast; the same as
    [least], but down at the bed ([low]); which places are [beds]; and which are beds of
    [slow] rivers."""

    def __init__(self, shape):
        self.most = np.full(shape, np.inf)
        self.least, self.base, self.low = (np.full(shape, -np.inf) for _ in range(3))
        self.beds, self.slow = np.zeros(shape, bool), np.zeros(shape, bool)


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
        # By id: the points of courses.COLUMNS, and more, as in _with_banks().
        self.rivers = {river.feature["id"]: _with_banks(river.line) for river in world.rivers}

    def land(self, grid):
        """Which places of [grid] are land, lakes and rivers included."""
        return self._coast.at(grid) > 0

    def lakes_at(self, grid):
        """For each lake: (its level, metres inside its shore)."""
        return [(level, inside.at(grid)) for _, level, inside in self.lakes]

    def rivers_at(self, grid, reach):
        """For each river near [grid]: (metres to its middle, FAR beyond [reach] from its
        water; and its level, width, depth, fall and the slope of its banks there)."""
        for line in self.rivers.values():
            if runoff.is_near(line, grid.x0, grid.z0, grid.pixel, grid.count, reach + line[:, WIDTH].max() / 2):
                away, values = runoff.along_line(line, float(grid.x0), float(grid.z0), float(grid.pixel), grid.count,
                                                 float(reach + line[:, WIDTH].max() / 2))
                values[np.isinf(away)], away[np.isinf(away)] = 1.0, FAR  # numbers that one can calculate with
                yield away, *np.moveaxis(values, -1, 0)

    def banks(self, grid):
        """How the rivers shape the ground of [grid]: its Banks."""
        found = Banks(grid.shape)
        for away, level, width, depth, fall, slope in self.rivers_at(grid, BANK_REACH):
            half = _bed(width, depth, slope, grid.pixel)
            edge = half + (depth + RISE) / slope
            up = np.maximum(away - half, 0.0)
            near = away < FAR
            rise = slope * up - np.maximum(slope - VALLEY_SIDE, 0.0) * np.maximum(up - STEEP_FOR, 0.0)
            bank = np.where(near, level - depth + rise + STEEPER * np.maximum(up - VALLEY, 0.0) ** 2, np.inf)
            found.most = np.minimum(found.most, bank)
            fall = np.maximum(fall, 0.0)
            raised = np.minimum(bank, level + RISE - (BEHIND_BANK + fall) * np.maximum(away - edge - CROWN, 0.0))
            for name, height in (("least", raised), ("low", raised - depth - RISE), ("base", level - depth - 2.0 * fall * away)):
                setattr(found, name, np.maximum(getattr(found, name), np.where(near, height, -np.inf)))
            found.beds |= away <= half
            found.slow |= (away <= half) & (fall < FAST)
        return found

    def level_at(self, grid):
        """The level of the water at each place where the layout has any, and
        NaN elsewhere. The ground is under water where it lies below that."""
        level = np.where(self.land(grid), np.nan, self.sea_level)
        for away, river, width, depth, _, slope in self.rivers_at(grid, 2 * NARROW * PIXEL):
            level = np.where(away <= _bed(width, depth, slope, PIXEL) + depth / slope, np.fmax(level, river), level)
        for lake, inside in self.lakes_at(grid):
            level = np.where(inside > 0, lake, level)
        return level

    def describe(self):
        """What water.json holds. The last column of a river is how many metres from its line
        the ground is above its water, on both sides."""
        def points(line):
            reach = _bed(line[:, WIDTH], line[:, DEPTH], line[:, BANK_SLOPE], PIXEL) + (line[:, DEPTH] + RISE) / line[:, BANK_SLOPE] + CROWN / 2
            return [[*point, round(float(bank), 2)] for point, bank in zip(courses.points_of(line[:, :5]), reach)]

        return {
            "river_columns": [*courses.COLUMNS, "bank"],
            "rivers": [{"id": name, "points": points(line)} for name, line in sorted(self.rivers.items())],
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
        banks = self.banks(grid)
        height = np.where(land & ~lake, np.maximum(height, banks.least), height)
        return np.minimum(height, banks.most).astype(np.float32)


def shore_height(level, inside):
    """How high the ground beside a lake is at least: a low bank all round,
    which falls off to the ground behind it."""
    return level + RISE - BEHIND_SHORE * np.maximum(-inside - SHORE, 0.0)


def _with_banks(line):
    """[line], and at each point the fall of its water and the slope of its banks, both
    as tangents: steep along a small stream and one that falls fast, low along a big slow
    one."""
    fall = courses.fall_of(line)
    small = 1.0 - noise.smoothstep((line[:, WIDTH] - SMALL[0]) / (SMALL[1] - SMALL[0]))
    slope = LOW_BANK + (STEEP_BANK - LOW_BANK) * np.maximum(small, noise.smoothstep(fall / STEEP_FALL))
    return np.column_stack([line, fall, slope])


def _bed(width, depth, slope, pixel):
    """How far the bed of a river goes to either side, before it rises to its banks: so that
    the water is as wide as it should be, but at least so far that the bed of a small stream
    has no gaps on a grid of this [pixel]."""
    return np.maximum(width / 2 - depth / slope, NARROW * pixel)

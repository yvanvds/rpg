"""Where the water is on the detailed ground (build_ground.py): the coast, the
lakes and the rivers of the coarse map, and the shape they give the ground.

- **A river** runs along the course that courses.py gives it, at the levels of map.json,
  and has a width and a depth of its own at each point. Its bed is level across; its banks
  rise from there, to above the water: steep along a small stream, and low along a big slow
  river. Where the ground beside it lies lower it is raised, so the water always lies
  between banks. A stream narrower than the grid can carry has a bed just wide enough to
  have a height in it at every place along it, NARROW pixels to either side: on the 2 m
  grid its water is some 3 m wide.
- **A large river** (#304), one for ships or an arm of it, lies in a flood plain: flat ground just
  above its water, which rolls a little and goes over into the sides of the valley. Its bed is
  deepest in the channel. In a bend that lies at the outer side, under a steep bank, and at
  the inner side the bed comes up slowly to a bar. The plain is worked out for all large rivers
  together, so between two arms it goes over from the level of one to that of the other.
- **A lake** has its shore where the coarse map has it, and ground above its
  level all round, but for the rivers. It gets deeper away from its shore: where
  the ground under it comes up to its level, that is pressed down to a bed that
  slopes and rolls (#274), and what lies deeper stays as it is.
- **The coast** stays where it is: all land lies above the sea and all sea bed
  below it, but for the rivers' mouths.
"""

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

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


# -- Large rivers
LARGE = (40.0, 90.0)  # metres wide: a river that is none of them, and one that is. An arm always is.
# Tangents of the bed at the edge of the water, and of the bank above it: on a straight stretch, at the
# inner side of a sharp bend, where the bar is, and at the outer side.
BED_EDGE, BANK_EDGE = (0.16, 0.07, 0.5), (0.2, 0.045, 0.7)
BENDS_AT = 2.2  # how far from its middle a bend shows in the bed: from the half of its width by this
POOL, HOLES = 0.3, 0.7  # how much deeper the channel is at the outer side; metres that it has holes deeper than it should be
WANDERS = (0.07, 85.0)  # its edge is no even line: so many times the width more or less, in waves of so many metres
UNEVEN_BANK = (0.55, 170.0)  # and a straight stretch has bars and steep banks too: how much of those of a bend
# The plain: how wide it is at either side, in widths of the river, at least and at most, in waves of so many metres.
PLAIN, PLAIN_WAVES = (0.45, 1.7), 800.0
# Metres that it lies above the water: at least, and about; the same in a marsh; and its waves, long and high.
PLAIN_LEAST, PLAIN_HIGH, MARSH_HIGH, PLAIN_ROLL = 0.35, 1.25, 0.62, (95.0, 0.9)
BESIDE_SMALL = 0.35  # tangent: how steep a bank is at most where a small river comes in
LEVEE = (0.45, 28.0)  # metres that it is higher beside the river, and over how many metres it gets lower
# The valley opens out before the erosion begins: its sides behind the plain are no steeper than this
# tangent then, which they reach over about so many metres, and from so many metres on they may be as steep
# as they like. Those distances vary by a part of them, in waves of so many metres. Once the
# erosion has begun, the sides may be so many times as steep, or it would leave nothing on them.
SIDES, SIDES_FROM, SIDES_FAR, SIDES_ERODED = 0.62, 55.0, 450.0, 3.0
SPURS = (0.4, 420.0)
FALLS_OFF = 0.022  # tangent: how the plain falls off behind that, where the land there is lower than the river
DRAINS = 0.003  # tangent: how a stream falls on its way through the plain, at most
PLAIN_REACH = 900.0  # metres from the river past which it does nothing
NO_LIMIT, LOWEST = 2000.0, -50.0  # metres: higher than any ground, and lower than any beside a river
# How the plain goes down to the coast: its tangent, and the metres inland between which it no longer does.
ONTO_BEACH, INLAND = 0.012, (90.0, 190.0)

VALLEYS_AT = 16.0  # metres a pixel: of the first stage of the erosion

FAR = 1e6  # metres to a river that is not near
BANK_SLOPE, IS_LARGE = 6, 7  # columns of _with_banks()


class Banks:
    """How the rivers shape the ground of a grid: what it is at [most]; what it is at
    [least], before it is cut down to the first; how low the streams beside a river can lie
    ([base]), which is about its bed, and lower beside a river that falls fast; the same as
    [least], but down at the bed ([low]); which places are [beds]; and which are beds of
    [slow] rivers. [plain] is how high the flood plain of the large rivers is at most, and at
    least, or None; both are in [most] and [least] too."""

    def __init__(self, shape):
        self.most = np.full(shape, np.inf)
        self.least, self.base, self.low = (np.full(shape, -np.inf) for _ in range(3))
        self.beds, self.slow = np.zeros(shape, bool), np.zeros(shape, bool)
        self.plain = None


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
        self.rivers = {river.feature["id"]: _with_banks(river.line, bool(river.arm_of)) for river in world.rivers}
        self._plain = self._flood_plain(world, coarse)

    def land(self, grid):
        """Which places of [grid] are land, lakes and rivers included."""
        return self._coast.at(grid) > 0

    def lakes_at(self, grid):
        """For each lake: (its level, metres inside its shore)."""
        return [(level, inside.at(grid)) for _, level, inside in self.lakes]

    def rivers_at(self, grid, reach):
        """For each river near [grid]: (metres to its middle, FAR beyond [reach] from its
        water; its level, width, depth, fall and the slope of its banks there; how much it is
        a large one, 0 to 1; how it bends, as courses.bend_of(); and on which side of it, 1 to its
        right and -1 to its left). Those that are large somewhere come last."""
        for line in sorted(self.rivers.values(), key=lambda line: line[:, IS_LARGE].max() > 0):
            if runoff.is_near(line, grid.x0, grid.z0, grid.pixel, grid.count, reach + line[:, WIDTH].max() / 2):
                away, values = runoff.along_line(line, float(grid.x0), float(grid.z0), float(grid.pixel), grid.count,
                                                 float(reach + line[:, WIDTH].max() / 2))
                values[np.isinf(away)], away[np.isinf(away)] = 1.0, FAR  # numbers that one can calculate with
                yield away, *np.moveaxis(values, -1, 0)

    def banks(self, grid):
        """How the rivers shape the ground of [grid]: its Banks."""
        found, waves, small = Banks(grid.shape), None, None
        for away, level, width, depth, fall, slope, large, bend, side in self.rivers_at(grid, BANK_REACH):
            half = _bed(width, depth, slope, grid.pixel)
            edge = _edge(half, width, depth, slope, large)
            up = np.maximum(away - half, 0.0)
            near = away < FAR
            rise = slope * up - np.maximum(slope - VALLEY_SIDE, 0.0) * np.maximum(up - STEEP_FOR, 0.0)
            bank = np.where(near, level - depth + rise + STEEPER * np.maximum(up - VALLEY, 0.0) ** 2, np.inf)
            fall = np.maximum(fall, 0.0)
            raised = np.minimum(bank, level + RISE - (BEHIND_BANK + fall) * np.maximum(away - edge - CROWN, 0.0))
            base, in_bed = level - depth - 2.0 * fall * away, away <= half
            low = raised - depth - RISE
            if (near & (large > 0)).any():
                if waves is None:
                    # The small ones come first: the banks of a large one leave theirs as they are.
                    waves, small = self._waves(grid), found.least.copy()
                theirs = _large_bank(away, level, width, depth, large, bend, side, waves, small)
                bank, raised, base, low = (np.where(near, mine + large * (other - mine), mine)
                                           for mine, other in zip((np.minimum(bank, NO_LIMIT), raised, base, low), theirs[:4]))
                bank = np.where(near, bank, np.inf)
                in_bed = np.where(large > 0.5, theirs[4], in_bed)
            found.most = np.minimum(found.most, bank)
            for name, height in (("least", raised), ("low", low), ("base", base)):
                setattr(found, name, np.maximum(getattr(found, name), np.where(near, height, -np.inf)))
            found.beds |= in_bed & near
            found.slow |= in_bed & near & (fall < FAST)
        self._lay_plain(grid, found)
        return found

    def _waves(self, grid):
        """What makes a large river uneven, -1 to 1: (its edge, its banks, its bed)."""
        x, z = grid.places()
        return tuple(np.clip(1.5 * noise.fractal(x, z, self.seed, name, length, octaves), -1.0, 1.0)
                     for name, length, octaves in (("river_edge", WANDERS[1], 3), ("river_banks", UNEVEN_BANK[1], 2), ("river_bed", 60.0, 3)))

    def _flood_plain(self, world, coarse):
        """The flood plain of the large rivers, as layers: (how high the ground beside them can
        be in the plain, without its waves; how high it is at least; how low the streams in it lie
        at least; and how many metres behind the plain each place is); or None without a large river."""
        points = []
        for name, line in self.rivers.items():
            every = line[:: round(coarse.pixel / courses.STEP)]
            along = np.arange(len(every)) * coarse.pixel / PLAIN_WAVES
            wide = np.clip(0.5 + 0.9 * noise.fractal(along, np.full_like(along, 0.37), self.seed, name + "_plain", 1.0, 2), 0.0, 1.0)
            reach = every[:, WIDTH] * (PLAIN[0] + (PLAIN[1] - PLAIN[0]) * wide)
            # Not under the sea.
            keep = (every[:, IS_LARGE] > 0) & (every[:, courses.LEVEL] > self.sea_level + 0.005)
            points.append(np.column_stack([every[:, [0, 1, courses.LEVEL, WIDTH, IS_LARGE]], reach])[keep])
        points = np.concatenate(points)
        if not len(points):
            return None
        x, z = coarse.places()
        nearest, _ = cKDTree(points[:, :2]).query(np.column_stack([x.ravel(), z.ravel()]), distance_upper_bound=PLAIN_REACH + points[:, 3].max())
        cells = np.flatnonzero(np.isfinite(nearest))
        fields = np.zeros((4, len(cells)))
        for first in range(0, len(cells), 4096):
            part = slice(first, first + 4096)
            here = cells[part]
            to_water = np.hypot(x.flat[here][:, None] - points[:, 0], z.flat[here][:, None] - points[:, 1]) - points[:, 3] / 2
            weight = points[:, 4] / (np.maximum(to_water, 0.0) + 12.0) ** 4
            total = weight.sum(axis=1)
            fields[0, part] = np.maximum(to_water.min(axis=1), 0.0)
            for i, column in enumerate((2, 4, 5), 1):
                fields[i, part] = (weight * points[:, column]).sum(axis=1) / total
        away, level, large, reach = fields
        marsh = world.marsh.flat[cells]
        behind = np.maximum(away - reach, 0.0)
        high = PLAIN_HIGH + (MARSH_HIGH - PLAIN_HIGH) * marsh + LEVEE[0] * np.exp(-(away / LEVEE[1]) ** 2)
        high = high + 40.0 * (1.0 - large) ** 2
        least = PLAIN_LEAST - FALLS_OFF * behind - 6.0 * (1.0 - large)
        streams = 0.05 + DRAINS * np.minimum(away, reach) - FALLS_OFF * behind - 6.0 * (1.0 - large)
        layers = []
        for values, nothing in ((level + high, 0.0), (level + least, LOWEST), (level + streams, LOWEST), (behind, PLAIN_REACH)):
            whole = np.full(coarse.count ** 2, nothing)
            whole[cells] = np.maximum(values, LOWEST)
            layers.append(grids.Layer(coarse, whole.reshape(coarse.shape)))
        return layers

    def _lay_plain(self, grid, found):
        """Lays the flood plain of the large rivers into the Banks [found]."""
        if self._plain is None:
            return
        high, least, streams, behind = (layer.at(grid).astype(np.float64) for layer in self._plain)
        near = behind < 0.8 * PLAIN_REACH
        if not near.any():
            return
        x, z = grid.places()
        behind = np.maximum(behind, 0.0) * (1.0 + SPURS[0] * noise.fractal(x, z, self.seed, "spurs", SPURS[1], 3))
        sides = SIDES * (np.sqrt(behind ** 2 + SIDES_FROM ** 2) - SIDES_FROM) + STEEPER * np.maximum(behind - SIDES_FAR, 0.0) ** 2
        high += sides * (1.0 if grid.pixel >= VALLEYS_AT else SIDES_ERODED)
        length, tall = PLAIN_ROLL
        high += tall * noise.fractal(x, z, self.seed, "plain", length, 5)
        inland = np.maximum(self._coast.at(grid, 1), 0.0)
        beach = ONTO_BEACH * inland + 60.0 * noise.smoothstep((inland - INLAND[0]) / (INLAND[1] - INLAND[0])) ** 2
        least = np.minimum(least, self.sea_level + COAST_STEP + beach)
        found.least = np.maximum(found.least, least)
        for name in ("low", "base"):
            setattr(found, name, np.maximum(getattr(found, name), np.minimum(streams, least)))
        # But the bank of another river stands above it.
        high = np.where(near, np.maximum(high, found.least + 0.05), NO_LIMIT)
        found.most = np.minimum(found.most, np.where(near, high, np.inf))
        found.plain = high, least

    def level_at(self, grid):
        """The level of the water at each place where the layout has any, and
        NaN elsewhere. The ground is under water where it lies below that."""
        level = np.where(self.land(grid), np.nan, self.sea_level)
        for away, river, width, depth, _, slope, large, *_ in self.rivers_at(grid, 2 * NARROW * PIXEL + 12.0):
            reach = _bed(width, depth, slope, PIXEL) + depth / slope + large * WANDERS[0] * width
            level = np.where(away <= reach, np.fmax(level, river), level)
        for lake, inside in self.lakes_at(grid):
            level = np.where(inside > 0, lake, level)
        return level

    def describe(self):
        """What water.json holds. The last column of a river is how many metres from its line
        the ground is above its water, on both sides."""
        def points(line):
            half = _bed(line[:, WIDTH], line[:, DEPTH], line[:, BANK_SLOPE], PIXEL)
            reach = _edge(half, line[:, WIDTH], line[:, DEPTH], line[:, BANK_SLOPE], line[:, IS_LARGE]) + CROWN / 2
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
        if banks.plain is not None:
            # The other ground goes over into the plain without an edge.
            high, low = banks.plain
            height = np.where(land & ~lake, _least_of(-_least_of(-height, -low, 1.5), high, 2.0), height)
        height = np.where(land & ~lake, np.maximum(height, banks.least), height)
        return np.minimum(height, banks.most).astype(np.float32)


def shore_height(level, inside):
    """How high the ground beside a lake is at least: a low bank all round,
    which falls off to the ground behind it."""
    return level + RISE - BEHIND_SHORE * np.maximum(-inside - SHORE, 0.0)


def _with_banks(line, arm=False):
    """[line], and at each point the fall of its water; the slope of its banks, both as
    tangents: steep along a small stream and one that falls fast, low along a big slow
    one; how much it is a large river, which an [arm] always is; and how it bends."""
    fall = courses.fall_of(line)
    small = 1.0 - noise.smoothstep((line[:, WIDTH] - SMALL[0]) / (SMALL[1] - SMALL[0]))
    slope = LOW_BANK + (STEEP_BANK - LOW_BANK) * np.maximum(small, noise.smoothstep(fall / STEEP_FALL))
    return np.column_stack([line, fall, slope, how_large(line, arm), courses.bend_of(line)])


def how_large(line, arm):
    """How much a river is a large one at each of its points, 0 to 1. An [arm] always is."""
    return np.ones(len(line)) if arm else noise.smoothstep((line[:, WIDTH] - LARGE[0]) / (LARGE[1] - LARGE[0]))


def _large_bank(away, level, width, depth, large, bend, side, waves, small):
    """The ground of a large river, as Banks has it: (at most, at least, the base of the streams
    beside it, the least while it is eroded, which places are in its water). [small] is how
    high the banks of the small rivers are at least."""
    edge, banks, bed = waves
    half = width * (0.5 + WANDERS[0] * edge)
    across = np.clip(BENDS_AT * side * away / half, -1.0, 1.0)
    # 1 at the inner side of a sharp bend, and -1 at the outer side.
    inner = np.clip(bend * across + UNEVEN_BANK[0] * banks * np.abs(across), -1.0, 1.0)

    def slope(of):
        return of[0] + (of[1] - of[0]) * np.maximum(inner, 0.0) + (of[2] - of[0]) * np.maximum(-inner, 0.0)

    inside = half - away
    channel = depth * (1.0 + POOL * np.maximum(-inner, 0.0)) + HOLES * (0.5 + 0.5 * bed)
    down = _least_of(slope(BED_EDGE) * np.maximum(inside, 0.0), channel, 1.0)
    outside = np.maximum(-inside, 0.0)
    most = level + np.where(inside > 0, -down, slope(BANK_EDGE) * outside + STEEPER * np.maximum(outside - VALLEY, 0.0) ** 2)
    # Beside a river that comes in from higher up it is as high as the bank of that.
    most = np.where(inside < 0, np.maximum(most, np.minimum(small, level + BESIDE_SMALL * outside)), most)
    # As far as its water can come, wherever its edge is.
    least = np.minimum(most, level + RISE - 0.05 * np.maximum(away - (0.5 + WANDERS[0]) * width - RISE / BANK_EDGE[1] - CROWN, 0.0))
    streams = level + 0.05 + DRAINS * outside
    return most, least, streams, np.minimum(least, streams), inside >= 0


def _edge(half, width, depth, slope, large):
    """How far from the middle of a river, whose bed goes [half] to either side, its banks are above
    its water: of a large one so far as its uneven edge comes anywhere."""
    edge = half + (depth + RISE) / slope
    return edge + large * np.maximum((0.5 + WANDERS[0]) * width + RISE / BANK_EDGE[1] - edge, 0.0)


def _least_of(a, b, soft):
    """The lower of the two, and rounded where they meet."""
    near = np.maximum(soft - np.abs(a - b), 0.0) / soft
    return np.minimum(a, b) - near * near * soft / 4.0


def _bed(width, depth, slope, pixel):
    """How far the bed of a river goes to either side, before it rises to its banks: so that
    the water is as wide as it should be, but at least so far that the bed of a small stream
    has no gaps on a grid of this [pixel]."""
    return np.maximum(width / 2 - depth / slope, NARROW * pixel)

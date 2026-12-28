"""The brooks and rills of the detailed ground (build_ground.py, #291;
docs/design/world-building.md, "The brooks"): all running water that is too small for the
layout. They are worked out from the ground, after the erosion, and cut into it.

- **The water**: rain falls on all land, as much as the biome says (data/world/streams.json), and
  runs down over the ground, every 2 m of it. Where enough comes together it is a rill, and
  where still more does, a stream begins.
- **A stream** follows that way down to the first water it comes to: a river, a lake, the sea or a
  stream that was laid before it. So the whole is a tree, and nothing crosses.
- **Its size** is that of courses.py for the same land, but it starts narrower: about 1 m where
  a stream has just begun, and less at its spring.
- **Its course** is that way without the steps of the grid, in bends. They are small where it
  falls fast or lies in a gully. It lies in a small bed of its own, which falls in steps on
  steep ground.
- **A rill** has no water of its own: only a gully and, in the paint, its stones.

A bed on a grid of 2 m is some 3 m wide at least, and the water of a brook narrower than that. So the
water is no part of that grid: build_water.py lays a ribbon of it along the line, as wide as the
brook, which goes down into the bed at both its edges. Its level here is that of the finished
ground: just above the bed, all along.

All of it is done for the whole continent at once, so it does not know of any tiles.
"""

import heapq
import json
import os

import numpy as np
from numba import njit
from scipy import ndimage

import courses
import grids
import noise
import runoff
import terrain
import waters
from waters import NARROW

COLUMNS = ["x", "z", "level", "width", "depth"]
X, Z, LEVEL, WIDTH, DEPTH = range(5)
SETTINGS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "world", "streams.json")
RAINS = [*terrain.BIOMES[2:], "mountains"]  # what the settings have a "rain" for

STEP = 1.5  # metres between the points of a stream
SPRING = 0.35  # metres: how wide a stream is without any land, as courses.SPRING for a river
POOL = (1.7, 2.3, 2.3)  # metres: the water that stands at its spring: how wide it is, where its middle is, and half its length
OPENS = (0.35, 30.0)  # at its spring it is this part as wide, and so many metres on as wide as it should be
SHORTEST = 70.0  # metres: a shorter one stays a rill
BANKS_REACH, ONTO_BANK = 14.0, 0.05  # metres beside a river where its raised banks don't count for the water, and the tangent there
BESIDE_RIVER = (80.0, 1.2)  # metres beside a river, and how much the land there counts as higher for them at most, if it is lower than the river
# Metres from other water at which a stream turns to it, if it is no higher above it than that; or it would run along beside it.
TURNS_TO = (12.0, 2.5)
# How uneven the ground is for the water: metres long; metres high for its slope, up to such a slope; and on level ground.
UNEVEN = (46.0, 6.0, 0.22, 0.12)
SPREADS = 2.0  # above a rill the water spreads over the slope: by its fall, to this power
SMOOTH = 7.0  # metres: how far the steps of the grid are smoothed out
# Bends, in metres: (how long by its width, at least and at most; how far to the side, as a part of that),
# and longer ones of its valley (how long, and how far to the side).
BENDS, WANDERS = (11.0, 11.0, 60.0, 0.27), (85.0, 7.0)
TIGHTEST = 1.6  # metres from the inner bank of a bend to its middle, at least: or its bed cuts into its own bank
CALM = (0.02, 0.2, 0.4)  # as in courses.py: by its fall, how much of them is left
HIGHER, LOWER = 0.7, 0.5  # metres that the ground beside its way may be higher or lower where it winds
APART = 4.0  # metres that are left between two streams, or they become one
SINKS = (0.22, 0.1)  # metres that its water lies below the ground, and so much more for each metre of width
SHALLOW = 0.05  # metres of water at the edge of its bed
LIES_ON = 0.04  # metres that the water stands above the ground in the middle of a stream, at least
# Its bank and its small valley: the tangent beside its bed, how much steeper it gets with each metre, and up to what.
# Not steep at once: on a grid of 2 m that would be a row of lumps.
BANK, BANK_STEEPER, VALLEY_SIDE = 0.16, 0.16, 0.42
VALLEY = 9.0  # metres from its bed up to which it shapes the ground, ever less
LIP, FALLS_OFF = 0.1, 0.25  # metres that the ground beside it is above its water at least, for LIP_WIDE; and how it falls off
LIP_WIDE = 1.6
# Steps: (tangents from where to where it falls in them, and where it no longer does; metres
# from one to the next, at least and at most; how high they are at most).
STEPS = (0.045, 0.09, 0.3, 0.5), (4.5, 13.0), 0.75
COMES_DOWN = (0.3, 0.03)  # tangent: how steeply a stream ends in the lower one that it joins, and how much more a metre before that
INTO_RIVER = (0.05, 0.16, 3.0)  # metres above a river: at its bank, and after so many metres
GULLY = (0.1, 0.32)  # metres deep: a rill where it begins, and where a stream would
CLEAR = 70.0  # metres from a fixed point that streams keep
MATCH = 200.0  # metres from its place that a stream with a name may be
# Wetness: how long a slope has to be, as m2 of rain for each metre across it and its tangent, from where it
# is a bit damp up to where it is soaked; and beside water: metres above it, and away from it.
SOAKED, BESIDE = (60.0, 30000.0), (1.2, 22.0)


class SettingsError(Exception):
    pass


def read_settings(path=SETTINGS):
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
    missing = {"rain", "stream", "rill", "names"} - set(settings)
    if missing:
        raise SettingsError(f"it has no {', '.join(sorted(missing))}")
    unknown = set(settings["rain"]) ^ set(RAINS)
    if unknown:
        raise SettingsError(f"\"rain\" must have {', '.join(RAINS)}, each once; look at {', '.join(sorted(unknown))}")
    if not 0 < settings["rill"] < settings["stream"]:
        raise SettingsError("a rill must need less water than a stream, and more than none")
    ids = [name["id"] for name in settings["names"]]
    if len(set(ids)) < len(ids):
        raise SettingsError("two names have the same id")
    return settings


def water_near(rivers, grid, height):
    """For the Waters [rivers], and the ground [height] at [grid] with those in it: (the level of the water, in it and up to
    where the banks are above it, and NaN elsewhere; which places are under water; and how high the ground is for the
    water that runs over it: without the raised banks of the rivers, which would lead it along beside them, and
    slightly uneven, or it would run straight down every smooth slope)."""
    land = rivers.land(grid)
    level = np.where(land, np.nan, rivers.sea_level)
    wet, way = ~land, height.astype(np.float64)
    for away, river, width, depth, _, slope, large, *_ in rivers.rivers_at(grid, BESIDE_RIVER[0] + 20.0):
        half = waters._bed(width, depth, slope, waters.PIXEL)
        edge = waters._edge(half, width, depth, slope, large)
        level = np.where(away <= edge + waters.CROWN / 2 + 2 * grid.pixel, np.fmax(level, river), level)
        wet |= (away <= edge) & (height < river)
        bank = river + 0.05 + ONTO_BANK * np.maximum(away - half, 0.0)
        way = np.where(away <= edge + BANKS_REACH, np.minimum(way, bank), way)
        # And where the land beside it lies lower than the river, a stream still runs into it, and not along beside it.
        way = np.where(away <= edge + BESIDE_RIVER[0], np.maximum(way, np.minimum(river + 0.05 + 0.004 * away, way + BESIDE_RIVER[1])), way)
    for lake, inside in rivers.lakes_at(grid):
        # A river that comes to it can still be higher there.
        level = np.where(inside > 0, lake, np.where(inside > -waters.SHORE, np.fmax(level, lake), level))
        wet |= inside > 0
    x, z = grid.places()
    steep = ndimage.gaussian_filter(np.hypot(*np.gradient(height, grid.pixel)), 6.0)
    length, high, most, least = UNEVEN
    way += (least + high * np.minimum(steep, most)) * noise.fractal(0.8 * x - 0.6 * z, 0.6 * x + 0.8 * z, rivers.seed, "way_of_streams", length, 4)
    return level.astype(np.float32), wet, np.where(wet, level, way).astype(np.float32)


def _what_is_at(rivers, x, z):
    """The id of the river or the lake at a place under water, or "sea"."""
    at = grids.Grid(x, z, waters.PIXEL, 1)
    best, found = 16.0, "sea"
    for name, _, inside in rivers.lakes:
        away = -float(inside.at(at)[0, 0])
        if away <= 0:
            return name
        if away < best:  # On its shore.
            best, found = away, name
    if found != "sea" or rivers.land(at)[0, 0]:
        for name, line in rivers.rivers.items():
            away = float((np.hypot(line[:, 0] - x, line[:, 1] - z) - line[:, courses.WIDTH] / 2).min())
            if away < best:
                best, found = away, name
    return found


# -- The water on the ground -----------------------------------------------------


@njit(cache=True)
def flood(height, ends):
    """As runoff.flood(), for a map of the whole world: in half the memory, and it does not go over the sea."""
    n, m = height.shape
    step = np.float32(1e-3)
    ground = height.copy()
    parent = np.full(n * m, -1, np.int32)
    floor = np.zeros(n * m, np.float32)
    done = np.zeros(n * m, np.bool_)
    heap = [(np.float32(0), np.int64(0))]
    heap.pop()
    for r in range(n):
        for c in range(m):
            edge = r == 0 or c == 0 or r == n - 1 or c == m - 1
            if ends[r, c] or edge:
                cell = r * m + c
                floor[cell] = ground[r, c]
                done[cell] = True
                beside = edge
                if not edge:
                    for dr in range(-1, 2):
                        for dc in range(-1, 2):
                            beside |= not ends[r + dr, c + dc]
                if beside:
                    heap.append((ground[r, c], np.int64(cell)))
    heapq.heapify(heap)
    while heap:
        level, cell = heapq.heappop(heap)
        r, c = cell // m, cell % m
        for dr in range(-1, 2):
            for dc in range(-1, 2):
                rr, cc = r + dr, c + dc
                if rr < 0 or cc < 0 or rr >= n or cc >= m:
                    continue
                other = rr * m + cc
                if done[other]:
                    continue
                done[other] = True
                parent[other] = cell
                floor[other] = floor[cell] + step
                if ground[rr, cc] < level + step:
                    ground[rr, cc] = max(ground[rr, cc], floor[other])
                    low, back = ground[rr, cc] - step, cell
                    while parent[back] >= 0 and ground[back // m, back % m] > low:
                        ground[back // m, back % m] = low
                        low -= step
                        back = np.int64(parent[back])
                heapq.heappush(heap, (max(ground[rr, cc], level), np.int64(other)))
    return ground


@njit(cache=True)
def drain(ground, ends, rain, order, rill):
    """Lets the [rain] (m2 of it at each pixel; it is changed) run over [ground], which has no hollows:
    (the pixel that each one drains to, -1 at an end; how much runs through each). [order] is all that are no
    ends, the highest first. Less than a [rill] spreads over all lower pixels, and from there on it keeps together."""
    n, m = ground.shape
    down, water = np.full(n * m, -1, np.int32), rain.ravel()
    falls = np.zeros(9)
    for cell in order:
        r, c = cell // m, cell % m
        steepest, total = 0.0, 0.0
        for k in range(9):
            falls[k] = 0.0
            rr, cc = r + k // 3 - 1, c + k % 3 - 1
            if k == 4 or rr < 0 or cc < 0 or rr >= n or cc >= m:
                continue
            fall = (ground[r, c] - ground[rr, cc]) / (runoff.ACROSS if k % 2 == 0 else 1.0)
            if fall > 0:
                falls[k] = fall ** SPREADS
                total += falls[k]
                if fall > steepest:
                    steepest = fall
                    down[cell] = rr * m + cc
        if down[cell] < 0:
            continue
        if water[cell] >= rill:
            water[down[cell]] += water[cell]
        else:
            for k in range(9):
                if falls[k] > 0:
                    water[cell + (k // 3 - 1) * m + k % 3 - 1] += water[cell] * falls[k] / total
    return down, water


@njit(cache=True)
def _ways(down, water, order, stream):
    """The ways of all water that is a [stream]: (their pixels, from the highest to the last before
    its end; where each begins in that; the way that each one runs into, -1 for none). A way goes on upwards
    where more water comes from."""
    after = np.full(len(down), -1, np.int32)  # the pixel above each, where most comes from
    count = 0
    for cell in order:
        if water[cell] >= stream:
            count += 1
            to = down[cell]
            if to >= 0 and (after[to] < 0 or water[cell] > water[after[to]]):
                after[to] = cell
    way_of = np.full(len(down), -1, np.int32)
    cells, starts, into = np.zeros(count, np.int64), [0], [np.int64(0)]
    into.pop()
    at = 0
    for cell in order[::-1]:
        if water[cell] < stream or way_of[cell] >= 0:
            continue
        to = down[cell]
        joins = -1
        if to >= 0 and way_of[to] >= 0:
            joins = way_of[to]
        first, up = at, np.int64(cell)
        while up >= 0 and water[up] >= stream:
            way_of[up] = len(into)
            cells[at] = up
            at += 1
            up = np.int64(after[up])
        cells[first:at] = cells[first:at][::-1].copy()
        into.append(np.int64(joins))
        starts.append(at)
    return cells[:at], np.array(starts), np.array(into)


# -- The course ------------------------------------------------------------------


@njit(cache=True)
def heights_at(ground, rows, columns, highest=False):
    """[ground] at places between its pixels. The [highest] that it can be there, whichever way its squares
    are cut into triangles."""
    n, m = ground.shape
    found = np.empty(len(rows), np.float64)
    for i in range(len(rows)):
        y, x = min(max(rows[i], 0.0), n - 1.001), min(max(columns[i], 0.0), m - 1.001)
        r, c = int(y), int(x)
        y, x = y - r, x - c
        a, b, d, e = ground[r, c], ground[r, c + 1], ground[r + 1, c], ground[r + 1, c + 1]
        if highest:
            one = a + (b - a) * x + (e - b) * y if x > y else a + (e - d) * x + (d - a) * y
            two = a + (b - a) * x + (d - a) * y if x + y < 1 else e + (d - e) * (1 - x) + (b - e) * (1 - y)
            found[i] = max(one, two)
        else:
            found[i] = (a * (1 - x) + b * x) * (1 - y) + (d * (1 - x) + e * x) * y
    return found


@njit(cache=True)
def _room(ground, rows, columns, down_rows, down_columns, level, most, pixel):
    """How far one can go from each place to one side, up to [most] metres, on ground that is about as high."""
    n, m = ground.shape
    found = np.zeros(len(rows))
    for i in range(len(rows)):
        far = 0.0
        while far < most[i]:
            r, c = int(round(rows[i] + (far + 1.0) / pixel * down_rows[i])), int(round(columns[i] + (far + 1.0) / pixel * down_columns[i]))
            if r < 0 or c < 0 or r >= n or c >= m or not -LOWER < ground[r, c] - level[i] < HIGHER:
                break
            far += 1.0
        found[i] = far
    return found


@njit(cache=True)
def _touches_itself(line, apart, along):
    """Whether two places of a line that are [along] metres from each other on it are nearer than [apart]."""
    least = int(along / STEP)
    for i in range(0, len(line), 2):
        j = i + least
        while j < len(line):
            away = np.hypot(line[i, 0] - line[j, 0], line[i, 1] - line[j, 1])
            if away < apart:
                return True
            j += max(int((away - apart) / STEP), 1)
    return False


@njit(cache=True)
def _first_near(wet, level, ground, rows, columns, reach, most):
    """(The first point of a line that has water within [reach] pixels, no more than [most] metres below it, and the row and
    the column of that water: the nearest to where the line goes from there); or -1 for all."""
    n, m = wet.shape
    for i in range(len(rows)):
        found, nearest = (-1, -1), reach * reach
        ahead = min(i + 3, len(rows) - 1)
        for r in range(max(int(np.ceil(rows[i] - reach)), 0), min(int(rows[i] + reach) + 1, n)):
            for c in range(max(int(np.ceil(columns[i] - reach)), 0), min(int(columns[i] + reach) + 1, m)):
                if wet[r, c] and (r - rows[i]) ** 2 + (c - columns[i]) ** 2 <= reach * reach:
                    here = ground[int(rows[i] + 0.5), int(columns[i] + 0.5)]
                    away = (r - rows[ahead]) ** 2 + (c - columns[ahead]) ** 2
                    if here - level[r, c] <= most and (away < nearest or found[0] < 0):
                        found, nearest = (r, c), away
        if found[0] >= 0:
            return i, found[0], found[1]
    return -1, -1, -1


@njit(cache=True)
def _mark(taken, rows, columns, reach, first):
    """Writes in [taken] which of the points, counted from [first], is nearest to each pixel within its [reach], in pixels."""
    n, m = taken.shape
    for i in range(len(rows)):
        r0, c0 = rows[i], columns[i]
        for r in range(max(int(np.ceil(r0 - reach[i])), 0), min(int(r0 + reach[i]) + 1, n)):
            for c in range(max(int(np.ceil(c0 - reach[i])), 0), min(int(c0 + reach[i]) + 1, m)):
                away = (r - r0) ** 2 + (c - c0) ** 2
                if away > reach[i] ** 2:
                    continue
                other = taken[r, c] - first
                if other >= 0 and (r - rows[other]) ** 2 + (c - columns[other]) ** 2 <= away:
                    continue
                if other >= 0 or taken[r, c] < 0:
                    taken[r, c] = first + i


@njit(cache=True)
def _nearest_taken(taken, row, column, reach):
    """The point that is in [taken] nearest to a pixel, or -1."""
    best, found = 1e18, -1
    for r in range(max(row - reach, 0), min(row + reach + 1, taken.shape[0])):
        for c in range(max(column - reach, 0), min(column + reach + 1, taken.shape[1])):
            away = (r - row) ** 2 + (c - column) ** 2
            if taken[r, c] >= 0 and away < best:
                best, found = away, taken[r, c]
    return found


def _smooth(values, metres):
    """[values], STEP apart, smoothed over that; its ends stay."""
    reach = min(int(3 * metres / STEP), len(values) - 1)
    if reach < 1:
        return values
    kernel = np.exp(-0.5 * (np.arange(-reach, reach + 1) * STEP / metres) ** 2)
    longer = np.concatenate([2 * values[0] - values[reach:0:-1], values, 2 * values[-1] - values[-2:-reach - 2:-1]])
    return np.convolve(longer, kernel / kernel.sum(), "valid")


def _resampled(line):
    along = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(line[:, :2], axis=0).T))])
    at = np.linspace(0.0, along[-1], max(int(np.ceil(along[-1] / STEP)), 1) + 1)
    return np.stack([np.interp(at, along, column) for column in line.T], axis=1)


def _no_tight_bends(line):
    """[line], smoother where its bends are too tight for its width (TIGHTEST)."""
    least = width_of(line[:, 2]) / 2 + TIGHTEST
    for _ in range(25):
        way = np.gradient(line[:, :2], axis=0)
        turns = np.gradient(way, axis=0)
        bent = np.abs(way[:, 0] * turns[:, 1] - way[:, 1] * turns[:, 0]) / np.maximum(np.hypot(*way.T), 1e-6) ** 3
        tight = bent * least > 1.0
        # Its ends stay where they are.
        tight[:2] = tight[-3:] = False
        if not tight.any():
            break
        there = _smooth(ndimage.maximum_filter1d(tight.astype(float), 7), 1.5)
        line = line.copy()
        for column in range(2):
            line[:, column] += there * (_smooth(line[:, column], 1.5) - line[:, column])
    return _resampled(line)


def _smooth_line(line, metres):
    return _resampled(np.column_stack([_smooth(line[:, 0], metres), _smooth(line[:, 1], metres), line[:, 2:]]))


def width_of(water):
    """How wide a stream is that this much rain runs through, in m2."""
    return np.sqrt(SPRING ** 2 + courses.WIDE ** 2 * np.asarray(water, float))


class Stream:
    """One stream: its [line], an array of COLUMNS; its [water], the rain that runs through it at each point;
    [into], what it ends in: the id of a river or a lake, "sea", or another Stream, whose point [at] it joins. It can come out of a small lake (small_lakes.py): that
    is what it [begins_in]."""

    def __init__(self, line, water, into, at):
        self.line, self.water, self.into, self.at = line, water, into, at
        self.id = self.name = self.begins_in = ""


class Streams:
    """Lays the streams on [ground], the heights of the whole world every [pixel] metres (it is changed);
    [level], [wet] and [way] are as water_near() has them (the last is changed too)."""

    def __init__(self, world, rivers, settings, grid, ground, level, wet, way):
        self.settings, self.waters, self.seed = settings, rivers, world.seed
        self.grid, self.pixel, self.ground = grid, grid.pixel, ground
        self._level, self._wet = level, wet
        self._drain(world, way)
        self._lay()
        self._set_levels()
        self._cut()
        self._lie_on_ground()
        self._name()

    def _drain(self, world, surface):
        coarse = grids.over_world(world.layout["size"], world.pixel)
        rain = np.array([0.0, 0.0, *(self.settings["rain"][name] for name in terrain.BIOMES[2:])])[world.biome]
        high = noise.smoothstep(world.ranges / 90.0)
        rain += (np.maximum(rain, self.settings["rain"]["mountains"]) - rain) * high
        rain = ndimage.gaussian_filter(rain, 48.0 / world.pixel)
        rain = _spread(rain.astype(np.float32), coarse.x0, coarse.pixel, self.grid.x0, self.pixel, self.grid.count) * np.float32(self.pixel ** 2)
        rain[self._wet] = 0.0
        for point in world.layout["fixed_points"]:
            r, c = (round((point["at"][i] - v) / self.pixel) for i, v in ((1, self.grid.z0), (0, self.grid.x0)))
            reach = int(CLEAR / self.pixel)
            part = np.s_[max(r - reach, 0):r + reach + 1, max(c - reach, 0):c + reach + 1]
            z, x = np.ogrid[part]
            surface[part] += np.where(self._wet[part], 0.0, 2.0 * np.maximum(CLEAR - np.hypot(z - r, x - c) * self.pixel, 0.0))
        self._surface = flood(surface, self._wet)
        order = np.flatnonzero(~self._wet)
        order = order[np.argsort(-self._surface.ravel()[order], kind="stable")]
        self.down, water = drain(self._surface, self._wet, rain, order, self.settings["rill"])
        self.water, self._order = water.reshape(self.grid.shape), order

    # -- Where they are --

    def _places(self, line):
        """The rows and columns of places [x, z]."""
        return (line[:, 1] - self.grid.z0) / self.pixel, (line[:, 0] - self.grid.x0) / self.pixel

    def _lay(self):
        cells, starts, into = _ways(self.down, self.water.ravel(), self._order, self.settings["stream"])
        long = np.diff(starts) * self.pixel
        # A short one without any that join it is a rill.
        kept = np.ones(len(into), bool)
        joined = np.bincount(into[into >= 0], minlength=len(into))
        for i in range(len(into) - 1, -1, -1):
            if long[i] < SHORTEST and not joined[i]:
                kept[i] = False
                if into[i] >= 0:
                    joined[into[i]] -= 1
        self.drained = self.water.copy()  # m2 of full rain
        self.streams, self._taken = [], np.full(self.grid.shape, -1, np.int32)
        self._points = 0  # how many points all streams have so far
        self._firsts = []
        for i in np.flatnonzero(kept):
            way = cells[starts[i]:starts[i + 1]]
            stream = self._lay_one(way)
            if stream is not None:
                rows, columns = self._places(stream.line)
                _mark(self._taken, rows, columns, (stream.line[:, WIDTH] / 2 + APART) / self.pixel, self._points)
                self._firsts.append(self._points)
                self._points += len(stream.line)
                self.streams.append(stream)

    def _at_point(self, number):
        """(The stream, which of its points) that a number in _taken is."""
        i = int(np.searchsorted(self._firsts, number, "right")) - 1
        return self.streams[i], number - self._firsts[i]

    def _lay_one(self, way):
        count = self.grid.count
        last = self.down[way[-1]]
        r, c = np.divmod(np.append(way, last), count)
        water = self.water.ravel()[way]
        line = np.column_stack([self.grid.x0 + c * self.pixel, self.grid.z0 + r * self.pixel, np.append(water, water[-1])]).astype(float)
        if not self._wet.flat[last]:
            # To the stream there, wherever that was laid, and a bit down along it.
            number = _nearest_taken(self._taken, int(r[-1]), int(c[-1]), 40)
            if number < 0:
                return None
            other, at = self._at_point(number)
            at = min(at + int(3.0 / STEP), len(other.line) - 1)
            line = np.concatenate([line[:max(len(line) - 3, 2)], [[*other.line[at, :2], water[-1]]]])
        line = _smooth_line(_resampled(line), SMOOTH)
        for share in (1.0, 0.6, 0.3, 0.0):
            found = self._wind(line, share) if share else line
            if not _touches_itself(found, APART, 12.0):
                break
        return self._until_water(found)

    def _wind(self, line, share):
        """[line] in bends, no two of them alike."""
        along = np.arange(len(line)) * STEP
        level = _smooth(heights_at(self._surface, *self._places(line)), 6.0)
        fall = np.maximum(_smooth(-np.gradient(level, STEP), 12.0), 0.0)
        calm = share * (1.0 - (1.0 - CALM[2]) * noise.smoothstep((fall - CALM[0]) / (CALM[1] - CALM[0])))
        calm *= noise.smoothstep(along / 15.0) * noise.smoothstep((along[-1] - along) / 12.0)
        # Its own part of the noise: where it ends.
        own = np.full_like(along, 0.731 * line[-1, 0] + 0.417 * line[-1, 1])

        def curve(name, at):
            return np.clip(1.6 * noise.fractal(at, own + 0.37, self.seed, "stream_" + name, 0.6, 1), -1.0, 1.0)

        long = np.clip(BENDS[0] * width_of(line[:, 2]), *BENDS[1:3])
        waves = np.cumsum(STEP / long)
        waves = np.cumsum(STEP / long * 1.9 ** curve("length", waves / 2.3))
        size = 0.15 + 0.85 * noise.smoothstep(0.5 + 0.9 * curve("size", waves / 3.1))
        offsets = BENDS[3] * long * size * (0.8 * np.sin(2 * np.pi * waves + 1.5 * curve("skew", waves / 1.3)) + 0.7 * curve("small", waves / 0.55))
        offsets = calm * (offsets + WANDERS[1] * curve("valley", along / WANDERS[0]))
        way = np.gradient(line[:, :2], axis=0)
        way /= np.maximum(np.hypot(*way.T), 1e-9)[:, None]
        side = np.stack([-way[:, 1], way[:, 0]], axis=1) * np.where(offsets < 0, -1.0, 1.0)[:, None]
        room = _room(self.ground, *self._places(line), side[:, 1], side[:, 0], level, np.abs(offsets) + 2.0, self.pixel)
        far = _smooth(np.minimum(np.abs(offsets), room) * np.where(offsets < 0, -1.0, 1.0), 2.5)
        moved = line.copy()
        moved[:, :2] += far[:, None] * np.stack([-way[:, 1], way[:, 0]], axis=1)
        return _no_tight_bends(_smooth_line(_resampled(moved), 1.2))

    def _turned(self, line):
        """[line], turned to the water of the layout where it comes near that."""
        places = self._places(line)
        at, row, column = _first_near(self._wet, self._level, self.ground, *places, TURNS_TO[0] / self.pixel, TURNS_TO[1])
        if at < 0:
            return line
        end = np.array([self.grid.x0 + column * self.pixel, self.grid.z0 + row * self.pixel])
        from_here = end - line[at, :2]
        far = max(np.hypot(*from_here), 1e-6)
        # A bit into it, so that no gap can show.
        on = np.arange(1, int((far + 2.5) / STEP) + 2)[:, None] * STEP
        turned = np.column_stack([line[at, :2] + from_here / far * on, np.full(len(on), line[at, 2])])
        return _smooth_line(np.concatenate([line[:at + 1], turned]), 2.5)

    def _until_water(self, line):
        """The Stream along [line], up to the first water that it comes to; or None for a short one."""
        line = self._turned(line)
        rows, columns = (np.rint(v).astype(int) for v in self._places(line))
        wet, taken = self._wet[rows, columns], self._taken[rows, columns]
        ends = np.flatnonzero(wet | (taken >= 0))
        if not len(ends) or ends[0] * STEP < SHORTEST:
            return None
        end = int(ends[0])
        if wet[end]:
            # A bit into it, so that no gap can show.
            line = line[:end + 2 if wet[end:end + 2].all() else end + 1]
            into, at = _what_is_at(self.waters, *line[end, :2]), None
        else:
            into, at = self._at_point(int(taken[end]))
            # It comes in at a slant, if there is room for that.
            at = min(at + int(0.6 * np.hypot(*(into.line[at, :2] - line[end, :2])) / STEP), len(into.line) - 1)
            line = _resampled(np.concatenate([line[:end], [[*into.line[at, :2], line[end, 2]]]]))
            line = _no_tight_bends(_smooth_line(line, 1.5))
        water = np.maximum.accumulate(line[:, 2])
        width = np.maximum.accumulate(_smooth(width_of(water), 4.0))
        along = np.arange(len(line)) * STEP
        width *= OPENS[0] + (1.0 - OPENS[0]) * noise.smoothstep(along / OPENS[1])
        width = np.maximum(width, POOL[0] * np.sqrt(np.maximum(1.0 - ((along - POOL[1]) / POOL[2]) ** 2, 0.0)))
        return Stream(np.column_stack([line[:, :2], np.full(len(line), np.inf), width, courses.depth_of(width)]), water, into, at)

    # -- Their levels, and the ground --

    def _set_levels(self):
        """The level of the water in each: below the ground, never up, and down to what it ends in."""
        for stream in self.streams[::-1]:  # What joins another comes after it.
            line = stream.line
            ground = heights_at(self.ground, *self._places(line))
            sinks = (SINKS[0] + SINKS[1] * line[:, WIDTH]) * noise.smoothstep((np.arange(len(line)) * STEP + 4.0) / 14.0)
            # And no higher than what joins it.
            level = np.minimum.accumulate(np.minimum(ground - sinks, line[:, LEVEL]))
            if stream.at is None:
                level = np.maximum(level, self._above_end(stream))
            line[:, LEVEL] = self._in_steps(stream, level)
            if stream.at is not None:
                other = stream.into.line
                other[stream.at:, LEVEL] = np.minimum(other[stream.at:, LEVEL], line[-1, LEVEL])
        for stream in self.streams:  # What it joins comes before it.
            line = stream.line
            level = np.maximum(line[:, LEVEL], self._beside(line))
            if stream.at is not None:
                left = np.arange(len(line))[::-1] * STEP
                end = stream.into.line[stream.at, LEVEL]
                level = np.maximum(np.minimum(level, end + (COMES_DOWN[0] + COMES_DOWN[1] * left) * left), end)
                level = np.maximum(level, self._beside(line))
            # Before the ground is cut, so that its banks are above it.
            line[:, LEVEL] = np.maximum.accumulate(level[::-1])[::-1]

    def _beside(self, line):
        """How high the water of the layout is beside each point of [line], or -inf: no bed is cut below that there."""
        rows, columns = (np.rint(v).astype(int) for v in self._places(line))
        return np.where(self._wet[rows, columns], -np.inf, np.nan_to_num(self._level[rows, columns] + INTO_RIVER[0], nan=-np.inf))

    def _above_end(self, stream):
        """How high it must be at least at each point, not to run into a river from below."""
        rows, columns = (np.rint(v).astype(int) for v in self._places(stream.line))
        level, wet = self._level[rows, columns], self._wet[rows, columns]
        end = float(level[-1])
        out = np.maximum.accumulate(wet)
        left = np.maximum((np.argmax(out) if out.any() else len(out) - 1) - np.arange(len(out)), 0) * STEP
        above = INTO_RIVER[0] + (INTO_RIVER[1] - INTO_RIVER[0]) * np.minimum(left / INTO_RIVER[2], 1.0) + 0.003 * np.minimum(left, BESIDE_RIVER[0])
        return np.where(left > 0, end + above, end)

    def _in_steps(self, stream, level):
        """[level], in pools and small falls where that is steep."""
        (none, steps, still, no_more), (short, long), high = STEPS
        fall = np.maximum(_smooth(-np.gradient(level, STEP), 5.0), 0.0)
        share = noise.smoothstep((fall - none) / (steps - none)) * (1.0 - noise.smoothstep((fall - still) / (no_more - still)))
        if not share.any():
            return level
        own = np.full(len(level), 0.519 * stream.line[-1, 0] + 0.283 * stream.line[-1, 1])
        length = np.clip(high * (0.75 + 0.5 * noise.fractal(np.arange(len(level)) * STEP / 9.0, own, self.seed, "stream_steps", 1.0, 1)) / np.maximum(fall, 1e-3), short, long)
        pool = np.floor(np.cumsum(STEP / length))
        # The level at the lower end of each pool.
        lowest = np.append(level[1:][np.diff(pool) > 0], level[-1])[(pool - pool[0]).astype(int)]
        return np.minimum.accumulate(level - share * (level - np.maximum(lowest, level - high)))

    def _cut(self):
        """Their beds, banks and small valleys, and the gullies of the rills, into the ground."""
        lowest = np.where(self._wet, -np.inf, np.nan_to_num(self._level + 0.03, nan=-np.inf)).astype(np.float32)
        # A rill cuts no land down to the sea.
        above_sea = np.maximum(lowest, np.float32(self.waters.sea_level + 0.03))
        _cut_rills(self.ground, self.water, self._taken, above_sea, self.settings["rill"], self.settings["stream"], self.pixel)
        scratch = np.full(self.grid.shape, np.inf, np.float32), np.zeros(self.grid.shape, np.int32)
        # First what is raised, of all of them, or one would dam up another.
        for lower in (False, True):
            for stream in self.streams:
                line = stream.line
                rows, columns = self._places(line)
                _shape(self.ground, self._wet, lowest, *scratch, rows, columns, line[:, LEVEL], line[:, WIDTH], line[:, DEPTH], self.pixel, lower)
        for stream in self.streams:
            _clear(self.ground, self._wet, lowest, *self._places(stream.line), stream.line[:, LEVEL])

    def _lie_on_ground(self):
        """The levels as the finished ground has them: the water stands above it everywhere, and never runs up."""
        for stream in self.streams:
            line = stream.line
            rows, columns = self._places(line)
            level = np.maximum(line[:, LEVEL], heights_at(self.ground, rows, columns, True) + LIES_ON)
            if stream.at is not None:
                level[-1] = stream.into.line[stream.at, LEVEL]
            else:
                into = self._wet[tuple(np.rint(v).astype(int) for v in (rows, columns))]
                into &= heights_at(self.ground, rows, columns, True) < line[:, LEVEL] - LIES_ON / 2
                into = np.logical_and.accumulate(into[::-1])[::-1]
                level[into] = line[into, LEVEL]
            line[:, LEVEL] = np.maximum.accumulate(level[::-1])[::-1]

    # -- What they are called, and what is known of them --

    def _name(self):
        for stream in self.streams:
            x, z = stream.line[-1, :2]
            stream.id = f"brook_{x:.0f}_{z:.0f}"
        by_id = {}
        for stream in self.streams:
            by_id.setdefault(stream.id, []).append(stream)
        for same in by_id.values():
            for number, stream in enumerate(same[1:], 2):
                stream.id += f"_{number}"
        self.lost = []
        for name in self.settings["names"]:
            away = [np.hypot(*(stream.line[:, :2] - name["at"]).T).min() for stream in self.streams]
            nearest = int(np.argmin(away)) if away else 0
            if not away or away[nearest] > MATCH or self.streams[nearest].name:
                self.lost.append(name["id"])
            else:
                self.streams[nearest].id, self.streams[nearest].name = name["id"], name["name"]

    def points(self):
        """What streams.npy holds: the points of all of them, one after another."""
        return np.round(np.concatenate([stream.line for stream in self.streams] or [np.zeros((0, len(COLUMNS)))]), 3).astype("<f4")

    def describe(self):
        """What water.json says of them. Their points are [count] rows of streams.npy from [first] on."""
        found, first = [], 0
        for stream in self.streams:
            line, spring = stream.line, stream.line[0]
            half = line[len(line) // 2]
            found.append({
                "id": stream.id, "name": stream.name, "first": first, "count": len(line),
                "flows_into": stream.into if stream.at is None else stream.into.id,
                "length": round(float(np.hypot(*np.diff(line[:, :2], axis=0).T).sum()), 1),
                "width": [round(float(line[i, WIDTH]), 2) for i in (0, -1)], "depth": [round(float(line[i, DEPTH]), 2) for i in (0, -1)],
                "km2": round(float(stream.water[-1]) / 1e6, 4),
                "spring": [round(float(v), 1) for v in spring[:3]], "half": [round(float(v), 1) for v in half[:3]],
                "end": [round(float(v), 1) for v in line[-1, :3]],
            } | ({"begins_in": stream.begins_in} if stream.begins_in else {}))
            first += len(line)
        return found

    def wetness(self):
        """How wet the ground is, 0 (dry) to 255 (soaked, or under water)."""
        streams = np.zeros(self.grid.shape, bool)
        for stream in self.streams:
            rows, columns = (np.rint(v).astype(int) for v in self._places(stream.line))
            streams[rows, columns] = True
        return _wetness(self.ground, self._surface, self._wet, streams, self.down, self.water, self._order, self.pixel)


@njit(cache=True)
def _spread(layer, x0, wide, to_x0, pixel, count):
    """A square [layer] of the whole world at the finer pixels of another grid, straight between its own."""
    found = np.empty((count, count), np.float32)
    last = len(layer) - 1.001
    at = np.array([min(max((to_x0 + i * pixel - x0) / wide, 0.0), last) for i in range(count)])
    for i in range(count):
        r, y = int(at[i]), at[i] - int(at[i])
        for j in range(count):
            c, x = int(at[j]), at[j] - int(at[j])
            found[i, j] = (layer[r, c] * (1 - x) + layer[r, c + 1] * x) * (1 - y) + (layer[r + 1, c] * (1 - x) + layer[r + 1, c + 1] * x) * y
    return found


@njit(cache=True)
def _cut_rills(ground, water, taken, lowest, rill, stream, pixel):
    n, m = ground.shape
    deep = np.zeros((n, m), np.float32)
    for r in range(1, n - 1):
        for c in range(1, m - 1):
            if water[r, c] >= rill and taken[r, c] < 0:
                share = min((water[r, c] - rill) / (stream - rill), 1.0)
                here = GULLY[0] + (GULLY[1] - GULLY[0]) * share
                for dr in range(-1, 2):
                    for dc in range(-1, 2):
                        beside = here * (1.0 if dr == 0 and dc == 0 else 0.45 if dr == 0 or dc == 0 else 0.25)
                        deep[r + dr, c + dc] = max(deep[r + dr, c + dc], beside)
    for r in range(n):
        for c in range(m):
            if deep[r, c] > 0:
                ground[r, c] = max(ground[r, c] - deep[r, c], min(lowest[r, c], ground[r, c]))


@njit(cache=True)
def _bank(out):
    """How high the ground is so many metres from the bed of a stream, above its edge."""
    bends = min(out, (VALLEY_SIDE - BANK) / BANK_STEEPER)
    return BANK * bends + 0.5 * BANK_STEEPER * bends * bends + VALLEY_SIDE * (out - bends)


@njit(cache=True)
def _shape(ground, wet, lowest, near, which, rows, columns, level, width, depth, pixel, lower):
    """Raises the bed of a stream to under its water and the ground beside it to above that, or, with [lower], cuts its bed and its valley. [near]
    and [which] are room to work in: all infinite, and are so again afterwards."""
    n, m = ground.shape
    for clean in (False, True):
        for i in range(len(rows)):
            reach = (max(width[i] / 2, NARROW * pixel) + VALLEY) / pixel
            for r in range(max(int(np.ceil(rows[i] - reach)), 0), min(int(rows[i] + reach) + 1, n)):
                for c in range(max(int(np.ceil(columns[i] - reach)), 0), min(int(columns[i] + reach) + 1, m)):
                    if not clean:
                        # The nearest place on the line, and not only the nearest of its points.
                        t = 0.0
                        if i + 1 < len(rows):
                            dr, dc = rows[i + 1] - rows[i], columns[i + 1] - columns[i]
                            t = min(max(((r - rows[i]) * dr + (c - columns[i]) * dc) / max(dr * dr + dc * dc, 1e-9), 0.0), 1.0)
                            away = (r - rows[i] - t * dr) ** 2 + (c - columns[i] - t * dc) ** 2
                        else:
                            away = (r - rows[i]) ** 2 + (c - columns[i]) ** 2
                        if away < near[r, c]:
                            near[r, c] = away
                            which[r, c] = i + 1 if t > 0.5 else i
                        continue
                    if near[r, c] == np.inf:
                        continue
                    away, at = np.sqrt(near[r, c]) * pixel, which[r, c]
                    near[r, c] = np.inf
                    if wet[r, c]:
                        continue
                    half = max(width[at] / 2, NARROW * pixel)
                    out = away - half
                    if lower:
                        if out <= 0:
                            most = level[at] - max(depth[at] * (1.0 - (away / half) ** 2), SHALLOW)
                        else:
                            most = level[at] - SHALLOW + _bank(out)
                        off = ground[r, c] - max(most, lowest[r, c])
                        if off > 0:
                            part = min(max(out / VALLEY, 0.0), 1.0)
                            ground[r, c] -= off * (1.0 - part * part * (3.0 - 2.0 * part))
                    elif out <= 0:
                        # Where its water was raised, its bed is too.
                        ground[r, c] = max(ground[r, c], level[at] - max(depth[at] * (1.0 - (away / half) ** 2), SHALLOW))
                    else:
                        ground[r, c] = max(ground[r, c], level[at] + LIP - FALLS_OFF * max(out - LIP_WIDE, 0.0))


@njit(cache=True)
def _clear(ground, wet, lowest, rows, columns, level):
    """Lowers what still stands above the water in the middle of a stream, whichever way the squares of the
    ground are cut into triangles, by as little as it takes."""
    n, m = ground.shape
    for again in range(3):
        for i in range(len(rows)):
            for part in range(3):
                j = min(i + 1, len(rows) - 1)
                y, x = rows[i] + (rows[j] - rows[i]) * part / 3, columns[i] + (columns[j] - columns[i]) * part / 3
                r, c = min(max(int(y), 0), n - 2), min(max(int(x), 0), m - 2)
                y, x = y - r, x - c
                most = level[j] - LIES_ON
                weights = np.array([(1 - y) * (1 - x), (1 - y) * x, y * (1 - x), y * x])
                off = -most
                for k in range(4):
                    off += weights[k] * ground[r + k // 2, c + k % 2]
                if off <= 0:
                    continue
                total = (weights ** 2).sum()
                for k in range(4):
                    rr, cc = r + k // 2, c + k % 2
                    if not wet[rr, cc]:
                        ground[rr, cc] = max(ground[rr, cc] - np.float32(off * weights[k] / total), min(lowest[rr, cc], ground[rr, cc]))


@njit(cache=True)
def _wetness(ground, surface, wet, streams, down, water, order, pixel):
    n, m = ground.shape
    found = np.full((n, m), 255, np.uint8)
    # Metres above the water that each place drains to, and to go to it.
    above, away = np.zeros(n * m, np.float32), np.zeros(n * m, np.float32)
    low, high = np.log(SOAKED[0]), np.log(SOAKED[1])
    for cell in order[::-1]:
        r, c = cell // m, cell % m
        if streams[r, c]:
            continue
        to = down[cell]
        if to < 0:
            above[cell] = away[cell] = 1e6
            found[r, c] = 0
            continue
        rr, cc = to // m, to % m
        above[cell] = above[to] + max(ground[r, c] - ground[rr, cc], np.float32(0.0))
        away[cell] = away[to] + pixel * (runoff.ACROSS if rr != r and cc != c else 1.0)
        r0, r1, c0, c1 = max(r - 1, 0), min(r + 1, n - 1), max(c - 1, 0), min(c + 1, m - 1)
        steep = np.hypot(ground[r1, c] - ground[r0, c], ground[r, c1] - ground[r, c0]) / (2 * pixel)
        long = (np.log(water[r, c] / pixel / max(steep, 0.01) + 1.0) - low) / (high - low)
        beside = np.exp(-above[cell] / BESIDE[0] - away[cell] / BESIDE[1])
        found[r, c] = np.uint8(255 * min(max(long, beside, 0.0), 1.0))
    return found

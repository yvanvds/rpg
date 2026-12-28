#!/usr/bin/env python3
"""Makes the surfaces of the lakes and the rivers, for the detailed ground (#268;
docs/design/world-building.md, "The water").

    tools/worldgen/build_ground.py      # first: the detailed ground
    tools/worldgen/build_water.py       # then this: world_build/water/
    tools/worldgen/build_water.py --world DIR

It reads the heights and water.json in world_build/ground/, and the coarse map's
water.npy, which says where the lakes are. The sea is not in it: Terrain3D's ocean
draws that. It writes, in world_build/water/, what built_water.gd reads:

- water.bin: a mesh for each 512 x 512 m with water in it (the squares of
  build_regions.py), one after another;
- water.json: where each mesh lies and how large it is, and which ground they were
  made for. It is written last, so without it the folder is not whole.

The water has its vertices where the ground has them, 2 m apart, and goes on to the
first ones that are dry; so it ends inside its banks, wherever those are. Only in the
middle of a lake and of a wide river the triangles are larger. Each vertex also has the way
its water runs, in m/s: nothing in a lake. And it has how many metres the water still has to
go before it is down at the sea, where water.gdshader lets it fade away over that,
how wide its river is there, and how deep it is, below 0 where the ground is higher.

It also has, as half floats, how far it is gone where other water takes its place, how much it
has of the colour of a river (#362), and how much of a torrent it is and how much foam it has
(#367). In a river the last three are 0, and so is the first, but where the river falls steeply,
from its source on (#370) or farther down (#372): there its water is a ribbon, as that of a brook.

The brooks (#291) are narrower than that grid: each is a ribbon along its line (ribbons.py). Their
meshes, of half that size, and those of the steep rivers come after the others, in "brooks", with
the box that each lies in and what it is "of". Their vertices have more: how far along the brook
they are and how far aside. The stones in the steep ones are in stones.bin: for each square with any of them where they are in that file, and then the numbers of a MultiMesh.

A river that is too wide for that has rapids where it is steep (rapids.py, #374), in meshes that are "of" rapids: there "torrent" is below 0, down to -1.
Their boulders are in boulders.bin, which is as stones.bin, but its squares are larger: one sees them from farther away.

Where rivers meet, and where an arm leaves one (#304), there is one surface: its level, its
current and the rest go over from one river to the other, by how far a place lies in each.

Then it checks its own work: that no water ends in the open, that there is no step in a wide
river, that each river has water at its level all along, and that no brook runs dry. The same input gives the same bytes. It needs the
environment of build_ground.py.

Exit codes: 0 done, 1 the water does not fit the ground (nothing is written), 2 bad
usage, or no built ground there, or the environment is missing.
"""

import argparse
import json
import os
import shutil
import sys

import ground_env

PROG = "build_water.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from scipy import ndimage  # noqa: E402

import grids  # noqa: E402
import rapids  # noqa: E402
import ribbons  # noqa: E402
import roads  # noqa: E402
import runoff  # noqa: E402
import small_lakes  # noqa: E402
import tiles as tile_files  # noqa: E402
import torrents  # noqa: E402

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
COLUMNS = ["x", "z", "level", "width", "depth", "bank"]  # of the points of a river in water.json
LEVEL, WIDTH, DEPTH, BANK = 2, 3, 4, 5
CELLS = 256  # along a mesh, as along a region of build_regions.py
BLOCK = 8  # cells along a square in the middle of a lake or a wide river that is one piece
LEVEL_OFF, FLOW_OFF = 0.004, 0.05  # metres and m/s: how far the water may be off in such a piece
LAKE_REACH = 16.0  # metres from the coarse map's lake where its shore can lie: a pixel
WAVES = 0.35  # metres above its level that the sea reaches at most (scenes/world/sea_swell.gdshaderinc): what ends lower ends in the sea
ENDS = 0.03  # metres above the sea: as low as that a river has become the sea
SLACK = 0.01  # metres
BY_MOUTH = 3.6  # metres beside a brook, so near to a small lake, in which the edge of that may lie above the ground: there is the water, or the bed, of the brook
OUTLET = (0.6, 2.0)  # metres inside the shore of a small lake where its surface begins to go over into the brook that leaves it, and over how many it does
STEP_WIDE, STEP = 40.0, 0.04  # in water so many metres wide there is no step of so many metres between two vertices
FAR = 1000.0  # metres to the sea, for water that is farther from it or never gets there
# How fast a river runs: by the root of its fall, in m/s.
SPEED, SLOWEST, FASTEST = 7.0, 0.3, 4.0
SPEED_DEPTH = 1.5  # metres deep: so fast in water of that depth, slower where it is shallower
BROOKS_PARTS = 2  # squares of brooks along the side of a mesh of the other water: they are read as one comes near
RAPIDS_PARTS = 8  # the same for the rapids, whose vertices are close together
STONES_CELL = 32.0  # metres along a square of stones, which are drawn together
BOULDERS_CELL = 64.0  # and of those of the rapids, which one sees from much farther
# How mossy the stones are in each biome, where that is not nothing.
MOSS = {"forest": 0.9, "marsh": 0.8, "grassland": 0.45, "heath": 0.4, "plains": 0.15}
# A steep part of a river, whose water is a ribbon as that of a brook (#370, #372): metres of calm water before it goes over into
# the river, at either end, those that it keeps from where the river ends or meets another, and how long it is at least.
STEEP_CALM, STEEP_FREE, STEEP_LEAST = 6.0, 20.0, 60.0
MOUTH = (2.0, 1.2)  # metres round the end of a brook in which rapids are calm, and so many more for each metre that it is wide
SLOWER = 0.5  # how much slower at its banks than in its middle


class Water:
    """The water on the ground in [world]: at any grid of the ground's own vertices."""

    def __init__(self, world):
        self.tiles, self.ground = tile_files.Tiles.built(os.path.join(world, "ground"))
        missing = [name for name in self.tiles.names() if not os.path.exists(self.tiles.height_path(name))]
        if missing:
            raise FileNotFoundError(f"{len(missing)} tiles of the ground are not built: {', '.join(missing[:8])}")
        self.pixel, self.sea_level = self.tiles.pixel, self.ground["sea_level"]
        with open(os.path.join(world, "ground", "water.json"), encoding="utf-8") as f:
            facts = json.load(f)
        if facts.get("river_columns") != COLUMNS:
            raise ValueError("its water.json is of an earlier tool")
        self.rivers = [(river["id"], _course(np.array(river["points"]), self.sea_level)) for river in facts["rivers"]]
        self._read_lakes(world, facts["lakes"])
        self._read_small_lakes(world, facts)
        self._read_moss(world)
        self._find_steeps()
        self.streams = ribbons.read(os.path.join(world, "ground"), facts)
        # What of the brooks lies by a small lake: x, z, and so many metres round it.
        self.begin_in_lake = {stream["id"] for stream in facts["streams"] if stream.get("begins_in")}
        points = np.concatenate([line[:, [0, 1, 3]] for *_, line in self.streams] or [np.zeros((0, 3))])
        by = [which for _, (which,), _ in self.built_small.near(points[:, 0], points[:, 1], BY_MOUTH)]
        self.mouths = points[np.unique(np.concatenate(by))] * [1.0, 1.0, 0.5] + [0.0, 0.0, BY_MOUTH] if by else np.zeros((0, 3))

    def _read_lakes(self, world, lakes):
        """Where each lake is, to the vertex: (its level, the grid round it, its water, and
        the coarse map's lake)."""
        with open(os.path.join(world, "map.json"), encoding="utf-8") as f:
            coarse = json.load(f)
        is_lake = np.load(os.path.join(world, "water.npy")) == coarse["water"].index("lake")
        levels = np.load(os.path.join(world, "water_level.npy"))
        half, wide = self.tiles.size / 2, coarse["pixel"]
        self.lakes = []
        for lake in lakes:
            mask = is_lake & (np.abs(levels - lake["level"]) < 0.01)
            if not mask.any():
                raise ValueError(f"the lake {lake['id']} is not on the coarse map")
            rows, columns = (np.flatnonzero(mask.any(axis=axis)) for axis in (1, 0))
            first = [int(v[0] * wide - half - 4 * wide) for v in (columns, rows)]
            across = max(int(v[-1] - v[0]) for v in (columns, rows)) + 9
            grid = grids.Grid(first[0], first[1], self.pixel, round(across * wide / self.pixel) + 1)
            x, z = (np.clip(((v + half) // wide).astype(int), 0, len(mask) - 1) for v in grid.axes())
            core = mask[np.ix_(z, x)]
            low = (self.tiles.read(grid) < lake["level"]) & (ndimage.distance_transform_edt(~core) * self.pixel <= LAKE_REACH)
            parts, _ = ndimage.label(low)
            there = np.unique(parts[core & low])
            self.lakes.append((lake["level"], grid, np.isin(parts, there[there > 0]), core, 0.0, None))

    def _read_small_lakes(self, world, facts):
        """The same of the small ones (small_lakes.py), and how their water looks, and how far it is gone where a brook takes over."""
        built = self.built_small = small_lakes.Built(os.path.join(world, "ground"), facts)
        for lake in built.lakes:
            grid = lake["grid"]
            gone = np.full(grid.shape, ribbons.ALL_THERE)
            if lake["outlet"]:
                x, z = grid.places()
                by = np.hypot(x - lake["outlet"][0], z - lake["outlet"][1]) < small_lakes.OUTLET
                gone[by] = np.clip((OUTLET[0] - lake["inside"][by]) / OUTLET[1], ribbons.ALL_THERE, -ribbons.ALL_THERE)
            water = built.water_of(lake, self.tiles.read(grid))
            self.lakes.append((lake["level"], grid, water, ndimage.binary_dilation(water, np.ones((3, 3)), 2), built.look_of(lake), gone))
        self.small = {lake["id"] for lake in built.lakes}
        # For the plants by them (scripts/world/shores.gd): x, z, and how wide and long the box round each is.
        self.small_boxes = [{**{key: lake[key] for key in ("id", "name", "kind", "level", "at")}, "box": _box_of(lake)} for lake in built.lakes]

    def _find_steeps(self):
        """Where rivers fall as a steep brook does, from their source on (#370) or farther down (#372): [steeps], for each river the
        metres from its source between which it has a ribbon. And where wide ones have [rapids] (#374). Each river also gets how far its
        own surface is gone at each point, for that is only where those are not."""
        self.steeps, self.rapids = {}, {}
        for i, (name, line) in enumerate(self.rivers):
            along = _along(line)
            fine = np.arange(0.0, along[-1], torrents.FINE)
            goes_over = STEEP_CALM + ribbons.COMES + ribbons.GOES
            # Not where it ends, where another river comes in, or where an arm leaves it.
            kept = [along[-1]] + [_meets(line, along, other[end]) for other_name, other in self.rivers if other_name != name for end in (0, -1)]
            gone = np.full(len(line), ribbons.ALL_THERE)
            level, width = (np.interp(fine, along, line[:, at]) for at in (LEVEL, WIDTH))
            for found, all_of in ((torrents.stretches(level, width), self.steeps), (rapids.stretches(level, width), self.rapids)):
                for first, until in found:
                    from_source = first == 0.0 and all_of is self.steeps
                    if from_source and any(self._in_lake(line[0], *lake) for lake in self.lakes):
                        continue
                    middle = 0.0 if from_source else (first + until) / 2
                    first = 0.0 if from_source else max([first - goes_over] + [at + STEEP_FREE for at in kept if at < middle])
                    until = min([until + goes_over] + [at - STEEP_FREE for at in kept if at >= middle])
                    if until - first <= STEEP_LEAST:
                        continue
                    first, until = (round(at / ribbons.STEP) * ribbons.STEP for at in (first, until))
                    all_of.setdefault(name, []).append((first, until))
                    here = (until - ribbons.GOES - along) / ribbons.COMES
                    if first > 0.0:
                        here = np.minimum(here, (along - first - ribbons.GOES) / ribbons.COMES)
                    gone = np.maximum(gone, np.clip(here, ribbons.ALL_THERE, -ribbons.ALL_THERE))
                # Rapids keep off its source, and off its torrents too.
                kept += [0.0] + [at for part in self.steeps.get(name, []) for at in part]
            self.rivers[i] = (name, np.column_stack([line, gone]))

    @staticmethod
    def _in_lake(point, level, grid, water, *_):
        row, column = (round((point[i] - start) / grid.pixel) for i, start in ((1, grid.z0), (0, grid.x0)))
        around = water[max(row - 2, 0):max(row + 3, 0), max(column - 2, 0):max(column + 3, 0)]
        return abs(point[LEVEL] - level) < 1.0 and bool(around.any())

    def _read_moss(self, world):
        with open(os.path.join(world, "map.json"), encoding="utf-8") as f:
            coarse = json.load(f)
        moss = np.array([MOSS.get(biome, 0.0) for biome in coarse["biomes"]])[np.load(os.path.join(world, "biome.npy"))]
        self._moss, self._moss_pixel = ndimage.gaussian_filter(moss, 1.5), coarse["pixel"]

    def moss_at(self, places):
        """How mossy a stone is at each of the [places], from 0 to 1."""
        columns, rows = (np.clip(((places[:, i] + self.tiles.size / 2) // self._moss_pixel).astype(int), 0, len(self._moss) - 1) for i in (0, 1))
        return self._moss[rows, columns]

    def at(self, grid):
        """(the ground; the level of the water, on and just beside it, and NaN
        elsewhere; which places are under water; the way it runs; and the metres that
        it still has to go to the sea, those that it is wide, its fall, and how far it is gone where a ribbon takes its place, as a last axis) at [grid]."""
        height = self.tiles.read(grid)
        beside = np.sqrt(2) * self.pixel + 1e-6
        level, just_beside = np.zeros(grid.shape), np.full(grid.shape, np.nan)
        wet, in_river = np.zeros(grid.shape, bool), np.zeros(grid.shape, bool)
        # Its way, east and south, its metres to the sea, its width and its fall: of the nearest river, and
        # of all that a place lies in, by how far it does.
        near, nearest = np.zeros((*grid.shape, 5)), np.full(grid.shape, np.inf)
        near[..., 2] = FAR
        both, weights, of_level = np.zeros((*grid.shape, 5)), np.zeros(grid.shape), np.zeros(grid.shape)
        gone = np.full(grid.shape, np.inf)
        for _, line in self.rivers:
            reach = float(line[:, BANK].max() + beside)
            if not runoff.is_near(line, grid.x0, grid.z0, grid.pixel, grid.count, reach):
                continue
            away, values = runoff.along_line(line, float(grid.x0), float(grid.z0), float(grid.pixel), grid.count, reach)
            river, across, _, bank, left, east, south, fall, its_gone, _ = np.moveaxis(values, -1, 0)
            away = np.where(away <= bank + beside, away, np.inf)
            inside = away <= bank
            share = np.where(inside, (1.0 - np.minimum(away / np.maximum(bank, 1e-6), 1.0)) ** 2 + 1e-6, 0.0)
            level, of_level = level + share * river, of_level + share
            just_beside = np.where(np.isfinite(away), np.fmax(just_beside, river), just_beside)
            gone = np.where(np.isfinite(away), np.minimum(gone, its_gone), gone)
            wet |= inside & (height < river)
            in_river |= inside
            # Slower towards its banks.
            pace = 1.0 - SLOWER * np.minimum(2 * away / np.maximum(across, 1e-6), 1.0) ** 2
            course = np.stack([east * pace, south * pace, left, across, fall], axis=-1)
            mine = away - across / 2 < nearest
            near = np.where(mine[..., None], course, near)
            nearest = np.where(mine, away - across / 2, nearest)
            weight = np.maximum(across / 2 - away, 0.0) * inside
            both += weight[..., None] * course
            weights += weight
        level = np.where(in_river, level / np.maximum(of_level, 1e-9), np.nan)
        course = np.where((weights > 0)[..., None], both / np.maximum(weights, 1e-9)[..., None], near)
        flow, to_sea, width, fall = course[..., :2], *np.moveaxis(course[..., 2:], -1, 0)
        level = np.where(np.isnan(level), just_beside, level)
        for lake, about, water, core, look, its_gone in self.lakes:
            mine, theirs = _overlap(grid, about)
            if mine is None:
                continue
            water, core = water[theirs], core[theirs]
            # Outside the lake a river has its own level, up to its banks.
            here = ndimage.binary_dilation(water, np.ones((3, 3))) & (core | ~in_river[mine])
            level[mine] = np.where(here, lake, level[mine])
            flow[mine] = np.where((here & core)[..., None], 0.0, flow[mine])
            to_sea[mine] = np.where(here & core, FAR, to_sea[mine])
            width[mine] = np.where(here & core, look, width[mine])
            wet[mine] = np.where(here, water, wet[mine])
            gone[mine] = np.where(here, ribbons.ALL_THERE if its_gone is None else its_gone[theirs], gone[mine])
        return height, level, wet, flow, np.stack([to_sea, width, fall, np.where(np.isfinite(gone), gone, ribbons.ALL_THERE)], axis=-1)


def _box_of(lake):
    """The box round the water of a small lake, with a metre or two more: x, z, and how wide and long it is."""
    rows, columns = (np.flatnonzero((lake["inside"] > 0.0).any(axis=axis)) for axis in (1, 0))
    grid = lake["grid"]
    return [float(v) for v in (grid.x0 + (columns[0] - 2) * grid.pixel, grid.z0 + (rows[0] - 2) * grid.pixel, (columns[-1] - columns[0] + 4) * grid.pixel, (rows[-1] - rows[0] + 4) * grid.pixel)]


def _course(points, sea_level):
    """The line of a river as runoff.along_line() takes it: its points, and the metres it still
    has to go to the sea, the way it runs in its middle, in m/s east and south, and its fall."""
    along = _along(points)
    steps = np.diff(along)
    fall = np.maximum(ndimage.gaussian_filter1d(-np.gradient(points[:, LEVEL], along), 16.0 / max(steps.mean(), 1e-3)), 0.0)
    way = np.gradient(points[:, :2], along, axis=0)
    way /= np.maximum(np.hypot(*way.T), 1e-6)[:, None]
    # Shallow water is held back by its bed.
    speed = _speed(fall, points[:, DEPTH])
    # To its last point above that, so that it is 0 wherever the river may end.
    above = np.flatnonzero(points[:, LEVEL] > sea_level + ENDS)
    to_sea = np.full(len(points), FAR)
    if len(above) < len(points):
        to_sea = np.clip(along[above[-1] if len(above) else 0] - along, 0.0, FAR)
    return np.column_stack([points, to_sea, way * speed[:, None], fall])


def _along(points):
    """The metres along a river of each of its points."""
    return np.concatenate([[0.0], np.cumsum(np.maximum(np.hypot(*np.diff(points[:, :2], axis=0).T), 1e-3))])


def _meets(line, along, point):
    """How many metres along a river the first or the last [point] of another lies in it; inf if it doesn't."""
    away = np.hypot(*(line[:, :2] - point[:2]).T)
    return float(along[away.argmin()]) if away.min() < line[away.argmin(), BANK] + 4.0 else np.inf


def _speed(fall, depth):
    """How fast water runs, in m/s, that falls by this tangent and is so deep."""
    return np.clip(SPEED * np.sqrt(fall) * np.cbrt(depth / SPEED_DEPTH), SLOWEST, FASTEST)


def make_brooks(water):
    """The ribbons of the steep parts of the rivers, those of all brooks, and the rapids of the wide rivers."""
    size = water.tiles.size
    grid = grids.Grid(-size / 2, -size / 2, water.pixel, round(size / water.pixel) + 1)
    ground = water.tiles.read(grid)

    def in_other(line):
        """Which of the last points of a stream lie in the river, the lake or the sea that it ends in, or in another stream."""
        rows, columns = (np.rint((line[:, i] + size / 2) / water.pixel).astype(int) for i in (1, 0))
        # Its own bed is never lower than this below its water.
        level_there = line[:, 2] <= line[-1, 2] + 0.02
        ended = np.logical_and.accumulate(level_there[::-1])[::-1] & (np.hypot(*(line[:, :2] - line[-1, :2]).T) < 6.0)
        return ended & (ground[rows, columns] < line[:, 2])

    lines = {name: ribbons.river_line(line[:, :4], line[:, 7:9]) for name, line in water.rivers}
    steeps = {}
    for name, line in water.rivers:
        for first, until in water.steeps.get(name, []):
            points, itself = ribbons.part_of(line[:, :5], line[:, 7:9], first, until)
            steeps.setdefault(name, []).append(ribbons.Ribbon(ground, grid, lambda line: np.zeros(len(line), bool), (name, None, points), _speed, FAR, itself))

    falling = []
    for name, line in water.rivers:
        for first, until in water.rapids.get(name, []):
            points, itself = ribbons.part_of(line[:, :5], line[:, 7:9], first, until)
            # Where a brook comes in the water is as it was.
            mouths = [(*brook[-1, :2], MOUTH[0] + MOUTH[1] * brook[-1, WIDTH]) for _, other, brook in water.streams if other == name]
            falling.append(rapids.Rapids(ground, grid, name, points, itself.line[:, 3:5], mouths, FASTEST, FAR))

    def other_water(line, other):
        """What a stream ends in, and whether that is a brook, or the ribbon of a river, which is like one."""
        if other in made:
            return made[other].line, False
        for steep in steeps.get(other, []):
            # Where that ribbon has at least half of the water.
            from_end = (len(steep.own) - 1) * ribbons.STEP
            along = np.hypot(*(steep.own[:, :2] - line[-1, :2]).T).argmin() * ribbons.STEP
            half = ribbons.GOES + ribbons.COMES / 2
            if along < from_end - half and (along > half or not steep.begins_in_river):
                return steep.line, False
        return lines.get(other), True

    into = {name: other for name, other, _ in water.streams}

    def order(stream):
        name, count = stream[0], 0
        while into.get(name) in into:
            name, count = into[name], count + 1
        return count

    made = {}
    # Each after the one that it ends in.
    for stream in sorted(water.streams, key=order):
        name, other, line = stream
        end = None
        if other != "sea":
            end = ribbons.Other(line, *other_water(line, other))
        made[name] = ribbons.Ribbon(ground, grid, in_other, stream, _speed, FAR, end, name in water.begin_in_lake)
    return [steep for of_river in steeps.values() for steep in of_river], list(made.values()), falling


def _overlap(grid, other):
    """The part of [grid] that [other] covers, as slices of each; (None, None) without any."""
    mine, theirs = [], []
    for start, begin in ((grid.z0, other.z0), (grid.x0, other.x0)):
        shift = round((begin - start) / grid.pixel)
        first, last = max(shift, 0), min(shift + other.count, grid.count)
        if first >= last:
            return None, None
        mine.append(slice(first, last))
        theirs.append(slice(first - shift, last - shift))
    return tuple(mine), tuple(theirs)


def _of_cells(values, combine):
    """Per cell: its four corners, combined."""
    return combine(combine(values[:-1, :-1], values[:-1, 1:]), combine(values[1:, :-1], values[1:, 1:]))


def _slope(level, axis):
    """The slope of the water along an axis, where there is water on one side at least."""
    step = np.diff(level, axis=axis)
    pad = [(0, 0), (0, 0)]
    pad[axis] = (1, 1)
    step = np.pad(step, pad, constant_values=np.nan)
    before, after = (np.take(step, range(first, first + level.shape[axis]), axis) for first in (0, 1))
    known = np.isfinite(before).astype(int) + np.isfinite(after)
    return (np.nan_to_num(before) + np.nan_to_num(after)) / np.maximum(known, 1)


def make_mesh(water, x0, z0):
    """The water of the square whose north-west corner is (x0, z0): (its vertices from
    that corner, their normals, their flow, their metres to the sea, width of the river and depth, how far they are gone, its
    triangles; where it ends in the open; and where there is a step in it), or None without any."""
    # With a block more on every side, to know the neighbours.
    grid = grids.Grid(x0, z0, water.pixel, CELLS + 1).grown(BLOCK * water.pixel)
    height, level, wet, flow, course = water.at(grid)
    if not wet.any():
        return None
    filled = _of_cells(wet, np.logical_or) & _of_cells(np.isfinite(level), np.logical_and)
    # The sea takes over where a river has come down to it.
    filled &= _of_cells(np.nan_to_num(level, nan=-np.inf), np.maximum) > water.sea_level + SLACK
    touched = np.zeros(grid.shape, int)
    for down in (0, 1):
        for right in (0, 1):
            touched[down:grid.count - 1 + down, right:grid.count - 1 + right] += filled
    ends = (touched > 0) & (touched < 4)
    ends[[0, -1]] = ends[:, [0, -1]] = False
    known = np.nan_to_num(level, nan=-np.inf)
    # Water that ends above the ground, or that should be there and is not.
    open_ends = ((ends & (height < known - SLACK)) | (wet & (touched == 0))) & (known > water.sea_level + WAVES)
    for x, z, more in water.mouths[(np.abs(water.mouths[:, :2] - [x0 + CELLS, z0 + CELLS]) < 2 * CELLS + 8.0).all(axis=1)] if open_ends.any() else ():
        # A brook goes on there.
        open_ends &= np.hypot(grid.axes()[0][None] - x, grid.axes()[1][:, None] - z) > more

    own = np.s_[BLOCK:BLOCK + CELLS]
    steps = _steps(level, wet, course, water.pixel)
    # Where the river falls as a brook does its water is a ribbon.
    gone = course[..., 3]
    filled &= _of_cells(gone, np.minimum) < 1.0
    if not filled[own, own].any():
        return None, open_ends[own, own], steps[own, own]
    blocks = (grid.count - 1) // BLOCK
    whole = np.zeros((blocks, blocks), bool)
    for row, column in zip(*np.nonzero(wet[:-1, :-1].reshape(blocks, BLOCK, blocks, BLOCK).all(axis=(1, 3)))):
        part = np.s_[row * BLOCK:(row + 1) * BLOCK + 1, column * BLOCK:(column + 1) * BLOCK + 1]
        whole[row, column] = wet[part].all() and gone[part].max() <= 0.0 and _is_even(level[part], flow[part], water.sea_level)
    number = np.arange(grid.count ** 2).reshape(grid.shape)
    small = filled & ~np.kron(whole, np.ones((BLOCK, BLOCK), bool))
    small[:BLOCK] = small[-BLOCK:] = small[:, :BLOCK] = small[:, -BLOCK:] = False
    r, c = np.nonzero(small)
    # Clockwise from above, which is the front in Godot.
    a, b, d, e = number[r, c], number[r, c + 1], number[r + 1, c + 1], number[r + 1, c]
    triangles = [np.stack([a, b, d, a, d, e], axis=1).reshape(-1, 3)]
    for row, column in zip(*np.nonzero(whole[1:-1, 1:-1])):
        row, column = row + 1, column + 1
        triangles.append(_block(number, whole, row, column))
    triangles = np.concatenate(triangles)
    used, triangles = np.unique(triangles, return_inverse=True)
    r, c = np.divmod(used, grid.count)
    vertices = np.stack([(c - BLOCK) * water.pixel, level[r, c], (r - BLOCK) * water.pixel], axis=1)
    normals = np.stack([-_slope(level, 1)[r, c] / water.pixel, np.ones(len(used)), -_slope(level, 0)[r, c] / water.pixel], axis=1)
    normals /= np.linalg.norm(normals, axis=1)[:, None]
    course = np.column_stack([course[r, c, :2], level[r, c] - height[r, c]])
    joins = np.zeros((len(used), 4))
    joins[:, 0] = gone[r, c]
    return (vertices, normals, flow[r, c], course, joins, triangles.reshape(-1, 3)), open_ends[own, own], steps[own, own]


def _steps(level, wet, course, pixel):
    """The places in a wide river from where its water goes up or down more than its fall to
    the next vertex: where rivers meet, their waters have to be one."""
    found = np.zeros(level.shape, bool)
    wide, fall = wet & (course[..., 1] >= STEP_WIDE), course[..., 2]
    for here, there in ((np.s_[:, :-1], np.s_[:, 1:]), (np.s_[:-1], np.s_[1:])):
        off = np.abs(np.nan_to_num(level[here]) - np.nan_to_num(level[there]))
        found[here] |= wide[here] & wide[there] & (off > STEP + 1.5 * pixel * np.maximum(fall[here], fall[there]))
    return found


def _is_even(level, flow, sea_level):
    """Whether a square of water can be one piece: a lake, or a stretch of a river that goes on
    as it is. Not where the waves of the sea move it."""
    if level.min() <= sea_level + WAVES + 0.1:
        return False
    at = np.linspace(0.0, 1.0, len(level))[:, None]
    for values, off in ((level, LEVEL_OFF), (flow[..., 0], FLOW_OFF), (flow[..., 1], FLOW_OFF)):
        down = values[:1] * (1 - at) + values[-1:] * at
        by_corners = down[:, :1] * (1 - at.T) + down[:, -1:] * at.T
        if np.abs(by_corners - values).max() > off:
            return False
    return True


def _block(number, whole, row, column):
    """A square of even water: a fan round its middle, with all the vertices of a side
    where the next square is made of small ones, so that no crack can open."""
    top, left = row * BLOCK, column * BLOCK
    sides = [(whole[row - 1, column], [(top, left + i) for i in range(BLOCK)]),
             (whole[row, column + 1], [(top + i, left + BLOCK) for i in range(BLOCK)]),
             (whole[row + 1, column], [(top + BLOCK, left + BLOCK - i) for i in range(BLOCK)]),
             (whole[row, column - 1], [(top + BLOCK - i, left) for i in range(BLOCK)])]
    ring = [number[at] for plain, side in sides for at in (side[:1] if plain else side)]
    middle = number[top + BLOCK // 2, left + BLOCK // 2]
    return np.array([[middle, at, after] for at, after in zip(ring, ring[1:] + ring[:1])])


def dry_places(water):
    """The places in the middle of the rivers, every half a metre, without water at their
    level. What is nearest to the middle must be under water, and where the river goes on
    diagonally, one of the two beside that too: then it is never cut off, however narrow."""
    found = []
    for name, line in water.rivers:
        along = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(line[:, :2], axis=0).T))])
        at = np.arange(0.0, along[-1], 0.5)
        x, z, river = (np.interp(at, along, line[:, i]) for i in (0, 1, LEVEL))
        c, r = (np.rint(v / water.pixel).astype(int) for v in (x, z))
        side = 64  # In pieces, as the ground is large.
        dry = np.zeros(len(at), bool)
        for piece in np.unique(np.stack([c // side, r // side], axis=1), axis=0):
            here = np.flatnonzero((c // side == piece[0]) & (r // side == piece[1]))
            first_c, first_r = piece * side - 1
            _, level, wet, *_ = water.at(grids.Grid(first_c * water.pixel, first_r * water.pixel, water.pixel, side + 2))
            after = np.minimum(here + 1, len(at) - 1)
            a, b, to_a, to_b = r[here] - first_r, c[here] - first_c, r[after] - first_r, c[after] - first_c
            # Between two places it falls by that much at most, on the way to a vertex.
            slack = 0.05 + 2 * water.pixel * _steepest(river, 0.5)[here]
            dry[here] = ~wet[a, b] | ~(wet[a, to_b] | wet[to_a, b]) | (np.abs(level[a, b] - river[here]) > slack)
        found += [(name, x[i], z[i]) for i in np.flatnonzero(dry & (river > water.sea_level + WAVES))]
    return found


def _steepest(levels, step):
    """The steepest fall within 15 m of each of the places of a river, [step] metres apart."""
    return ndimage.maximum_filter1d(np.abs(np.gradient(levels, step)), 2 * round(15.0 / step) + 1)


def build(world):
    water = Water(world)
    side = CELLS * water.pixel
    across = round(water.tiles.size / side)
    meshes, parts, problems, steps = [], [], [], []
    for z in range(across):
        for x in range(across):
            corner = [v * side - water.tiles.size / 2 for v in (x, z)]
            made = make_mesh(water, *corner)
            if made is None:
                continue
            mesh, *wrong = made
            for places, where in zip((problems, steps), wrong):
                places += [(corner[0] + column * water.pixel, corner[1] + row * water.pixel) for row, column in zip(*np.nonzero(where))]
            if mesh is None:
                continue
            vertices, normals, flow, course, joins, triangles = mesh
            meshes.append({"at": corner, "vertices": len(vertices), "triangles": len(triangles)})
            parts += [vertices.astype("<f4"), normals.astype("<f4"), flow.astype("<f4"), course.astype("<f4"), joins.astype("<f2"), triangles.astype("<i4")]
    dry = dry_places(water)
    (steeps, brooks, falling), facts_of_brooks = make_brooks(water), []
    of_all = [(part, name) for of, name in ((steeps, "river"), (brooks, "brook")) for part in ribbons.make(of, side / BROOKS_PARTS, water.tiles.size)]
    of_all += [(part, "rapids") for part in rapids.make(falling, side / RAPIDS_PARTS, water.tiles.size)]
    for (corner, vertices, normals, flow, course, joins, along, triangles), name in of_all:
        box = [round(float(v), 2) for v in (*(vertices.min(axis=0) - 0.01), *(vertices.max(axis=0) + 0.01))]
        facts_of_brooks.append({"at": corner, "vertices": len(vertices), "triangles": len(triangles), "box": box, "of": name})
        parts += [vertices.astype("<f4"), normals.astype("<f4"), flow.astype("<f4"), course.astype("<f4"), joins.astype("<f2"), along.astype("<f4"), triangles.astype("<i4")]
    for brook in steeps + brooks + falling:
        problems += [tuple(place) for place in brook.open]
        dry += [(brook.name, *place) for place in brook.dry]
    for x, z in problems[:10]:
        print(f"{PROG}: the water ends in the open at ({x:g}, {z:g})", file=sys.stderr)
    for x, z in steps[:10]:
        print(f"{PROG}: there is a step in the water at ({x:g}, {z:g})", file=sys.stderr)
    for name, x, z in dry[:10]:
        print(f"{PROG}: {name} has no water at its level at ({x:g}, {z:g})", file=sys.stderr)
    if problems or steps or dry:
        print(f"{PROG}: FAILED: {len(problems)} places where water ends in the open, {len(steps)} with a step in it, "
              f"{len(dry)} points of rivers without water", file=sys.stderr)
        return 1

    out = os.path.join(world, "water")
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(out)
    with open(os.path.join(out, "water.bin"), "wb") as f:
        for part in parts:
            f.write(part.tobytes())
    of_stones = {}
    # None in a ford, nor in the way under a bridge (#382).
    for name, cell, found in (("stones", STONES_CELL, [roads.stones_beside(ribbon.torrent.stones(ribbon.own, water.moss_at), os.path.join(world, "ground")) for ribbon in steeps + brooks]),
                              ("boulders", BOULDERS_CELL, [one.boulders(water.moss_at) for one in falling])):
        squares, stones = ribbons.stones(found, cell)
        with open(os.path.join(out, f"{name}.bin"), "wb") as f:
            f.write(squares.astype("<i4").tobytes())
            f.write(stones.astype("<f4").tobytes())
        of_stones[name] = {"cell": cell, "squares": len(squares), "shapes": torrents.SHAPES, "count": len(stones)}
    facts = {"ground": water.ground["input"], "sea_level": water.sea_level, "vertex": ["place", "normal", "flow", "to_sea", "width", "depth", "gone", "river", "torrent", "foam"],
             "of_brooks": ["along", "aside"], "small_lakes": water.small_boxes, "meshes": meshes, "brooks": facts_of_brooks, **of_stones}
    with open(os.path.join(out, "water.json.part"), "w", encoding="utf-8") as f:
        json.dump(facts, f, indent=1)
        f.write("\n")
    os.replace(os.path.join(out, "water.json.part"), os.path.join(out, "water.json"))
    size = os.path.getsize(os.path.join(out, "water.bin")) / 1e6
    print(f"{len(water.lakes)} lakes and {len(water.rivers)} rivers, in {len(meshes)} meshes of "
          f"{sum(mesh['triangles'] for mesh in meshes)} triangles, {size:.0f} MB: written to {out}")
    if steeps:
        parts = [part for of_river in water.steeps.values() for part in of_river]
        print(f"{len(water.steeps)} rivers fall as steep brooks, in {sum(first == 0.0 for first, _ in parts)} parts from their source on and "
              f"{sum(first > 0.0 for first, _ in parts)} farther down, over {sum(until - first for first, until in parts) / 1000:.1f} km together.")
    if falling:
        parts = [part for of_river in water.rapids.values() for part in of_river]
        print(f"{len(water.rapids)} wide rivers have rapids, in {len(parts)} parts over {sum(until - first for first, until in parts):.0f} m together, "
              f"with {of_stones['boulders']['count']} stones in them.")
    if brooks:
        print(f"{len(brooks)} brooks, in {len(facts_of_brooks)} meshes more with those, of {sum(mesh['triangles'] for mesh in facts_of_brooks)} triangles, "
              f"and {of_stones['stones']['count']} stones in them.")
    print("No water ends in the open, there is no step where rivers meet, and each river has water at its level all along.")
    return 0


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the surfaces of the lakes and the rivers.")
    parser.add_argument("--world", default=os.path.join(REPO, "world_build"), help="where the ground is built; the water goes in its water/")
    args = parser.parse_args()
    try:
        return build(os.path.abspath(args.world))
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole ground in {args.world} (run build_ground.py first): {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

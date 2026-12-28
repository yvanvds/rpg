#!/usr/bin/env python3
"""Checks the detailed ground that build_ground.py built, by hand (#265;
docs/design/world-building.md, "The detailed ground").

    tools/worldgen/build_ground.py
    tools/worldgen/check_ground.py [--world DIR] [--crop X Z SIDE]

The built world is output: no gate and no CI run builds or measures it. Run this
after a build. It reads world_build/ (or --world) and nothing else, and checks
that

- every tile is there, whole, and of the same layout and tool;
- tiles have the same heights on their common edge;
- every river lies in its bed, below its water and between banks, never runs
  uphill, and ends in its lake, the sea or the river it joins, where map.json has it;
- no river gets narrower or shallower on its way, but where an arm leaves it, or is as wide at
  its source as at its end (#290), and none has a corner or crosses itself;
- a river for ships has a channel 4 m deep and 30 m wide all the way from where ships can sail
  it to the open sea (#304);
- each arm of a river has water from bank to bank down to the sea;
- where a river joins another, or an arm leaves it, both have one level, with no dry ground in it;
- every brook (#291) never runs uphill, lies between banks above its bed, ends in the river, the lake, the
  sea or the other brook that it flows into, at the level of that, and crosses no other water on its way
  there; and every tile has how much water runs through it, and how wet it is;
- the fixed points are dry, and no brook is near one;
- every lake has its bed below its level, no shoals away from its shore (#274), and
  ground above its level all round;
- every small lake (#443) is one water with its bed below its level and its shore above it, no circle, and lies on no road and away from the fixed points, the mouths of the caves
  and the settlements, but for one that is the water of a settlement, which lies in the place that the layout has for that;
- the coast is where the coarse map has it;
- every city and town can be reached by road from every other on its island, or has only a harbour; no road (#382)
  is steeper along its line than data/world/roads.json allows, or higher or lower than the ground; none runs through
  a lake, the sea, a settlement or a grove, or in the bed of a river or brook, but where roads.json has a ford or a bridge;
- the highest peak is within 5% of the coarse map's (#266);
- every pass of the layout can be walked: no place on its line is as steep as 45
  degrees;
- each way up into the mountains (#441) can be walked: beside a ford or a bridge no place on it is steeper than 30 degrees, and
  over ground that is no steeper one comes from it to each of its flats, which is level as far as its settings say;
- in the mountains, 70% of the ground is under that: in the square of the
  Frostspine that #246 and #266 compare, or in --crop (its north-west corner and side,
  in metres).

It also prints how many brooks each biome has, how long they are and how far it is to running water there,
how high each range is, how much of the land can be walked, and
how much of the steep ground faces along the grid. It needs the environment of build_ground.py.

Exit codes: 0 all well, 1 something is wrong (a line for each problem), 2 bad
usage, no built ground there, or the environment is missing.
"""

import argparse
import json
import os
import sys

import ground_env

PROG = "check_ground.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from scipy import ndimage  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

import check_world  # noqa: E402
import climbs  # noqa: E402
import courses  # noqa: E402
import grids  # noqa: E402
import ribbons  # noqa: E402
import roads  # noqa: E402
import runoff  # noqa: E402
import settlements as places  # noqa: E402
import small_lakes  # noqa: E402
import streams  # noqa: E402
import tiles as tile_files  # noqa: E402
from courses import DEPTH, LEVEL, WIDTH, X, Z  # noqa: E402

WALKABLE = 45.0  # degrees
PEAK_OFF = 0.05  # how far the highest peak may be off
CROP, CROP_WALKABLE = (-1632.0, -5728.0, 2048.0), 0.7
SHOAL = (56.0, 0.6)  # metres from the shore from where a lake is deeper than so many metres
BANK = 5  # the last column of a river in water.json: metres from its line to dry ground
GROWS = 0.01  # metres that a river is wider at its end than at its source, at least
# Degrees between two steps of a river, and the radius of a bend against its width: what is a corner.
CORNER, TIGHT = 35.0, 0.75
# What ships need: metres of depth, and how wide the water is that is so deep, in one piece.
SHIP_DEPTH, SHIP_CHANNEL = check_world.SHIPS[1], 30.0
WET = 0.8  # how much of the width of an arm is under water, at least
# Metres from its end where a brook may be in other water; how much higher than that it may end; from its bed
# within which its banks are; and how near it may come to a fixed point.
BROOK_END, BROOK_FALL, BROOK_BANKS, BROOK_CLEAR = 14.0, 0.15, (0.0, 1.5, 3.0), 40.0
# How many metres a bank may be lower than the water, and so much more for its fall: over the 2 m of the grid, both change.
BANK_LOW = (0.05, 1.5)
# So many points of a brook may have a lower bank: where another one's bed, or its own in a bend, cuts into it.
BANK_GAPS, OF_LONG = 7, 0.01  # or this part of them, for a long one
BY_BROOK = 11.0  # metres from the middle of a brook up to which it shapes the ground
MEET = 0.03  # metres: how far the levels of two rivers may be off where they meet
# Metres that the ground may be off from a road in its middle; not by a ford or a bridge, where
# the ground stays as it is. Its slope is that over so many metres, and may be so much more than the road's own.
ROAD_OFF, ROAD_SLOPE, ROAD_STEEPER = 0.35, 16.0, 0.05
CLIMB_OFF = 0.7  # the same for a path in the mountains, whose sharp turns are smoothed
BRIDGE_CLEAR, SQUARE = 0.45, 45.0  # metres above the water that a bridge is, at least; and degrees between a road and the water that it crosses
ROAD_ENDS = 12.0  # metres from the edge of a settlement within which a road to it ends
# On a path in the mountains (#441), in degrees: how steep it can be, and how steep a flat; metres beside a flat in which a path or another flat is
# found; how much of a flat's width, in metres in the middle, is level at least; and metres above the sea from where a flat is a field in the snow.
CLIMB, LEVEL_IS, FLAT_NEAR, FLAT_WIDE, SNOWFIELD = 30.0, 15.0, 160.0, 0.45, (640.0, 38.0)
GROVE_CLEAR = 25.0  # metres that a road stays away from a grove of fairies
STEEP = 22.0  # degrees: ground that shows which way it faces
CAVE_CLEAR, POINT_CLEAR = 16.0, 10.0  # metres that a small lake stays away from the mouth of a cave, and from a fixed point
WALKS = 4.0  # m/s: how fast the player runs, by which describe_water() counts
BY_LAKE = 4.0  # metres round a small lake in which the banks of a brook are those of the lake
REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))


class Ground:
    """A built ground, all of it, beside the coarse map it was made from."""

    def __init__(self, folder):
        self.tiles, self.facts = tile_files.Tiles.built(os.path.join(folder, "ground"))
        with open(os.path.join(folder, "map.json"), encoding="utf-8") as f:
            self.map = json.load(f)
        with open(os.path.join(folder, "ground", "water.json"), encoding="utf-8") as f:
            self.water = json.load(f)
        self.brooks = ribbons.read(os.path.join(folder, "ground"), self.water)
        self.small_lakes = small_lakes.Built(os.path.join(folder, "ground"), self.water)
        self.roads = roads.read(os.path.join(folder, "ground"))
        with open(os.path.join(folder, "ground", "roads.json"), encoding="utf-8") as f:
            self.road_facts = json.load(f)
        self.pixel, self.half = self.tiles.pixel, self.tiles.size / 2
        self.grid = grids.Grid(-self.half, -self.half, self.pixel, round(self.tiles.size / self.pixel) + 1)
        self.sea_level = self.facts["sea_level"]
        # The coarse map: 0 is dry land, 1 sea, 2 a lake and 3 a river.
        self.coarse_height, self.coarse_water, self.coarse_features = (
            np.load(os.path.join(folder, name + ".npy")) for name in ("height", "water", "feature"))
        self.coarse_biome = np.load(os.path.join(folder, "biome.npy"))
        self.height = self.tiles.read(self.grid)
        self.by_river = self._near_rivers()
        south, east = np.gradient(self.height, self.pixel)
        self.steep = np.degrees(np.arctan(np.hypot(south, east)))
        self.facing = np.degrees(np.arctan2(south, east))

    def cell(self, points):
        """The row and the column of the height nearest to each [x, z]."""
        at = np.rint((np.asarray(points)[:, :2] + self.half) / self.pixel).astype(int)
        return at[:, 1], at[:, 0]

    def coarse_at(self, layer, x, z):
        pixel = self.map["pixel"]
        last = len(layer) - 1
        return layer[np.clip(((z + self.half) // pixel).astype(int), 0, last), np.clip(((x + self.half) // pixel).astype(int), 0, last)]

    def _near_rivers(self):
        """Where a river and its banks are."""
        near = np.zeros(self.height.shape, bool)
        for river in self.water["rivers"]:
            middle = next(_across(river, 0.0))[:, [X, Z, BANK]]
            middle[:, 2] += self.pixel
            runoff.mark_near(near, middle, -self.half, -self.half, self.pixel)
        return near


def _across(line, away):
    """The points of the line of a river or a pass about every metre: [x, z, and what else its
    points have], moved [away] times their last value to its one side, and then to its other."""
    points = np.array(line["points"])
    along = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(points[:, :2], axis=0).T))])
    at = np.arange(0.0, along[-1] + 1.0)
    line = np.stack([np.interp(at, along, column) for column in points.T], axis=1)
    way = np.gradient(line[:, :2], axis=0)
    way /= np.maximum(np.hypot(*way.T), 1e-9)[:, None]
    for side in (-away, away) if away else (0.0,):
        moved = line.copy()
        moved[:, X] -= side * line[:, -1] * way[:, 1]
        moved[:, Z] += side * line[:, -1] * way[:, 0]
        yield moved


def check_tiles(ground):
    source, step = ground.facts["input"], round(ground.tiles.side / ground.pixel)
    built = {}
    for name in ground.tiles.names():
        path = ground.tiles.height_path(name)
        if not os.path.exists(path):
            yield f"tile {name}: it is not built"
            continue
        built[name] = np.load(path, mmap_mode="r")
        if built[name].shape != (step + 1, step + 1) or not np.isfinite(built[name]).all():
            yield f"tile {name}: it is not {step + 1} x {step + 1} heights"
            del built[name]
        elif ground.facts["tiles"].get(name) != source:
            yield f"tile {name}: it is of an earlier layout or tool"
    for name, height in built.items():
        column, row = ground.tiles.place(name)
        for other, ours, theirs in ((f"x{column + 1}z{row}", np.s_[:, -1], np.s_[:, 0]), (f"x{column}z{row + 1}", np.s_[-1], np.s_[0])):
            if other in built and not np.array_equal(height[ours], built[other][theirs]):
                gap = float(np.abs(height[ours] - built[other][theirs]).max())
                yield f"tile {name}: its edge is up to {gap:.3f} m off from that of {other}"


def check_rivers(ground):
    of_map = {river["id"]: river for river in ground.map["rivers"]}
    lines = {river["id"]: river for river in ground.water["rivers"]}
    if set(of_map) != set(lines):
        yield f"the rivers are not those of map.json: {', '.join(sorted(set(of_map) ^ set(lines)))}"
        return
    lakes = {lake["id"]: lake["level"] for lake in ground.map["lakes"]}
    open_water = ndimage.binary_dilation((ground.coarse_water == 1) | (ground.coarse_water == 2), np.ones((3, 3)))
    for name, river in lines.items():
        points, coarse = np.array(river["points"]), np.array(of_map[name]["points"])
        uphill = int((np.diff(points[:, LEVEL]) > 0).sum())
        steps = np.arange(1, len(points))
        for first, last, _ in check_world.arms_of(of_map[name], ground.map["rivers"]):
            steps = steps[(steps < first) | (steps > last)]
        narrower = int(sum((points[steps, column] - points[steps - 1, column] < -0.02).sum() for column in (WIDTH, DEPTH)))
        middle = next(_across(river, 0.0))
        # The nearest height is up to 0.71 pixels off, and more along the river in
        # a bend: a fast river is that much lower there.
        off = ground.pixel * ndimage.maximum_filter1d(np.abs(np.gradient(middle[:, LEVEL])), 7)
        bed = ground.height[ground.cell(middle)]
        shallow = int((bed > middle[:, LEVEL] - 0.8 * middle[:, DEPTH] + off).sum())
        open_, checked = 0, 0
        others = [next(_across(other, 0.0)) for other_name, other in lines.items() if other_name != name]
        for bank in _across(river, 1.0):
            x, z = bank[:, X], bank[:, Z]
            # Not where it runs into its end or out of its lake, nor where another joins it.
            clear = ~ground.coarse_at(open_water, x, z)
            for other in others:
                away, nearest = cKDTree(other[:, :2]).query(bank[:, :2])
                clear &= away > other[nearest, BANK] + bank[:, BANK]
            open_ += int((ground.height[ground.cell(bank)][clear] < (bank[:, LEVEL] - off)[clear]).sum())
            checked += int(clear.sum())
        for count, what in ((uphill, "runs uphill"), (narrower, "gets narrower or shallower downstream"),
                            (shallow, "does not lie in a bed below its water"),
                            (open_, f"has ground lower than its water beside it (of {checked})")):
            if count:
                yield f"river \"{name}\": it {what} at {count} points"
        if points[-1, WIDTH] < points[0, WIDTH] + GROWS:
            yield f"river \"{name}\": it is as wide at its source, {points[0, WIDTH]:.1f} m, as at its end, {points[-1, WIDTH]:.1f} m"
        yield from check_bends(name, points)
        if points.shape[0] != coarse.shape[0] or np.abs(points[:, :5] - coarse).max() > 0.01:
            yield f"river \"{name}\": it is not where map.json has it"
        x, z = points[-1:, 0], points[-1:, 1]
        joins, ends_in = of_map[name]["joins"], of_map[name]["ends_in"]
        if joins:
            if cKDTree(np.array(lines[joins]["points"])[:, :2]).query(points[-1, :2])[0] > 1.0:
                yield f"river \"{name}\": it does not end in {joins}, which it joins"
        else:
            kind = int(ground.coarse_at(ground.coarse_water, x, z)[0])
            level = ground.sea_level if ends_in == "sea" else lakes[ends_in]
            if kind != (1 if ends_in == "sea" else 2) or points[-1, LEVEL] < level - 0.1 or ground.height[ground.cell(points[-1:])][0] >= level:
                yield f"river \"{name}\": it does not end in {ends_in}"


def sections(ground, points):
    """Across a river at each of its [points], every pixel from one bank to the other: how deep
    the water is, below 0 on dry ground, and NaN past its width; and how far from its middle, in metres."""
    way = np.gradient(points[:, :2], axis=0)
    way /= np.maximum(np.hypot(*way.T), 1e-9)[:, None]
    most = int(points[:, WIDTH].max() / 2 / ground.pixel)
    off = np.arange(-most, most + 1) * ground.pixel
    x, z = points[:, X, None] - off * way[:, 1, None], points[:, Z, None] + off * way[:, 0, None]
    depth = points[:, LEVEL, None] - ground.height[ground.cell(np.stack([x.ravel(), z.ravel()], axis=1))].reshape(x.shape)
    return np.where(np.abs(off) <= points[:, WIDTH, None] / 2, depth, np.nan), off


def widest(deep):
    """(The first, and the one after the last) of the longest run in a row of True and False."""
    ends = np.flatnonzero(np.diff(np.concatenate([[0], deep.astype(int), [0]])))
    runs = ends.reshape(-1, 2)
    return tuple(runs[np.argmax(runs[:, 1] - runs[:, 0])]) if len(runs) else (0, 0)


def ship_channels(ground):
    """For each river for ships: (its name, the points of its ship stretch, how wide its channel is
    at each of them, and how much of that goes on to the next, in metres)."""
    built = {river["id"]: np.array(river["points"]) for river in ground.water["rivers"]}
    for river in ground.map["rivers"]:
        points = built.get(river["id"])
        if river["ships_from"] is not None and points is not None:
            points = points[int(river["ships_from"]):]
            depth, _ = sections(ground, points)
            runs = np.array([widest(np.nan_to_num(row, nan=-1.0) >= SHIP_DEPTH) for row in depth])
            wide = (runs[:, 1] - runs[:, 0]) * ground.pixel
            on = (np.minimum(runs[1:, 1], runs[:-1, 1]) - np.maximum(runs[1:, 0], runs[:-1, 0])) * ground.pixel
            yield river["id"], points, wide, on


def check_ships(ground):
    for name, points, wide, on in ship_channels(ground):
        for least, at in ((wide.min(), int(wide.argmin())), (on.min(), int(on.argmin()))):
            if least < SHIP_CHANNEL:
                yield (f"river \"{name}\": its channel of {SHIP_DEPTH:g} m deep is {max(least, 0.0):.0f} m wide at "
                       f"({points[at, X]:.0f}, {points[at, Z]:.0f}), and ships need {SHIP_CHANNEL:.0f} m")
                break
        x, z = points[-1, :2]
        if ground.coarse_at(ground.coarse_water, points[-1:, X], points[-1:, Z])[0] != 1:
            yield f"river \"{name}\": its channel ends at ({x:.0f}, {z:.0f}), not in the sea"


def check_meetings(ground):
    """Where rivers meet and part, and the arms that part."""
    rivers = {river["id"]: river for river in ground.map["rivers"]}
    built = {river["id"]: np.array(river["points"]) for river in ground.water["rivers"]}
    for name, river in rivers.items():
        other = rivers.get(river["joins"] or river["arm_of"])
        if other is None or name not in built or other["id"] not in built:
            continue
        points, main = built[name], built[other["id"]]
        away, nearest = cKDTree(main[:, :2]).query(points[:, :2])
        inside = away < main[nearest, WIDTH] / 2
        # The stretch at that end of it.
        inside = inside if river["arm_of"] else inside[::-1]
        count = len(inside) if inside.all() else int(np.argmin(inside))
        here = slice(0, count) if river["arm_of"] else slice(len(points) - count, None)
        off = np.abs(points[here, LEVEL] - main[nearest[here], LEVEL])
        verb = "leaves" if river["arm_of"] else "joins"
        if not count or off.max() > MEET:
            yield f"river \"{name}\": where it {verb} {other['id']}, their levels are {off.max() if count else np.inf:.2f} m apart"
        dry = int((ground.height[ground.cell(points[here])] >= points[here, LEVEL]).sum())
        if dry:
            yield f"river \"{name}\": where it {verb} {other['id']}, dry ground lies between them at {dry} points"
        if river["arm_of"]:
            depth, _ = sections(ground, points)
            wet = np.nansum(depth > 0, axis=1) / np.isfinite(depth).sum(axis=1)
            if wet.min() < WET:
                x, z = points[int(wet.argmin()), :2]
                yield f"river \"{name}\": only {100 * wet.min():.0f}% of its width is under water at ({x:.0f}, {z:.0f})"


def check_streams(ground):
    for name in ground.tiles.names():
        for kind in ("drained", "wetness"):
            path = os.path.join(ground.tiles.folder, f"{kind}_{name}.npy")
            if not os.path.exists(path) or np.load(path, mmap_mode="r").shape != np.load(ground.tiles.height_path(name), mmap_mode="r").shape:
                yield f"tile {name}: it has no {kind}"
    if not ground.brooks:
        yield "there are no brooks"
        return
    by_name = {name: line for name, _, line in ground.brooks}
    rivers = {river["id"]: next(_across(river, 0.0)) for river in ground.water["rivers"]}
    trees = {name: cKDTree(line[:, :2]) for name, line in rivers.items()}
    lakes = {lake["id"]: lake["level"] for lake in ground.water["lakes"] + ground.small_lakes.lakes}
    fixed = np.array([point["at"] for point in ground.map["fixed_points"]], float).reshape(-1, 2)

    def height_at(places, highest):
        return streams.heights_at(ground.height, (places[:, 1] + ground.half) / ground.pixel, (places[:, 0] + ground.half) / ground.pixel, highest)

    left_of = []
    for name, into, line in ground.brooks:
        count = len(line)
        left = np.arange(count)[::-1] * streams.STEP
        left_of.append(left)
        # In a small lake, and where it leaves that, its water is that of the lake.
        on_way = (left > BROOK_END + line[-1, WIDTH]) & (ground.small_lakes.at(line[:, X], line[:, Z], BY_LAKE)[0] < -BY_LAKE)
        way = np.gradient(line[:, :2], axis=0)
        side = np.stack([-way[:, 1], way[:, 0]], axis=1) / np.maximum(np.hypot(*way.T), 1e-9)[:, None]
        uphill = int((np.diff(line[:, LEVEL]) > 0.0005).sum())
        dry = int((height_at(line, True) >= line[:, LEVEL])[on_way].sum())
        low, fall = 0, streams._smooth(-np.gradient(line[:, LEVEL], streams.STEP), 3.0)
        for sign in (-1.0, 1.0):
            banks = [height_at(line[:, :2] + sign * (np.maximum(line[:, WIDTH] / 2, 1.44) + out)[:, None] * side, True) for out in BROOK_BANKS]
            low += int((np.max(banks, axis=0) < line[:, LEVEL] - BANK_LOW[0] - BANK_LOW[1] * fall)[on_way].sum())
        for number, what in ((uphill, "runs uphill"), (dry, "has ground above its water in its middle"), (low * (low > max(BANK_GAPS, OF_LONG * count)), "has ground lower than its water beside it")):
            if number:
                yield f"brook \"{name}\": it {what} at {number} points"
        away = np.hypot(*(line[:, None, :2] - fixed[None]).transpose(2, 0, 1))
        if away.size and away.min() < BROOK_CLEAR:
            yield f"brook \"{name}\": it runs {away.min():.0f} m from a fixed point"
        # What it ends in: is it there, and as high?
        end, level, lowest = line[-1], None, None
        if into == "sea":
            level = ground.sea_level if ground.coarse_at(ndimage.binary_dilation(ground.coarse_water == 1, iterations=2), end[:1], end[1:2])[0] else None
        elif into in lakes:
            level = lakes[into]
            level = level if height_at(line[-1:], False)[0] < level + BROOK_FALL else None
        else:
            other = rivers.get(into, by_name.get(into))
            if other is not None and into != name:
                off = np.hypot(other[:, X] - end[X], other[:, Z] - end[Z])
                if off.min() <= other[off.argmin(), WIDTH] / 2 + 3.0:
                    # It may fall fast there.
                    level, lowest = (at(other[off <= off.min() + 6.0, LEVEL]) for at in (np.max, np.min))
        if level is None:
            yield f"brook \"{name}\": it does not end in {into}"
        elif not (level if lowest is None else lowest) - 0.05 <= end[LEVEL] <= level + BROOK_FALL:
            yield f"brook \"{name}\": it ends {end[LEVEL] - level:.2f} m above {into}"
        for other, tree in trees.items():
            if runoff.is_near(rivers[other], line[:, X].min(), line[:, Z].min(), 1.0, int(max(np.ptp(line[:, X]), np.ptp(line[:, Z]))) + 2, 200.0):
                away, nearest = tree.query(line[:, :2])
                if (away < rivers[other][nearest, WIDTH] / 2)[on_way].any():
                    yield f"brook \"{name}\": it crosses {other}"
    # Two lines that cross have points nearer than that to each other.
    points, left_of = np.concatenate([line for *_, line in ground.brooks]), np.concatenate(left_of)
    number = np.repeat(np.arange(len(ground.brooks)), [len(line) for *_, line in ground.brooks])
    pairs = cKDTree(points[:, :2]).query_pairs(0.75 * streams.STEP, output_type="ndarray")
    pairs = pairs[number[pairs[:, 0]] != number[pairs[:, 1]]]
    pairs = pairs[left_of[pairs].min(axis=1) > BROOK_END]
    for one, other in sorted({tuple(pair) for pair in number[pairs].tolist()}):
        yield f"brook \"{ground.brooks[one][0]}\": it crosses {ground.brooks[other][0]}"


def describe_streams(ground):
    """How many there are in each biome, how long they are, and how far it is to the nearest running water there."""
    names = ground.map["biomes"]
    points = np.concatenate([line for *_, line in ground.brooks])
    middles = np.array([line[len(line) // 2] for *_, line in ground.brooks])
    near, rows, columns = np.ones(ground.coarse_biome.shape, bool), *((points[:, i] + ground.half) // ground.map["pixel"] for i in (Z, X))
    near[rows.astype(int), columns.astype(int)] = False
    near[ground.coarse_water == 3] = False
    away = ndimage.distance_transform_edt(near) * ground.map["pixel"]
    of_point, of_middle = (ground.coarse_at(ground.coarse_biome, at[:, X], at[:, Z]) for at in (points, middles))
    yield (f"{len(ground.brooks)} brooks of {len(points) * streams.STEP / 1000:.0f} km in all, half of that at most "
           f"{np.median(points[:, WIDTH]):.1f} m wide; the widest is {points[:, WIDTH].max():.1f} m.")
    for number, name in enumerate(names):
        here = ground.coarse_biome == number
        km2 = here.sum() * (ground.map["pixel"] / 1000) ** 2
        if name not in ("sea", "lake") and km2:
            length = (of_point == number).sum() * streams.STEP / 1000
            yield (f"  {name}: {(of_middle == number).sum()} brooks, {length:.1f} km, {length / km2:.1f} km for each km2; "
                   f"it is {away[here].mean():.0f} m to running water on average.")


def check_bends(name, points):
    """No corner in a river, and no place where it crosses itself."""
    turn = courses.turns(points)
    step = np.hypot(*np.diff(points[:, :2], axis=0).T)
    radius = (step[:-1] + step[1:]) / 2 / np.maximum(turn, 1e-9)
    worst = int(np.argmin(radius / points[1:-1, WIDTH]))
    sharp = int((np.degrees(turn) > CORNER).sum() + (radius < TIGHT * points[1:-1, WIDTH]).sum())
    if sharp:
        yield (f"river \"{name}\": it turns sharply at {sharp} points (a radius of {radius[worst]:.0f} m where it is "
               f"{points[worst + 1, WIDTH]:.0f} m wide, at ({points[worst + 1, X]:.0f}, {points[worst + 1, Z]:.0f}))")
    for x, z in courses.crossings(points)[:1]:
        yield f"river \"{name}\": it crosses itself at ({x:.0f}, {z:.0f})"


def check_fixed_points(ground):
    for point in ground.map["fixed_points"]:
        at = ground.cell([point["at"]])
        if ground.by_river[at][0] or ground.height[at][0] <= ground.sea_level or ground.coarse_at(ground.coarse_water, *np.array(point["at"])[:, None])[0]:
            yield f"fixed point \"{point['id']}\": it is in a river, a lake or the sea"


def check_lakes(ground):
    levels = {lake["id"]: lake["level"] for lake in ground.water["lakes"]}
    numbers = {name: int(number) for number, name in ground.map["features"].items()}
    x, z = ground.grid.axes()
    for lake in ground.map["lakes"]:
        name, level = lake["id"], levels.get(lake["id"], np.nan)
        if not abs(level - lake["level"]) <= 0.06:  # map.json has it to 0.1 m
            yield f"lake \"{name}\": its level is {level} m, and {lake['level']} m in map.json"
            continue
        rows, columns = np.nonzero((ground.coarse_water == 2) & (ground.coarse_features == numbers[name]))
        every = round(ground.map["pixel"] / ground.pixel)
        room = 6
        part = (slice(max(rows.min() - room, 0) * every, (rows.max() + 1 + room) * every),
                slice(max(columns.min() - room, 0) * every, (columns.max() + 1 + room) * every))
        height = ground.height[part]
        inside = ground.coarse_at(np.where((ground.coarse_water == 2) & (ground.coarse_features == numbers[name]), 1, 0),
                                  *np.meshgrid(x[part[1]], z[part[0]])) > 0
        # Its water: all that hangs together with it and lies below its level,
        # but for the rivers that run in and out.
        deep = ndimage.binary_erosion(inside, iterations=every)
        dry = float((height[deep] >= level).mean())
        far = ndimage.distance_transform_edt(inside) * ground.pixel > SHOAL[0]
        shoals = float((height[far] >= level - SHOAL[1]).mean()) if far.any() else 0.0
        parts, _ = ndimage.label((height < level) & (~ground.by_river[part] | inside))
        wet = np.isin(parts, np.setdiff1d(np.unique(parts[inside]), [0]))
        away = ndimage.distance_transform_edt(~inside) * ground.pixel
        spilt = float(away[wet].max())
        if dry > 0:
            yield f"lake \"{name}\": {100 * dry:.1f}% of its bed is above its level"
        if shoals > 0:
            yield f"lake \"{name}\": {100 * shoals:.1f}% of its bed {SHOAL[0]:.0f} m from the shore or more is under less than {SHOAL[1]} m of water"
        if spilt > 1.5 * ground.map["pixel"]:
            yield f"lake \"{name}\": its water runs out over its shore, {spilt:.0f} m or more"


def check_small_lakes(ground, caves):
    every_brook = np.concatenate([line for *_, line in ground.brooks] or [np.zeros((0, 5))])
    footprints = {place["id"]: place for place in ground.map["settlements"] if not place.get("underground")}
    for lake in ground.small_lakes.lakes:
        name, grid, inside = f"the small lake \"{lake['id']}\"", lake["grid"], lake["inside"]
        row, column = ground.cell([[grid.x0, grid.z0]])
        height = ground.height[row[0]:row[0] + grid.count, column[0]:column[0] + grid.count]
        reach = (grid.count - 1) * grid.pixel

        def near(points):
            return points[(points[:, 0] > grid.x0) & (points[:, 0] < grid.x0 + reach) & (points[:, 1] > grid.z0) & (points[:, 1] < grid.z0 + reach)]

        brooks = near(every_brook)
        for what in small_lakes.faults(inside, lake["level"], height, grid, [brooks] if len(brooks) else []):
            yield f"{name}: {what}"
        if height[inside > 0.0].min() < ground.sea_level:
            yield f"{name}: its bed lies below the sea, which is drawn there too"
        x, z = grid.places()
        x, z = x[inside > 0.0], z[inside > 0.0]
        for road, line in ground.roads:
            line = near(line)
            if len(line) and (cKDTree(line[:, :2]).query(np.column_stack([x, z]))[0] < line[:, roads.WIDTH].max() / 2).any():
                yield f"{name}: it lies on the road \"{road['id']}\""
        for what, at, clear in [(f"the fixed point \"{point['id']}\"", point["at"], POINT_CLEAR) for point in ground.map["fixed_points"]] + [(f"the cave \"{cave['id']}\"", cave["mouth"], CAVE_CLEAR) for cave in caves]:
            if np.hypot(x - at[0], z - at[1]).min() < clear:
                yield f"{name}: it lies at {what}"
        for place in footprints.values():
            x0, z0, x1, z1 = places.bounds(place)
            if x.max() < x0 or x.min() > x1 or z.max() < z0 or z.min() > z1:
                continue
            within = places.inside([x, z], place["outline"]) if "outline" in place else np.hypot(x - place["at"][0], z - place["at"][1]) < place["radius"]
            if within.any() and place["id"] != lake["in"]:
                yield f"{name}: it lies in {place['name']}"
        if lake["in"]:
            water = footprints.get(lake["in"], {}).get("water")
            if water is None or np.hypot(x - water[0], z - water[1]).max() > water[2]:
                yield f"{name}: it is the water of \"{lake['in']}\", and does not lie in the \"water\" of that in the layout"
    for place in footprints.values():
        if "water" in place and not any(lake["in"] == place["id"] for lake in ground.small_lakes.lakes):
            yield f"the settlement \"{place['id']}\": it has \"water\" in the layout, and no small lake there"


def describe_water(ground):
    """How far it is in each biome to a brook, a river, a lake or the sea, large or small, for one who runs there."""
    wet = (ground.coarse_water > 0).copy()
    points = np.concatenate([line[:, [X, Z]] for *_, line in ground.brooks] + [np.column_stack([axis[lake["inside"] > 0.0] for axis in lake["grid"].places()]) for lake in ground.small_lakes.lakes])
    pixel = ground.map["pixel"]
    rows, columns = (((points[:, i] + ground.half) // pixel).astype(int) for i in (1, 0))
    wet[rows, columns] = True
    minutes = ndimage.distance_transform_edt(~wet) * pixel / WALKS / 60.0
    for number, name in enumerate(ground.map["biomes"]):
        here = ground.coarse_biome == number
        if here.any() and name not in ("sea", "lake"):
            yield f"  {name}: from {100 * float((minutes[here] < 1.0).mean()):.0f}% of it one runs to water in a minute, from {100 * float((minutes[here] < 3.0).mean()):.0f}% in three; from the farthest place in {minutes[here].max():.0f}"


def check_coast(ground):
    every = round(ground.map["pixel"] / ground.pixel)
    middles = ground.height[every // 2::every, every // 2::every]
    rivers = ground.by_river[every // 2::every, every // 2::every]
    sea = ground.coarse_water == 1
    rows, columns = np.nonzero(((middles <= ground.sea_level) != sea) & ~rivers)
    moved = len(rows)
    if moved and ground.brooks:
        # Nor where a brook cuts its bed down to the sea.
        beds = cKDTree(np.concatenate([line[:, :2] for *_, line in ground.brooks]))
        places = (np.stack([columns, rows], axis=1) + 0.5) * ground.map["pixel"] - ground.half
        moved = int((beds.query(places)[0] > BY_BROOK).sum())
    if moved:
        yield f"the coast: {moved} pixels of the coarse map are land and not sea, or sea and not land"


def check_roads(ground):
    yield from check_reach(ground)
    settlements = {place["id"]: place for place in ground.map["settlements"]}
    if ground.road_facts["settlements"] != [[place["id"], *place["at"]] for place in ground.map["settlements"]]:
        yield "the roads: they are of an earlier layout"
        return
    # Every metre of running water: x, z, half its width.
    water = [next(_across(river, 0.0))[:, [X, Z, WIDTH]] for river in ground.water["rivers"]] + [line[:, [streams.X, streams.Z, streams.WIDTH]] for *_, line in ground.brooks]
    water = np.concatenate(water or [np.zeros((0, 3))])
    of_water = cKDTree(water[:, :2]) if len(water) else None
    every_crossing = [cross for road, _ in ground.roads for cross in road["crossings"]]
    for road, line in ground.roads:
        name, at = f"road \"{road['from']} - {road['to']}\" ({road['id']})", line[:, :2]
        step = np.maximum(np.hypot(*np.diff(at, axis=0).T), 1e-6)
        limit = ground.road_facts["steepest"][road["importance"]]
        grade = np.abs(np.diff(line[:, roads.HEIGHT])) / step
        if (grade > limit + 0.002).any():
            yield f"{name}: it is too steep, {grade.max():.3f}, at {_place(at[grade.argmax()])}: at most {limit:g}"
        kind = ground.coarse_at(ground.coarse_water, *at.T)
        built = roads.heights_at(ground.height, ground.grid, *at.T)
        crossings = road["crossings"]
        # Those of the roads that it forks into, too.
        by_water = np.zeros(len(at), bool)
        for cross in every_crossing:
            by_water |= np.hypot(*(at - cross["at"]).T) <= cross["span"] / 2 + 8.0
        if (kind == 2).any() or ((kind == 1) & (built < ground.sea_level) & ~by_water).any():
            yield f"{name}: it runs through a lake or the sea at {_place(at[(kind == 1) | (kind == 2)][0])}"
        if road["surface"] != "deer_path":
            off, most = np.where(by_water, 0.0, np.abs(built - line[:, roads.HEIGHT])), CLIMB_OFF if road["surface"] == climbs.SURFACE else ROAD_OFF
            if (off > most).any():
                yield f"{name}: the ground is {off.max():.2f} m off from it at {_place(at[off.argmax()])}, and too far at {int((off > most).sum())} points"
            every = max(round(ROAD_SLOPE / roads.STEP), 1)
            if len(at) > every:
                slope = np.abs(built[every:] - built[:-every]) / (every * roads.STEP)
                slope[by_water[every:] | by_water[:-every]] = 0.0
                if slope.max() > limit + ROAD_STEEPER:
                    yield f"{name}: its ground is too steep, {slope.max():.2f}, at {_place(at[slope.argmax()])}"
        if of_water is not None:
            away, nearest = of_water.query(at)
            wet = away < water[nearest, 2] / 2
            for cross in crossings:
                wet &= np.hypot(*(at - cross["at"]).T) > cross["span"] / 2 + 2.0
            if wet.any():
                yield f"{name}: it runs in a river or a brook at {_place(at[wet][0])}, where it has no ford or bridge ({int(wet.sum())} points)"
        for cross in crossings:
            where = f"{name}: the {cross['kind']} at {_place(cross['at'])}"
            if cross["kind"] not in ("ford", "bridge") or cross["width"] <= 0 or not 0 <= cross["direction"] <= 180:
                yield f"{where} is not known well: {cross}"
            if cross["kind"] == "bridge" and cross["height"] < cross["level"] + BRIDGE_CLEAR:
                yield f"{where} is only {cross['height'] - cross['level']:.2f} m above the water"
            if cross["square"] < SQUARE:
                yield f"{where} goes over the water at {cross['square']:.0f} degrees"
            if np.hypot(*(at - cross["at"]).T).min() > roads.STEP or of_water is None or of_water.query(cross["at"])[0] > 2.0:
                yield f"{where} is not where the road crosses water"
        for end, point in ((road["from"], at[:1]), (road["to"], at[-1:])):
            if end in settlements and not roads.is_in(settlements[end], point, ROAD_ENDS)[0]:
                yield f"{name}: it does not come to {settlements[end]['name']}, but ends at {_place(point[0])}"
        # But where it comes to one over the river at its edge.
        over = np.zeros(len(at), bool)
        for cross in crossings:
            over |= np.hypot(*(at - cross["at"]).T) <= cross["span"] / 2 + roads.TO_RIVER + 2.0
        for place in settlements.values():
            fairies = place["kind"] == "grove" and "fairy" in place["people"]
            if roads.is_in(place, at, GROVE_CLEAR if fairies else -1.0 if "radius" in place else 0.0)[1:-1][~over[1:-1]].any():
                yield f"{name}: it runs through {place['name']}"


def _place(at):
    return f"({at[0]:.0f}, {at[1]:.0f})"


def check_reach(ground):
    """Whether every city and town can be reached by road from the others on its land mass."""
    masses, _ = ndimage.label(ground.coarse_water != 1)
    joined = {}

    def first_of(name):
        while joined.setdefault(name, name) != name:
            name = joined[name]
        return name

    for road, _ in ground.roads:
        joined[first_of(road["from"])] = first_of(road["to"])
    towns = [place for place in ground.map["settlements"] if place["kind"] in ("city", "town")]
    of_mass = {}
    for place in towns:
        x, z = (np.array([v], float) for v in place["at"])
        of_mass.setdefault(int(ground.coarse_at(masses, x, z)[0]), []).append(place["id"])
    main = max(of_mass.values(), key=len, default=[])
    for ids in of_mass.values():
        groups = {}
        for name in ids:
            groups.setdefault(first_of(name), []).append(name)
        for group in sorted(groups.values(), key=len)[:-1]:
            yield f"the roads: none goes from {', '.join(group)} to the other towns of the same land"
        for name in ids:
            if (ids is not main) != (name in ground.road_facts["by_ship"]):
                yield f"the roads: {name} is {'not ' if ids is not main else ''}reached only by ship"


def describe_roads(ground):
    """What is worth knowing of the roads."""
    for importance in roads.IMPORTANCE:
        found = [(road, line) for road, line in ground.roads if road["importance"] == importance]
        if not found:
            continue
        surfaces = {surface: sum(road["length"] for road, _ in found if road["surface"] == surface) / 1000 for surface in roads.SURFACES}
        steepest = max(float((np.abs(np.diff(line[:, roads.HEIGHT])) / np.maximum(np.hypot(*np.diff(line[:, :2], axis=0).T), 1e-6)).max()) for _, line in found)
        crossings = [cross for road, _ in found for cross in road["crossings"]]
        kinds = ", ".join(f"{sum(1 for cross in crossings if (cross['kind'], cross['over']) == (kind, over))} {kind}s over {over}s" for kind in ("ford", "bridge") for over in ("river", "brook"))
        yield (f"Roads, {importance}: {sum(surfaces.values()):.1f} km ({', '.join(f'{km:.1f} km {surface}' for surface, km in surfaces.items() if km)}), "
               f"at most {100 * steepest:.0f}% steep; {kinds}.")
    if ground.road_facts["by_ship"]:
        yield f"Reached only by ship: {', '.join(ground.road_facts['by_ship'])}."


def check_peak(ground):
    peak, coarse = float(ground.height.max()), float(ground.coarse_height.max())
    if abs(peak / coarse - 1) > PEAK_OFF:
        yield f"the highest peak: it is {peak:.0f} m, not within {100 * PEAK_OFF:.0f}% of the coarse map's {coarse:.0f} m"


def check_passes(ground):
    for pass_ in ground.map["passes"]:
        line = next(_across(pass_, 0.0))
        steep = ground.steep[ground.cell(line)]
        if (steep >= WALKABLE).any():
            x, z = line[steep.argmax(), :2]
            yield (f"pass \"{pass_['id']}\": it is too steep to walk at {int((steep >= WALKABLE).sum())} of {len(line)} points "
                   f"({steep.max():.0f} degrees at ({x:.0f}, {z:.0f}))")


def flats(ground):
    """Of each flat on the ways up into the mountains: (its id, how wide the widest round place in it is that is level, in metres, and how high,
    how wide its settings have it, and whether one comes to it from a path)."""
    paths = [line for road, line in ground.roads if road["surface"] == climbs.SURFACE]
    for flat in ground.road_facts.get("flats", []):
        line = np.array(flat["line"], float)
        least, most = ground.cell([line[:, :2].min(axis=0) - FLAT_NEAR]), ground.cell([line[:, :2].max(axis=0) + FLAT_NEAR])
        part = np.s_[least[0][0]:most[0][0] + 1, least[1][0]:most[1][0] + 1]
        x, z = ground.grid.x0 + ground.pixel * np.arange(part[1].start, part[1].stop), ground.grid.z0 + ground.pixel * np.arange(part[0].start, part[0].stop)
        at = np.stack(np.meshgrid(x, z), axis=-1)
        steep = ground.steep[part]
        near = np.min([np.hypot(at[..., 0] - px, at[..., 1] - pz) - wide for px, pz, _, wide in line], axis=0) < 12.0
        # Not for a stone's throw: over 10 m, for the ground is a bit rough.
        wide = 2 * ground.pixel * ndimage.distance_transform_edt(ndimage.uniform_filter(steep, 5) < LEVEL_IS)
        walked, _ = ndimage.label(steep <= CLIMB, np.ones((3, 3)))
        mine = [np.stack(ground.cell(path), axis=-1) - [part[0].start, part[1].start] for path in paths]
        mine = [cells[((cells >= 0) & (cells < steep.shape)).all(axis=1)] for cells in mine]
        reached = np.setdiff1d(np.concatenate([walked[tuple(cells.T)] for cells in mine] or [np.zeros(0, int)]), [0])
        from_path = near & np.isin(walked, reached)
        best = np.unravel_index(np.argmax(np.where(from_path if from_path.any() else near, wide, 0.0)), wide.shape)
        yield flat["id"], float(wide[best]), float(ground.height[part][best]), 2 * float(line[:, 3].max()), bool(from_path.any())


def check_climbs(ground):
    for road, line in ground.roads:
        if road["surface"] != climbs.SURFACE:
            continue
        steep = ground.steep[ground.cell(line)]
        for cross in (cross for other, _ in ground.roads for cross in other["crossings"]):
            steep[np.hypot(*(line[:, :2] - cross["at"]).T) <= cross["span"] / 2 + 8.0] = 0.0
        if (steep > CLIMB).any():
            yield (f"way up \"{road['id']}\": it is steeper than {CLIMB:g} degrees at {int((steep > CLIMB).sum())} of {len(line)} points "
                   f"({steep.max():.0f} at {_place(line[steep.argmax()])})")
    for name, wide, _, planned, reached in flats(ground):
        if not reached:
            yield f"flat \"{name}\": one doesn't come there from a path without a slope of more than {CLIMB:g} degrees"
        if wide < FLAT_WIDE * planned:
            yield f"flat \"{name}\": it is level over {wide:.0f} m, and not over {FLAT_WIDE * planned:.0f} m or more"


def describe_climbs(ground):
    for name in dict.fromkeys(road["id"] for road, _ in ground.roads if road["surface"] == climbs.SURFACE):
        pieces = [(road, line) for road, line in ground.roads if road["id"] == name]
        line = np.concatenate([line for _, line in pieces])
        yield (f"Way up \"{name}\": {sum(road['length'] for road, _ in pieces) / 1000:.1f} km, from {line[0, roads.HEIGHT]:.0f} m up to {line[:, roads.HEIGHT].max():.0f} m "
               f"and to {line[-1, roads.HEIGHT]:.0f} m; {float(np.median(ground.steep[ground.cell(line)])):.0f} degrees steep in the middle, {sum(len(road['crossings']) for road, _ in pieces)} crossings.")
    known = list(flats(ground))
    for name, wide, height, _, _ in known:
        yield f"Flat \"{name}\": level over {wide:.0f} m, {height:.0f} m high."
    if known:
        fields = [name for name, wide, height, _, reached in known if reached and height > SNOWFIELD[0] and wide >= SNOWFIELD[1]]
        yield f"Fields in the snow, above {SNOWFIELD[0]:g} m and {SNOWFIELD[1]:g} m wide or more: {len(fields)} ({', '.join(fields)})."


def crop_walkable(ground, crop):
    """How much of the square [crop] can be walked, or None where it is not in this world."""
    x, z, side = crop
    if min(x, z) < -ground.half or max(x, z) + side > ground.half:
        return None
    (row, last_row), (column, last_column) = ground.cell([[x, z], [x + side, z + side]])
    return float((ground.steep[row:last_row + 1, column:last_column + 1] < WALKABLE).mean())


def describe(ground, crop, share):
    """What is worth knowing beside whether it is right."""
    land = ground.height > ground.sea_level
    top = np.unravel_index(np.nanargmax(ground.height), ground.height.shape)
    x, z = (float(v[i]) for v, i in zip(ground.grid.axes(), (top[1], top[0])))
    peak, coarse = float(ground.height[top]), float(ground.coarse_height.max())
    steep = ground.steep[land]
    every = round(ground.map["pixel"] / ground.pixel)
    yield f"The highest peak is {peak:.0f} m, at ({x:.0f}, {z:.0f}); {coarse:.0f} m in the coarse map ({100 * (peak / coarse - 1):+.1f}%)."
    for number, name in sorted(ground.map["features"].items(), key=lambda item: item[1]):
        here = ground.coarse_features == int(number)
        if name in ground.map["ranges"] and here.any():
            highest = ground.height[:-1, :-1][np.kron(here, np.ones((every, every), bool))].max()
            yield f"Range \"{name}\": {highest:.0f} m; {ground.coarse_height[here].max():.0f} m in the coarse map."
    yield f"Of the land, {100 * float((steep < 25).mean()):.1f}% is under 25 degrees and {100 * float((steep < WALKABLE).mean()):.1f}% under 45."
    if share is not None:
        yield f"Of the {crop[2]:.0f} m square from ({crop[0]:.0f}, {crop[1]:.0f}), {100 * share:.1f}% is under 45."
    for river in ground.map["rivers"]:
        points = np.array(river["points"])
        straight = max(np.hypot(*(points[0, :2] - points[-1, :2])), 1.0)
        yield (f"River \"{river['id']}\": {points[0, WIDTH]:.1f} m wide and {points[0, DEPTH]:.1f} m deep at its source, "
               f"{points[-1, WIDTH]:.1f} m and {points[-1, DEPTH]:.1f} m at its end; {river['length'] / straight:.2f} times as long as a straight line.")
    if ground.brooks:
        yield from describe_streams(ground)
    yield from describe_roads(ground)
    for name, points, wide, _ in ship_channels(ground):
        along = np.hypot(*np.diff(points[:, :2], axis=0).T).sum()
        yield f"River \"{name}\": ships have a channel {SHIP_DEPTH:g} m deep and at least {wide.min():.0f} m wide, over {along / 1000:.1f} km."
    for pass_ in ground.map["passes"]:
        steep = ground.steep[ground.cell(next(_across(pass_, 0.0)))]
        yield f"Pass \"{pass_['id']}\": at most {steep.max():.0f} degrees along its line."
    yield from describe_climbs(ground)
    yield f"{len(ground.small_lakes.lakes)} small lakes, of {sum(lake['area'] for lake in ground.small_lakes.lakes) / 10000:.1f} ha together."
    yield from describe_water(ground)
    facing = ground.facing[land & (ground.steep > STEEP)]
    off = np.abs((facing + 22.5) % 45.0 - 22.5)
    yield (f"Of the steep ground, {100 * float((off < 2).mean()) if len(off) else 0:.1f}% faces within 2 degrees of one of the grid's "
           "eight directions (8.9% if it faced anywhere).")


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Checks the ground build_ground.py built.")
    parser.add_argument("--world", default=os.path.join(REPO, "world_build"), help="where it was built")
    parser.add_argument("--caves", default=os.path.join(REPO, "data", "world", "caves.json"), help="the caves, by which no small lake lies")
    parser.add_argument("--crop", nargs=3, type=float, default=CROP, metavar=("X", "Z", "SIDE"), help="the mountains to walk in")
    args = parser.parse_args()
    try:
        ground = Ground(args.world)
    except (OSError, ValueError, KeyError) as error:
        print(f"{PROG}: no built ground in {args.world} (run build_ground.py first): {error}", file=sys.stderr)
        return 2
    problems = list(check_tiles(ground))
    if np.isnan(ground.height).any():
        problems.append("the rest is checked only when every tile is built")
    else:
        problems += [problem for check in (check_rivers, check_ships, check_meetings, check_streams, check_fixed_points, check_lakes, check_coast, check_roads, check_peak, check_passes, check_climbs) for problem in check(ground)]
        with open(args.caves, encoding="utf-8") as f:
            problems += check_small_lakes(ground, json.load(f)["caves"])
        share = crop_walkable(ground, args.crop)
        if share is not None and share < CROP_WALKABLE:
            problems.append(f"the mountains: {100 * share:.1f}% of the square can be walked, not {100 * CROP_WALKABLE:.0f}%")
        print("\n".join(describe(ground, args.crop, share)))
    for problem in problems:
        print(f"{PROG}: {problem}", file=sys.stderr)
    print(f"{PROG}: {'FAILED' if problems else 'PASSED'}: {len(ground.tiles.names())} tiles, {len(ground.map['rivers'])} rivers, {len(ground.brooks)} brooks, {len(ground.roads)} roads, "
          f"{len(ground.map['lakes'])} lakes and {len(ground.small_lakes.lakes)} small ones, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

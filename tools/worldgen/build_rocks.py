#!/usr/bin/env python3
"""Lays the rocks of the continent on the built ground (#417; docs/design/world-building.md, "The rocks").

    tools/worldgen/build_ground.py       # first: the detailed ground, with its water and roads
    tools/worldgen/build_trees.py        # and the forests: no rock of these lies in one that has trees
    tools/worldgen/build_rocks.py        # then this: world_build/rocks/
    tools/worldgen/build_rocks.py --only x3z3   # only those of a tile of the ground (repeatable), to try something: "A few tiles at a time" there
    tools/worldgen/build_rocks.py --world DIR --jobs 4 --rocks FILE
    tools/worldgen/check_rocks.py        # and check them

data/world/rocks.json says which rocks there are, where and how many; rocks.py lays them, by the ground that paint.py paints there and by the causes that
decide on it (causes.py). None lies on a road, in a settlement, at the mouth of a cave or by a river, and in the sea only those of a rocky coast. How large each
kind is, is in assets/rocks/sizes.json, which tools/generate_rocks.gd writes. It writes in world_build/rocks/:

- rocks.bin: where which lie, square by square, and the numbers of each, as fallen.bin has them (build_trees.py);
- tones.bin: what the colour of the ground's own rock is multiplied with, by region ("tone" in rocks.json), so that it is of the rock that lies on it: three bytes
  for each place, half of it;
- rocks.json: what is in them, the landmarks, and which ground it was made for. It is written last.

It is an output, and not committed. It needs what build_ground.py needs.
"""

import argparse
import json
import multiprocessing
import os
import shutil
import sys
import time

import ground_env

PROG = "build_rocks.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from scipy import ndimage  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

import build_trees  # noqa: E402
import causes  # noqa: E402
import fallen  # noqa: E402
import grids  # noqa: E402
import paint  # noqa: E402
import rocks  # noqa: E402
import some_tiles  # noqa: E402
import stands  # noqa: E402
import tiles as tile_files  # noqa: E402

WORLD_DATA = build_trees.WORLD_DATA
PIECE = 512  # places along a piece of the continent that is worked out in one go
ROUND = 48.0  # metres of land round it that its sets can go over into
BROAD = 30.0  # metres over which the causes are smoothed for what goes by the land round about
CELL = 64.0  # metres along a square of the file
TONE_CELL, TONE_BLENDS = 32.0, 70.0  # metres along a place of the map of the ground's colours, and over which one goes over into the next
AT_BORDER = 24.0  # metres from the border of a piece from where on a set can meet one of the next
TREE_NUMBERS = 12  # of each tree in trees.bin
LAYERS = {"rocky": ("rock", "scree", "boulders"), "snowy": ("snow",), "sandy": ("desert", "desert_pan"), "sea_rock": ("sea_rock",)}

_builder = None  # What the workers get from this process.


class Builder:
    """What decides on where a rock can be: as build_trees.Builder, which says it for a tree."""

    what = "rocks"
    may_stand = build_trees.Builder.may_stand

    def __init__(self, world, layout, caves, forests, settings):
        self.tiles, self.ground = tile_files.Tiles.built(os.path.join(world, "ground"))
        self.painter = paint.Painter(world, with_parts=True)
        with open(layout, encoding="utf-8") as f:
            self.layout = json.load(f)
        with open(caves, encoding="utf-8") as f:
            self.caves = json.load(f)["caves"]
        self.water, self.roads = build_trees.lines_of(world)
        self.settings = settings
        with open(forests, encoding="utf-8") as f:
            with_trees = json.load(f)["forests"]
        self.forests = [feature["outline"] for feature in self.layout["features"] if with_trees.get(feature["id"], {}).get("layers")]
        self.trees = trees_of(world, self.ground["input"])
        self.in_the_open = in_the_open(world) if self.trees is not None else np.zeros((0, 2))
        self.coast = coast_of(world, self.painter)
        self.regions = rocks.Regions(settings, self.layout, self.off_coast)

    def clear(self, number):
        """How many metres the sets stay away from the landmark of that number, from -1 down."""
        return self.settings["landmarks"][-1 - number]["clear"]

    def off_coast(self, x, z):
        grid = self.coast.grid
        return ndimage.map_coordinates(self.coast.values, [(z - grid.z0) / grid.pixel, (x - grid.x0) / grid.pixel], order=1, mode="nearest")

    def land(self, grid):
        """The Land at a grid, with the layers that rocks.py goes by."""
        height = np.nan_to_num(self.tiles.read(grid.grown(self.painter.margin)))
        there = self.painter.causes_at(grid, height)
        more = round(self.painter.margin / grid.pixel) - 1
        height = height[more:-more, more:-more]
        slope = np.degrees(np.arctan(np.hypot(height[1:-1, 2:] - height[1:-1, :-2], height[2:, 1:-1] - height[:-2, 1:-1]) / (2 * grid.pixel)))
        weights = self.painter.weights(grid, height[1:-1, 1:-1], slope, there)[0]
        layers = {name: there[name].astype(np.float32) for name in causes.NAMES}
        layers |= {name: np.sum([weights[paint.NUMBER[one]] for one in some], axis=0).astype(np.float32) for name, some in LAYERS.items()}
        layers["steep"], layers["level"] = causes.between(slope, (16.0, 38.0)), causes.between(slope, (16.0, 5.0))
        land = Land(grid, height[1:-1, 1:-1], layers)
        land.broad = {name: ndimage.gaussian_filter(layer, BROAD / grid.pixel, mode="nearest") for name, layer in layers.items()}
        return land

    def can_lie(self, land, x, z, free, in_sea):
        """Where a rock can lie that covers [free] metres round a place."""
        if in_sea:
            good = self.may_stand(land.above_all(), x, z, free)
        else:
            good = self.may_stand(land, x, z, free)
        for outline in self.forests:
            good &= rocks.inside_outline(x, z, outline) < -(rocks.OFF_FOREST + free)
        if self.trees is not None and len(x):
            good &= self.trees.query(np.column_stack([x, z]))[0] > rocks.OFF_TREES + free
        for place in self.in_the_open:
            good &= (free < rocks.LARGE) | (np.hypot(x - place[0], z - place[1]) > rocks.OFF_OPEN + free)
        return good


class Land:
    """The [height] on a [grid] and the [causes], by name."""

    def __init__(self, grid, height, layers):
        self.grid, self.height, self.causes = grid, height, layers
        self.tangent = np.hypot(*np.gradient(height, grid.pixel))

    at = stands.Land.at

    def above_all(self):
        """The same as if no water stood there."""
        return Land(self.grid, np.full((self.grid.count,) * 2, 1e4), {})


def coast_of(world, painter):
    """How many metres each place of the built [world] is from the coast, below 0 in the sea."""
    sea = np.load(os.path.join(world, "biome.npy")) == painter.biomes.index("sea")
    off = np.where(sea, -ndimage.distance_transform_edt(sea), ndimage.distance_transform_edt(~sea)) * painter.pixel
    return grids.Layer(grids.over_world(painter.size, painter.pixel), off)


def trees_of(world, ground):
    """Where the trees stand that build_trees.py placed on that [ground], to be searched, or None."""
    folder = os.path.join(world, "trees")
    if not os.path.exists(os.path.join(folder, "trees.json")):
        return None
    with open(os.path.join(folder, "trees.json"), encoding="utf-8") as f:
        facts = json.load(f)
    if facts["ground"] != ground or not facts["count"]:
        return None
    numbers = np.fromfile(os.path.join(folder, "trees.bin"), "<f4", offset=4 * 6 * int(facts["squares"])).reshape(-1, TREE_NUMBERS)
    return cKDTree(numbers[:, [0, 2]].astype(np.float64))


def in_the_open(world):
    """Where the trees stand that no large rock may hide."""
    with open(os.path.join(world, "trees", "trees.json"), encoding="utf-8") as f:
        return np.array(json.load(f).get("in_the_open", []), np.float64).reshape(-1, 2)


def _lay(corner):
    """The sets of a piece of the continent, and which of them lie at its border."""
    side = PIECE * _builder.tiles.pixel
    box = (*corner, corner[0] + side, corner[1] + side)
    grid = grids.Grid(*corner, _builder.tiles.pixel, PIECE + 1).grown(ROUND)
    if np.isnan(_builder.tiles.read(grids.Grid(*corner, side, 2))).any():
        return []
    # Is there any region at all?
    x, z = (some.ravel() for some in grids.Grid(*corner, side / 32, 33).places())
    if all((_builder.regions.at(x, z, over) < 0).all() for over in (False, True)):
        return []
    land = _builder.land(grid)
    lying = fallen.Lying()
    for number, of, some in _builder.landmarks:
        for i, rock in enumerate(some):
            lying.add(rock["circles"], rock["wide"] + _builder.clear(number), False, (number, *of), i)
    found = rocks.lay(_builder.settings, _builder.regions, land, box, lambda x, z, free, in_sea: _builder.can_lie(land, x, z, free, in_sea), lying)
    sets = []
    for number, of, some in found:
        circles = np.concatenate([rock["circles"] for rock in some])
        wide = np.concatenate([rock["wide"] for rock in some])
        away = min((circles[:, 0] - wide - box[0]).min(), (circles[:, 1] - wide - box[1]).min(), (box[2] - circles[:, 0] - wide).min(), (box[3] - circles[:, 1] - wide).min())
        sets.append((away < AT_BORDER, (number, *of), [(rock["kind"], rock["numbers"], rock["circles"], rock["wide"], rock["loose"]) for rock in some]))
    return sets


def everything(builder, jobs, say, some=None):
    """All that lies on the continent of a [builder], which has its "landmarks": the number of the kind of each, and its numbers. With the some_tiles.Tiles [some] only what lies in those, and in
    the pieces round them, whose sets can be in the way of theirs."""
    global _builder
    _builder = builder
    side = PIECE * builder.tiles.pixel
    half = builder.tiles.size / 2
    squares = [(column, row) for row in range(round(2 * half / side)) for column in range(round(2 * half / side))] if some is None else some.corners(side, 1)
    corners = [(column * side - half, row * side - half) for column, row in squares]
    names, over = list(builder.settings["kinds"]), [one["over"] for one in builder.settings["sets"].values()]
    kinds, numbers, dropped, later = [], [], 0, []
    lying = fallen.Lying()
    for _, _, landmark in builder.landmarks:
        for rock in landmark:
            kinds.append(names.index(rock["kind"]))
            numbers.append(rock["numbers"])

    def keep(at, at_border, set_of, some):
        """Whether that set stays: two that lie across the border between two pieces have not seen each other."""
        if at_border and not all(lying.clear(circles, wide, loose, (at, *set_of)) for _, _, circles, wide, loose in some):
            return False
        for i, (kind, one, circles, wide, loose) in enumerate(some):
            if at_border:
                lying.add(circles, wide, loose, (at, *set_of), i)
            kinds.append(names.index(kind))
            numbers.append(one)
        return True

    with multiprocessing.get_context("fork").Pool(jobs) as pool:
        for at, sets in enumerate(pool.imap(_lay, corners)):
            if at % 32 == 31:
                say(f"{at + 1} of {len(corners)} pieces of the continent, {len(numbers)} {builder.what}")
            for one in sets:
                # Those of a region that lies over others give way to theirs.
                if over[one[1][0]]:
                    later.append((at, *one))
                else:
                    dropped += not keep(at, *one)
    dropped += sum(not keep(*one) for one in later)
    kinds, numbers = np.array(kinds, np.int64), np.array(numbers, np.float64).reshape(-1, rocks.NUMBERS)
    say(f"{len(numbers)} {builder.what}; {dropped} sets left out where two pieces of the continent meet")
    print("          " + ", ".join(f"{count} {name}" for name, count in zip(names, np.bincount(kinds, minlength=len(names))) if count))
    return kinds, numbers


def build(world, layout, caves, forests, jobs, what, only=None):
    start = time.perf_counter()

    def say(text):
        print(f"{time.perf_counter() - start:6.0f} s  {text}", flush=True)

    some, before = some_tiles.of(only, world, "rocks/rocks.json", "rocks", PROG)
    settings = rocks.read_settings(what)
    builder = Builder(world, layout, caves, forests, settings)
    pixel = builder.tiles.pixel

    def land_at(x, z):
        return builder.land(grids.Grid(round(x / pixel) * pixel - 64.0, round(z / pixel) * pixel - 64.0, pixel, round(128.0 / pixel) + 1))

    if not np.isnan(builder.tiles.read(grids.Grid(-builder.tiles.size / 2, -builder.tiles.size / 2, builder.tiles.side / 2, 2 * builder.tiles.across + 1))).all():
        # In a part of the world there are only those that are on it.
        here = [one for one in settings["landmarks"] if not np.isnan(builder.tiles.read(grids.Grid(round(one["at"][0] / pixel) * pixel, round(one["at"][1] / pixel) * pixel, pixel, 1))).any()]
        settings["landmarks"] = here
    out = os.path.join(world, "rocks")
    builder.landmarks = rocks.landmarks(settings, land_at, builder.can_lie, near=lambda x, z: some is None or some.have(x, z, 2 * PIECE * pixel))
    names = list(settings["kinds"])
    kinds, numbers = everything(builder, jobs, say, some)
    squares = some_tiles.Squares(*some_tiles.in_order(kinds, numbers, np.zeros(len(kinds), np.int64), CELL))
    if some is not None:
        squares = some_tiles.put_in(some, squares, os.path.join(out, "rocks.bin"), before, names, CELL, "rocks", PROG)
    else:
        shutil.rmtree(out, ignore_errors=True)
        os.makedirs(out)
    grid = grids.over_world(builder.tiles.size, TONE_CELL)
    region = builder.regions.at(*(some.ravel() for some in grid.places())).reshape(grid.shape)
    tones = np.array([[1.0, 1.0, 1.0], *(one["tone"] for one in settings["regions"].values())])[region + 1]
    tones = ndimage.gaussian_filter(tones, (TONE_BLENDS / TONE_CELL, TONE_BLENDS / TONE_CELL, 0), mode="nearest")
    tones = np.clip(np.rint(127.5 * tones), 0, 255).astype(np.uint8)
    seen = [{"id": one["id"], "name": one["name"], "kind": one["kind"], "at": one["at"], "from": one["from"],
             "look": round(float(np.degrees(np.arctan2(one["at"][0] - one["from"][0], one["from"][1] - one["at"][1]))) % 360.0, 1)} for one in settings["landmarks"]]
    if some is not None:
        seen = some_tiles.listed_in(some, seen, before["landmarks"])
        tones = np.where(some.have(*grid.places())[..., None], tones, np.fromfile(os.path.join(out, "tones.bin"), np.uint8).reshape(tones.shape))
    squares.write(os.path.join(out, "rocks.bin"))
    tones.tofile(os.path.join(out, "tones.bin"))
    with open(os.path.join(out, "rocks.json"), "w", encoding="utf-8") as f:
        json.dump({"ground": builder.ground["input"], "cell": CELL, "count": len(squares), "squares": len(squares.table), "kinds": names, "landmarks": seen,
                   "tones": {"x": grid.x0 - TONE_CELL / 2, "z": grid.z0 - TONE_CELL / 2, "cell": TONE_CELL, "count": grid.count}}, f, indent=1)
        f.write("\n")
    say(f"written to {out}{f', those of {some} anew' if some else ''}: {len(squares)} rocks in {len(np.unique(squares.table[:, :2], axis=0))} squares, {os.path.getsize(os.path.join(out, 'rocks.bin')) / 1e6:.1f} MB")
    return 0


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Lays the rocks of the continent on the built ground.")
    parser.add_argument("--world", default=os.path.join(build_trees.REPO, "world_build"), help="where the ground is built; the rocks go in its rocks/")
    parser.add_argument("--layout", default=os.path.join(WORLD_DATA, "layout.json"), help="the layout, with its settlements")
    parser.add_argument("--caves", default=os.path.join(WORLD_DATA, "caves.json"))
    parser.add_argument("--forests", default=stands.SETTINGS, help="which forests have trees")
    parser.add_argument("--rocks", default=rocks.SETTINGS, help="which rocks there are, where")
    some_tiles.add_to(parser)
    parser.add_argument("--jobs", type=int, default=min(8, os.cpu_count()), help="how many pieces of the continent at once (default 8)")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    try:
        return build(os.path.abspath(args.world), args.layout, args.caves, args.forests, args.jobs, args.rocks, args.only)
    except stands.SettingsError as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        return 2
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole ground in {args.world} (run build_ground.py first): {error!r}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

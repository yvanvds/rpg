#!/usr/bin/env python3
"""Places the trees of the forests on the built ground (#408; docs/design/world-building.md, "The trees").

    tools/worldgen/build_ground.py       # first: the detailed ground, with its water and roads
    tools/worldgen/build_trees.py        # then this: world_build/trees/
    tools/worldgen/build_trees.py --world DIR --jobs 4 --forests FILE

data/world/forests.json says which forests have trees, of which kinds, how many and where; stands.py places them, by the
ground that paint.py paints there and by the causes that decide on it (causes.py). None stands in or right by water, on
a road, in a settlement, at the mouth of a cave or on a steep wall. Godot, without a display or a GPU, then works out
how deep each has to stand and the colour of its leaves and its bark (finish_trees.gd), and writes them in world_build/trees/:

- trees.bin: where which trees stand, square by square, and the numbers of each;
- trees.json: what is in that file, and which ground it was made for. It is written last.

The same input gives the same trees. It needs the environment of build_ground.py, and Godot with the project imported.

Exit codes: 0 done, 1 Godot could not finish them, 2 bad usage or settings, no built ground there, or the environment or Godot
is missing.
"""

import argparse
import json
import multiprocessing
import os
import shutil
import subprocess
import sys
import time

import ground_env

PROG = "build_trees.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from scipy import ndimage  # noqa: E402

import grids  # noqa: E402
import paint  # noqa: E402
import ribbons  # noqa: E402
import roads  # noqa: E402
import settlements  # noqa: E402
import stands  # noqa: E402
import streams  # noqa: E402
import tiles as tile_files  # noqa: E402
from noise import fractal, smoothstep  # noqa: E402

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
WORLD_DATA = os.path.join(REPO, "data", "world")
PART = 256  # places along a part of a forest that is worked out in one go
ROUND = 160.0  # metres round the wood of the coarse map in which trees can stand: borders are ragged
OUTSIDE = 700.0  # metres past the outline of a forest up to which the wood there is still its own
CELL = 32.0  # metres along a square of the file
BY_WATER, BY_ROAD = 1.0, 1.0  # metres that the free ground of a tree keeps from the water, and from the edge of a road
NEAR_LINE = 8.0  # and up to where it is looked for those: more than the free ground of any
OVER_LAKE, OVER_SEA = 0.4, 1.5  # metres above their level from which on a tree can stand
RAGGED = 9.0  # metres past the edge of a settlement up to which there are none in places
BY_CAVE = 16.0  # metres round the mouth of a cave
NUMBERS = 8  # of each tree in the raw file: x, height, z, how it is turned, how wide and how high it is, how steep it is there, a chance

_builder = None  # What the workers get from this process.


class Builder:
    def __init__(self, world, layout, caves, forests):
        self.tiles, self.ground = tile_files.Tiles.built(os.path.join(world, "ground"))
        self.painter = paint.Painter(world)
        with open(layout, encoding="utf-8") as f:
            self.layout = json.load(f)
        with open(caves, encoding="utf-8") as f:
            self.caves = json.load(f)["caves"]
        self.outlines = {feature["id"]: feature["outline"] for feature in self.layout["features"] if feature["type"] == "forest"}
        self.settings = stands.read_settings(paint.GROUNDS, self.outlines, forests)
        with open(os.path.join(world, "map.json"), encoding="utf-8") as f:
            facts = json.load(f)
        with open(os.path.join(world, "ground", "water.json"), encoding="utf-8") as f:
            water = json.load(f)
        self.pixel = facts["pixel"]
        self.near_wood, self.whose = self._shared_out(np.load(os.path.join(world, "biome.npy")) == facts["biomes"].index("forest"))
        x, z, bank = (water["river_columns"].index(name) for name in ("x", "z", "bank"))
        rivers = [np.array(river["points"], np.float64)[:, [x, z, bank]] * (1, 1, 2) for river in water["rivers"]]
        brooks = [line[:, [streams.X, streams.Z, streams.WIDTH]] for _, _, line in ribbons.read(os.path.join(world, "ground"), water)]
        self.water = stands.Lines(rivers + brooks)
        self.roads = stands.Lines([line[:, [roads.X, roads.Z, roads.WIDTH]] for _, line in roads.read(os.path.join(world, "ground"))])

    def _shared_out(self, wood):
        """Where on the coarse map trees can stand, and the number of the outline that each place belongs to, or -1: hills can lie in a
        forest, so the map itself does not say whose it is."""
        middles = (np.arange(len(wood)) + 0.5) * self.pixel - self.tiles.size / 2
        x, z = np.meshgrid(middles, middles)
        whose = np.full(wood.shape, -1)
        for number, outline in enumerate(self.outlines.values()):
            whose[wood & settlements.inside((x, z), outline)] = number
        if (whose < 0).all():
            return np.zeros(wood.shape, bool), whose
        away, nearest = ndimage.distance_transform_edt(whose < 0, return_indices=True)
        whose = np.where(away * self.pixel <= OUTSIDE, whose[tuple(nearest)], -1)
        return ndimage.distance_transform_edt(~wood) * self.pixel <= ROUND, whose

    def land_of(self, name):
        """(the coarse map's pixels where trees of that forest can stand, the grid round them), or None if there are none."""
        mine = self.near_wood & (self.whose == list(self.outlines).index(name))
        if not mine.any():
            return None
        rows, columns = (np.flatnonzero(mine.any(axis=axis))[[0, -1]] for axis in (1, 0))
        half = self.tiles.size / 2
        side = PART * self.tiles.pixel
        first = [np.floor((cells[0] * self.pixel - half) / side) * side for cells in (columns, rows)]
        across = max((cells[1] + 1) * self.pixel - half - start for cells, start in zip((columns, rows), first))
        return mine, grids.Grid(float(first[0]), float(first[1]), self.tiles.pixel, int(np.ceil(across / side)) * PART + 1)

    def part(self, grid):
        """Of a part of a forest: how much of it bears trees by what is painted there, and the causes."""
        height = np.nan_to_num(self.tiles.read(grid.grown(self.painter.margin)))
        there = self.painter.causes.at(grid, height)
        more = round(self.painter.margin / grid.pixel) - 1
        height = height[more:-more, more:-more]
        slope = np.degrees(np.arctan(np.hypot(height[1:-1, 2:] - height[1:-1, :-2], height[2:, 1:-1] - height[:-2, 1:-1]) / (2 * grid.pixel)))
        weights = self.painter.weights(grid, height[1:-1, 1:-1], slope, there)[0]
        bears = sum(share * weights[paint.NUMBER[name]] for name, share in self.settings["grounds"].items())
        return bears.astype(np.float32), {name: values.astype(np.float32) for name, values in there.items()}

    def may_stand(self, land, x, z, free):
        """Where a tree can stand that needs [free] metres round its middle."""
        height = land.at(land.height, x, z)
        lake = self.painter._coarse_at(self.painter.lake_level, x, z, 0)
        good = (height > lake + OVER_LAKE) & (height > self.painter.sea_level + OVER_SEA)
        good &= self.water.beside(x, z, NEAR_LINE) > free + BY_WATER
        good &= self.roads.beside(x, z, NEAR_LINE) > free + BY_ROAD
        ragged = RAGGED * smoothstep(0.5 + 2.0 * fractal(x, z, self.painter.seed, "round_settlements", 14.0, 2))
        for place in self.layout.get("settlements", []):
            if place.get("underground"):
                continue
            x0, z0, x1, z1 = settlements.bounds(place)
            more = free + ragged
            near = np.flatnonzero((x > x0 - more) & (x < x1 + more) & (z > z0 - more) & (z < z1 + more) & good)
            for i in near:
                at = (x[i], z[i])
                if "outline" in place:
                    outline = place["outline"]
                    good[i] = not settlements.inside(at, outline) and min(settlements._to_side(at, a, b) for a, b in settlements.sides(outline)) > more[i]
                else:
                    good[i] = np.hypot(at[0] - place["at"][0], at[1] - place["at"][1]) > place["radius"] + more[i]
        for cave in self.caves:
            good &= np.hypot(x - cave["mouth"][0], z - cave["mouth"][1]) > BY_CAVE + free
        return good

    def trees_of(self, name, pool):
        forest = self.settings["forests"][name]
        found = self.land_of(name)
        if found is None:
            return None
        mine, whole = found
        across = (whole.count - 1) // PART
        places = [(row, column) for row in range(across) for column in range(across)]
        half = self.tiles.size / 2
        # Only those of its parts that have some of its land.
        coarse = [round(PART * self.tiles.pixel / self.pixel), *(round((start + half) / self.pixel) for start in (whole.z0, whole.x0))]
        places = [(row, column) for row, column in places
                  if mine[coarse[1] + row * coarse[0]:coarse[1] + (row + 1) * coarse[0], coarse[2] + column * coarse[0]:coarse[2] + (column + 1) * coarse[0]].any()]
        side = PART * self.tiles.pixel
        parts = [grids.Grid(whole.x0 + column * side, whole.z0 + row * side, self.tiles.pixel, PART + 1) for row, column in places]
        bears, there = np.zeros(whole.shape, np.float32), {}
        for (row, column), (share, some) in zip(places, pool.imap(_part, parts)):
            here = np.s_[row * PART:(row + 1) * PART + 1, column * PART:(column + 1) * PART + 1]
            bears[here] = share
            for cause, values in some.items():
                there.setdefault(cause, np.zeros(whole.shape, np.float32))[here] = values
        # Not on what is another forest's.
        x, z = whole.axes()
        rows, columns = (np.clip(((v + half) // self.pixel).astype(int), 0, len(mine) - 1) for v in (z, x))
        bears *= mine[np.ix_(rows, columns)]
        land = stands.Land(whole, np.nan_to_num(self.tiles.read(whole), nan=-1000.0), bears, there, self.settings["steep"])
        trees = stands.grow(forest, self.settings["kinds"], land, lambda x, z, free: self.may_stand(land, x, z, free))
        if forest["only"] is not None:
            trees = trees.only(settlements.inside((trees.x, trees.z), forest["only"]))
        return trees, land


def _part(grid):
    return _builder.part(grid)


def numbers_of(trees, land, seed):
    """The [NUMBERS] of each of [trees]."""
    # To the centimetre, by which its colours go too, so that its chances are always the same.
    columns, rows = np.rint(trees.x * 100.0), np.rint(trees.z * 100.0)
    x, z = columns / 100.0, rows / 100.0
    chance = [stands.chances(columns, rows, seed, which) for which in range(40, 43)]
    slope = np.tan(np.radians(land.at(land.slope, x, z)))
    high = trees.size * (1.0 + stands.HIGHER * (2.0 * chance[1] - 1.0))
    return np.column_stack([x, land.at(land.height, x, z), z, chance[0] * 2.0 * np.pi, trees.size, high, slope, chance[2]])


def build(world, layout, caves, forests, jobs, godot):
    global _builder
    start = time.perf_counter()

    def say(text):
        print(f"{time.perf_counter() - start:6.0f} s  {text}", flush=True)

    _builder = Builder(world, layout, caves, forests)
    out = os.path.join(world, "trees")
    shutil.rmtree(out, ignore_errors=True)
    raw = os.path.join(out, "raw")
    os.makedirs(raw)
    names = list(_builder.settings["kinds"])
    sets = []
    with multiprocessing.get_context("fork").Pool(jobs) as pool:
        for name, forest in _builder.settings["forests"].items():
            found = _builder.trees_of(name, pool)
            if found is None:
                say(f"{name} is not in this world")
                continue
            trees, land = found
            numbers = numbers_of(trees, land, forest["seed"])
            counts = np.bincount(trees.kind, minlength=len(names))
            say(f"{name}: {len(trees)} trees" + (", in the part that \"only\" gives" if forest["only"] is not None else ""))
            print("          " + ", ".join(f"{count} {kind}" for kind, count in zip(names, counts) if count))
            sets.append((name, forest["palette"], trees.kind, numbers))
    # Kind by kind, and in each the squares one after another.
    kind = np.concatenate([np.zeros(0, np.int64)] + [some for _, _, some, _ in sets])
    numbers = np.concatenate([np.zeros((0, NUMBERS))] + [some for *_, some in sets])
    forest = np.concatenate([np.zeros(0, np.int64)] + [np.full(len(some), i) for i, (*_, some) in enumerate(sets)])
    squares = np.floor(numbers[:, [0, 2]] / CELL).astype(np.int64)
    order = np.lexsort((numbers[:, 0], numbers[:, 2], squares[:, 0], squares[:, 1], kind))
    kind, numbers, forest, squares = kind[order], numbers[order], forest[order], squares[order]
    keys = np.column_stack([kind, squares, forest])
    first = np.flatnonzero(np.any(np.diff(keys, axis=0, prepend=keys[:1] - 1), axis=1)) if len(keys) else np.zeros(0, np.int64)
    # Of each square: its column and row, the kind, its forest, its first tree and how many it has.
    table = np.column_stack([squares[first], kind[first], forest[first], first, np.diff(np.append(first, len(keys)))])
    with open(os.path.join(raw, "trees.raw"), "wb") as f:
        f.write(table.astype("<i4").tobytes() + numbers.astype("<f4").tobytes())
    facts = {"ground": _builder.ground["input"], "cell": CELL, "count": len(keys), "squares": len(table), "kinds": names,
             "forests": [{"id": name, "palette": palette} for name, palette, *_ in sets]}
    with open(os.path.join(raw, "trees.json"), "w", encoding="utf-8") as f:
        json.dump(facts, f, indent=1)
        f.write("\n")
    done = subprocess.run([godot, "--headless", "--path", REPO, "-s", "res://tools/worldgen/finish_trees.gd", "--", raw, out],
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    if done.returncode or "FINISHED" not in done.stdout or not os.path.exists(os.path.join(out, "trees.json")):
        print(f"{done.stdout}\n{PROG}: Godot could not finish the trees, and exited with {done.returncode}", file=sys.stderr)
        return 1
    shutil.rmtree(raw)
    say(f"written to {out}: {len(keys)} trees in {len(np.unique(squares, axis=0))} squares, {os.path.getsize(os.path.join(out, 'trees.bin')) / 1e6:.1f} MB")
    return 0


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Places the trees of the forests on the built ground.")
    parser.add_argument("--world", default=os.path.join(REPO, "world_build"), help="where the ground is built; the trees go in its trees/")
    parser.add_argument("--layout", default=os.path.join(WORLD_DATA, "layout.json"), help="the layout, with its settlements")
    parser.add_argument("--caves", default=os.path.join(WORLD_DATA, "caves.json"))
    parser.add_argument("--forests", default=stands.SETTINGS, help="what grows where")
    parser.add_argument("--jobs", type=int, default=min(8, os.cpu_count()), help="how many parts of a forest at once (default 8)")
    parser.add_argument("--godot", default="godot", help="the Godot to run (default: the one on PATH)")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    if shutil.which(args.godot) is None:
        print(f"{PROG}: `{args.godot}` is not on PATH", file=sys.stderr)
        return 2
    try:
        return build(os.path.abspath(args.world), args.layout, args.caves, args.forests, args.jobs, args.godot)
    except stands.SettingsError as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        return 2
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole ground in {args.world} (run build_ground.py first): {error!r}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

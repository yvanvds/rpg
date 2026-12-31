#!/usr/bin/env python3
"""Lays out what flowers in the open land and puts its bushes there (#416; docs/design/world-building.md, "The meadows").

    tools/worldgen/build_trees.py        # first: the forests, on the detailed ground
    tools/worldgen/build_rocks.py        # the rocks
    tools/worldgen/build_wonders.py      # and the mushrooms, the crystals and the ice
    tools/worldgen/build_fields.py       # and the fields round the towns
    tools/worldgen/build_meadows.py      # then this: world_build/meadows/
    tools/worldgen/build_meadows.py --only x3z3    # all parts, and only the bushes of a tile of the ground (repeatable), to try something: "A few tiles at a time" there
    tools/worldgen/build_meadows.py --only-parts   # only the parts and the map of them, without the bushes

data/world/meadows.json says what grows where. It moves nothing that the others placed, and all of it goes by the land and by what stands on it: the
water, the roads, the settlements, the trees and the rocks. So run it again after any of them. In the fields round the towns (#496) their own parts lie, with their hedges. It writes in world_build/meadows/:

- parts.bin: which part lies where (meadows.py), a byte for each 4 m: a number from 1 on, or 0;
- meadows.json: what those numbers are, and which ground it was made for. It is written last;
- meadows.jpg: the map of the parts, to look at;
- trees/: the bushes, as build_trees.py writes the trees. Godot finishes them in the same way (finish_trees.gd).

The flowers are not in it: the game works out where each stands (scripts/world/meadow_field.gd), by those parts.

The same input gives the same. It needs what build_ground.py needs, and Godot with the project imported.
"""

import argparse
import json
import multiprocessing
import os
import shutil
import sys
import time
import zlib

import ground_env

PROG = "build_meadows.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

import build_rocks  # noqa: E402
import build_trees  # noqa: E402
import build_wonders  # noqa: E402
import fallen  # noqa: E402
import farmland  # noqa: E402
import finished  # noqa: E402
import forest_parts  # noqa: E402
import grids  # noqa: E402
import guards  # noqa: E402
import meadows  # noqa: E402
import paint  # noqa: E402
import rests  # noqa: E402
import roads  # noqa: E402
import signposts  # noqa: E402
import some_tiles  # noqa: E402
import stands  # noqa: E402
import tiles as tile_files  # noqa: E402
import towns  # noqa: E402
import wonders  # noqa: E402
from noise import fractal, smoothstep  # noqa: E402

PIECE = 256  # places along a piece of the continent that is worked out in one go
GROUND = 8.0  # metres from place to place where it is looked at which ground is painted
DENSER = 1.7  # times as many places for a bush as there are to be: some are too near another
NEAR = 8  # of the trees and stones round a bush so many are looked at
STEP = 0.35  # how much of its step along the road a bush of a hedge can stand out of line
ROUND = 64.0  # metres round a tile in which the bushes, and all else, can be in the way of those in it
GAPS = 17.0  # metres along which the noise goes that makes the gaps in a hedge
BY_FIELD = 9.0  # metres round the fields of a town in which there are only the bushes of their own hedges

_builder = None  # What the workers get from this process.


class Builder:
    """As build_trees.Builder, which says where a tree can stand; for bushes, and outside the forests."""

    may_stand = build_trees.Builder.may_stand

    def __init__(self, world, layout, caves, settings):
        self.settings = settings
        self.tiles, self.ground = tile_files.Tiles.built(os.path.join(world, "ground"))
        self.painter = paint.Painter(world, with_parts=True)
        with open(layout, encoding="utf-8") as f:
            self.layout = json.load(f)
        with open(caves, encoding="utf-8") as f:
            self.caves = json.load(f)["caves"]
        self.water, self.roads = build_trees.lines_of(world)
        self.parts = forest_parts.read(world)
        self.coast = build_rocks.coast_of(world, self.painter)
        # Until plough() there are none: build_groves.py, which goes by this too, runs before the towns are built.
        self.towns = None

    off_coast = build_rocks.Builder.off_coast

    def lay_out(self, world):
        self.meadows, self.shares, self.height = meadows.lay_out(self.settings, self.painter, self.tiles, world, self.layout, self.parts, self.off_coast)

    def plough(self, world):
        """Puts the fields round the towns on it, with their own trees and bushes among those of the settings, and the ground as it is dug there."""
        self.fields = farmland.Built(world, self.ground["input"])
        self.towns = towns.Built(world, self.ground["input"])
        if self.fields.farms:
            self.settings["bushes"] = {**self.settings["bushes"], **{name: {**meadows.BUSH, **tree} for name, tree in farmland.read_settings()["trees"].items()}}
            self.fields.stamp(self.meadows)
        self.painter.with_fields(self.fields)
        self.painter.with_towns(self.towns)
        self.tiles = towns.Dug(farmland.Dug(self.tiles, self.fields), self.towns)

    def is_open(self, x, z):
        """How open the land is at each place, 0 to 1: at the edge of a forest as much as the wood is gone there, not at all in a town that is laid out (#497), and else wholly."""
        in_forest = np.zeros(len(x), bool)
        for forest, (grid, _) in self.parts.maps.items() if self.parts is not None and self.painter.edges is not None else ():
            inside = (x >= grid.x0) & (z >= grid.z0) & (x <= grid.x0 + (grid.count - 1) * grid.pixel) & (z <= grid.z0 + (grid.count - 1) * grid.pixel)
            in_forest[inside] |= self.parts.at(forest, x[inside], z[inside]) > 0
        open_ = np.where(in_forest, self.painter.edges.gone_at(x, z), 1.0) if in_forest.any() else np.ones(len(x))
        return open_ if self.towns is None else open_ * (self.towns.kept_near(x, z) < 0.95)

    def bears(self, corner):
        """How much of the bushes the ground bears that is painted at each GROUND metres of the piece at [corner], and at its far edges."""
        grid = grids.Grid(*corner, GROUND, round(PIECE * self.tiles.pixel / GROUND) + 1)
        height = np.nan_to_num(self.tiles.read(grid.grown(self.painter.margin)))
        there = self.painter.causes_at(grid, height)
        more = round(self.painter.margin / grid.pixel) - 1
        height = height[more:-more, more:-more]
        slope = np.degrees(np.arctan(np.hypot(height[1:-1, 2:] - height[1:-1, :-2], height[2:, 1:-1] - height[:-2, 1:-1]) / (2 * grid.pixel)))
        weights = self.painter.weights(grid, height[1:-1, 1:-1], slope, there)[0]
        return grids.Layer(grid, sum(share * weights[paint.NUMBER[name]] for name, share in self.settings["grounds"].items()))


class Land:
    """The heights of a piece, as Builder.may_stand asks for them."""

    def __init__(self, tiles, corner):
        self.grid = grids.Grid(*corner, tiles.pixel, PIECE + 1).grown(2 * tiles.pixel)
        self.height = np.nan_to_num(tiles.read(self.grid), nan=-1000.0)
        self.slope = np.degrees(np.arctan(np.hypot(*np.gradient(self.height.astype(np.float64), tiles.pixel))))

    at = stands.Land.at


def _bushes(corner):
    """The bushes that can stand in the piece at [corner]: of each x, z, its kind, size, how near another may be, a chance, height and slope."""
    side, seed = PIECE * _builder.tiles.pixel, _builder.settings["seed"]
    parts = [part for region in _builder.settings["regions"].values() for part in region["parts"].values()]
    spots = grids.Grid(*corner, 16.0, round(side / 16.0) + 1).places()
    here = np.unique(_builder.meadows.at(*spots))
    by_hand = np.array([False, *(bool(part["at"]) for part in parts)])
    hedges = _builder.hedges[np.all((_builder.hedges[:, :2] >= corner) & (_builder.hedges[:, :2] < np.add(corner, side)), axis=1)]
    if not (here > 0).any() or np.isnan(_builder.tiles.read(grids.Grid(*corner, side, 2))).any():
        return np.zeros((0, 8))
    found = [hedges]
    for number, (name, bush) in enumerate(_builder.settings["bushes"].items()):
        # By its name, so that another kind among them changes nothing for it.
        own = seed + zlib.crc32(name.encode()) % 100000
        in_part = [None, *(part["bushes"].get(name) for part in parts)]
        if not any(in_part[one] for one in here):
            continue
        # As close everywhere on the continent, so that a piece doesn't matter; with those of a part that has more, others stay where they are.
        most = max(some["each"] for some in in_part if some)
        pitch = 100.0 / np.sqrt(DENSER * most)
        columns, rows = (np.arange(np.floor(start / pitch) - 1, np.ceil((start + side) / pitch) + 1) for start in corner)
        columns, rows = (some.ravel() for some in np.meshgrid(columns, rows))
        x, z = (columns + stands.chances(columns, rows, own, 1)) * pitch, (rows + stands.chances(columns, rows, own, 2)) * pitch
        inside = (x >= corner[0]) & (z >= corner[1]) & (x < corner[0] + side) & (z < corner[1] + side)
        columns, rows, x, z = (some[inside] for some in (columns, rows, x, z))
        # The part some metres away, by chance: so they go over into each other.
        away, turn = stands.BORDER_OF_PLANTS * np.sqrt(stands.chances(columns, rows, own, 3)), 2.0 * np.pi * stands.chances(columns, rows, own, 4)
        part = _builder.meadows.at(x + away * np.cos(turn), z + away * np.sin(turn))
        right_here = _builder.meadows.at(x, z)
        part = np.where((right_here > 0) & (part > 0) & ~by_hand[part] & ~by_hand[right_here], part, right_here)

        def by_part(value):
            return np.array([0.0 if some is None else value(some) for some in in_part])[part]

        # In groups, whose width is that of the part which has the most.
        metres = next(some["groups"][0] for some in in_part if some and some["each"] == most)
        noise = fractal(x, z, seed, f"bushes_{name}", metres, 2) + stands.RAGGED * fractal(x, z, seed, f"bushes_ragged_{name}", 7.0, 2)
        share = np.maximum(smoothstep((noise + stands.below(by_part(lambda some: some["groups"][1]))) / 0.12), by_part(lambda some: some["groups"][2]))
        share = share * by_part(lambda some: some["each"]) * pitch * pitch / 1e4 * _builder.is_open(x, z)
        stays = stands.chances(columns, rows, own, 5) < share
        columns, rows, x, z = (some[stays] for some in (columns, rows, x, z))
        size = (bush["size"][0] + (bush["size"][1] - bush["size"][0]) * stands.chances(columns, rows, own, 6) ** 1.3) * by_part(lambda some: some["larger"])[stays]
        found.append(np.column_stack([x, z, np.full(len(x), number), size, bush["free"] * size, stands.chances(columns, rows, own, 7)]))
    some = np.concatenate(found)
    if not len(some):
        return np.zeros((0, 8))
    land, bears = Land(_builder.tiles, corner), _builder.bears(corner)
    x, z, kind = some[:, 0], some[:, 1], some[:, 2].astype(int)
    bushes = list(_builder.settings["bushes"].values())
    slope = land.at(land.slope, x, z)
    steepest = np.array([bush["steep"] for bush in bushes])[kind]
    ground = stands.Land.at(bears, bears.values, x, z)
    where = np.rint(x * 100.0), np.rint(z * 100.0)
    stays = stands.chances(*where, seed, 8) < ground * (1.0 - smoothstep((slope / steepest - 0.8) / 0.2))
    some, slope = some[stays], slope[stays]
    free = np.array([bush["free"] for bush in bushes])[some[:, 2].astype(int)] * some[:, 3]
    stays = _builder.may_stand(land, some[:, 0], some[:, 1], np.minimum(free, some[:, 4] + 0.3))
    some, slope = some[stays], slope[stays]
    return np.column_stack([some, land.at(land.height, some[:, 0], some[:, 1]), slope])


def hedges_of(world, builder):
    """The bushes of the hedges along the roads, in the parts that have some: rows as those that _bushes() starts with."""
    how, names = builder.settings["hedge"], list(builder.settings["bushes"])
    seed, step = builder.settings["seed"], how.get("step", 1.6)
    kinds, common = [names.index(name) for name in how["kinds"]], np.array(list(how["kinds"].values()), np.float64)
    share = np.array([0.0, *(part["hedges"] for region in builder.settings["regions"].values() for part in region["parts"].values())])
    found = [np.zeros((0, 6))]
    if share.max() <= 0.0 or not kinds:
        return found[0]
    for road, line in roads.read(os.path.join(world, "ground")):
        if road["surface"] not in how["along"]:
            continue
        x, z, wide = line[:, roads.X], line[:, roads.Z], line[:, roads.WIDTH]
        length = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(x), np.diff(z)))])
        along = np.arange(0.0, length[-1], step)
        x, z, wide = (np.interp(along, length, some) for some in (x, z, wide))
        way = np.column_stack([np.gradient(x), np.gradient(z)]) if len(x) > 1 else np.zeros((len(x), 2))
        way /= np.maximum(np.hypot(*way.T), 1e-9)[:, None]
        for side in (-1.0, 1.0):
            # Every place by itself, so that a road that begins elsewhere has the same stretches of hedge.
            off = wide / 2 + how["off"]
            hx, hz = x - side * way[:, 1] * off, z + side * way[:, 0] * off
            chance = [stands.chances(np.rint(hx * 10.0), np.rint(hz * 10.0), seed, which) for which in range(20, 26)]
            hx, hz = hx + STEP * step * (chance[0] - 0.5), hz + STEP * step * (chance[1] - 0.5)
            stretch = fractal(hx + 4000.0 * side, hz, seed, "hedges", how["long"], 2)
            stays = stretch > stands.below(1.0 - share[builder.meadows.at(hx, hz)])
            stays &= fractal(hx, hz + 4000.0 * side, seed, "hedge_gaps", GAPS, 1) > stands.below(how["gaps"])
            stays &= (share[builder.meadows.at(hx, hz)] > 0.0) & (builder.is_open(hx, hz) > 0.5)
            kind = np.array(kinds)[np.minimum(np.searchsorted(np.cumsum(common / common.sum()), chance[2]), len(kinds) - 1)]
            least, most = (np.array([builder.settings["bushes"][name]["size"][end] for name in names])[kind] for end in (0, 1))
            size = (least + (most - least) * chance[3]) * how.get("larger", 1.0)
            # They stand before all others, and as close as their row has them.
            found.append(np.column_stack([hx, hz, kind, size, np.full(len(hx), 0.3 * step), 1.0 + chance[4]])[stays])
    return np.concatenate(found)


def of_fields(builder):
    """The bushes of the hedges round the fields, and the trees there, as _bushes() gives them: each stands where build_fields.py found room for it."""
    found = builder.fields.hedges(builder.settings["bushes"])
    rows = [np.zeros((0, 8))]
    side = PIECE * builder.tiles.pixel
    corners = np.floor(found[:, :2] / side).astype(int)
    for corner in np.unique(corners, axis=0):
        some = found[np.all(corners == corner, axis=1)]
        land = Land(builder.tiles, corner * side)
        rows.append(np.column_stack([some, land.at(land.height, some[:, 0], some[:, 1]), land.at(land.slope, some[:, 0], some[:, 1])]))
    return np.concatenate(rows)


def between(world, ground, found, trees, near=None):
    """Which of the bushes [found] are not in a tree, a rock or a large mushroom that stands there; [trees] is the file that says how much room a tree needs. Only what is [near](x, z) is looked at, if that is given."""
    at, wide = [np.zeros((0, 2))], [np.zeros(0)]
    if build_rocks.trees_of(world, ground) is not None:
        with open(trees, encoding="utf-8") as f:
            free = {name: kind["free"] for name, kind in json.load(f)["kinds"].items()}
        names, kind, numbers, _ = build_wonders.read_wood(world, ground, near)[0]
        at.append(numbers[:, [0, 2]])
        wide.append(np.array([free.get(name, 1.0) for name in names])[kind] * numbers[:, 4])
    for what, settings in (("rocks", None), ("wonders", wonders.read_settings())):
        for circles, much in build_wonders.circles_of_rocks(world, what, settings, near):
            at.append(circles)
            wide.append(much)
    # Nor in the ring that a guard tree beats bare, or where people rest.
    rings = np.concatenate([guards.rings(), rests.rings()])
    at.append(rings[:, :2])
    wide.append(rings[:, 2])
    # Nor before a signpost tree, or under an umbrella tree.
    places, much = signposts.off_bushes(world, some_tiles.read_json(wonders.SIZES))
    at.append(places)
    wide.append(much)
    at, wide = np.concatenate(at), np.concatenate(wide)
    good = np.ones(len(found), bool)
    if not len(at) or not len(found):
        return good
    # The few wide ones apart, or each place would have to look a long way round.
    for some in (wide <= 2.0, (wide > 2.0) & (wide <= 6.0), wide > 6.0):
        if some.any():
            tree = cKDTree(at[some])
            away, which = (values.reshape(len(found), -1) for values in tree.query(found[:, :2], k=min(NEAR, int(some.sum()))))
            good &= (away > wide[some][which] + 0.6 * found[:, 4:5]).all(axis=1)
    return good


def numbers_of(found, bushes, seed):
    """What finish_trees.gd takes of each of the bushes [found] (build_trees.NUMBERS)."""
    columns, rows = np.rint(found[:, 0] * 100.0), np.rint(found[:, 1] * 100.0)
    turn, high, chance = (stands.chances(columns, rows, seed, which) for which in range(40, 43))
    varies = np.array([bush["high"] for bush in bushes.values()])[found[:, 2].astype(int)]
    return np.column_stack([columns / 100.0, found[:, 6], rows / 100.0, 2.0 * np.pi * turn, found[:, 3], found[:, 3] * (1.0 + varies * (2.0 * high - 1.0)), np.tan(np.radians(found[:, 7])), chance, np.zeros(len(found))])


def write_bushes(out, builder, found, godot, some):
    """Writes the bushes [found] in the folder [out], as build_trees.py writes trees; those in the some_tiles.Tiles [some] in the place of what stood there, if that is given."""
    names = list(builder.settings["bushes"])
    squares = some_tiles.Squares(*some_tiles.in_order(found[:, 2].astype(np.int64), numbers_of(found, builder.settings["bushes"], builder.settings["seed"]), np.zeros(len(found), np.int64), build_trees.CELL))
    if some is None:
        shutil.rmtree(out, ignore_errors=True)
    if not len(squares) and not os.path.exists(os.path.join(out, "trees.json")):
        return
    os.makedirs(out, exist_ok=True)
    for empty in ("parts.bin", "glades.bin"):
        with open(os.path.join(out, empty), "wb"):
            pass
    facts = {"ground": builder.ground["input"], "cell": build_trees.CELL, "kinds": names, "families": [name.split("_")[0] for name in names],
             "forests": [{"id": "open_land", "palette": builder.settings["palette"]}], "fallen": {"kinds": []}, "parts": [], "glade_kinds": [], "glades": [], "named": [], "part_maps": []}
    finished.finish(out, facts, squares, some_tiles.Squares(np.zeros((0, fallen.NUMBERS)), []), godot, some, has_roof=False)


def build(world, layout, caves, trees, what, jobs, godot, only_parts=False, only=None):
    global _builder
    start = time.perf_counter()

    def say(text):
        print(f"{time.perf_counter() - start:6.0f} s  {text}", flush=True)

    some, _ = some_tiles.of(only, world, "meadows/meadows.json", "meadows", PROG)
    settings = meadows.read_settings(what)
    unknown = set(settings["grounds"]) - set(paint.GROUNDS)
    if unknown:
        raise stands.SettingsError(f"meadows.json: there is no ground {', '.join(sorted(unknown))}")
    unknown = set(settings["hedge"].get("along", [])) - set(roads.SURFACES)
    if unknown:
        raise stands.SettingsError(f"meadows.json: the hedges go along roads of {', '.join(sorted(unknown))}, which there are none of")
    _builder = builder = Builder(world, layout, caves, settings)
    builder.lay_out(world)
    builder.plough(world)
    for region, shares in builder.shares.items():
        say(f"{region}: " + ", ".join(f"{100 * share:.0f} % {part}" for part, share in shares.items()))
    out = os.path.join(world, "meadows")
    facts = os.path.join(out, "meadows.json")
    os.makedirs(out, exist_ok=True)
    if os.path.exists(facts):
        os.remove(facts)
    with open(os.path.join(out, "parts.bin"), "wb") as f:
        f.write(builder.meadows.numbers.tobytes())
    meadows.picture(os.path.join(out, "meadows.jpg"), builder.meadows, builder.shares, builder.height, builder.painter, world, builder.layout)
    if not only_parts:
        builder.hedges = hedges_of(world, builder)
        side = PIECE * builder.tiles.pixel
        half = builder.tiles.size / 2
        across = round(2 * half / side)
        squares = [(column, row) for row in range(across) for column in range(across)] if some is None else some.corners(side, 1)
        corners = [(column * side - half, row * side - half) for column, row in squares]
        with multiprocessing.get_context("fork").Pool(jobs) as pool:
            found = np.concatenate([np.zeros((0, 8)), *pool.imap(_bushes, corners, chunksize=4)])
        found = np.concatenate([found[~builder.fields.beside(found[:, 0], found[:, 1], BY_FIELD)], of_fields(builder)])
        say(f"{len(found)} places for bushes")
        if some is not None:
            found = found[some.have(found[:, 0], found[:, 1], ROUND)]
        found = found[between(world, builder.ground["input"], found, trees, None if some is None else lambda x, z: some.have(x, z, 2.0 * ROUND))]
        bushes = stands.Trees(found[:, 0], found[:, 1], found[:, 2].astype(np.int64), found[:, 3])
        found = found[stands._apart(bushes, found[:, 4], found[:, 4], found[:, 5])]
        if some is not None:
            found = found[some.have(found[:, 0], found[:, 1])]
        counts = np.bincount(found[:, 2].astype(int), minlength=len(settings["bushes"]))
        say(f"{len(found)} bushes: " + ", ".join(f"{count} {name}" for name, count in zip(settings["bushes"], counts) if count))
        write_bushes(os.path.join(out, "trees"), builder, found, godot, some)
    grid = builder.meadows.grid
    with open(facts, "w", encoding="utf-8") as f:
        json.dump({"ground": builder.ground["input"], "parts": [{"region": region, "id": part} for region, part in builder.meadows.names],
                   "map": {"x": grid.x0, "z": grid.z0, "cell": grid.pixel, "count": grid.count}}, f, indent=1)
        f.write("\n")
    say(f"written to {out}")
    return 0


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Lays out what flowers in the open land, and puts its bushes there.")
    parser.add_argument("--world", default=os.path.join(build_trees.REPO, "world_build"), help="where the ground is built; it writes in its meadows/")
    parser.add_argument("--layout", default=os.path.join(build_trees.WORLD_DATA, "layout.json"), help="the layout, with its settlements")
    parser.add_argument("--caves", default=os.path.join(build_trees.WORLD_DATA, "caves.json"))
    parser.add_argument("--forests", default=stands.SETTINGS, help="how much room each kind of tree needs")
    parser.add_argument("--meadows", default=meadows.SETTINGS, help="what grows where")
    parser.add_argument("--jobs", type=int, default=min(8, os.cpu_count()), help="how many pieces of the continent at once (default 8)")
    some_tiles.add_to(parser)
    parser.add_argument("--only-parts", action="store_true", help="only lay out the parts and draw them; the bushes stay as they are")
    parser.add_argument("--godot", default="godot", help="the Godot to run (default: the one on PATH)")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    if shutil.which(args.godot) is None:
        print(f"{PROG}: `{args.godot}` is not on PATH", file=sys.stderr)
        return 2
    try:
        return build(os.path.abspath(args.world), args.layout, args.caves, args.forests, args.meadows, args.jobs, args.godot, args.only_parts, args.only)
    except finished.NotFinished as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        return 1
    except stands.SettingsError as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        return 2
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole ground in {args.world} (run build_ground.py first): {error!r}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

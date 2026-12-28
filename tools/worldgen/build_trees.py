#!/usr/bin/env python3
"""Places the trees of the forests on the built ground (#408; docs/design/world-building.md, "The trees").

    tools/worldgen/build_ground.py       # first: the detailed ground, with its water and roads
    tools/worldgen/build_trees.py        # then this: world_build/trees/ and world_build/parts/
    tools/worldgen/build_regions.py      # and then this, when the parts are new: it paints by them
    tools/worldgen/build_trees.py --world DIR --jobs 4 --forests FILE --fallen FILE
    tools/worldgen/build_trees.py --only-parts   # the parts, the glades and the map of them, without trees

data/world/forests.json says which forests have trees, of which kinds, how many and where. First forest_parts.py lays out the parts of
each forest (#424) and the glades in them (#423; glades.py), with a map to look at, world_build/parts/<forest>.jpg; stands.py then places the trees, by those and by the
ground that paint.py paints there and by the causes that decide on it (causes.py). None stands in or right by water, on
a road, in a settlement, at the mouth of a cave or on a steep wall. Between them fallen.py lays the dead wood and the boulders of data/world/fallen.json (#400), hollows.py makes some of the old trees hollow (#426), and rarities.py puts the rare trees among them (#410). At last some get another shape of their kind (#439). Round the small lakes of data/world/small_lakes.json the wood
opens, and lake_shores.py plants what likes the water there (#443). Godot, without a display or a GPU, then works out
how deep each has to stand and the colour of its leaves and its bark (finish_trees.gd), and writes them in world_build/trees/:

- trees.bin: where which trees stand, square by square, and the numbers of each;
- fallen.bin: in the same way the dead wood and the boulders, by fallen.py;
- canopy.bin: where their crowns cover the sky;
- parts.bin: which part of a forest lies where, a byte for each place of its map;
- glades.bin: in the same way which kind of glade lies where, by numbers that go on after those of the parts;
- trees.json: what is in those files, the lists of the hollow trees and of those with a name, and which ground it was made for. It is written last.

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
import tempfile
import time

import ground_env

PROG = "build_trees.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from scipy import ndimage  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

import causes  # noqa: E402
import climbs  # noqa: E402
import fallen  # noqa: E402
import forest_parts  # noqa: E402
import grids  # noqa: E402
import hollows  # noqa: E402
import lake_shores  # noqa: E402
import paint  # noqa: E402
import rarities  # noqa: E402
import ribbons  # noqa: E402
import roads  # noqa: E402
import settlements  # noqa: E402
import small_lakes  # noqa: E402
import stands  # noqa: E402
import streams  # noqa: E402
import tiles as tile_files  # noqa: E402
from noise import fractal, smoothstep  # noqa: E402

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
WORLD_DATA = os.path.join(REPO, "data", "world")
PIECE = 256  # places along a piece of a forest that is worked out in one go
CELL = 32.0  # metres along a square of the file
BY_WATER, BY_ROAD = 1.0, 1.0  # metres that the free ground of a tree keeps from the water, and from the edge of a road
MOVED = 0.02  # metres by which the ground is another beside a way up into the mountains
NEAR_LINE = 8.0  # and up to where it is looked for those: more than the free ground of any
OVER_LAKE, OVER_SEA = 0.4, 1.5  # metres above their level from which on a tree can stand
RAGGED = 9.0  # metres past the edge of a settlement up to which there are none in places
BY_CAVE = 16.0  # metres round the mouth of a cave
NUMBERS = 8  # of each tree in the raw file: x, height, z, how it is turned, how wide and how high it is, how steep it is there, a chance

_builder = None  # What the workers get from this process.


class Builder:
    def __init__(self, world, layout, caves, forests, what_fell=fallen.SETTINGS, cut=None):
        """Of the built [world]. If that is as it was before the ways up into the mountains were cut into it, [cut] is the world as it is now (climbs.py)."""
        self.cut = (tile_files.Tiles.built(os.path.join(cut, "ground"))[0],
                    stands.Lines([line[:, [roads.X, roads.Z, roads.WIDTH]] for road, line in roads.read(os.path.join(cut, "ground")) if road["surface"] == climbs.SURFACE])) if cut else None
        self.tiles, self.ground = tile_files.Tiles.built(os.path.join(world, "ground"))
        self.painter = paint.Painter(world)
        with open(layout, encoding="utf-8") as f:
            self.layout = json.load(f)
        with open(caves, encoding="utf-8") as f:
            self.caves = json.load(f)["caves"]
        self.woods = forest_parts.Woods(world, self.layout, self.tiles.size)
        self.settings = stands.read_settings(paint.GROUNDS, self.woods.outlines, forests)
        self.woods.add({name: forest["area"] for name, forest in self.settings["forests"].items() if forest["area"]})
        for name, forest in self.settings["forests"].items():
            unknown = set(forest["grows_in"]) - {place["id"] for place in self.layout.get("settlements", [])}
            if unknown:
                raise stands.SettingsError(f"forests.json: {name} grows in {', '.join(sorted(unknown))}, which is no settlement of the layout")
        self.fallen = fallen.read_settings(what_fell)
        fallen.check(self.settings["forests"], self.fallen)
        self.parts, shares, self.glades = forest_parts.build(world, self.settings["forests"], self.layout, self.painter, self.tiles, self.woods)
        # Not by the glades: how many trees stand round one is not up to its grass.
        self.painter.go_by(self.parts)
        self.shares = {forest: ", ".join(f"{100 * share:.0f} % {part}" for part, share in some.items()) for forest, some in shares.items()}
        self.water, self.roads = lines_of(world)
        # The small lakes (#443) of the world as it is now, round which the wood opens.
        self.lakes, self.lake_settings = small_lakes.Built(os.path.join(cut or world, "ground")), small_lakes.beside(layout)
        if self.lakes.lakes and self.lake_settings is None:
            raise stands.SettingsError(f"there is no {small_lakes.NAME} beside {layout}, for the lakes of this world")

    def piece(self, grid, forest):
        """Of a piece of that [forest]: how much of it bears trees by what is painted there, and the causes."""
        height = np.nan_to_num(self.tiles.read(grid.grown(self.painter.margin)))
        there = self.painter.causes_at(grid, height)
        # The ground of a forest beside it that comes after it in the settings begins softly in this one: nothing here moves for that.
        order = list(self.settings["forests"])
        for number, (other, _) in enumerate(self.parts.names, 1):
            if order.index(other) > order.index(forest):
                there.pop(self.parts.cause(number), None)
        more = round(self.painter.margin / grid.pixel) - 1
        height = height[more:-more, more:-more]
        slope = np.degrees(np.arctan(np.hypot(height[1:-1, 2:] - height[1:-1, :-2], height[2:, 1:-1] - height[:-2, 1:-1]) / (2 * grid.pixel)))
        weights = self.painter.weights(grid, height[1:-1, 1:-1], slope, there)[0]
        grounds = self.settings["grounds"]
        bears = sum(share * weights[paint.NUMBER[name]] for name, share in grounds.items())
        for number, (forest, part) in enumerate(self.parts.names, 1):
            for name, share in self.settings["forests"][forest]["parts"][part]["bears"].items():
                bears = bears + (share - grounds.get(name, 0.0)) * weights[paint.NUMBER[name]] * there.get(self.parts.cause(number), 0.0)
        return bears.astype(np.float32), {name: there[name].astype(np.float32) for name in causes.NAMES}

    def may_stand(self, land, x, z, free, grows_in=()):
        """Where a tree can stand that needs [free] metres round its middle. Of the settlements only those it [grows_in] are not in its way: groves; and round the water of any."""
        height = land.at(land.height, x, z)
        lake = self.painter.lake_level_at(x, z)
        good = (height > lake + OVER_LAKE) & (height > self.painter.sea_level + OVER_SEA)
        good &= self.water.beside(x, z, NEAR_LINE) > free + BY_WATER
        good &= self.roads.beside(x, z, NEAR_LINE) > free + BY_ROAD
        ragged = RAGGED * smoothstep(0.5 + 2.0 * fractal(x, z, self.painter.seed, "round_settlements", 14.0, 2))
        by_water = settlements.by_water(self.layout, x, z)
        for place in self.layout.get("settlements", []):
            if place.get("underground") or place["id"] in grows_in:
                continue
            x0, z0, x1, z1 = settlements.bounds(place)
            more = free + ragged
            near = np.flatnonzero((x > x0 - more) & (x < x1 + more) & (z > z0 - more) & (z < z1 + more) & good & ~by_water)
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
        """The Trees of a forest, their Land, what lies between them: the kinds and the numbers of the dead wood and the boulders; and the trees with a name. None if it is not in this world."""
        forest = self.settings["forests"][name]
        found = self.woods.land_of(name, self.tiles.pixel)
        if found is None:
            return None
        mine, whole = found
        across = (whole.count - 1) // PIECE
        places = [(row, column) for row in range(across) for column in range(across)]
        half = self.tiles.size / 2
        # Only those of its pieces that have some of its land.
        coarse = [round(PIECE * self.tiles.pixel / self.woods.pixel), *(round((start + half) / self.woods.pixel) for start in (whole.z0, whole.x0))]
        places = [(row, column) for row, column in places
                  if mine[coarse[1] + row * coarse[0]:coarse[1] + (row + 1) * coarse[0], coarse[2] + column * coarse[0]:coarse[2] + (column + 1) * coarse[0]].any()]
        side = PIECE * self.tiles.pixel
        pieces = [grids.Grid(whole.x0 + column * side, whole.z0 + row * side, self.tiles.pixel, PIECE + 1) for row, column in places]
        bears, there = np.zeros(whole.shape, np.float32), {}
        for (row, column), (share, some) in zip(places, pool.imap(_piece, [(grid, name) for grid in pieces])):
            here = np.s_[row * PIECE:(row + 1) * PIECE + 1, column * PIECE:(column + 1) * PIECE + 1]
            bears[here] = share
            for cause, values in some.items():
                there.setdefault(cause, np.zeros(whole.shape, np.float32))[here] = values
        # Not on what is another forest's.
        bears *= self.woods.on(mine, whole)

        height = np.nan_to_num(self.tiles.read(whole), nan=-1000.0)
        if forest["heights"] is not None:
            bears *= stands.by_height(height, forest["heights"], *whole.places(), forest["seed"]).astype(np.float32)

        def part(x, z):
            if name not in self.parts.maps:
                return np.zeros(len(x), int)
            return np.maximum(self.parts.at(name, x, z).astype(int) + 1 - self.parts.number(name, next(iter(forest["parts"]))), 0)

        land = stands.Land(whole, height, bears, there, self.settings["steep"], part, self.glades, name, forest["glades"].get("ways_in", (0, 0.0)))

        def may_stand(x, z, free):
            return self.may_stand(land, x, z, free, forest["grows_in"])

        trees = stands.grow(forest, self.settings["kinds"], land, may_stand)
        lying = fallen.Lying()
        kind, numbers, gone = fallen.lay(forest, self.settings["kinds"], self.fallen, land, trees, may_stand, lying)
        trees = trees.only(~gone)
        hollows.make(forest, self.settings["kinds"], land, trees, fallen.lines(kind, numbers, self.fallen["kinds"]), may_stand)
        clear = hollows.clear_of(trees, self.settings["kinds"])
        more, their_numbers, gone = fallen.lay(forest, self.settings["kinds"], self.fallen, land, trees, lambda x, z, free: may_stand(x, z, free) & clear(x, z, free), lying, last=True)
        trees = trees.only(~gone)
        kind, numbers = np.concatenate([kind, more]), np.concatenate([numbers, their_numbers])
        trees, named = rarities.make(forest, self.settings["kinds"], land, trees, kind, numbers, self.fallen["kinds"], may_stand)
        stands.with_shapes(trees, forest["shapes"], self.settings["kinds"], forest["seed"], named)
        if forest["only"] is not None:
            named = [one for one in named if settlements.inside((one["x"], one["z"]), forest["only"])]
            trees = trees.only(settlements.inside((trees.x, trees.z), forest["only"]))
            here = settlements.inside((numbers[:, 0], numbers[:, 2]), forest["only"])
            kind, numbers = kind[here], numbers[here]
        if self.cut:
            trees, (kind, numbers) = self.beside_ways(trees, land, kind, numbers, named)
        if self.lakes.lakes:
            trees, (kind, numbers) = self.by_lakes(trees, kind, numbers, named)
        return trees, land, (kind, numbers), named

    def by_lakes(self, trees, kind, numbers, named):
        """What of the [trees] and of what lies there, [kind] and [numbers], is left where the wood opens round the small lakes."""
        stay = lake_shores.clear(self.lakes, self.lake_settings, self.painter.seed, trees.x, trees.z, self.reach_of(trees.kind, trees.size))
        for one in named:
            if not stay[np.hypot(trees.x - one["x"], trees.z - one["z"]).argmin()]:
                raise stands.SettingsError(f"{small_lakes.NAME}: the tree {one['id']} stands in the way of a lake, at ({one['x']}, {one['z']})")
        starts, ends, wide, _ = fallen.lines(kind, numbers, self.fallen["kinds"])
        still = lake_shores.not_in_water(self.lakes, starts, ends, wide)
        return trees.only(stay), (kind[still], numbers[still])

    def reach_of(self, kind, size):
        """How many metres trees need free round them."""
        return np.array([about["free"] for about in self.settings["kinds"].values()], np.float64)[kind] * size

    def shores(self, sets, lies):
        """Adds what stands and lies round the small lakes to the [sets] of the trees, (name, palette, kinds, numbers), and to what [lies] there, (kinds, numbers, set)."""
        places = np.concatenate([np.zeros((0, 2))] + [numbers[:, [0, 2]] for *_, numbers in sets])
        reach = np.concatenate([np.zeros(0)] + [self.reach_of(kinds, numbers[:, 4]) for _, _, kinds, numbers in sets])
        of_set = np.concatenate([np.zeros(0, np.int64)] + [np.full(len(kinds), i) for i, (_, _, kinds, _) in enumerate(sets)])
        lying = np.concatenate([np.zeros((0, 2))] + [np.concatenate([start + share * (end - start) for share in np.linspace(0.0, 1.0, 9)]) for start, end, *_ in
                                                     (fallen.lines(kinds, numbers, self.fallen["kinds"]) for kinds, numbers, _ in lies)])
        lying = cKDTree(lying) if len(lying) else None
        tiles, ways = self.cut or (self.tiles, self.roads)
        stood, laid = {}, {}
        for lake in self.lakes.lakes:
            land = lake_shores.Round(tiles, lake["grid"])
            off = land.at(-lake["inside"], places[:, 0], places[:, 1])
            size = (lake["grid"].count - 1) * lake["grid"].pixel
            here = np.flatnonzero((off < lake_shores.FOREST_NEAR) & (np.abs(places - [lake["grid"].x0 + size / 2, lake["grid"].z0 + size / 2]) < size / 2).all(axis=1))

            def is_free(x, z, free):
                good, by_water = (self.roads.beside(x, z, NEAR_LINE) > free + BY_ROAD) & (ways.beside(x, z, NEAR_LINE) > free + BY_ROAD), settlements.by_water(self.layout, x, z)
                for place in self.layout.get("settlements", []):
                    if not place.get("underground"):
                        x0, z0, x1, z1 = settlements.bounds(place)
                        good &= (x < x0) | (x > x1) | (z < z0) | (z > z1) | by_water
                for cave in self.caves:
                    good &= np.hypot(x - cave["mouth"][0], z - cave["mouth"][1]) > BY_CAVE + free
                return good

            def may_stand(x, z, free):
                good = is_free(x, z, free) & (self.water.beside(x, z, NEAR_LINE) > free + BY_WATER)
                return good if lying is None else good & (lying.query(np.column_stack([x, z]))[0] > free + lake_shores.ROOM)

            trees = lake_shores.plant(lake, self.lake_settings, land, self.settings["kinds"], self.painter.seed, places[here], reach[here], may_stand)
            mine = np.bincount(of_set[here], minlength=len(sets)) if len(here) else np.zeros(1, int)
            of = int(mine.argmax()) if mine.max() >= lake_shores.IN_FOREST else -1
            stood.setdefault(of, []).append((trees.kind, numbers_of(trees, land, self.painter.seed)))
            everything = np.concatenate([places[here], trees.places()]), np.concatenate([reach[here], self.reach_of(trees.kind, trees.size)])
            laid.setdefault(of, []).append(lake_shores.lay(lake, self.lake_settings, land, self.fallen["kinds"], self.painter.seed, *everything, lambda x, z: is_free(x, z, 0.5)))
        if -1 in stood:
            sets.append((*lake_shores.OPEN_LAND, np.zeros(0, np.int64), np.zeros((0, NUMBERS))))
        for of, some in stood.items():
            name, palette, kinds, numbers = sets[of]
            sets[of] = (name, palette, *(np.concatenate(both) for both in zip((kinds, numbers), *some)))
            lies += [(kinds, numbers, np.full(len(kinds), of % len(sets))) for kinds, numbers in laid[of]]
        return sum(len(kinds) for some in stood.values() for kinds, _ in some), sum(len(kinds) for some in laid.values() for kinds, _ in some)

    def beside_ways(self, trees, land, kind, numbers, named):
        """What of the [trees] on that [land] and of what lies there, [kind] and [numbers], is not in the way of the ways up into the mountains, nor on a bank of theirs
        that is too steep. The [land] gets the ground as it is now."""
        tiles, ways = self.cut
        height = np.nan_to_num(tiles.read(land.grid), nan=-1000.0)
        moved = np.abs(height - land.height) > MOVED
        land.height, land.slope = height, np.degrees(np.arctan(np.hypot(*np.gradient(height.astype(np.float64), land.grid.pixel))))
        free = np.array([kind["free"] for kind in self.settings["kinds"].values()], np.float64)[trees.kind] * trees.size
        stay = ways.beside(trees.x, trees.z, NEAR_LINE) > free + BY_ROAD
        stay &= (land.at(land.slope, trees.x, trees.z) < self.settings["steep"][0]) | (land.at(moved.astype(np.float32), trees.x, trees.z) == 0.0)
        for one in named:
            if not stay[np.hypot(trees.x - one["x"], trees.z - one["z"]).argmin()]:
                raise stands.SettingsError(f"climbs.json: the tree {one['id']} stands in the way, at ({one['x']}, {one['z']})")
        # What lies there has its place on the ground from one end to the other.
        reach = np.array([np.abs(piece["long"]).max() for piece in self.fallen["kinds"].values()], np.float64)[kind] * numbers[:, 3] + BY_ROAD
        x, z = numbers[:, 0], numbers[:, 2]
        still = ways.beside(x, z, reach.max(initial=0.0)) > reach
        if moved.any():
            still &= land.at(ndimage.distance_transform_edt(~moved) * land.grid.pixel, x, z) > reach
        return trees.only(stay), (kind[still], numbers[still])


def lines_of(world):
    """The rivers and the brooks of a built [world], and its roads, as stands.Lines."""
    with open(os.path.join(world, "ground", "water.json"), encoding="utf-8") as f:
        water = json.load(f)
    x, z, bank = (water["river_columns"].index(name) for name in ("x", "z", "bank"))
    rivers = [np.array(river["points"], np.float64)[:, [x, z, bank]] * (1, 1, 2) for river in water["rivers"]]
    brooks = [line[:, [streams.X, streams.Z, streams.WIDTH]] for _, _, line in ribbons.read(os.path.join(world, "ground"), water)]
    return stands.Lines(rivers + brooks), stands.Lines([line[:, [roads.X, roads.Z, roads.WIDTH]] for _, line in roads.read(os.path.join(world, "ground"))])


def _piece(grid_of_forest):
    return _builder.piece(*grid_of_forest)


def numbers_of(trees, land, seed):
    """The [NUMBERS] of each of [trees]."""
    # To the centimetre, by which its colours go too, so that its chances are always the same.
    columns, rows = np.rint(trees.x * 100.0), np.rint(trees.z * 100.0)
    x, z = columns / 100.0, rows / 100.0
    chance = [stands.chances(columns, rows, seed, which) for which in range(40, 43)]
    slope = np.tan(np.radians(land.at(land.slope, x, z)))
    high = trees.size * (1.0 + stands.HIGHER * (2.0 * chance[1] - 1.0))
    turn = np.where(np.isnan(trees.turn), chance[0] * 2.0 * np.pi, trees.turn)
    return np.column_stack([x, land.at(land.height, x, z), z, turn, trees.size, high, slope, chance[2]])


def squares_of(kind, numbers, forest, cell=CELL):
    """Puts what stands or lies somewhere in the order of the files: kind by kind, and in each the squares one after another. Returns the numbers of all, and for each
    square its column and row, the kind, its forest, its first one and how many it has."""
    squares = np.floor(numbers[:, [0, 2]] / cell).astype(np.int64)
    order = np.lexsort((numbers[:, 0], numbers[:, 2], squares[:, 0], squares[:, 1], kind))
    keys = np.column_stack([kind, squares, forest])[order]
    first = np.flatnonzero(np.any(np.diff(keys, axis=0, prepend=keys[:1] - 1), axis=1)) if len(keys) else np.zeros(0, np.int64)
    return numbers[order], np.column_stack([keys[first][:, [1, 2, 0, 3]], first, np.diff(np.append(first, len(keys)))])


def _palette_of(part):
    """The colours that the leaves have in a [part], if it has its own."""
    return {"palette": part["palette"]} if part["palette"] else {}


def build(world, layout, caves, forests, jobs, godot, only_parts=False, what_fell=fallen.SETTINGS):
    global _builder
    start = time.perf_counter()

    def say(text):
        print(f"{time.perf_counter() - start:6.0f} s  {text}", flush=True)

    # The forests grow on the ground as it was before the ways up into the mountains were cut (climbs.py): so nothing moves in them for those.
    before = tempfile.TemporaryDirectory(prefix="uncut_")
    was = climbs.as_it_was(world, before.name)
    _builder = Builder(was, layout, caves, forests, what_fell, world if was != world else None)
    if was != world:
        shutil.rmtree(os.path.join(world, "parts"), ignore_errors=True)
        shutil.copytree(os.path.join(was, "parts"), os.path.join(world, "parts"))
    for name, shares in _builder.shares.items():
        say(f"the parts of {name}: {shares}")
    kinds = [(glade["forest"], glade["kind"]) for glade in _builder.glades.list]
    for forest, kind in _builder.glades.kinds:
        say(f"{kinds.count((forest, kind))} glades of the kind {kind} in {forest}")
    if only_parts:
        return 0
    out = os.path.join(world, "trees")
    shutil.rmtree(out, ignore_errors=True)
    raw = os.path.join(out, "raw")
    os.makedirs(raw)
    names = list(_builder.settings["kinds"])
    sets, lies, with_name = [], [], []
    with multiprocessing.get_context("fork").Pool(jobs) as pool:
        for name, forest in _builder.settings["forests"].items():
            if not forest["layers"]:
                # Open land that only has parts, such as a desert (#415): what stands in those is of wonders.json.
                continue
            found = _builder.trees_of(name, pool)
            if found is None:
                say(f"{name} is not in this world")
                continue
            trees, land, (kind, lying), named = found
            with_name += [{"forest": name, **one} for one in named]
            numbers = numbers_of(trees, land, forest["seed"])
            counts = np.bincount(trees.kind, minlength=len(names))
            say(f"{name}: {len(trees)} trees" + (", in the part that \"only\" gives" if forest["only"] is not None else ""))
            print("          " + ", ".join(f"{count} {kind}" for kind, count in zip(names, counts) if count))
            sets.append((name, forest["palette"], trees.kind, numbers))
            say(f"{name}: {len(kind)} pieces of dead wood and boulders")
            pieces = list(_builder.fallen["kinds"])
            print("          " + ", ".join(f"{count} {piece}" for piece, count in zip(pieces, np.bincount(kind, minlength=len(pieces))) if count))
            lies.append((kind, lying, np.full(len(kind), len(sets) - 1)))
    if _builder.lakes.lakes:
        planted, laid = _builder.shores(sets, lies)
        say(f"{len(_builder.lakes.lakes)} small lakes: {planted} trees on their shores, and {laid} trunks in them")
    nothing = (np.zeros(0, np.int64), np.zeros((0, NUMBERS)), np.zeros(0, np.int64))
    numbers, table = squares_of(*(np.concatenate(some) for some in zip(nothing, *((kind, some, np.full(len(some), i)) for i, (*_, kind, some) in enumerate(sets)))))
    nothing = (np.zeros(0, np.int64), np.zeros((0, fallen.NUMBERS)), np.zeros(0, np.int64))
    lying, lying_table = squares_of(*(np.concatenate(some) for some in zip(nothing, *lies)))
    with open(os.path.join(out, "fallen.bin"), "wb") as f:
        f.write(lying_table.astype("<i4").tobytes() + lying.astype("<f4").tobytes())
    with open(os.path.join(raw, "trees.raw"), "wb") as f:
        f.write(table.astype("<i4").tobytes() + numbers.astype("<f4").tobytes())
    facts = {"ground": _builder.ground["input"], "cell": CELL, "count": len(numbers), "squares": len(table), "kinds": names,
             "families": [kind["family"] or name.split("_")[0] for name, kind in _builder.settings["kinds"].items()],
             "forests": [{"id": name, "palette": palette} for name, palette, *_ in sets],
             "fallen": {"count": len(lying), "squares": len(lying_table), "kinds": list(_builder.fallen["kinds"])},
             "parts": [{"forest": forest, "id": part, **_palette_of(_builder.settings["forests"][forest]["parts"][part])} for forest, part in _builder.parts.names],
             "glade_kinds": [{"forest": forest, "id": kind} for forest, kind in _builder.glades.kinds],
             "glades": [{key: glade[key] for key in ("forest", "kind", "x", "z", "size")} for glade in _builder.glades.list],
             "named": with_name,
             "part_maps": [{"x": grid.x0, "z": grid.z0, "cell": grid.pixel, "count": grid.count} for grid, _ in _builder.parts.maps.values()]}
    with open(os.path.join(raw, "trees.json"), "w", encoding="utf-8") as f:
        json.dump(facts, f, indent=1)
        f.write("\n")
    with open(os.path.join(out, "parts.bin"), "wb") as f:
        f.write(b"".join(numbers.tobytes() for _, numbers in _builder.parts.maps.values()))
    with open(os.path.join(out, "glades.bin"), "wb") as f:
        for forest, (grid, _) in _builder.parts.maps.items():
            outside, kind = _builder.glades.over(grid, forest)
            f.write(np.where(outside < 0.0, kind + len(_builder.parts.names), 0).astype(np.uint8).tobytes())
    done = subprocess.run([godot, "--headless", "--path", REPO, "-s", "res://tools/worldgen/finish_trees.gd", "--", raw, out],
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    if done.returncode or "FINISHED" not in done.stdout or not os.path.exists(os.path.join(out, "trees.json")):
        print(f"{done.stdout}\n{PROG}: Godot could not finish the trees, and exited with {done.returncode}", file=sys.stderr)
        return 1
    shutil.rmtree(raw)
    say(f"written to {out}: {len(numbers)} trees in {len(np.unique(table[:, :2], axis=0))} squares, {os.path.getsize(os.path.join(out, 'trees.bin')) / 1e6:.1f} MB, and {len(lying)} pieces of dead wood and boulders")
    return 0


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Places the trees of the forests on the built ground.")
    parser.add_argument("--world", default=os.path.join(REPO, "world_build"), help="where the ground is built; the trees go in its trees/")
    parser.add_argument("--layout", default=os.path.join(WORLD_DATA, "layout.json"), help="the layout, with its settlements")
    parser.add_argument("--caves", default=os.path.join(WORLD_DATA, "caves.json"))
    parser.add_argument("--forests", default=stands.SETTINGS, help="what grows where")
    parser.add_argument("--fallen", default=fallen.SETTINGS, help="the dead wood and the boulders that there are")
    parser.add_argument("--jobs", type=int, default=min(8, os.cpu_count()), help="how many pieces of a forest at once (default 8)")
    parser.add_argument("--only-parts", action="store_true", help="only lay out the parts of the forests and the glades, and draw them")
    parser.add_argument("--godot", default="godot", help="the Godot to run (default: the one on PATH)")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    if shutil.which(args.godot) is None:
        print(f"{PROG}: `{args.godot}` is not on PATH", file=sys.stderr)
        return 2
    try:
        return build(os.path.abspath(args.world), args.layout, args.caves, args.forests, args.jobs, args.godot, args.only_parts, args.fallen)
    except stands.SettingsError as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        return 2
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole ground in {args.world} (run build_ground.py first): {error!r}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

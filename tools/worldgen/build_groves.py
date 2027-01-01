#!/usr/bin/env python3
"""Places the trees outside the forests (#414; docs/design/world-building.md, "The trees of the open land"): small woods, rows along roads, water and fields, orchards, loose groups
and single trees; the windharps on the ways up into the mountains (#457); and the lamp trees along the main roads (#458). At the very end come the trees of the bridges of living roots (#464), and what is in the way of those goes.

    tools/worldgen/build_trees.py        # first: the forests, on the detailed ground
    tools/worldgen/build_groves.py       # then this, before the regions, the rocks, the wonders and the meadows
    tools/worldgen/build_groves.py --only x3z3   # only those of a tile of the ground (repeatable), to try something
    tools/worldgen/build_groves.py --only-parts  # only the parts and the map of them, without trees

data/world/groves.json says what stands where (groves.py). They keep clear of the land of the forests, whose trees stay as they are, of the water, the roads and the settlements, and of what a town
keeps free (data/world/towns/). They go
in the files of build_trees.py, world_build/trees/, beside those of the forests, which it left in raw/ there: so all that reads the trees has them. Run it again after build_trees.py,
and as often as you like: it always begins with the forests alone. In world_build/groves/ it writes for itself:

- groves.json: which woods, rows, orchards and groups there are, and where; and which ground it was made for;
- groves.jpg: the map of the parts and the trees, to look at.

The same input gives the same trees. It needs what build_ground.py needs, and Godot with the project imported.
"""

import argparse
import json
import multiprocessing
import os
import shutil
import sys
import time

import ground_env

PROG = "build_groves.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402
from scipy import ndimage  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

import build_meadows  # noqa: E402
import build_trees  # noqa: E402
import causes  # noqa: E402
import fallen  # noqa: E402
import finished  # noqa: E402
import forest_parts  # noqa: E402
import grids  # noqa: E402
import groves  # noqa: E402
import lake_shores  # noqa: E402
import lamp_trees  # noqa: E402
import lone_wonders  # noqa: E402
import meadows  # noqa: E402
import paint  # noqa: E402
import roads  # noqa: E402
import root_bridges  # noqa: E402
import settlements  # noqa: E402
import some_tiles  # noqa: E402
import stands  # noqa: E402
import streams  # noqa: E402
import ribbons  # noqa: E402
import town_plan  # noqa: E402
import towns as town_files  # noqa: E402

GROUND = 8.0  # metres from place to place where it is looked at which ground is painted
SMALLEST_WOOD = 7  # old trees: with fewer it isn't a wood
OLD = 2.5  # metres: a kind with a crown as wide as that is a tree by which a forest is closed
CLOSED = (24.0, 1.0 / 260.0)  # metres round a place, and how many such trees on a square metre of that make it closed wood: where it thins out (borders.py) fewer stand
OPENED = 0.5  # how much of the wood has to be gone in the edge of a forest where trees of the open land stand
BESIDE_ITS = 70.0  # metres from its trees up to which the land of a forest is in the way of a small wood, with its felled grounds and coppices; bare rock farther off isn't
AROUND_TREE = 0.7  # of its crown that a tree of a forest keeps free of others
NEAR = 8  # of the trees round one so many are looked at
WINDHARPS_STEEPEST = 36.0  # degrees of the ground on which one of the trees across the wind can stand
TOWN_TRIES = 60  # places that are tried for an orchard of a town
SURELY = 0.01  # the chance of a tree by which the game leaves it out from afar: such a one it never does
NAMED_FREE = 0.6  # metres round a tree with a name in which no bridge of roots may come
ROUND = 128.0  # metres round a tile in which what stands can decide on what does in it
SAME_FORK = 12.0  # metres: ends of roads that are nearer than that to each other are one crossroads

_builder = None  # What the workers get from this process.


class Builder(build_meadows.Builder):
    """What is known of the world, and where in the open land what can stand."""

    def __init__(self, world, layout, caves, settings, kinds, what_fell, of_forests):
        super().__init__(world, layout, caves, settings)
        # The parts of the forests that people made: felled grounds, coppices, the commons of the settlements.
        self.made = [number for number, (forest, part) in enumerate(self.parts.names if self.parts is not None else (), 1) if of_forests[forest].get("parts", {}).get(part, {}).get("made")]
        self.kinds, self.fallen = kinds, what_fell
        self.half = self.tiles.size / 2

    def lay_out(self, world, of_meadows):
        """Lays out the parts, and looks how the land is; near_trees() tells it later where the forests are."""
        # A region is where its flowers have it, but its parts are its own.
        regions = {name: {**of_meadows["regions"][name], "parts_seed": about["seed"], "parts": about["parts"]} for name, about in self.settings["regions"].items()}
        self.grid = grid = grids.Grid(-self.half, -self.half, meadows.WIDE, round(self.tiles.size / meadows.WIDE))
        self.there, height = seen = forest_parts.land_seen(self.painter, self.tiles, world, grid)
        self.lie = height
        self.meadows, self.shares, self.height = meadows.lay_out({"regions": regions}, self.painter, self.tiles, world, self.layout, self.parts, self.off_coast, seen)
        self.slope = np.degrees(np.arctan(np.hypot(*np.gradient(ndimage.gaussian_filter(height, 1.0), grid.pixel))))
        # Looked at closely only where there is some.
        near = forest_parts._away(self.painter.rivers + self.painter.brooks, grid) < 100.0
        self.dry = np.full(grid.shape, 40.0)
        self.dry[near] = np.minimum(self.water.beside(*(some[near] for some in grid.places()), 40.0), 40.0)
        lake = np.maximum(self.painter._coarse_at(self.painter.lake_level, *grid.places(), 0), self.painter.small_lakes.level_at(*grid.places(), 0.0))
        wet = (height < lake) | (height < self.painter.sea_level + build_trees.OVER_SEA)
        self.dry = np.where(wet, 0.0, np.minimum(self.dry, ndimage.distance_transform_edt(~wet) * grid.pixel if wet.any() else 40.0))
        in_town = np.zeros(grid.shape, bool)
        for place in self.layout.get("settlements", []):
            if not place.get("underground"):
                x0, z0, x1, z1 = settlements.bounds(place)
                rows, columns = (slice(max(int((start - axis[0]) // grid.pixel), 0), max(int((end - axis[0]) // grid.pixel) + 2, 0)) for start, end, axis in ((z0, z1, grid.axes()[1]), (x0, x1, grid.axes()[0])))
                x, z = (some[rows, columns] for some in grid.places())
                in_town[rows, columns] |= settlements.inside((x, z), place["outline"]) if "outline" in place else np.hypot(x - place["at"][0], z - place["at"][1]) < place["radius"]
        self.town = np.minimum(ndimage.distance_transform_edt(~in_town) * grid.pixel, 1e4) if in_town.any() else np.full(grid.shape, 1e4)

    def near_trees(self, kinds, numbers, forest, names, lying):
        """Notes how far each place is from the closed wood of the forests, and which of the forests, whose [names] these are, is the nearest; which land is [free] of them; and where the trees stand that
        are left where a forest thins out (#440) and round the settlements (#442), with what is [lying] there, (kinds, numbers): small woods grow round those."""
        crown, free = (np.array([kind[key] for kind in self.kinds.values()]) for key in ("crown", "free"))
        grid = self.grid
        columns, rows = (np.clip(np.rint((numbers[:, i] + self.half) / grid.pixel).astype(int), 0, grid.count - 1) for i in (0, 2))
        x, z = (some.ravel() for some in grid.places())
        self.free = self.is_free(x, z).reshape(grid.shape)
        # Those by the small lakes in the open land are no forest.
        in_forest = np.array([name != lake_shores.OPEN_LAND[0] for name in names] or [False])[forest]
        large = in_forest & (crown[kinds] >= OLD)
        count = np.zeros(grid.shape, np.float32)
        np.add.at(count, (rows[large], columns[large]), 1.0 / grid.pixel ** 2)
        closed = ndimage.gaussian_filter(count, CLOSED[0] / grid.pixel) > CLOSED[1]
        there = np.zeros(grid.shape, bool)
        there[rows[in_forest], columns[in_forest]] = True
        if there.any():
            closed |= ~self.free & meadows.of_others(self.parts, grid) & (ndimage.distance_transform_edt(~there) * grid.pixel < BESIDE_ITS)
        self.wood, self.forest = np.full(grid.shape, 1e4), np.full(grid.shape, -1)
        whose = np.full(grid.shape, -1)
        whose[rows[in_forest], columns[in_forest]] = forest[in_forest]
        whose[~closed] = -1
        if (whose >= 0).any():
            self.wood = ndimage.distance_transform_edt(~closed) * grid.pixel
            self.forest = whose[tuple(ndimage.distance_transform_edt(whose < 0, return_distances=False, return_indices=True))]
        self.forests = names
        # What is in the closed wood is in nobody's way: nothing is planted there.
        near = self.wood[rows, columns] > 0.0
        starts, ends, wide, _ = fallen.lines(*lying, self.fallen["kinds"])
        pieces = [np.zeros((0, 3))] + [np.column_stack([np.linspace(start, end, int(np.hypot(*(end - start))) + 2), np.full(int(np.hypot(*(end - start))) + 2, much)])
                                       for start, end, much in zip(starts, ends, wide) if self.seen(self.wood, start[:1], start[1:])[0] > 0.0]
        self.standing = np.concatenate([np.column_stack([numbers[near][:, [0, 2]], np.maximum(AROUND_TREE * crown, free)[kinds[near]] * numbers[near][:, 4]]), *pieces])

    def is_free(self, x, z):
        """Which places are no forest's: outside the forests, and in their edges where the wood has thinned out and people made nothing."""
        free = self.is_open(x, z) > OPENED
        for forest, (grid, _) in self.parts.maps.items() if self.made else ():
            inside = np.flatnonzero((x >= grid.x0) & (z >= grid.z0) & (x <= grid.x0 + (grid.count - 1) * grid.pixel) & (z <= grid.z0 + (grid.count - 1) * grid.pixel))
            free[inside] &= ~np.isin(self.parts.at(forest, x[inside], z[inside]), self.made)
        return free

    def seen(self, layer, x, z, order=0):
        at = [(np.asarray(v, np.float64) + self.half) / self.grid.pixel for v in (z, x)]
        return ndimage.map_coordinates(layer, at, output=np.float64, order=order, mode="nearest")

    def cause(self, name, x, z):
        return self.seen(self.there[name], x, z, 1)

    def ground_of(self, grid):
        """How much of the trees the ground bears that is painted at each GROUND metres of [grid], as a Layer."""
        wide = grids.Grid(np.floor(grid.x0 / GROUND) * GROUND, np.floor(grid.z0 / GROUND) * GROUND, GROUND, int(np.ceil((grid.count - 1) * grid.pixel / GROUND)) + 2)
        height = np.nan_to_num(self.tiles.read(wide.grown(self.painter.margin)))
        there = self.painter.causes_at(wide, height)
        more = round(self.painter.margin / wide.pixel) - 1
        height = height[more:-more, more:-more]
        slope = np.degrees(np.arctan(np.hypot(height[1:-1, 2:] - height[1:-1, :-2], height[2:, 1:-1] - height[:-2, 1:-1]) / (2 * wide.pixel)))
        weights = self.painter.weights(wide, height[1:-1, 1:-1], slope, there)[0]
        return grids.Layer(wide, sum(share * weights[paint.NUMBER[name]] for name, share in self.settings["grounds"].items()))


def _wood(job):
    """The trees of a small wood, and what lies in it: (the numbers of their kinds, their build_trees.NUMBERS, the same of what lies there)."""
    recipe, x, z, size, chance_seed, grows_in = job
    settings = _builder.settings
    wood = settings["woods"][recipe]
    shape = groves.Shape(wood, x, z, size, np.random.default_rng(chance_seed))
    pixel = _builder.tiles.pixel
    reach = np.ceil(shape.reach() / pixel) * pixel
    grid = grids.Grid(np.floor((x - reach) / pixel) * pixel, np.floor((z - reach) / pixel) * pixel, pixel, round(2 * reach / pixel) + 2)
    height = np.nan_to_num(_builder.tiles.read(grid), nan=-1000.0)
    ground = _builder.ground_of(grid)
    places = grid.places()
    bears = (shape.on(*places) * stands.Land.at(ground, ground.values, *places) * _builder.is_free(*(some.ravel() for some in places)).reshape(grid.shape)).astype(np.float32)
    there = {name: _builder.cause(name, *places).astype(np.float32) for name in causes.NAMES}
    land = stands.Land(grid, height, bears, there, settings["steep"])
    # Its seed is that of all woods, and all goes by the place: so another wood changes nothing in this one.
    forest = {**stands.FOREST, "seed": groves.own_seed(settings["seed"], "wood", recipe), "layers": wood["layers"], "fallen": wood["fallen"]}

    standing = _builder.standing
    standing = standing[(np.abs(standing[:, :2] - (x, z)) < reach + 20.0).all(axis=1)]

    def may_stand(px, pz, free):
        return _builder.may_stand(land, px, pz, free, grows_in) & _builder.is_free(px, pz) & _clear_of(np.column_stack([px, pz]), free, standing[:, :2], standing[:, 2])

    trees = stands.grow(forest, _builder.kinds, land, may_stand)
    kind, lying, gone = fallen.lay(forest, _builder.kinds, _builder.fallen, land, trees, may_stand, fallen.Lying())
    trees = trees.only(~gone)
    numbers = build_trees.numbers_of(trees, land, settings["seed"])
    # Seen from afar a wood of thirty trees can't miss as many as a forest can.
    numbers[:, 7] *= settings["seen_afar"]["woods"]
    return trees.kind, numbers, kind, lying


def _stand(job):
    """Which of the trees [found] (groves.Found) in the piece at [corner] can stand there: (their places in the list, how high the ground is there, and how steep)."""
    corner, which, found = job
    land = build_meadows.Land(_builder.tiles, corner)
    # In the edge of a forest only where that has thinned out: the rest is the forest's own.
    free = _builder.is_free(found[:, 0], found[:, 1])
    which, found = which[free], found[free]
    x, z, kind = found[:, 0], found[:, 1], found[:, 2].astype(int)
    ground = _builder.ground_of(land.grid)
    slope = land.at(land.slope, x, z)
    steep = _builder.settings["steep"]
    share = stands.Land.at(ground, ground.values, x, z) * (1.0 - stands.smoothstep((slope - steep[0]) / (steep[1] - steep[0])))
    # A gap where the ground hardly bears any, but no gaps in a row through a meadow.
    stays = 0.15 + 0.7 * stands.chances(np.rint(x * 100.0), np.rint(z * 100.0), _builder.settings["seed"], 8) < share
    free = np.array([one["free"] for one in _builder.kinds.values()])[kind] * found[:, 3]
    stays &= _builder.may_stand(land, x, z, free)
    return which[stays], land.at(land.height, x[stays], z[stays]), slope[stays]


class Plan:
    """What goes where in the open land, by the settings of the [builder]: the [woods], and in [found] the trees of all else. [listed] says what each thing is, for the map and for who looks."""

    def __init__(self, builder, world):
        self.builder, self.world, self.settings = builder, world, builder.settings
        self.keeps, self.seed = self.settings["keeps"], self.settings["seed"]
        self.woods, self.listed = [], []
        self.taken = np.zeros((0, 3))  # What is taken already by a wood or an orchard: x, z and how far round that.
        self.found = groves.Found(builder.kinds)

    def region_at(self, x, z):
        number = int(self.builder.meadows.at(np.array([x]), np.array([z]))[0])
        return self.builder.meadows.names[number - 1] if number else None

    def part_at(self, x, z):
        """The settings of the part at a place, or None."""
        found = self.region_at(x, z)
        return self.settings["regions"][found[0]]["parts"][found[1]] if found else None

    def room(self, x, z, reach):
        """How many metres are free between what reaches so far round a place and the woods and orchards that there are."""
        return float((np.hypot(self.taken[:, 0] - x, self.taken[:, 1] - z) - self.taken[:, 2]).min(initial=1e9)) - reach

    def take(self, x, z, reach):
        self.taken = np.concatenate([self.taken, [(x, z, reach)]])

    def note(self, what, recipe, x, z, **more):
        found = self.region_at(x, z)
        self.listed.append({"what": what, "kind": recipe, "region": found[0] if found else None, "part": found[1] if found else None, "x": round(x, 1), "z": round(z, 1), **more})

    def all(self):
        self.by_hand()
        self.round_towns()
        self.small_woods()
        self.orchards()
        self.loose_groups()
        self.beside_roads()
        self.beside_water()
        self.beside_fields()
        self.lone_trees()

    def sites(self, what, may_be, likes_of=lambda kind: {}):
        """Where [what] goes, those that come first by their chance first."""
        found = groves.sites(what, self.settings, self.builder.meadows.at, self.builder.meadows.names, self.builder.half, likes_of, may_be, self.builder.cause)
        return sorted(((*one, groves.chance_at(self.seed, what, one[0], one[1])) for one in found), key=lambda one: one[3].random())

    def away(self, x, z, forest, steepest, water=6.0, town=12.0):
        """Which places are so many metres from the closed wood of the forests, from the water and from the settlements, and not steeper than that."""
        builder = self.builder
        return (builder.seen(builder.wood, x, z) > forest) & (builder.seen(builder.free, x, z) > 0) & (builder.seen(builder.slope, x, z) < steepest) & (builder.seen(builder.dry, x, z) > water) & (builder.seen(builder.town, x, z) > town)

    def a_wood(self, recipe, x, z, size, chance, grows_in=()):
        self.woods.append((recipe, x, z, size, int(chance.integers(1 << 62)), grows_in))
        self.take(x, z, 1.2 * size)
        self.note("wood", recipe, x, z, size=round(size, 1))

    def by_hand(self):
        for one in self.settings["by_hand"]:
            x, z = one["at"]
            chance = groves.chance_at(self.seed, "by_hand", x, z)
            if "wood" in one:
                self.a_wood(one["wood"], x, z, one["size"], chance, tuple(one.get("in", ())))
            else:
                groves.group(self.found, self.settings["groups"][one["group"]], x, z, chance, 9.0)
                self.note("group", one["group"], x, z)

    def round_towns(self):
        how = self.settings["towns"]["orchards"]
        for town in self.builder.layout.get("settlements", []):
            own = self.settings["towns"]["but"].get(town["id"])
            if town.get("underground") or "at" not in town or (own is None and (town.get("kind") not in how["round"] or not set(town.get("people", [])) & set(how["of"]))):
                continue
            chance = groves.chance_at(self.seed, "town", *town["at"])
            wanted = [recipe for recipe, count in own.items() for _ in range(count)] if own is not None else [groves.pick(how["kinds"], chance.random()) for _ in range(int(chance.integers(how["each"][0], how["each"][1] + 1)))]
            x0, z0, x1, z1 = settlements.bounds(town)
            for recipe in wanted:
                for _ in range(TOWN_TRIES):
                    way, out = 2.0 * np.pi * chance.random(), chance.uniform(20.0, how["within"])
                    reach = max(x1 - x0, z1 - z0) / 2 + out
                    if self.an_orchard(recipe, (x0 + x1) / 2 + reach * np.cos(way), (z0 + z1) / 2 + reach * np.sin(way), chance):
                        break

    def an_orchard(self, name, x, z, chance):
        """Adds an orchard there, if there is room for one and the land is level and dry."""
        recipe = self.settings["orchards"][name]
        wide, long = (chance.uniform(*recipe[key]) for key in ("wide", "long"))
        turn = groves.way_of_fields(self.seed, x, z) + (np.pi / 2 if chance.random() < 0.5 else 0.0)
        reach = np.hypot(wide, long) / 2
        u, v = (some.ravel() for some in np.meshgrid(np.linspace(-long / 2, long / 2, 5), np.linspace(-wide / 2, wide / 2, 5)))
        px, pz = x + u * np.cos(turn) - v * np.sin(turn), z + u * np.sin(turn) + v * np.cos(turn)
        good = self.away(px, pz, self.keeps["forest"], self.keeps["level"], 4.0, 6.0) & (self.builder.roads.beside(px, pz, 8.0) > 7.0)
        if not good.all() or self.room(x, z, reach) < 12.0:
            return False
        groves.orchard(self.found, recipe, x, z, wide, long, turn, chance, 7.0)
        self.take(x, z, reach)
        self.note("orchard", name, x, z, size=round(reach, 1), turn=round(float(np.degrees(turn)) % 180.0, 1))
        return True

    def small_woods(self):
        near, recipes = self.settings["near_forests"], self.settings["woods"]
        largest = max(wood["size"][1] for wood in recipes.values())
        for x, z, recipe, chance in self.sites("woods", lambda x, z: self.away(x, z, 0.8 * largest, self.keeps["steepest"]), lambda kind: recipes[kind]["likes"]):
            by_forest, which, much = chance.random(3)
            forest = self.builder.forests[int(self.builder.seen(self.builder.forest, [x], [z])[0])] if len(self.builder.forests) else None
            if forest in near["woods"] and by_forest < near["share"] * (1.0 - self.builder.seen(self.builder.wood, [x], [z])[0] / near["within"]):
                recipe = groves.pick(near["woods"][forest], which)
            least, most = recipes[recipe]["size"]
            # More small ones than large ones.
            size = least + (most - least) * much ** 1.5
            if self.builder.seen(self.builder.wood, [x], [z])[0] > size + self.keeps["forest"] and self.room(x, z, 1.2 * size) > self.keeps["woods"]:
                self.a_wood(recipe, x, z, size, chance)

    def orchards(self):
        for x, z, recipe, chance in self.sites("orchards", lambda x, z: self.away(x, z, self.keeps["forest"], self.keeps["level"])):
            self.an_orchard(recipe, x, z, chance)

    def loose_groups(self):
        recipes = self.settings["groups"]

        def one(recipe, x, z, chance):
            if self.room(x, z, 10.0) > 15.0:
                groves.group(self.found, recipes[recipe], x, z, chance, 5.0)
                self.note("group", recipe, x, z)

        # Where roads meet, and at the bridges.
        met = {}
        for road, line in roads.read(os.path.join(self.world, "ground")):
            for end in (line[0], line[-1]):
                met.setdefault((round(end[roads.X] / SAME_FORK), round(end[roads.Z] / SAME_FORK)), []).append(end)
        for what, share, away, places in (("crossroads", self.keeps["crossroads"], 7.0, [ends[0][[roads.X, roads.Z]] for ends in met.values() if len(ends) > 2]),
                                          ("bridges", self.keeps["bridges"], 11.0, [crossing["at"] for road, _ in roads.read(os.path.join(self.world, "ground")) for crossing in road.get("crossings", [])])):
            for x, z in places:
                part, chance = self.part_at(x, z), groves.chance_at(self.seed, what, x, z)
                stays, which, way = chance.random(3)
                if part and part["groups"]["kinds"] and stays < share:
                    one(groves.pick(part["groups"]["kinds"], which), x + away * np.cos(2.0 * np.pi * way), z + away * np.sin(2.0 * np.pi * way), chance)
        for x, z, recipe, chance in self.sites("groups", lambda x, z: self.away(x, z, self.keeps["forest"], self.keeps["steepest"]), lambda kind: recipes[kind]["likes"]):
            one(recipe, x, z, chance)

    def runs(self, what, line, first, sides=(1, -1)):
        """Goes along a [line], x, z and how wide it is, run by run, and lets the part there say what stands along each. A line has its runs from where it begins, whatever its number."""
        length = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(line[:, 0]), np.diff(line[:, 1])))])
        chance = groves.chance_at(self.seed, what, *line[0, :2])
        at = 0.0
        while at < length[-1] - 20.0:
            stays, which, both, side, long, gap, own = chance.random(7)
            middle = np.searchsorted(length, min(at + 60.0, length[-1] - 1.0))
            x, z = line[middle, :2]
            part = self.part_at(x, z)
            some = part[what] if part else None
            if not some or not some["kinds"]:
                at += 90.0
                continue
            name = groves.pick(some["kinds"], which)
            recipe = self.settings["rows"][name]
            end = min(at + recipe["run"][0] + (recipe["run"][1] - recipe["run"][0]) * long, length[-1])
            share = some["share"]
            if what == "roads":
                near = self.settings["towns"]["rows"]
                share *= 1.0 + (near["times"] - 1.0) * float(np.clip(1.0 - self.builder.seen(self.builder.town, [x], [z])[0] / near["within"], 0.0, 1.0))
            if stays < share:
                piece = line[(length >= at) & (length <= end)]
                if len(piece) > 2:
                    chosen = sides if both < recipe["both"] else [sides[int(side < 0.5)]]
                    for one in chosen:
                        groves.along(self.found, recipe, piece, one, np.random.default_rng([self.seed, int(own * (1 << 40)), one + 1]), first)
                    middle = piece[len(piece) // 2]
                    self.note(what, name, middle[0], middle[1], long=round(end - at), sides=len(chosen))
            at = end + 50.0 * gap

    def beside_roads(self):
        for road, line in roads.read(os.path.join(self.world, "ground")):
            if road["surface"] in self.settings["towns"]["rows"]["along"]:
                self.runs("roads", line[:, [roads.X, roads.Z, roads.WIDTH]], 6.0)

    def beside_water(self):
        with open(os.path.join(self.world, "ground", "water.json"), encoding="utf-8") as f:
            water = json.load(f)
        x, z, bank = (water["river_columns"].index(name) for name in ("x", "z", "bank"))
        lines = [np.array(river["points"], np.float64)[:, [x, z, bank]] * (1, 1, 2) for river in water["rivers"]]
        lines += [line[:, [streams.X, streams.Z, streams.WIDTH]] for _, _, line in ribbons.read(os.path.join(self.world, "ground"), water)]
        for line in lines:
            if len(line) > 2:
                self.runs("water", line, 3.0)

    def beside_fields(self):
        for x, z, name, chance in self.sites("fields", lambda x, z: self.away(x, z, self.keeps["forest"], self.keeps["level"])):
            recipe = self.settings["rows"][name]
            long, across, bent, corner = chance.random(4)
            long = recipe["run"][0] + (recipe["run"][1] - recipe["run"][0]) * long
            turn = groves.way_of_fields(self.seed, x, z) + (np.pi / 2 if across < 0.5 else 0.0)
            at = np.linspace(-long / 2, long / 2, 24)
            off = 0.06 * (bent - 0.5) * long * (2.0 * at / long) ** 2
            px, pz = x + at * np.cos(turn) - off * np.sin(turn), z + at * np.sin(turn) + off * np.cos(turn)
            lines = [np.column_stack([px, pz, np.zeros(len(at))])]
            if corner < 0.35:
                # Round the corner of the field.
                more = np.linspace(4.0, 0.5 * long, 12)
                lines.append(np.column_stack([px[-1] - more * np.sin(turn), pz[-1] + more * np.cos(turn), np.zeros(len(more))]))
            for line in lines:
                groves.along(self.found, {**recipe, "off": [0.0, 0.0]}, line, 1, chance, 4.0)
            self.note("fields", name, x, z, long=round(long), turn=round(float(np.degrees(turn)) % 180.0, 1))

    def lone_trees(self):
        for x, z, kind, chance in self.sites("lone", lambda x, z: self.away(x, z, 0.6 * self.keeps["forest"], self.keeps["steepest"]), lambda kind: {"ridge": 0.4}):
            self.found.add(x, z, kind, 1.3, 1.0 + chance.random(), chance.random(), 1.05)

    def outside_woods(self, found):
        """Which of the trees [found] do not stand in a wood; what is planted in an orchard is in one of its own."""
        if not self.woods or not len(found):
            return np.ones(len(found), bool)
        middles = np.array([(x, z, size) for _, x, z, size, *_ in self.woods])
        away, which = cKDTree(middles[:, :2]).query(found[:, :2])
        return away > 0.85 * middles[which, 2]


def windharps(builder, kinds):
    """The trees across the wind on the ways up (#457): the numbers of their kinds, their build_trees.NUMBERS, and the ones with a name as trees.json has them. Those that are not in this world are left out."""
    names, found, named = list(kinds), [], []
    for way, some in builder.settings["across_wind"].items():
        for tree in some["trees"]:
            (x, z), size, kind = tree["at"], tree["size"], names.index(tree["kind"])
            side = build_meadows.PIECE * builder.tiles.pixel
            land = build_meadows.Land(builder.tiles, (np.floor(x / side) * side, np.floor(z / side) * side))
            if max(abs(x), abs(z)) >= builder.half or land.at(land.height, np.array([x]), np.array([z]))[0] <= -999.0:
                continue
            at = np.array([float(x)]), np.array([float(z)])
            slope = float(land.at(land.slope, *at)[0])
            # Its boughs too stay off the way.
            if slope > WINDHARPS_STEEPEST or not builder.may_stand(land, *at, np.array([kinds[tree["kind"]]["crown"] * size]))[0]:
                raise stands.SettingsError(f"groves.json: no windharp can stand at ({x:g}, {z:g}) by {way}: it is {slope:.0f} degrees steep there, or a road, water or a settlement is in the way")
            # Its chance is none, so that it is seen from however far away.
            found.append((kind, x, float(land.at(land.height, *at)[0]), z, groves.across(some["wind"]), size, size, np.tan(np.radians(slope)), 0.0, 0.0))
            if tree["id"]:
                named.append({"forest": way, "id": tree["id"], "name": tree["name"], "why": tree["why"], "kind": tree["kind"], "x": x, "z": z, "from": tree["from"]})
    found = np.array(found, np.float64).reshape(-1, 1 + build_trees.NUMBERS)
    return found[:, 0].astype(int), found[:, 1:], named


def _clear_of(places, reach, others, their_reach):
    """Which of [places] are farther from all the [others] than what both reach, looking at the few wide ones apart."""
    good = np.ones(len(places), bool)
    for some in (their_reach <= 2.5, their_reach > 2.5):
        if some.any() and len(places):
            away, which = (values.reshape(len(places), -1) for values in cKDTree(others[some]).query(places, k=min(NEAR, int(some.sum()))))
            good &= (away > their_reach[some][which] + reach[:, None]).all(axis=1)
    return good


def read_forests(folder):
    """What build_trees.py left in [folder] of the forests: (its facts, the number of the kind of each tree, their build_trees.NUMBERS, the number of the forest of each; the same three of
    what lies there)."""
    with open(os.path.join(folder, "trees.json"), encoding="utf-8") as f:
        facts = json.load(f)

    def read(name, squares, count, numbers):
        with open(os.path.join(folder, name), "rb") as f:
            bytes = f.read()
        if len(bytes) != 4 * (squares * 6 + count * numbers):
            raise ValueError(f"{name} is not whole")
        table = np.frombuffer(bytes, "<i4", squares * 6).reshape(-1, 6)
        return np.repeat(table[:, 2], table[:, 5]).astype(np.int64), np.frombuffer(bytes, "<f4", offset=4 * squares * 6).reshape(-1, numbers).astype(np.float64), np.repeat(table[:, 3], table[:, 5]).astype(np.int64)

    return facts, read("trees.raw", facts["squares"], facts["count"], build_trees.NUMBERS), read("fallen.bin", facts["fallen"]["squares"], facts["fallen"]["count"], fallen.NUMBERS)


def picture(path, builder, found, world):
    """The map of the parts, with all trees outside the forests as dark dots."""
    meadows.picture(path, builder.meadows, builder.shares, builder.height, builder.painter, world, {"settlements": []})
    image = Image.open(path).convert("RGB")
    draw = ImageDraw.Draw(image)
    for x, z in zip(*((found[:, i] + builder.half) / meadows.WIDE for i in (0, 2))):
        draw.point((x, z), fill=(20, 40, 16))
    image.save(path, quality=92)


def build(world, layout, caves, forests, what, which_meadows, what_fell, jobs, godot, only=None, only_parts=False, bridges=root_bridges.SETTINGS, towns=town_files.SETTINGS):
    global _builder
    start = time.perf_counter()

    def say(text):
        print(f"{time.perf_counter() - start:6.0f} s  {text}", flush=True)

    folder = os.path.join(world, "trees")
    raw = os.path.join(folder, "raw")
    some, before = some_tiles.of(only, world, "groves/groves.json", "trees of the open land", PROG)
    if not os.path.exists(os.path.join(raw, "trees.json")):
        print(f"{PROG}: there are no forests in {raw}: run build_trees.py first", file=sys.stderr)
        return 2
    facts, (kind, numbers, forest), (lying_kind, lying, lying_in) = read_forests(raw)
    of_meadows, lies = meadows.read_settings(which_meadows), fallen.read_settings(what_fell)
    with open(forests, encoding="utf-8") as f:
        of_forests = json.load(f)
    kinds = {name: {**stands.KIND, **about} for name, about in of_forests["kinds"].items()}
    if some is not None and set(facts["kinds"]) <= set(kinds):
        # A kind that is tried in a tile: those of before have another number now.
        kind = np.array([list(kinds).index(name) for name in facts["kinds"]], np.int64)[kind]
        facts = {**facts, "kinds": list(kinds), "families": [about["family"] or name.split("_")[0] for name, about in kinds.items()]}
    if list(kinds) != facts["kinds"]:
        raise stands.SettingsError("forests.json has other kinds than those that build_trees.py placed: run it again first")
    names = [one["id"] for one in facts["forests"]]
    were = _built(folder, names, kinds, some) if some is not None else None
    settings = groves.read_settings(kinds, of_forests["forests"], of_meadows["regions"], lies["sets"], what)
    unknown = set(settings["grounds"]) - set(paint.GROUNDS)
    if unknown:
        raise stands.SettingsError(f"groves.json: there is no ground {', '.join(sorted(unknown))}")
    _builder = builder = Builder(world, layout, caves, settings, kinds, lies, of_forests["forests"])
    if facts["ground"] != builder.ground["input"]:
        raise stands.SettingsError("the trees are those of another ground: run build_trees.py again first")
    builder.lay_out(world, of_meadows)
    for region, shares in builder.shares.items():
        say(f"{region}: " + ", ".join(f"{100 * share:.0f} % {part}" for part, share in shares.items()))
    builder.near_trees(kind, numbers, forest, names, (lying_kind, lying))
    out = os.path.join(world, "groves")
    os.makedirs(out, exist_ok=True)
    if only_parts:
        picture(os.path.join(out, "groves.jpg"), builder, np.zeros((0, 3)), world)
        return 0
    side = build_meadows.PIECE * builder.tiles.pixel
    plan = Plan(builder, world)
    plan.all()
    say(f"{len(plan.woods)} places for woods, and {len(plan.found.rows)} for other trees")
    # Of all that is planned only what is in or right round the tiles has to grow; the others keep what they have.
    grows = [some is None or bool(some.have(x, z, ROUND + 2.0 * size)) for _, x, z, size, *_ in plan.woods]

    crown, free = (np.array([about[key] for about in kinds.values()], np.float64) for key in ("crown", "free"))
    with multiprocessing.get_context("fork").Pool(jobs) as pool:
        chosen = [wood for wood, good in zip(plan.woods, grows) if good]
        woods = pool.map(_wood, chosen, chunksize=2)
        # The trees of its first layer are its old ones.
        old = [int(np.isin(np.array(list(kinds))[trees], list(settings["woods"][recipe]["layers"][0]["kinds"])).sum()) for (recipe, *_), (trees, *_) in zip(chosen, woods)]
        whole = [count >= SMALLEST_WOOD for count in old]
        found = plan.found.all()
        found = found[plan.outside_woods(found)]
        if some is not None:
            found = found[some.have(found[:, 0], found[:, 1], ROUND)]
        squares = np.floor(found[:, :2] / side).astype(int)
        pieces = []
        for square in np.unique(squares, axis=0):
            which = np.flatnonzero((squares == square).all(axis=1))
            pieces.append((tuple(square * side), which, found[which]))
        stay = pool.map(_stand, pieces, chunksize=2)
    of_grown, listed = iter(zip(old, whole)), []
    # The woods are in the list in the same order.
    does_grow = iter(grows)
    for one in plan.listed:
        if one["what"] == "wood" and next(does_grow):
            count, good = next(of_grown)
            if not good:
                continue
            one["trees"] = count
        listed.append(one)
    plan.listed = listed
    woods = [wood for wood, good in zip(woods, whole) if good]

    # Nothing stands in the crown of a tree of a forest or of a wood, and of the others only one of those that would be too near each other.
    order = np.concatenate([np.zeros(0, int), *(which for which, *_ in stay)])
    height, slope = (np.concatenate([np.zeros(0), *(one[i] for one in stay)]) for i in (1, 2))
    found = found[order]
    harps, harp_numbers, named_harps = windharps(builder, kinds)
    in_the_open = harp_numbers[:, [0, 2]].tolist()
    kept = [(kind, numbers), (harps, harp_numbers)] + [(trees, their_numbers) for trees, their_numbers, *_ in woods]
    places = np.concatenate([their_numbers[:, [0, 2]] for _, their_numbers in kept] + [builder.standing[:, :2]])
    reaches = np.concatenate([np.maximum(AROUND_TREE * crown[trees], free[trees]) * their_numbers[:, 4] for trees, their_numbers in kept] + [builder.standing[:, 2]])
    mine = found[:, groves.Found.KIND].astype(int)
    good = _clear_of(found[:, :2], np.maximum(AROUND_TREE * crown[mine], free[mine]) * found[:, groves.Found.SIZE], places, reaches)
    found, height, slope, mine = found[good], height[good], slope[good], mine[good]
    trees = stands.Trees(found[:, 0], found[:, 1], mine, found[:, groves.Found.SIZE])
    good = stands._apart(trees, found[:, groves.Found.APART] * crown[mine] * trees.size, free[mine] * trees.size, found[:, groves.Found.FIRST])
    found, height, slope, mine, trees = found[good], height[good], slope[good], mine[good], trees.only(good)
    # What a town keeps free is for what comes there later. Last of all, so that no tree elsewhere takes the room of one that goes.
    for town, place, around in town_plan.kept_free(towns):
        good = ~town_plan.filled(around, trees.x, trees.z)
        if not good.all():
            say(f"{town} keeps {place} free: {(~good).sum()} trees go")
            found, height, slope, mine, trees = found[good], height[good], slope[good], mine[good], trees.only(good)
    columns, rows = np.rint(trees.x * 100.0), np.rint(trees.z * 100.0)
    turn, high, luck = (stands.chances(columns, rows, settings["seed"], which) for which in range(40, 43))
    more = np.column_stack([columns / 100.0, height, rows / 100.0, 2.0 * np.pi * turn, trees.size, trees.size * (1.0 + stands.HIGHER * (2.0 * high - 1.0)), np.tan(np.radians(slope)), luck * settings["seen_afar"]["others"], np.zeros(len(trees))])

    if some is not None:
        # From here on what stands in the tiles is new, and in the others is what stands there.
        here = some.have(more[:, 0], more[:, 2])
        more, mine, trees = more[here], mine[here], trees.only(here)
        woods = [(*_of_tiles(some, *wood[:2]), *_of_tiles(some, *wood[2:])) for wood in woods]
        harps, harp_numbers = _of_tiles(some, harps, harp_numbers)
        kept = [(kind, numbers), (harps, harp_numbers), *((trees, their_numbers) for trees, their_numbers, *_ in woods), _standing_elsewhere(were, before, len(names))]
    more, mine, named = _magical(builder, plan, kinds, crown, free, kept, trees, more, mine, some)
    if settings["lamps"]:
        more, mine, left_out = _lamps(builder, plan, kinds, crown, free, kept, more, mine, (lying_kind, lying), some)
        say(f"{sum(one['what'] == 'lamp' for one in plan.listed)} lamp trees; {len(left_out)} found no room" + (": " + ", ".join(f"{why} at {x:.0f}, {z:.0f}" for why, x, z in left_out) if left_out else ""))

    # All of them have the colours of their region.
    regions = list(settings["regions"])
    of_part = np.array([0] + [regions.index(region) for region, _ in builder.meadows.names])
    all_kinds = np.concatenate([np.zeros(0, int), *(trees for trees, *_ in woods), mine, harps])
    all_numbers = np.concatenate([np.zeros((0, build_trees.NUMBERS)), *(trees for _, trees, *_ in woods), more, harp_numbers])
    all_lying = np.concatenate([np.zeros(0, int), *(pieces for *_, pieces, _ in woods)]), np.concatenate([np.zeros((0, fallen.NUMBERS)), *(pieces for *_, pieces in woods)])

    def region_of(numbers):
        return len(names) + of_part[builder.meadows.at(numbers[:, 0], numbers[:, 2])]

    if some is not None:
        plan.listed = some_tiles.listed_in(some, plan.listed, before["places"], lambda one: (one["x"], one["z"]), lambda one: (one["what"], one["kind"], one["x"], one["z"]))
        in_the_open = some_tiles.listed_in(some, in_the_open, were[0]["in_the_open"], lambda at: at, tuple)
        named_harps = some_tiles.listed_in(some, named_harps + named, [one for one in were[0]["named"] if one["forest"] not in names], lambda one: (one["x"], one["z"]))
        named = []
        here = some.have(numbers[:, 0], numbers[:, 2])
        kind, numbers, forest = kind[here], numbers[here], forest[here]
        here = some.have(lying[:, 0], lying[:, 2])
        lying_kind, lying, lying_in = lying_kind[here], lying[here], lying_in[here]

    held = root_bridges.Bridges(root_bridges.read(bridges), builder, kinds)
    if held.all:
        known = facts["named"] + named_harps + named
        lost = held.in_the_way(*np.array([(one["x"], one["z"]) for one in known], np.float64).reshape(-1, 2).T, 0.0, NAMED_FREE)
        if lost.any():
            raise finished.NotFinished(f"{', '.join(one['id'] for one, is_lost in zip(known, lost) if is_lost)} stands in the way of a bridge of roots: put the bridge elsewhere in root_bridges.json")
        kind, numbers, forest = _without(held, "trees", kind, numbers, forest, crown[kind] * numbers[:, 4], free[kind] * numbers[:, 4], kinds, say)
        all_kinds, all_numbers, _ = _without(held, "trees", all_kinds, all_numbers, all_kinds, crown[all_kinds] * all_numbers[:, 4], free[all_kinds] * all_numbers[:, 4], kinds, say)
        lying_kind, lying, lying_in = _without(held, "lying", lying_kind, lying, lying_in, np.zeros(len(lying)), _wide(lying_kind, lying, builder.fallen["kinds"]), builder.fallen["kinds"], say)
        all_lying = _without(held, "lying", *all_lying, all_lying[0], np.zeros(len(all_lying[0])), _wide(*all_lying, builder.fallen["kinds"]), builder.fallen["kinds"], say)[:2]
        of_forest, here = held.forests(names), np.ones(len(held.kind), bool) if some is None else some.have(held.numbers[:, 0], held.numbers[:, 2])
        for bridge, (x, _, z, *_), is_here in zip(held.of, held.numbers, here):
            if is_here:
                plan.note("bridge", bridge["id"], x, z)
        for one in plan.listed:
            if one["what"] == "bridge":
                one.update({key: round(one[key], 2) for key in ("x", "z")})
        inside, outside = here & (of_forest >= 0), here & (of_forest < 0)
        kind, numbers, forest = np.concatenate([kind, held.kind[inside]]), np.concatenate([numbers, held.numbers[inside]]), np.concatenate([forest, of_forest[inside]])
        all_kinds, all_numbers = np.concatenate([all_kinds, held.kind[outside]]), np.concatenate([all_numbers, held.numbers[outside]])

    counts = np.bincount(all_kinds, minlength=len(kinds))
    say(f"{len(woods)} woods of {int(np.median([one['trees'] for one in plan.listed if one['what'] == 'wood'] or [0]))} trees, and more under them; " +
        ", ".join(f"{sum(one['what'] == what for one in plan.listed)} {name}" for what, name in (("orchard", "orchards"), ("group", "groups"), ("roads", "rows along roads"), ("water", "along water"), ("fields", "along fields"), ("magical", "magical trees"), ("lamp", "lamp trees"))))
    say(f"{len(all_kinds)} trees and bushes: " + ", ".join(f"{count} {name}" for name, count in zip(kinds, counts) if count))
    squares = some_tiles.Squares(*some_tiles.in_order(np.concatenate([kind, all_kinds]), np.concatenate([numbers, all_numbers]), np.concatenate([forest, region_of(all_numbers)]), build_trees.CELL))
    lies = some_tiles.Squares(*some_tiles.in_order(np.concatenate([lying_kind, all_lying[0]]), np.concatenate([lying, all_lying[1]]), np.concatenate([lying_in, region_of(all_lying[1])]), build_trees.CELL))
    facts = {**facts, "forests": facts["forests"] + [{"id": region, "palette": settings["regions"][region]["palette"]} for region in regions], "named": facts["named"] + named_harps + named,
             "in_the_open": in_the_open}
    trees = finished.finish(folder, facts, squares, lies, godot, some)
    if some is not None:
        all_numbers = trees.numbers[trees.forests() >= len(names)]
    with open(os.path.join(out, "groves.json"), "w", encoding="utf-8") as f:
        json.dump({"ground": facts["ground"], "count": len(all_numbers), "places": plan.listed}, f, indent=1)
        f.write("\n")
    picture(os.path.join(out, "groves.jpg"), builder, all_numbers, world)
    say(f"written to {folder}, " + (f"those of {some} anew" if some else f"with the {len(kind)} trees of the forests"))
    return 0


def _built(folder, names, kinds, some):
    """(What trees.json says of what is built in [folder], a some_tiles.Squares of its trees in other tiles than [some], with the numbers that the [kinds] have now), when those of the open land are among them,
    beside those of the forests [names]."""
    facts = some_tiles.read_json(os.path.join(folder, "trees.json"))
    if facts is None or "crowns" not in facts or len(facts["forests"]) == len(names):
        raise stands.SettingsError(f"the trees of the open land are not built since those of the forests were, all of them: run {PROG} once without --only")
    trees = some_tiles.Squares.read(os.path.join(folder, "trees.bin"), facts["squares"], finished.NUMBERS)
    return facts, trees.only(~trees.lie_in(some, build_trees.CELL)).with_kinds(facts["kinds"], list(kinds), "trees", PROG)


def _wide(kind, numbers, kinds):
    """How far each of the things that lie there reaches from its middle, at the most."""
    if not len(kind):
        return np.zeros(0)
    starts, ends, wide, _ = fallen.lines(kind, numbers, kinds)
    middle = numbers[:, [0, 2]]
    return np.maximum(*(np.hypot(*(end - middle).T) for end in (starts, ends))) + wide


def _without(held, what, kind, numbers, forest, crown, free, kinds, say):
    """The [kind], the [numbers] and the [forest] of those that are not in the way of the bridges that are [held], and says which are."""
    gone = held.in_the_way(numbers[:, 0], numbers[:, 2], crown, free)
    if gone.any():
        names = list(kinds)
        say(f"{int(gone.sum())} {what} make way for the bridges of roots: " + ", ".join(f"{names[one]} at {x:.0f}, {z:.0f}" for one, x, z in zip(kind[gone], numbers[gone, 0], numbers[gone, 2])))
    return kind[~gone], numbers[~gone], forest[~gone]


def _of_tiles(some, kind, numbers):
    here = some.have(numbers[:, 0], numbers[:, 2])
    return kind[here], numbers[here]


def _standing_elsewhere(were, before, forests):
    """What stands in the other tiles of what this tool put there, but for the magical trees, the lamp trees and those of the bridges, which come last: (kinds, numbers)."""
    trees = were[1].only(were[1].table[:, 3] >= forests)
    numbers = trees.numbers.astype(np.float64)
    numbers[:, [0, 2]] = np.round(numbers[:, [0, 2]], 2)
    magical = np.array([(one["x"], one["z"]) for one in before["places"] if one["what"] in ("magical", "lamp", "bridge")]).reshape(-1, 2)
    others = cKDTree(magical).query(numbers[:, [0, 2]])[0] > 0.1 if len(magical) and len(numbers) else np.ones(len(numbers), bool)
    return trees.kinds()[others], numbers[others]


def _magical(builder, plan, kinds, crown, free, kept, trees, numbers, mine, some):
    """The [numbers] of the trees outside the woods and their kinds, [mine], with the magical ones after them; and those with a name, as rarities.make() has them. [kept] are those of the forests and the
    woods, and [trees] the others; [plan] gets a line for each."""
    ways = [line[:, [roads.X, roads.Z]] for road, line in roads.read(os.path.join(plan.world, "ground")) if road["surface"] in plan.settings["towns"]["rows"]["along"]]
    if not plan.settings["magical"] or not ways:
        return numbers, mine, []
    places = np.concatenate([their_numbers[:, [0, 2]] for _, their_numbers in kept] + [trees.places()])
    which, sizes = np.concatenate([their_kinds for their_kinds, _ in kept] + [mine]), np.concatenate([their_numbers[:, 4] for _, their_numbers in kept] + [trees.size])
    found, named = lone_wonders.Lone(builder, np.concatenate(ways), places, crown[which] * sizes, free[which] * sizes).all()
    names = list(kinds)
    for kind, x, _, z, *_ in found:
        plan.note("magical", names[int(kind)], x, z)
    if some is not None:
        found = found[some.have(found[:, 1], found[:, 3])]
    kind, x, height, z, slope, size, turn = found.T
    # One is never left out, however far off.
    more = np.column_stack([x, height, z, turn, size, size, np.tan(np.radians(slope)), np.full(len(found), SURELY), np.zeros(len(found))])
    return np.concatenate([numbers, more]), np.concatenate([mine, kind.astype(int)]), named


def _lamps(builder, plan, kinds, crown, free, kept, numbers, mine, lying, some):
    """As _magical(), with the lamp trees after them, between all that stands and what is [lying] in the forests: and how many found no room."""
    # Of those that are thin where one walks below them it is the trunk that is in the way.
    which = np.concatenate([their_kinds for their_kinds, _ in kept] + [mine])
    standing = np.concatenate([their_numbers[:, :5] for _, their_numbers in kept] + [numbers[:, :5]])
    ways = roads.read(os.path.join(plan.world, "ground"))
    along = cKDTree(np.concatenate([line[:, :2] for road, line in ways if road["importance"] in plan.settings["lamps"]["along"]] or [np.full((1, 2), 1e9)]))
    near = along.query(lying[1][:, [0, 2]])[0] < 20.0 if len(lying[1]) else np.zeros(0, bool)
    starts, ends, wide, _ = fallen.lines(lying[0][near], lying[1][near], builder.fallen["kinds"])
    pieces = [(np.linspace(start, end, int(np.hypot(*(end - start))) + 2), much) for start, end, much in zip(starts, ends, wide)]
    logs = np.concatenate([np.zeros((0, 2))] + [points for points, _ in pieces])
    logs_wide = np.concatenate([np.zeros(0)] + [np.full(len(points), much) for points, much in pieces])
    lamps = lamp_trees.Lamps(builder, ways, np.concatenate([standing[:, [0, 2]], logs]), np.concatenate([crown[which] * standing[:, 4], np.zeros(len(logs))]), np.concatenate([free[which] * standing[:, 4], logs_wide]))
    found, why = lamps.all()
    for (_, x, _, z, *_), at in zip(found, why):
        plan.note("lamp", at, x, z)
    if some is not None:
        found = found[some.have(found[:, 1], found[:, 3])]
    kind, x, height, z, slope, size, turn = found.T
    more = np.column_stack([x, height, z, turn, size, size, np.tan(np.radians(slope)), np.full(len(found), SURELY), np.zeros(len(found))])
    return np.concatenate([numbers, more]), np.concatenate([mine, kind.astype(int)]), lamps.left_out


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Places the trees outside the forests, beside those that build_trees.py placed.")
    parser.add_argument("--world", default=os.path.join(build_trees.REPO, "world_build"), help="where the ground and the forests are built")
    parser.add_argument("--layout", default=os.path.join(build_trees.WORLD_DATA, "layout.json"), help="the layout, with its settlements")
    parser.add_argument("--caves", default=os.path.join(build_trees.WORLD_DATA, "caves.json"))
    parser.add_argument("--forests", default=stands.SETTINGS, help="the kinds of trees")
    parser.add_argument("--groves", default=groves.SETTINGS, help="what stands where")
    parser.add_argument("--meadows", default=meadows.SETTINGS, help="which regions there are, and where")
    parser.add_argument("--fallen", default=fallen.SETTINGS, help="the dead wood and the boulders that there are")
    parser.add_argument("--bridges", default=root_bridges.SETTINGS, help="the bridges of living roots, with their trees")
    parser.add_argument("--towns", default=town_files.SETTINGS, help="the folder with the file of each town: on the land that one keeps free no tree stands")
    parser.add_argument("--jobs", type=int, default=min(8, os.cpu_count()), help="how many at once (default 8)")
    some_tiles.add_to(parser)
    parser.add_argument("--only-parts", action="store_true", help="only lay out the parts and draw them; the trees stay as they are")
    parser.add_argument("--godot", default="godot", help="the Godot to run (default: the one on PATH)")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    if shutil.which(args.godot) is None:
        print(f"{PROG}: `{args.godot}` is not on PATH", file=sys.stderr)
        return 2
    try:
        return build(os.path.abspath(args.world), args.layout, args.caves, args.forests, args.groves, args.meadows, args.fallen, args.jobs, args.godot, args.only, args.only_parts, args.bridges, args.towns)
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

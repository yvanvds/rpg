#!/usr/bin/env python3
"""Places the trees of the forests on the built ground (#408; docs/design/world-building.md, "The trees").

    tools/worldgen/build_ground.py       # first: the detailed ground, with its water and roads
    tools/worldgen/build_trees.py        # then this: world_build/trees/ and world_build/parts/
    tools/worldgen/build_groves.py       # and then this: the trees of the open land, beside these
    tools/worldgen/build_regions.py      # and then this, when the parts are new: it paints by them
    tools/worldgen/build_trees.py --world DIR --jobs 4 --forests FILE --fallen FILE
    tools/worldgen/build_trees.py --only-parts   # the parts, the glades and the map of them, without trees

data/world/forests.json says which forests have trees, of which kinds, how many and where. First forest_parts.py lays out the parts of
each forest (#424) and the glades in them (#423; glades.py), with a map to look at, world_build/parts/<forest>.jpg; stands.py then places the trees, by those and by the
ground that paint.py paints there and by the causes that decide on it (causes.py). None stands in or right by water, on
a road, in a settlement, at the mouth of a cave or on a steep wall. Between them fallen.py lays the dead wood and the boulders of data/world/fallen.json (#400), hollows.py makes some of the old trees hollow (#426), and rarities.py puts the rare trees among them (#410). Then the forest grows once more with gradual borders
(borders.py), and regrown.py puts that wood in the first near those (#440). In the wood that is so made magical.py puts the trees that aren't of this earth (#455). At last some get another shape of their kind (#439), and high up on the mountains they stay low (#472). Round the small lakes of data/world/small_lakes.json the wood
opens, and lake_shores.py plants what likes the water there (#443). Godot, without a display or a GPU, then works out
how deep each has to stand and the colour of its leaves and its bark (finish_trees.gd), and writes them in world_build/trees/:

- trees.bin: where which trees stand, square by square, and the numbers of each;
- fallen.bin: in the same way the dead wood and the boulders, by fallen.py;
- canopy.bin: where their crowns cover the sky;
- parts.bin: which part of a forest lies where, a byte for each place of its map;
- glades.bin: in the same way which kind of glade lies where, by numbers that go on after those of the parts, and where the land is open at the edge of a forest (borders.OPEN);
- trees.json: what is in those files, the lists of the hollow trees and of those with a name, and which ground it was made for. It is written last;
- raw/: the trees as they were before Godot had them, for build_groves.py, which adds those of the open land (#414).

The same input gives the same trees. It needs the environment of build_ground.py, and Godot with the project imported.

Exit codes: 0 done, 1 Godot could not finish them, 2 bad usage or settings, no built ground there, or the environment or Godot
is missing.
"""

import argparse
import copy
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

import borders  # noqa: E402
import causes  # noqa: E402
import clearings  # noqa: E402
import climbs  # noqa: E402
import fallen  # noqa: E402
import forest_parts  # noqa: E402
import forsaken  # noqa: E402
import glades  # noqa: E402
import grids  # noqa: E402
import hollows  # noqa: E402
import lake_shores  # noqa: E402
import magical  # noqa: E402
import paint  # noqa: E402
import rarities  # noqa: E402
import regrown  # noqa: E402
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
NUMBERS = 9  # of each tree in the raw file: x, height, z, how it is turned, how wide and how high it is, how steep it is there, a chance, and the part of the forest whose colours it has
SEAM = 24.0  # metres past where the wood with gradual borders counts that it grows on, so that it fits what stands there
ROUND_LANDMARK = (45.0, 100.0)  # metres from a rock that is a landmark up to which no tree of the edge of a forest stands, and from where on it is as it would be without
AROUND = 260.0  # metres round the land of a forest in which it still thins out, and single trees of it stand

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
        self.edges, self.parts_around = borders.Edges({}, self.painter.seed), {}
        self.shares = {forest: ", ".join(f"{100 * share:.0f} % {part}" for part, share in some.items()) for forest, some in shares.items()}
        self.water, self.roads = lines_of(world)
        self._clear(world, layout)
        self.gradual = self.parts_now.with_borders(self.painter.seed)
        # The small lakes (#443) of the world as it is now, round which the wood opens.
        self.lakes, self.lake_settings = small_lakes.Built(os.path.join(cut or world, "ground")), small_lakes.beside(layout)
        if self.lakes.lakes and self.lake_settings is None:
            raise stands.SettingsError(f"there is no {small_lakes.NAME} beside {layout}, for the lakes of this world")
        # The rocks that are landmarks (#417), which have to be seen; build_rocks.py puts them down later.
        beside, self.landmarks = os.path.join(os.path.dirname(os.path.abspath(layout)), "rocks.json"), []
        if os.path.exists(beside):
            with open(beside, encoding="utf-8") as f:
                self.landmarks = [one["at"] for one in json.load(f)["landmarks"]]

    def _clear(self, world, layout):
        """Lays out the land round the settlements (clearings.py): self.towns, forest -> its clearings.Round; the parts and the glades as they are with it, self.parts_now and self.glades_now,
        beside those by which the forests grow first; and the ways that no tree stands on then, self.ways_now."""
        self.towns, self.parts_now, self.glades_now, self.ways_now, self.clearings = {}, self.parts, self.glades, self.roads, None
        beside = os.path.join(os.path.dirname(os.path.abspath(layout)), clearings.NAME)
        settings = clearings.read_settings(beside, self.layout, self.settings["forests"], self.fallen["kinds"])
        if settings is None:
            return
        lines, seed = roads.read(os.path.join(world, "ground")), self.painter.seed
        paths = clearings.paths_of(settings, self.layout, lines, lambda x, z: self.water.beside(x, z, NEAR_LINE) < (0.0 if self.water.sizes else -1.0), seed)
        clearings.write_paths(world, paths)
        self.ways_now = stands.Lines([line[:, [roads.X, roads.Z, roads.WIDTH]] for _, line in lines] + [line for _, line in paths])
        self.clearings = clearings.Clearings(settings, self.layout, [line[:, :2] for _, line in lines + paths], [line[:, :2] for line in self.painter.brooks], seed)

        def forest_at(x, z):
            here = [forest for forest, (grid, _) in self.parts.maps.items() if 0.0 <= x - grid.x0 <= (grid.count - 1) * grid.pixel and 0.0 <= z - grid.z0 <= (grid.count - 1) * grid.pixel
                    and self.parts.at(forest, np.array([x]), np.array([z]))[0] > 0]
            return here[0] if here else None

        self.glades_now = self.clearings.groves(self.glades, forest_at)
        numbers = {}
        for name, forest in self.settings["forests"].items():
            if name not in self.parts.maps:
                continue
            _, grid = self.woods.land_of(name, forest_parts.CELL, AROUND if forest["edge"] else 0.0)
            height = np.nan_to_num(self.tiles.read(grid))
            slope = np.degrees(np.arctan(np.hypot(*np.gradient(ndimage.gaussian_filter(height, 2.0), grid.pixel))))
            found = self.clearings.round(name, grid, self.parts.nearest(name, grid), slope, lambda part, name=name: self.parts.number(name, part))
            if found is not None:
                self.towns[name] = found
                own, before = self.parts.maps[name]
                x, z = own.places()
                numbers[name] = np.where(before > 0, borders.value_at(found.grid, found.numbers.astype(np.float32), x, z, 0), 0).astype(before.dtype)
        self.parts_now = self.parts.with_numbers(numbers)
        self.parts_now.write(world, self.glades_now, self.parts.maps)
        glades.write(world, self.glades_now)

    def piece(self, grid, forest):
        """Of a piece of that [forest]: how much of it bears trees by what is painted there; the same when its parts have gradual borders, and how much of that is ground on which its edge
        can be, both None if it has neither; and the causes."""
        height = np.nan_to_num(self.tiles.read(grid.grown(self.painter.margin)))
        there = self.painter.causes_at(grid, height)
        # The ground of a forest beside it that comes after it in the settings begins softly in this one: nothing here moves for that.
        order = list(self.settings["forests"])
        of_others = {self.parts.cause(number) for number, (other, _) in enumerate(self.parts.names, 1) if order.index(other) > order.index(forest)}
        there = {name: much for name, much in there.items() if name not in of_others}
        more = round(self.painter.margin / grid.pixel) - 1
        height = height[more:-more, more:-more]
        slope = np.degrees(np.arctan(np.hypot(height[1:-1, 2:] - height[1:-1, :-2], height[2:, 1:-1] - height[:-2, 1:-1]) / (2 * grid.pixel)))
        grounds, about = self.settings["grounds"], self.settings["forests"][forest]

        def bears(there):
            """(What bears trees by these causes, how much there is of each ground)."""
            weights = self.painter.weights(grid, height[1:-1, 1:-1], slope, there)[0]
            found = sum(share * weights[paint.NUMBER[name]] for name, share in grounds.items())
            for number, (forest, part) in enumerate(self.parts.names, 1):
                for name, share in self.settings["forests"][forest]["parts"][part]["bears"].items():
                    found = found + (share - grounds.get(name, 0.0)) * weights[paint.NUMBER[name]] * there.get(self.parts.cause(number), 0.0)
            return found.astype(np.float32), weights

        sharp, weights = bears(there)
        gradual, edge = None, None
        if about["edge"] or len(about["parts"]) > 1:
            parts = {name: much for name, much in self.painter.of_parts(grid, self.gradual, {}).items() if name not in of_others}
            gradual, weights = bears({**{name: much for name, much in there.items() if name not in self.parts.as_causes()}, **parts})
            edge = sum((share * weights[paint.NUMBER[name]] for name, share in (about["edge"] or borders.EDGE)["grounds"].items()), np.zeros(grid.shape)).astype(np.float32)
        return sharp, gradual, edge, {name: there[name].astype(np.float32) for name in causes.NAMES}

    def may_stand(self, land, x, z, free, grows_in=(), town=None):
        """Where a tree can stand that needs [free] metres round its middle. Of the settlements only those it [grows_in] are not in its way: groves; and round the water of any. When the forest grows
        with what the settlements do to it, [town] is that, and then those are not in its way either that have land of their own there."""
        height = land.at(land.height, x, z)
        lake = self.painter.lake_level_at(x, z)
        good = (height > lake + OVER_LAKE) & (height > self.painter.sea_level + OVER_SEA)
        good &= self.water.beside(x, z, NEAR_LINE) > free + BY_WATER
        good &= (self.roads if town is None else self.ways_now).beside(x, z, NEAR_LINE) > free + BY_ROAD
        ragged = RAGGED * smoothstep(0.5 + 2.0 * fractal(x, z, self.painter.seed, "round_settlements", 14.0, 2))
        by_water = settlements.by_water(self.layout, x, z)
        for place in self.layout.get("settlements", []):
            if place.get("underground") or place["id"] in grows_in or town is not None and place["id"] in self.clearings.opens:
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
        found = self.woods.land_of(name, self.tiles.pixel, AROUND if forest["edge"] else 0.0)
        if found is None:
            return None
        mine, whole = found
        # A wood that thins out goes on in the open land beside its own.
        everything = self.woods.round_about(mine, AROUND) if forest["edge"] else mine
        across = (whole.count - 1) // PIECE
        places = [(row, column) for row in range(across) for column in range(across)]
        half = self.tiles.size / 2
        # Only those of its pieces that have some of its land.
        coarse = [round(PIECE * self.tiles.pixel / self.woods.pixel), *(round((start + half) / self.woods.pixel) for start in (whole.z0, whole.x0))]
        places = [(row, column) for row, column in places
                  if everything[coarse[1] + row * coarse[0]:coarse[1] + (row + 1) * coarse[0], coarse[2] + column * coarse[0]:coarse[2] + (column + 1) * coarse[0]].any()]
        side = PIECE * self.tiles.pixel
        pieces = [grids.Grid(whole.x0 + column * side, whole.z0 + row * side, self.tiles.pixel, PIECE + 1) for row, column in places]
        bears, there = np.zeros(whole.shape, np.float32), {}
        gradual, edge = None, None
        for (row, column), (share, of_gradual, of_edge, some) in zip(places, pool.imap(_piece, [(grid, name) for grid in pieces])):
            here = np.s_[row * PIECE:(row + 1) * PIECE + 1, column * PIECE:(column + 1) * PIECE + 1]
            bears[here] = share
            if of_gradual is not None:
                gradual, edge = (values if values is not None else np.zeros(whole.shape, np.float32) for values in (gradual, edge))
                gradual[here], edge[here] = of_gradual, of_edge
            for cause, values in some.items():
                there.setdefault(cause, np.zeros(whole.shape, np.float32))[here] = values
        height = np.nan_to_num(self.tiles.read(whole), nan=-1000.0)
        for values, its in ((bears, mine), (gradual, mine), (edge, everything)):
            if values is not None:
                # Not on what is another forest's.
                values *= self.woods.on(its, whole)
                if forest["heights"] is not None:
                    values *= stands.by_height(height, forest["heights"], *whole.places(), forest["seed"]).astype(np.float32)

        def part(x, z):
            if name not in self.parts.maps:
                return np.zeros(len(x), int)
            return in_forest(self.parts.at(name, x, z))

        def in_forest(numbers):
            return np.maximum(numbers.astype(int) + 1 - self.parts.number(name, next(iter(forest["parts"]))), 0)

        land = stands.Land(whole, height, bears, there, self.settings["steep"], part, self.glades, name, forest["glades"].get("ways_in", (0, 0.0)))

        def may_stand(x, z, free):
            return self.may_stand(land, x, z, free, forest["grows_in"])

        whole_forest, forest = forest, clearings.without(forest, self.clearings.settings if self.clearings else None, name)
        trees = stands.grow(forest, self.settings["kinds"], land, may_stand)
        grown = trees.only(np.ones(len(trees), bool))
        lying = fallen.Lying()
        kind, numbers, gone = fallen.lay(forest, self.settings["kinds"], self.fallen, land, trees, may_stand, lying)
        trees = trees.only(~gone)
        hollows.make(forest, self.settings["kinds"], land, trees, fallen.lines(kind, numbers, self.fallen["kinds"]), may_stand)
        clear = hollows.clear_of(trees, self.settings["kinds"])
        more, their_numbers, gone = fallen.lay(forest, self.settings["kinds"], self.fallen, land, trees, lambda x, z, free: may_stand(x, z, free) & clear(x, z, free), lying, last=True)
        trees = trees.only(~gone)
        kind, numbers = np.concatenate([kind, more]), np.concatenate([numbers, their_numbers])
        trees, named = rarities.make(magical.without(forest), self.settings["kinds"], land, trees, kind, numbers, self.fallen["kinds"], may_stand)
        first, forest = trees.only(np.ones(len(trees), bool)), whole_forest
        stands.with_shapes(trees, forest["shapes"], self.settings["kinds"], forest["seed"], named)
        soft = None
        if gradual is not None:
            soft, grid, zone, wood = self.borders_of(name, everything, whole, land, gradual, edge)
            withering = None
            if forest["forsaken"]:
                places = forsaken.choose(name, forest, self.settings["kinds"], land, first, grown, named, self.glades_now, soft, self.towns.get(name), self.may_open(may_stand))
                self.glades_now = forsaken.with_places(self.glades_now, places)
                withering = forsaken.Withering(places, forest, self.settings["kinds"], grid, forest["seed"])
                soft.fellings.append(withering)
                zone |= withering.changed & self.woods.on(everything, grid).astype(bool)
            counts = ndimage.distance_transform_edt(~zone) * grid.pixel <= SEAM if zone.any() else zone
            town = self.towns.get(name)
            now = land.with_glades(self.glades_now, name, forest["glades"].get("ways_in", (0, 0.0))) if self.glades_now is not self.glades else land
            now = now.with_borders(soft, wood, soft.over(whole), self.over(grid, counts, whole) > 0.5, (lambda x, z: in_forest(self.around(name, x, z))) if name in self.parts.maps else part)

            def may_stand_now(x, z, free):
                return self.may_stand(land, x, z, free, forest["grows_in"], self.towns)

            last = stands.grow(forest, self.settings["kinds"], now, may_stand_now if self.clearings else may_stand)
            both, kind, numbers = regrown.merge(first, last, grown, zone, grid, self.settings["kinds"], soft.thinning, kind, numbers, self.fallen["kinds"], self.fallen["sets"], named, town, withering)
            if town is not None:
                both, kind, numbers = self.work(name, town, next(one for one in soft.fellings if one is not withering), now, both, kind, numbers, may_stand_now)
            # Those that stood there already keep the shape that they have.
            stood = np.zeros(len(both), bool)
            if len(both) and len(first):
                away, which = cKDTree(first.places()).query(both.places())
                stood = (away < 1e-6) & (both.kind == first.kind[which])
                both.kind = np.where(stood, trees.kind[which], both.kind)
            stands.with_shapes(both, forest["shapes"], self.settings["kinds"], forest["seed"], named, settled=stood)
            if withering is not None:
                both, kind, numbers = withering.furnish(name, now, both.only(withering.shows(both)), kind, numbers, named, self.fallen, may_stand_now if self.clearings else may_stand)
            trees = both
        land.soft = soft
        if forest["only"] is not None:
            named = [one for one in named if settlements.inside((one["x"], one["z"]), forest["only"])]
            trees = trees.only(settlements.inside((trees.x, trees.z), forest["only"]))
            here = settlements.inside((numbers[:, 0], numbers[:, 2]), forest["only"])
            kind, numbers = kind[here], numbers[here]
        if self.cut:
            trees, (kind, numbers) = self.beside_ways(trees, land, kind, numbers, named)
        if self.lakes.lakes:
            trees, (kind, numbers) = self.by_lakes(trees, kind, numbers, named)
        if whole_forest["magical"]:
            there = land.with_glades(self.glades_now, name, whole_forest["glades"].get("ways_in", (0, 0.0)))
            if soft is not None and name in self.parts.maps:
                there.part = lambda x, z: in_forest(self.around(name, x, z))
            free_now = self.may_open(lambda x, z, free: may_stand(x, z, free) & self.may_stand(land, x, z, free, whole_forest["grows_in"], self.towns if self.clearings else None))
            trees, (kind, numbers), more = magical.make(whole_forest, self.settings["kinds"], there, trees, kind, numbers, self.fallen["kinds"], free_now, self.water.beside, named)
            named = named + more
        stands.stunt(trees, whole_forest["stunted"], self.settings["kinds"], land.at(land.height, trees.x, trees.z), whole_forest["seed"], named)
        return trees, land, (kind, numbers), named

    def work(self, name, town, felling, land, trees, kind, numbers, may_stand):
        """What the settlements leave in a forest, by their clearings.Round [town]: adds the stumps of what they took ([felling]) and what they stacked to what lies there, [kind] and [numbers], and
        returns that with the [trees], without the brambles where it lies."""
        settings, forest, pieces = self.clearings.settings, self.settings["forests"][name], self.fallen["kinds"]
        lying = fallen.Lying()
        starts, ends, wide, loose = fallen.lines(kind, numbers, pieces)
        for i in np.flatnonzero(town.taken_at(numbers[:, 0], numbers[:, 2]) > 0.0) if len(kind) else ():
            circles = np.linspace(starts[i], ends[i], max(int(np.hypot(*(ends[i] - starts[i])) / max(wide[i], 0.6)), 0) + 1)
            lying.add(circles, np.full(len(circles), wide[i]), bool(loose[i]), (-1, i), i)
        clear = hollows.clear_of(trees, self.settings["kinds"])
        there = copy.copy(land)
        much = np.where(self.over(town.grid, town.made, land.grid) > 0.5, 1.0, self.over(town.grid, town.stacks, land.grid))
        there.bears, there.glades = land.bears * much, [glade for glade in land.glades if "grove" in glade]
        there.part = lambda x, z: np.maximum(self.around(name, x, z).astype(int) + 1 - self.parts.number(name, next(iter(forest["parts"]))), 0)
        more, their_numbers, gone = fallen.lay(clearings.lies_by(forest, settings, name), self.settings["kinds"], self.fallen, there, trees,
                                               lambda x, z, free: may_stand(x, z, free) & clear(x, z, free), lying)
        # What lies under the trees goes by those, and so it is all over the parts that the forest had already.
        here = land.at(much, their_numbers[:, 0], their_numbers[:, 2]) > 0.0
        gone = gone & (land.at(much, trees.x, trees.z) > 0.0)
        trees, kind, numbers = trees.only(~gone), np.concatenate([kind, more[here]]), np.concatenate([numbers, their_numbers[here]])
        if felling is not None and sum(len(some) for some in felling.trees):
            more, their_numbers = clearings.stumps(felling.trees, town, settings, forest, land, trees, self.settings["kinds"], pieces, self.fallen["steep"], forest["seed"], may_stand, lying)
            kind, numbers = np.concatenate([kind, more]), np.concatenate([numbers, their_numbers])
        return trees, kind, numbers

    def borders_of(self, name, mine, whole, land, gradual, edge):
        """The borders of a forest whose land, [mine], and what lies round that, is on the grid [whole]: a borders.Soft; a grid of the parts, and where on it the wood is another for them; and how much bears trees then,
        out of how much does when only the borders between the parts are [gradual], and of the ground on which its [edge] can be."""
        forest = self.settings["forests"][name]
        step = round(forest_parts.CELL / whole.pixel)
        grid = grids.Grid(whole.x0, whole.z0, step * whole.pixel, (whole.count - 1) // step + 1)
        own, seed = self.woods.on(mine, grid), forest["seed"]
        thinning, reach, numbers = None, None, None
        if name in self.parts.maps:
            self.parts_around[name] = (grid, self.towns[name].numbers if name in self.towns else self.parts.nearest(name, grid))
        if len(forest["parts"]) > 1 and name in self.parts.maps:
            numbers = self.parts_around[name][1]
            reach = borders.reach_of(numbers, self.parts_now.sharp, grid, self.painter.seed)
        if forest["edge"]:
            too_steep = 1.0 - smoothstep((land.slope - self.settings["steep"][0]) / (self.settings["steep"][1] - self.settings["steep"][0]))
            thinning, outside = borders.edge_of(forest["edge"], *((values * too_steep)[::step, ::step] for values in (gradual, edge)), own, grid, seed)
            x, z = grid.places()
            for at in self.landmarks:
                thinning.toward(np.hypot(x - at[0], z - at[1]), ROUND_LANDMARK[1], ROUND_LANDMARK[0])
            gradual = np.maximum(gradual, edge * self.over(grid, outside, whole))
            left = np.maximum(1.0 - thinning.gone, borders.IN_GROUPS / borders.STRAYS[0] * thinning.strays_at(*grid.places()))
            self.edges.maps[name] = (grid, thinning.gone * own, left * outside * own)
        zone, felling = borders.near(numbers, reach, thinning, grid), None
        if name in self.towns:
            zone |= self.towns[name].changed
            felling = self.towns[name].felling(self.clearings.settings["forests"][name]["takes"], seed)
        if self.clearings:
            zone |= self.clearings.groves_changed(self.glades, self.glades_now, name, grid)
        return borders.Soft(thinning, forest["edge"], grid, reach, self.painter.seed, [felling] if felling is not None else []), grid, zone & own, gradual

    def may_open(self, may_stand):
        """Where the wood can open for a forsaken place: where a tree can stand, and not by a small lake nor on a way up into the mountains."""
        def can(x, z, free):
            good = may_stand(x, z, free)
            if self.lakes.lakes:
                good &= lake_shores.clear(self.lakes, self.lake_settings, self.painter.seed, x, z, free)
            return good & (self.cut[1].beside(x, z, NEAR_LINE) > free) if self.cut else good
        return can

    def around(self, name, x, z):
        """The numbers of the parts by which the trees of a forest go: outside its own land that of the nearest."""
        grid, numbers = self.parts_around[name]
        return numbers[tuple(np.clip(np.rint((v - start) / grid.pixel).astype(int), 0, grid.count - 1) for v, start in ((z, grid.z0), (x, grid.x0)))]

    @staticmethod
    def over(grid, values, whole):
        """[values] on [grid] at the places of the grid [whole]."""
        return grids.Layer(grid, values.astype(np.float32)).at(whole, 1)

    def by_lakes(self, trees, kind, numbers, named):
        """What of the [trees] and of what lies there, [kind] and [numbers], is left where the wood opens round the small lakes."""
        stay = lake_shores.clear(self.lakes, self.lake_settings, self.painter.seed, trees.x, trees.z, self.reach_of(trees.kind, trees.size))
        for one in named:
            if not stay[np.hypot(trees.x - one["x"], trees.z - one["z"]).argmin()]:
                raise stands.SettingsError(f"{small_lakes.NAME}: the tree {one['id']} stands in the way of a lake, at ({one['x']}, {one['z']})")
        starts, ends, wide, _ = fallen.lines(kind, numbers, self.fallen["kinds"])
        still = lake_shores.not_in_water(self.lakes, starts, ends, wide)
        return trees.only(stay), (kind[still], numbers[still])

    def colours_of(self, name, trees, land):
        """The number of the part whose colours each of [trees] has: at a gradual border they are mixed as the trees are."""
        if name not in self.parts.maps:
            return np.zeros(len(trees))
        if land.soft is None:
            return self.parts_now.at(name, trees.x, trees.z)
        return self.around(name, *land.soft.aside(trees.x, trees.z, self.settings["forests"][name]["seed"] + 5))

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
            numbers = numbers_of(trees, land, self.painter.seed)
            if sets[of][0] in self.parts.maps:
                numbers[:, -1] = self.parts_now.at(sets[of][0], trees.x, trees.z)
            stood.setdefault(of, []).append((trees.kind, numbers))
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
    return np.column_stack([x, land.at(land.height, x, z), z, turn, trees.size, high, slope, chance[2], np.zeros(len(x))])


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
    kinds = [(glade["forest"], glade["kind"]) for glade in _builder.glades_now.list]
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
            numbers[:, -1] = _builder.colours_of(name, trees, land)
            counts = np.bincount(trees.kind, minlength=len(names))
            say(f"{name}: {len(trees)} trees" + (", in the part that \"only\" gives" if forest["only"] is not None else ""))
            print("          " + ", ".join(f"{count} {kind}" for kind, count in zip(names, counts) if count))
            sets.append((name, forest["palette"], trees.kind, numbers))
            say(f"{name}: {len(kind)} pieces of dead wood and boulders")
            pieces = list(_builder.fallen["kinds"])
            print("          " + ", ".join(f"{count} {piece}" for piece, count in zip(pieces, np.bincount(kind, minlength=len(pieces))) if count))
            lies.append((kind, lying, np.full(len(kind), len(sets) - 1)))
    places = [glade for glade in _builder.glades_now.list if forsaken.is_one(glade)]
    if places:
        say(f"{len(places)} forsaken places")
        glades.write(world, _builder.glades_now)
    if _builder.lakes.lakes:
        planted, laid = _builder.shores(sets, lies)
        say(f"{len(_builder.lakes.lakes)} small lakes: {planted} trees on their shores, and {laid} trunks in them")
    nothing = (np.zeros(0, np.int64), np.zeros((0, NUMBERS)), np.zeros(0, np.int64))
    numbers, table = squares_of(*(np.concatenate(some) for some in zip(nothing, *((kind, some, np.full(len(some), i)) for i, (*_, kind, some) in enumerate(sets)))))
    nothing = (np.zeros(0, np.int64), np.zeros((0, fallen.NUMBERS)), np.zeros(0, np.int64))
    lying, lying_table = squares_of(*(np.concatenate(some) for some in zip(nothing, *lies)))
    with open(os.path.join(out, "fallen.bin"), "wb") as f:
        f.write(lying_table.astype("<i4").tobytes() + lying.astype("<f4").tobytes())
    shutil.copy(os.path.join(out, "fallen.bin"), raw)
    with open(os.path.join(raw, "trees.raw"), "wb") as f:
        f.write(table.astype("<i4").tobytes() + numbers.astype("<f4").tobytes())
    facts = {"ground": _builder.ground["input"], "cell": CELL, "count": len(numbers), "squares": len(table), "kinds": names,
             "families": [kind["family"] or name.split("_")[0] for name, kind in _builder.settings["kinds"].items()],
             "forests": [{"id": name, "palette": palette} for name, palette, *_ in sets],
             "fallen": {"count": len(lying), "squares": len(lying_table), "kinds": list(_builder.fallen["kinds"])},
             "parts": [{"forest": forest, "id": part, **_palette_of(_builder.settings["forests"][forest]["parts"][part])} for forest, part in _builder.parts.names],
             "glade_kinds": [{"forest": forest, "id": kind} for forest, kind in _builder.glades.kinds],
             "glades": [{key: glade[key] for key in ("forest", "kind", "x", "z", "size")} for glade in _builder.glades_now.list],
             "named": with_name,
             "part_maps": [{"x": grid.x0, "z": grid.z0, "cell": grid.pixel, "count": grid.count} for grid, _ in _builder.parts.maps.values()]}
    with open(os.path.join(raw, "trees.json"), "w", encoding="utf-8") as f:
        json.dump(facts, f, indent=1)
        f.write("\n")
    with open(os.path.join(out, "parts.bin"), "wb") as f:
        f.write(b"".join(numbers.tobytes() for _, numbers in _builder.parts_now.maps.values()))
    _builder.edges.write(world)
    with open(os.path.join(out, "glades.bin"), "wb") as f:
        for forest, (grid, _) in _builder.parts.maps.items():
            outside, kind = _builder.glades_now.over(grid, forest)
            grows_by = np.where(outside < 0.0, kind + len(_builder.parts.names), 0)
            grows_by = np.where((grows_by == 0) & _builder.edges.is_open(grid, forest), borders.OPEN, grows_by)
            f.write(grows_by.astype(np.uint8).tobytes())
    done = subprocess.run([godot, "--headless", "--path", REPO, "-s", "res://tools/worldgen/finish_trees.gd", "--", raw, out],
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    if done.returncode or "FINISHED" not in done.stdout or not os.path.exists(os.path.join(out, "trees.json")):
        print(f"{done.stdout}\n{PROG}: Godot could not finish the trees, and exited with {done.returncode}", file=sys.stderr)
        return 1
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
    parser.add_argument("--only-parts", action="store_true", help="only lay out the parts of the forests and the glades, and draw them; the forsaken places, which go by the trees, are not among them then")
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

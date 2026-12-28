#!/usr/bin/env python3
"""Finds places for the small lakes and the ponds, by the rules of data/world/small_lakes.json (#443; docs/design/world-building.md, "The small lakes").

    tools/worldgen/find_small_lakes.py [--world DIR] [--settings FILE] [--write] [--anew RULE]...

It reads the ground, the brooks and the roads that build_ground.py made, as they were before the lakes were pressed into them, and looks for places where water would
stand: in hollows, on level and damp ground, and along the brooks. It tries each lake in that ground, and takes only those without faults (small_lakes.faults).

What it found is written into the same file, "found", with --write: from then on those lakes are fixed. It only looks for as many as a rule still lacks, so a
new rule moves none of the others; --anew finds those of a rule once more.

Exit codes: 0 all found, 1 a rule found too few, 2 bad usage or no built ground there.
"""

import argparse
import json
import os
import sys
import tempfile
import zlib

import ground_env

PROG = "find_small_lakes.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from scipy import ndimage  # noqa: E402

import climbs  # noqa: E402
import grids  # noqa: E402
import layout as layout_file  # noqa: E402
import roads  # noqa: E402
import settlements as places  # noqa: E402
import small_lakes  # noqa: E402
import streams  # noqa: E402
import tiles as tile_files  # noqa: E402

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
RULE = {
    "id": None, "kind": None, "count": None,
    "in": [],  # the areas of the layout that it may lie in; without any, everywhere
    "not_in": [],  # and those that it may not
    "biomes": [],  # and the biomes
    "on": "hollow",  # or "brook": along one, which runs through it
    "wide": [8.0, 16.0],  # metres: half how wide it is
    "long": [1.3, 2.6],  # how much longer than wide
    "apart": 400.0,  # metres to any other small lake
    "slope": 0.07,  # the steepest that the ground may be there, as a tangent
    "level": 0.12,  # how much each metre counts against a place that the ground goes up and down there, against a chance of at most 1.3
    "high": [2.0, 2000.0],  # metres above the sea
    "from_water": [60.0, 100000.0],  # metres of its shore from a river of the layout, a lake or the sea
    "bend": [0.35, 0.95],  # how much it is bent from one of its points to the next
    "snakes": True,  # whether a long one bends to and fro, and not one way only
    "from_road": [6.0, 100000.0],  # metres of its shore from a road
    "from_town": [30.0, 100000.0],  # and from the edge of a settlement or a grove
    "brook": [0.0, 100.0],  # metres: how wide the brook is
    "cut": 3.0,  # metres that the ground beside it may be cut away, at most
    "raised": 1.0,  # and raised
    "islets": 0.0,  # how likely it has one
    "chain": 0,  # so many more follow down the brook
    "glades": "",  # those of this kind (forests.json) in the areas of "in" get one each
}
SQUARE = 4  # pixels of the ground along one of the squares in which it looks
TRIES = 60  # places that it tries for each lake it needs
ALONG, THROUGH = 7.0, 9.0  # metres beside a lake in which no brook may run past it, and that one runs in it at least when it does come into it
EVERY = 24.0  # metres between the places it looks at
GLADE = 0.62  # half how wide a pool in a glade is, of the size of that


def _chance(*of):
    """A number from 0 to 1 that hangs on what it is [of] only."""
    return zlib.crc32(":".join(str(v) for v in of).encode()) / 0xffffffff


class Finder:
    def __init__(self, world, layout, settings, now):
        """In the built [world], a folder, as it was without its small lakes; [now] is the folder of the world itself, for its roads, trees and glades."""
        self.settings, self.layout = settings, layout
        self.glades = os.path.join(now, "parts", "glades.json")
        folder = os.path.join(world, "ground")
        self.tiles, _ = tile_files.Tiles.built(folder)
        size = layout["size"]
        self.grid = grids.Grid(-size / 2, -size / 2, self.tiles.pixel, round(size / self.tiles.pixel) + 1)
        with open(os.path.join(folder, "water.json"), encoding="utf-8") as f:
            water = json.load(f)
        ground = self.tiles.read(self.grid)
        rivers = [np.array(river["points"]) for river in water["rivers"]]
        # The ways into the mountains too: the roads as they are now.
        with open(os.path.join(now, "ground", "roads.json"), encoding="utf-8") as f:
            self.flats = json.load(f)["flats"]
        self.road_lines = [line for _, line in roads.read(os.path.join(now, "ground"))]
        self.lakes = small_lakes.SmallLakes(layout["seed"], rivers, brooks_of(folder, water), [line[:, [0, 1, 3]] for line in self.road_lines], None, self.grid, ground, sea_level=layout["sea_level"])
        self._read_squares(world, folder, rivers)
        self.off = self._what_is_there(now)

    def _read_squares(self, world, folder, rivers):
        """What it looks at to find a place, on squares of the ground: how steep it is, how much it is a hollow, how wet, and how far from other water."""
        wide = SQUARE * self.tiles.pixel
        count = (self.grid.count - 1) // SQUARE
        self.squares = grids.Grid(self.grid.x0 + wide / 2, self.grid.z0 + wide / 2, wide, count)
        height = self.lakes.ground[:-1, :-1].reshape(count, SQUARE, count, SQUARE).mean(axis=(1, 3))
        near, far = ndimage.gaussian_filter(height, 14.0 / wide), ndimage.gaussian_filter(height, 60.0 / wide)
        self.height, self.gradient = height, np.stack(np.gradient(near, wide), axis=-1)
        self.steep, self.hollow = np.hypot(self.gradient[..., 0], self.gradient[..., 1]), far - near
        self.uneven = ndimage.maximum_filter(near, round(40.0 / wide)) - ndimage.minimum_filter(near, round(40.0 / wide))
        wetness = np.empty(self.grid.shape, np.uint8)
        step = round(self.tiles.side / self.tiles.pixel)
        for name in self.tiles.names():
            column, row = self.tiles.place(name)
            wetness[row * step:(row + 1) * step + 1, column * step:(column + 1) * step + 1] = np.load(os.path.join(folder, f"wetness_{name}.npy"), mmap_mode="r")
        self.wet = wetness[:-1, :-1].reshape(count, SQUARE, count, SQUARE).mean(axis=(1, 3)) / 255.0
        with open(os.path.join(world, "map.json"), encoding="utf-8") as f:
            coarse = json.load(f)
        self.biomes, self.coarse_pixel = coarse["biomes"], coarse["pixel"]
        self.biome = np.load(os.path.join(world, "biome.npy"))
        more = round(self.coarse_pixel / wide)
        other = np.isin(np.load(os.path.join(world, "water.npy")), [coarse["water"].index("sea"), coarse["water"].index("lake")]).repeat(more, axis=0).repeat(more, axis=1)
        for line in rivers:
            # From bank to bank.
            along = np.gradient(line[:, :2], axis=0)
            along /= np.maximum(np.hypot(*along.T), 1e-9)[:, None]
            for part in np.linspace(-1.0, 1.0, max(3, int(line[:, -1].max() / wide) * 2 + 1)):
                other[self._square(line[:, 0] - part * line[:, -1] * along[:, 1], line[:, 1] + part * line[:, -1] * along[:, 0])] = True
        self.from_water = ndimage.distance_transform_edt(~other) * wide

    def _square(self, x, z):
        return tuple(np.clip(np.floor((np.asarray(v) - self.grid.x0) / self.squares.pixel).astype(int), 0, self.squares.count - 1) for v in (z, x))

    def _what_is_there(self, world):
        """What no lake may touch: (x, z, metres round it)."""
        found = [(*mouth, 45.0) for mouth in roads._caves()]
        for name, more in (("rocks.json", 26.0), ("wonders.json", 26.0)):
            with open(os.path.join(REPO, "data", "world", name), encoding="utf-8") as f:
                for landmark in json.load(f)["landmarks"]:
                    at = landmark.get("at") or landmark["pieces"][0]["at"]
                    found.append((*at, more))
        named = os.path.join(world, "trees", "trees.json")
        if os.path.exists(named):
            with open(named, encoding="utf-8") as f:
                found += [(tree["x"], tree["z"], 16.0) for tree in json.load(f)["named"]]
        found += [(x, z, wide) for flat in self.flats for x, z, _, wide in flat["line"]]
        return np.array(found, float)

    # -- Where ---------------------------------------------------------------------------

    def _may_lie(self, rule, x, z, wide):
        """Which places can have a lake by a [rule] that is half so [wide]."""
        rows, columns = self._square(x, z)
        good = (self.steep[rows, columns] <= rule["slope"]) & (self.from_water[rows, columns] >= rule["from_water"][0] + wide) & (self.from_water[rows, columns] <= rule["from_water"][1] + wide)
        good &= (self.height[rows, columns] >= rule["high"][0]) & (self.height[rows, columns] <= rule["high"][1])
        areas = {feature["id"]: feature["outline"] for feature in self.layout["features"] if "outline" in feature}
        if rule["in"]:
            good &= np.any([places.inside((x, z), areas[name]) for name in rule["in"]], axis=0)
        for name in rule["not_in"]:
            good &= ~places.inside((x, z), areas[name])
        if rule["biomes"]:
            half = self.layout["size"] / 2
            at = [np.clip(((v + half) // self.coarse_pixel).astype(int), 0, len(self.biome) - 1) for v in (z, x)]
            good &= np.isin(self.biome[at[0], at[1]], [self.biomes.index(name) for name in rule["biomes"]])
        return good

    def _is_free(self, rule, line):
        """Whether a lake along that [line] keeps from the roads, the settlements, the other lakes and what else is there."""
        line = np.array(line, float)
        middle = line[:, :2].mean(axis=0)
        reach = float((np.hypot(*(line[:, :2] - middle).T) + line[:, 2]).max())

        def away(points):
            return min(float((np.hypot(*(points[:, :2] - point[:2]).T)).min()) - 1.25 * point[2] for point in line)

        off = min((away(road) for road in self.road_lines if np.abs(road[:, :2] - middle).max(axis=1).min() < rule["from_road"][1] + 2 * reach + 60.0), default=np.inf)
        if not rule["from_road"][0] <= off <= rule["from_road"][1]:
            return False
        if any(np.hypot(x - point[0], z - point[1]) < more + 1.25 * point[2] for x, z, more in self.off for point in line):
            return False
        from_town = min(-1.25 * point[2] + self._to_town(point) for point in line)
        if not rule["from_town"][0] <= from_town <= rule["from_town"][1]:
            return False
        for other in self.lakes.lakes:
            theirs = np.array(other.lake["line"], float)
            if np.hypot(*(theirs[:, None, :2] - line[None, :, :2]).reshape(-1, 2).T).min() < rule["apart"]:
                return False
        return True

    def _to_town(self, point):
        """Metres from the edge of the nearest settlement."""
        found = np.inf
        for place in self.layout["settlements"]:
            if place.get("underground"):
                continue
            if "outline" in place:
                here = -1.0 if places.inside(point[:2], place["outline"]) else min(places._to_side(point[:2], a, b) for a, b in places.sides(place["outline"]))
            else:
                here = float(np.hypot(point[0] - place["at"][0], point[1] - place["at"][1])) - place["radius"]
            found = min(found, here)
        return found

    def _candidates(self, rule, name):
        """The places where it could be, the best first: (x, z, the brook and the point of it, or None)."""
        wide = sum(rule["wide"]) / 2
        if rule["on"] == "brook":
            found = []
            for stream in self.lakes.brooks:
                step = max(int(EVERY / streams.STEP), 1)
                for i in range(step, len(stream.line) - step, step):
                    if rule["brook"][0] <= stream.line[i, streams.WIDTH] <= rule["brook"][1]:
                        found.append((*stream.line[i, :2], stream, i))
            x, z = (np.array([one[i] for one in found]) for i in (0, 1))
        else:
            half = self.layout["size"] / 2
            steps = np.arange(-half + EVERY, half - EVERY, EVERY)
            x, z = (v.ravel() for v in np.meshgrid(steps, steps))
            found = None
        good = np.flatnonzero(self._may_lie(rule, x, z, wide))
        rows, columns = self._square(x[good], z[good])
        chance = np.array([_chance(name, round(float(x[i])), round(float(z[i]))) for i in good])
        score = 1.3 * chance + 0.8 * np.clip(self.hollow[rows, columns] / 1.5, -1.0, 1.0) + 0.8 * self.wet[rows, columns] - 9.0 * self.steep[rows, columns] - rule["level"] * self.uneven[rows, columns]
        if found is not None:
            # Where the brook is nearly level.
            falls = np.array([self._fall(found[i][2], found[i][3], 1.6 * wide) for i in good])
            score -= 14.0 * falls
        return [(float(x[i]), float(z[i]), None if found is None else found[i][2:]) for i in good[np.argsort(-score, kind="stable")]]

    @staticmethod
    def _fall(stream, i, reach):
        more = int(reach / streams.STEP)
        first, last = max(i - more, 0), min(i + more, len(stream.line) - 1)
        return float(stream.line[first, streams.LEVEL] - stream.line[last, streams.LEVEL]) / max((last - first) * streams.STEP, 1.0)

    # -- Which shape ----------------------------------------------------------------------

    def line_at(self, rule, name, x, z, on):
        """The line of a lake round that place: along the slope, or along the brook."""
        def between(least, most, what):
            return least + (most - least) * _chance(name, round(x), round(z), what)

        wide, long = between(*rule["wide"], "wide"), between(*rule["long"], "long")
        count = 2 if long < 1.6 else 3 if long < 2.6 else 4
        reach = wide * (long - 0.8)
        if on is not None:
            stream, i = on
            more = int(reach / streams.STEP)
            first, last = max(i - more, 2), min(i + more, len(stream.line) - 3)
            at = np.linspace(first, last, count).astype(int)
            line = stream.line[at, :2].copy()
            way = np.gradient(line, axis=0)
            way /= np.maximum(np.hypot(*way.T), 1e-6)[:, None]
            for k in range(1, count - 1):
                line[k] += np.array([-way[k, 1], way[k, 0]]) * wide * between(-0.5, 0.5, f"aside{k}")
        else:
            down = self.gradient[self._square(x, z)]
            along = np.arctan2(down[1], -down[0]) + between(-0.5, 0.5, "way")
            bend = between(*rule["bend"], "bend") * (1 if _chance(name, round(x), round(z), "side") > 0.5 else -1)
            line, way = [np.zeros(2)], along - bend * (count - 1) / 2
            for k in range(count - 1):
                way += bend * (-1.3 if rule["snakes"] and long >= 2.9 and k == 1 else 1)
                line.append(line[-1] + 2 * reach / (count - 1) * np.array([np.cos(way), np.sin(way)]))
            line = np.array(line)
            line += [x, z] - line.mean(axis=0)
        halves = [wide * between(0.62, 1.12, f"half{k}") for k in range(count)]
        return [[round(float(at_x), 1), round(float(at_z), 1), round(max(half, small_lakes.NARROWEST + 0.6), 1)] for (at_x, at_z), half in zip(line, halves)]

    def _lake(self, rule, name, x, z, on):
        line = self.line_at(rule, name, x, z, on)
        lake = {"id": f"{name}_{x:.0f}_{z:.0f}", "kind": rule["kind"], "line": line}
        widest = max(line, key=lambda point: point[2])
        if widest[2] > 11.0 and _chance(name, round(x), round(z), "islet") < rule["islets"]:
            way = 2 * np.pi * _chance(name, round(x), round(z), "islet_way")
            lake["islets"] = [[round(widest[0] + 0.3 * widest[2] * float(np.cos(way)), 1), round(widest[1] + 0.3 * widest[2] * float(np.sin(way)), 1), round(0.16 * widest[2] + 1.4, 1)]]
        return lake

    # -- The lakes themselves ----------------------------------------------------------------

    def put(self, lake, rule=None):
        """Presses a [lake] into the ground if it fits there by that [rule], and says what is wrong with it if it does not. Without one it is there anyway."""
        careful = rule is not None
        kind = {**small_lakes.KIND, **self.settings["kinds"][lake["kind"]]}
        lake = {**small_lakes.LAKE, **lake}
        world = self.lakes
        try:
            window = world.place(lake, kind)
        except small_lakes.SettingsError as error:
            return [str(error)]
        if window is None:
            return [world.problems.pop()]
        if careful and self._passed(window):
            return ["a brook only touches it, or runs right past it"]
        before = world.ground[window.part].copy()
        brooks = [(stream, stream.line.copy(), stream.water, stream.into, stream.at, stream.id, stream.name) for stream in world.brooks]
        known = len(world.problems)
        placed = world.press(lake, kind)
        now, inside = world.ground[window.part], placed.inside
        found = world.problems[known:] + small_lakes.faults(inside, placed.level, now, placed.grid, near_brooks(world.brooks, placed.grid))
        if careful:
            outside = inside < 0.0
            cut, raised = float((before - now)[outside].max()), float((now - before)[outside].max())
            if cut > rule["cut"] + 0.05 * float(np.array(lake["line"])[:, 2].max()) or raised > rule["raised"]:
                found.append(f"the ground beside it is cut {cut:.1f} m down, and raised {raised:.1f} m")
        if found and careful:
            world.ground[window.part] = before
            world.lakes.pop()
            del world.problems[known:]
            world.brooks = []
            for stream, line, water, into, at, name, called in brooks:
                stream.line, stream.water, stream.into, stream.at, stream.id, stream.name = line, water, into, at, name, called
                world.brooks.append(stream)
        return found

    def _passed(self, window):
        """Whether a brook runs past a lake that does not come through it."""
        for line in near_brooks(self.lakes.brooks, window.grid):
            inside = window.inside_at(line[:, 0], line[:, 1])
            for run in np.split(np.arange(len(line)), np.flatnonzero(np.diff((inside > -ALONG).astype(int))) + 1):
                if inside[run[0]] > -ALONG and np.count_nonzero(inside[run] > 0.0) * streams.STEP < THROUGH and len(run) * streams.STEP > 2.0 * ALONG:
                    return True
        return False

    def find(self, rule, name, count, say=lambda text: None):
        """[count] new lakes by a [rule], as small_lakes.json has them."""
        found, tries = [], 0
        if rule["glades"]:
            return self._in_glades(rule, name, say)
        for x, z, on in self._candidates(rule, name):
            if len(found) >= count or tries > TRIES * max(count, 1):
                break
            if on is not None and (on[0] not in self.lakes.brooks or on[1] >= len(on[0].line) - 2 or np.hypot(*(on[0].line[on[1], :2] - [x, z])) > 1.0):
                continue  # That brook is another now.
            lake = self._lake(rule, name, x, z, on)
            if not self._is_free(rule, lake["line"]):
                continue
            tries += 1
            wrong = self.put(lake, rule)
            if wrong:
                say(f"      {lake['id']}: {'; '.join(wrong)}")
                continue
            found.append(lake)
            found += self._chain(rule, name, say)
        return found

    def _chain(self, rule, name, say):
        """The pools that come after the last lake down its brook."""
        found = []
        for _ in range(rule["chain"]):
            last = self.lakes.lakes[-1]
            if last.out is None:
                break
            stream, wide = last.out, 0.75 * sum(rule["wide"]) / 2
            for metres in (30.0, 38.0, 48.0, 60.0):
                i = int((metres + 1.5 * wide) / streams.STEP)
                if i >= len(stream.line) - int(2 * wide / streams.STEP) - 4:
                    continue
                x, z = (float(v) for v in stream.line[i, :2])
                lake = self._lake({**rule, "wide": [0.55 * rule["wide"][0], 0.85 * rule["wide"][1]]}, name, x, z, (stream, i))
                if not self._is_free({**rule, "apart": 0.0}, lake["line"]):
                    continue
                wrong = self.put(lake, rule)
                if not wrong:
                    found.append(lake)
                    break
                say(f"      {lake['id']}: {'; '.join(wrong)}")
            else:
                break
        return found

    def _in_glades(self, rule, name, say):
        """A pool in each glade of a kind that has none yet."""
        with open(self.glades, encoding="utf-8") as f:
            known = json.load(f)["glades"]
        there, found = {lake.lake["id"] for lake in self.lakes.lakes}, []
        for glade in known:
            x, z, size = (float(glade[key]) for key in ("x", "z", "size"))
            one = f"{name}_{x:.0f}_{z:.0f}"
            if glade["kind"] != rule["glades"] or glade["forest"] not in rule["in"] or one in there:
                continue
            turn, wide = float(glade["turn"]), GLADE * size
            way, aside = np.array([np.cos(turn), np.sin(turn)]), np.array([-np.sin(turn), np.cos(turn)])
            reach, bend = 0.42 * size * float(glade["long"]), (_chance(one, "bend") - 0.5) * 0.9 * size
            line = [[*(np.array([x, z]) + t * reach * way + bend * (t * t - 0.4) * aside), wide * (0.72 + 0.4 * _chance(one, t))] for t in (-1.0, 0.0, 1.0)]
            lake = {"id": one, "kind": rule["kind"], "line": [[round(float(v), 1) for v in point] for point in line]}
            wrong = self.put(lake, rule) if self._is_free(rule, lake["line"]) else ["it is too near something else"]
            if wrong:
                say(f"      {one}: {'; '.join(wrong)}")
            else:
                found.append(lake)
        return found


def near_brooks(brooks, grid, more=20.0):
    """The lines of those [brooks] that come near a [grid]."""
    end = (grid.count - 1) * grid.pixel + more
    return [stream.line for stream in brooks if ((np.abs(stream.line[:, 0] - grid.x0 - end / 2) < end / 2 + more) & (np.abs(stream.line[:, 1] - grid.z0 - end / 2) < end / 2 + more)).any()]


def brooks_of(folder, water):
    """The brooks in water.json and streams.npy as streams.Stream objects, as build_ground.py had them."""
    points = np.load(os.path.join(folder, "streams.npy")).astype(np.float64)
    found, by_id = [], {}
    for known in water["streams"]:
        line = points[known["first"]:known["first"] + known["count"]].copy()
        stream = streams.Stream(line, np.linspace(0.0, known["km2"] * 1e6, len(line)), known["flows_into"], None)
        stream.id, stream.name = known["id"], known["name"]
        by_id[stream.id] = stream
        found.append(stream)
    for stream in found:
        other = by_id.get(stream.into)
        if other is not None:
            stream.into, stream.at = other, int(np.hypot(*(other.line[:, :2] - stream.line[-1, :2]).T).argmin())
    return found


def main():
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.split("\n\n")[0])
    parser.add_argument("--world", default=os.path.join(REPO, "world_build"), help="the built world (default: %(default)s)")
    parser.add_argument("--spec", default=os.path.join(REPO, "data", "world", "layout.json"), help="its layout; small_lakes.json lies beside it (default: %(default)s)")
    parser.add_argument("--write", action="store_true", help="write what it finds into small_lakes.json")
    parser.add_argument("--anew", action="append", default=[], metavar="RULE", help="find the lakes of this rule once more")
    parser.add_argument("--verbose", action="store_true", help="say why it takes a place not")
    args = parser.parse_args()
    path = os.path.join(os.path.dirname(os.path.abspath(args.spec)), small_lakes.NAME)
    try:
        layout, settings = layout_file.load(args.spec), small_lakes.read_settings(path)
        rules = [{**RULE, **rule} for rule in settings["rules"]]
        unknown = [rule["id"] for rule in rules if set(rule) != set(RULE)] + [name for name in args.anew if name not in [rule["id"] for rule in rules]]
        if unknown:
            parser.error(f"what it says of the rules {', '.join(unknown)} is unknown")
        with tempfile.TemporaryDirectory(prefix="as_it_was") as folder:
            finder = Finder(climbs.as_it_was(args.world, folder), layout, settings, args.world)
    except (OSError, ValueError) as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        sys.exit(2)

    def of(rule, lake):
        return lake["id"].startswith(rule["id"] + "_") and lake["id"][len(rule["id"]) + 1:].replace("_", "").replace("-", "").isdigit()

    kept = [lake for lake in settings["found"] if not any(of(rule, lake) for rule in rules if rule["id"] in args.anew)]
    problems = []
    for lake in settings["by_hand"] + kept:
        problems += [f"{lake['id']}: {what}" for what in finder.put(lake)]
    found, lacks = list(kept), False
    for rule in rules:
        have = [lake for lake in kept if of(rule, lake)]
        new = finder.find(rule, rule["id"], rule["count"] - len(have), print if args.verbose else lambda text: None)
        found += new
        heads = len(have) + len(new)
        lacks |= heads < rule["count"]
        print(f"{rule['id']:16s} {heads:3d} of {rule['count']:3d}, {len(new)} of them new: {', '.join(lake['id'][len(rule['id']) + 1:] for lake in new)}")
    for problem in problems:
        print(f"careful: {problem}")
    if args.write:
        text = open(path, encoding="utf-8").read()
        with open(path + ".part", "w", encoding="utf-8") as f:
            f.write(with_found(text, found))
        os.replace(path + ".part", path)
    sys.exit(1 if lacks else 0)


def with_found(text, found):
    """The [text] of small_lakes.json with other lakes in "found", which comes last in it, a line for each."""
    first = text.index('"found": [')
    return text[:first] + '"found": [\n' + ",\n".join(f"\t\t{json.dumps(lake)}" for lake in found) + "\n\t]\n}\n"


if __name__ == "__main__":
    main()

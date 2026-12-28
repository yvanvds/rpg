"""The ways up into the mountains (#441; docs/design/world-building.md, "The passes and the summits"):
build_ground.py cuts them into the finished ground, after the roads, by data/world/climbs.json.

- **The flats** come first (flats.py): the floor of a pass, a field in the snow, a cleft between crags, the top of a summit.
- **The paths** are sought on that ground as the roads are, over a grid of 8 m, but each turn costs something, so that they climb in long legs.
  They begin and end at a road, at another path or anywhere, and go through the points that the settings name.
- **They lie as the roads do** (roads.py): never steeper than their limit, level across, with banks of rock that are much steeper. They are roads
  for all that comes later: in roads.json, with the surface "mountain_path".
- **Nothing else moves**: the ground changes only round a flat and beside a path, and not at all by the water, on a road or in a settlement.
- **What was there stays known** (Uncut): the forests grow on the ground as it was, and then what stands in the way goes.

Why after the erosion and not in the layout: a pass there moves the rivers that rise in the range, and with them every brook and
its banks down to the sea.
"""

import glob
import heapq
import json
import os
import shutil

import numpy as np
from numba import njit
from scipy import ndimage
from scipy.spatial import cKDTree

import courses
import flats
import grids
import noise
import roads
import streams
import tiles
from noise import smoothstep
from roads import HEIGHT, STEP, WIDTH, X, Z

NAME = "climbs.json"
SETTINGS = os.path.join(os.path.dirname(roads.SETTINGS), NAME)  # those of the continent
SURFACE, IMPORTANCE = "mountain_path", "path"
KINDS = ["pass", "summit", "field"]  # of a place
UNCUT = "uncut"  # the folder in that of the ground with what was there before

CELL = roads.CELL
ROUND = 420.0  # metres round the points of a path in which its way is sought
MOST = 0.4  # tangent: no way goes up a slope like that
ALONG, ACROSS = 0.23, 0.55  # the tangents at which a metre costs twice as much, along the path and across it
TURN = (10.0, 95.0)  # metres of way that a turn by 45 degrees costs, and one right round
OVER_WATER, BY_WATER = (110.0, 70.0), (14.0, 2.0)  # metres of way that it costs to cross water, and more for each metre that it is wide; and metres beside it, and what a metre costs there
UP_BROOK = (22.0, 40.0)  # metres along a brook that a path goes at most to where that falls less, and metres of path over which it does
STEEP_BROOK = 0.25  # the fall of a brook, as a tangent, where it falls least within 9 m, at which it costs twice as much to cross
UNDER = 0.04  # metres that such a bed stays under the water at least
FILLED = (2.0, 1.6, 0.42)  # metres beside a path up to which it fills the bed of a brook that it wades through, and beside the brook; and the tangent of that bed below it at most
JOINS = 80.0  # metres from the end of a path up to which it is led to a road or another path
BY_TOWN = 30.0  # metres from a settlement at which a path that ends there comes to it
SMOOTH, UNEVEN = 7.5, 9.0  # metres over which the corners are smoothed out of its line, and the unevenness out of its height
ROUND_TURN = (6.0, 0.25)  # metres of path before and after a place by which it is seen how sharp it turns, and how much of its steepness is left at least
PLATFORM = 1.2  # metres beside it that are as level as it is
CUT, FILL, STEEPER = 1.25, 0.85, 0.02  # tangents of its banks, as in roads.py
WALL = (1.7, 3.0)  # metres beside a path from which the wall between two legs of a turn begins, and over which it rises
EASE = 0.54  # tangent: where the ground of a path is steeper, across it or along it, it is smoothed
MOVED = 0.4  # metres by which the ground is another where a rill ends
AT_FORD = (9.0, 0.5, 1.8)  # metres round a ford in which that holds for a path: so far from the water, and over so much


class SettingsError(ValueError):
    pass


PATH = {"id", "name", "through"}


def read_settings(path=SETTINGS):
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
    if set(settings) - {"_comment"} != {"flats", "paths", "places"}:
        raise SettingsError("it must have flats, paths and places")
    seen = set()
    for kind, must, may in (("flats", flats.MUST, flats.MAY), ("paths", PATH, {"about"}), ("places", {"id", "name", "kind", "at", "look"}, {"about"})):
        for one in settings[kind]:
            name = f"{kind}: \"{one.get('id', '?')}\""
            if not must <= set(one) <= must | may:
                raise SettingsError(f"{name} must have {', '.join(sorted(must))}; look at {', '.join(sorted(set(one) ^ must))}")
            if (kind, one["id"]) in seen:
                raise SettingsError(f"{name} is there twice")
            seen.add((kind, one["id"]))
    for flat in settings["flats"]:
        for problem in flats.problems(flat):
            raise SettingsError(f"flats: \"{flat['id']}\": {problem}")
    for one in settings["paths"]:
        if len(one["through"]) < 2:
            raise SettingsError(f"paths: \"{one['id']}\" must go through two points or more")
    for place in settings["places"]:
        if place["kind"] not in KINDS:
            raise SettingsError(f"places: \"{place['id']}\": its kind must be one of {', '.join(KINDS)}")
    return settings


def beside(spec):
    """The settings that lie beside the layout [spec], or None: they fit that layout only."""
    path = os.path.join(os.path.dirname(os.path.abspath(spec)), NAME)
    return read_settings(path) if os.path.exists(path) else None


def shaping(settings):
    """What of the [settings] changes the ground: neither its places nor what is said about it."""
    return settings and {kind: [{key: value for key, value in one.items() if key != "about"} for one in settings[kind]] for kind in ("flats", "paths")}


class Uncut:
    """The ground, what [drained] over it, its [wetness], its roads and its [water] (what streams.npy and water.json have of it) as they are before the ways are cut into it and
    the small lakes (small_lakes.py) are pressed into it. By that build_trees.py grows the forests, for one tree fewer at the edge of a wood would put all its rare ones elsewhere (rarities.py)."""

    def __init__(self, ground, drained, wetness, network, water):
        self.ground, self.drained, self.wetness = ground.copy(), drained.copy(), wetness.copy()
        self.points, self.known, self.water = network.points(), network.describe(), water


def write_uncut(folder, uncut, parts, ground, drained, wetness):
    """Writes what of the [uncut] ground is another than what lies in the [folder] of the built ground: files as those there, in uncut/, of the tiles in
    [parts], name -> which part of the [ground], of [drained] and of [wetness] it is."""
    folder = os.path.join(folder, UNCUT)
    shutil.rmtree(folder, ignore_errors=True)
    if uncut is None:
        return
    os.makedirs(folder)
    for name, part in parts.items():
        for kind, before, now in (("height", uncut.ground, ground), ("drained", uncut.drained, drained), ("wetness", uncut.wetness, wetness)):
            if not np.array_equal(before[part], now[part]):
                tiles.save(os.path.join(folder, f"{kind}_{name}.npy"), before[part])
    tiles.save(os.path.join(folder, "roads.npy"), uncut.points)
    with open(os.path.join(folder, "roads.json"), "w", encoding="utf-8") as f:
        json.dump(uncut.known, f, indent=1, sort_keys=True)
    points, known = uncut.water
    tiles.save(os.path.join(folder, "streams.npy"), points)
    with open(os.path.join(folder, "water.json"), "w", encoding="utf-8") as f:
        json.dump(known, f, indent=1, sort_keys=True)


def as_it_was(world, folder):
    """The built [world] as it was before the ways and the small lakes were cut into it, to be read only: made in the empty [folder], out of links. The [world] itself if there are none."""
    ground = os.path.join(world, "ground")
    before = os.path.join(ground, UNCUT)
    if not os.path.isdir(before):
        return world
    os.makedirs(os.path.join(folder, "ground"))
    for path in glob.glob(os.path.join(glob.escape(world), "*")):
        if os.path.isfile(path):
            os.symlink(path, os.path.join(folder, os.path.basename(path)))
    for path in glob.glob(os.path.join(glob.escape(ground), "*.*")):
        name = os.path.basename(path)
        os.symlink(os.path.join(before, name) if os.path.exists(os.path.join(before, name)) else path, os.path.join(folder, "ground", name))
    return folder


class Climbs:
    def __init__(self, world, waters, brooks, network, settings, grid, ground, drained=None):
        """On [ground], the heights of the whole world at [grid] (they are changed), with the Waters [waters], the lines of the [brooks] and the
        roads.Roads [network] in it, to which it adds its paths. [drained] is how much water runs through each place: no rill runs on where the
        ground is another now. With [settings] None it does nothing."""
        if settings is None:
            return
        self.world, self.waters, self.network, self.settings = world, waters, network, settings
        self.brooks = [line for line in brooks if len(line) > 1]
        self.grid, self.ground = grid, ground
        self.water = roads._Water(world, waters, self.brooks)
        self.paths, self.forks = [], 0
        before = ground.copy() if drained is not None else None
        self.flats = flats.Flats(world, network._all_water(), network.roads, grid, ground)
        for flat in settings["flats"]:
            self.flats.press(flat)
        for one in settings["paths"]:
            self._add(one)
        self._lay()
        network.roads += self.paths
        network.flats = [{"id": flat["id"], "line": flat["line"]} for flat in settings["flats"]]
        if drained is not None:
            rills = streams.read_settings()
            moved = (np.abs(ground - before) > MOVED) & (drained > rills["rill"]) & (drained < rills["stream"])
            drained[moved] = 0.5 * rills["rill"]

    # -- The ways ------------------------------------------------------------------------

    def _add(self, one):
        points = np.array(one["through"], float)
        ends = [self._joined(points[0]), self._joined(points[-1])]
        for i, end in zip((0, -1), ends):
            if end is not None:
                points[i] = end[0][:2]
        reach = ROUND
        part, grid = self.flats.window(points.min(axis=0) - reach, points.max(axis=0) + reach)
        cells = _Cells(self, grid, self.ground[part], ends)
        way = [cells.cell_at(points[0])]
        going = -1
        for point in points[1:]:
            more, going = cells.way(way[-1], cells.cell_at(point), going)
            if more is None:
                raise SettingsError(f"paths: \"{one['id']}\": there is no way to ({point[0]:g}, {point[1]:g}) that is not too steep")
            way += more[1:]
        x, z = cells.place(np.array(way))
        line = np.column_stack([x, z, np.zeros(len(way)), np.full(len(way), self.network.settings["width"][SURFACE][IMPORTANCE])]).astype(float)
        line[0, :2], line[-1, :2] = points[0], points[-1]
        line = roads._smooth_line(roads._resampled(line), SMOOTH)
        line[0, :2], line[-1, :2] = points[0], points[-1]
        path = roads.Road(line, [end[1] if end else f"{one['id']}_{which}" for end, which in zip(ends, ("start", "end"))], set())
        path.importance, path.surface, path.name, path.id = IMPORTANCE, SURFACE, one["name"], one["id"]
        self._cross(path)
        self._set_heights(path, [end[0][HEIGHT] if end else np.nan for end in ends])
        self.paths.append(path)

    def _joined(self, point):
        """Where a path that ends near [point] joins a road or another path, which forks there: (that point of its line, the name of the
        fork). At the edge of a settlement it ends there: (the place, its id). Anywhere else None."""
        found = None
        for road in [*self.network.roads, *self.paths]:
            away = np.hypot(*(road.line[:, :2] - point).T)
            i = int(away.argmin())
            if away[i] < (found[0] if found else JOINS):
                found = away[i], road, i
        if found is None:
            place = next((place for place in self.world.layout.get("settlements", []) if roads.is_in(place, point, BY_TOWN)), None)
            return (np.array([*point, np.nan, 0.0]), place["id"]) if place else None
        _, road, i = found
        # Right at its end that is the fork already.
        for end, here in ((0, i < 4), (-1, i > len(road.line) - 5)):
            if here:
                return road.line[end].copy(), road.ends[end]
        self.forks += 1
        fork, among = ("climbs", self.forks), self.network.roads if road.surface != SURFACE else self.paths
        among.append(road.split(i, fork))
        return road.line[-1].copy(), fork

    # -- The paths ------------------------------------------------------------------------

    def _cross(self, path):
        path.line = self._to_steps(path.line)
        for _ in range(2):
            found = self.water.crossed_by(path.line)
            if found:
                path.line = roads._square(path.line, found)
        path.crossings = [roads._Crossing(path, *cross) for cross in self.water.crossed_by(path.line)]

    def _to_steps(self, line):
        """[line], moved along each brook that it crosses to where that falls least near there: up here a brook comes down in steps, and one wades through it on one."""
        along, moved = np.arange(len(line)) * STEP, line.copy()
        for at, water, _, name in self.water.crossed_by(line):
            if isinstance(name, str) or not UP_BROOK[1] < at < along[-1] - UP_BROOK[1]:
                continue
            brook = self.brooks[name]
            far = np.abs(np.arange(len(brook)) - np.hypot(*(brook[:, :2] - water[:2]).T).argmin()) * streams.STEP
            fall = fall_of(brook) + 0.008 * far
            fall[-5:] = np.inf  # Not where it joins another.
            step = np.where(far <= UP_BROOK[0], fall, np.inf).argmin()
            moved[:, :2] += (1.0 - smoothstep((np.abs(along - at) - 4.0) / (UP_BROOK[1] - 4.0)))[:, None] * (brook[step, :2] - water[:2])
        return moved

    def _set_heights(self, path, held):
        """How high a path lies at each of its points; [held] is how high what it joins at its ends is, or NaN."""
        chain = roads._Chain([path], self.network.settings["steepest"])
        # Round a sharp turn it is nearly level, or the step from one leg to the other would be too high there.
        far = round(ROUND_TURN[0] / 2.0)
        line = np.pad(path.line[:, :2], ((far, far), (0, 0)), mode="reflect", reflect_type="odd")
        bent = np.hypot(*(line[2 * far:] - line[:-2 * far]).T) / (4.0 * far)
        chain.steepest *= ndimage.gaussian_filter1d(ndimage.minimum_filter1d(np.clip(bent, ROUND_TURN[1], 1.0), 2 * far - 1), 1.0)
        ground = roads.heights_at(self.ground, self.grid, chain.x, chain.z)
        fixed = np.full(len(ground), np.nan)
        widest, deepest = self.network.settings["ford"][IMPORTANCE]
        for cross in path.crossings:
            before = fixed.copy()
            cross.set_level(self.network.settings, path, chain.parts[0], ground, fixed)
            if cross.kind == "bridge" and cross.width <= widest and cross.depth <= deepest:
                # Where only the banks are high the path goes down between them: nobody builds a bridge up here.
                here = np.flatnonzero(np.abs(np.arange(len(fixed)) * STEP - cross.at) <= cross.half + STEP / 2)
                fixed, cross.kind = before, "ford"
                fixed[here] = np.fmax(fixed[here], cross.level + roads.FORD_AT)
        fixed[[0, -1]] = held
        chain.set(roads._smooth(ground, UNEVEN), fixed)
        path.line[:, HEIGHT] = chain.level
        for cross in path.crossings:
            cross.settle(path)

    def _lay(self):
        """Makes the ground level across the paths."""
        for path in self.paths:
            reach = roads.REACH + 8.0
            part, grid = self.flats.window(path.line[:, :2].min(axis=0) - reach, path.line[:, :2].max(axis=0) + reach)
            least, most = np.full(grid.shape, -np.inf, np.float32), np.full(grid.shape, np.inf, np.float32)
            # Of the piece of a path that is nearest: how far a place is from its side, and how high it lies there.
            beside, level = np.full(grid.shape, np.inf, np.float32), np.zeros(grid.shape, np.float32)
            rough = self._rough(grid)
            # The others too, or one would cut into another where they meet.
            for one in self.paths:
                _bound(least, most, beside, level, one.line, grid.x0, grid.z0, grid.pixel, roads.REACH, rough)
            # Between the two legs of a sharp turn there is no room for both banks: each leg lies level, with a wall between them.
            tight = least > most
            middle = (least[tight] + most[tight]) / 2
            least[tight] = most[tight] = level[tight] + (middle - level[tight]) * smoothstep((beside[tight] - WALL[0]) / WALL[1])
            ground = self.ground[part].copy()
            keep = self._kept(path, grid)
            roads._lay(ground, least, most, keep)
            self._ease(path, ground, grid, keep)
            self._fill_beds(path, ground, grid)
            self.ground[part] = ground

    def _kept(self, path, grid):
        """How much of the ground at [grid] a path may change, 0 to 1. Where it wades through a brook it lies level up to the edge of the water."""
        keep = self.flats.kept(grid)
        x, z = grid.places()
        for ford in path.crossings:
            if ford.over != "brook":
                continue
            line = self.brooks[ford.name]
            line = line[np.hypot(line[:, X] - ford.x, line[:, Z] - ford.z) < 30.0]
            close = np.ones(grid.shape, np.float32)
            roads._keep_off(close, np.column_stack([line[:, :2], line[:, streams.WIDTH] / 2]), *AT_FORD[1:], grid.x0, grid.z0, grid.pixel)
            keep += ((close - keep) * smoothstep((AT_FORD[0] - np.hypot(x - ford.x, z - ford.z)) / 3.0)).astype(np.float32)
        return keep

    def _fill_beds(self, path, ground, grid):
        """Fills the bed of a brook where a path wades through it. A torrent lies deeper in its bed here and there than it is deep, and one would fall into that; and right below
        the path its bed goes down no steeper than one can stand on."""
        for ford in path.crossings:
            if ford.over != "brook":
                continue
            row, column = round((ford.z - grid.z0) / grid.pixel), round((ford.x - grid.x0) / grid.pixel)
            part = np.s_[max(row - 5, 0):row + 6, max(column - 5, 0):column + 6]
            x, z = (values[part] for values in grid.places())
            brook = self.brooks[ford.name]
            brook, way = (_finely(line[np.hypot(line[:, X] - ford.x, line[:, Z] - ford.z) < 16.0]) for line in (brook, path.line))
            away, nearest = cKDTree(brook[:, :2]).query(np.stack([x, z], axis=-1))
            aside = cKDTree(way[:, :2]).query(np.stack([x, z], axis=-1))[0]
            points = brook
            along = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(brook[:, :2], axis=0).T))])
            along -= along[np.hypot(brook[:, X] - ford.x, brook[:, Z] - ford.z).argmin()]
            brook, along = brook[nearest], along[nearest]
            bed = brook[..., streams.LEVEL] - brook[..., streams.DEPTH]
            bed = np.where(along > 0.0, np.maximum(bed, ford.level - ford.depth - FILLED[2] * along), bed)
            much = (1.0 - smoothstep((aside - path.line[0, WIDTH] / 2) / FILLED[0])) * (away <= brook[..., streams.WIDTH] / 2 + FILLED[1])
            before = ground[part].copy()
            ground[part] += (much * np.maximum(bed - ground[part], 0.0)).astype(ground.dtype)
            # Nowhere up to the surface of the water.
            rows, columns, level = (points[:, 1] - z[0, 0]) / grid.pixel, (points[:, 0] - x[0, 0]) / grid.pixel, points[:, streams.LEVEL] - UNDER
            inside = (np.minimum(rows, columns) >= 0) & (rows < x.shape[0] - 1) & (columns < x.shape[1] - 1)
            for _ in range(20):
                over = np.where(inside, streams.heights_at(ground[part].astype(np.float64), rows, columns, True) - level, 0.0)
                if over.max(initial=0.0) <= 0.0:
                    break
                for k in np.flatnonzero(over > 0.0):
                    corners = np.s_[int(rows[k]):int(rows[k]) + 2, int(columns[k]):int(columns[k]) + 2]
                    ground[part][corners] = np.maximum(ground[part][corners] - over[k], np.minimum(before[corners], ground[part][corners]))

    def _ease(self, path, ground, grid, keep):
        """Smooths the few places where a path is still steep, as between the two legs of a sharp turn."""
        rows, columns = (np.rint((path.line[:, k] - first) / grid.pixel).astype(int) for k, first in ((Z, grid.z0), (X, grid.x0)))
        for _ in range(8):
            south, east = np.gradient(ground, grid.pixel)
            steep = np.zeros(ground.shape, bool)
            steep[rows, columns] = np.hypot(south, east)[rows, columns] > EASE
            if not steep.any():
                return
            ground += ndimage.binary_dilation(steep, iterations=2) * keep * (ndimage.uniform_filter(ground, 3, mode="nearest") - ground)

    def _rough(self, grid):
        """How much steeper the banks of a path are at each place, for they are rock."""
        x, z = grid.places()
        return np.exp(0.5 * noise.fractal(x, z, self.world.seed, "climbs_banks", 22.0, 3)).astype(np.float32)


def _finely(line):
    """The points of a [line] and three more between each two."""
    at = np.arange(0.0, len(line) - 0.875, 0.25)
    return np.stack([np.interp(at, np.arange(len(line)), column) for column in line.T], axis=1)


def fall_of(brook):
    """How steep a brook comes down at each of its points, as a tangent, over some 6 m."""
    level = np.pad(brook[:, streams.LEVEL], 2, mode="edge")
    return (level[:-4] - level[4:]) / (4 * streams.STEP)


class _Cells:
    """What it costs to go from each cell of a window to the next, on foot."""

    def __init__(self, climbs, grid, ground, ends):
        every = round(CELL / grid.pixel)
        self.grid = cells = grids.Grid(grid.x0, grid.z0, CELL, (grid.count - 1) // every + 1)
        self.height = np.ascontiguousarray(ndimage.uniform_filter(ground, every + 1, mode="nearest")[::every, ::every], np.float32)
        x, z = cells.places()
        south, east = np.gradient(ndimage.gaussian_filter(self.height, 0.7), CELL)
        steep = 1.0 + (np.hypot(south, east) / ACROSS) ** 2
        cost = steep.copy()
        for length, octaves, much in roads.WANDERS:
            cost *= np.exp(much * noise.fractal(x, z, climbs.world.seed, f"climbs_{length:g}", length, octaves))
        blocked = ~climbs.waters.land(cells)
        for _, inside in climbs.waters.lakes_at(cells):
            blocked |= inside > 0
        blocked = ndimage.binary_dilation(blocked, iterations=round(roads.SHORE / CELL)) if blocked.any() else blocked
        at = np.stack([x, z], axis=-1)
        for site in climbs.world.layout.get("settlements", []):
            blocked |= roads.is_in(site, at, roads.CLEAR if site["kind"] in ("grove", "camp") else 4.0)
        for mouth in roads._caves():
            blocked |= np.hypot(x - mouth[0], z - mouth[1]) < roads.CLEAR
        lines = [line[:, [X, Z, courses.WIDTH]] for line in climbs.waters.rivers.values()] + [line[:, [X, Z, streams.WIDTH]] for line in climbs.brooks]
        self.water = np.zeros(cells.shape, np.float32)
        half = cells.count * CELL
        falls = [np.zeros(len(line)) for line in climbs.waters.rivers.values()] + [ndimage.minimum_filter1d(fall_of(line), 13, mode="nearest") for line in climbs.brooks]
        lines_and_falls = [np.column_stack([line, fall]) for line, fall in zip(lines, falls)]
        points = np.concatenate([line[(line[:, 0] > cells.x0 - 50) & (line[:, 0] < cells.x0 + half + 50) & (line[:, 1] > cells.z0 - 50) & (line[:, 1] < cells.z0 + half + 50)]
                                 for line in lines_and_falls] or [np.zeros((0, 4))])
        if len(points):
            away, nearest = cKDTree(points[:, :2]).query(at)
            wide = points[nearest, 2]
            # The band of a brook is some 12 m wide, so half of what it costs for each cell.
            band = away <= wide / 2 + 5.0
            falls = 1.0 + (points[nearest, 3] / STEEP_BROOK) ** 2
            self.water[band] = ((OVER_WATER[0] + OVER_WATER[1] * wide) * CELL / (wide + 10.0) * steep * falls)[band]
            cost[away - wide / 2 <= BY_WATER[0]] *= BY_WATER[1]
        springs = np.array([line[0, :2] for line in lines] or np.zeros((0, 2)))
        if len(springs):
            blocked |= cKDTree(springs).query(at, distance_upper_bound=roads.SPRING)[0] < np.inf
        # Beside a road, but where it ends, a path would only get in its way.
        for road in climbs.network.roads:
            if road.surface != SURFACE:
                blocked |= cKDTree(road.line[:, :2]).query(at, distance_upper_bound=14.0)[0] < np.inf
        for path in climbs.paths:
            cost[cKDTree(path.line[:, :2]).query(at, distance_upper_bound=22.0)[0] < np.inf] *= 3.0
        for end in ends:
            if end is not None:
                blocked &= np.hypot(x - end[0][0], z - end[0][1]) > 30.0
        self.cost, self.blocked = cost.astype(np.float32), blocked

    def cell_at(self, point):
        return round((point[1] - self.grid.z0) / CELL) * self.grid.count + round((point[0] - self.grid.x0) / CELL)

    def place(self, cell):
        return self.grid.x0 + (cell % self.grid.count) * CELL, self.grid.z0 + (cell // self.grid.count) * CELL

    def way(self, start, goal, going):
        """(The cells of the cheapest way from one cell to another, in which of the sixteen ways it comes there), where it sets out
        [going] some way, or -1 for any."""
        back, last = _spread(self.height, self.cost, self.blocked, self.water, start, goal, going, CELL, (ALONG, MOST), TURN)
        if last < 0:
            return None, -1
        way, state = [], last
        while state >= 0:
            way.append(int(state // 16))
            state = back[state]
        return way[::-1], int(last % 16)


# How far each of roads._WAYS points round, in sixteenths of a circle.
_ROUND = np.rint(np.arctan2(roads._WAYS[:, 0], roads._WAYS[:, 1]) / (np.pi / 8)).astype(np.int64) % 16


@njit(cache=True)
def _spread(height, cost, blocked, water, start, goal, going, pixel, slope, turn, _WAYS=roads._WAYS, _ROUND=_ROUND):
    """The cheapest way from the cell [start] to the cell [goal], where each turn costs something too. A state is a cell and the way by
    which one came there: (the state before each, the last one or -1)."""
    n, m = height.shape
    far, back = np.full(n * m * 16, np.inf), np.full(n * m * 16, -1, np.int64)
    done = np.zeros(n * m * 16, np.bool_)
    heap = [(0.0, np.int64(0))]
    heap.pop()
    for k in range(16):
        if going < 0 or k == going:
            far[start * 16 + k] = 0.0
            heap.append((0.0, np.int64(start * 16 + k)))
    free = going < 0
    heapq.heapify(heap)
    while heap:
        here, state = heapq.heappop(heap)
        if done[state]:
            continue
        done[state] = True
        cell, came = state // 16, state % 16
        if cell == goal:
            return back, state
        r, c = cell // m, cell % m
        for k in range(16):
            dr, dc = _WAYS[k]
            rr, cc = r + dr, c + dc
            if rr < 0 or cc < 0 or rr >= n or cc >= m:
                continue
            other = rr * m + cc
            if done[other * 16 + k] or blocked[rr, cc]:
                continue
            round_ = abs(_ROUND[k] - _ROUND[came])
            round_ = min(round_, 16 - round_) / 8.0  # 1 is right back
            if round_ > 0.9 and not (free and cell == start):
                continue
            length = np.sqrt(dr * dr + dc * dc) * pixel
            rise = abs(height[rr, cc] - height[r, c]) / length
            if rise > slope[1]:
                continue
            there = 0.5 * (cost[r, c] + cost[rr, cc]) * (1.0 + (rise / slope[0]) ** 2) * length + 0.5 * (water[r, c] + water[rr, cc])
            if not (free and cell == start):
                there += turn[0] * (round_ / 0.25) if round_ <= 0.25 else turn[0] + (turn[1] - turn[0]) * (round_ - 0.25) / 0.75
            there += here
            if there < far[other * 16 + k]:
                far[other * 16 + k] = there
                back[other * 16 + k] = state
                heapq.heappush(heap, (there, np.int64(other * 16 + k)))
    return back, np.int64(-1)


@njit(cache=True)
def _bound(least, most, nearest, level, line, x0, z0, pixel, reach, rough):
    """How low and how high the ground can be beside a path: as roads._bound(), with banks of rock; and how far the side of the [nearest]
    path is from there, and its [level]."""
    n, m = least.shape
    for i in range(len(line) - 1):
        a, b = line[i], line[i + 1]
        c0 = max(int(np.floor((min(a[0], b[0]) - reach - x0) / pixel)), 0)
        c1 = min(int(np.ceil((max(a[0], b[0]) + reach - x0) / pixel)) + 1, m)
        r0 = max(int(np.floor((min(a[1], b[1]) - reach - z0) / pixel)), 0)
        r1 = min(int(np.ceil((max(a[1], b[1]) + reach - z0) / pixel)) + 1, n)
        dx, dz = b[0] - a[0], b[1] - a[1]
        length = dx * dx + dz * dz
        for r in range(r0, r1):
            for c in range(c0, c1):
                x, z = x0 + c * pixel - a[0], z0 + r * pixel - a[1]
                t = min(max((x * dx + z * dz) / length, 0.0), 1.0) if length > 0 else 0.0
                away = np.hypot(x - t * dx, z - t * dz)
                if away > reach:
                    continue
                height = a[2] + t * (b[2] - a[2])
                beside = max(away - a[3] / 2 - PLATFORM, 0.0)
                if away - a[3] / 2 < nearest[r, c]:
                    nearest[r, c], level[r, c] = away - a[3] / 2, height
                more = STEEPER * beside * beside
                least[r, c] = max(least[r, c], height - FILL * beside - more)
                most[r, c] = min(most[r, c], height + CUT * rough[r, c] * beside + more)

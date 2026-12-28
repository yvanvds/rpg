"""The roads between the settlements (#382; docs/design/world-building.md, "The roads"): build_ground.py
lays them on the finished ground, with its rivers and brooks, and levels it below them.

- **Which there are**: every city and town is joined to its neighbours, unless it is nearly as near by the
  roads there are already. Camps get a track, and groves of dryads a path. A grove of fairies gets nothing. What the
  layout says of a road (road_plan.py) comes first.
- **Where they run**: the cheapest way over the land, 8 m by 8 m, by its slope, its biome and its
  water. A road that is there already is cheaper, so that they join. No way leads through a lake, a grove or
  another settlement, and one crosses a river as nearly square as it can.
- **What they are**: a main road is one that the way between two cities takes. The peoples at its ends say what lies
  on it: cobbles between a city of humans and the towns round it, a trail in the land of the elves, and earth elsewhere.
- **How high they lie**: as the land, smoothed, but never steeper than data/world/roads.json allows. They come
  down to the water at a ford, and stay above it at a bridge.
- **The ground** is made level across them, and goes over into that beside them in low banks. Beside water it stays as it is.

All of it is done for the whole continent at once, so it does not know of any tiles.
"""

import heapq
import json
import os

import numpy as np
from numba import njit
from scipy import ndimage
from scipy.spatial import cKDTree

import courses
import grids
import noise
import runoff
import settlements as places
import streams
import terrain

SETTINGS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "world", "roads.json")
CAVES = os.path.join(os.path.dirname(SETTINGS), "caves.json")
COLUMNS = ["x", "z", "height", "width"]
X, Z, HEIGHT, WIDTH = range(4)
IMPORTANCE = ["main", "lesser", "track", "path"]
# Half of a road's width four times over (paint.py's NO_ROAD) has to reach from one vertex to the next, 2.83 m askew.
NARROWEST = 1.45
SURFACES = ["cobbles", "earth", "trail", "track", "deer_path", "mountain_path"]
NOT_OF_GNOMES = ("track", "deer_path", "mountain_path")  # as wide for them as for anyone
KEYS = {"detour", "through", "slope", "steepest", "width", "gnome_width", "cobbled", "ford"}

CELL = 8.0  # metres: of the grid on which the ways are sought
STEP = 2.0  # metres between the points of a road
NEIGHBOURS = 8  # how many of the nearest settlements one can have a road to
TOO_STEEP = 0.45  # tangent: no way goes up a slope like that, over CELL metres
WANDERS = ((420.0, 2, 0.5), (120.0, 2, 0.35))  # the noise that makes a way dearer here and cheaper there: metres long, octaves, how much
USED, BESIDE = 0.35, (1.7, 4)  # what a way costs where there is a road, and right beside one, within so many cells
SHORE = 20.0  # metres from a lake or the sea that a road keeps
TO_RIVER = 20.0  # metres past the river at the edge of a settlement, up to which a road to it goes
SPRING = 13.0  # and from where a river or a brook begins
CLEAR = 45.0  # and from a grove, a camp and the mouth of a cave
BY_TOWN = (60.0, 2.5)  # metres round a settlement that it doesn't go to, and what a metre costs there
# What it costs to cross a river: metres of way for each, and more for each metre that it is wide; and so many times more
# along it than square to it. The same for a brook.
OVER_RIVER, OVER_BROOK, ALONG = (150.0, 14.0), (22.0, 8.0), 9.0
BY_RIVER = (30.0, 1.5)  # metres beside a river, and what a metre costs there
BAND = 5.0  # metres that the band in which one pays for it is wider than the water, at each side
SMOOTH = 13.0  # metres over which the corners of the grid are smoothed out of the line
UNEVEN = 14.0  # and the unevenness of the ground out of its height
STRAIGHT, TURNS = 6.0, 34.0  # metres beside the water that a road goes straight on to it, and over which it turns to that
KEEP_BROOK, KEEP_RIVER, KEEP_OVER = 2.4, 1.0, 3.5  # metres beside a brook, and past the banks of a river, that the ground stays as it is; and goes over
FORD_AT = 0.3  # metres above the water that a road comes down to beside a ford, at most
DECK = (0.7, 0.05, 2.2)  # metres that a bridge is above the water: at least, more for each metre that it is wide, and at most
NEVER_FORD = 0.7  # metres above the water beside it that a road is too high for a ford
PLATFORM = 1.5  # metres beside a road that are as level as it is, or the 2 m grid would tilt it
CUT, FILL, STEEPER = 0.62, 0.45, 0.02  # tangents of the banks above and below it, and how much steeper they get with each metre
REACH = 40.0  # metres beside a road up to which its banks may go
ANGLE = 0.6  # how square a crossing should be: the sine of its angle to the water


class SettingsError(ValueError):
    pass


def read_settings(path=SETTINGS):
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
    found = set(settings) - {"_comment"}
    if found != KEYS:
        raise SettingsError(f"it must have {', '.join(sorted(KEYS))}; look at {', '.join(sorted(found ^ KEYS))}")
    if set(settings["through"]) != set(terrain.BIOMES[2:]):
        raise SettingsError(f"\"through\" must have {', '.join(terrain.BIOMES[2:])}, each once")
    if set(settings["steepest"]) != set(IMPORTANCE) or set(settings["ford"]) != set(IMPORTANCE):
        raise SettingsError(f"\"steepest\" and \"ford\" must have {', '.join(IMPORTANCE)}, each once")
    if set(settings["width"]) != set(SURFACES):
        raise SettingsError(f"\"width\" must have {', '.join(SURFACES)}, each once")
    if min(wide * (settings["gnome_width"] if surface not in NOT_OF_GNOMES else 1.0) for surface, each in settings["width"].items() for wide in each.values()) < NARROWEST:
        raise SettingsError(f"no road can be narrower than {NARROWEST:g} m, those of gnomes too: the vertices could not say where it is")
    return settings


def stones_beside(found, folder, clear=0.4):
    """Those of the stones [found], as torrents.py has them, that do not lie on a road of the ground in [folder]."""
    lines = [line for _, line in read(folder)]
    if not lines or not len(found):
        return found
    points = np.concatenate(lines)
    away, nearest = cKDTree(points[:, :2]).query(found[:, [3, 11]])
    return found[away > points[nearest, WIDTH] / 2 + clear]


def read(folder):
    """The roads that build_ground.py wrote into [folder]: [(what roads.json says of one, its points of roads.npy)]."""
    with open(os.path.join(folder, "roads.json"), encoding="utf-8") as f:
        facts = json.load(f)
    points = np.load(os.path.join(folder, "roads.npy")).astype(np.float64)
    return [(road, points[road["first"]:road["first"] + road["count"]]) for road in facts["roads"]]


class Road:
    """A stretch of road without a fork: its [line], an array of COLUMNS, that runs between two of the [ends]: the id of a
    settlement, or a number for a fork. [joins] are the pairs of settlements whose way it is part of."""

    def __init__(self, line, ends, joins):
        self.line, self.ends, self.joins = line, ends, joins
        self.importance, self.surface, self.crossings = "lesser", "earth", []
        self.id, self.name = "", ""  # Only those of climbs.py have them.

    def length(self):
        return float(np.hypot(*np.diff(self.line[:, :2], axis=0).T).sum())

    def split(self, index, fork):
        """Ends at the [index]-th of its points, where the [fork] is, and returns the rest of it as a road of its own."""
        rest = Road(self.line[index:], [fork, self.ends[1]], self.joins)
        rest.importance, rest.surface, rest.id, rest.name = self.importance, self.surface, self.id, self.name
        crossings, self.crossings = self.crossings, []
        for cross in crossings:
            # By where it is: how far along the road that was may be from before the road was laid.
            here = int(np.hypot(self.line[:, X] - cross.x, self.line[:, Z] - cross.z).argmin())
            cross.at = (here if here <= index else here - index) * STEP
            (self if here <= index else rest).crossings.append(cross)
        self.line, self.ends = self.line[:index + 1], [self.ends[0], fork]
        return rest


class Roads:
    def __init__(self, world, rivers, brooks, settings, grid, ground):
        """On [ground], the heights of the whole world at [grid] (they are changed), with the Waters [rivers] and the lines
        of the [brooks] in it."""
        self.world, self.settings, self.grid, self.ground, self.waters = world, settings, grid, ground, rivers
        self.places = world.layout.get("settlements", [])
        self.plan = world.layout.get("roads", [])
        self.roads, self.by_ship, self.ways = [], [], {}
        self.flats = []  # what climbs.py pressed level: the id and the line of each
        self.brooks = [line for line in brooks if len(line) > 1]
        if not self.places:
            return
        self.cells = _Cells(world, rivers, self.brooks, settings, grid, ground, self.places)
        self._join()
        self._cut_in_stretches()
        # One settlement by itself has none.
        if not self.roads:
            return
        self._decide_what_they_are()
        self._cross()
        self._set_heights()
        self._shape()

    # -- Which there are -----------------------------------------------------------

    def _planned(self, one, other=None):
        """What the layout says of a road between two settlements, or of any road to one."""
        ends = {one, other} if other else {one}
        return next((road for road in self.plan if set(road["between"]) == ends), {})

    def _join(self):
        """Finds the ways between the settlements: self.ways, by the pair, each a list of cells."""
        towns = [i for i, place in enumerate(self.places) if place["kind"] in ("city", "town")]
        ids = [place["id"] for place in self.places]
        near = {}
        for i in towns:
            for j, cost in self.cells.neighbours(i, towns, NEIGHBOURS).items():
                pair = min(i, j), max(i, j)
                near[pair] = min(cost, near.get(pair, np.inf))
        for pair in [pair for pair in near if self._planned(ids[pair[0]], ids[pair[1]]).get("never")]:
            del near[pair]
        must = {tuple(sorted(ids.index(end) for end in road["between"])) for road in self.plan if len(road["between"]) == 2 and not road.get("never")}
        never = {ids.index(road["between"][0]) for road in self.plan if len(road["between"]) == 1}
        near = {pair: cost for pair, cost in near.items() if not never & set(pair)}
        chosen, joined = [], {i: {} for i in range(len(ids))}

        def add(pair, cost):
            chosen.append(pair)
            joined[pair[0]][pair[1]] = joined[pair[1]][pair[0]] = cost

        for pair in sorted(must):
            add(pair, near.get(pair, 0.0))
        for cost, pair in sorted((cost, pair) for pair, cost in near.items() if pair not in must):
            if _far(joined, *pair) > self.settings["detour"] * cost:
                add(pair, cost)
        # The ways between cities first: the others join those.
        cities = [i for i in towns if self.places[i]["kind"] == "city"]
        between = {pair for one in cities for other in cities if one < other for pair in _steps(joined, one, other)}
        order = sorted(chosen, key=lambda pair: (pair not in between, joined[pair[0]][pair[1]], pair))
        for pair in order:
            way = self.cells.way(*pair, self._planned(ids[pair[0]], ids[pair[1]]).get("through", []))
            if way is not None:
                self.ways[pair] = way
        self.between_cities = between
        most = max((_reached(joined, i) for i in towns), key=len, default=set())
        self.by_ship = sorted(ids[i] for i in towns if i not in most)
        for kind in ("camp", "grove"):
            for i, place in enumerate(self.places):
                if place["kind"] == kind and "fairy" not in place["people"] and not self._planned(ids[i]).get("never"):
                    way = self.cells.way(i, None, [])
                    if way is not None:
                        self.ways[(i, None)] = way

    def _cut_in_stretches(self):
        """Puts all ways together, and cuts them where they fork: self.roads."""
        joins = {}
        for pair, way in self.ways.items():
            for a, b in zip(way, way[1:]):
                joins.setdefault((min(a, b), max(a, b)), set()).add(pair)
        beside = {}
        for a, b in joins:
            beside.setdefault(a, []).append(b)
            beside.setdefault(b, []).append(a)

        def is_end(cell):
            around = beside[cell]
            return len(around) != 2 or joins[_pair(cell, around[0])] != joins[_pair(cell, around[1])]

        done = set()
        for start in sorted(cell for cell in beside if is_end(cell)):
            for after in sorted(beside[start]):
                if _pair(start, after) in done:
                    continue
                way = [start, after]
                done.add(_pair(start, after))
                while not is_end(way[-1]):
                    way.append(next(cell for cell in beside[way[-1]] if cell != way[-2]))
                    done.add(_pair(way[-2], way[-1]))
                line = self._line_of(way)
                self.roads.append(Road(line, [start, way[-1]], joins[_pair(start, after)]))
        self._end_at_settlements()

    def _line_of(self, way):
        x, z = self.cells.place(np.array(way))
        line = _resampled(np.column_stack([x, z, np.zeros(len(way)), np.ones(len(way))]).astype(float))
        # A short one keeps more of its bends, for its ends stay where they are.
        return _smooth_line(line, min(SMOOTH, len(line) * STEP / 8.0))

    def _end_at_settlements(self):
        """Cuts off what lies in the footprint of a settlement, but for a river at its edge, which the road crosses, and names the ends that lie at one."""
        kept = []
        rivers = np.concatenate([_resampled(line[:, [courses.X, courses.Z, courses.WIDTH]]) for line in self.waters.rivers.values()] or [np.full((1, 3), np.inf)])
        of_rivers = cKDTree(rivers[:, :2]) if np.isfinite(rivers).all() else None
        for road in self.roads:
            inside = np.full(len(road.line), -1)
            for i, place in enumerate(self.places):
                if place["kind"] != "grove" or "fairy" not in place["people"]:
                    inside[is_in(place, road.line[:, :2])] = i
            out = np.flatnonzero(inside < 0)
            if len(out) < 4:
                continue
            first, last = out[0], out[-1]
            # The cell where it ends knows it too, when that lies right on the edge.
            owners = [self.cells.owner.flat[end] for end in road.ends]
            road.ends = [self.places[owner]["id"] if owner >= 0 else end for owner, end in zip(owners, road.ends)]
            road.ends = [self.places[inside[first - 1]]["id"] if first > 0 else road.ends[0],
                         self.places[inside[last + 1]]["id"] if last < len(inside) - 1 else road.ends[1]]
            road.line = road.line[first:last + 1]
            for end in (0, 1):
                if of_rivers and isinstance(road.ends[end], str):
                    line = road.line if end else road.line[::-1]
                    line = _over(line, of_rivers, rivers)
                    road.line = line if end else line[::-1]
            kept.append(road)
        self.roads = kept

    # -- What they are ---------------------------------------------------------------

    def _decide_what_they_are(self):
        for road in self.roads:
            real = [pair for pair in road.joins if pair[1] is not None]
            if real:
                road.importance = "main" if any(pair in self.between_cities for pair in real) else "lesser"
                kinds = [self._surface_between(self.places[a], self.places[b]) for a, b in real]
                # A road that serves more goes by the best of them.
                road.surface = min(kinds, key=SURFACES.index)
                narrow = all("gnome" == self.places[i]["people"][0] for i in {end for pair in real for end in pair[:1]} | {end for pair in real for end in pair[1:]}) \
                    or any(self.places[end]["people"][0] == "gnome" for pair in real for end in pair) and len(real) == 1
            else:
                camp = any(self.places[pair[0]]["kind"] == "camp" for pair in road.joins)
                road.importance, road.surface, narrow = ("track", "track", False) if camp else ("path", "deer_path", False)
            road.line[:, WIDTH] = self.settings["width"][road.surface][road.importance] * (self.settings["gnome_width"] if narrow else 1.0)

    def _surface_between(self, one, other):
        if "elf" in (one["people"][0], other["people"][0]) and not any(place["kind"] == "city" and "human" in place["people"] for place in (one, other)):
            return "trail"
        far = np.hypot(one["at"][0] - other["at"][0], one["at"][1] - other["at"][1])
        near_city = any(place["kind"] == "city" and "human" in place["people"] for place in (one, other))
        return "cobbles" if near_city and far <= self.settings["cobbled"] else "earth"

    # -- Over the water ----------------------------------------------------------------

    def _cross(self):
        """Turns the roads square to the water that they cross, and finds the places."""
        water = _Water(self.world, self.waters, self.brooks)
        for road in self.roads:
            for _ in range(2):
                found = water.crossed_by(road.line)
                if not found:
                    break
                road.line = _square(road.line, found)
            road.crossings = [_Crossing(road, *cross) for cross in water.crossed_by(road.line)]

    def _set_heights(self):
        """How high each road lies at each of its points."""
        chain = _Chain(self.roads, self.settings["steepest"])
        ground = heights_at(self.ground, self.grid, chain.x, chain.z)
        chain.ground = ground
        level = np.concatenate([_smooth(ground[part], UNEVEN) for part in chain.parts])
        fixed = np.full(len(level), np.nan)
        for road, part in zip(self.roads, chain.parts):
            for cross in road.crossings:
                cross.set_level(self.settings, road, part, ground, fixed)
        chain.set(level, fixed)
        for road, part in zip(self.roads, chain.parts):
            road.line[:, HEIGHT] = chain.level[part]
            for cross in road.crossings:
                cross.settle(road)

    def _shape(self):
        """Makes the ground level across the roads."""
        shaped = [road.line for road in self.roads if road.surface != "deer_path"]
        if not shaped:
            return
        points = np.concatenate(shaped)
        least, most = np.full(self.ground.shape, -np.inf, np.float32), np.full(self.ground.shape, np.inf, np.float32)
        for line in shaped:
            _bound(least, most, line, self.grid.x0, self.grid.z0, self.grid.pixel)
        keep = np.ones(self.ground.shape, np.float32)
        near = cKDTree(points[:, :2])
        for line, more in self._all_water():
            here = near.query(line[:, :2], distance_upper_bound=REACH + 80.0)[0] < np.inf
            _keep_off(keep, line[here], more, KEEP_OVER, self.grid.x0, self.grid.z0, self.grid.pixel)
        _lay(self.ground, least, most, keep)

    def _all_water(self):
        """The lines of all running water: (x, z and how far to either side of it the ground stays as it is, how much more)."""
        for river in self.waters.describe()["rivers"]:
            line = np.array(river["points"])
            yield np.column_stack([line[:, :2], line[:, -1]]), KEEP_RIVER
        for line in self.brooks:
            yield np.column_stack([line[:, :2], line[:, streams.WIDTH] / 2]), KEEP_BROOK

    # -- What is known of them -----------------------------------------------------------

    def points(self):
        """What roads.npy holds: the points of all of them, one after another."""
        return np.round(np.concatenate([road.line for road in self.roads] or [np.zeros((0, len(COLUMNS)))]), 3).astype("<f4")

    def describe(self):
        """What roads.json says of them. Their points are [count] rows of roads.npy from [first] on."""
        found, first, forks = [], 0, {}
        # Those where a way into the mountains leaves a road (climbs.py) come last: the others keep their numbers.
        for end in sorted((end for road in self.roads for end in road.ends if not isinstance(end, str)), key=lambda end: isinstance(end, tuple)):
            forks.setdefault(end, f"fork_{len(forks) + 1}")

        def name_of(end):
            return end if isinstance(end, str) else forks[end]

        for number, road in enumerate(self.roads, 1):
            found.append({"id": road.id or f"road_{number}", **({"name": road.name} if road.name else {}), "from": name_of(road.ends[0]), "to": name_of(road.ends[1]),
                          "importance": road.importance, "surface": road.surface, "width": round(float(road.line[0, WIDTH]), 2),
                          "length": round(road.length(), 1), "first": first, "count": len(road.line),
                          "crossings": [cross.describe() for cross in road.crossings]})
            first += len(road.line)
        return {"columns": COLUMNS, "steepest": self.settings["steepest"], "by_ship": self.by_ship, "roads": found, **({"flats": self.flats} if self.flats else {}),
                "settlements": [[place["id"], *place["at"]] for place in self.places]}


# -- The ways -------------------------------------------------------------------------


class _Cells:
    """What it costs to go from each cell of CELL metres to the next."""

    def __init__(self, world, rivers, brooks, settings, grid, ground, sites):
        self.sites, every = sites, round(CELL / grid.pixel)
        self.grid = cells = grids.Grid(grid.x0, grid.z0, CELL, (grid.count - 1) // every + 1)
        smooth = ndimage.uniform_filter(ground, every + 1, mode="nearest")[::every, ::every]
        self.height = np.ascontiguousarray(smooth, np.float32)
        x, z = cells.places()
        coarse = grids.over_world(world.layout["size"], world.pixel)
        cost = np.array([1.0, 1.0, *(settings["through"][name] for name in terrain.BIOMES[2:])])[world.biome]
        cost = grids.Layer(coarse, ndimage.gaussian_filter(cost, 1.0)).at(cells, 1).astype(np.float64)
        for length, octaves, much in WANDERS:
            cost *= np.exp(much * noise.fractal(x, z, world.seed, f"roads_{length:g}", length, octaves))
        south, east = np.gradient(ndimage.gaussian_filter(self.height, 1.0), CELL)
        cost *= 1.0 + (np.hypot(south, east) / settings["slope"]["across"]) ** 2
        blocked = ~rivers.land(cells)
        for _, inside in rivers.lakes_at(cells):
            blocked |= inside > 0
        blocked = ndimage.distance_transform_edt(~blocked) * CELL <= SHORE
        # A river ends in the sea or a lake; so does the band round it, which one can cross.
        self.owner = np.full(cells.shape, -1, np.int32)
        self.shut = np.zeros(cells.shape, bool)
        for i, site in enumerate(sites):
            mask = is_in(site, np.stack([x, z], axis=-1))
            around = is_in(site, np.stack([x, z], axis=-1), CLEAR if site["kind"] in ("grove", "camp") else BY_TOWN[0])
            self.owner[mask] = i
            if site["kind"] == "grove" and "fairy" in site["people"]:
                blocked |= around
            elif site["kind"] in ("grove", "camp"):
                self.shut |= around
            else:
                cost[around & ~mask] *= BY_TOWN[1]
        for mouth in _caves():
            blocked |= np.hypot(x - mouth[0], z - mouth[1]) < CLEAR
        self.water, self.along_x, self.along_z = np.zeros((3, *cells.shape), np.float32)
        for line in rivers.rivers.values():
            self._lay_water(line[:, :2], line[:, courses.WIDTH], OVER_RIVER)
            away = _to_line(line, cells, BY_RIVER[0] + line[:, courses.WIDTH].max())
            cost[away - line[:, courses.WIDTH].max() / 2 < BY_RIVER[0]] *= BY_RIVER[1]
        for line in brooks:
            self._lay_water(line[:, :2], line[:, streams.WIDTH], OVER_BROOK)
        springs = [line[0, :2] for line in [*rivers.rivers.values(), *brooks]]
        if springs:
            blocked |= cKDTree(springs).query(np.stack([x, z], axis=-1), distance_upper_bound=SPRING)[0] < np.inf
        # The settlement itself is always open, wherever it stands.
        blocked[self.owner >= 0] &= np.array([site["kind"] == "grove" and "fairy" in site["people"] for site in sites])[self.owner[self.owner >= 0]]
        self.cost, self.blocked = cost.astype(np.float32), blocked
        self.slope = settings["slope"]["along"]
        self.used = np.zeros(cells.shape, np.uint32)
        self.beside = np.zeros(cells.shape, np.uint8)

    def _lay_water(self, places_of, width, over):
        """The band along a line of water: what it costs to cross it there, and which way it runs."""
        way = np.gradient(places_of, axis=0)
        way /= np.maximum(np.hypot(*way.T), 1e-9)[:, None]
        line = np.column_stack([places_of, width, way])
        reach = width.max() / 2 + BAND
        if not runoff.is_near(line, self.grid.x0, self.grid.z0, CELL, self.grid.count, reach):
            return
        c0, r0 = np.maximum(((places_of.min(axis=0) - reach - [self.grid.x0, self.grid.z0]) // CELL).astype(int), 0)
        c1, r1 = np.minimum(((places_of.max(axis=0) + reach - [self.grid.x0, self.grid.z0]) // CELL).astype(int) + 2, self.grid.count)
        side = max(c1 - c0, r1 - r0)
        away, values = runoff.along_line(line, float(self.grid.x0 + c0 * CELL), float(self.grid.z0 + r0 * CELL), CELL, int(side), float(reach))
        away, values = away[:r1 - r0, :c1 - c0], values[:r1 - r0, :c1 - c0]
        part = np.s_[r0:r1, c0:c1]
        wide = values[..., 0]
        band = away <= wide / 2 + BAND
        much = (over[0] + over[1] * wide) / (wide + 2 * BAND)
        more = band & (much > self.water[part])
        for layer, new in ((self.water, much), (self.along_x, values[..., 1]), (self.along_z, values[..., 2])):
            layer[part] = np.where(more, new, layer[part])

    def place(self, cell):
        return self.grid.x0 + (cell % self.grid.count) * CELL, self.grid.z0 + (cell // self.grid.count) * CELL

    def _go(self, starts, goal, shut, stop_at):
        return _spread(self.height, self.cost, self.blocked | shut, self.water, self.along_x, self.along_z, self.used, self.beside, starts, goal, CELL, self.slope, stop_at)

    def _others(self, *mine):
        """What is closed to a way that goes to none but [mine]: the other settlements, camps and groves."""
        shut = self.shut | (self.owner >= 0)
        for i in mine:
            if i is not None:
                x, z = self.grid.places()
                shut &= ~is_in(self.sites[i], np.stack([x, z], axis=-1), CLEAR if self.sites[i]["kind"] in ("grove", "camp") else 0.0)
        return shut

    def neighbours(self, i, towns, most):
        """The settlements that one comes to first from the [i]-th, not through another: which -> what it costs."""
        goal = np.where(np.isin(self.owner, towns) & (self.owner != i), self.owner, -1).astype(np.int32)
        starts = np.flatnonzero(self.owner.ravel() == i)
        _, _, ends, costs = self._go(starts, goal, self.shut, most)
        return {int(end): float(cost) for end, cost in zip(ends, costs)}

    def way(self, i, j, through):
        """The cells of the cheapest way from the [i]-th settlement to the [j]-th, or to any road; None if there is none."""
        shut, whole = self._others(i, j), []
        starts = np.flatnonzero(self.owner.ravel() == i)
        goals = [np.array([self._cell_at(point)]) for point in through]
        goals.append(np.flatnonzero(self.owner.ravel() == j) if j is not None else np.flatnonzero(self.used.ravel() > 0))
        for number, cells in enumerate(goals):
            goal = np.full(self.owner.shape, -1, np.int32)
            goal.flat[cells] = 1
            _, back, ends, _ = self._go(starts, goal, shut, 1)
            if not len(ends):
                return None
            way = [int(np.flatnonzero(goal.ravel() == 1)[0])] if len(cells) == 1 else [int(back[-1])]
            while back[way[-1]] >= 0:
                way.append(int(back[way[-1]]))
            whole += way[::-1][1 if whole else 0:]
            starts = np.array([whole[-1]])
        _mark_used(self.used, np.array(whole))
        self.beside = ndimage.binary_dilation(self.used > 0, iterations=BESIDE[1]).astype(np.uint8)
        return whole

    def _cell_at(self, point):
        return round((point[1] - self.grid.z0) / CELL) * self.grid.count + round((point[0] - self.grid.x0) / CELL)


# The sixteen ways from a cell: rows, columns.
_WAYS = np.array([(0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1),
                  (1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)])


@njit(cache=True)
def _spread(height, cost, blocked, water, along_x, along_z, used, beside, starts, goal, pixel, slope, stop_at):
    """The cheapest ways from the cells [starts] to all others, up to the first [stop_at] of the numbers in [goal] above -1,
    past which none goes: (what it costs to each cell; the cell before it, and last of all the cell where the last
    of them was reached; which numbers were; and what those cost)."""
    n, m = height.shape
    far, back = np.full(n * m, np.inf), np.full(n * m + 1, -1, np.int64)
    done = np.zeros(n * m, np.bool_)
    ends, costs = [0], [0.0]
    ends.pop(), costs.pop()
    heap = [(0.0, np.int64(0))]
    heap.pop()
    for cell in starts:
        far[cell] = 0.0
        heap.append((0.0, np.int64(cell)))
    heapq.heapify(heap)
    while heap:
        here, cell = heapq.heappop(heap)
        if done[cell]:
            continue
        done[cell] = True
        r, c = cell // m, cell % m
        if goal[r, c] >= 0:
            if goal[r, c] not in ends:
                ends.append(goal[r, c])
                costs.append(here)
                back[-1] = cell
                if len(ends) == stop_at:
                    break
            continue
        for k in range(16):
            dr, dc = _WAYS[k]
            rr, cc = r + dr, c + dc
            if rr < 0 or cc < 0 or rr >= n or cc >= m:
                continue
            other = rr * m + cc
            if done[other] or blocked[rr, cc]:
                continue
            length = np.sqrt(dr * dr + dc * dc)
            x, z = dc / length, dr / length
            length *= pixel
            share, wet = 0.5 * (cost[r, c] + cost[rr, cc]), 0.0
            count = 2
            cells = [(r, c), (rr, cc), (r, c), (r, c)]
            if k >= 8:
                # And the two that it passes between.
                hr, hc = dr // 2 if abs(dr) == 2 else 0, dc // 2 if abs(dc) == 2 else 0
                cells[2], cells[3] = (r + hr, c + hc), (rr - hr, cc - hc)
                count = 4
                if blocked[cells[2]] or blocked[cells[3]]:
                    continue
                share = 0.5 * share + 0.25 * (cost[cells[2]] + cost[cells[3]])
            for i in range(count):
                q = cells[i]
                if water[q] > 0:
                    along = x * along_x[q] + z * along_z[q]
                    wet += water[q] * (1.0 + ALONG * along * along) / count
            rise = abs(height[rr, cc] - height[r, c]) / length
            if rise > TOO_STEEP:
                continue
            there = share * (1.0 + (rise / slope) ** 2)
            if used[r, c] >> k & 1:
                there = USED * there
            else:
                there = there * (BESIDE[0] if beside[rr, cc] and beside[r, c] else 1.0) + wet
            there = here + there * length
            if there < far[other]:
                far[other] = there
                back[other] = cell
                heapq.heappush(heap, (there, np.int64(other)))
    return far, back, ends, costs


@njit(cache=True)
def _mark_used(used, way):
    """Notes in [used] which of the sixteen ways from each cell of [way] are road, both ways."""
    m = used.shape[1]
    for i in range(len(way) - 1):
        for a, b in ((way[i], way[i + 1]), (way[i + 1], way[i])):
            for k in range(16):
                if b // m - a // m == _WAYS[k][0] and b % m - a % m == _WAYS[k][1]:
                    used[a // m, a % m] |= np.uint32(1 << k)


def _pair(a, b):
    return min(a, b), max(a, b)


def _far(joined, start, end):
    """How far it is from one settlement to another by the roads that are [joined]."""
    return _walk(joined, start).get(end, (np.inf, None))[0]


def _reached(joined, start):
    return set(_walk(joined, start))


def _walk(joined, start):
    """What each settlement costs from [start], and which comes before it."""
    found, heap = {}, [(0.0, start, None)]
    while heap:
        cost, here, before = heapq.heappop(heap)
        if here in found:
            continue
        found[here] = cost, before
        for other, more in joined[here].items():
            if other not in found:
                heapq.heappush(heap, (cost + more, other, here))
    return found


def _steps(joined, one, other):
    """The pairs of neighbours by which one goes from a settlement to another."""
    found = _walk(joined, one)
    while other in found and found[other][1] is not None:
        yield _pair(other, found[other][1])
        other = found[other][1]


def is_in(place, at, more=0.0):
    """Whether places [x, z], in the last axis of [at], lie in the footprint of a settlement, or within [more] metres of it."""
    x, z = at[..., 0], at[..., 1]
    if "radius" in place:
        return (x - place["at"][0]) ** 2 + (z - place["at"][1]) ** 2 <= (place["radius"] + more) ** 2
    found = places.inside((x, z), place["outline"])
    if more:
        for (ax, az), (bx, bz) in places.sides(place["outline"]):
            dx, dz = bx - ax, bz - az
            t = np.clip(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz), 0.0, 1.0)
            found = found | (np.hypot(x - ax - t * dx, z - az - t * dz) <= more)
    return found


def _caves():
    """Where the mouths of the caves are: no road goes over them."""
    with open(CAVES, encoding="utf-8") as f:
        return [cave["mouth"] for cave in json.load(f)["caves"]]


def _to_line(line, grid, reach):
    return runoff.along_line(np.ascontiguousarray(line[:, :3]), float(grid.x0), float(grid.z0), float(grid.pixel), grid.count, float(reach))[0]


# -- Lines ----------------------------------------------------------------------------


def _resampled(line):
    along = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(line[:, :2], axis=0).T))])
    at = np.linspace(0.0, along[-1], max(int(np.ceil(along[-1] / STEP)), 1) + 1)
    return np.stack([np.interp(at, along, column) for column in line.T], axis=1)


def _smooth(values, metres):
    """[values], STEP apart, smoothed over that; its ends stay."""
    reach = min(int(3 * metres / STEP), len(values) - 1)
    if reach < 1:
        return values.copy()
    kernel = np.exp(-0.5 * (np.arange(-reach, reach + 1) * STEP / metres) ** 2)
    longer = np.concatenate([2 * values[0] - values[reach:0:-1], values, 2 * values[-1] - values[-2:-reach - 2:-1]])
    return np.convolve(longer, kernel / kernel.sum(), "valid")


def _smooth_line(line, metres):
    return _resampled(np.column_stack([_smooth(line[:, 0], metres), _smooth(line[:, 1], metres), line[:, 2:]]))


def _over(line, of_rivers, rivers):
    """[line], led on straight over the river in which it ends, if it does: [rivers] has x, z and the width of all, and [of_rivers] finds them."""
    away, i = of_rivers.query(line[-1, :2])
    if away > rivers[i, 2] / 2:
        return line
    # Square to it, and on as it went.
    way = rivers[min(i + 1, len(rivers) - 1), :2] - rivers[max(i - 1, 0), :2]
    way = np.array([-way[1], way[0]]) / max(np.hypot(*way), 1e-9)
    way *= 1.0 if way @ (line[-1, :2] - line[-min(10, len(line)), :2]) >= 0 else -1.0
    far = rivers[i, 2] / 2 + TO_RIVER + max((rivers[i, :2] - line[-1, :2]) @ way, -away)
    more = np.repeat(line[-1:], int(np.ceil(far / STEP)), axis=0)
    more[:, :2] += np.arange(1, len(more) + 1)[:, None] * STEP * way
    return _resampled(np.concatenate([line, more]))


def heights_at(ground, grid, x, z):
    return ndimage.map_coordinates(ground, [(z - grid.z0) / grid.pixel, (x - grid.x0) / grid.pixel], output=np.float64, order=1, mode="nearest")


# -- Crossings --------------------------------------------------------------------------


class _Water:
    """All running water as a list of its parts, to find where a road crosses it."""

    def __init__(self, world, rivers, brooks):
        ships_from = {river.feature["id"]: river.ships_from for river in world.rivers}
        self.parts, self.names = [], []
        for river in rivers.describe()["rivers"]:
            line = np.array(river["points"])
            first = ships_from[river["id"]]
            ships = np.arange(len(line)) >= (len(line) if first is None else first)
            self._add(river["id"], np.column_stack([line[:, [courses.X, courses.Z, courses.LEVEL, courses.WIDTH, courses.DEPTH, 5]], ships]))
        for number, line in enumerate(brooks):
            self._add(number, np.column_stack([line[:, :5], line[:, streams.WIDTH] / 2 + KEEP_BROOK, np.zeros(len(line))]))
        self.squares = {}
        for i, (a, b) in enumerate(self.parts):
            for square in {(int(p[0] // 16), int(p[1] // 16)) for p in (a, b, (a + b) / 2)}:
                self.squares.setdefault(square, []).append(i)

    def _add(self, name, line):
        self.parts += list(zip(line, line[1:]))
        self.names += [name] * (len(line) - 1)

    def crossed_by(self, line):
        """Where a road crosses water: [(metres along it, the water's numbers there, the way it runs, its name)]."""
        found = []
        for i, (p, q) in enumerate(zip(line[:, :2], line[1:, :2])):
            near = {part for square in {(int(v[0] // 16) + a, int(v[1] // 16) + b) for v in (p, q) for a in (-1, 0, 1) for b in (-1, 0, 1)}
                    for part in self.squares.get(square, ())}
            for part in sorted(near):
                a, b = self.parts[part]
                road, water = q - p, (b - a)[:2]
                turn = road[0] * water[1] - road[1] * water[0]
                if turn == 0:
                    continue
                gap = a[:2] - p
                t, s = (gap[0] * water[1] - gap[1] * water[0]) / turn, (gap[0] * road[1] - gap[1] * road[0]) / turn
                if 0 <= t < 1 and 0 <= s < 1:
                    found.append(((i + t) * STEP, a + s * (b - a), water / max(np.hypot(*water), 1e-9), self.names[part]))
        return sorted(found, key=lambda one: one[0])


def _square(line, crossed):
    """[line], turned square to the water in it at each of the places where it is [crossed]."""
    along = np.arange(len(line)) * STEP
    moved = line.copy()
    for at, water, way, _ in crossed:
        half = water[5] + STRAIGHT
        if at < half + 4.0 or at > along[-1] - half - 4.0:
            continue  # Too near its end.
        here = water[:2]
        index = min(int(at / STEP), len(line) - 2)
        going = line[min(index + 4, len(line) - 1), :2] - line[max(index - 4, 0), :2]
        going /= max(np.hypot(*going), 1e-9)
        across = np.array([-way[1], way[0]])
        across *= 1.0 if across @ going >= 0 else -1.0
        if across @ going > 0.97:
            continue
        # No more than half the way round, or it would come back on itself.
        across = across + max(0.55 - across @ going, 0.0) * going
        across /= np.hypot(*across)
        turns = min(TURNS, at - half, along[-1] - at - half)
        away = along - at
        straight = here + np.clip(away, -half, half)[:, None] * across
        ends = [np.interp(at + side * half, along, line[:, k]) for side in (-1, 1) for k in (0, 1)]
        shift = np.where(away[:, None] < 0, here - half * across - ends[:2], here + half * across - ends[2:])
        much = 1.0 - noise.smoothstep((np.abs(away) - half) / max(turns, 1.0))
        moved[:, :2] = np.where((np.abs(away) <= half)[:, None], straight, moved[:, :2] + much[:, None] * shift)
    return _smooth_line(moved, 4.0)


class _Crossing:
    """A place where a road crosses a river or a brook."""

    def __init__(self, road, at, water, way, name):
        self.at, self.name = at, name
        self.x, self.z, self.level, self.width, self.depth, self.bank, ships = (float(v) for v in water)
        self.ships = ships > 0
        i = min(int(at / STEP), len(road.line) - 2)
        going = road.line[i + 1, :2] - road.line[i, :2]
        self.going = going / max(np.hypot(*going), 1e-9)
        self.square = float(max(abs(self.going[0] * way[1] - self.going[1] * way[0]), 0.25))
        self.over = "river" if isinstance(name, str) else "brook"
        self.kind = "ford"
        # Metres along the road on which the ground stays as it is.
        self.half = (self.bank + (KEEP_RIVER if self.over == "river" else 0.0)) / self.square

    def set_level(self, settings, road, part, ground, fixed):
        widest, deepest = settings["ford"][road.importance]
        along = np.arange(part.stop - part.start) * STEP
        here = part.start + np.flatnonzero(np.abs(along - self.at) <= self.half + STEP / 2)
        sides = np.interp([self.at - self.half, self.at + self.half], along, ground[part])
        if self.width > widest or self.depth > deepest or sides.max() > self.level + 2.0:
            self.kind = "bridge"
        if self.kind == "ford":
            height = self.level + FORD_AT
        else:
            height = max(self.level + min(DECK[0] + DECK[1] * self.width, DECK[2]), min(sides.max(), self.level + 4.0))
        fixed[here] = np.fmax(fixed[here], height)

    def settle(self, road):
        """Once the road has its heights: whether it is a ford still."""
        self.height = float(np.interp(self.at, np.arange(len(road.line)) * STEP, road.line[:, HEIGHT]))
        if self.kind == "ford" and self.height > self.level + NEVER_FORD:
            self.kind = "bridge"

    def describe(self):
        return {"kind": self.kind, "over": self.over, "water": self.name, "at": [round(self.x, 1), round(self.z, 1)], "level": round(self.level, 2),
                "height": round(self.height, 2), "width": round(self.width, 2), "depth": round(self.depth, 2), "span": round(2 * self.half, 1),
                "ships": self.ships, "direction": round(float(np.degrees(np.arctan2(self.going[0], -self.going[1])) % 180.0), 1), "square": round(float(np.degrees(np.arcsin(min(self.square, 1.0)))), 0)}


# -- Heights ------------------------------------------------------------------------------


class _Chain:
    """The points of all roads one after another, with their common ends."""

    def __init__(self, roads, steepest):
        self.parts, first = [], 0
        for road in roads:
            self.parts.append(slice(first, first + len(road.line)))
            first += len(road.line)
        line = np.concatenate([road.line for road in roads])
        self.x, self.z = line[:, X], line[:, Z]
        self.steepest = np.concatenate([np.full(len(road.line), steepest[road.importance]) for road in roads]) * 0.97
        self.step = np.concatenate([[*np.hypot(*np.diff(road.line[:, :2], axis=0).T), 0.0] for road in roads])
        ends = {}
        for road, part in zip(roads, self.parts):
            for end, point in zip(road.ends, (part.start, part.stop - 1)):
                if not isinstance(end, str):
                    ends.setdefault(end, []).append(point)
        self.forks = [np.array(points) for points in ends.values() if len(points) > 1]

    def _limited(self, values):
        """[values] brought down until none is higher above another than the steepest road between them."""
        values = values.copy()
        while True:
            before = values.copy()
            for part in self.parts:
                _limit(values[part], self.step[part] * self.steepest[part])
            for fork in self.forks:
                values[fork] = values[fork].min()
            if np.array_equal(before, values):
                return values

    def _no_steeper(self, values):
        return 0.5 * (self._limited(values) - self._limited(-values))

    def set(self, level, fixed):
        """The heights: [level], but no steeper than they may be, and at the places that are [fixed] as those are, as far as that goes together."""
        for fork in self.forks:
            level[fork] = level[fork].mean()
        held = np.flatnonzero(np.isfinite(fixed))
        both, far = fixed[held], np.full(len(level), np.inf)
        for _ in range(4):
            most, least = far.copy(), far.copy()
            most[held], least[held] = both, -both
            most, least = self._limited(most), -self._limited(least)
            both = 0.5 * (most[held] + least[held])
        for _ in range(3):
            level = self._no_steeper(level)
            level = np.minimum(np.maximum(level, least), most)
            level = np.concatenate([_smooth(level[part], 5.0) for part in self.parts])
            for fork in self.forks:
                level[fork] = level[fork].mean()
        level = self._no_steeper(level)
        self.level = np.minimum(np.maximum(level, least), most)


@njit(cache=True)
def _limit(values, rises):
    for i in range(1, len(values)):
        values[i] = min(values[i], values[i - 1] + rises[i - 1])
    for i in range(len(values) - 2, -1, -1):
        values[i] = min(values[i], values[i + 1] + rises[i])


# -- The ground -----------------------------------------------------------------------------


@njit(cache=True)
def _bound(least, most, line, x0, z0, pixel):
    """How low and how high the ground can be beside a road."""
    n, m = least.shape
    for i in range(len(line) - 1):
        a, b = line[i], line[i + 1]
        reach = REACH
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
                more = STEEPER * beside * beside
                least[r, c] = max(least[r, c], height - FILL * beside - more)
                most[r, c] = min(most[r, c], height + CUT * beside + more)


@njit(cache=True)
def _keep_off(keep, line, more, over, x0, z0, pixel):
    """Writes in [keep] how much of the ground beside water may be changed: nothing right beside it."""
    n, m = keep.shape
    for i in range(len(line)):
        x, z, reach = line[i]
        reach += more
        far = reach + over
        for r in range(max(int(np.ceil((z - far - z0) / pixel)), 0), min(int((z + far - z0) / pixel) + 1, n)):
            for c in range(max(int(np.ceil((x - far - x0) / pixel)), 0), min(int((x + far - x0) / pixel) + 1, m)):
                away = np.hypot(x0 + c * pixel - x, z0 + r * pixel - z)
                t = min(max((away - reach) / over, 0.0), 1.0)
                keep[r, c] = min(keep[r, c], t * t * (3 - 2 * t))


@njit(cache=True)
def _lay(ground, least, most, keep):
    n, m = ground.shape
    for r in range(n):
        for c in range(m):
            if least[r, c] == -np.inf:
                continue
            low, high = least[r, c], most[r, c]
            there = 0.5 * (low + high) if low > high else min(max(ground[r, c], low), high)
            ground[r, c] += keep[r, c] * (there - ground[r, c])

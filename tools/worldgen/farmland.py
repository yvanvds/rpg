"""The fields round a town (#496; docs/design/world-building.md, "The farmland"): where they lie, what grows on each, what is between them, and the footpaths.

data/world/farmland.json says what each town lives from, and so what grows on how much of its land; a town without an entry there has none. The rest is worked out here for one town at a
time, from the land as it is: the fields fit between the roads, the water, the steep slopes, the woods and the rocks, and nothing that stands there moves for them.

They come about as they did for those who cleared them: from many places at once, each as far as the next, so that no field is a rectangle and none lies as the one beside it. Two are sometimes
one. What is between two of them is a line that they share: a hedge, a ditch, a bank, a fence or only a strip of grass. Each field has a gate, by which one comes to it from the town, the road
or a field that has one. The footpaths go the easiest way, mostly along those lines, and get over them by a stile or a plank.

build_fields.py writes what is found, and Built reads it: for the ground (build_regions.py), and for the meadows and hedges on it (build_meadows.py). It needs scipy.
"""

import json
import os
import zlib

import numpy as np
from scipy import ndimage
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree

import grids
import tiles
from noise import fractal, smoothstep
from stands import SettingsError

SETTINGS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "world", "farmland.json")
PIXEL = 1.0  # metres from place to place of the map of the fields
DUG = 2.0  # and of what is dug or raised: that of the ground
WAY = 2.0  # and of the land on which a footpath looks for its way
SMOOTH = 2.2  # metres over which the line between two fields is made smooth
SETTINGS_OF_TOWN = {"seed": 1, "core": [80, 100], "reach": 400, "grows": None, "paths": [], "things": {}, "edges": {}, "hedge_trees": {}, "lone": {},
                    # And what open land needs besides (#503): the land by its outline, how large its fields are and how high it stands, and what was put there by hand.
                    "outline": [], "lowest": None, "fields": {}, "tall": {}, "tracks": [], "sown": [], "crofts": [], "traces": {}, "old": [], "placed": []}
NOTHING = "nothing"  # what is between two fields that nobody can tell apart (#503): the crop goes on
OUTSIDE = ("road", "town", "water", "wild")  # what a field can end at, beside another field
THINGS = ("scarecrow", "haystack", "haycock", "barn", "trough", "lone_tree")
LIKES = ("level", "steep", "dry", "sunny", "by_water", "by_town", "far")
GROUNDS = ("ploughed", "fallow", "green", "damp")  # what the ground of a field can be, by number from 1 on: paint.py has them
REGION = "farmland"  # the region of meadows.json whose parts lie in the fields
ROUGH = 0  # the number of what is no field
FADES = 3.2  # metres round a trunk in which nothing is dug, and as many more over which it sets in
BY_YARD = 9.0  # metres between the fence of a yard and that of a field, up to which there is only one (#547)
YARD_LEAST = 7.0  # and how long a piece of fence has to be to stand on its own
STILE, PLANK = 1.05, 1.0  # half of how wide a hedge or a fence is open for a stile, and a ditch for a plank
ALONG_DITCH = 13.0  # and about so many along a ditch
BY_PATH = 1.9  # metres that such a tree is from the middle of a footpath at least
IN_ROW = 11.0  # metres from tree to tree in a row
CORNER = 3.2  # metres from where two borders meet that a footpath crosses neither
IN_GATE = 1.3  # metres from the middle of a gate at which a footpath goes through it
BY_LAKE = 0.32  # metres that a field is over a lake at least
BRIDGE_ENDS = 1.3  # metres that a footbridge goes on over each bank
OF_OTHERS = 14.0  # metres that a field stays from those of another town
OUTLINE = (16.0, 90.0)  # how far the edge of open land wanders from its outline, in metres, and over how many
TRACK = {"width": 2.6, "off": 1.0, "wanders": [3.2, 140.0]}  # how wide a cart track is, the verge beside it, and how far it is from straight, over how many metres
ALONE = 2.4  # metres round a tree that stands alone, that nobody ploughs
TRACES_APART = 150.0  # metres from what is left of one old hedge to the next


def read_settings(path=SETTINGS):
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
    missing = {"seed", "fields", "off", "grows", "edges", "kinds", "hedge", "trees", "lone", "gate", "fence", "paths", "towns"} - set(settings)
    if missing:
        raise SettingsError(f"farmland.json needs {', '.join(sorted(missing))}")
    for name, about in settings["grows"].items():
        unknown = set(about.get("likes", {})) - set(LIKES)
        if unknown:
            raise SettingsError(f"farmland.json: {name} goes by an unknown {', '.join(sorted(unknown))}")
        if about.get("ground") not in GROUNDS:
            raise SettingsError(f"farmland.json: {name} grows on an unknown ground {about.get('ground')}")
        if about.get("rows") and (len(about.get("afar", ())) != 3 or not 0.0 < about.get("high", 0.0) <= 1.5):
            raise SettingsError(f"farmland.json: {name} needs its colour from afar and how high it stands")
    for beside in (*OUTSIDE, *(about["beside"] for about in settings["grows"].values())):
        kinds = settings["edges"].get(beside)
        if not kinds or set(kinds) - set(settings["kinds"]) - {NOTHING}:
            raise SettingsError(f"farmland.json: what is between a field and {beside} is not all in its kinds")
    for id, town in settings["towns"].items():
        town = settings["towns"][id] = {**SETTINGS_OF_TOWN, **town}
        if not town["grows"]:
            raise SettingsError(f"farmland.json: {id} needs what grows there")
        unknown = set(town["grows"]) - set(settings["grows"]) | set(town["things"]) - set(THINGS)
        if unknown:
            raise SettingsError(f"farmland.json: {id} has an unknown {', '.join(sorted(unknown))}")
        # What lies between its fields and what stands in its hedges and alone, where that is not what it is elsewhere (#500).
        unknown = set(town["edges"]) - set(settings["edges"]) | {kind for some in town["edges"].values() for kind in some} - set(settings["kinds"]) - {NOTHING} | (set(town["hedge_trees"]) | set(town["lone"])) - set(settings["trees"])
        if unknown:
            raise SettingsError(f"farmland.json: {id} has an unknown {', '.join(sorted(unknown))}")
        if any(len(path["through"]) < 2 for path in town["paths"]):
            raise SettingsError(f"farmland.json: a path of {id} needs a beginning and an end")
        _read_open_land(id, town, settings)
    return settings


def _read_open_land(id, town, settings):
    """Whether what a [town] with open land gives by hand can be there (#503)."""
    unknown = set(town["fields"]) - set(settings["fields"]) | set(town["tall"]) - set(settings["grows"]) | {one["grows"] for one in (*town["sown"], *town["crofts"])} - set(settings["grows"])
    unknown |= {one["edge"] for one in town["crofts"]} - set(settings["kinds"]) | (set(town["traces"].get("kinds", {})) | {one["kind"] for one in town["old"]}) - set(settings["kinds"])
    unknown |= {one["kind"] for one in town["placed"]} - set(settings["trees"]) - set(THINGS)
    if unknown:
        raise SettingsError(f"farmland.json: {id} has an unknown {', '.join(sorted(unknown))}")
    if town["outline"] and len(town["outline"]) < 3:
        raise SettingsError(f"farmland.json: the outline of {id} needs three places at least")
    if any(len(line) < 2 for line in (*(one["through"] for one in town["tracks"]), *(one["line"] for one in town["old"]))):
        raise SettingsError(f"farmland.json: a track or an old hedge of {id} needs a beginning and an end")


class Around:
    """The land round a town, as the fields need it: [grid], of PIXEL metres; the [height] on the ground's own grid that goes farther; [water] and [roads] as lines of x, z and width; [trees] and
    [rocks] as x, z and how wide each is; and where a [wood] is, on [grid], in which no field lies; how the fields of this land lie, in radians; and where a path comes to each of the other [towns]. With the [plan] of the
    town (town_plan.Plan) its land is what that takes; without one it is a round piece of land. [lake]: how high the lake is that it lies at, if it does. [footpaths]: the lines of those that other towns
    have already laid, for they can come through this land. [taken]: where on [grid] the land is that of another town, or None."""

    def __init__(self, at, grid, ground, height, water, roads, trees, rocks, wood, field_way, towns=None, plan=None, lake=None, footpaths=(), taken=None):
        self.at, self.grid, self.ground, self.height = at, grid, ground, height
        self.water, self.roads, self.trees, self.rocks, self.wood, self.field_way, self.towns = water, roads, np.reshape(trees, (-1, 3)), np.reshape(rocks, (-1, 3)), wood, field_way, towns or {}
        self.plan, self.lake, self.footpaths, self.taken = plan, lake, footpaths, taken

    def height_at(self, x, z):
        return at_places(self.ground, self.height, x, z)


def at_places(grid, values, x, z, order=1):
    """The [values] on [grid] at places, straight between them, or with [order] 0 the nearest."""
    rows, columns = (np.atleast_1d((np.asarray(v, float) - start) / grid.pixel) for v, start in ((z, grid.z0), (x, grid.x0)))
    return ndimage.map_coordinates(values, [rows, columns], order=order, mode="nearest").reshape(np.shape(x))


def off_lines(grid, lines):
    """Metres from each place of [grid] to the edge of the nearest of [lines], below 0 in it; far where there are none."""
    x, z = grid.places()
    found = np.full(grid.shape, 1e3)
    size = (grid.count - 1) * grid.pixel
    points = [_dense(line[:, :3], 0.5) for line in lines]
    points = [some[(some[:, 0] > grid.x0 - 60) & (some[:, 0] < grid.x0 + size + 60) & (some[:, 1] > grid.z0 - 60) & (some[:, 1] < grid.z0 + size + 60)] for some in points]
    points = np.concatenate([np.zeros((0, 3)), *points])
    if len(points):
        # The nearest of the middles, of which the widest near by counts.
        away, which = cKDTree(points[:, :2]).query(np.column_stack([x.ravel(), z.ravel()]), k=1, distance_upper_bound=200.0)
        near = np.isfinite(away)
        out = found.ravel()
        out[near] = away[near] - points[which[near], 2] / 2
        found = out.reshape(grid.shape)
    return found


def _dense(line, step):
    """The points of [line], none more than [step] metres from the next."""
    line = np.asarray(line, float)
    length = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(line[:, :2], axis=0).T))])
    along = np.linspace(0.0, length[-1], max(int(np.ceil(length[-1] / step)), 1) + 1)
    return np.column_stack([np.interp(along, length, column) for column in line.T])


def off_points(grid, points):
    """Metres from each place of [grid] to the edge of the nearest of [points]: x, z and how wide it is."""
    x, z = grid.places()
    found = np.full(grid.shape, 1e3)
    if len(points):
        away, which = cKDTree(points[:, :2]).query(np.column_stack([x.ravel(), z.ravel()]), k=min(3, len(points)))
        away, which = (some.reshape(x.size, -1) for some in (away, which))
        found = (away - points[which, 2]).min(axis=1).reshape(grid.shape)
    return found


def inside(outline, x, z):
    """Which places lie within an [outline], a list of x, z."""
    found = np.zeros(np.shape(x), bool)
    for (ax, az), (bx, bz) in zip(outline, [*outline[1:], outline[0]]):
        if az != bz:
            found ^= ((az > z) != (bz > z)) & (x < (bx - ax) * (z - az) / (bz - az) + ax)
    return found


class Farm:
    """The fields of one town: a [number] for each place of the map, from 1 on or ROUGH; what each of them [grows]; the [edges], [gates], [paths] and [things]; and what is dug."""

    def __init__(self, id, settings, around):
        self.id, self.settings, self.town, self.around = id, settings, settings["towns"][id], around
        self.grid = around.grid
        self.how = {**settings["fields"], **self.town["fields"]}
        # The middle of its land, from which it is laid out: the town's own, or with an outline that of the map.
        self.centre = tuple(start + (self.grid.count - 1) * PIXEL / 2 for start in (self.grid.x0, self.grid.z0)) if self.town["outline"] else around.at
        self.seed = int(settings["seed"] * 1000 + self.town["seed"])
        self.random = np.random.default_rng([self.seed, zlib.crc32(id.encode())])
        self._lay_tracks()
        self._look()
        self._clear()
        self._sow()
        self._bound()
        self._find_paths()
        self._cross()
        self._dig()
        self._map()
        self._furnish()

    # -- The land ----------------------------------------------------------------

    def _lay_tracks(self):
        """The cart tracks (#503): from place to place as straight as somebody walks who looks at where he is going, and not at his feet."""
        self.tracks = []
        for about in self.town["tracks"]:
            how = {**TRACK, **about}
            line = _dense(np.array([self.around.at if place == "town" else self.around.towns[place] if isinstance(place, str) else place for place in about["through"]], float), 1.0)
            if about["through"][0] == "town":
                # From where the houses are, not from the middle of them.
                line = line[np.hypot(*(line - self.around.at).T) > 0.55 * self.town["core"][0]]
            much, along = how["wanders"]
            lengths, aside = _lengths(line), np.gradient(line, axis=0)
            aside = np.column_stack([-aside[:, 1], aside[:, 0]]) / np.maximum(np.hypot(*aside.T), 1e-9)[:, None]
            # It ends where it is to end.
            off = 1.7 * much * fractal(lengths, lengths * 0.0, self.seed, f"track_{about['id']}", along, 2) * smoothstep(np.minimum(lengths, lengths[-1] - lengths) / 30.0)
            line = smoothed(line + aside * off[:, None], 4.0)
            self.tracks.append({"id": about["id"], "line": np.column_stack([line, np.full(len(line), how["width"])])})
        # Everything that one drives on.
        self.roads = [*self.around.roads, *(track["line"] for track in self.tracks)]

    def _look(self):
        """What the land is like at each place, and where a field can lie."""
        around, grid, off = self.around, self.grid, self.settings["off"]
        x, z = self.x, self.z = grid.places()
        smooth = ndimage.gaussian_filter(around.height.astype(float), 7.0 / around.ground.pixel)
        south, east = (some / around.ground.pixel for some in np.gradient(smooth))
        self.slope = np.degrees(np.arctan(np.hypot(at_places(around.ground, east, x, z), at_places(around.ground, south, x, z))))
        self.south = at_places(around.ground, south, x, z)
        self.away = np.hypot(x - around.at[0], z - around.at[1])
        self.to_water, self.to_road = off_lines(grid, around.water), off_lines(grid, around.roads)
        to_track = off_lines(grid, [track["line"] for track in self.tracks])
        self.to_tree, self.to_rock = off_points(grid, around.trees), off_points(grid, around.rocks)
        self.to_wood = ndimage.distance_transform_edt(~around.wood) * PIXEL if around.wood.any() else np.full(grid.shape, 1e3)
        inner, outer = self.town["core"]
        if around.plan is not None:
            self.core = around.plan.land(x, z, 0.5 + 0.5 * np.clip(1.6 * fractal(x, z, self.seed, "core", 19.0, 2), -1.0, 1.0))
        else:
            self.core = self.away < inner + (outer - inner) * (0.5 + 0.8 * fractal(x, z, self.seed, "core", 70.0, 2))
        reach = self.town["reach"] * (0.9 + 0.22 * fractal(x, z, self.seed, "reach", 260.0, 2))
        self.within = self.away < reach
        if self.town["outline"]:
            px, pz = (at + 1.7 * OUTLINE[0] * fractal(x, z, self.seed, f"outline_{name}", OUTLINE[1], 2) for at, name in ((x, "x"), (z, "z")))
            self.within = inside(self.town["outline"], px, pz)
        ragged = 1.0 + 0.6 * fractal(x, z, self.seed, "off", 23.0, 2)
        self.able = ~self.core & (self.to_road > off["road"] * ragged) & (self.to_water > off["water"] * ragged) & (self.to_wood > off["wood"] * ragged) & (self.to_rock > off["rock"])
        if around.lake is not None:
            self.able &= at_places(around.ground, around.height, x, z) > around.lake + BY_LAKE * ragged
        if self.town["lowest"] is not None:
            self.able &= at_places(around.ground, around.height, x, z) > self.town["lowest"] * (0.8 + 0.2 * ragged)
        if self.tracks:
            self.able &= to_track > TRACK["off"] * ragged
            self.to_road = np.minimum(self.to_road, to_track)
        if around.taken is not None:
            self.able &= ~around.taken
        if self.town["outline"]:
            # It ends at its outline, as it would at a road: a field of this size would reach far over it.
            self.able &= self.within
        self.able &= self.slope < self.how["steepest"] + 2.0 * fractal(x, z, self.seed, "steep", 60.0, 2)

    # -- The fields ----------------------------------------------------------------

    def _clear(self):
        """Which field each place is in."""
        how, random, grid = self.how, self.random, self.grid
        way = self.around.field_way
        long, wide = np.mean(how["long"]), np.mean(how["wide"])
        # Places in rows that lie as the fields of this land do, each anywhere in its piece.
        across = int(np.ceil(self.grid.count * PIXEL * 0.75 / wide)) + 1
        columns, rows = np.meshgrid(np.arange(-across, across + 1), np.arange(-across, across + 1))
        u = (columns + 0.5 * (rows % 2) + random.uniform(-0.4, 0.4, columns.shape)).ravel() * np.sqrt(long * wide) * 1.05
        v = (rows + random.uniform(-0.38, 0.38, rows.shape)).ravel() * np.sqrt(long * wide) * 0.95
        x, z = self.centre[0] + u * np.cos(way) - v * np.sin(way), self.centre[1] + u * np.sin(way) + v * np.cos(way)
        turn = way + np.where(random.random(len(x)) < 0.36, np.pi / 2, 0.0) + random.normal(0.0, 0.2, len(x))
        reach = np.column_stack([random.uniform(*how["long"], len(x)), random.uniform(*how["wide"], len(x))]) / 2
        # The lines between them bend, and none is straight.
        px, pz = self.x, self.z
        for (metres, along), name in zip((how["bends"], how["wavers"]), ("bends", "wavers")):
            px = px + metres * 1.7 * fractal(self.x, self.z, self.seed, f"{name}_x", along, 2)
            pz = pz + metres * 1.7 * fractal(self.x, self.z, self.seed, f"{name}_z", along, 2)
        nearest, number = np.full(grid.shape, np.inf), np.zeros(grid.shape, int)
        far = grid.count * PIXEL / 2 + long
        for i in np.flatnonzero((np.abs(x - self.centre[0]) < far) & (np.abs(z - self.centre[1]) < far)):
            rows, columns = (slice(*np.clip(np.array([at - 2.5 * long, at + 2.5 * long]) - start, 0, grid.count).astype(int)) for at, start in ((z[i], grid.z0), (x[i], grid.x0)))
            dx, dz = px[rows, columns] - x[i], pz[rows, columns] - z[i]
            c, s = np.cos(turn[i]), np.sin(turn[i])
            away = np.hypot((dx * c + dz * s) / reach[i, 0], (dz * c - dx * s) / reach[i, 1])
            nearer = away < nearest[rows, columns]
            nearest[rows, columns] = np.where(nearer, away, nearest[rows, columns])
            number[rows, columns] = np.where(nearer, i + 1, number[rows, columns])
        self.way_of = np.append(0.0, turn)
        # Some two were made one.
        for a in np.unique(number[self.able & self.within]):
            if random.random() < how["merged"]:
                mine = number == a
                beside = number[ndimage.binary_dilation(mine) & ~mine]
                counts = np.bincount(beside)
                number[mine] = np.argmax(counts)
        # And some are small and stand for themselves, in the midst of the others (#503).
        for i, croft in enumerate(self.town["crofts"], len(turn) + 1):
            c, s = np.cos(croft["turn"]), np.sin(croft["turn"])
            dx, dz = self.x + 0.4 * (px - self.x) - croft["at"][0], self.z + 0.4 * (pz - self.z) - croft["at"][1]
            number[(np.abs((dx * c + dz * s) * 2 / croft["long"]) ** 5 + np.abs((dz * c - dx * s) * 2 / croft["wide"]) ** 5) < 1.0] = i
            self.way_of = np.append(self.way_of, croft["turn"])
        # A row of trees is a border that was there already.
        row = self._rows_of_trees()
        number = self._in_one_piece(np.where(self.able & ~row, number, ROUGH))
        away, index = ndimage.distance_transform_edt(number == ROUGH, return_indices=True)
        number = np.where(ndimage.binary_dilation(row, iterations=3) & self.able & (number == ROUGH) & (away < 5.0), number[tuple(index)], number)
        # A field is one that has its middle where the town farms, so that they end as they come.
        for a, (at_z, at_x) in zip(np.unique(number)[1:], ndimage.center_of_mass(number > 0, number, np.unique(number)[1:])):
            row, column = (int(np.clip(round(v), 0, grid.count - 1)) for v in (at_z, at_x))
            if not self.within[row, column] and not self.town["outline"]:
                number[number == a] = ROUGH
        kept = np.unique(number)
        kept = kept[kept > 0]
        self.ways = {i: self._straightened(self.way_of[self.came_from[a]]) for i, a in enumerate(kept, 1)}
        self.crofts = {i: self.town["crofts"][self.came_from[a] - len(turn) - 1] for i, a in enumerate(kept, 1) if self.came_from[a] > len(turn)}
        self.number = np.searchsorted(kept, number) + 1
        self.number[number == ROUGH] = ROUGH
        self.count = len(kept)

    def _rows_of_trees(self):
        """Where trees stand one after another in a row, and not in a wood."""
        found, trees = np.zeros(self.grid.shape, bool), self.around.trees[:, :2]
        if len(trees) < 3:
            return found
        trees = trees[at_places(self.grid, self.around.wood.astype(float), *trees.T, 0) < 0.5]
        near = cKDTree(trees).query_pairs(IN_ROW, output_type="ndarray") if len(trees) > 2 else np.zeros((0, 2), int)
        many = np.bincount(near.ravel(), minlength=len(trees))
        for a, b in near:
            if max(many[a], many[b]) <= 3:
                line = _dense(np.array([trees[a], trees[b]]), 0.5)
                columns, rows = (np.rint((line[:, i] - start) / PIXEL).astype(int) for i, start in enumerate((self.grid.x0, self.grid.z0)))
                inside = (columns >= 0) & (rows >= 0) & (columns < self.grid.count) & (rows < self.grid.count)
                found[rows[inside], columns[inside]] = True
        return ndimage.binary_dilation(found)

    def _in_one_piece(self, number):
        """Each field in one piece that is wide enough to turn a plough on; what is left over goes to the one beside it, or lies rough."""
        how = self.how
        thick = max(int(how["narrowest"] / PIXEL / 2), 1)
        ball = np.hypot(*np.mgrid[-thick:thick + 1, -thick:thick + 1]) <= thick
        found, self.came_from, fresh = np.zeros(number.shape, int), {}, 0
        for a in np.unique(number[number > 0]):
            where = np.nonzero(number == a)
            box = tuple(slice(max(some.min() - 1, 0), some.max() + 2) for some in where)
            mine = np.pad(number[box] == a, thick + 1)
            core = ndimage.binary_opening(mine, ball)[thick + 1:-thick - 1, thick + 1:-thick - 1]
            pieces, many = ndimage.label(core)
            sizes = np.bincount(pieces.ravel())
            for piece in range(1, many + 1):
                if sizes[piece] * PIXEL * PIXEL >= how["smallest"]:
                    fresh += 1
                    self.came_from[fresh] = a
                    found[box][pieces == piece] = fresh
        # What is over: to the nearest that it lies against, when it is near.
        away, index = ndimage.distance_transform_edt(found == 0, return_indices=True)
        grown = np.where((number > 0) & (away * PIXEL < how["narrowest"] * 0.8), found[tuple(index)], found)
        # And only what hangs together with it.
        for a in range(1, fresh + 1):
            where = np.nonzero(grown == a)
            box = tuple(slice(some.min(), some.max() + 1) for some in where)
            pieces, many = ndimage.label(grown[box] == a)
            if many > 1:
                largest = np.argmax(np.bincount(pieces.ravel())[1:]) + 1
                grown[box][(pieces > 0) & (pieces != largest)] = ROUGH
        return grown

    @staticmethod
    def _straightened(way):
        return float(way % np.pi)

    def _sow(self):
        """What grows on each field, by what the town lives from."""
        numbers = np.arange(1, self.count + 1)
        size = np.bincount(self.number.ravel(), minlength=self.count + 1)[1:] * PIXEL * PIXEL

        def mean(values):
            return ndimage.mean(values, self.number, numbers) if len(numbers) else np.zeros(0)

        slope, away = mean(self.slope), mean(self.away)
        is_like = {"level": 1.0 - smoothstep((slope - 3.0) / 6.0), "steep": smoothstep((slope - 4.0) / 6.0), "by_water": 1.0 - smoothstep((mean(np.minimum(self.to_water, 200.0)) - 25.0) / 60.0),
                   "by_town": 1.0 - smoothstep((away - self.town["core"][1] - 20.0) / 150.0), "far": smoothstep((away - self.town["core"][1] - 100.0) / 200.0)}
        # The sun shines on what falls to the south.
        is_like["dry"], is_like["sunny"] = 1.0 - is_like["by_water"], smoothstep(0.5 + 6.0 * -mean(self.south))
        beside = self._neighbours()
        self.grows = [None] * (self.count + 1)
        wanted = {name: share * size.sum() / sum(self.town["grows"].values()) for name, share in self.town["grows"].items()}
        likes = {name: sum(much * is_like[what] for what, much in self.settings["grows"][name].get("likes", {}).items()) + 0.55 * self.random.random(len(numbers)) for name in wanted}
        free = set(range(self.count))
        # What was sown there is known of some (#503).
        by_hand = {i - 1: croft["grows"] for i, croft in self.crofts.items()}
        for one in self.town["sown"]:
            i = int(at_places(self.grid, self.number, *np.array(one["at"], float)[:, None], 0)[0]) - 1
            if i < 0:
                raise SettingsError(f"farmland.json: there is no field of {self.id} at {one['at']}")
            by_hand.setdefault(i, one["grows"])
        for i, name in by_hand.items():
            self.grows[i + 1] = name
            wanted[name] = wanted.get(name, 0.0) - size[i]
            free.discard(i)
        wanted = {name: much for name, much in wanted.items() if name in self.town["grows"]}
        while free:
            # What there is least of, against what there is to be, chooses first.
            name = max(wanted, key=lambda one: wanted[one] / max(self.town["grows"][one], 1e-6) + 1e-3 * wanted[one])
            best = max(free, key=lambda i: likes[name][i] - 1.1 * sum(self.grows[j + 1] == name for j in beside[i]) - 1.3 * max(size[i] - 1.2 * wanted[name], 0.0) / size[i])
            self.grows[best + 1] = name
            wanted[name] -= size[best]
            free.remove(best)
        self.size = np.append(0.0, size)
        self.middle = [None, *((self.grid.x0 + column * PIXEL, self.grid.z0 + row * PIXEL) for row, column in ndimage.center_of_mass(self.number > 0, self.number, numbers))] if self.count else [None]

    def _neighbours(self):
        """Of each field, from 0 on, which others it lies against."""
        found = [set() for _ in range(self.count)]
        for one, other in ((self.number[:, 1:], self.number[:, :-1]), (self.number[1:], self.number[:-1])):
            differ = (one != other) & (one > 0) & (other > 0)
            for a, b in np.unique(np.column_stack([one[differ], other[differ]]), axis=0):
                found[a - 1].add(int(b) - 1)
                found[b - 1].add(int(a) - 1)
        return found

    # -- What is between them --------------------------------------------------------

    def _bound(self):
        """The lines between the fields and round them, what is on each, and the gates."""
        self.edges = []
        for (a, b), line in chains(self.number):
            line = smoothed(np.column_stack([self.grid.x0 + (line[:, 0] - 0.5) * PIXEL, self.grid.z0 + (line[:, 1] - 0.5) * PIXEL]), SMOOTH)
            if len(line) < 3:
                continue
            fields = [int(one) for one in (a, b) if one > 0]
            beside = self._beside(line, fields)
            kinds = self.town["edges"].get(beside) or self.settings["edges"][beside]
            kind = str(self.random.choice(list(kinds), p=np.array(list(kinds.values())) / sum(kinds.values())))
            kind = next((self.crofts[one]["edge"] for one in fields if one in self.crofts), kind)
            self.edges.append({"fields": fields, "beside": beside, "kind": kind, "line": line, "open": []})
        self._hang_gates()
        self._leave_traces()
        self._leave_to_yards()

    def _leave_traces(self):
        """What is left of the hedges that were between the fields, before those were made one (#503): here a piece of one, there the corner of a field that is gone. And what is known to be there."""
        about, random = self.town["traces"], np.random.default_rng([self.seed, 79])
        gone = [edge for edge in self.edges if edge["kind"] == NOTHING and len(edge["fields"]) == 2 and _length(edge["line"]) > 60.0]
        found, places = [], [np.mean(one["line"], axis=0) for one in self.town["old"]]

        def piece(line, at, long):
            lengths = _lengths(line)
            along = np.arange(at, min(at + long, lengths[-1]), 1.0)
            return np.column_stack([np.interp(along, lengths, column) for column in line.T])

        def is_free(line):
            return len(line) > 5 and all(float(at_places(self.grid, some, *line.T).min()) > least for some, least in ((self.to_road, 9.0), (self.to_water, 7.0), (self.to_tree, 3.0)))

        for _ in range(60 * about.get("many", 0) if gone else 0):
            if len(found) >= about["many"]:
                break
            edge = gone[random.integers(len(gone))]
            line = edge["line"] if random.random() < 0.5 else edge["line"][::-1]
            pieces = [piece(line, random.uniform(15.0, _length(line) - 30.0), random.uniform(*about["long"]))]
            if random.random() < about.get("corners", 0.0):
                # Where it met another, both are still there.
                pieces = [piece(line, 1.5, random.uniform(*about["long"]))]
                for other in gone:
                    for end in (other["line"], other["line"][::-1]):
                        if other is not edge and len(pieces) < 2 and np.hypot(*(end[0] - line[0])) < 3.0:
                            pieces.append(piece(end, 1.5, random.uniform(*about["long"])))
            if all(is_free(one) for one in pieces) and all(np.hypot(*(pieces[0][0] - place)) > TRACES_APART for place in places):
                places.append(pieces[0][0])
                kinds = about["kinds"]
                found.append(str(random.choice(list(kinds), p=np.array(list(kinds.values())) / sum(kinds.values()))))
                self.edges += [{"fields": [], "beside": "open", "kind": found[-1], "line": one, "open": []} for one in pieces]
        for one in self.town["old"]:
            line = smoothed(np.array(one["line"], float), 2.0)
            edge = {"fields": [], "beside": "open", "kind": one["kind"], "line": line, "open": []}
            if one.get("gate"):
                # It is shut, and there is nothing behind it.
                half, at = self.settings["gate"]["wide"] / 2, _length(line) / 2
                (x, z), way = _on(line, at)
                edge["open"].append((at, half, "gate"))
                self.gates.append({"at": (x, z), "way": way, "kind": one["kind"], "into": None, "shut": True})
            self.edges.append(edge)

    def _leave_to_yards(self):
        """One fence where a yard and a field lie side by side, and not two (#547): where one goes all round a yard, that of the field stops, goes over to it, and between them is only grass."""
        yards = self.around.plan.rings() if self.around.plan is not None else []
        if not yards:
            return
        points = np.concatenate([_dense(line, 0.5) for line in yards])
        tree, edges = cKDTree(points), []
        for edge in self.edges:
            if edge["kind"] != "fence" or len(edge["fields"]) > 1:
                edges.append(edge)
                continue
            line = _dense(edge["line"], 0.5)
            lengths = _lengths(line)
            away, which = tree.query(line)
            parts = _parts(away <= BY_YARD, lengths, YARD_LEAST)
            if not any(near for near, *_ in parts):
                edges.append(edge)
                continue
            waiting, along = [], _lengths(edge["line"])
            for near, first, last in parts:
                # With the points that it had, so that the footpaths go where they went.
                some, before = np.vstack([line[first], edge["line"][(along > lengths[first] + 0.01) & (along < lengths[last] - 0.01)], line[last]]), 0.0
                if not near:
                    if first > 0:
                        some, before = np.vstack([points[which[first]], some]), float(away[first])
                    if last < len(line) - 1:
                        some = np.vstack([some, points[which[last]]])
                part = {**edge, "kind": "baulk" if near else "fence", "line": some, "open": []}
                for at, half, what in edge["open"]:
                    if near and lengths[first] <= at < lengths[last]:
                        waiting.append((at, half, what))
                    elif not near and lengths[first] <= at <= lengths[last]:
                        # Not where it goes over to the yard, but in what is left.
                        place = float(np.clip(at, *sorted((lengths[first] + half + 0.5, max(lengths[last] - half - 0.5, lengths[first] + half + 0.5)))))
                        self._move_gate(edge, at, place)
                        part["open"].append((place - lengths[first] + before, half, what))
                edges.append(part)
            # Into a field that is open along a yard nobody needs a gate.
            for at, *_ in waiting:
                self._move_gate(edge, at, None)
        self.edges = edges

    def _move_gate(self, edge, at, to):
        """The gate that hangs [at] metres along an [edge] hangs [to] metres along it from now on, or no longer."""
        gate = min(self.gates, key=lambda one: np.hypot(*np.subtract(one["at"], _on(edge["line"], at)[0])))
        if to is None:
            self.gates.remove(gate)
        elif to != at:
            gate["at"], gate["way"] = _on(edge["line"], to)

    def _beside(self, line, fields):
        if len(fields) == 1:
            to = {what: np.median(at_places(self.grid, some, *line.T)) for what, some in (("road", self.to_road), ("water", self.to_water), ("town", ndimage.distance_transform_edt(~self.core) * PIXEL))}
            nearest = min(to, key=to.get)
            return nearest if to[nearest] < 9.0 else "wild"
        kinds = {self.settings["grows"][self.grows[one]]["beside"] for one in fields}
        return "beasts" if "beasts" in kinds else next(iter(sorted(kinds)))

    def _hang_gates(self):
        """A way into each field: from the town or a road, or else from a field that has one."""
        self.gates = []
        reached, waiting = set(), set(range(1, self.count + 1))
        from_corner, half = self.settings["gate"]["from_corner"], self.settings["gate"]["wide"] / 2

        def fit(edge):
            length = _length(edge["line"])
            return length if length > 2 * from_corner + 2 * half else 0.0

        while waiting:
            best = None
            for edge in self.edges:
                new = [one for one in edge["fields"] if one in waiting]
                if len(new) != 1 or not fit(edge):
                    continue
                comes = 3.0 if edge["beside"] == "road" else 2.2 if edge["beside"] == "town" else 1.0 if any(one in reached for one in edge["fields"]) else 0.0
                much = comes * (1.0 + min(fit(edge), 60.0) / 200.0)
                if comes and (best is None or much > best[0]):
                    best = much, edge, new[0]
            if best is None:
                # Those that lie apart: from the open land.
                wild = [edge for edge in self.edges if edge["beside"] == "wild" and edge["fields"][0] in waiting and fit(edge)]
                if not wild:
                    break
                best = 0.0, max(wild, key=fit), max(wild, key=fit)["fields"][0]
            _, edge, field = best
            length = _length(edge["line"])
            at = self.random.uniform(from_corner + half, length - from_corner - half)
            (x, z), way = _on(edge["line"], at)
            if edge["kind"] not in ("baulk", NOTHING):
                self.gates.append({"at": (x, z), "way": way, "kind": edge["kind"], "into": field})
                edge["open"].append((at, half, "gate"))
            reached.add(field)
            waiting.remove(field)

    # -- The footpaths ----------------------------------------------------------------

    def _find_paths(self):
        """The footpaths, each the easiest way through the places that it is to pass."""
        self.paths = []
        cost_of, around = self.settings["paths"]["cost"], self.around
        ground = around.ground
        every = max(round(WAY / ground.pixel), 1)
        count = (ground.count - 1) // every + 1
        grid = self.way_grid = grids.Grid(ground.x0, ground.z0, ground.pixel * every, count)
        x, z = grid.places()
        height = around.height[::every, ::every][:count, :count]
        slope = np.degrees(np.arctan(np.hypot(*np.gradient(height, grid.pixel))))
        cost = 1.0 + cost_of["steep"] * np.maximum(slope - 5.0, 0.0) + 0.35 * fractal(x, z, self.seed, "paths", 34.0, 2)
        # What the map of the fields knows, on their part of it.
        inside = (x >= self.grid.x0) & (z >= self.grid.z0) & (x <= self.grid.x0 + (self.grid.count - 1) * PIXEL) & (z <= self.grid.z0 + (self.grid.count - 1) * PIXEL)
        number = np.zeros(grid.shape, int)
        number[inside] = at_places(self.grid, self.number, x[inside], z[inside], 0)
        crops = np.array([False, *(self.settings["grows"][name].get("ground") == "ploughed" for name in self.grows[1:])])
        cost = np.where(crops[number], cost * cost_of["crop"], cost)
        lines = [edge["line"] for edge in self.edges if edge["kind"] not in ("baulk", NOTHING)]
        to_edge = off_lines(grid, [np.column_stack([line, np.zeros(len(line))]) for line in lines])
        cost = np.where((to_edge > 1.6) & (to_edge < 5.5), cost * cost_of["beside_edge"], cost)
        cost = np.where(to_edge < 1.05, cost + cost_of["edge"], cost)
        # Not over a corner, where two of them meet: there would be two stiles in each other.
        corners = np.array([[*end, 0.0] for line in lines for end in (line[0], line[-1])] or np.zeros((0, 3)))
        cost = np.where(off_points(grid, corners) < CORNER, cost + 2.0 * cost_of["edge"], cost)
        for gate in self.gates:
            near = np.hypot(x - gate["at"][0], z - gate["at"][1]) < 1.9
            cost = np.where(near, 1.0 + cost_of["gate"], cost)
        to_water, to_road = off_lines(grid, around.water), off_lines(grid, self.roads)
        cost = np.where(to_water < 1.4, cost + cost_of["water"] / 2, cost)
        cost = np.where(to_road < 1.0, cost * cost_of["road"], cost)
        wood = np.zeros(grid.shape)
        wood[inside] = at_places(self.grid, around.wood.astype(float), x[inside], z[inside], 0)
        cost = np.where(wood > 0.5, cost * cost_of["wood"], cost)
        for points in (around.trees, around.rocks):
            cost = np.where(off_points(grid, np.column_stack([points[:, :2], np.minimum(points[:, 2], 1.3)])) < 1.0, 60.0, cost)
        if around.plan is not None:
            # Nobody walks through a garden.
            for what, there in around.plan.taken(x, z).items():
                cost = np.where(there, cost * 0.5 if what == "streets" else cost + cost_of["edge"], cost)
        self.path_cost = cost
        core_edge = np.argwhere(ndimage.binary_dilation(self.core) & ~self.core)
        core_edge = np.column_stack([self.grid.x0 + core_edge[:, 1] * PIXEL, self.grid.z0 + core_edge[:, 0] * PIXEL])
        for about in self.town["paths"]:
            places = [np.array(around.at, float) if place == "town" else np.array(around.towns[place] if isinstance(place, str) else place, float) for place in about["through"]]
            if about["through"][0] == "town" and around.plan is not None:
                # Where a street or a lane of the town ends.
                ends = around.plan.ends()
                places[0] = ends[np.hypot(*(ends - places[1]).T).argmin()]
            elif about["through"][0] == "town":
                # From behind the gardens, at the side of where it goes.
                places[0] = core_edge[np.hypot(*(core_edge - places[1]).T).argmin()]
                # And a bit further in, so that it ends among the houses.
                places[0] = places[0] + (np.array(around.at) - places[0]) * 0.22
            line = np.concatenate([self._way(grid, cost, one, other) for one, other in zip(places, places[1:])])
            line = smoothed(line, 3.4)
            if len(line) > 3:
                self.paths.append({"id": about["id"], "line": line})
            # Another goes along it where it can.
            near = off_lines(grid, [np.column_stack([line, np.zeros(len(line))])]) < 1.6
            cost = np.where(near, np.minimum(cost, 0.45), cost)
        # Those of other towns stay as they are, but what is between the fields is open for them, and nothing grows on them.
        self.paths += [{"id": None, "line": np.asarray(line, float)[:, :2]} for line in around.footpaths]

    @staticmethod
    def _way(grid, cost, start, end):
        """The cheapest way over the [grid] from one place to another."""
        def of(place):
            column, row = (int(np.clip(round((v - first) / grid.pixel), 0, grid.count - 1)) for v, first in zip(place, (grid.x0, grid.z0)))
            return row * grid.count + column

        index = np.arange(cost.size).reshape(cost.shape)
        rows, columns, much = [], [], []
        for dz, dx in ((0, 1), (1, 0), (1, 1), (1, -1), (1, 2), (2, 1), (1, -2), (2, -1)):
            one = np.s_[:cost.shape[0] - dz, max(-dx, 0):cost.shape[1] - max(dx, 0)]
            other = np.s_[dz:, max(dx, 0):cost.shape[1] - max(-dx, 0)]
            rows.append(index[one].ravel())
            columns.append(index[other].ravel())
            much.append((np.maximum(cost[one], cost[other]) * np.hypot(dz, dx) * grid.pixel).ravel())
        rows, columns, much = (np.concatenate(some) for some in (rows, columns, much))
        graph = coo_matrix((much, (rows, columns)), (cost.size, cost.size)).tocsr()
        first, last = of(start), of(end)
        _, before = dijkstra(graph, directed=False, indices=first, return_predecessors=True)
        found = [last]
        while found[-1] != first and before[found[-1]] >= 0:
            found.append(int(before[found[-1]]))
        row, column = np.divmod(np.array(found[::-1]), grid.count)
        return np.column_stack([grid.x0 + column * grid.pixel, grid.z0 + row * grid.pixel])

    def _cross(self):
        """Where the footpaths get over what is between the fields, and over the water: straight across, by a stile, a plank or an opening."""
        self.crossings = []
        for path in self.paths:
            fixed = []
            for edge in self.edges:
                if edge["kind"] == NOTHING:
                    continue
                how = self.settings["kinds"][edge["kind"]]["cross"]
                for along, place in crossings_of(edge["line"], path["line"]):
                    if edge["kind"] == "baulk":
                        continue
                    other = next((one for one in edge["open"] if abs(one[0] - along) < one[1] + 1.6), None)
                    point, way = _on(edge["line"], other[0] if other else along)
                    normal = np.array([np.cos(way + np.pi / 2), np.sin(way + np.pi / 2)])
                    if not other:
                        half = PLANK if how == "plank" else STILE
                        edge["open"].append((along, half, how))
                        self.crossings.append({"kind": how, "at": point, "way": float(way + np.pi / 2), "over": edge["kind"]})
                    fixed.append((place, np.array(point), normal))
            if path["id"] is None:
                continue
            for line in self.around.water:
                for along, place in crossings_of(line[:, :2], path["line"]):
                    point, way = _on(line[:, :2], along)
                    wide = float(np.interp(along, _lengths(line[:, :2]), line[:, 2]))
                    normal = np.array([np.cos(way + np.pi / 2), np.sin(way + np.pi / 2)])
                    if all(np.hypot(*(np.array(one["at"]) - point)) > 6.0 for one in self.crossings if one["kind"] == "bridge"):
                        self.crossings.append({"kind": "bridge", "at": point, "way": float(way + np.pi / 2), "over": "water", "long": wide + 2 * BRIDGE_ENDS})
                    fixed.append((place, np.array(point), normal, wide / 2 + BRIDGE_ENDS))
            path["line"] = self._through(path["line"], fixed)
        for one in self.around.plan.about.get("bridges", []) if self.around.plan is not None else []:
            ends = np.array([one["from"], one["to"]], float)
            self.crossings.append({"kind": "bridge", "at": tuple(ends.mean(axis=0)), "way": float(np.arctan2(*(ends[1] - ends[0])[::-1])), "over": "water", "long": float(np.hypot(*(ends[1] - ends[0])))})

    @staticmethod
    def _through(line, fixed):
        """The [line] of a path, led straight through the [fixed] places in it."""
        lengths = _lengths(line)
        found = _dense(line, 1.0)
        along = np.linspace(0.0, lengths[-1], len(found))
        fixed = [(place, point, normal, half[0] if half else 1.4) for place, point, normal, *half in fixed]
        for i, (place, point, normal, half) in enumerate(fixed):
            # It leaves the way through the next one as that is.
            soft = max(min([5.0, *(abs(one[0] - place) - one[3] - half - 1.2 for j, one in enumerate(fixed) if j != i)]), 0.8)
            ahead = found[min(np.searchsorted(along, place + 3.0), len(found) - 1)] - found[max(np.searchsorted(along, place - 3.0) - 1, 0)]
            normal = normal if normal @ ahead >= 0 else -normal
            off = along - place
            to = point + normal * np.clip(off, -half - 1.0, half + 1.0)[:, None]
            much = 1.0 - smoothstep((np.abs(off) - half - 0.6) / soft)
            found = found * (1.0 - much[:, None]) + to * much[:, None]
        return found

    # -- What is dug, and the map --------------------------------------------------------

    def _dig(self):
        """How much higher or lower the ground is made, on that of the ground: ditches, and the banks that hedges stand on. Not at a trunk, a road or the water, nor where one goes over it."""
        ground = self.around.ground
        self.dug = np.zeros(ground.shape, np.float32)
        x, z = ground.places()
        near = np.maximum(np.abs(x - self.centre[0]), np.abs(z - self.centre[1])) < self.grid.count * PIXEL / 2
        for kind, about in self.settings["kinds"].items():
            points = [np.column_stack([some, np.full(len(some), 1.0)]) for edge in self.edges if edge["kind"] == kind for some in self.pieces(edge, -0.9 if kind == "ditch" else -0.4, ("plank",))]
            points = np.concatenate([np.zeros((0, 3)), *(_dense(some, 0.5) for some in points)])
            if not about["raised"] or not len(points):
                continue
            away = cKDTree(points[:, :2]).query(np.column_stack([x[near], z[near]]))[0]
            uneven = 1.0 + 0.45 * fractal(x[near], z[near], self.seed, f"dug_{kind}", 17.0, 2)
            much = about["raised"] * uneven * np.exp(-(away / about["wide"]) ** 2)
            self.dug[near] += np.where(np.abs(much) > 0.01, much, 0.0).astype(np.float32)
        keeps = smoothstep((off_points(ground, np.column_stack([self.around.trees[:, :2], np.zeros(len(self.around.trees))])) - FADES) / FADES)
        keeps *= smoothstep((off_points(ground, self.around.rocks) - 1.0) / 2.0) * smoothstep((off_lines(ground, self.around.water) - 2.0) / 3.0)
        keeps *= smoothstep((off_lines(ground, self.roads) - 1.4) / 2.2)
        self.dug = np.where(keeps > 0.0, self.dug * keeps, 0.0).astype(np.float32)

    def pieces(self, edge, narrower=0.0, but=()):
        """The line of an [edge] without its openings [but] those of some kinds, each so many metres [narrower] on each side: a list of lines."""
        lengths = _lengths(edge["line"])
        along = np.arange(0.0, lengths[-1], 0.5)
        stays = np.ones(len(along), bool)
        for at, half, what in edge["open"]:
            if what not in but:
                stays &= np.abs(along - at) > half - narrower
        line = np.column_stack([np.interp(along, lengths, column) for column in edge["line"].T])
        cuts = np.flatnonzero(np.diff(stays.astype(int))) + 1
        return [some for some, one in zip(np.split(line, cuts), np.split(stays, cuts)) if one[0] and len(some) > 1]

    def _map(self):
        """The part of the meadows that lies at each place, and how far a crop may come: [room] is metres to what is in its way, 0 where there is none."""
        grid, off = self.grid, self.settings["off"]
        lines = [np.column_stack([edge["line"], np.zeros(len(edge["line"]))]) for edge in self.edges if edge["kind"] != NOTHING]
        self.to_edge = off_lines(grid, lines)
        paths = [np.column_stack([path["line"], np.full(len(path["line"]), self.settings["paths"]["width"])]) for path in self.paths]
        self.to_path = off_lines(grid, paths)
        room = np.minimum(self.to_edge, self.to_path - off["path"])
        room = np.minimum(room, off_points(grid, np.column_stack([self.around.trees[:, :2], np.minimum(self.around.trees[:, 2] * 0.55, 2.6)])))
        room = np.minimum(room, self.to_rock - 0.3)
        if any(edge["kind"] == NOTHING for edge in self.edges):
            # Where nothing is round a field, what is sown goes on to its very end, and stands lower there.
            room = np.minimum(room, ndimage.distance_transform_edt(self.number != ROUGH) * PIXEL + 1.2)
        # A wide bend round what stands in the midst of it, as the plough made it.
        spots = np.array([[*one["at"], one.get("free", ALONE)] for one in self.town["placed"]] or np.zeros((0, 3)))
        to_spot = off_points(grid, spots) * (1.0 + 0.3 * fractal(self.x, self.z, self.seed, "spots", 7.0, 2)) if len(spots) else np.full(grid.shape, 1e3)
        room = np.minimum(room, to_spot)
        # A gate has a trodden place before it.
        gates = np.array([[*gate["at"], 2.6] for gate in self.gates] or np.zeros((0, 3)))
        self.room = np.minimum(room, off_points(grid, gates))
        # What of the open land it is, by name: that of the field, or of what lies along its edge.
        self.parts = sorted({about["part"] for some in (self.settings["grows"], self.settings["kinds"], {"paths": self.settings["paths"]}) for about in some.values()})
        of_field = np.array([0, *(self.parts.index(self.settings["grows"][name]["part"]) + 1 for name in self.grows[1:])])
        self.part = of_field[self.number].astype(np.uint8)
        # And what its ground is. No plough comes up to the edge, or goes over a path.
        ground = np.array([0, *(GROUNDS.index(self.settings["grows"][name]["ground"]) + 1 for name in self.grows[1:])])[self.number]
        green = GROUNDS.index("green") + 1
        self.lies = np.where((ground > 0) & (room < 0.8), green, ground)
        for name, about in self.settings["kinds"].items():
            of_kind = off_lines(grid, [some for some, edge in zip(lines, (edge for edge in self.edges if edge["kind"] != NOTHING)) if edge["kind"] == name])
            here = (of_kind <= self.to_edge + 1e-9) & (of_kind < about["wide"] + 0.7)
            self.part[here] = self.parts.index(about["part"]) + 1
            self.lies[here] = GROUNDS.index(about.get("ground", "green")) + 1
        # Round what stands alone it grows as it does under a hedge.
        self.part[to_spot < 0.8] = self.parts.index(self.settings["kinds"]["baulk"]["part"]) + 1
        # Along a footpath the grass is trodden short, so that one sees from afar where it goes.
        beside = (self.to_path < self.settings["paths"]["beside"] * (1.0 + 0.5 * fractal(self.x, self.z, self.seed, "beside", 11.0, 2))) & (self.to_wood > 1.0)
        self.part[beside] = self.parts.index(self.settings["paths"]["part"]) + 1

    # -- What stands on them --------------------------------------------------------

    def _furnish(self):
        """The things on the fields: each a kind, where it stands, its turn, and what else it needs."""
        self.things, random, wanted = [], self.random, self.town["things"]
        taken = []

        def free_place(fields, room, away=14.0, near_town=0.0, least=None, steep=9.0):
            """A place in one of the [fields] with so much [room] round it."""
            mask = np.isin(self.number, fields) & (self.room > room) & (self.slope < steep)
            if least is not None:
                mask &= self.room < least
            rows, columns = np.nonzero(mask)
            if not len(rows):
                return None
            x, z = self.grid.x0 + columns * PIXEL, self.grid.z0 + rows * PIXEL
            much = random.random(len(x)) - near_town * self.away[rows, columns] / 100.0
            for tx, tz in taken:
                much = np.where(np.hypot(x - tx, z - tz) < away, -1e9, much)
            best = int(much.argmax())
            if much[best] <= -1e8:
                return None
            taken.append((x[best], z[best]))
            return float(x[best]), float(z[best])

        def of(*kinds):
            return [i for i in range(1, self.count + 1) if self.grows[i] in kinds]

        def put(kind, place, turn=None, **more):
            if place is not None:
                self.things.append({"kind": kind, "at": place, "turn": float(random.uniform(0, 2 * np.pi)) if turn is None else float(turn), **more})
            return place is not None

        # A scarecrow in what birds eat, nearest to the town first.
        fields = sorted(of("barley", "wheat", "beans", "cabbages"), key=lambda i: np.hypot(*np.subtract(self.middle[i], self.around.at)))
        for field in fields[:wanted.get("scarecrow", 0)]:
            put("scarecrow", free_place([field], 6.0))
        for _ in range(wanted.get("barn", 0)):
            put("barn", free_place(of("hay", "pasture", "mown"), 6.0, 60.0, 0.3, least=10.0))
        for _ in range(wanted.get("haystack", 0)):
            put("haystack", free_place(of("hay", "pasture", "mown"), 4.5, 30.0, 0.9, least=9.0))
        for _ in range(wanted.get("trough", 0)):
            put("trough", free_place(of("pasture"), 1.7, 40.0, least=3.4, steep=4.0))
        # Those of a mown field stand in rows, more or less.
        fields, left = of("mown"), wanted.get("haycock", 0)
        for field in fields:
            for x, z in self._in_rows(field, 11.0):
                if left > 0:
                    left -= put("haycock", (x, z), size=float(random.uniform(0.8, 1.2)))
        # The trees that stand alone are among the bushes: build_meadows.py puts them there.
        self.lone_trees = []
        for _ in range(wanted.get("lone_tree", 0)):
            place = free_place(of("clover", "hay", "pasture", "barley", "wheat"), 13.0, 90.0)
            if place is not None:
                self.lone_trees.append(place)
                self.room = np.minimum(self.room, np.hypot(self.x - place[0], self.z - place[1]) - 2.4)
        # And what is known to be there (#503).
        self.placed_trees = [one for one in self.town["placed"] if one["kind"] in self.settings["trees"]]
        for one in self.town["placed"]:
            if one["kind"] in THINGS:
                put(one["kind"], tuple(map(float, one["at"])), one.get("turn"))
        for one in self.things:
            free = {"haystack": 2.6, "barn": 4.2, "haycock": 1.2, "scarecrow": 0.35, "trough": 1.2}[one["kind"]]
            self.room = np.minimum(self.room, np.hypot(self.x - one["at"][0], self.z - one["at"][1]) - free)
        for gate in self.gates:
            if gate["kind"] in ("hedge", "fence", "bank"):
                is_open = bool(random.random() < 0.45)
                away = min((_away_from(path["line"], gate["at"]) for path in self.paths), default=1e3)
                # Who follows a path finds the gate in it open, and none that hangs open across it.
                self.things.append({"kind": "gate", "at": gate["at"], "turn": gate["way"], "open": not gate.get("shut") and (away < IN_GATE or is_open and away > self.settings["gate"]["wide"] + 1.5)})
        for one in self.crossings:
            if one["kind"] in ("stile", "plank", "bridge"):
                self.things.append({"kind": one["kind"], "at": tuple(map(float, one["at"])), "turn": one["way"], **({"long": one["long"]} if "long" in one else {})})
        self._fence()

    def _in_rows(self, field, step):
        way, (mx, mz) = self.ways[field], self.middle[field]
        many = int(np.ceil(90.0 / step))
        for row in range(-many, many + 1):
            for column in range(-many, many + 1):
                u, v = (column + self.random.uniform(-0.2, 0.2)) * step, (row + self.random.uniform(-0.16, 0.16)) * step * 0.9
                x, z = mx + u * np.cos(way) - v * np.sin(way), mz + u * np.sin(way) + v * np.cos(way)
                at_z, at_x = round((z - self.grid.z0) / PIXEL), round((x - self.grid.x0) / PIXEL)
                if 0 <= at_x < self.grid.count and 0 <= at_z < self.grid.count and self.number[at_z, at_x] == field and self.room[at_z, at_x] > 3.0:
                    yield float(x), float(z)

    def _fence(self):
        """The panels of the fences, one after another along each line, and beside the stiles in a hedge."""
        step = self.settings["fence"]["step"]
        for edge in self.edges:
            if edge["kind"] != "fence":
                continue
            for line in self.pieces(edge):
                many = max(round(_length(line) / step), 1)
                long = _length(line) / many
                points = [np.array(_on(line, i * long)[0]) for i in range(many + 1)]
                for one, other in zip(points, points[1:]):
                    middle, way = (one + other) / 2, np.arctan2(*(other - one)[::-1])
                    if at_places(self.grid, np.minimum(self.to_tree, 50.0), *middle[:, None])[0] < -0.6:
                        continue
                    self.things.append({"kind": "hurdle", "at": tuple(map(float, middle)), "turn": float(way), "long": float(np.hypot(*(other - one)))})

    # -- The bushes --------------------------------------------------------------------

    def hedges(self, bushes):
        """The bushes and trees of the hedges, and the trees that stand alone, for build_meadows.py: rows of x, z, the number of the kind in [bushes], its size, how near another may be, and how much it goes before others."""
        how, random = self.settings["hedge"], np.random.default_rng([self.seed, 77])
        names = list(bushes)
        found = []

        def kind_of(kinds):
            return str(random.choice(list(kinds), p=np.array(list(kinds.values())) / sum(kinds.values())))

        for edge in self.edges:
            if edge["kind"] != "hedge":
                continue
            since = random.uniform(0.0, how["trees"]["every"])
            for line in self.pieces(edge, -0.75):
                length, at = _length(line), 0.2
                while at < length:
                    (x, z), way = _on(line, at)
                    aside = random.normal(0.0, 0.24)
                    x, z = x - np.sin(way) * aside, z + np.cos(way) * aside
                    is_tree = since > how["trees"]["every"] * random.uniform(0.6, 1.6)
                    name = kind_of((self.town["hedge_trees"] or how["trees"]["kinds"]) if is_tree else how["kinds"])
                    since = 0.0 if is_tree else since + how["step"]
                    size = random.uniform(*bushes[name]["size"]) * (1.0 if is_tree else how["larger"])
                    if is_tree or random.random() > how["gaps"]:
                        found.append((x, z, names.index(name), size, 0.3 * how["step"], 1.5 + random.random()))
                    at += how["step"] * random.uniform(0.75, 1.25)
        # Along a ditch nobody plants a hedge, but in some towns they plant willows to have the twigs (#500).
        beside = np.random.default_rng([self.seed, 78])
        for edge in self.edges:
            if edge["kind"] != "ditch" or not self.town["hedge_trees"]:
                continue
            side = beside.choice([-1.0, 1.0])
            for line in self.pieces(edge, 1.0):
                at = beside.uniform(1.0, ALONG_DITCH)
                while at < _length(line):
                    (x, z), way = _on(line, at)
                    aside = side * beside.uniform(1.25, 1.9)
                    kinds = self.town["hedge_trees"]
                    name = str(beside.choice(list(kinds), p=np.array(list(kinds.values())) / sum(kinds.values())))
                    size = beside.uniform(*bushes[name]["size"])
                    x, z = x - np.sin(way) * aside, z + np.cos(way) * aside
                    if all(_away_from(path["line"], (x, z)) > BY_PATH for path in self.paths):
                        found.append((x, z, names.index(name), size, 1.0, 2.0))
                    # Some close together, and then none for a while, where they died or somebody needed the sun.
                    at += ALONG_DITCH * beside.uniform(0.35, 0.8) if beside.random() < 0.6 else ALONG_DITCH * beside.uniform(1.4, 3.4)
        for x, z in self.lone_trees:
            name = kind_of(self.town["lone"] or self.settings["lone"])
            found.append((x, z, names.index(name), random.uniform(*bushes[name]["size"]), 1.0, 3.0))
        for one in self.placed_trees:
            found.append((*one["at"], names.index(one["kind"]), one.get("size", 1.0), 1.0, 3.0))
        return np.array(found or np.zeros((0, 6)), float)


class Built:
    """The fields that build_fields.py wrote for the built [world], on its [ground], of all towns, for the tools that come after it; without them it says of every place that there is nothing."""

    def __init__(self, world, ground):
        self.farms = []
        folder = os.path.join(world, "fields")
        path = os.path.join(folder, "fields.json")
        if not os.path.exists(path):
            return
        with open(path, encoding="utf-8") as f:
            self.facts = json.load(f)
        if self.facts["ground"] != ground:
            raise SettingsError("the fields are those of another ground: run build_fields.py first")
        for id in self.facts["towns"]:
            with open(os.path.join(folder, f"{id}.json"), encoding="utf-8") as f:
                about = json.load(f)
            with np.load(os.path.join(folder, f"{id}.npz")) as arrays:
                maps = {name: arrays[name] for name in arrays.files}
            maps["dug"] = np.fromfile(os.path.join(folder, f"{id}_dug.bin"), "<f4").reshape(about["ground"]["count"], -1)
            grid, ground = (grids.Grid(*(about[which][key] for key in ("x", "z", "cell", "count"))) for which in ("map", "ground"))
            self.farms.append((about, maps, grid, ground))

    def dug_at(self, grid):
        """How much higher the ground is made at each place of a [grid] of whole places of the ground."""
        found = np.zeros(grid.shape, np.float32)
        for _, maps, _, ground in self.farms:
            _lay_over(found, grid, maps["dug"], ground)
        return found

    def on(self, grid, what):
        """[what] of the maps lies at each place of [grid], the nearest of each; 0 where there is none."""
        found = np.zeros(grid.shape, np.uint8)
        x, z = grid.places()
        for _, maps, of, _ in self.farms:
            columns, rows = np.rint((x - of.x0) / of.pixel).astype(int), np.rint((z - of.z0) / of.pixel).astype(int)
            inside = (columns >= 0) & (rows >= 0) & (columns < of.count) & (rows < of.count)
            found[inside] = np.maximum(found[inside], maps[what][rows[inside], columns[inside]])
        return found

    def beside(self, x, z, more=0.0):
        """Which places are in a field, or at most so many metres from one."""
        found = np.zeros(np.shape(x), bool)
        for _, maps, of, _ in self.farms:
            away = ndimage.distance_transform_edt(maps["part"] == 0) * of.pixel
            inside = (x >= of.x0) & (z >= of.z0) & (x <= of.x0 + (of.count - 1) * of.pixel) & (z <= of.z0 + (of.count - 1) * of.pixel)
            found[inside] |= at_places(of, away, np.asarray(x)[inside], np.asarray(z)[inside]) <= more
        return found

    def sown(self, x, z):
        """Which places are in a field itself, and not on a footpath or in what is between two."""
        found = np.zeros(np.shape(x), bool)
        for _, maps, of, _ in self.farms:
            columns, rows = np.rint((x - of.x0) / of.pixel).astype(int), np.rint((z - of.z0) / of.pixel).astype(int)
            inside = (columns >= 0) & (rows >= 0) & (columns < of.count) & (rows < of.count)
            found[inside] |= maps["number"][rows[inside], columns[inside]] != ROUGH
        return found

    def stamp(self, meadows):
        """Has the parts of the fields lie in the [meadows], a meadows.Meadows whose settings have a region laid out by them."""
        for about, maps, of, _ in self.farms:
            number = np.array([0, *(meadows.names.index((REGION, part)) + 1 for part in about["parts"])], np.uint8)
            grid = meadows.grid
            x, z = grid.axes()
            columns, rows = np.rint((x - of.x0) / of.pixel).astype(int), np.rint((z - of.z0) / of.pixel).astype(int)
            in_columns, in_rows = (np.flatnonzero((some >= 0) & (some < of.count)) for some in (columns, rows))
            here = np.ix_(in_rows, in_columns)
            part = number[maps["part"][np.ix_(rows[in_rows], columns[in_columns])]]
            meadows.numbers[here] = np.where(part > 0, part, meadows.numbers[here])

    def paths(self):
        """The footpaths, each as x, z and its width."""
        return [np.array(line, float) for about, *_ in self.farms for line in about["paths"].values()]

    def tracks(self):
        """The cart tracks through open land (#503), in the same way."""
        return [np.array(line, float) for about, *_ in self.farms for line in about.get("tracks", {}).values()]

    def hedges(self, bushes):
        """The bushes and trees that Farm.hedges() found, with the numbers that their kinds have among the [bushes] now."""
        names = list(bushes)
        rows = [[x, z, names.index(kind), size, near, first] for about, *_ in self.farms for x, z, kind, size, near, first in about["bushes"]]
        return np.array(rows or np.zeros((0, 6)), float)


class Dug(tiles.Tiles):
    """The heights of the ground as the game has it: with what the [fields], a Built, dug and raised in it."""

    def __init__(self, of, fields):
        super().__init__(of.folder, of.size, of.side, of.pixel)
        self.fields = fields

    def read(self, grid):
        return super().read(grid) + self.fields.dug_at(grid)


def _lay_over(found, grid, values, of):
    """Adds the [values] on the grid [of] to those [found] on [grid], whose places are some of the same."""
    x, z = grid.axes()
    columns, rows = np.rint((x - of.x0) / of.pixel).astype(int), np.rint((z - of.z0) / of.pixel).astype(int)
    in_columns, in_rows = (columns >= 0) & (columns < of.count), (rows >= 0) & (rows < of.count)
    if in_columns.any() and in_rows.any():
        found[np.ix_(in_rows, in_columns)] += values[np.ix_(rows[in_rows], columns[in_columns])]


# -- Lines ----------------------------------------------------------------------------

def _lengths(line):
    return np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(np.asarray(line)[:, :2], axis=0).T))])


def _length(line):
    return float(_lengths(line)[-1])


def _parts(near, lengths, least):
    """The stretches of a line of which each point is [near] something or not: [(near or not, its first point, its last)], of which none is shorter than [least] metres, unless it is all there is."""
    near = np.array(near)
    while True:
        cuts = [0, *(np.flatnonzero(np.diff(near.astype(int))) + 1), len(near) - 1]
        parts = [(bool(near[a]), int(a), int(b)) for a, b in zip(cuts, cuts[1:])]
        short = min(parts, key=lambda part: lengths[part[2]] - lengths[part[1]])
        if len(parts) == 1 or lengths[short[2]] - lengths[short[1]] >= least:
            return parts
        near[short[1]:short[2] + (short is parts[-1])] = not short[0]


def _away_from(line, at):
    """Metres from a line to a place."""
    return float(np.hypot(*(_dense(np.asarray(line, float)[:, :2], 0.5) - np.asarray(at, float)).T).min())


def _on(line, along):
    """((x, z) so many metres along [line], the way that it goes there)."""
    lengths = _lengths(line)
    x, z = (float(np.interp(along, lengths, line[:, i])) for i in (0, 1))
    before, after = (np.array([np.interp(at, lengths, line[:, i]) for i in (0, 1)]) for at in (along - 1.0, along + 1.0))
    return (x, z), float(np.arctan2(after[1] - before[1], after[0] - before[0]))


def smoothed(line, metres):
    """The [line] with a point every metre, without corners sharper than so many metres; its ends stay where they are."""
    line = _dense(line, 0.5)
    more = min(int(4 * metres / 0.5), len(line) - 1)
    if more < 2:
        return line
    # Past its ends it goes on as it came, mirrored through the end: so that stays.
    around = np.concatenate([2 * line[0] - line[more:0:-1], line, 2 * line[-1] - line[-2:-more - 2:-1]])
    found = ndimage.gaussian_filter1d(around, metres / 0.5, axis=0)[more:-more]
    found[0], found[-1] = line[0], line[-1]
    return _dense(found, 1.0)


def crossings_of(line, path):
    """Where [path] crosses [line]: (metres along the line, metres along the path) of each."""
    found = []
    a, b = line[:-1, :2], line[1:, :2]
    along_line, along_path = _lengths(line), _lengths(path)
    low, high = np.minimum(a, b).min(axis=0) - 1.0, np.maximum(a, b).max(axis=0) + 1.0
    for i in np.flatnonzero(np.all((np.maximum(path[:-1], path[1:]) > low) & (np.minimum(path[:-1], path[1:]) < high), axis=1)):
        p, r = path[i], path[i + 1] - path[i]
        s = b - a
        cross = r[0] * s[:, 1] - r[1] * s[:, 0]
        cross = np.where(np.abs(cross) < 1e-12, np.nan, cross)
        t = ((a[:, 0] - p[0]) * s[:, 1] - (a[:, 1] - p[1]) * s[:, 0]) / cross
        u = ((a[:, 0] - p[0]) * r[1] - (a[:, 1] - p[1]) * r[0]) / cross
        for k in np.flatnonzero((t >= 0) & (t < 1) & (u >= 0) & (u < 1)):
            found.append((along_line[k] + u[k] * np.hypot(*s[k]), along_path[i] + t[k] * np.hypot(*r)))
    # One that wavers over the line and back crosses it once, or not at all.
    found.sort(key=lambda one: one[1])
    kept = []
    for one in found:
        if kept and one[1] - kept[-1][1] < 4.0:
            continue
        kept.append(one)
    return kept


def chains(number):
    """The lines between places with another [number]: ((the one, the other), its corners as columns and rows) of each, from where three meet to where they do again, or round."""
    padded = np.pad(number, 1)
    rows, columns = np.nonzero(padded[:, 1:] != padded[:, :-1])
    sides = [((c, r), (c, r + 1), tuple(sorted((padded[r, c], padded[r, c + 1])))) for r, c in zip(rows.tolist(), columns.tolist())]
    rows, columns = np.nonzero(padded[1:] != padded[:-1])
    sides += [((c, r), (c + 1, r), tuple(sorted((padded[r, c], padded[r + 1, c])))) for r, c in zip(rows.tolist(), columns.tolist())]
    # Corner (c, r) of the padded map: between its columns c and c + 1 for the upright ones, and so on; they are brought to one lattice.
    sides = [((a[0] + 1, a[1]), (b[0] + 1, b[1]), pair) if a[0] == b[0] else ((a[0], a[1] + 1), (b[0], b[1] + 1), pair) for a, b, pair in sides]
    at = {}
    for i, (a, b, _) in enumerate(sides):
        at.setdefault(a, []).append(i)
        at.setdefault(b, []).append(i)
    is_end = {corner for corner, some in at.items() if len(some) != 2 or sides[some[0]][2] != sides[some[1]][2]}
    used, found = [False] * len(sides), []

    def follow(corner, side):
        line, pair = [corner], sides[side][2]
        while True:
            used[side] = True
            a, b, _ = sides[side]
            corner = b if corner == a else a
            line.append(corner)
            if corner in is_end:
                break
            side = next((one for one in at[corner] if not used[one]), None)
            if side is None:
                break
        # In the pixels of [number], whose first is at 0; a corner lies half a pixel before it.
        found.append((tuple(int(one) for one in pair), np.array(line, float) - 1.0))

    for corner in sorted(is_end):
        for side in at[corner]:
            if not used[side]:
                follow(corner, side)
    for side in range(len(sides)):
        if not used[side]:
            follow(sides[side][0], side)
    return found

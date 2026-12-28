"""The small lakes and the ponds (#443; docs/design/world-building.md, "The small lakes"): build_ground.py presses them into the finished ground, after the
roads and the ways up into the mountains, by data/world/small_lakes.json. The four lakes of the layout are waters.py's.

- **Where**: some are put there by hand ("by_hand"), and the others were found by find_small_lakes.py, by the rules of the same file ("found"). Each is a line of
  places with half its width at each; one place makes a pond. From that comes its shape, with bays and points by noise of its own, and islets.
- **Its level** is that of the brook that leaves it, where that leaves, so nothing is dammed up and the brook goes on as it was. Above the lake the brook comes down
  to it over its last metres. Without a brook it is just below the lowest ground round it.
- **The ground**: a bed that gets deeper from the shore on, gently or steeply by the place, and a shore that is above the water all round, and goes over into what
  was there: up a bank, or down behind a low rim. Nothing changes on a road, by a river of the layout, or farther off than REACH.
- **The brooks**: one that runs through a lake becomes two, the one that ends in it and the one that begins in it. One that joined it in the lake ends in the lake.
- **What was there stays known** (climbs.py, Uncut): the forests grow on the ground as it was, and then what stands in the water goes.

What the other tools read is in water.json, "small_lakes", and small_lakes.npy: for each, how many metres each place lies inside its shore. Built is that.
"""

import json
import os

import numpy as np
from scipy import ndimage

import grids
import noise
import roads
import streams
from noise import smoothstep
from streams import DEPTH, LEVEL, STEP, WIDTH, X, Z

NAME = "small_lakes.json"
FILE = "small_lakes.npy"
SETTINGS = os.path.join(os.path.dirname(roads.SETTINGS), NAME)  # those of the continent
KEYS = {"_comment", "kinds", "by_hand", "rules", "found"}
# What a kind of lake says, with what it is when it doesn't.
KIND = {
    "dark": 0.0,  # how black its water is, 0 to 1
    "clear": 0.0,  # or how clear, as that of a tarn
    "depth": 2.0,  # metres: about how deep it is far from its shore; it need not be large enough for that
    "bed": [0.15, 0.4],  # tangents of its bed at the shore: where that is gentle, and where it is steep
    "bank": [0.15, 0.4],  # and of the ground that goes up from there
    "ragged": 0.5,  # how uneven its shore is, 0 to 1
    "ground": {},  # which shores of beds_and_banks.json it favours, and how much
    "round": {},  # what it does to the ground up to so many metres round it, which is "reach", at least and at most, and the rest as a cause of ground_causes.json has it: the green round an oasis
    "opens": [2.0, 6.0],  # metres of shore round it where the trees of a forest go: at least, and at most
    "trees": {},  # which stand round it then, and how common each is
    "each": 0.0,  # how many of them there are on ten metres of its shore
    "fallen": {},  # which trunks lie in it, of fallen.json, and how common each is
    "lies": 0.0,  # how many of them there are on a hundred metres of its shore
}
LAKE = {"id": None, "kind": None, "line": None, "name": "", "about": "", "islets": [], "depth": 0.0, "level": None, "in": "", "look": None, "from": None, "ragged": None}

FINE = 2  # places of its shape for each of the ground, along a side
NARROWEST = 2.2  # metres: what is less wide than twice that is no part of a lake
ISLAND = 14.0  # m2: what is smaller is none, but water
REACH = 46.0  # metres round a lake within which it shapes the ground
FADES = 30.0  # from there on it does so less
FREEBOARD = 0.22  # metres that a lake without a brook lies below the lowest ground round it, but for a tenth of that
RIM = (0.1, 0.24, 0.5, 5.0, 0.24)  # the ground beside it is above it by so much at least, and so much more for each metre, up to that; for so many metres; and then falls off by this tangent
LEDGE = (12.0, 1.1)  # and from so many metres on by so much more, as on a ledge in the mountains
SHALLOWEST = 0.03  # metres of water at its very edge
OVER_SEA = 0.14  # metres that a bed is above the level of the sea at least: that is drawn wherever the ground is lower, so its foam would shine through
EVEN = (1.6, 0.12)  # but where the ground was deeper than the lake would have it, its bed goes down from there so many times as steep, and by so much more with each metre: or its edge, drawn from one vertex to the next, would be one of straight pieces
STEEPER = 0.02  # how much steeper its bank gets with each metre
COMES_DOWN = (0.1, 0.035)  # tangent: how a brook comes down to a lake, and how much more a metre before that
INTO = 2.4  # metres that a brook goes on in a lake where it begins or ends: its ribbon goes over into the lake there
BY_BROOK, AND_ON = 15.0, 15.0  # metres round a lake within which the beds of the brooks are cut again, and how much farther without a new bank: that of the last metre would lie across them
KEEP_RIVER, KEEP_ROAD, KEEP_LAKE = (3.0, 8.0), (2.2, 5.0), (4.0, 10.0)  # metres beside a river of the layout, a road and another small lake that stay as they are, and over which that ends
BESIDE = (1.2, 20.0)  # as streams.BESIDE: metres above a lake, and away from it, over which the ground gets less wet
OUTLET = 7.0  # metres round the place where a brook leaves a lake in which the lake's surface goes over into the brook


class SettingsError(ValueError):
    pass


def read_settings(path=SETTINGS):
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
    if set(settings) - KEYS or not {"kinds", "by_hand"} <= set(settings):
        raise SettingsError(f"it must have \"kinds\" and \"by_hand\", and can have {', '.join(sorted(KEYS))}")
    settings = {"rules": [], "found": [], **settings}
    for name, kind in settings["kinds"].items():
        if set(kind) - set(KIND):
            raise SettingsError(f"the kind {name} can't have {', '.join(sorted(set(kind) - set(KIND)))}")
        settings["kinds"][name] = {**KIND, **kind}
    seen = set()
    for lake in settings["by_hand"] + settings["found"]:
        what = f"the lake {lake.get('id', '?')}"
        missing = {key for key, value in LAKE.items() if value is None and key in ("id", "kind", "line")} - set(lake)
        if missing or set(lake) - set(LAKE):
            raise SettingsError(f"{what} needs {', '.join(sorted(missing)) or 'nothing more'}, and can't have {', '.join(sorted(set(lake) - set(LAKE))) or 'nothing it has'}")
        if lake["id"] in seen:
            raise SettingsError(f"{what} is there twice")
        seen.add(lake["id"])
        if lake["kind"] not in settings["kinds"]:
            raise SettingsError(f"{what} is of an unknown kind, {lake['kind']}")
        if not lake["line"] or any(len(point) != 3 or point[2] < NARROWEST for point in lake["line"] + lake.get("islets", [])):
            raise SettingsError(f"{what}: \"line\" and \"islets\" are lists of points with x, z and half how wide it is there, {NARROWEST} m at least")
    return settings


def beside(spec):
    """The settings that lie beside the layout [spec], or None: they fit that layout only."""
    path = os.path.join(os.path.dirname(os.path.abspath(spec)), NAME)
    return read_settings(path) if os.path.exists(path) else None


def lakes_of(settings):
    """All lakes of the [settings], with what they do not say."""
    return [{**LAKE, **lake} for lake in settings["by_hand"] + settings["found"]] if settings else []


def shaping(settings):
    """What of the [settings] changes the ground: neither the rules nor what is said about a lake."""
    return settings and {"kinds": settings["kinds"], "lakes": [{key: value for key, value in lake.items() if key not in ("name", "about", "look", "from")} for lake in lakes_of(settings)]}


# -- The shape -------------------------------------------------------------------------


def window(lake, pixel, more):
    """A Grid of whole pixels round a [lake], with [more] metres on every side of what it can reach."""
    line = np.array(lake["line"], float)
    reach = 1.7 * line[:, 2].max() + more
    least, most = line[:, :2].min(axis=0) - reach, line[:, :2].max(axis=0) + reach
    first = np.floor(least / (4 * pixel)) * 4 * pixel
    return grids.Grid(float(first[0]), float(first[1]), pixel, int(np.ceil((most - first).max() / pixel)) + 1)


def shape_of(lake, kind, grid, seed):
    """How many metres each place of [grid] lies inside the shore of a [lake] of that [kind], below 0 outside it. It is a whole: what noise cuts off is no part of it."""
    fine = grids.Grid(grid.x0, grid.z0, grid.pixel / FINE, (grid.count - 1) * FINE + 1)
    x, z = fine.places()
    line = np.array(lake["line"], float)
    ragged = kind["ragged"] if lake["ragged"] is None else lake["ragged"]
    size = float(np.exp(np.log(line[:, 2]).mean()))

    def rough(channel, wavelength, octaves):
        return noise.fractal(x, z, seed, f"lake_{lake['id']}_{channel}", wavelength, octaves)

    # Bays and points as large as it is wide, and then smaller ones.
    bent = 0.75 * ragged * size
    x, z = x + bent * rough("east", 2.6 * size, 2), z + bent * rough("south", 2.6 * size, 2)
    if len(line) == 1:
        line = np.concatenate([line, line + [0.5, 0.0, 0.0]])
    inside = np.full(fine.shape, -np.inf)
    for a, b in zip(line, line[1:]):
        way = (b - a)[:2]
        t = np.clip(((x - a[0]) * way[0] + (z - a[1]) * way[1]) / (way @ way), 0.0, 1.0)
        t = t * t * (3.0 - 2.0 * t) if len(line) > 2 else t
        inside = np.maximum(inside, a[2] + t * (b[2] - a[2]) - np.hypot(x - a[0] - np.clip(((x - a[0]) * way[0] + (z - a[1]) * way[1]) / (way @ way), 0.0, 1.0) * way[0],
                                                                       z - a[1] - np.clip(((x - a[0]) * way[0] + (z - a[1]) * way[1]) / (way @ way), 0.0, 1.0) * way[1]))
    x, z = fine.places()
    inside += ragged * (0.85 * size * noise.fractal(x, z, seed, f"lake_{lake['id']}_bays", 1.5 * size, 2) + min(0.16 * size, 2.6) * noise.fractal(x, z, seed, f"lake_{lake['id']}_edge", 9.0, 2))
    for i, (at_x, at_z, wide) in enumerate(lake["islets"]):
        away = np.hypot(x - at_x, (z - at_z) * 1.25) - wide * np.exp(0.5 * noise.fractal(x, z, seed, f"lake_{lake['id']}_islet_{i}", 2.0 * wide, 2))
        inside = np.minimum(inside, away)
    pixel = fine.pixel
    # Without what is too narrow, in one piece, and without the smallest islands.
    core = ndimage.distance_transform_edt(inside > 0.0) * pixel > NARROWEST
    if not core.any():
        raise SettingsError(f"the lake {lake['id']} is too small to be one")
    water = (ndimage.distance_transform_edt(~core) * pixel <= NARROWEST) & (inside > 0.0)
    parts, _ = ndimage.label(water)
    water = parts == np.bincount(parts.ravel())[1:].argmax() + 1
    dry, count = ndimage.label(~water)
    areas = np.bincount(dry.ravel(), minlength=count + 1) * pixel * pixel
    areas[0] = np.inf
    water |= areas[dry] < ISLAND
    found = ndimage.distance_transform_edt(water) - ndimage.distance_transform_edt(~water)
    found = (found - 0.5 * np.sign(found)) * pixel
    return ndimage.gaussian_filter(found, 1.0 / pixel, mode="nearest")[::FINE, ::FINE].astype(np.float64)


def circular(inside, pixel):
    """How much a lake is like a circle, 0 to 1: the share of the smallest circle round its middle that holds it, that it fills."""
    rows, columns = np.nonzero(inside > 0)
    away = np.hypot(rows - rows.mean(), columns - columns.mean()).max() + 0.5
    return len(rows) / (np.pi * away * away)


# -- Into the ground -------------------------------------------------------------------


class Placed:
    """A lake in the ground: its [lake] and its [kind] of the settings, the [part] of the whole ground round it with its [grid], how far each place is [inside], its
    [level], which brooks run [into] it and which one [out] of it, by their ids."""

    def __init__(self, lake, kind, part, grid, inside):
        self.lake, self.kind, self.part, self.grid, self.inside = lake, kind, part, grid, inside
        self.level, self.into, self.out, self.outlet = None, [], None, None

    def inside_at(self, x, z):
        at = [(np.asarray(z) - self.grid.z0) / self.grid.pixel, (np.asarray(x) - self.grid.x0) / self.grid.pixel]
        return ndimage.map_coordinates(self.inside, at, order=1, mode="constant", cval=-REACH)


class SmallLakes:
    """Presses the lakes of the [settings] into [ground], the heights of the whole world at [grid] (they are changed), with the lines of the [rivers] of the layout; the
    list of [brooks], each a streams.Stream; and the lines of the [roads] in it (x, z and how wide). A river is as in water.json: x, z, and how far its banks are last. [drained] and [wetness] are changed too. [sea_level] is that of the sea. The brooks are
    then those of [self.brooks], and [self.problems] says what does not fit."""

    def __init__(self, seed, rivers, brooks, road_lines, settings, grid, ground, drained=None, wetness=None, sea_level=0.0):
        self.sea_level, self.seed, self.grid, self.ground, self.brooks = sea_level, seed, grid, ground, list(brooks)
        self.problems, self.lakes = [], []
        self.keeps = [(line[:, [0, 1, -1]], *KEEP_RIVER) for line in rivers]
        self.keeps += [(np.column_stack([line[:, :2], line[:, 2] / 2]), *KEEP_ROAD) for line in road_lines]
        self.drained, self.wetness = drained, wetness
        for lake in lakes_of(settings):
            self.press(lake, settings["kinds"][lake["kind"]])

    def press(self, lake, kind):
        """Presses one [lake] of that [kind] into the ground: a Placed, or None."""
        drained, wetness = self.drained, self.wetness
        placed = self.place(lake, kind)
        if placed is None:
            return None
        self.lakes.append(placed)
        self._split_brooks(placed)
        if placed.level is None:
            placed.level = self.level_without_brook(placed) if lake["level"] is None else float(lake["level"])
        before = self.ground[placed.part].copy()
        new = self.shaped(placed, before.astype(np.float64))
        self.ground[placed.part] = new.astype(self.ground.dtype)
        self._cut_brooks(placed)
        inside = placed.inside
        if drained is not None:
            drained[placed.part][inside > -2.0] = 0.0
        if wetness is not None:
            above = np.maximum(self.ground[placed.part] - placed.level, 0.0)
            wet = np.where(inside > 0, 1.0, np.exp(-above / BESIDE[0] - np.maximum(-inside, 0.0) / BESIDE[1]))
            wetness[placed.part] = np.maximum(wetness[placed.part], np.rint(255.0 * wet).astype(np.uint8))
        return placed

    def place(self, lake, kind):
        """The Placed [lake], without a level still, or None where it does not lie in this world."""
        pixel, half = self.grid.pixel, (self.grid.count - 1) * self.grid.pixel / 2
        grid = window(lake, pixel, REACH + 2 * pixel)
        first = [round((start - origin) / pixel) for start, origin in ((grid.z0, self.grid.z0), (grid.x0, self.grid.x0))]
        if min(first) < 0 or max(first) + grid.count > self.grid.count:
            self.problems.append(f"{lake['id']}: it lies at the edge of the world, which goes {half:g} m from the middle")
            return None
        part = np.s_[first[0]:first[0] + grid.count, first[1]:first[1] + grid.count]
        return Placed(lake, kind, part, grid, shape_of(lake, kind, grid, self.seed))

    def level_without_brook(self, placed):
        beside = self.ground[placed.part][(placed.inside < -1.0) & (placed.inside > -6.0)]
        return round(float(np.percentile(beside, 10)) - FREEBOARD, 2)

    def shaped(self, placed, ground):
        """[ground], that of its part, with the bed and the shore of a [placed] lake in it."""
        lake, kind, inside, level = placed.lake, placed.kind, placed.inside, placed.level
        x, z = placed.grid.places()

        def rough(channel, wavelength, octaves):
            return noise.fractal(x, z, self.seed, f"lake_{lake['id']}_{channel}", wavelength, octaves)

        size = float(np.array(lake["line"], float)[:, 2].max())
        depth = lake["depth"] or kind["depth"]
        # One side is steep, and the other gentle.
        steep = smoothstep(0.5 + 1.6 * rough("steep", np.clip(2.2 * size, 24.0, 90.0), 2))
        bed, bank = (some[0] + (some[1] - some[0]) * steep for some in (kind["bed"], kind["bank"]))
        deep = depth * (1.0 + 0.35 * rough("bed", np.clip(1.5 * size, 14.0, 50.0), 3))
        under = np.maximum(inside, 0.0)
        water = level - np.maximum(deep * (1.0 - np.exp(-bed * under / deep)), SHALLOWEST)
        out = np.maximum(-inside, 0.0)
        at_edge, more, up_to, wide, falls = RIM
        least = level + np.minimum(at_edge + more * out, up_to) - falls * np.maximum(out - wide, 0.0) - LEDGE[1] * np.maximum(out - LEDGE[0], 0.0)
        bank = bank * (1.0 + 0.35 * rough("bank", 13.0, 2))
        detail = np.clip(ground - ndimage.gaussian_filter(ground, 4.0, mode="nearest"), -0.5, 0.5) * smoothstep(out / 5.0)
        most = np.maximum(level + at_edge + bank * out + STEEPER * out * out + detail, least)
        beside = np.clip(ground, least, most)
        fades = 1.0 - smoothstep((out - FADES) / (REACH - FADES))
        beside = ground + self.kept(placed.grid) * fades * (beside - ground)
        deepest = level - SHALLOWEST - EVEN[0] * bed * under - EVEN[1] * under * under
        bed = np.maximum(np.minimum(water, ground), np.minimum(deepest, water))
        return np.where(inside > 0.0, np.maximum(bed, np.minimum(self.sea_level + OVER_SEA, level - SHALLOWEST)), beside)

    def kept(self, grid):
        """How much of the ground at [grid] may change beside a lake, 0 to 1."""
        keep, far = np.ones(grid.shape, np.float32), grid.count * grid.pixel + 60.0
        for line, more, over in self.keeps:
            here = (np.abs(line[:, 0] - grid.x0 - far / 2) < far / 2 + 60.0) & (np.abs(line[:, 1] - grid.z0 - far / 2) < far / 2 + 60.0)
            if here.any():
                roads._keep_off(keep, np.ascontiguousarray(line[here], np.float64), more, over, grid.x0, grid.z0, grid.pixel)
        # And the shores of the lakes that are there already.
        x, z = grid.places()
        for other in self.lakes:
            if other.grid is not grid and abs(other.grid.x0 - grid.x0) < far + other.grid.count * grid.pixel and abs(other.grid.z0 - grid.z0) < far + other.grid.count * grid.pixel:
                keep *= smoothstep((-other.inside_at(x, z) - KEEP_LAKE[0]) / KEEP_LAKE[1])
        return keep

    # -- The brooks ------------------------------------------------------------------------

    def _split_brooks(self, placed):
        """Ends the brooks that come to a lake in it, has the one that leaves it begin there, and gives the lake its level."""
        name = placed.lake["id"]
        near, through = [], None
        grid = placed.grid
        for stream in self.brooks:
            line = stream.line
            here = (line[:, X] > grid.x0) & (line[:, X] < grid.x0 + (grid.count - 1) * grid.pixel) & (line[:, Z] > grid.z0) & (line[:, Z] < grid.z0 + (grid.count - 1) * grid.pixel)
            if not here.any():
                continue
            wet = np.zeros(len(line), bool)
            wet[here] = placed.inside_at(line[here, X], line[here, Z]) > 0.0
            if wet.any():
                near.append((stream, np.flatnonzero(wet)))
        leaving = [(stream, wet) for stream, wet in near if wet[-1] < len(stream.line) - 1]
        if len(leaving) > 1:
            self.problems.append(f"{name}: {len(leaving)} brooks leave it: {', '.join(stream.id for stream, _ in leaving)}")
            leaving.sort(key=lambda one: -float(one[0].water[-1]))
        if not leaving:
            if near:
                self.problems.append(f"{name}: brooks end in it, and none leaves it: {', '.join(stream.id for stream, _ in near)}")
            return
        through, wet = leaving[0]
        first, last = int(wet[0]), int(wet[-1])
        # No higher than what comes in, or it would run back.
        placed.level = float(through.line[last + 1, LEVEL])
        level = placed.level
        more = int(np.ceil(INTO / STEP))
        old = through.line
        above = None
        if first > 1:
            end = min(first + 1, last)
            above = streams.Stream(old[:end + 1].copy(), through.water[:end + 1].copy(), name, None)
            above.id, above.name = f"{through.id}_above_{name}", ""
            if first > len(old) - last and through.name:
                above.name, above.id = through.name, through.id
                through.id, through.name = f"{through.id}_below_{name}", ""
        begins = max(last - more, 0)
        through.line, through.water = old[begins:].copy(), through.water[begins:].copy()
        through.line[:last + 1 - begins, LEVEL] = level
        through.begins_in = name
        placed.out, placed.outlet = through, through.line[last + 1 - begins, :2].copy()
        for stream in self.brooks:
            if stream.into is through and stream.at is not None:
                if stream.at <= first and above is not None:
                    stream.into = above
                elif stream.at > last:
                    stream.at -= begins
                else:
                    # It joined it in what is the lake now.
                    stream.into, stream.at = name, None
        comes = [above] if above is not None else []
        for stream, wet in near:
            if stream is through:
                continue
            end = min(int(wet[0]) + 1, len(stream.line) - 1)
            if stream.into != name and int(wet[-1]) < len(stream.line) - 1:
                continue  # A problem that is known already.
            stream.line, stream.water, stream.into, stream.at = stream.line[:end + 1].copy(), stream.water[:end + 1].copy(), name, None
            comes.append(stream)
        for stream in list(self.brooks):
            if stream.into == name and stream not in comes and stream is not through:
                # It ended at the very edge of it.
                self.problems.append(f"{name}: {stream.id} joins {through.id} where that enters it")
        for stream in comes:
            line = stream.line
            left = np.arange(len(line))[::-1] * STEP - STEP
            coming = level + np.maximum(COMES_DOWN[0] + COMES_DOWN[1] * left, 0.0) * np.maximum(left, 0.0)
            if (line[:, LEVEL] < level - 0.02).any():
                self.problems.append(f"{name}: {stream.id} lies {level - line[:, LEVEL].min():.2f} m below it where it comes to it")
            line[:, LEVEL] = np.maximum(np.minimum(line[:, LEVEL], coming), level)
            placed.into.append(stream)
        if above is not None:
            self.brooks.insert(self.brooks.index(through) + 1, above)

    def _cut_brooks(self, placed):
        """The beds of the brooks near a lake, in its new shore."""
        ground = self.ground[placed.part]
        wet = placed.inside > 0.0
        lowest = np.full(ground.shape, -np.inf, np.float32)
        scratch = np.full(ground.shape, np.inf, np.float32), np.zeros(ground.shape, np.int32)
        grid, some = placed.grid, []
        for stream in self.brooks:
            line = stream.line
            here = (np.minimum(line[:, X] - grid.x0, line[:, Z] - grid.z0) > 0) & (np.maximum(line[:, X] - grid.x0, line[:, Z] - grid.z0) < (grid.count - 1) * grid.pixel)
            if not here.any():
                continue
            inside = np.full(len(line), -np.inf)
            inside[here] = placed.inside_at(line[here, X], line[here, Z])
            for lower, more in ((False, BY_BROOK), (True, BY_BROOK + AND_ON)):
                at = np.flatnonzero(inside > -more)
                if len(at):
                    some += [(stream, lower, run) for run in np.split(at, np.flatnonzero(np.diff(at) > 1) + 1)]
        # First what is raised, of all of them, or one would dam up another.
        for lower in (False, True):
            for stream, lowers, at in some:
                if lowers != lower:
                    continue
                part = stream.line[at]
                streams._shape(ground, wet, lowest, *scratch, (part[:, Z] - grid.z0) / grid.pixel, (part[:, X] - grid.x0) / grid.pixel, part[:, LEVEL], part[:, WIDTH], part[:, DEPTH], grid.pixel, lower)
        for stream, lowers, at in some:
            if not lowers:
                continue
            part = stream.line[at]
            rows, columns = (part[:, Z] - grid.z0) / grid.pixel, (part[:, X] - grid.x0) / grid.pixel
            streams._clear(ground, wet, lowest, rows, columns, part[:, LEVEL])
            level = np.maximum(part[:, LEVEL], np.where(placed.inside_at(part[:, X], part[:, Z]) > 0.0, -np.inf, streams.heights_at(ground, rows, columns, True) + streams.LIES_ON))
            if stream is placed.out:
                # It leaves at the level of the lake, and goes down from there.
                level = np.minimum(level, placed.level)
            stream.line[at, LEVEL] = np.maximum.accumulate(level[::-1])[::-1]

    # -- What is known of them ---------------------------------------------------------------

    def ponds(self):
        """The places in the water of each, x and z, and how far apart those are, for the pictures."""
        return [(np.column_stack([axis[placed.inside > 0.0] for axis in placed.grid.places()]), placed.grid.pixel) for placed in self.lakes]

    def describe(self):
        """(What water.json says of them, what FILE holds: how far each place round each lies inside it, one lake after another.)"""
        found, layers, first = [], [], 0
        for placed in self.lakes:
            lake, kind, grid, inside = placed.lake, placed.kind, placed.grid, placed.inside
            deepest = np.unravel_index(inside.argmax(), inside.shape)
            water = inside > 0
            found.append({
                "id": lake["id"], "name": lake["name"], "kind": lake["kind"], "level": round(placed.level, 3), "dark": kind["dark"], "clear": kind["clear"], "ground": kind["ground"], "round": kind["round"], "in": lake["in"],
                "at": [grid.x0 + float(deepest[1]) * grid.pixel, grid.z0 + float(deepest[0]) * grid.pixel], "area": round(float(water.sum()) * grid.pixel ** 2),
                "deep": round(float((placed.level - self.ground[placed.part])[water].max()), 2),
                "x0": grid.x0, "z0": grid.z0, "count": grid.count, "first": first,
                "brooks": [stream.id for stream in placed.into], "out": placed.out.id if placed.out is not None else "",
                "outlet": [round(float(v), 2) for v in placed.outlet] if placed.outlet is not None else [], "inlets": [[round(float(v), 2) for v in stream.line[-1, :2]] for stream in placed.into],
            })
            layers.append(inside.astype("<f4").ravel())
            first += grid.count ** 2
        return found, np.concatenate(layers) if layers else np.zeros(0, "<f4")


# -- What can be wrong with one -----------------------------------------------------------

ROUNDEST = 0.72  # of the smallest circle that holds it: a lake that fills more is one
HANGS = 0.02  # metres that the ground beside a lake may lie under its water, but where a brook is
BY_MOUTH = 3.5  # metres beside the water of a brook where it may


def faults(inside, level, ground, grid, brooks):
    """What is wrong with a lake that has places so far [inside] its shore and that [level], in the [ground] round it at [grid], with the lines of the [brooks] there."""
    found = []
    round_as = circular(inside, grid.pixel)
    if round_as > ROUNDEST:
        found.append(f"it is a circle, for {round_as:.0%}")
    water = inside > 0.0
    parts, count = ndimage.label(water)
    if count != 1:
        found.append(f"it is in {count} pieces")
    if (ground[water] > level - 0.005).any():
        found.append(f"its bed comes {float((ground[water] - level).max()):.2f} m above it")
    beside = ndimage.binary_dilation(water, np.ones((3, 3)), 2) & ~water
    rows, columns = np.nonzero(beside & (ground < level + HANGS))
    if len(rows) and len(brooks):
        x, z = grid.x0 + columns * grid.pixel, grid.z0 + rows * grid.pixel
        away = np.min([np.hypot(x[:, None] - line[None, :, X], z[:, None] - line[None, :, Z]).__sub__(line[None, :, WIDTH] / 2).min(axis=1) for line in brooks], axis=0)
        rows, columns = rows[away > BY_MOUTH], columns[away > BY_MOUTH]
    if len(rows):
        found.append(f"its shore is {level - float(ground[rows, columns].min()):.2f} m under it at {len(rows)} places, the first at {grid.x0 + columns[0] * grid.pixel:.0f}, {grid.z0 + rows[0] * grid.pixel:.0f}")
    return found


# -- For the other tools -----------------------------------------------------------------


ROUND, ROUND_ENDS = "round_", 7.0  # the names of what the lakes of a kind do to the ground round them, and metres over which that ends


class Built:
    """The small lakes of a built world, in the folder of its ground: [lakes] as water.json has them, each with its "grid" and how far each place is "inside"."""

    def __init__(self, folder, facts=None):
        if facts is None:
            with open(os.path.join(folder, "water.json"), encoding="utf-8") as f:
                facts = json.load(f)
        self.lakes = facts.get("small_lakes", [])
        path = os.path.join(folder, FILE)
        values = np.load(path) if self.lakes else np.zeros(0)
        for lake in self.lakes:
            pixel = 2.0
            lake["grid"] = grids.Grid(lake["x0"], lake["z0"], pixel, lake["count"])
            lake["inside"] = values[lake["first"]:lake["first"] + lake["count"] ** 2].reshape(lake["count"], lake["count"])

    def near(self, x, z, within=REACH):
        """Of each lake that any of the places can be near: (its number, which of the places, how far each of those lies inside it)."""
        x, z = np.asarray(x, np.float64), np.asarray(z, np.float64)
        if not x.size:
            return
        x0, z0, x1, z1 = x.min(), z.min(), x.max(), z.max()
        for number, lake in enumerate(self.lakes):
            grid = lake["grid"]
            end = (grid.count - 1) * grid.pixel
            if grid.x0 > x1 or grid.z0 > z1 or grid.x0 + end < x0 or grid.z0 + end < z0:
                continue
            here = np.nonzero((x >= grid.x0) & (x <= grid.x0 + end) & (z >= grid.z0) & (z <= grid.z0 + end))
            if not len(here[0]):
                continue
            inside = ndimage.map_coordinates(lake["inside"], [(z[here] - grid.z0) / grid.pixel, (x[here] - grid.x0) / grid.pixel], output=np.float64, order=1, mode="nearest")
            some = inside > -within
            if some.any():
                yield number, tuple(axis[some] for axis in here), inside[some]

    def at(self, x, z, within=REACH):
        """(How far each place lies inside the nearest lake, -inf when it is farther than [within] from any; the number of that lake, or -1)."""
        found, which = np.full(np.shape(x), -np.inf), np.full(np.shape(x), -1)
        for number, here, inside in self.near(x, z, within):
            nearer = inside > found[here]
            found[here], which[here] = np.where(nearer, inside, found[here]), np.where(nearer, number, which[here])
        return found, which

    def as_causes(self):
        """What those of each kind do to the ground round them, as the settings of a cause in ground_causes.json."""
        return {ROUND + lake["kind"]: {key: value for key, value in lake["round"].items() if key != "reach"} for lake in self.lakes if lake.get("round")}

    def on(self, grid, seed):
        """How much of each of as_causes() there is at the places of [grid], 0 to 1; only of those that are there."""
        x, z = grid.places()
        found = {}
        for number, here, inside in self.near(x, z):
            lake = self.lakes[number]
            if not lake.get("round"):
                continue
            least, most = lake["round"]["reach"]
            # It ends unevenly, and not at once.
            ends = least + (most - least) * np.clip(0.5 + 1.5 * noise.fractal(x[here], z[here], seed, "round_lakes", 27.0, 3), 0.0, 1.0)
            much = found.setdefault(ROUND + lake["kind"], np.zeros(grid.shape, np.float32))
            much[here] = np.maximum(much[here], 1.0 - smoothstep((-inside - ends) / ROUND_ENDS + 0.5))
        return found

    def level_at(self, x, z, within=14.0, nothing=-1e6):
        """The level of the lake that each place is in or within so many metres of, and far below everything elsewhere."""
        _, which = self.at(x, z, within)
        levels = np.array([lake["level"] for lake in self.lakes] + [nothing])
        return levels[which].astype(np.float32)

    def water_of(self, lake, height):
        """Which places of the grid of a [lake] are under its water, where the ground has this [height]."""
        return (lake["inside"] > 0.0) & (height < lake["level"])

    @staticmethod
    def look_of(lake):
        """What the shader and the game are told of its water, where they have how wide a river is: 0 for a lake as the large ones are, down to -1 for one as black as it can be,
        and from -2 down to -3 for one as clear as that."""
        return -2.0 - lake["clear"] if lake["clear"] > 0.0 else -lake["dark"]

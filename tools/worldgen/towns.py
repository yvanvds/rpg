"""What stands where in the towns (#493; docs/design/world-building.md, "The towns"): each house of data/world/towns/<settlement>.json gets its height on the ground that is there, and where that rises too
much under it, a little of the ground is dug away, and on a slope the lower side is raised with that. build_towns.py writes it, and Built reads that for the tools that come after it.

A house looks along +z of its own, and is built for level ground at its height 0 (tools/houses/). Its floors are a step higher. So it stands as high as the highest ground under it, but for what fits under
its floors, and where the ground falls away its walls go on down in stones, and more steps go to its doors.
"""

import json
import os
import re

import numpy as np

import farmland
import grids
import tiles
import town_plan
from stands import SettingsError

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SETTINGS = os.path.join(REPO, "data", "world", "towns")
# How high the ground may stand against a house, over its height 0: what is under its floors, and against its walls. The lowest floor is 0.24 m.
UNDER, AGAINST = 0.08, 0.2
# And how far it may fall away under it: the stones of its walls go down for 1 m.
FALLS = 0.8
# The most that is dug away for one, in metres. Where it takes more, the house is better turned or moved.
MOST_DUG = 2.5
# On a slope no more than so much is dug away while the ground under its lower side can be raised, by at most so much: people level a place with what they dug.
DUG_FIRST, MOST_RAISED = 1.8, 1.4
# A house in a bank is "sunk" so far into the ground, in metres, at least and at most: under 0.3 m one doesn't see it, and over 1.6 m the bank round its yard is higher than who stands there.
SUNK = (0.3, 1.6)
# What is dug away goes on for so many metres round the house, and then up again by so much in a metre.
ROUND, BANK = 1.6, 0.6
# How near a house is to what it may not stand in, in metres: the edge of a road and of the water, what stands or lies somewhere, a field, and another house.
OFF = {"road": 0.6, "water": 4.0, "tree": 0.6, "rock": 0.3, "field": 0.5, "path": 0.8, "house": 1.5}
# A house of a town that is laid out can stand outside the land of its settlement, when it is at most so far from one of the town's streets: that land is a circle, and a town isn't.
FROM_STREET = 60.0
# What is on the shore of a lake stands so far over it at least; and a house over the water may be so far outside the land of its settlement.
DRY, OVER_THE_WATER = 0.15, 80.0
AROUND, CELL = 7.0, 0.5  # Of the ground that finish_towns.gd gets, how far round the house it goes, and how fine it is.


def read_settings(folder=SETTINGS, layout=None):
    """{settlement: its houses}, each with "house", "at", "faces" and "id", in the order of their names; {} without any file. With the [layout] it also has to be the land of that settlement."""
    towns, known = {}, set()
    for name in sorted(os.listdir(folder)) if os.path.isdir(folder) else []:
        if not name.endswith(".json"):
            continue
        id = name[:-5]
        with open(os.path.join(folder, name), encoding="utf-8") as f:
            try:
                about = json.load(f)
            except ValueError as error:
                raise SettingsError(f"{name}: {error}") from error
        houses = about.get("houses") if isinstance(about, dict) else None
        if not isinstance(houses, list):
            raise SettingsError(f"{name} has no list of \"houses\"")
        town_plan.check(name, about)
        for one in houses:
            what = f"{name}: {one.get('house', 'a house without a name') if isinstance(one, dict) else one}"
            if not isinstance(one, dict) or set(one) - {"id", "over", "sunk", "on", "dice"} != {"house", "at", "faces"} or not re.fullmatch(r"[a-z0-9_]+", str(one["house"])):
                raise SettingsError(f"{what} needs \"house\", \"at\" and \"faces\", and can have an \"id\", be \"over\" the water, \"sunk\" into the land or \"on\" a piece of \"free\" land, and have the \"dice\" of what goes to its gate, and nothing else")
            if not (isinstance(one["at"], list) and len(one["at"]) == 2 and all(isinstance(v, (int, float)) for v in [*one["at"], one["faces"]])):
                raise SettingsError(f"{what}: \"at\" is x and z, and \"faces\" the degrees from north over east that its front looks")
            if "over" in one and not (isinstance(one["over"], (int, float)) and 0.2 <= one["over"] <= 4.0):
                raise SettingsError(f"{what}: \"over\" is how many metres it stands over its lake, on piles: 0.2 to 4")
            if "sunk" in one and ("over" in one or not (isinstance(one["sunk"], (int, float)) and SUNK[0] <= one["sunk"] <= SUNK[1])):
                raise SettingsError(f"{what}: \"sunk\" is how many metres it lies lower than it would stand, on land: {SUNK[0]} to {SUNK[1]}")
            if "on" in one and one["on"] not in [free.get("id") for free in about.get("free", [])]:
                raise SettingsError(f"{what}: \"on\" is the id of a piece of \"free\" land of this town, on which its plot lies")
            one["id"] = one.get("id", one["house"])
            if one["id"] in known:
                raise SettingsError(f"{what}: there are two {one['id']}; a house that stands twice needs an \"id\" of its own")
            known.add(one["id"])
        towns[id] = houses
    if layout is not None:
        for id in towns:
            if id not in layout or layout[id].get("underground"):
                raise SettingsError(f"{id}.json: there is no settlement {id} in the layout, above the ground")
    return towns


def plan_of(id, folder=SETTINGS, plots=town_plan.PLOTS):
    """The town_plan.Plan of the settlement [id], or None when it has no file, or one that says no more than where some houses stand."""
    path = os.path.join(folder, f"{id}.json")
    if not os.path.exists(path):
        return None
    houses = read_settings(folder)[id]
    with open(path, encoding="utf-8") as f:
        plan = town_plan.Plan(id, {**json.load(f), "houses": houses}, Place, plots)
    return plan if plan.is_laid_out() else None


def lake_at(world, at):
    """How high the lake is that is at the place [at] or, at most, a hundred metres from it; None without one."""
    level = np.load(os.path.join(world, "water_level.npy"), mmap_mode="r")
    pixel = tiles.Tiles.built(os.path.join(world, "ground"))[0].size / level.shape[0]
    column, row = ((np.asarray(at, float) / pixel) + level.shape[0] / 2).astype(int)
    for far in range(int(100.0 / pixel) + 1):
        found = np.asarray(level[max(row - far, 0):row + far + 1, max(column - far, 0):column + far + 1])
        if np.isfinite(found).any():
            return float(np.nanmax(found))
    return None


def lake_of(world, plan):
    """How high the lake is at which the town of the [plan] stands, when that has something over the water, and otherwise None."""
    over = [one["at"] for one, _ in plan.places if "over" in one] + [deck["line"][0] for deck in plan.about.get("decks", [])] if plan is not None else []
    return lake_at(world, over[0]) if over else None


def is_of(one, settlement, plan):
    """Whether the house [one] stands where a house of the [settlement] of the layout can, which has that [plan] (None when it is not laid out). What is "on" land that the town keeps free is where the town goes on."""
    if "on" in one:
        return True
    if np.hypot(*(np.array(one["at"]) - settlement["at"])) <= settlement.get("radius", 100.0) + (OVER_THE_WATER if "over" in one else 0.0):
        return True
    return plan is not None and min(float(np.hypot(*(street["line"][:, :2] - one["at"]).T).min()) for street in plan.streets) <= FROM_STREET


class Place:
    """Where a house stands: its front looks [faces] degrees from north over east, and its middle is [at]."""

    def __init__(self, at, faces):
        self.at, self.turn = np.array(at, float), np.pi - np.radians(faces)
        self.cos, self.sin = np.cos(self.turn), np.sin(self.turn)

    def out(self, points):
        """Places of the house, as x and z, in the world."""
        points = np.asarray(points, float)
        x, z = points[..., 0], points[..., 1]
        return np.stack([x * self.cos + z * self.sin, z * self.cos - x * self.sin], axis=-1) + self.at

    def into(self, points):
        """And the other way round."""
        points = np.asarray(points, float) - self.at
        x, z = points[..., 0], points[..., 1]
        return np.stack([x * self.cos - z * self.sin, z * self.cos + x * self.sin], axis=-1)


def on_triangles(grid, values, x, z):
    """The [values] on [grid] at places as the mesh of the ground has them: two triangles in each square, with the edge between them from its north-west to its south-east. What lies on the ground by the mean of the four
    corners goes through it where the square is bent (#500)."""
    column, row = (np.clip((np.asarray(at, float) - first) / grid.pixel, 0.0, grid.count - 1.001) for at, first in ((x, grid.x0), (z, grid.z0)))
    i, k = row.astype(int), column.astype(int)
    south, east = row - i, column - k
    low, high = values[i, k], values[i + 1, k + 1]
    return np.where(east > south, low + east * (values[i, k + 1] - low) + south * (high - values[i, k + 1]), low + south * (values[i + 1, k] - low) + east * (high - values[i + 1, k]))


def ground_seen(place, level, first, last, ground, height):
    """The finished ground as finish_towns.gd wants it, from the place [first] to the [last] as they are seen from the [place], by the height [level]."""
    count = int(np.ceil(np.max(np.asarray(last) - first) / CELL)) + 1
    x, z = np.meshgrid(first[0] + np.arange(count) * CELL, first[1] + np.arange(count) * CELL)
    there = place.out(np.stack([x, z], axis=-1))
    heights = on_triangles(ground, height, there[..., 0], there[..., 1]) - level
    return {"x": float(first[0]), "z": float(first[1]), "cell": CELL, "count": count, "heights": np.round(heights, 3).ravel().tolist()}


def inside(outline, x, z):
    """Which places are in a polygon."""
    found = np.zeros(np.shape(x), bool)
    for (ax, az), (bx, bz) in zip(outline, np.roll(outline, -1, axis=0)):
        crosses = (az > z) != (bz > z)
        found ^= crosses & (x < ax + (bx - ax) * (z - az) / np.where(crosses, bz - az, 1.0))
    return found


def away(outlines, x, z):
    """Metres from each place to the nearest of the polygons, 0 in one."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    found = np.full(x.shape, np.inf)
    for outline in outlines:
        for a, b in zip(outline, np.roll(outline, -1, axis=0)):
            along = b - a
            share = np.clip(((x - a[0]) * along[0] + (z - a[1]) * along[1]) / max(along @ along, 1e-9), 0.0, 1.0)
            found = np.minimum(found, np.hypot(x - a[0] - share * along[0], z - a[1] - share * along[1]))
        found = np.where(inside(outline, x, z), 0.0, found)
    return found


class House:
    """One that stands somewhere: [one] of the settings, with the [facts] of finish_towns.gd, on the [height] of a [ground], a grid of whole places of it. One that is "over" the [lake], which is so high, stands on
    its own piles, and nothing is dug for it."""

    def __init__(self, one, facts, ground, height, lake=None):
        self.id, self.kind, self.facts, self.place = one["id"], one["house"], facts, Place(one["at"], one["faces"])
        self.outlines = [self.place.out(polygon) for polygon in facts["outline"]]
        x, z = ground.places()
        self.away = away(self.outlines, x, z)
        corners = np.concatenate(self.outlines)
        low, high = np.floor(corners.min(axis=0)), np.ceil(corners.max(axis=0))
        fine = np.meshgrid(np.arange(low[0], high[0] + 0.5, CELL), np.arange(low[1], high[1] + 0.5, CELL))
        far = away(self.outlines, *fine)
        there = farmland.at_places(ground, height, *fine)
        under, near = there[far == 0.0], there[far < 0.5]
        self.is_over = "over" in one
        if self.is_over:
            if lake is None or near.max() > lake + one["over"] - AGAINST:
                raise SettingsError(f"{self.id} would stand over the water, and there is " + ("no lake" if lake is None else f"land there, {near.max() - lake:.1f} m over it"))
            self.level = lake + one["over"]
            self.falls = self.level - near.min()
            self.dug = np.zeros(ground.shape)
            return
        self.level = max(under.max() - UNDER, near.max() - AGAINST)
        self.falls = self.level - near.min()
        too_much = max(self.falls - FALLS, 0.0)
        raised = float(np.clip(too_much - DUG_FIRST, 0.0, MOST_RAISED))
        self.level -= too_much - raised + one.get("sunk", 0.0)
        # The ground of a square of the grid is as high as its corners make it.
        most = self.level + UNDER - 0.03 + np.maximum(self.away - ROUND - ground.pixel / 2, 0.0) * BANK
        self.dug = np.minimum(most - height, 0.0) if self.falls > FALLS or "sunk" in one else np.zeros(ground.shape)
        if raised:
            least = self.level - FALLS - np.maximum(self.away - ROUND, 0.0) * 1.5 * BANK
            self.dug += np.maximum(least - height, 0.0)
        if lake is not None and self.level < lake + DRY and near.min() < lake:
            raise SettingsError(f"{self.id} would stand in the lake: on land, or \"over\" it on piles")

    def ground_round(self, ground, height):
        """The finished ground as finish_towns.gd wants it: seen from the house, by its height."""
        corners = np.concatenate([np.array(polygon, float) for polygon in self.facts["outline"]])
        return ground_seen(self.place, self.level, corners.min(axis=0) - AROUND, corners.max(axis=0) + AROUND, ground, height)


class Built:
    """What build_towns.py wrote for the built [world], on its [ground], for the tools that come after it; without that it says that nothing stands anywhere."""

    def __init__(self, world, ground):
        self.towns, self.kept = [], []
        folder = os.path.join(world, "towns")
        path = os.path.join(folder, "towns.json")
        if not os.path.exists(path):
            return
        with open(path, encoding="utf-8") as f:
            facts = json.load(f)
        if facts["ground"] != ground:
            raise SettingsError("the towns are those of another ground: run build_towns.py first")
        for id in facts["towns"]:
            with open(os.path.join(folder, f"{id}.json"), encoding="utf-8") as f:
                about = json.load(f)
            of = grids.Grid(*(about["ground"][key] for key in ("x", "z", "cell", "count")))
            self.towns.append((about, of, np.fromfile(os.path.join(folder, f"{id}_dug.bin"), "<f4").reshape(of.count, -1)))
            kept = os.path.join(folder, f"{id}_kept.bin")
            if os.path.exists(kept):
                self.kept.append((of, np.fromfile(kept, "<f4").reshape(of.count, -1)))

    def streets(self):
        """The streets and the lanes of all of them, each with its surface and its line of x, z and width."""
        return [(one["surface"], np.array(one["line"], float)) for about, *_ in self.towns for one in about.get("streets", [])]

    def dug_at(self, grid):
        """How much higher the ground is made at each place of a [grid] of whole places of the ground: below 0 where it is dug away."""
        found = np.zeros(grid.shape, np.float32)
        for _, of, dug in self.towns:
            farmland._lay_over(found, grid, dug, of)
        return found

    def kept_near(self, x, z):
        """The same at any places."""
        found = np.zeros(len(x))
        for of, kept in self.kept:
            found = np.maximum(found, farmland.at_places(of, kept, x, z) * ((x >= of.x0) & (z >= of.z0) & (x <= of.x0 + (of.count - 1) * of.pixel) & (z <= of.z0 + (of.count - 1) * of.pixel)))
        return found

    def kept_at(self, grid):
        """How much each place of a [grid] of whole places of the ground is the land of a town, 0 to 1: what lies between its houses, and is grazed and walked on."""
        found = np.zeros(grid.shape, np.float32)
        for of, kept in self.kept:
            farmland._lay_over(found, grid, kept, of)
        return found


class Dug(tiles.Tiles):
    """The heights of the ground [of] tiles, with what was dug for the houses in it."""

    def __init__(self, of, towns):
        super().__init__(of.folder, of.size, of.side, of.pixel)
        self.of, self.towns = of, towns

    def read(self, grid):
        return self.of.read(grid) + self.towns.dug_at(grid)

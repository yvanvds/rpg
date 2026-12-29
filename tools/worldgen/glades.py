"""The glades of a forest (#423; docs/design/world-building.md, "The glades"): open places under the sky, with grass and flowers, in which no
tree stands but one that is meant to. It needs scipy.

data/world/forests.json says which kinds a forest has, and how many of each there are in a square kilometre of each of its parts
(forest_parts.py, which lays them out when it has laid out the parts). A kind likes some land more than other, as a part does; the largest
come first, and each new one goes where the land is best and the others are far, so that there is no wide stretch without any. They lie in
closed wood only: not at its edge, nor by a river, a lake or a settlement. A few can be placed by hand.

Each has a ragged outline of its own, and everything goes by how far a place is outside that: the trees (stands.py), the
ground (paint.py), and the game, which gets a map of them with the trees. They are in world_build/parts/glades.json.
"""

import json
import os

import numpy as np

from noise import fractal, smoothstep

FILE = "glades.json"
FAR = 1000.0  # metres: how far a glade is from a place that is not near one
APART = 90.0  # metres that are left at least between two, unless the forest says otherwise
CLOSED = 26.0  # metres of wood round it at least
EVEN = (330.0, 3.5)  # up to how far from the next one a place gets better, and how much
CHANCE = 1.1  # how much chance counts for where they lie, against what a kind likes
STEEPEST = 19.0  # degrees that the land is steep there, on average, at most
EVERY = 12.0  # metres from place to place that is looked at
WAVES = ((2, 0.17), (3, 0.15), (4, 0.1), (5, 0.08), (7, 0.05))  # its outline: so many bays round it, and how deep, against its size
FURTHEST = 1.0 + sum(deep for _, deep in WAVES)
EDGE = (11.0, 2, 3.2)  # the noise that makes the outline ragged from near by: metres long, octaves, and metres deep
SOFT = 4.0  # metres over which its ground begins
WAY_WIDE = (2.5, 0.12)  # metres from the middle of a way in to its side, and so many more for each metre of the glade's size
BESIDE_BROOK = 0.45  # how far from its middle a brook runs, against its size
KIND = {"size": None, "long": 1.0, "likes": {}, "by_brook": False, "at": [], "middle": {}, "larger": 1.0, "rim": {}, "plants": {}, "ground": {}, "fallen": {}, "around": 0.0}  # "around": metres of its rim, if not those of the forest
FOREST = {"apart": APART, "rim": 13.0, "ways_in": [0, 0.0], "kinds": None}


class Glades:
    """The glades of all forests: [kinds], of each number from 1 on its (forest, kind), what each does to the ground, and the [list] of them: dictionaries
    with "forest", "kind", "x", "z", "size" (metres from the middle to the edge, about), "long", "turn" and "seed", and
    "uneven" when its bays are so many times deeper than those of others (#442). One with "forsaken" is a place of palewoods (#454; forsaken.py)."""

    def __init__(self, kinds, grounds, found):
        self.kinds, self.grounds, self.list = kinds, grounds, found

    def cause(self, number):
        """What the glades of that kind are called among the causes of the ground."""
        return f"glade_{number}"

    def as_causes(self):
        return {self.cause(number): ground for number, ground in enumerate(self.grounds, 1)}

    def number(self, glade):
        return self.kinds.index((glade["forest"], glade["kind"])) + 1

    def over(self, grid, forest=None, up_to=30.0):
        """(How many metres outside the nearest glade each place of [grid] is, below 0 in it, and FAR when it is more than [up_to]; the number of its kind, or 0)."""
        away, number = np.full(grid.shape, FAR, np.float32), np.zeros(grid.shape, np.uint8)
        x, z = grid.axes()
        for glade in self.list:
            if forest is not None and glade["forest"] != forest:
                continue
            reach = furthest(glade) + EDGE[2] + up_to
            columns, rows = (np.flatnonzero(np.abs(axis - glade[way]) <= reach) for axis, way in ((x, "x"), (z, "z")))
            if not len(columns) or not len(rows):
                continue
            here = np.s_[rows[0]:rows[-1] + 1, columns[0]:columns[-1] + 1]
            outside = outside_of(glade, *np.meshgrid(x[columns], z[rows]))
            nearer = (outside < away[here]) & (outside <= up_to)
            away[here] = np.where(nearer, outside, away[here])
            number[here] = np.where(nearer, self.number(glade), number[here])
        return away, number

    def ways_in(self, grid, forest, count, metres):
        """Where on [grid] the ways into the glades of that forest are, [count] of each, which go on for so many [metres] outside it: there one sees it from the wood."""
        found = np.zeros(grid.shape, bool)
        x, z = grid.axes()
        for glade in self.list:
            reach = furthest(glade) + metres
            columns, rows = (np.flatnonzero(np.abs(axis - glade[way]) <= reach) for axis, way in ((x, "x"), (z, "z")))
            if glade["forest"] != forest or not len(columns) or not len(rows):
                continue
            east, south = np.meshgrid(x[columns] - glade["x"], z[rows] - glade["z"])
            here = np.zeros(east.shape, bool)
            for turn in ways_of(glade, count):
                here |= (east * np.cos(turn) + south * np.sin(turn) > 0.0) & (np.abs(south * np.cos(turn) - east * np.sin(turn)) < WAY_WIDE[0] + WAY_WIDE[1] * glade["size"])
            found[rows[0]:rows[-1] + 1, columns[0]:columns[-1] + 1] |= here & (outside_of(glade, east + glade["x"], south + glade["z"]) < metres)
        return found

    def on(self, grid):
        """How much of each of as_causes() there is at the places of [grid], 0 to 1; only of those that are there."""
        away, number = self.over(grid, up_to=1.0)
        much = smoothstep((1.0 - away) / SOFT)
        return {self.cause(one): np.where(number == one, much, 0.0).astype(np.float32) for one in np.unique(number[number > 0])}


def ways_of(glade, count):
    """The ways, in radians from east over south, that the [count] ways into a glade go from its middle."""
    chances = np.random.default_rng(glade["seed"] + 2).random(count + 1)
    return [2.0 * np.pi * (chances[-1] + (number + 0.6 * chances[number]) / count) for number in range(count)]


def furthest(glade):
    """How many metres from its middle a glade reaches at most."""
    return glade["size"] * (1.0 + glade.get("uneven", 1.0) * (FURTHEST - 1.0)) * np.sqrt(glade["long"])


def outside_of(glade, x, z):
    """How many metres the places lie outside that glade, about; below 0 in it."""
    east, south = x - glade["x"], z - glade["z"]
    turn, stretch = glade["turn"], np.sqrt(glade["long"])
    along, across = (east * np.cos(turn) + south * np.sin(turn)) / stretch, (south * np.cos(turn) - east * np.sin(turn)) * stretch
    way = np.arctan2(across, along)
    chances = np.random.default_rng(glade["seed"]).random((len(WAVES), 2))
    edge = 1.0 + glade.get("uneven", 1.0) * sum(deep * (0.4 + 0.6 * strong) * np.cos(bays * way + 2.0 * np.pi * begins) for (bays, deep), (strong, begins) in zip(WAVES, chances))
    ragged = min(glade["size"] / 14.0, 1.0) * EDGE[2] * fractal(x, z, glade["seed"], "glade_edge", *EDGE[:2])
    return np.hypot(along, across) - glade["size"] * edge + ragged


def lay(forest, settings, parts, seed, grid, lies, away_from_wood, slope, there, brooks):
    """The glades of a [forest], a list as Glades has it, by its [settings] of them and what its [parts] say of them. On [grid] are given: the number of the part at
    each place in its own order from 1 on ([lies]), how far it is from where the closed wood ends, how steep the land is, and by
    [there](name) what the land is like. [brooks] are lines of x and z."""
    chance = np.random.default_rng(seed + 423)
    step = round(EVERY / grid.pixel)
    rows, columns = (values.ravel() for values in np.meshgrid(*[np.arange(step // 2, grid.count, step)] * 2, indexing="ij"))
    anywhere = np.column_stack([columns, rows, np.zeros((len(rows), 1))])
    beside = _beside(brooks, grid, chance)
    wanted = []
    area = np.bincount(lies.ravel(), minlength=len(parts) + 1) * (grid.pixel / 1000.0) ** 2
    for number, part in enumerate(parts.values(), 1):
        for kind, each in part["glades"].items():
            wanted.append((settings["kinds"][kind]["size"][1], kind, number, each * area[number]))
    found = []
    for kind, how in settings["kinds"].items():
        for x, z, size in how["at"]:
            if 0 <= x - grid.x0 <= (grid.count - 1) * grid.pixel and 0 <= z - grid.z0 <= (grid.count - 1) * grid.pixel:
                turn, seed_of_it = np.random.default_rng([seed, round(x) & 0xFFFF, round(z) & 0xFFFF]).integers(1 << 30, size=2)
                found.append({"forest": forest, "kind": kind, "x": float(x), "z": float(z), "size": float(size), "long": how["long"],
                              "turn": round(float(turn) / (1 << 30) * 2.0 * np.pi, 3), "seed": int(seed_of_it)})
    for _, kind, number, count in sorted(wanted, key=lambda one: (-one[0], one[1], one[2])):
        how = settings["kinds"][kind]
        # What is less than one is one by chance, so that small forests get theirs too.
        count = int(count) + int(chance.random() < count % 1.0)
        at = beside if how["by_brook"] else anywhere
        column, row = at[:, 0].astype(int), at[:, 1].astype(int)
        size = how["size"][0] + (how["size"][1] - how["size"][0]) * chance.random(len(at)) ** 1.6
        good = (lies[row, column] == number) & (slope[row, column] < STEEPEST) & (away_from_wood[row, column] > size + CLOSED)
        at, column, row, size = at[good], column[good], row[good], size[good]
        if not len(at):
            continue
        fits = sum(much * there(cause)[row, column] for cause, much in how["likes"].items()) - CHANCE * np.log(-np.log(np.clip(chance.random(len(at)), 1e-9, 1.0 - 1e-9)))
        x, z = grid.x0 + at[:, 0] * grid.pixel, grid.z0 + at[:, 1] * grid.pixel
        turn = chance.random(len(at)) * 2.0 * np.pi
        if how["by_brook"]:
            # It lies along the brook, more to one side of it.
            turn = at[:, 2]
            aside = BESIDE_BROOK * size * np.where(chance.random(len(at)) < 0.5, -1.0, 1.0)
            x, z = x - np.sin(turn) * aside, z + np.cos(turn) * aside
        seeds = chance.integers(1 << 30, size=len(at))
        free = np.full(len(at), np.inf)
        for glade in found:
            free = np.minimum(free, np.hypot(x - glade["x"], z - glade["z"]) - glade["size"] - size)
        for _ in range(count):
            strength = np.where(free > settings["apart"], fits + EVEN[1] * np.minimum(free / EVEN[0], 1.0), -np.inf)
            best = int(strength.argmax())
            if not np.isfinite(strength[best]):
                break
            found.append({"forest": forest, "kind": kind, "x": round(float(x[best]), 1), "z": round(float(z[best]), 1), "size": round(float(size[best]), 1),
                          "long": how["long"], "turn": round(float(turn[best]), 3), "seed": int(seeds[best])})
            free = np.minimum(free, np.hypot(x - x[best], z - z[best]) - size[best] - size)
    return found


def _beside(brooks, grid, chance):
    """Places on the [brooks], as the columns and rows of [grid], with the way that each runs there."""
    found = [np.zeros((0, 3))]
    for line in brooks:
        if len(line) < 9:
            continue
        points = np.arange(4, len(line) - 4, 5) if len(line) > 12 else np.array([len(line) // 2])
        way = line[points + 4, :2] - line[points - 4, :2]
        at = np.column_stack([(line[points, 0] - grid.x0) / grid.pixel, (line[points, 1] - grid.z0) / grid.pixel, np.arctan2(way[:, 1], way[:, 0])])
        found.append(at[((at[:, :2] >= 0) & (at[:, :2] <= grid.count - 1)).all(axis=1)])
    return np.concatenate(found)


def write(folder, glades):
    with open(os.path.join(folder, "parts", FILE), "w", encoding="utf-8") as f:
        json.dump({"kinds": [{"forest": forest, "id": kind, "ground": ground} for (forest, kind), ground in zip(glades.kinds, glades.grounds)], "glades": glades.list}, f, indent=1)
        f.write("\n")


def read(folder):
    """The Glades in the world in [folder], or None when none are built there."""
    path = os.path.join(folder, "parts", FILE)
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8") as f:
        facts = json.load(f)
    return Glades([(kind["forest"], kind["id"]) for kind in facts["kinds"]], [kind["ground"] for kind in facts["kinds"]], facts["glades"])

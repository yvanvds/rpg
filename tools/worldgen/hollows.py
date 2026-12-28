"""The hollow trees of a forest (#426; docs/design/world-building.md, "Hollow trees"), for build_trees.py: which of its old trees are hollow, and of what shape. It needs scipy.

They are the last to be settled, when all trees stand and all dead wood lies: a hollow tree is one that already stood there, and nothing round it moves. data/world/forests.json says
how far they are apart at least and what each kind of tree can become, and of each part how many of them there are in a square kilometre, and how common each shape is there. Those that
the layers made (stands.py) count too, and can get another shape, but for those in a glade.

One goes where the next is far, and the next of its own shape farther still; where there is room for its thicker trunk, on land that is nearly level, and with its opening towards a side
from which one can come. Everything follows from the place and the seed: the same input gives the same.
"""

import json
import os

import numpy as np
from scipy.spatial import cKDTree

import stands  # It has this one too: nothing of it is there yet while this is read.

SPECIES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "trees")
FOREST = {"apart": None, "becomes": None}
PART = {"each": None, "kinds": None}
EVEN = (280.0, 5.0)  # up to how far from the next one a place gets better, and how much
STEEPEST = 9.0  # degrees
UP_MOST = 0.3  # metres that the ground before the opening may be higher than at the tree
AHEAD = (1.0, 7.0)  # metres from its middle between which the way to its opening is free
WAY = 0.9  # metres to both sides of that way
WAYS = 16  # so many are looked at
ALIKE = (450.0, 3.0)  # and up to how far from the next one of the same shape
NEEDS = 3.22  # metres of ground that one needs at least: as much as the largest oak
LOOSE = 2.2  # metres round the middle in which there are no roots over the ground, nor branches


def of_species(names, species=SPECIES):
    """Of those [names] of kinds that are hollow: which ways their openings look, in degrees round the trunk."""
    found = {}
    for name in names:
        with open(os.path.join(species, f"{name}.json"), encoding="utf-8") as f:
            hollow = json.load(f).get("hollow")
        if hollow:
            found[name] = [hollow["facing"]] + ([hollow["facing"] + hollow["through"]["turn"]] if "through" in hollow else [])
    return found


def check(settings, filled, species=SPECIES):
    """Fills in what the forests and their parts in the [settings] say of hollow trees, and says what is wrong with it."""
    hollow = set(of_species(settings["kinds"], species))
    for name, forest in settings["forests"].items():
        if forest["hollow"]:
            forest["hollow"] = filled(f"the hollow trees of {name}", forest["hollow"], FOREST)
            becomes = forest["hollow"]["becomes"]
            unknown = {*becomes, *(one for some in becomes.values() for one in some)} - set(settings["kinds"])
            if unknown:
                raise stands.SettingsError(f"forests.json: the hollow trees of {name} have an unknown kind {', '.join(sorted(unknown))}")
        for id, part in forest["parts"].items():
            what = f"the hollow trees in the part {id} of {name}"
            if not part["hollow"]:
                continue
            part["hollow"] = filled(what, part["hollow"], PART)
            if not forest["hollow"]:
                raise stands.SettingsError(f"forests.json: {what} need \"hollow\" of the forest too")
            solid = set(part["hollow"]["kinds"]) - hollow
            if solid:
                raise stands.SettingsError(f"forests.json: {what} have a kind that is not hollow: {', '.join(sorted(solid))}")


class _Round:
    """What stands and lies round a place."""

    def __init__(self, trees, free, lying):
        self.trees, self.free = trees, free
        self.standing = cKDTree(trees.places())
        # Of what lies there: a line along it, how far it reaches to both sides, and whether one steps over it.
        self.start, self.end, self.wide, self.loose = lying
        self.lying = cKDTree((self.start + self.end) / 2) if len(self.start) else None
        self.longest = float(np.hypot(*(self.end - self.start).T).max() / 2) if len(self.start) else 0.0

    def of(self, tree, reach):
        """(The trees, the pieces) within [reach] metres of that [tree]."""
        at = self.trees.places()[tree]
        near = [one for one in self.standing.query_ball_point(at, reach) if one != tree]
        return near, self.lying.query_ball_point(at, reach + self.longest) if self.lying is not None else []

    def has_room(self, tree, needs):
        at = self.trees.places()[tree]
        near, lying = self.of(tree, needs + 4.0)
        if (np.hypot(*(self.trees.places()[near] - at).T) < needs + self.free[near]).any():
            return False
        away = _to_lines(at[None], self.start[lying], self.end[lying])[0]
        return not (away < np.where(self.loose[lying], LOOSE, needs + self.wide[lying])).any()

    def is_clear(self, tree, way):
        """Whether one can come to that [tree] from that [way], x and z."""
        at = self.trees.places()[tree]
        near, lying = self.of(tree, AHEAD[1] + 3.0)
        points = at + way * np.arange(*AHEAD, 0.4)[:, None]
        if len(near) and (np.hypot(*(self.trees.places()[near] - points[:, None]).transpose(2, 0, 1)) < WAY + 0.4 * self.free[near]).any():
            return False
        solid = [one for one in lying if not self.loose[one]]
        return not (_to_lines(points, self.start[solid], self.end[solid]) < WAY + self.wide[solid]).any()


def clear_of(trees, kinds, species=SPECIES):
    """Says of places x, z whether what reaches [free] metres round them leaves the way to every hollow one of the [trees] free."""
    names = list(kinds)
    is_hollow = np.isin(trees.kind, [names.index(name) for name in of_species(names, species)])
    if not is_hollow.any():
        return lambda x, z, free: np.ones(len(x), bool)
    standing = cKDTree(trees.places()[is_hollow])
    return lambda x, z, free: standing.query(np.column_stack([x, z]))[0] > free + AHEAD[1]


def _to_lines(points, start, end):
    """How far each of the [points] is from each line."""
    along = end - start
    off = points[:, None] - start
    share = np.clip((off * along).sum(axis=2) / np.maximum((along * along).sum(axis=1), 1e-9), 0.0, 1.0)
    return np.hypot(*(off - share[:, :, None] * along).transpose(2, 0, 1))


def make(forest, kinds, land, trees, lying, may_stand, species=SPECIES):
    """Makes some of the [trees] of a [forest] of the settings hollow, or of another shape: it sets their kind, their size and how they are turned. [lying] is what lies there, as
    fallen.lines() has it, and [may_stand](x, z, free) says where a tree can."""
    how, parts = forest["hollow"], list(forest["parts"].values())
    if not how or not len(trees) or not any(part["hollow"] for part in parts):
        return
    names = list(kinds)
    looks = of_species(names, species)
    crown_free = np.array([kinds[name]["free"] for name in names], np.float64)
    surroundings = _Round(trees, crown_free[trees.kind] * trees.size, lying)
    chance = np.random.default_rng([forest["seed"], 426])
    part = land.part(trees.x, trees.z)
    is_hollow = np.isin(trees.kind, [names.index(name) for name in looks])
    there = list(np.flatnonzero(is_hollow))
    area = np.bincount(land.part(*_everywhere(land)), minlength=len(parts) + 1) * (EVERY / 1000.0) ** 2

    def quota(of_part, number, count):
        """The shapes that so many hollow trees in the part of that [number] are to have, without those that are there."""
        much = np.array(list(of_part["kinds"].values()), np.float64)
        left = much / much.sum() * count
        for tree in there:
            if part[tree] == number and names[trees.kind[tree]] in of_part["kinds"]:
                left[list(of_part["kinds"]).index(names[trees.kind[tree]])] -= 1.0
        found = []
        for _ in range(count - int((part[there] == number).sum())):
            most = int((left + 0.2 * chance.random(len(left))).argmax())
            left[most] -= 1.0
            found.append(list(of_part["kinds"])[most])
        return found

    def nearest(places, kind=None):
        """How far each of the [places] is from the nearest hollow tree, of that [kind]."""
        some = [tree for tree in there if kind is None or trees.kind[tree] == kind]
        if not some:
            return np.full(len(places), np.inf)
        return cKDTree(trees.places()[some]).query(trees.places()[places])[0]

    def become(tree, kind, size):
        """Has that [tree] become of that [kind], when one can come to its opening."""
        at = np.array([trees.x[tree], trees.z[tree]])
        for turn in (chance.random() + np.arange(WAYS)[chance.permutation(WAYS)]) * 2.0 * np.pi / WAYS:
            ways = [np.array([np.sin(turn + np.radians(facing)), np.cos(turn + np.radians(facing))]) for facing in looks[names[kind]]]
            ahead = np.array([at] + [at + 1.8 * way for way in ways])
            height = land.at(land.height, ahead[:, 0], ahead[:, 1])
            if (height[1:] < height[0] + UP_MOST).all() and all(surroundings.is_clear(tree, way) for way in ways):
                trees.kind[tree], trees.size[tree], trees.turn[tree] = kind, size, turn
                return True
        return False

    counts = {number: int(round(one["hollow"]["each"] * area[number])) for number, one in enumerate(parts, 1) if one["hollow"]}
    # Those that the layers made: some get another shape, as many as makes each as common as it is to be.
    in_glade = land.at(land.outside_glade, trees.x, trees.z) < 0.0
    for number, count in counts.items():
        of_part = parts[number - 1]["hollow"]
        mine = [tree for tree in there if part[tree] == number]
        much = sum(of_part["kinds"].values())
        for tree in chance.permutation(np.array([tree for tree in mine if not in_glade[tree]], int)):
            had = names[trees.kind[tree]]
            alike = {kind: sum(trees.kind[one] == names.index(kind) for one in mine) for kind in of_part["kinds"]}
            if had in alike and alike[had] <= of_part["kinds"][had] / much * max(count, len(mine)):
                continue
            # The one that is farthest behind.
            other = min(alike, key=lambda kind: alike[kind] - of_part["kinds"][kind] / much * max(count, len(mine)))
            if other in how["becomes"].get(had, []):
                become(tree, names.index(other), trees.size[tree])

    # How much ground a hollow tree of this forest needs at most: one of another changes nothing.
    own = {kind for some in how["becomes"].values() for kind in some} | {kind for one in parts if one["hollow"] for kind in one["hollow"]["kinds"]}
    needs = max([NEEDS] + [kinds[name]["free"] * kinds[name]["size"][1] for name in own])
    old = np.isin(trees.kind, [names.index(name) for name in how["becomes"]]) & ~is_hollow
    old &= (land.at(land.slope, trees.x, trees.z) < STEEPEST) & (part > 0)
    old = np.flatnonzero(old)
    old = old[may_stand(trees.x[old], trees.z[old], np.full(len(old), needs))]
    old = np.array([tree for tree in old if surroundings.has_room(tree, needs)], int)
    if not len(old):
        return
    fits = -np.log(-np.log(np.clip(chance.random(len(old)), 1e-9, 1.0 - 1e-9)))
    can = {kind: np.isin(trees.kind[old], [names.index(name) for name, some in how["becomes"].items() if kind in some]) for kind in looks}
    wanted = [(number, kind) for number, count in counts.items() for kind in quota(parts[number - 1]["hollow"], number, count)]
    left = np.ones(len(old), bool)
    for i in chance.permutation(len(wanted)):
        number, kind = wanted[i]
        away, alike = nearest(old), nearest(old, names.index(kind))
        strength = np.where(left & can[kind] & (part[old] == number) & (away > how["apart"]),
                            fits + EVEN[1] * np.minimum(away / EVEN[0], 1.0) + ALIKE[1] * np.minimum(alike / ALIKE[0], 1.0), -np.inf)
        least, most = kinds[kind]["size"]
        while np.isfinite(strength[best := int(strength.argmax())]):
            strength[best] = -np.inf
            if become(old[best], names.index(kind), least + (most - least) * chance.random()):
                there.append(old[best])
                left[best] = False
                break


EVERY = 16.0  # metres from place to place by which the land of a part is counted


def _everywhere(land):
    steps = np.arange(0.0, (land.grid.count - 1) * land.grid.pixel, EVERY)
    x, z = np.meshgrid(land.grid.x0 + steps, land.grid.z0 + steps)
    return x.ravel(), z.ravel()

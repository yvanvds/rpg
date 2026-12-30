"""The forsaken places of a forest (#454; docs/design/world-building.md, "The forsaken places"), for build_trees.py: where the spirits have left the wood, and palewoods are what remains.
It needs scipy.

Each is a glade (glades.py) of a kind of its own, with an outline that is less even than that of others, and with dead ground: what grows and lies there is up to its settings in
data/world/forests.json, as with any glade. This does what no other glade has. The forest says under "forsaken" how many there are, and where:

- they are chosen when the wood has grown and its hollow, its rare and its named trees are settled, and keep clear of those, of the other glades, of the borders of the forest, of roads and
  water and of the land that people use; of all places that are left it takes the best, by where they belong ("near") and by what is there: rather where few trees are of the kinds that would
  hide them ("hides");
- round it the wood thins out (Withering), so that light falls in and one sees it from afar, and no tree "hides" it there;
- the dead trees stand together in it, the tallest first. A tree with a name can have such a place of its own ("named"), which then is where that tree stands.

The forest grows first without all this, and then again with it (regrown.py), so nothing changes farther away. Everything follows from the places and the seed.
"""

import copy

import numpy as np
from scipy.spatial import cKDTree

import borders
import causes
import clearings
import fallen
import glades
import hollows
import stands


# "glade" is its kind of glade; "groups" how many there are, "apart" metres from each other at least; "near" and "likes" as with rare trees (rarities.py), and "parts" how common they are in each part, 1 if it is
# not named. "kinds" are the dead trees and how common each is, "tall" the one that each place has one of, and "count" how many there are in the smallest and in the largest; "hides" are the families of
# trees that are never near; and "takes" from which layers trees are taken round it, and between which shares, as borders.LASTS.
FOREST = {"glade": None, "groups": None, "apart": None, "near": [], "parts": {}, "likes": {}, "kinds": None, "tall": "", "count": None, "hides": [], "takes": {}, "named": {}}
NAMED = {"size": None, "count": [0, 0], "tall": ""}
UNEVEN = 2.0  # how many times deeper its bays are than those of other glades
LONG = (1.0, 1.9)  # how much longer than wide
PITCH = 9.0  # metres from place to place that is looked at
BEARS, STEEPEST = 0.35, 17.0  # how much of its ground has to bear trees, and how many degrees it can be steep
RING = 1.3  # up to how far from its middle, against its size, all has to be good ground
FREE = 6.0  # metres that it keeps from roads and water
ROUND_SPECIAL = {"hollow": 13.0, "named": 24.0, "rare": 9.0}  # metres past that ring up to which no hollow tree stands, none with a name, and no other rare one
ROUND_GLADE = 24.0  # metres that it keeps from another glade
AT_EDGE = 0.05  # how much of the wood can be gone there already for its borders or for a settlement
NEARER = 1.6  # as in rarities.py
HIDDEN, HIDDEN_WITHIN = 1.6, 30.0  # how much worse a place is where all old trees would hide it, and how far round it counts
OLD = 3.0  # metres: the crown of an old tree
THINS = (36.0, -4.0)  # metres outside it from where on the wood gets thinner, and where nothing would be left
NONE_HIDES = 27.0  # metres outside it up to which no tree stands that hides it
CHANGED = 6.0  # metres past the thinner wood in which it is another
INSIDE = 2.0  # metres from the outline to the nearest of its dead trees
STEP = 0.55  # how much farther than their free ground those stand from each other
TRIES = 400


def check(name, forest, kinds, filled):
    """Fills in what a [forest] of the settings says of its forsaken places, and says what is wrong with it."""
    if not forest["forsaken"]:
        return
    what = f"the forsaken places of {name}"
    how = forest["forsaken"] = filled(what, forest["forsaken"], FOREST)
    how["near"] = [filled(f"a place of {what}", near, {"line": None, "within": None}) for near in how["near"]]
    how["named"] = {id: filled(f"the place of {id}", one, NAMED) for id, one in how["named"].items()}
    layers = {layer["id"] for layer in forest["layers"]}
    unknown = ({how["glade"]} - set(forest["glades"].get("kinds", {})) | set(how["parts"]) - set(forest["parts"]) | set(how["likes"]) - set(causes.NAMES) | set(how["takes"]) - layers
               | {kind for kind in (*how["kinds"], how["tall"], *(one["tall"] for one in how["named"].values())) if kind} - set(kinds)
               | set(how["named"]) - {one["id"] for one in forest["named"]})
    if unknown:
        raise stands.SettingsError(f"forests.json: {what} have an unknown {', '.join(sorted(unknown))}")
    if not forest["edge"] and len(forest["parts"]) < 2:
        raise stands.SettingsError(f"forests.json: {name} can only have forsaken places when it grows with gradual borders: it needs an \"edge\", or two parts")


def is_one(glade):
    return "forsaken" in glade


def choose(name, forest, kinds, land, trees, grown, named, opened, soft, town, may_stand):
    """The forsaken places of the [forest] of that [name], a list as glades.Glades has it, each with "forsaken": the id of the tree that it is of, or "". [trees] are those of the first wood, out of those
    that had [grown] before the hollow and the rare ones came, and [named] those with a name; [opened] are all the glades there are, [soft] the borders.Soft of the forest and [town] its
    clearings.Round, or None; [may_stand](x, z, free) says where a tree can stand."""
    how, names = forest["forsaken"], list(kinds)
    size = forest["glades"]["kinds"][how["glade"]]["size"]
    chance = np.random.default_rng([forest["seed"], 454])

    def place(x, z, wide, long, turn, seed, of):
        return {"forest": name, "kind": how["glade"], "x": round(float(x), 1), "z": round(float(z), 1), "size": round(float(wide), 1), "long": round(float(long), 2), "turn": round(float(turn), 3),
                "seed": int(seed), "uneven": UNEVEN, "forsaken": of}

    found = []
    for id, one in how["named"].items():
        tree = next(one for one in named if one["id"] == id)
        own = np.random.default_rng([forest["seed"], 454, round(tree["x"]) & 0xFFFF, round(tree["z"]) & 0xFFFF])
        # It stands a bit out of the middle.
        turn = own.uniform(0.0, 2.0 * np.pi)
        found.append(place(tree["x"] + 0.2 * one["size"] * np.cos(turn), tree["z"] + 0.2 * one["size"] * np.sin(turn), one["size"], own.uniform(1.1, 1.4), own.uniform(0.0, 2.0 * np.pi), own.integers(1 << 30), id))

    steps = np.arange(0.0, (land.grid.count - 1) * land.grid.pixel, PITCH)
    x, z = (values.ravel() for values in np.meshgrid(land.grid.x0 + steps, land.grid.z0 + steps))
    x, z = x + PITCH * chance.random(len(x)), z + PITCH * chance.random(len(z))
    wide = size[0] + (size[1] - size[0]) * chance.random(len(x)) ** 1.3
    long, turn, seeds, luck = chance.uniform(*LONG, len(x)), chance.uniform(0.0, 2.0 * np.pi, len(x)), chance.integers(1 << 30, size=len(x)), chance.random(len(x))
    strength = -np.log(-np.log(np.clip(luck, 1e-9, 1.0 - 1e-9)))
    if how["near"]:
        nearest = np.full(len(x), np.inf)
        for near in how["near"]:
            line = np.array(near["line"], np.float64).reshape(-1, 2)
            start, end = (line, line) if len(line) == 1 else (line[:-1], line[1:])
            nearest = np.minimum(nearest, hollows._to_lines(np.column_stack([x, z]), start, end).min(axis=1) / near["within"])
        strength += np.where(nearest < 1.0, NEARER * (1.0 - nearest), -np.inf)
    common = np.array([0.0] + [0.0 if part["made"] else how["parts"].get(id, 1.0) for id, part in forest["parts"].items()])
    with np.errstate(divide="ignore"):
        strength += np.log(common)[land.part(x, z)] if forest["parts"] else 0.0
    for cause, much in how["likes"].items():
        strength += much * land.at(land.causes[cause], x, z)

    # All of its ground has to be good, with a bit round it.
    def good(which):
        fine = np.ones(len(which), bool)
        for share, ways in ((0.0, 1), (0.45, 6), (0.9, 10), (RING, 14)):
            for i in range(ways):
                way = 2.0 * np.pi * i / ways
                far = share * wide[which] * np.sqrt(long[which])
                at_x, at_z = x[which] + far * np.cos(way), z[which] + far * np.sin(way)
                fine &= (land.at(land.bears, at_x, at_z) > BEARS) & (land.at(land.slope, at_x, at_z) < STEEPEST) & (land.at(land.outside_glade, at_x, at_z) > ROUND_GLADE)
                fine &= soft.gone(at_x, at_z) < AT_EDGE
                if town is not None:
                    fine &= town.taken_at(at_x, at_z) < AT_EDGE
                left = np.flatnonzero(fine)
                fine[left] = may_stand(at_x[left], at_z[left], np.full(len(left), FREE))
        return fine

    can = np.flatnonzero(np.isfinite(strength))
    can = can[good(can)]
    reach = RING * wide * np.sqrt(long)
    # What is settled for good stays, with room round it.
    is_hollow = np.isin(trees.kind, [names.index(one) for one in hollows.of_species(names)])
    special = np.zeros(len(trees), bool)
    if len(grown) and len(trees):
        away, which = cKDTree(grown.places()).query(trees.places())
        special = ((away > 1e-6) | (grown.kind[which] != trees.kind)) & (np.array([kinds[one]["crown"] for one in names])[trees.kind] > 1.0)
    for some, room in ((trees.places()[is_hollow], ROUND_SPECIAL["hollow"]), (trees.places()[special & ~is_hollow], ROUND_SPECIAL["rare"]),
                       (np.array([(one["x"], one["z"]) for one in named]).reshape(-1, 2), ROUND_SPECIAL["named"])):
        if len(some) and len(can):
            can = can[cKDTree(some).query(np.column_stack([x[can], z[can]]))[0] > reach[can] + room]
    others = [glade for glade in opened.list if glade["forest"] != name]
    for glade in others:
        can = can[np.hypot(x[can] - glade["x"], z[can] - glade["z"]) > reach[can] + glades.furthest(glade)]
    old = trees.only(np.array([kinds[one]["crown"] >= OLD for one in names])[trees.kind])
    if len(old) and len(can) and how["hides"]:
        hides = np.isin(old.kind, of_families(names, kinds, how["hides"]))
        for i, near in zip(can, cKDTree(old.places()).query_ball_point(np.column_stack([x[can], z[can]]), reach[can] + HIDDEN_WITHIN)):
            strength[i] -= HIDDEN * hides[near].mean() if near else 0.0
    left = how["groups"]
    for i in can[np.argsort(-strength[can], kind="stable")]:
        if not left:
            break
        if all(np.hypot(one["x"] - x[i], one["z"] - z[i]) >= how["apart"] for one in found):
            found.append(place(x[i], z[i], wide[i], long[i], turn[i], seeds[i], ""))
            left -= 1
    return found


def of_families(names, kinds, families):
    """The numbers of the kinds that are of one of those families."""
    return [number for number, name in enumerate(names) if (kinds[name].get("family") or name.split("_")[0]) in families]


def with_places(opened, places):
    """The glades.Glades [opened] with those [places] among them."""
    changed = copy.copy(opened)
    changed.list = opened.list + places
    return changed


class Withering:
    """How the wood gives way round the [places] on a [grid], and what stands in and round them. It is one of the fellings of a borders.Soft."""

    def __init__(self, places, forest, kinds, grid, seed):
        self.places, self.how, self.kinds, self.names = places, forest["forsaken"], kinds, list(kinds)
        self.forest, self.grid, self.seed = forest, grid, seed
        x, z = grid.places()
        self.thinning = borders.Thinning(grid, seed + 454)
        self.thinning.toward(self.outside(x, z), *THINS)
        self.changed = self.outside(x, z) < THINS[0] + CHANGED

    def outside(self, x, z):
        """How many metres each place lies outside the nearest."""
        x, z = np.asarray(x, np.float64), np.asarray(z, np.float64)
        found = np.full(np.shape(x), glades.FAR)
        for place in self.places:
            near = np.hypot(x - place["x"], z - place["z"]) < glades.furthest(place) + glades.EDGE[2] + THINS[0] + CHANGED
            found[near] = np.minimum(found[near], glades.outside_of(place, x[near], z[near]))
        return found

    def stays(self, trees, layer):
        """Which of those that grow in a layer of the forest are left."""
        stay = self.thinning.stays(trees.x, trees.z, f"{layer}_withered", self.how["takes"][layer]) if layer in self.how["takes"] else np.ones(len(trees), bool)
        return stay & self.shows(trees)

    def shows(self, trees):
        """Which of the [trees] don't hide a place."""
        return ~np.isin(trees.kind, of_families(self.names, self.kinds, self.how["hides"])) | (self.outside(trees.x, trees.z) > NONE_HIDES)

    def alone(self, x, z):
        """Where what stays for good, as one with a name, has no wood round it that does so too."""
        return self.outside(x, z) < THINS[0]

    def furnish(self, name, land, trees, kind, numbers, named, what_fell, may_stand):
        """Puts the dead trees in the places, and what broke off them beside those: ([trees] with those among them, the kinds and the numbers of all that lies there). [land] has the places among its
        glades; what lay there before, but for the stones, is gone: [kind] and [numbers] are as fallen.lay() has them, of the settings [what_fell]."""
        pieces = what_fell["kinds"]
        starts, ends, wide, loose = fallen.lines(kind, numbers, pieces)
        if len(kind):
            stone = np.array([one.startswith(clearings.STONES) for one in pieces])[kind]
            outside = np.min([self.outside(*(starts + share * (ends - starts)).T) for share in (0.0, 0.25, 0.5, 0.75, 1.0)], axis=0)
            stays = stone | (outside > 0.5)
            kind, numbers, starts, ends, wide, loose, outside = (values[stays] for values in (kind, numbers, starts, ends, wide, loose, outside))
        else:
            outside = np.zeros(0)
        lying = fallen.Lying()
        for i in np.flatnonzero(outside < 4.0):
            circles = np.linspace(starts[i], ends[i], max(int(np.hypot(*(ends[i] - starts[i])) / max(wide[i], 0.6)), 0) + 1)
            lying.add(circles, np.full(len(circles), wide[i]), bool(loose[i]), (-1, i), i)
        put = [tree for place in self.places for tree in self._stand(place, trees, named, (starts, ends, wide), may_stand)]
        x, z, which, size = np.array(put, np.float64).reshape(-1, 4).T
        trees = trees.and_also(stands.Trees(x, z, which.astype(trees.kind.dtype), size))
        there = copy.copy(land)
        there.glades = self.places
        only = {**self.forest, "seed": self.forest["seed"] + 454, "fallen": {}, "parts": {id: {**part, "fallen": {}} for id, part in self.forest["parts"].items()}}
        more, their_numbers, gone = fallen.lay(only, self.kinds, what_fell, there, trees, may_stand, lying)
        return trees.only(~gone), np.concatenate([kind, more]), np.concatenate([numbers, their_numbers])

    def _stand(self, place, trees, named, lying, may_stand):
        """The dead trees of a [place]: of each x, z, the number of its kind and its size."""
        how = self.how["named"].get(place["forsaken"], self.how)
        chance = np.random.default_rng([place["seed"], 454])
        least, most = self.forest["glades"]["kinds"][place["kind"]]["size"]
        count = how["count"][0] + (how["count"][1] - how["count"][0]) * np.clip((place["size"] - least) / max(most - least, 1e-6), 0.0, 1.0)
        count = int(count + chance.random())
        kinds, common = list(self.how["kinds"]), np.array(list(self.how["kinds"].values()), np.float64)
        wanted = [how["tall"]] if how["tall"] and count else []
        while len(wanted) < count:
            # Not the same shape twice in a row.
            order = [i for i in chance.permutation(len(kinds)) if not wanted or kinds[i] != wanted[-1] or len(kinds) == 1]
            wanted.append(kinds[order[min(int(np.searchsorted(np.cumsum(common[order]) / common[order].sum(), chance.random())), len(order) - 1)]])
        # Of each that stands there: where, and the metres that it needs.
        near = np.hypot(trees.x - place["x"], trees.z - place["z"]) < glades.furthest(place) + 12.0
        free = np.array([self.kinds[name]["free"] for name in self.names])[trees.kind[near]] * trees.size[near]
        standing = list(zip(trees.x[near], trees.z[near], free))
        middle = next(((one["x"], one["z"]) for one in named if one["id"] == place["forsaken"]), (place["x"], place["z"]))
        found, (starts, ends, wide) = [], lying
        for name in wanted:
            size = chance.uniform(*self.kinds[name]["size"])
            needs = self.kinds[name]["free"] * size
            away, turn = place["size"] * np.sqrt(chance.random(TRIES)) * (0.4 if not found and name == how["tall"] else 1.25), 2.0 * np.pi * chance.random(TRIES)
            x, z = middle[0] + away * np.cos(turn), middle[1] + away * np.sin(turn)
            good = (glades.outside_of(place, x, z) < -INSIDE - needs) & may_stand(x, z, np.full(TRIES, needs))
            for there_x, there_z, room in standing:
                good &= np.hypot(x - there_x, z - there_z) > needs + room
            for there_x, there_z, room in found:
                good &= np.hypot(x - there_x, z - there_z) > (1.0 + STEP) * (needs + room)
            close = np.hypot(*((starts + ends) / 2.0 - middle).T) - np.hypot(*(ends - starts).T) / 2.0 - wide <= away.max() + needs
            if close.any():
                good &= (hollows._to_lines(np.column_stack([x, z]), starts[close], ends[close]) > wide[close] + needs).all(axis=1)
            if not good.any():
                continue
            i = int(np.argmax(good))
            found.append((x[i], z[i], needs))
            standing.append((x[i], z[i], needs))
            yield x[i], z[i], self.names.index(name), size

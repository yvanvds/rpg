"""The land round the settlements that lie in or by a forest (#442; docs/design/world-building.md, "The land round a settlement"), for build_trees.py. It needs scipy.

data/world/clearings.json says which settlements have some, and how each uses its wood; without that file beside the layout there is none, and a settlement keeps the trees out of its footprint.

- The open land of a settlement has a shape of its own (outside_of()): its footprint and what lies round that, farther along the roads and the brooks and on gentle land, with bays, and tongues of
  wood between them. There lies a part of the forest that is made for it, with short grass and a few trees.
- Round that the wood is worked. Trees are taken from it, the more the nearer the houses are and farther out along the roads (Felling), and most leave a stump. Between those lie grounds that were
  felled as a whole (cells_of()), each long ago, lately, or as a coppice: parts of the forest too, which data/world/forests.json describes as any other.
- A grove is a glade of its forest, with an outline that is less even, or the glade that it has already gets such a one. Nobody fells there.
- In a settlement the roads go on as paths, up to where they meet (paths_of()).

The forest grows without all this first, which settles its hollow, its rare and its named trees, and then again with it (regrown.py): only where the land is worked does the second count.
"""

import copy
import json
import os

import numpy as np
from numba import njit

import borders
import fallen
import forest_parts
import glades
import roads
import settlements
import stands
from noise import fractal, hash_of_one, smoothstep

NAME, PATHS = "clearings.json", "paths.json"  # the settings, beside the layout, and the file in world_build/parts/ with the paths
# How a settlement uses the land round it: "opens" is from how many to how many metres past its footprint its open land goes on, and "by_road" and "by_brook" how many more along those; "cuts" is over
# how many metres round that the wood gets thinner, and "far_by_road" how many more along a road; "takes" is which share of the old trees is gone next to the open land, and "stumps" how many of those
# left one that is still there; "fells" is which share of the land there is felled as a whole, in pieces of some "piece" metres, and "ages" how common each part is that such a piece can be.
PLACE = {"opens": [8.0, 90.0], "by_road": 70.0, "by_brook": 35.0, "cuts": 230.0, "far_by_road": 120.0, "takes": 0.9, "stumps": 0.6, "fells": 0.65, "piece": 58.0,
         "ages": {"felled": 1.0, "regrown": 1.0, "coppice": 1.0}, "open": "open", "stacks": 1.0, "paths": True}
GROVE = {"glade": "", "size": 0.0, "long": 1.0, "turn": 0.0, "uneven": 2.0}
# Of a forest: which of its parts is what of the above, the layers from which trees are taken and between which shares of the taking, as borders.LASTS; the parts in which nobody fells, though the open land of a settlement can go over them; and what is
# stacked there, as "fallen" of a part has it.
FOREST = {"parts": None, "takes": None, "spares": [], "stacks": {}}
BAYS = ((150.0, 2, 1.7), (38.0, 2, 0.5))  # the noises that make bays and tongues: metres long, octaves, and how strong
BESIDE = 30.0  # metres from a road or a brook over which the open land and the worked wood go on along it
STEEP = (9.0, 20.0)  # degrees from where on the open land goes on less, and from where on not at all
TOO_STEEP = (17.0, 28.0)  # and the same for those who fell trees
UNEVEN = (210.0, 0.7, 1.3)  # how the width of the worked wood changes: metres from a wide place to the next, between which shares
WARP = (19.0, 2, 15.0)  # what makes the edges of the felled pieces uneven: metres long, octaves, and metres
WORKED = 0.02  # how much of the wood is taken where it counts as worked
ROUND_FOOTPRINT = 18.0  # metres round a footprint in which it is another wood for that
ROUND_GLADE = 26.0  # metres round a glade with another outline in which the wood is another
GATHERED = 0.45  # from which share of the taking on no dead wood lies there any more: people carry it home
ENDS_NEAR, JOINS = 45.0, 0.16  # metres from the footprint within which a road ends that goes on as a path, and how far from the middle the paths meet, against its size
WIGGLES = (34.0, 3.0)  # how a path winds: metres long, and metres
OFF_ROAD = 0.35  # how much is stacked away from the roads, against beside them
STUMP = (0.7, 1.45)  # the sizes of the stumps
STONES = ("boulder", "crag")  # of what lies there: what nobody carries home


def read_settings(path, layout, forests, kinds_of_fallen):
    """The settings with every key filled in, for a [layout] and the [forests] of forests.json; None without that file."""
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)

    def filled(what, found, keys):
        missing, unknown = {key for key, value in keys.items() if value is None} - set(found), set(found) - set(keys)
        if missing or unknown:
            raise stands.SettingsError(f"{NAME}: {what} needs {', '.join(sorted(missing)) or 'nothing more'}, and can't have {', '.join(sorted(unknown)) or 'nothing it has'}")
        return {**keys, **found}

    settings = filled("the file", {key: value for key, value in settings.items() if key != "_comment"}, {"forests": None, "stumps": None, "settlements": None, "groves": {}})
    known = {place["id"]: place for place in layout.get("settlements", [])}
    unknown = {*settings["settlements"], *settings["groves"]} - set(known) | set(settings["forests"]) - set(forests) | set(settings["stumps"].values()) - set(kinds_of_fallen)
    if unknown:
        raise stands.SettingsError(f"{NAME} has an unknown {', '.join(sorted(unknown))}")
    for name, forest in settings["forests"].items():
        forest = settings["forests"][name] = filled(name, forest, FOREST)
        unknown = {*forest["parts"].values(), *forest["spares"]} - set(forests[name]["parts"]) | set(forest["takes"]) - {layer["id"] for layer in forests[name]["layers"]}
        if unknown:
            raise stands.SettingsError(f"{NAME}: {name} has no {', '.join(sorted(unknown))}")
    settings["settlements"] = {id: filled(id, place, PLACE) for id, place in settings["settlements"].items()}
    settings["groves"] = {id: filled(id, grove, GROVE) for id, grove in settings["groves"].items()}
    kinds = {kind for forest in forests.values() for kind in forest["glades"].get("kinds", {})}
    unknown = {grove["glade"] for grove in settings["groves"].values() if grove["glade"]} - kinds
    if unknown:
        raise stands.SettingsError(f"{NAME}: no forest has a glade {', '.join(sorted(unknown))}")
    return settings


def without(forest, settings, name):
    """The [forest] of that [name] as it is without the settlements: the parts that are made for those have nothing in them, and the layers that only they have are not there, or the wood that grows
    first would be another."""
    if settings is None or name not in settings["forests"]:
        return forest
    others = [part for part in forest["parts"].values() if not part["made"]]
    layers = [layer for layer in forest["layers"] if not others or any(layer["id"] in part["layers"] for part in others)]
    return {**forest, "layers": layers, "parts": {id: {**stands.PART, "layers": {}} if part["made"] else part for id, part in forest["parts"].items()}}


def from_footprint(place, x, z):
    """How many metres each place lies outside the footprint of a settlement; below 0 in it."""
    if "outline" not in place:
        return np.hypot(x - place["at"][0], z - place["at"][1]) - place["radius"]
    away = np.full(np.shape(x), np.inf)
    for (ax, az), (bx, bz) in settlements.sides(place["outline"]):
        dx, dz = bx - ax, bz - az
        share = np.clip(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz), 0.0, 1.0)
        away = np.minimum(away, np.hypot(x - ax - share * dx, z - az - share * dz))
    return np.where(settlements.inside((x, z), place["outline"]), -away, away)


def outside_of(place, how, x, z, by_road, by_brook, slope, seed):
    """How many metres, about, each place lies outside the open land of a settlement, which uses it as [how] says; below 0 in it. [by_road] and [by_brook] are how near those are, 0 to 1."""
    least, most = how["opens"]
    noise = sum(strong * fractal(x, z, seed, f"open_{place['id']}_{i}", long, octaves) for i, (long, octaves, strong) in enumerate(BAYS))
    more = (most - least) * np.clip(0.42 + noise, 0.0, 1.0) * (1.0 - smoothstep((slope - STEEP[0]) / (STEEP[1] - STEEP[0])))
    return from_footprint(place, x, z) - least - more - how["by_road"] * by_road - how["by_brook"] * by_brook


def cells_of(x, z, piece, seed):
    """Shares the land out over pieces some [piece] metres wide, as people divide a wood to fell it: (two numbers of the piece of each place, its middle)."""
    x, z = (v + WARP[2] * fractal(x, z, seed, f"piece_{way}", *WARP[:2]) for v, way in ((x, "east"), (z, "south")))
    found = np.empty((4, x.size))
    _find_cells(found, x.ravel(), z.ravel(), float(piece), *(stands.seed_of(seed, which) for which in (90, 91)))
    return found.reshape(4, *x.shape)


@njit(nogil=True, cache=True)
def _find_cells(found, xs, zs, piece, seed_x, seed_z):
    for i in range(len(xs)):
        x, z, best = xs[i], zs[i], np.inf
        for east in (-1, 0, 1):
            for south in (-1, 0, 1):
                column, row = np.floor(x / piece) + east, np.floor(z / piece) + south
                of = np.uint32(np.int64(column)), np.uint32(np.int64(row))
                at_x = (column + 0.12 + 0.76 * (hash_of_one(*of, seed_x) / 4294967296.0)) * piece
                at_z = (row + 0.12 + 0.76 * (hash_of_one(*of, seed_z) / 4294967296.0)) * piece
                away = np.hypot(x - at_x, z - at_z)
                if away < best:
                    best = away
                    found[0, i], found[1, i], found[2, i], found[3, i] = column, row, at_x, at_z


class Felling:
    """The trees that people take from a wood: a borders.Thinning of the layers that [takes] names. It remembers which those were."""

    def __init__(self, thinning, takes):
        self.thinning, self.takes, self.trees = thinning, takes, []

    def stays(self, trees, layer):
        if layer not in self.takes:
            return np.ones(len(trees), bool)
        stay = self.thinning.stays(trees.x, trees.z, f"{layer}_taken", self.takes[layer])
        self.trees.append(trees.only(~stay))
        return stay


class Round:
    """What the settlements do to one forest, on a [grid]: the [numbers] of the parts with those that are made for them, which places are [worked], where the wood is another for them ([changed]), and how
    much of it is taken ([taken]), 0 to 1; how many of those trees left a stump ([stumps]), and how much is stacked there ([stacks])."""

    def __init__(self, grid, numbers):
        self.grid, self.numbers, self.made = grid, numbers.copy(), np.zeros(grid.shape, bool)
        self.changed, self.taken = np.zeros(grid.shape, bool), np.zeros(grid.shape, np.float32)
        self.stumps, self.stacks = np.zeros(grid.shape, np.float32), np.zeros(grid.shape, np.float32)

    def on(self, grid):
        """The same on [grid], which is a piece of its own."""
        row, column = (round((start - own) / grid.pixel) for start, own in ((grid.z0, self.grid.z0), (grid.x0, self.grid.x0)))
        found = copy.copy(self)
        found.grid = grid
        for name in ("numbers", "made", "changed", "taken", "stumps", "stacks"):
            setattr(found, name, getattr(self, name)[row:row + grid.count, column:column + grid.count])
        return found

    def is_made(self, x, z):
        return borders.value_at(self.grid, self.made.astype(np.float32), x, z, 0) > 0.5

    def taken_at(self, x, z):
        """How much is taken from the wood at each place; all of it where a part lies that is made for a settlement."""
        return np.where(self.is_made(x, z), 1.0, borders.value_at(self.grid, self.taken, x, z))

    def felling(self, takes, seed):
        thinning = borders.Thinning(self.grid, seed)
        thinning.gone, thinning.strays = self.taken, np.zeros(self.grid.shape, np.float32)
        return Felling(thinning, takes)

    def what_lies_stays(self, names, kind, x, z):
        """Which of the pieces of dead wood and the boulders are left, of the [kind]s that are numbers of [names]."""
        stone = np.array([name.startswith(STONES) for name in names])[kind]
        chance = stands.chances(np.rint(x * 100.0), np.rint(z * 100.0), 442, 92)
        return stone | (chance >= self.taken_at(x, z) / GATHERED)


class Clearings:
    """The settlements of the [layout] that have land of their own in or by a forest, by the [settings]. [streets] are the roads with their paths, lines of x and z, and [brooks] the same."""

    def __init__(self, settings, layout, streets, brooks, seed):
        self.settings, self.streets, self.brooks, self.seed = settings, streets, brooks, seed
        self.places = {place["id"]: place for place in layout.get("settlements", [])}
        self.opens = {*settings["settlements"], *settings["groves"]}

    def round(self, forest, grid, numbers, slope, number_of):
        """The Round of a [forest], where its parts have those [numbers] on [grid] and the land that [slope], in degrees; [number_of](part) is the number of a part. None if no settlement is near."""
        how_here = self.settings["forests"].get(forest)
        near = [id for id, how in self.settings["settlements"].items() if self._reaches(self.places[id], how, grid)] if how_here else []
        if not near:
            return None
        x, z = grid.places()
        by_road, by_brook = (np.exp(-(forest_parts._away(lines, grid) / BESIDE) ** 2) for lines in (self.streets, self.brooks))
        not_steep = 1.0 - smoothstep((slope - TOO_STEEP[0]) / (TOO_STEEP[1] - TOO_STEEP[0]))
        found = Round(grid, numbers)
        spared = np.isin(numbers, [number_of(part) for part in how_here["spares"]])
        opened = np.full(grid.shape, np.inf)
        for id in near:
            how, place = self.settings["settlements"][id], self.places[id]
            outside = outside_of(place, how, x, z, by_road, by_brook, slope, self.seed)
            even = np.clip(0.5 + 1.4 * fractal(x, z, self.seed, f"worked_{id}", UNEVEN[0], 2), 0.0, 1.0)
            wide = how["cuts"] * (UNEVEN[1] + (UNEVEN[2] - UNEVEN[1]) * even) + how["far_by_road"] * by_road
            much = np.where(spared, 0.0, smoothstep(1.0 - np.maximum(outside, 0.0) / np.maximum(wide, 1e-3)) * not_steep)
            column, row, at_x, at_z = cells_of(x, z, how["piece"], self.seed)
            # The whole of a piece is felled or none of it: it goes by its middle.
            fells = stands.chances(column, row, self.seed, 93) < how["fells"] * borders.value_at(grid, much.astype(np.float32), at_x, at_z)
            ages = {age: common for age, common in how["ages"].items() if age in how_here["parts"]}
            upto = np.cumsum(list(ages.values())) / max(sum(ages.values()), 1e-9)
            age = np.array([number_of(how_here["parts"][name]) for name in ages])[np.minimum(np.searchsorted(upto, stands.chances(column, row, self.seed, 94)), len(ages) - 1)] if ages else numbers
            fells = fells & (much > 0.06) & (len(ages) > 0) & (opened > 0.0)
            here = outside < 0.0
            found.numbers = np.where(here, number_of(how_here["parts"][how["open"]]), np.where(fells, age, found.numbers))
            found.made |= fells | here
            stronger = how["takes"] * much > found.taken
            found.stumps, found.stacks = np.where(stronger, how["stumps"], found.stumps), np.maximum(found.stacks, how["stacks"] * much * (OFF_ROAD + (1.0 - OFF_ROAD) * by_road))
            found.taken = np.maximum(found.taken, how["takes"] * much).astype(np.float32)
            found.changed |= from_footprint(place, x, z) < ROUND_FOOTPRINT
            opened = np.minimum(opened, outside)
        # What is a felled ground or a coppice already stays one, and in a part that is made nothing more is taken: it has what it has.
        found.numbers = np.where(numbers > 0, found.numbers, 0).astype(numbers.dtype)
        found.made &= numbers > 0
        found.taken = np.where(found.made, 0.0, found.taken).astype(np.float32)
        found.changed |= found.made | (found.taken > WORKED)
        return found

    def _reaches(self, place, how, grid):
        x0, z0, x1, z1 = settlements.bounds(place)
        far = how["opens"][1] + how["by_road"] + how["cuts"] * UNEVEN[2] + how["far_by_road"]
        size = (grid.count - 1) * grid.pixel
        return x1 + far > grid.x0 and z1 + far > grid.z0 and x0 - far < grid.x0 + size and z0 - far < grid.z0 + size

    def groves(self, opened, forest_at):
        """The Glades [opened] with those of the groves among them, whose forest is [forest_at](x, z), and with the less even outlines that those have which lie in a grove."""
        found = [dict(glade) for glade in opened.list]
        for id, how in self.settings["groves"].items():
            x, z = self.places[id]["at"]
            if not how["glade"]:
                for glade in found:
                    if np.hypot(glade["x"] - x, glade["z"] - z) < self.places[id]["radius"]:
                        glade["uneven"] = how["uneven"]
                continue
            forest = forest_at(x, z)
            if (forest, how["glade"]) in opened.kinds:
                # What lies under it now has no place of its own any more.
                found = [glade for glade in found if np.hypot(glade["x"] - x, glade["z"] - z) > glade["size"] + how["size"]]
                found.append({"forest": forest, "kind": how["glade"], "x": float(x), "z": float(z), "size": float(how["size"]), "long": how["long"], "turn": float(np.radians(how["turn"])),
                              "seed": int(np.random.default_rng([442, round(x) & 0xFFFF, round(z) & 0xFFFF]).integers(1 << 30)), "uneven": how["uneven"], "grove": id})
        changed = copy.copy(opened)
        changed.list = found
        return changed


    def groves_changed(self, before, now, forest, grid):
        """Where on [grid] the wood of a [forest] is another for its groves: round the glades that are not the same [before] and [now], and in the footprints of the groves in it."""
        x, z = grid.places()
        found = np.zeros(grid.shape, bool)
        for one, other in ((before, now), (now, before)):
            for glade in one.list:
                if glade["forest"] == forest and glade not in other.list:
                    found |= np.hypot(x - glade["x"], z - glade["z"]) < glades.furthest(glade) + glades.EDGE[2] + ROUND_GLADE
        for id in self.settings["groves"]:
            found |= from_footprint(self.places[id], x, z) < ROUND_FOOTPRINT
        return found


def lies_by(forest, settings, name):
    """The [forest] of that [name] of forests.json as fallen.lay() asks for it when only what the settlements make is laid: the parts that are made have what they have, and all the others what is
    stacked in the worked wood."""
    how = settings["forests"][name]
    of_town = set(how["parts"].values())
    parts = {id: {**part, "fallen": part["fallen"] if id in of_town else how["stacks"]} for id, part in forest["parts"].items()}
    return {**forest, "seed": forest["seed"] + 442, "fallen": how["stacks"], "parts": parts}


def stumps(felled, found, settings, forest, land, trees, kinds_of_trees, pieces, steep, seed, may_stand, lying):
    """The stumps of the trees that were [felled], a list of stands.Trees, in the Round [found], as fallen.lay() gives what lies there: (kinds, numbers). They keep clear of the [trees] that stand
    there and of what is [lying] there."""
    from scipy.spatial import cKDTree
    names, tree_names = list(pieces), list(kinds_of_trees)
    all_felled = felled[0]
    for more in felled[1:]:
        all_felled = all_felled.and_also(more)
    columns, rows = np.rint(all_felled.x * 100.0), np.rint(all_felled.z * 100.0)
    family = [name.split("_")[0] for name in tree_names]
    becomes = np.array([names.index(settings["stumps"][one]) if one in settings["stumps"] else -1 for one in family])
    share = borders.value_at(found.grid, found.stumps, all_felled.x, all_felled.z)
    stays = (stands.chances(columns, rows, seed, 95) < share) & (becomes[all_felled.kind] >= 0) & ~found.is_made(all_felled.x, all_felled.z) & may_stand(all_felled.x, all_felled.z, np.full(len(all_felled), 0.8))
    if len(trees) and stays.any():
        free = np.array([kinds_of_trees[name]["free"] for name in tree_names])[trees.kind] * trees.size
        away, nearest = cKDTree(trees.places()).query(all_felled.places(), k=min(3, len(trees)))
        stays &= (away.reshape(len(all_felled), -1) > 0.5 * free[nearest].reshape(len(all_felled), -1) + 0.7).all(axis=1)
    made = []
    for i in np.flatnonzero(stays):
        chance = np.random.default_rng([seed, 442, int(columns[i]) & 0xFFFFFFFF, int(rows[i]) & 0xFFFFFFFF])
        kind = names[becomes[all_felled.kind[i]]]
        crown = kinds_of_trees[tree_names[all_felled.kind[i]]]["crown"] * all_felled.size[i]
        size = float(np.clip(crown / 5.5 * chance.uniform(0.85, 1.15), *STUMP))
        wide = np.array([pieces[kind]["wide"] * size])
        circles = np.array([[all_felled.x[i], all_felled.z[i]]])
        if lying.clear(circles, wide, False, (-442, i)):
            lying.add(circles, wide, False, (-442, i), 0)
            made.append({"kind": kind, "x": all_felled.x[i], "z": all_felled.z[i], "way": chance.uniform(0.0, 2.0 * np.pi), "size": size, "circles": circles, "wide": wide, "along": np.zeros(1),
                         "high": chance.uniform(*pieces[kind]["high"]), "light": chance.uniform(0.72, 1.05), "moss": chance.uniform(0.0, 0.45), "stands": pieces[kind]["stands"], "even": pieces[kind]["even"]})
    if made:
        fallen._rest(made, land, {"fits": {}}, steep)
    made = [piece for piece in made if piece["at"] is not None]
    return np.array([names.index(piece["kind"]) for piece in made], np.int64), np.array([piece["at"] for piece in made], np.float64).reshape(-1, fallen.NUMBERS)


def paths_of(settings, layout, lines, in_river, seed):
    """The paths in the settlements that are to have some: of each the surface of the road that it goes on from, and its x, z and width along it. [lines] are the roads as roads.read() gives them, and
    [in_river](x, z) says which places are in a river: there a path ends, for want of a bridge."""
    found = []
    for id, how in settings["settlements"].items() if settings is not None else ():
        place = next(place for place in layout["settlements"] if place["id"] == id)
        if not how["paths"]:
            continue
        middle = np.array(place["at"], np.float64)
        chance = np.random.default_rng([442, round(middle[0]) & 0xFFFF, round(middle[1]) & 0xFFFF])
        size = float(np.abs(from_footprint(place, *middle)))
        turn = chance.uniform(0.0, 2.0 * np.pi)
        joins = middle + JOINS * size * np.array([np.cos(turn), np.sin(turn)])
        for road, line in lines:
            points = line[:, [roads.X, roads.Z, roads.WIDTH]].astype(np.float64)
            for end in (points, points[::-1]):
                if len(end) < 6 or abs(from_footprint(place, end[0, 0], end[0, 1])) > ENDS_NEAR:
                    continue
                way = end[0, :2] - end[min(5, len(end) - 1), :2]
                way /= max(np.hypot(*way), 1e-9)
                to = joins - end[0, :2]
                far = np.hypot(*to)
                # In the way that the road came, and then round to where they meet.
                bends = end[0, :2] + 0.4 * far * way, joins - 0.3 * far * (to / max(far, 1e-9))
                share = np.linspace(0.0, 1.0, max(int(far / 2.0), 4))[:, None]
                path = (1 - share) ** 3 * end[0, :2] + 3 * (1 - share) ** 2 * share * bends[0] + 3 * (1 - share) * share ** 2 * bends[1] + share ** 3 * joins
                winds = np.sin(np.pi * share[:, 0])
                path = path + WIGGLES[1] * winds[:, None] * np.column_stack([fractal(path[:, 0], path[:, 1], seed, f"path_{axis}", WIGGLES[0], 2) / 0.4 for axis in ("east", "south")])
                dry = ~in_river(path[:, 0], path[:, 1])
                # The pieces between the rivers.
                for piece in np.split(np.arange(len(path)), np.flatnonzero(np.diff(dry.astype(int))) + 1):
                    if dry[piece[0]] and len(piece) > 3:
                        found.append((road["surface"], np.column_stack([path[piece], np.full(len(piece), end[0, 2])])))
    return found


def write_paths(folder, paths):
    with open(os.path.join(folder, "parts", PATHS), "w", encoding="utf-8") as f:
        json.dump([{"surface": surface, "points": np.round(line, 2).tolist()} for surface, line in paths], f)
        f.write("\n")


def read_paths(folder):
    """The paths of the world in [folder] as paths_of() gives them; none where none are built."""
    path = os.path.join(folder, "parts", PATHS)
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8") as f:
        return [(one["surface"], np.array(one["points"], np.float64)) for one in json.load(f)]

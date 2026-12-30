"""The dead wood and the boulders of a forest (#400; docs/design/world-building.md, "Dead wood and boulders"), for build_trees.py: where each trunk that
fell, stump, branch and stone lies. It needs scipy.

data/world/fallen.json says what there is, and in which sets it lies: a tree that broke is its stump, the trunk beside it and branches round that, and
boulders lie together, large ones and small ones. How many there are of each set goes by the part of the forest and by the kind of glade
(forests.json, "fallen"). For each set, in the order of the file:

- it lies on the land, by the causes that decide on the ground too, and in patches; or by the old trees, under their crowns or at their foot; or in a glade;
- its pieces are of the family of the nearest old tree where they can be, so that a beech lies in the beech halls;
- it lies as it fell: what the storm threw over points about the same way all over the forest, and what lies there for long lies across the slope;
- it is tried a few times, turned and moved, until each of its pieces has a place: on ground that is even enough, not where no tree can stand
  either (build_trees.py), and with room to walk past the trees and what lies there already.

The sets that are "last" are laid when the hollow trees are settled (hollows.py), so that those are the same with and without them.

Trees stay where they are, but for the low growth that the settings name, such as brambles, right where a solid piece comes to lie.

Everything follows from the place and the seed: the same input gives the same.
"""

import json
import math
import os

import numpy as np
from scipy.spatial import cKDTree

import causes
import stands
from noise import fractal, smoothstep

HERE = os.path.dirname(os.path.abspath(__file__))
SETTINGS = os.path.join(HERE, "..", "..", "data", "world", "fallen.json")
ASSETS = os.path.join(HERE, "..", "..", "assets", "fallen")
EVEN = 0.24  # metres that the ground under a long piece can be higher or lower than the piece lies, unless its kind says otherwise
KIND = {"long": [0.0, 0.0], "wide": None, "foot": 0.0, "loose": False, "stands": False, "even": EVEN, "high": [0.9, 1.12]}
SET = {"by": "land", "at": [0.0, 0.0], "moves": 3.0, "likes": {}, "patches": None, "lies": "any", "over": 5.0, "moss": [0.0, 0.5], "fits": {}, "last": False, "pieces": None}
PIECE = {"kinds": None, "kin": False, "count": [1, 1], "at": [0.0, 0.0], "points": "any", "size": [0.9, 1.1]}
BY, LIES, POINTS = ("land", "old_trees"), ("any", "storm", "across"), ("any", "out")
NUMBERS = 12  # of each piece in the file: x, y, z, size; how it is turned, a quaternion; how high it is, light, moss, damp
ROUND_TILE = 128.0  # metres round a tile in which one looks for what lies there with it, when only that is built (#483)
ROOM = 0.55  # metres that a solid piece leaves free all round it, of the way past it: the trees do the same
OLD = 5.0  # how wide the crown of an old tree is at least, metres from its middle
TRIES = 10
TOUCHES = 0.8  # two stones of a set that touch lie so near, against how wide they are together
BUCKET = 5.0  # metres along a square in which one looks for what lies there


def read_settings(path=SETTINGS, assets=ASSETS):
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
    if set(settings) - {"_comment"} != {"storm", "steep", "gives_way", "kinds", "sets"}:
        raise stands.SettingsError("fallen.json must have \"storm\", \"steep\", \"gives_way\", \"kinds\" and \"sets\"")

    def filled(what, found, keys):
        missing = {key for key, value in keys.items() if value is None and key != "patches"} - set(found)
        if missing or set(found) - set(keys):
            raise stands.SettingsError(f"fallen.json: {what} needs {', '.join(sorted(missing)) or 'nothing more'}, and can't have {', '.join(sorted(set(found) - set(keys))) or 'nothing it has'}")
        return {**keys, **found}

    for name, kind in settings["kinds"].items():
        settings["kinds"][name] = filled(f"the kind {name}", kind, KIND)
        if not os.path.exists(os.path.join(assets, f"{name}.scn")):
            raise stands.SettingsError(f"fallen.json: there is no {name} in assets/fallen")
    for name, one in settings["sets"].items():
        one = settings["sets"][name] = filled(f"the set {name}", one, SET)
        if one["by"] not in BY or one["lies"] not in LIES:
            raise stands.SettingsError(f"fallen.json: the set {name} can be by {' or '.join(BY)}, and lie {', '.join(LIES)}")
        if set(one["likes"]) - set(causes.NAMES):
            raise stands.SettingsError(f"fallen.json: the set {name} goes by an unknown {', '.join(sorted(set(one['likes']) - set(causes.NAMES)))}")
        for i, piece in enumerate(one["pieces"]):
            piece = one["pieces"][i] = filled(f"a piece of {name}", piece, PIECE)
            if piece["points"] not in POINTS or set(piece["kinds"]) - set(settings["kinds"]):
                raise stands.SettingsError(f"fallen.json: a piece of {name} has an unknown {', '.join(sorted(set(piece['kinds']) - set(settings['kinds']))) or piece['points']}")
    return settings


def check(forests, settings):
    """Says when a part, a glade or a forest names a set that there is not."""
    for name, forest in forests.items():
        for where, found in [(name, forest), *((f"{one} of {name}", some) for one, some in [*forest["parts"].items(), *forest["glades"].get("kinds", {}).items()])]:
            unknown = set(found["fallen"]) - set(settings["sets"])
            if unknown:
                raise stands.SettingsError(f"forests.json: {where} has an unknown set {', '.join(sorted(unknown))} of what fell")


class Lying:
    """The room that is taken: circles, each of a piece of a set."""

    def __init__(self):
        self.squares = {}

    def add(self, circles, wide, loose, set_of, number):
        for (x, z), radius in zip(circles, wide):
            self.squares.setdefault((int(x // BUCKET), int(z // BUCKET)), []).append((x, z, radius, loose, set_of, number))

    def clear(self, circles, wide, loose, set_of):
        """Whether there is room for a piece with these circles. It can touch those of its own set [set_of], but not nearly: one gets past, or there is no gap."""
        touched, too_near = set(), set()
        for (x, z), radius in zip(circles, wide):
            column, row = int(x // BUCKET), int(z // BUCKET)
            # One as large as a house reaches farther than the next square.
            reach = max(math.ceil((radius + 2.0 * ROOM) / BUCKET), 1)
            for square in ((column + i, row + j) for i in range(-reach, reach + 1) for j in range(-reach, reach + 1)):
                for other_x, other_z, other_wide, other_loose, other_set, number in self.squares.get(square, ()):
                    away = math.hypot(x - other_x, z - other_z)
                    if away < other_wide + radius + (0.0 if loose or other_loose else 2.0 * ROOM):
                        if other_set != set_of:
                            return False
                        too_near.add(number)
                        if away < TOUCHES * (other_wide + radius) + 0.05:
                            touched.add(number)
        return too_near <= touched


def lay(forest, kinds_of_trees, settings, land, trees, may_stand, lying, last=False):
    """What lies in a [forest] of the settings of the trees, on that [land] with those [trees], of the [kinds_of_trees] of the settings: (the number of the kind of
    each piece, its NUMBERS, which of the trees give way). [may_stand](x, z, free) says where a tree can. [lying] is a Lying, which it fills. Once for the sets that are
    not the [last], and once, when some trees are hollow, for those that are."""
    names, kinds, tree_names = list(settings["kinds"]), settings["kinds"], list(kinds_of_trees)
    free = np.array([kinds_of_trees[name]["free"] for name in tree_names], np.float64)[trees.kind] * trees.size
    old = np.flatnonzero(np.array([kinds_of_trees[name]["crown"] >= OLD for name in tree_names])[trees.kind])
    old_places = cKDTree(np.column_stack([trees.x[old], trees.z[old]])) if len(old) else None
    everything = cKDTree(trees.places()) if len(trees) else None
    gives_way = np.isin(np.array(tree_names)[trees.kind], settings["gives_way"])
    parts = [forest, *forest["parts"].values()]
    found, gone = [], np.zeros(len(trees), bool)

    for number, (name, how) in enumerate(settings["sets"].items()):
        if how["last"] != last:
            continue
        seed = [forest["seed"], 400, number]
        middles = _middles(forest, parts, name, how, land, trees, tree_names, old, seed)
        if land.only is not None and middles:
            near = land.only.have(*(np.array([middle[i] for middle in middles]) for i in (0, 1)), ROUND_TILE)
            middles = [middle for middle, is_near in zip(middles, near) if is_near]
        for attempt in range(TRIES):
            if not len(middles):
                break
            proposals = [_propose(middle, how, kinds, settings, land, trees, old, old_places, tree_names, [*seed, *middle[3:5], attempt]) for middle in middles]
            pieces = [piece for proposal in proposals for piece in proposal]
            _rest(pieces, land, how, settings["steep"])
            good = np.array([piece["at"] is not None for piece in pieces])
            circles = np.concatenate([piece["circles"] for piece in pieces])
            wide = np.concatenate([piece["wide"] for piece in pieces])
            of_piece = np.repeat(np.arange(len(pieces)), [len(piece["circles"]) for piece in pieces])
            loose = np.array([kinds[piece["kind"]]["loose"] for piece in pieces])[of_piece]
            good[of_piece[~may_stand(circles[:, 0], circles[:, 1], wide + 0.2)]] = False
            # What stands too near each, of the trees.
            under = [[] for _ in pieces]
            if everything is not None and not how["fits"]:
                near = everything.sparse_distance_matrix(cKDTree(circles), float(free.max() + wide.max()) + ROOM, output_type="ndarray")
                tree, circle, away = near["i"], near["j"], near["v"]
                close = away < np.where(loose[circle], 0.45 * free[tree] + wide[circle], free[tree] + wide[circle] + ROOM)
                tree, circle = tree[close], circle[close]
                low = gives_way[tree]
                good[of_piece[circle[~low]]] = False
                for one, piece in zip(tree[low & ~loose[circle]], of_piece[circle[low & ~loose[circle]]]):
                    under[piece].append(one)
            left, first = [], 0
            for middle, proposal in zip(middles, proposals):
                mine = range(first, first + len(proposal))
                first += len(proposal)
                set_of, done = (number, *middle[3:5]), []
                # At first all of it has to fit; later what fits, but not without the first of it.
                if good[mine[0]] and (attempt >= TRIES / 2 or good[mine].all()):
                    for i in mine:
                        piece, is_loose = pieces[i], kinds[pieces[i]["kind"]]["loose"]
                        if not good[i]:
                            continue
                        if not how["fits"]:
                            if not lying.clear(piece["circles"], piece["wide"], is_loose, set_of):
                                if i == mine[0]:
                                    break
                                continue
                            lying.add(piece["circles"], piece["wide"], is_loose, set_of, i)
                        done.append(piece)
                        gone[under[i]] = True
                if not done:
                    left.append(middle)
                found += [(names.index(piece["kind"]), piece["at"]) for piece in done]
            middles = left
    kind = np.array([one for one, _ in found], np.int64)
    return kind, np.array([numbers for _, numbers in found], np.float64).reshape(-1, NUMBERS), gone


def lines(kind, numbers, kinds):
    """Of what lay() gave: where each piece begins and ends (x and z of both), how far it reaches to both sides, and whether one steps over it."""
    names = list(kinds)
    long = np.array([kinds[name]["long"] for name in names], np.float64)[kind] * numbers[:, 3:4]
    y, z, w = numbers[:, 5], numbers[:, 6], numbers[:, 7]
    along = np.column_stack([1.0 - 2.0 * (y * y + z * z), 2.0 * (numbers[:, 4] * z - y * w)])
    middle = numbers[:, [0, 2]]
    wide = np.array([kinds[name]["wide"] for name in names], np.float64)[kind] * numbers[:, 3]
    return middle + long[:, :1] * along, middle + long[:, 1:] * along, wide, np.array([kinds[name]["loose"] for name in names], bool)[kind]


def _middles(forest, parts, name, how, land, trees, tree_names, old, seed):
    """Where the sets of that [name] are to lie: of each x, z, how far round it may move, two numbers of its own, and the glade or the old tree that it goes by, or -1."""
    each = np.array([part["fallen"].get(name, 0.0) for part in parts])
    found = []
    if how["by"] == "old_trees":
        if how["fits"]:
            old = old[[tree_names[kind].removesuffix("_ivy") in how["fits"] for kind in trees.kind[old]]] if len(old) else old
        if len(old):
            x, z = trees.x[old], trees.z[old]
            own = np.rint(np.column_stack([x, z]) * 100.0).astype(np.int64) & 0xFFFFFFFF
            some = _chances(own, seed) < each[land.part(x, z)]
            found += [(x[i], z[i], 0.0, *own[i], old[i]) for i in np.flatnonzero(some)]
    elif each.max() > 0.0:
        pitch = float(np.clip(np.sqrt(5000.0 / each.max()), 6.0, 40.0))
        size = (land.grid.count - 1) * land.grid.pixel
        columns, rows = (values.ravel() for values in np.meshgrid(*(np.arange(np.ceil(start / pitch), np.floor((start + size) / pitch) - 1) for start in (land.grid.x0, land.grid.z0))))
        own = np.column_stack([columns, rows]).astype(np.int64) & 0xFFFFFFFF
        x, z = (columns + _chances(own, [*seed, 1])) * pitch, (rows + _chances(own, [*seed, 2])) * pitch
        share = each[land.part(x, z)] * pitch * pitch / 10000.0 * land.at(land.bears, x, z) * (land.at(land.outside_glade, x, z) > 2.0)
        share = share * np.exp(sum(much * land.at(land.causes[cause], x, z) for cause, much in how["likes"].items()))
        if how["patches"]:
            metres, covers, strays = how["patches"]
            inside = smoothstep((fractal(x, z, forest["seed"], f"fallen_{name}", metres, 2) + stands.below(covers)) / 0.1 + 0.5)
            share = share * (strays + (1.0 - strays) * inside) / (strays + (1.0 - strays) * covers)
        some = _chances(own, [*seed, 3]) < share
        found += [(x[i], z[i], how["moves"], *own[i], -1) for i in np.flatnonzero(some)]
    for i, glade in enumerate(land.glades):
        much = forest["glades"]["kinds"][glade["kind"]]["fallen"].get(name, 0.0)
        chance = np.random.default_rng([*seed, glade["seed"]])
        for one in range(int(much) + int(chance.random() < much % 1.0)):
            found.append((glade["x"], glade["z"], 0.55 * glade["size"], glade["seed"], one, i))
    return found


def _chances(own, seed):
    """For each pair of whole numbers a chance from 0 to 1."""
    value = np.full(len(own), np.random.default_rng(seed).integers(1 << 62), np.uint64)
    for column in own.T:
        value = (value ^ column.astype(np.uint64)) * np.uint64(0x9E3779B97F4A7C15)
        value ^= value >> np.uint64(29)
        value = value * np.uint64(0xBF58476D1CE4E5B9)
        value ^= value >> np.uint64(32)
    return (value >> np.uint64(11)).astype(np.float64) / 9007199254740992.0


def _propose(middle, how, kinds, settings, land, trees, old, old_places, tree_names, seed):
    """The pieces of a set round that [middle]: each its kind, where its origin is, the way it points, its size, and the circles that it covers."""
    chance = np.random.default_rng(seed)
    x, z, moves, *_, by = middle
    family, size = "", 1.0
    if how["by"] == "old_trees" and moves == 0.0:
        family = tree_names[trees.kind[by]].split("_")[0]
        away, turn = chance.uniform(*how["at"]), chance.uniform(0.0, 2.0 * np.pi)
        x, z = x + away * trees.size[by] * np.cos(turn), z + away * trees.size[by] * np.sin(turn)
        if how["fits"]:
            size = how["fits"][tree_names[trees.kind[by]].removesuffix("_ivy")] * trees.size[by]
    else:
        away, turn = moves * np.sqrt(chance.random()), chance.uniform(0.0, 2.0 * np.pi)
        x, z = x + away * np.cos(turn), z + away * np.sin(turn)
        if old_places is not None:
            # Of the few that stand nearest any, as those that stood there were.
            near = np.atleast_1d(old_places.query([x, z], k=min(3, len(old)))[1])
            family = tree_names[trees.kind[old[near[chance.integers(len(near))]]]].split("_")[0]
    if how["lies"] == "storm":
        way = np.radians(settings["storm"][0] + settings["storm"][1] * np.clip(chance.normal(), -2.0, 2.0))
    elif how["lies"] == "across":
        step = 4.0
        down = np.arctan2(*(land.at(land.height, *np.array([[x, x], [z - step, z + step]])) @ [1.0, -1.0], land.at(land.height, *np.array([[x - step, x + step], [z, z]])) @ [1.0, -1.0]))
        steep = float(land.at(land.slope, np.array([x]), np.array([z]))[0])
        way = down + np.pi / 2 + chance.normal() * np.interp(steep, [4.0, 14.0], [2.0, 0.2]) + np.pi * chance.integers(2)
    else:
        way = chance.uniform(0.0, 2.0 * np.pi)
    if how["lies"] == "storm" and moves > 3.0:
        # In a glade it lies over the middle of it, not from there on.
        x, z = middle[0] + (x - middle[0]) * 0.4 - how["over"] * np.cos(way), middle[1] + (z - middle[1]) * 0.4 - how["over"] * np.sin(way)
    moss = chance.uniform(*how["moss"])
    found, big = [], 0.0
    for piece in how["pieces"]:
        for _ in range(chance.integers(piece["count"][0], piece["count"][1] + 1)):
            common = {name: much for name, much in piece["kinds"].items() if not piece["kin"] or name.startswith(family + "_")} or piece["kinds"]
            kind = list(common)[int(np.searchsorted(np.cumsum(list(common.values())) / sum(common.values()), chance.random()))]
            grown = size * chance.uniform(*piece["size"])
            long, wide = np.array(kinds[kind]["long"]) * grown, kinds[kind]["wide"] * grown
            away, points = chance.uniform(*piece["at"]), chance.uniform(0.0, 2.0 * np.pi)
            if not found:
                turn, away, points = way, 0.0, way
                big = wide
            elif piece["points"] == "out":
                turn = points = way + chance.normal() * 0.08
                # It touches what it broke off.
                away = 0.7 * (big + wide) - long[0]
            elif how["lies"] == "storm":
                # Round the trunk.
                turn = way + chance.uniform(0.15, 0.6) * chance.choice([-1.0, 1.0])
            else:
                turn = chance.uniform(0.0, 2.0 * np.pi)
                if long[1] == 0.0 and big and chance.random() < 0.6:
                    away = TOUCHES * 0.98 * (big + wide)
            at_x, at_z = x + away * np.cos(turn), z + away * np.sin(turn)
            count = max(int(np.ceil((long[1] - long[0]) / max(wide, 0.6))), 0) + 1
            along = np.linspace(long[0], long[1], count) if count > 1 else np.zeros(1)
            circles = np.column_stack([at_x + along * np.cos(points), at_z + along * np.sin(points)])
            radii = np.full(count, wide)
            radii[0] = max(wide, kinds[kind]["foot"] * grown)
            found.append({"kind": kind, "x": at_x, "z": at_z, "way": points, "size": grown, "circles": circles, "wide": radii, "along": along,
                          "high": chance.uniform(*kinds[kind]["high"]), "light": chance.uniform(0.72, 1.05), "moss": float(np.clip(moss + chance.uniform(-0.12, 0.12), 0.0, 1.0)),
                          "stands": kinds[kind]["stands"], "even": kinds[kind]["even"]})
    return found


def _rest(pieces, land, how, steepest):
    """Gives each of [pieces] its "at": the numbers of how it rests on the ground, or None where it can't."""
    x, z = np.array([piece["x"] for piece in pieces]), np.array([piece["z"] for piece in pieces])
    step = np.array([max(piece["wide"][0], 0.8) for piece in pieces])
    height = land.at(land.height, x, z)
    east = (land.at(land.height, x + step, z) - land.at(land.height, x - step, z)) / (2.0 * step)
    south = (land.at(land.height, x, z + step) - land.at(land.height, x, z - step)) / (2.0 * step)
    damp = land.at(land.causes["wet"], x, z)
    north = land.at(land.causes["north"], x, z)
    circles = np.concatenate([piece["circles"] for piece in pieces])
    under = np.split(land.at(land.height, circles[:, 0], circles[:, 1]), np.cumsum([len(piece["circles"]) for piece in pieces])[:-1])
    for i, piece in enumerate(pieces):
        piece["at"] = None
        slope = np.hypot(east[i], south[i])
        if slope > np.tan(np.radians(steepest)):
            continue
        ahead = np.array([np.cos(piece["way"]), 0.0, np.sin(piece["way"])])
        y = height[i]
        if len(piece["along"]) > 1:
            rises, y = np.polyfit(piece["along"], under[i], 1)
            off = under[i] - (y + rises * piece["along"])
            if np.abs(off).max() > piece["even"]:
                continue
            # On what is highest under it, but for the little that it sinks in there.
            y += 0.4 * off.max()
            ahead[1] = rises
            up = np.array([-east[i], 1.0, -south[i]]) * [0.5, 1.0, 0.5]
        elif piece["stands"]:
            up = np.array([0.0, 1.0, 0.0])
            y -= piece["wide"][0] * slope
        else:
            much = 1.0 if how["fits"] else 0.65
            up = np.array([-east[i] * much, 1.0, -south[i] * much])
            y -= piece["wide"][0] * slope * (1.0 - much) + 0.03 * piece["wide"][0]
        up = up / np.linalg.norm(up)
        if len(piece["along"]) > 1:
            ahead /= np.linalg.norm(ahead)
            up = up - ahead * (up @ ahead)
            up /= np.linalg.norm(up)
        else:
            ahead = ahead - up * (up @ ahead)
            ahead /= np.linalg.norm(ahead)
        side = np.cross(ahead, up)
        moss = np.clip(piece["moss"] + 0.2 * damp[i] + 0.12 * north[i], 0.0, 1.0)
        piece["at"] = [piece["x"], y, piece["z"], piece["size"], *_quaternion(np.column_stack([ahead, up, side])), piece["high"], piece["light"], moss, damp[i]]


def _quaternion(turned):
    """x, y, z and w of a rotation whose columns are where x, y and z go."""
    trace = np.trace(turned)
    if trace > 0.0:
        s = 2.0 * np.sqrt(trace + 1.0)
        return (turned[2, 1] - turned[1, 2]) / s, (turned[0, 2] - turned[2, 0]) / s, (turned[1, 0] - turned[0, 1]) / s, s / 4.0
    i = int(np.argmax(np.diag(turned)))
    j, k = (i + 1) % 3, (i + 2) % 3
    s = 2.0 * np.sqrt(max(1.0 + turned[i, i] - turned[j, j] - turned[k, k], 1e-12))
    found = np.zeros(4)
    found[i], found[j], found[k] = s / 4.0, (turned[j, i] + turned[i, j]) / s, (turned[k, i] + turned[i, k]) / s
    found[3] = (turned[k, j] - turned[j, k]) / s
    return tuple(found)

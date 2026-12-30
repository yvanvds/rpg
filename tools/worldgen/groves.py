"""The trees outside the forests (#414; docs/design/world-building.md, "The trees of the open land"): which there are in which region, and where they go, for build_groves.py. It needs scipy.

data/world/groves.json says it. The land is that of the meadows, region by region (meadows.py), but each region has parts of its own for its trees: most of it is nearly bare,
and in the rest stand

- small woods, each one an island of [size] metres with an irregular edge, some with a glade, whose trees stands.py places as it does those of a forest;
- rows along the roads, along the water and along the edges of fields: a run of one kind, with its gaps;
- orchards, in straight rows, and those round the towns;
- loose groups on the hills, where roads meet and at bridges and fords;
- single trees;
- on the ways up into the mountains the windharps (#457), each put there by hand, all of one way across the same wind;
- after all that, the magical ones (lone_wonders.py);
- and last, along the well travelled roads, the lamp trees (lamp_trees.py).

Near a forest a wood can be of the kinds that the forest has.

Everything is worked out from the place, the seed and the names: another part or another kind in the settings moves nothing that doesn't go by it.
"""

import json
import os
import zlib

import numpy as np

import causes
import forest_parts
import stands
from noise import fractal, smoothstep
from stands import SettingsError, chances

SETTINGS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "world", "groves.json")
KEYS = {"seed", "grounds", "steep", "keeps", "seen_afar", "layers", "woods", "rows", "orchards", "groups", "towns", "near_forests", "across_wind", "by_hand", "regions"}
WOOD = {"size": None, "long": [1.0, 1.7], "ragged": 0.3, "likes": {}, "layers": None, "glade": 0.0, "fallen": {}}
ROW = {"kinds": None, "young": {}, "renewed": 0.08, "gone": 0.06, "step": None, "off": None, "run": [120, 400], "both": 0.5, "loose": 0.0, "larger": 1.0}
ORCHARD = {"kinds": None, "wide": [30, 60], "long": [40, 90], "step": 7.5, "gone": 0.07}
GROUP = {"kinds": None, "count": [3, 9], "apart": 0.85, "alike": 0.7, "larger": 1.0, "likes": {}}
REGION = {"seed": None, "palette": None, "everywhere": {}, "parts": None}
# What stands alone in the open land after all else, where one sees it from a road (lone_wonders.py), and those of them with a name.
MAGICAL = {"region": None, "kinds": None, "count": None, "apart": None, "from_road": None, "steepest": 14, "near": [], "clear": 5.0}
NAMED = {"id": None, "name": None, "why": None, "kind": None, "at": None, "size": 1.0}
PART = {"share": 0.0, "likes": {}, "at": [], "ring": 0.0}
# What stands in a part: how much of it there is, "each" on a square kilometre or the "share" of the lines that have it; and of which "kinds", with how common each is.
WHAT = {"woods": "each", "groups": "each", "lone": "each", "fields": "each", "orchards": "each", "roads": "share", "water": "share"}
RECIPES = {"woods": "woods", "groups": "groups", "fields": "rows", "roads": "rows", "water": "rows", "orchards": "orchards"}
WINDHARP = {"kind": None, "at": None, "size": 1.0, "id": "", "name": "", "why": "", "from": []}
# The lamp trees along the main roads (lamp_trees.py).
LAMPS = {"along": None, "step": None, "reach": None, "off": None, "kinds": None, "sound": None}
TRIES = 8  # places in each square of the land that are looked at for what goes there
# The squares, in metres: no more than one wood, group, tree, row or orchard in each.
PITCH = {"woods": 200.0, "groups": 150.0, "lone": 90.0, "fields": 210.0, "orchards": 330.0}
FIELDS = 1100.0  # metres of land whose fields lie the same way
OUT_OF_LINE = 0.16  # how much of a step a tree of a row or an orchard can stand out of it


def read_settings(kinds, forests, regions, sets, path=SETTINGS):
    """The settings, with every key filled in. [kinds] are those of the trees, [forests] the names of the forests, [regions] those of the meadows, and [sets] those of what can lie in a wood."""
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
    of_all = {"magical": {}, "named": [], "lamps": {}}
    settings = {**of_all, **settings}
    if set(settings) - {"_comment", *of_all} != KEYS:
        raise SettingsError(f"groves.json must have {', '.join(sorted(KEYS))}; look at {', '.join(sorted((set(settings) - {'_comment', *of_all}) ^ KEYS))}")

    def filled(what, found, keys):
        missing, unknown = {key for key, value in keys.items() if value is None} - set(found), set(found) - set(keys)
        if missing or unknown:
            raise SettingsError(f"groves.json: {what} needs {', '.join(sorted(missing)) or 'nothing more'}, and can't have {', '.join(sorted(unknown)) or 'nothing it has'}")
        return {**keys, **found}

    def known(what, found, names):
        if set(found) - set(names):
            raise SettingsError(f"groves.json: {what} has an unknown {', '.join(sorted(set(found) - set(names)))}")

    by_land = {*causes.NAMES, *forest_parts.OF_LAND}
    layers = settings["layers"] = {id: filled(f"the layer {id}", {"id": id, "kinds": {}, **layer}, stands.LAYER | {"thin": 0, "groups": 0, "rows": 0}) for id, layer in settings["layers"].items()}
    layers = settings["layers"] = {id: {**layer, "thin": layer["thin"] or None, "groups": layer["groups"] or None, "rows": layer["rows"] or None} for id, layer in layers.items()}
    for id, wood in settings["woods"].items():
        what = f"the wood {id}"
        wood = settings["woods"][id] = filled(what, wood, WOOD)
        known(what, wood["likes"], by_land)
        known(what, wood["layers"], layers)
        known(what, wood["fallen"], sets)
        for layer in wood["layers"].values():
            known(what, layer, {*stands.LAYER} - {"id"})
            known(what, layer.get("kinds", {}), kinds)
        # In the order of the layers, not of the wood.
        wood["layers"] = [{**layers[layer], **wood["layers"][layer]} for layer in layers if layer in wood["layers"]]
        if not wood["layers"] or not all(layer["kinds"] for layer in wood["layers"]):
            raise SettingsError(f"groves.json: {what} has a layer without kinds, or none at all")
    for name, keys in (("rows", ROW), ("orchards", ORCHARD), ("groups", GROUP)):
        for id, one in settings[name].items():
            what = f"{id} of the {name}"
            one = settings[name][id] = filled(what, one, keys)
            known(what, {**one["kinds"], **one.get("young", {})}, kinds)
            known(what, one.get("likes", {}), by_land)
            if not one["kinds"]:
                raise SettingsError(f"groves.json: {what} has no kinds")

    def what_stands(where, found):
        for what in list(found):
            if what not in WHAT:
                continue
            one = found[what] = filled(f"{what} in {where}", found[what], {WHAT[what]: None, "kinds": None})
            known(f"{what} in {where}", one["kinds"], settings[RECIPES[what]] if what in RECIPES else kinds)
            if one[WHAT[what]] and not one["kinds"]:
                raise SettingsError(f"groves.json: {what} in {where} has no kinds")

    known("groves.json", settings["regions"], regions)
    # Those that lie in the fields of the towns have no land of their own, and no trees.
    regions = {name for name, about in regions.items() if not about["fields"]}
    if regions - set(settings["regions"]):
        raise SettingsError(f"groves.json has no region {', '.join(sorted(regions - set(settings['regions'])))}")
    for name, region in settings["regions"].items():
        region = settings["regions"][name] = filled(f"the region {name}", region, REGION)
        known(f"everywhere in {name}", region["everywhere"], WHAT)
        for id, part in region["parts"].items():
            where = f"the part {id} of {name}"
            part = region["parts"][id] = filled(where, {**region["everywhere"], **part}, PART | {what: {WHAT[what]: 0.0, "kinds": {}} for what in WHAT})
            part.update({what: dict(part[what]) for what in WHAT})
            known(where, part["likes"], by_land)
            what_stands(where, part)
            if not part["share"] and not part["at"]:
                raise SettingsError(f"groves.json: {where} needs a share, or a place that it is at")
        if not any(part["share"] for part in region["parts"].values()):
            raise SettingsError(f"groves.json: no part of {name} has a share")
    for id, one in settings["magical"].items():
        one = settings["magical"][id] = filled(f"the magical {id}", one, MAGICAL)
        known(f"the magical {id}", one["kinds"], kinds)
        known(f"the magical {id}", [one["region"]], settings["regions"])
        for near in one["near"]:
            filled(f"a place of the magical {id}", near, {"line": None, "within": None})
    for i, one in enumerate(settings["named"]):
        one = settings["named"][i] = filled(f"the tree {one.get('id')}", one, NAMED)
        known(f"the tree {one['id']}", [one["kind"]], {kind for magical in settings["magical"].values() for kind in magical["kinds"]})
    if settings["lamps"]:
        lamps = settings["lamps"] = filled("lamps", settings["lamps"], LAMPS)
        known("lamps", lamps["kinds"], kinds)
        known("lamps (sound)", lamps["sound"], lamps["kinds"])
        known("lamps (along)", lamps["along"], ("main", "lesser", "track", "path"))
        known("lamps (reach)", lamps["reach"], ("city", "town", "camp", "grove"))
        if not lamps["sound"]:
            raise SettingsError("groves.json: lamps needs kinds that are sound, for the gates and the crossroads")
    known("near_forests", settings["near_forests"]["woods"], forests)
    for forest, woods in settings["near_forests"]["woods"].items():
        known(f"near {forest}", woods, settings["woods"])
    known("towns", settings["towns"]["orchards"]["kinds"], settings["orchards"])
    for town, some in settings["towns"]["but"].items():
        known(f"round {town}", some, settings["orchards"])
    for id, some in settings["across_wind"].items():
        some = settings["across_wind"][id] = filled(f"across_wind {id}", some, {"wind": None, "trees": None})
        for i, tree in enumerate(some["trees"]):
            tree = some["trees"][i] = filled(f"a tree across the wind of {id}", tree, WINDHARP)
            known(f"across_wind {id}", [tree["kind"]], kinds)
            if tree["id"] and not (tree["name"] and len(tree["from"]) == 2):
                raise SettingsError(f"groves.json: the tree {tree['id']} needs a name, and from where one sees it")
    for one in settings["by_hand"]:
        what = f"by hand at {one.get('at')}"
        known(what, one, {"wood", "group", "at", "size", "in"})
        known(what, [one["wood"]] if "wood" in one else [one["group"]], settings["woods" if "wood" in one else "groups"])
    return settings


def own_seed(seed, *names):
    """A seed for what has these [names], which are words or whole numbers."""
    return (seed * 1000003 + zlib.crc32("/".join(str(name) for name in names).encode())) % (1 << 31)


def chance_at(seed, name, x, z):
    """A generator for what is at that place."""
    return np.random.default_rng([seed, zlib.crc32(name.encode()), round(x * 10.0) & 0xFFFFFFFF, round(z * 10.0) & 0xFFFFFFFF])


def pick(common, chance):
    """One of the names in [common], which says how common each is, by a [chance] from 0 to 1. A name keeps its place among the others."""
    names = sorted(common)
    much = np.cumsum([common[name] for name in names])
    return names[min(int(np.searchsorted(much, chance * much[-1])), len(names) - 1)]


def sites(what, settings, parts, names, half, likes_of, may_be, there):
    """Where [what] goes in the open land: x, z and what it is there, one of the kinds of its part. [parts](x, z) is the number of the part of a place, from 1 on, of those that
    the regions have in the order of [names]; the land is [half] metres wide to each side of its middle. [likes_of](kind) says which causes it goes by, [there](cause, x, z)
    how much of them there is, and [may_be](x, z) where it can be at all."""
    pitch, seed = PITCH[what], own_seed(settings["seed"], what)
    of_part = [settings["regions"][region]["parts"][part][what] for region, part in names]
    kinds = sorted({kind for one in of_part for kind in one["kinds"]})
    if not kinds:
        return []
    each = np.array([0.0] + [one["each"] for one in of_part])
    # Of each part, up to which chance each kind goes.
    common = np.array([[0.0] * len(kinds)] + [[one["kinds"].get(kind, 0.0) for kind in kinds] for one in of_part])
    common = np.cumsum(common, axis=1) / np.maximum(common.sum(axis=1), 1e-9)[:, None]
    much = np.array([[likes_of(kind).get(cause, 0.0) for cause in (*causes.NAMES, *forest_parts.OF_LAND)] for kind in kinds])
    count = int(np.ceil(half / pitch))
    columns, rows = (some.ravel() for some in np.meshgrid(np.arange(-count, count), np.arange(-count, count)))
    best, found = np.full(len(columns), -np.inf), [np.zeros(len(columns)), np.zeros(len(columns)), np.zeros(len(columns), int), np.zeros(len(columns), int)]
    for attempt in range(TRIES):
        x, z = ((some + 0.05 + 0.9 * chances(columns, rows, seed, 10 * attempt + 1 + i)) * pitch for i, some in enumerate((columns, rows)))
        part = parts(x, z)
        kind = np.minimum((common[part] < chances(columns, rows, seed, 3)[:, None]).sum(axis=1), len(kinds) - 1)
        strong = -np.log(-np.log(np.clip(chances(columns, rows, seed, 10 * attempt + 4), 1e-9, 1.0 - 1e-9)))
        for i, cause in enumerate((*causes.NAMES, *forest_parts.OF_LAND)):
            if much[:, i].any():
                strong = strong + much[kind, i] * there(cause, x, z)
        strong = np.where((each[part] > 0.0) & may_be(x, z), strong, -np.inf)
        better = strong > best
        best = np.where(better, strong, best)
        for old, new in zip(found, (x, z, part, kind)):
            old[better] = new[better]
    x, z, part, kind = found
    stays = np.isfinite(best) & (chances(columns, rows, seed, 5) < each[part] * pitch * pitch / 1e6)
    return [(float(x[i]), float(z[i]), kinds[kind[i]]) for i in np.flatnonzero(stays)]


class Shape:
    """The land of a small wood: round ([x], [z]), as large as a circle of [size] metres, [long] times as long as it is wide, and with a ragged edge."""

    def __init__(self, wood, x, z, size, chance):
        self.x, self.z, self.size, self.ragged = x, z, size, wood["ragged"]
        self.long = chance.uniform(*wood["long"])
        self.turn = chance.uniform(0.0, np.pi)
        self.seed = int(chance.integers(1 << 30))
        glade, away, way, wide = chance.random(4)
        self.glade = None
        if glade < wood["glade"] and size > 15.0:
            self.glade = (x + 0.35 * away * size * np.cos(2.0 * np.pi * way), z + 0.35 * away * size * np.sin(2.0 * np.pi * way), (0.26 + 0.16 * wide) * size)

    def reach(self):
        """How many metres from its middle it can end at most."""
        return self.size * np.sqrt(self.long) * (1.0 + 2.0 * self.ragged) + 4.0

    def on(self, x, z):
        """How much of the wood is at each place, 0 to 1."""
        dx, dz = x - self.x, z - self.z
        along, across = dx * np.cos(self.turn) + dz * np.sin(self.turn), dz * np.cos(self.turn) - dx * np.sin(self.turn)
        away = np.hypot(along / np.sqrt(self.long), across * np.sqrt(self.long)) / self.size
        edge = 1.0 + 2.6 * self.ragged * fractal(x, z, self.seed, "grove", 1.3 * self.size, 3)
        found = smoothstep((edge - away) / 0.12)
        if self.glade is not None:
            gx, gz, wide = self.glade
            found = found * smoothstep((np.hypot(x - gx, z - gz) / (wide * (1.0 + 0.9 * fractal(x, z, self.seed, "glade", 1.2 * wide, 2))) - 1.0) / 0.12)
        return found


def across(wind):
    """How a tree is turned that stands across a [wind], which comes from so many degrees, from north over east: it leans to where that goes."""
    return -np.radians(wind) % (2.0 * np.pi)


def way_of_fields(seed, x, z):
    """How the fields lie at that place, in radians: the same all over each piece of land of FIELDS metres."""
    # The middles of the pieces lie anywhere in their squares, so that their borders aren't those of squares.
    columns, rows = (some.ravel() for some in np.meshgrid(np.floor(x / FIELDS) + np.arange(-1, 2), np.floor(z / FIELDS) + np.arange(-1, 2)))
    mx, mz = (columns + chances(columns, rows, seed, 1)) * FIELDS, (rows + chances(columns, rows, seed, 2)) * FIELDS
    return float(np.pi * chances(columns, rows, seed, 3)[np.hypot(mx - x, mz - z).argmin()])


class Found:
    """Trees that are to stand somewhere, before the ground there has been looked at: each x, z, the number of its kind, its size, how near the crowns of others may come, against
    their width, and how much it goes before others."""

    COLUMNS = X, Z, KIND, SIZE, APART, FIRST = range(6)

    def __init__(self, kinds):
        self.kinds, self.names = kinds, list(kinds)
        self.rows = []

    def add(self, x, z, kind, apart, first, luck, larger=1.0):
        least, most = self.kinds[kind]["size"]
        self.rows.append((x, z, self.names.index(kind), (least + (most - least) * luck) * larger, apart, first))

    def all(self):
        return np.array(self.rows, np.float64).reshape(-1, 6)


def row(found, recipe, x, z, chance, first):
    """Adds the trees of a row by [recipe], whose places are in line at [x], [z], to [found]."""
    kind = pick(recipe["kinds"], chance.random())
    for i, luck in enumerate(chance.random((len(x), 6))):
        if luck[0] < recipe["gone"]:
            continue
        one, larger = kind, recipe["larger"]
        if luck[1] < recipe["renewed"] and recipe["young"]:
            one, larger = pick(recipe["young"], luck[2]), 1.0
        elif recipe["loose"]:
            # Beside water nobody planted them: they stand mixed.
            one = pick(recipe["kinds"], luck[2])
        found.add(x[i], z[i], one, 0.5 if not recipe["loose"] else 0.7, first + luck[3], luck[4], larger)


def along(found, recipe, line, side, chance, first):
    """Adds a row by [recipe] beside a [line], an array with x, z and how wide it is each metre or so: on its [side], 1 or -1."""
    length = np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(line[:, 0]), np.diff(line[:, 1])))])
    step = chance.uniform(*recipe["step"])
    at = np.arange(chance.uniform(0.0, step), length[-1], step)
    luck = chance.random((3, len(at)))
    out = OUT_OF_LINE + (1.0 - OUT_OF_LINE) * recipe["loose"]
    at = np.clip(at + out * step * (luck[0] - 0.5), 0.0, length[-1])
    x, z, wide = (np.interp(at, length, line[:, i]) for i in range(3))
    ahead, behind = (np.clip(at + much, 0.0, length[-1]) for much in (2.0, -2.0))
    way = np.column_stack([np.interp(ahead, length, line[:, i]) - np.interp(behind, length, line[:, i]) for i in range(2)])
    way /= np.maximum(np.hypot(*way.T), 1e-9)[:, None]
    least, most = recipe["off"]
    off = wide / 2 + (least + (most - least) * luck[1] if recipe["loose"] else least + (most - least) * chance.random() + 0.5 * OUT_OF_LINE * (luck[1] - 0.5))
    row(found, recipe, x - side * way[:, 1] * off, z + side * way[:, 0] * off, chance, first)


def orchard(found, recipe, x, z, wide, long, turn, chance, first):
    """Adds an orchard by [recipe], a rectangle round ([x], [z]), to [found]."""
    step = recipe["step"] * chance.uniform(0.94, 1.08)
    rows, columns = max(int(wide / step), 1), max(int(long / step), 1)
    kind = pick(recipe["kinds"], chance.random())
    for i in range(rows + 1):
        for j in range(columns + 1):
            luck = chance.random(6)
            u, v = (j - columns / 2 + OUT_OF_LINE * (luck[0] - 0.5)) * step, (i - rows / 2 + OUT_OF_LINE * (luck[1] - 0.5)) * step
            if luck[2] < recipe["gone"]:
                continue
            # Now and then one that was planted later, of another kind.
            one = pick(recipe["kinds"], luck[3]) if luck[4] < 0.14 else kind
            found.add(x + u * np.cos(turn) - v * np.sin(turn), z + u * np.sin(turn) + v * np.cos(turn), one, 0.4, first + luck[3], luck[5])


def group(found, recipe, x, z, chance, first):
    """Adds a loose group by [recipe] round ([x], [z]) to [found]."""
    least, most = recipe["count"]
    count = int(chance.integers(least, most + 1))
    main = pick(recipe["kinds"], chance.random())
    wide = found.kinds[main]["crown"] * recipe["larger"]
    stand = []
    # Outwards in a spiral, until there are enough: some places are too near another tree.
    for i, luck in enumerate(chance.random((4 * count, 6))):
        away = recipe["apart"] * wide * np.sqrt(i + 0.6 * luck[0]) * (0.75 + 0.6 * luck[1])
        turn = 2.39996 * i + 1.6 * luck[2]
        kind = main if luck[3] < recipe["alike"] else pick(recipe["kinds"], luck[4])
        px, pz, reach = x + away * np.cos(turn), z + away * np.sin(turn), recipe["apart"] * found.kinds[kind]["crown"] * recipe["larger"]
        if len(stand) < count and all(np.hypot(px - ox, pz - oz) > reach + other for ox, oz, other in stand):
            stand.append((px, pz, reach))
            found.add(px, pz, kind, 0.8 * recipe["apart"], first + 1.0 - 0.1 * len(stand), luck[5], recipe["larger"])

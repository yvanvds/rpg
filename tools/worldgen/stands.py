"""Where the trees of a forest stand (#408; docs/design/world-building.md, "The trees"), for build_trees.py. It needs scipy.

data/world/forests.json says which kinds a forest has, how many and where. They are placed layer by layer: first the old
trees, whose crowns are the roof, then what grows between and below them. For each layer:

- there is one candidate in each square of [pitch] metres, somewhere in it. How many of them become a tree depends on the
  ground that is painted there, on how steep it is, on the causes that decide on the ground too (causes.py) and on
  three more: "edge", how near the edge of the wood is; "light", how far it is out from under the crowns of the
  layers before; and "by_old", right beside one of their trees;
- its kind is the one that is strongest there. Trees of one family (oak, beech) have a noise of their own, so they
  stand together, with the odd one out;
- in a layer with "rows", what people planted stands in line, instead of anywhere in its square;
- where two stand too near each other, by the width of their crowns, only one stays, by a chance of their own.

In the parts of a forest (#424; forest_parts.py) the layers differ: a part says for each what is other than in the forest, and a layer
that it leaves out is not there. A tree goes by the part some metres from it, by chance, so that one goes over into the other.

In the glades (#423; glades.py) none stands, of any layer, but one that is meant to stand there, which comes before all others. Crowns may reach
over the edge. From some sides one sees a glade between the trunks from afar: in those ways in only the old trees stand, the first layer. In the rim
round it a kind of glade says what is other in the layers, as a part does, on top of what the part says.

A kind can have several shapes (#439): under "shapes" a forest says for a kind which others stand in its place there, and how common each is. That is settled last of all, after
the hollow and the rare trees, and moves nothing: with_shapes().

High up on its mountains a forest can stay low (#472): under "stunted" it says from where on, which kinds become which smaller ones there, and how small all of them get. That is
settled after everything else, and moves nothing either: stunt().

At the end some trees have ivy: they become another kind, which is the same tree with ivy up its trunk, and stay where they are. Then, when the dead wood lies,
some become hollow (#426; hollows.py), and at last the rare ones come (#410; rarities.py).

Everything is worked out from the place and the seed, for a whole forest at once: the same input gives the same trees,
also when only a part of them is kept.
"""

import copy
import json
import os

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

import borders
import causes
import forest_parts
import forsaken
import glades
import hollows
import magical
import rarities
from noise import _hash as hashed
from noise import fractal, smoothstep

HERE = os.path.dirname(os.path.abspath(__file__))
SETTINGS = os.path.join(HERE, "..", "..", "data", "world", "forests.json")
SPECIES = os.path.join(HERE, "..", "..", "data", "trees")
# What a tree can go by, beside the causes of the ground.
OF_TREES = ("edge", "light", "by_old")
KIND = {"crown": None, "free": None, "size": None, "likes": {}, "family": ""}
LAYER = {"id": None, "pitch": None, "share": None, "apart": None, "kinds": None, "stands": [60, 1.0], "thin": None, "groups": None, "kin": 0.0, "more": {}, "rows": None}
FOREST = {"palette": None, "seed": None, "layers": None, "only": None, "ivy": {}, "parts": {}, "glades": {}, "ground": {}, "fallen": {}, "hollow": {}, "rare": {}, "magical": {}, "named": [], "area": [], "heights": None, "grows_in": [], "shapes": {}, "edge": {}, "forsaken": {}, "stunted": {}}
STUNTED = {"heights": None, "becomes": None, "size": None}
IVY = {"on": None, "share": None, "groups": None, "more": {}}
PART = {"palette": "", "share": 0.0, "at": [], "likes": {}, "layers": {}, "ivy": {}, "plants": {}, "ground": {}, "bears": {}, "glades": {}, "fallen": {}, "hollow": {}, "sharp": False, "made": False, "grazed": False}
# What a part can say of a layer: times its "share" and its "apart"; its kinds; the share of the land that has groups, and how many stand outside
# them; the share where it is thin; and how much larger its trees are.
IN_PART = {"share": 1.0, "apart": 1.0, "kinds": {}, "groups": [], "thin": -1.0, "larger": 1.0}
IVY_IN_PART = {"share": 1.0, "groups": []}
BORDER = 11.0  # metres from a tree up to which the place lies whose part it goes by, where borders.py doesn't say it
BORDER_OF_PLANTS = 30.0  # and that from a bush or a flower in the open land: as BORDER in scenes/world/grass_tufts.glsl
EDGE_OVER = 13.0  # metres round a place within which one looks for the edge of the wood
EDGE = (0.93, 0.5)  # the share of it that is wood: where the edge begins, and where a place is wholly at the edge
OVER_GLADE = 0.5  # how much of the way from its trunk to the end of its crown can reach over the edge of a glade
RAGGED = 0.16  # how much noise moves the borders of thin places and groups, over so many metres each
HIGHER = 0.09  # how much higher or lower than it is wide a tree can be, against its kind
HEIGHT_RAGGED = (70.0, 170.0, 3)  # metres by which noise moves the heights between which a forest grows, how long that is, and its octaves
MOST_KINDS = 192  # as many as scenes/world/tree_far.gdshader has room for
OUT_OF_ROW = 0.22  # how much of a step what is planted in rows can stand out of them
BESIDE = (8, 32.0)  # so many of its neighbours a tree looks at, up to so many metres away, to have another shape than they have
UNLIKE = 6.0  # and how much one right beside it counts against its shape, where 1 makes a shape 2.7 times less common; one twice as far as the nearest a fourth of that
ROUND_TILE = 256.0  # metres round a tile in which trees grow with it, when only that is built (#483): what stands farther off moves none in it
ROUNDS = 24  # in so many it is settled which of the trees that are too near each other stay


class SettingsError(ValueError):
    pass


def read_settings(grounds, forests, path=SETTINGS, species=SPECIES):
    """The settings, with every key filled in; [grounds] can be painted, and [forests] are in the layout."""
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
    if set(settings) - {"_comment"} != {"grounds", "steep", "kinds", "forests"}:
        raise SettingsError("forests.json must have \"grounds\", \"steep\", \"kinds\" and \"forests\"")
    unknown = set(settings["grounds"]) - set(grounds)
    if unknown:
        raise SettingsError(f"forests.json: there is no ground {', '.join(sorted(unknown))}")
    if len(settings["kinds"]) > MOST_KINDS:
        raise SettingsError(f"forests.json: {len(settings['kinds'])} kinds are more than the {MOST_KINDS} that scenes/world/tree_far.gdshader can draw")
    known = {*causes.NAMES, *OF_TREES}

    def filled(what, found, keys):
        missing = {key for key, value in keys.items() if value is None and key not in ("only", "thin", "groups", "rows", "heights", *(("palette",) if found.get("layers") == [] else ()))} - set(found)
        if missing or set(found) - set(keys):
            raise SettingsError(f"forests.json: {what} needs {', '.join(sorted(missing)) or 'nothing more'}, and can't have {', '.join(sorted(set(found) - set(keys))) or 'nothing it has'}")
        return {**keys, **found}

    def check_causes(what, found):
        if set(found) - known:
            raise SettingsError(f"forests.json: {what} goes by an unknown {', '.join(sorted(set(found) - known))}")

    def check_ground(what, found):
        unknown = set(found) - forest_parts.GROUND | set(found.get("favours", {})) - set(grounds)
        if unknown:
            raise SettingsError(f"forests.json: {what} has an unknown {', '.join(sorted(unknown))}")

    for name, kind in settings["kinds"].items():
        settings["kinds"][name] = filled(f"the kind {name}", kind, KIND)
        check_causes(f"the kind {name}", kind.get("likes", {}))
        if not os.path.exists(os.path.join(species, f"{name}.json")):
            raise SettingsError(f"forests.json: there is no species {name} in data/trees")
    for name, forest in settings["forests"].items():
        if (name in forests) == bool(forest.get("area")):
            raise SettingsError(f"forests.json: there is no forest {name} in the layout, and it has no \"area\" of its own" if name not in forests else
                                f"forests.json: {name} is in the layout, so it can't have an \"area\"")
        forest = settings["forests"][name] = filled(f"the forest {name}", forest, FOREST)
        if forest["heights"] is not None and (len(forest["heights"]) != 4 or sorted(forest["heights"]) != forest["heights"]):
            raise SettingsError(f"forests.json: the heights of {name} have to be four, each higher than the one before")
        for i, layer in enumerate(forest["layers"]):
            layer = forest["layers"][i] = filled(f"a layer of {name}", layer, LAYER)
            check_causes(f"the layer {layer['id']} of {name}", layer["more"])
            unknown = set(layer["kinds"]) - set(settings["kinds"])
            if unknown:
                raise SettingsError(f"forests.json: {name} has an unknown kind {', '.join(sorted(unknown))}")
        if forest["ivy"]:
            ivy = forest["ivy"] = filled(f"the ivy of {name}", forest["ivy"], IVY)
            check_causes(f"the ivy of {name}", ivy["more"])
            if ivy["groups"] is None or set(ivy["more"]) & set(OF_TREES[1:]):
                raise SettingsError(f"forests.json: the ivy of {name} needs groups, and can't go by {' or '.join(OF_TREES[1:])}")
            unknown = {*ivy["on"], *ivy["on"].values()} - set(settings["kinds"])
            if unknown:
                raise SettingsError(f"forests.json: the ivy of {name} has an unknown kind {', '.join(sorted(unknown))}")
        unknown = {*forest["shapes"], *(shape for shapes in forest["shapes"].values() for shape in shapes)} - set(settings["kinds"])
        if unknown:
            raise SettingsError(f"forests.json: the shapes of {name} have an unknown kind {', '.join(sorted(unknown))}")
        if any(not shapes or min(shapes.values()) <= 0 for shapes in forest["shapes"].values()):
            raise SettingsError(f"forests.json: a kind among the shapes of {name} has none, or one that is not there at all")
        if forest["stunted"]:
            stunted = forest["stunted"] = filled(f"what is stunted in {name}", forest["stunted"], STUNTED)
            unknown = {*stunted["becomes"], *stunted["becomes"].values()} - set(settings["kinds"])
            if unknown:
                raise SettingsError(f"forests.json: what is stunted in {name} has an unknown kind {', '.join(sorted(unknown))}")
            if len(stunted["heights"] or []) != 2 or not stunted["heights"][0] < stunted["heights"][1] or not 0.0 < stunted["size"] <= 1.0:
                raise SettingsError(f"forests.json: what is stunted in {name} needs two heights, the second higher than the first, and a size of more than 0 and at most 1")
        check_ground(f"the ground of {name}", forest["ground"])
        layers = {layer["id"]: layer for layer in forest["layers"]}

        def check_layers(what, found):
            if set(found) - set(layers):
                raise SettingsError(f"forests.json: {what} has an unknown layer {', '.join(sorted(set(found) - set(layers)))}")
            for one, layer in found.items():
                layer = found[one] = filled(f"{one} in {what}", layer, IN_PART)
                unknown = set(layer["kinds"]) - set(settings["kinds"])
                if unknown:
                    raise SettingsError(f"forests.json: {one} in {what} has an unknown kind {', '.join(sorted(unknown))}")

        borders.check(name, forest, filled, grounds, check_layers, SettingsError)
        if forest["glades"]:
            forest["glades"] = filled(f"the glades of {name}", forest["glades"], glades.FOREST)
        for id, glade in forest["glades"].get("kinds", {}).items():
            what = f"the glade {id} of {name}"
            glade = forest["glades"]["kinds"][id] = filled(what, glade, glades.KIND)
            check_ground(what, glade["ground"])
            if set(glade["likes"]) - {*causes.NAMES, *forest_parts.OF_LAND}:
                raise SettingsError(f"forests.json: {what} goes by an unknown {', '.join(sorted(set(glade['likes']) - {*causes.NAMES, *forest_parts.OF_LAND}))}")
            if set(glade["middle"]) - set(settings["kinds"]):
                raise SettingsError(f"forests.json: {what} has an unknown kind {', '.join(sorted(set(glade['middle']) - set(settings['kinds'])))}")
            check_layers(what, glade["rim"])
        for id, part in forest["parts"].items():
            what = f"the part {id} of {name}"
            part = forest["parts"][id] = filled(what, part, PART)
            check_ground(what, part["ground"])
            check_ground(what, {"favours": part["bears"]})
            if set(part["likes"]) - {*causes.NAMES, *forest_parts.OF_LAND}:
                raise SettingsError(f"forests.json: {what} goes by an unknown {', '.join(sorted(set(part['likes']) - {*causes.NAMES, *forest_parts.OF_LAND}))}")
            if part["made"] and (part["share"] or part["at"]):
                raise SettingsError(f"forests.json: {what} is made for a settlement, so it can't have a share, or a place that it is at")
            if not part["share"] and not part["at"] and not part["made"]:
                raise SettingsError(f"forests.json: {what} needs a share, or a place that it is at")
            check_layers(what, part["layers"])
            if set(part["glades"]) - set(forest["glades"].get("kinds", {})):
                raise SettingsError(f"forests.json: {what} has an unknown glade {', '.join(sorted(set(part['glades']) - set(forest['glades'].get('kinds', {}))))}")
            if part["ivy"]:
                part["ivy"] = filled(f"the ivy in {what}", part["ivy"], IVY_IN_PART)
    hollows.check(settings, filled, species)
    rarities.check(settings, filled)
    magical.check(settings, filled)
    for name, forest in settings["forests"].items():
        forsaken.check(name, forest, settings["kinds"], filled)
    return settings


def by_height(height, limits, x, z, seed):
    """How much of a forest there is at each [height], 0 to 1: none below the first of the [limits], all of it from the second to the third, and none above the last, which
    is the tree line. Noise makes both borders ragged, so that single trees go farther."""
    ragged = height + HEIGHT_RAGGED[0] * fractal(x, z, seed, "heights", *HEIGHT_RAGGED[1:])
    return smoothstep((ragged - limits[0]) / max(limits[1] - limits[0], 1e-6)) * (1.0 - smoothstep((ragged - limits[2]) / max(limits[3] - limits[2], 1e-6)))


def stunt(trees, stunted, kinds, height, seed, named=()):
    """Has the [trees] stay low where they stand high up, at a [height] each: from the first of the heights in [stunted] on more and more of them are the smaller kind that theirs
    "becomes", and all get smaller, down to "size" times what they were from the second on. Those that are [named], by "x" and "z", stay as they are. Each stays where it is."""
    if not stunted or not len(trees):
        return
    much = by_height(height, [*stunted["heights"], 1e9, 2e9], trees.x, trees.z, seed)
    for one in named:
        much = np.where(np.hypot(trees.x - one["x"], trees.z - one["z"]) > 0.1, much, 0.0)
    names = list(kinds)
    becomes = np.arange(len(names))
    for name, other in stunted["becomes"].items():
        becomes[names.index(name)] = names.index(other)
    trees.kind = np.where(chances(np.rint(trees.x * 100.0), np.rint(trees.z * 100.0), seed, 80) < much, becomes[trees.kind], trees.kind)
    trees.size = trees.size * (1.0 - (1.0 - stunted["size"]) * much)


class Land:
    """What the land is like all over a forest, on a [grid] of its ground: [height], the share of it that can bear a tree
    by what is painted there ([bears]), and the [causes], by name. [part](x, z) is the number of its part in the forest's "parts", from 1 on,
    and 0 where there is none. Of [opened], the Glades, those of [forest] count: [glades] is the list of them, [outside_glade] how many metres each
    place lies outside the nearest, and [near_glade](x, z) the number of its kind in those of the forest, from 1 on, or 0; [ways_in] is how many ways into each
    there are and how far they go on, and [in_way](x, z) says which places are in one."""

    def __init__(self, grid, height, bears, there, steep, part=lambda x, z: np.zeros(len(x), int), opened=None, forest=None, ways_in=(0, 0.0)):
        self.part = part
        self._open(grid, opened, forest, ways_in)
        slope = np.degrees(np.arctan(np.hypot(*np.gradient(height.astype(np.float64), grid.pixel))))
        self.grid, self.height, self.slope = grid, height, slope
        self.bears = bears * (1.0 - smoothstep((slope - steep[0]) / (steep[1] - steep[0])))
        self._steep = steep
        near = ndimage.gaussian_filter(bears.astype(np.float64), EDGE_OVER / grid.pixel, mode="nearest")
        self.causes = {**there, "edge": causes.between(near, EDGE)}
        self.soft = None
        # When only a tile of the forest is wanted, the some_tiles.Tiles that has it (#483): what stands far from it isn't looked for.
        self.only = None

    def _open(self, grid, opened, forest, ways_in):
        self.glades, self._ways_in = [], None
        self.outside_glade, self._glade_kind = np.full(grid.shape, glades.FAR, np.float32), np.zeros(grid.shape, np.uint8)
        if opened is not None and any(name == forest for name, _ in opened.kinds):
            self.glades = [glade for glade in opened.list if glade["forest"] == forest]
            self.outside_glade, kind = opened.over(grid, forest)
            self._ways_in = opened.ways_in(grid, forest, *ways_in) if ways_in[0] else None
            self._glade_kind = np.where(kind > 0, kind - [name for name, _ in opened.kinds].index(forest), 0)

    def with_glades(self, opened, forest, ways_in):
        """The same land with other glades."""
        land = copy.copy(self)
        land._open(self.grid, opened, forest, ways_in)
        return land

    def with_borders(self, soft, bears, gone, counts, part):
        """The same land for a wood whose borders are gradual, by the borders.Soft [soft]: with the share of it that then [bears] trees, how much of the wood is [gone] at each place, which
        places count: elsewhere nothing grows; and the [part] that each place then has."""
        land = copy.copy(self)
        land.soft, land.part = soft, part
        near = ndimage.gaussian_filter(bears.astype(np.float64), EDGE_OVER / self.grid.pixel, mode="nearest")
        land.causes = {**self.causes, "edge": np.maximum(causes.between(near, EDGE), smoothstep(gone / borders.AT_EDGE))}
        land.bears = bears * (1.0 - smoothstep((self.slope - self._steep[0]) / (self._steep[1] - self._steep[0]))) * counts
        return land

    def at(self, layer, x, z):
        return ndimage.map_coordinates(layer, [*self.grid.rows_columns(x, z)], output=np.float64, order=1, mode="nearest")

    def _nearest(self, x, z):
        return tuple(np.clip(np.rint((v - start) / self.grid.pixel).astype(int), 0, self.grid.count - 1) for v, start in ((z, self.grid.z0), (x, self.grid.x0)))

    def near_glade(self, x, z):
        return self._glade_kind[self._nearest(x, z)]

    def in_way(self, x, z):
        return self._ways_in[self._nearest(x, z)] if self._ways_in is not None else np.zeros(len(x), bool)


class Trees:
    """Trees that stand: x and z, the number of the kind of each, how large it is against its kind, and how it is turned (radians), where that is not up to chance: else no number."""

    def __init__(self, x, z, kind, size, turn=None):
        self.x, self.z, self.kind, self.size = x, z, kind, size
        self.turn = np.full(len(x), np.nan) if turn is None else turn

    def __len__(self):
        return len(self.x)

    def places(self):
        return np.column_stack([self.x, self.z])

    def only(self, which):
        return Trees(*(values[which] for values in self._all()))

    def and_also(self, others):
        return Trees(*(np.concatenate(both) for both in zip(self._all(), others._all())))

    def _all(self):
        return self.x, self.z, self.kind, self.size, self.turn


def chances(columns, rows, seed, which):
    """For each square a chance from 0 to 1, another for each [which]."""
    return hashed(columns.astype(np.int64).astype(np.uint32), rows.astype(np.int64).astype(np.uint32), seed_of(seed, which)) / 4294967296.0


def seed_of(seed, which):
    """What the chances of that [seed] and that [which] are hashed with."""
    return np.uint32((seed * 7919 + which * 104729) & 0xFFFFFFFF)


def _part_near(land, x, z, seed):
    """The number of the part that a tree goes by: that of a place near it."""
    if land.soft is not None:
        return land.part(*land.soft.aside(x, z, seed))
    columns, rows = np.rint(x * 100.0), np.rint(z * 100.0)
    away, turn = BORDER * np.sqrt(chances(columns, rows, seed, 60)), 2.0 * np.pi * chances(columns, rows, seed, 61)
    return land.part(x + away * np.cos(turn), z + away * np.sin(turn))


def _in_parts(layer, parts, kinds_of_glades):
    """What [layer] is where there is no part, and in each of the [parts], as IN_PART has it; a share of 0 where it is not there. After those comes the same
    again for the rim of each of the [kinds_of_glades], with what that says; but a part that is made for a settlement has no such rim."""
    whole = {**IN_PART, "kinds": layer["kinds"], "groups": (layer["groups"] or [0, 1.0, 1.0])[1:], "thin": (layer["thin"] or [0, 0.0])[1]}
    found = [whole]
    for part in parts.values():
        here = part["layers"].get(layer["id"], {"share": 0.0})
        found.append({**whole, **{key: value for key, value in here.items() if value != IN_PART[key]}})
    inside = list(found)
    for glade in kinds_of_glades:
        rim = glade["rim"].get(layer["id"], {})
        said = {key: value for key, value in rim.items() if value != IN_PART[key]}
        found += [one if made else {**one, **({"share": 1.0} if rim and not one["share"] else {}), **said} for one, made in zip(inside, [False, *(part["made"] for part in parts.values())])]
    return found


def _in_the_middle(forest, kinds, land, may_stand):
    """The Trees that are meant to stand in the glades."""
    names, found = list(kinds), []
    for glade in land.glades:
        how = forest["glades"]["kinds"][glade["kind"]]
        if not how["middle"]:
            continue
        chance = np.random.default_rng(glade["seed"] + 1)
        kind = chance.choice(list(how["middle"]), p=np.array(list(how["middle"].values())) / sum(how["middle"].values()))
        size = kinds[kind]["size"][1] * how["larger"]
        # Not right in the middle; and where it can't stand there, a bit away.
        away, turn = glade["size"] * np.linspace(0.12, 0.45, 12), 2.0 * np.pi * chance.random(12)
        x, z = glade["x"] + away * np.cos(turn), glade["z"] + away * np.sin(turn)
        good = np.flatnonzero(may_stand(x, z, np.full(12, kinds[kind]["free"] * size)))
        if len(good):
            found.append((x[good[0]], z[good[0]], names.index(kind), size))
    x, z, kind, size = np.array(found, np.float64).reshape(-1, 4).T
    return Trees(x, z, kind.astype(np.int64), size)


def grow(forest, kinds, land, may_stand):
    """The Trees of a [forest] of the settings, on that [land]. [kinds] are those of the settings, and
    [may_stand](x, z, free) says where a tree can that needs so many metres free round its middle."""
    names = list(kinds)
    crown, free = (np.array([kinds[name][key] for name in names], np.float64) for key in ("crown", "free"))
    families = [kinds[name].get("family") or name.split("_")[0] for name in names]
    standing = _in_the_middle(forest, kinds, land, may_stand)
    kinds_of_glades = list(forest["glades"]["kinds"].values()) if land.glades else []
    # The edge of a wood that thins out is like the rim of a glade.
    rims = kinds_of_glades + ([forest["edge"]] if land.soft is not None and forest["edge"] else [])
    for number, layer in enumerate(forest["layers"]):
        seed = forest["seed"] + 101 * number
        pitch, size = layer["pitch"], (land.grid.count - 1) * land.grid.pixel
        if layer["rows"]:
            columns, rows, x, z = _in_rows(layer, land.grid, seed)
        else:
            columns, rows = (np.arange(np.ceil(start / pitch), np.floor((start + size) / pitch) - 1) for start in (land.grid.x0, land.grid.z0))
            columns, rows = (values.ravel() for values in np.meshgrid(columns, rows))
            x, z = (columns + chances(columns, rows, seed, 1)) * pitch, (rows + chances(columns, rows, seed, 2)) * pitch
        bears = land.at(land.bears, x, z)
        here = bears > 0.0
        if land.only is not None:
            here &= land.only.have(x, z, ROUND_TILE)
        columns, rows, x, z, bears = (values[here] for values in (columns, rows, x, z, bears))
        if not len(x):
            continue

        def noise(channel, metres, octaves=2):
            return fractal(x, z, seed, channel, metres, octaves)

        in_parts, part = _in_parts(layer, forest["parts"], rims), _part_near(land, x, z, seed)
        outside = land.at(land.outside_glade, x, z)
        if number > 0:
            bears = bears * ~land.in_way(x, z)
        if kinds_of_glades:
            near = land.near_glade(x, z)
            by_rim = outside < np.array([0.0] + [glade["around"] or forest["glades"]["rim"] for glade in kinds_of_glades])[near] * (0.5 + chances(columns, rows, seed, 7))
            part = part + np.where(by_rim, near, 0) * (len(forest["parts"]) + 1)
        gone = land.soft.gone(x, z) if land.soft is not None else np.zeros(len(x))
        if len(rims) > len(kinds_of_glades):
            by_edge = gone > borders.RIM[0] + (borders.RIM[1] - borders.RIM[0]) * chances(columns, rows, seed, 9)
            part = np.where(by_edge & (part <= len(forest["parts"])), part + len(rims) * (len(forest["parts"]) + 1), part)

        def by_part(key, which=None):
            return np.array([one[key] if which is None else one[key][which] for one in in_parts], np.float64)[part]

        there = {name: land.at(values, x, z) for name, values in land.causes.items()}
        family = np.full(len(x), -1)
        there["light"], there["by_old"] = np.ones(len(x)), np.zeros(len(x))
        if len(standing):
            old_crown = crown[standing.kind] * standing.size
            away, nearest = cKDTree(standing.places()).query(np.column_stack([x, z]), k=min(4, len(standing)))
            away, nearest = (values.reshape(len(x), -1) for values in (away, nearest))
            under = (away / old_crown[nearest]).min(axis=1)
            there["light"] = smoothstep((under - 0.55) / 0.7)
            there["by_old"] = smoothstep((under - 0.5) / 0.3) * (1.0 - smoothstep((under - 1.2) / 0.5))
            closest = standing.kind[nearest[:, 0]]
            family = np.where(under < 1.8, np.array([families.index(name) for name in families])[closest], -1)

        share = by_part("share") * layer["share"] * bears * np.exp(sum(much * there[name] for name, much in layer["more"].items()))
        ragged = RAGGED * noise("ragged", 9.0)
        if layer["thin"]:
            share = share * smoothstep((noise("glades", layer["thin"][0]) + ragged - below(by_part("thin"))) / 0.1)
        if layer["groups"]:
            share = share * np.maximum(smoothstep((noise("groups", layer["groups"][0]) + ragged + below(by_part("groups", 0))) / 0.12), by_part("groups", 1))

        # How common each kind is in each part.
        mine = sorted({names.index(name) for one in in_parts for name in one["kinds"]})
        common = np.array([[one["kinds"].get(names[kind], 0.0) for one in in_parts] for kind in mine])
        with np.errstate(divide="ignore"):
            common = np.log(common)
        strength = np.empty((len(mine), len(x)))
        metres, strong = layer["stands"]
        of_family = {}
        for i, kind in enumerate(mine):
            name = families[kind]
            if name not in of_family:
                of_family[name] = 3.0 * strong * noise(f"stands_{name}", metres) + layer["kin"] * (family == families.index(name))
            by_chance = -np.log(-np.log(np.clip(chances(columns, rows, seed, 10 + kind), 1e-9, 1.0 - 1e-9)))
            likes = sum(much * there[cause] for cause, much in kinds[names[kind]]["likes"].items())
            strength[i] = common[i, part] + of_family[name] + likes + by_chance
        kind = np.array(mine)[strength.argmax(axis=0)]
        least, most = (np.array([kinds[name]["size"][end] for name in names])[kind] for end in (0, 1))
        smaller = 1.0 - forest["edge"]["smaller"] * gone if forest["edge"] else 1.0
        found = Trees(x, z, kind, (least + (most - least) * chances(columns, rows, seed, 3)) * by_part("larger") * smaller)

        stays = np.flatnonzero((chances(columns, rows, seed, 4) < share) & np.isfinite(strength.max(axis=0))
                               & (outside > (1.0 - OVER_GLADE) * crown[kind] * found.size))
        stays = stays[may_stand(x[stays], z[stays], free[kind[stays]] * found.size[stays])]
        first, apart, found = chances(columns, rows, seed, 5)[stays], layer["apart"] * by_part("apart")[stays], found.only(stays)
        if len(standing) and len(found):
            # Room between their trunks to walk through.
            clear = _nearest_room(standing, found, free)
            first, apart, found = first[clear], apart[clear], found.only(clear)
        found = found.only(_apart(found, apart * crown[found.kind] * found.size, free[found.kind] * found.size, first))
        if land.soft is not None:
            found = found.only(land.soft.stays(found.x, found.z, layer["id"]))
            for felling in land.soft.fellings:
                found = found.only(felling.stays(found, layer["id"]))
        standing = standing.and_also(found)
    if forest.get("ivy") and len(standing):
        _with_ivy(standing, forest["ivy"], forest["parts"], names, land, forest["seed"])
    return standing


def _in_rows(layer, grid, seed):
    """Of a [layer] that people planted: the column and the row of each candidate, and where it stands. Its "rows" lie so many degrees from the west-east line, and so many metres
    apart; along them there is one each "pitch" metres, and none is farther out of line than people leave them."""
    turn, apart = np.radians(layer["rows"][0]), layer["rows"][1]
    size = (grid.count - 1) * grid.pixel
    middle_x, middle_z = grid.x0 + size / 2, grid.z0 + size / 2
    along, across = middle_x * np.cos(turn) + middle_z * np.sin(turn), middle_z * np.cos(turn) - middle_x * np.sin(turn)
    reach = size * np.sqrt(0.5)
    columns, rows = (np.arange(np.floor((at - reach) / step), np.ceil((at + reach) / step)) for at, step in ((along, layer["pitch"]), (across, apart)))
    columns, rows = (values.ravel() for values in np.meshgrid(columns, rows))
    u, v = ((columns + OUT_OF_ROW * (chances(columns, rows, seed, 1) - 0.5)) * layer["pitch"], (rows + OUT_OF_ROW * (chances(columns, rows, seed, 2) - 0.5)) * apart)
    x, z = u * np.cos(turn) - v * np.sin(turn), u * np.sin(turn) + v * np.cos(turn)
    inside = (np.abs(x - middle_x) < size / 2) & (np.abs(z - middle_z) < size / 2)
    return tuple(values[inside] for values in (columns, rows, x, z))


def _with_ivy(trees, ivy, parts, names, land, seed):
    """Has some of [trees] become the kind with ivy, by where they stand."""
    part = _part_near(land, trees.x, trees.z, seed)
    has = [(1.0, ivy["groups"][1:])] + [(one["ivy"]["share"], one["ivy"]["groups"] or ivy["groups"][1:]) if one["ivy"] else (0.0, [1.0, 1.0]) for one in parts.values()]
    share, covers, strays = (np.array(values, np.float64)[part] for values in ([one for one, _ in has], [some[0] for _, some in has], [some[1] for _, some in has]))
    share = share * ivy["share"] * np.maximum(smoothstep((fractal(trees.x, trees.z, seed, "ivy", ivy["groups"][0], 2) + below(covers)) / 0.12), strays)
    share = share * np.exp(sum(much * land.at(land.causes[name], trees.x, trees.z) for name, much in ivy["more"].items()))
    has = chances(np.rint(trees.x * 100.0), np.rint(trees.z * 100.0), seed, 50) < share
    becomes = np.arange(len(names))
    for name, other in ivy["on"].items():
        becomes[names.index(name)] = names.index(other)
    trees.kind = np.where(has, becomes[trees.kind], trees.kind)


def with_shapes(trees, shapes, kinds, seed, named=(), species=SPECIES, settled=None):
    """Gives each of the [trees] of a kind in [shapes] one of the shapes that has there, by how common each is and by its place, and as far as that goes another one than its
    neighbours have. A tree with ivy has the shape of the one that it is like. Those that are [named], by "x" and "z", stay as they are, and those that are [settled] already. It sets nothing but their kind."""
    names = list(kinds)
    if not shapes or not len(trees):
        return
    looks = {}
    for name in names:
        with open(os.path.join(species, f"{name}.json"), encoding="utf-8") as f:
            looks[name] = json.load(f).get("like", name)
    look_of = [looks[name] for name in names]
    can = {names.index(name): [(names.index(shape), looks[shape], float(np.log(much))) for shape, much in some.items()] for name, some in shapes.items()}
    columns, rows = np.rint(trees.x * 100.0), np.rint(trees.z * 100.0)
    changes = np.isin(trees.kind, list(can)) & (True if settled is None else ~settled)
    for one in named:
        changes &= np.hypot(trees.x - one["x"], trees.z - one["z"]) > 0.1
    # Who can look alike: these, and what stands there with one of their shapes.
    alike = {look for some in can.values() for _, look, _ in some}
    some = np.flatnonzero(changes | np.isin(trees.kind, [i for i, look in enumerate(look_of) if look in alike]))
    mine = np.flatnonzero(changes)
    if not len(mine):
        return
    standing = cKDTree(trees.places()[some])
    away, near = (values.reshape(len(mine), -1) for values in standing.query(trees.places()[mine], k=min(BESIDE[0] + 1, len(some)), distance_upper_bound=BESIDE[1]))
    most = max(len(some) for some in can.values())
    luck = np.column_stack([chances(columns[mine], rows[mine], seed, 70 + i) for i in range(most)])
    luck = (-np.log(-np.log(np.clip(luck, 1e-9, 1.0 - 1e-9)))).tolist()
    has = [None if change else look_of[kind] for change, kind in zip(changes[some], trees.kind[some])]
    others = np.where(away < 0.01, np.inf, away)  # Without the tree itself.
    against = (UNLIKE * np.clip(1.0 - away / BESIDE[1], 0.0, 1.0) * (np.minimum(others.min(axis=1, keepdims=True), BESIDE[1]) / np.maximum(away, 0.01)) ** 2).tolist()
    where, near = np.searchsorted(some, mine).tolist(), near.tolist()
    kind = trees.kind.copy()
    for i in np.argsort(chances(columns[mine], rows[mine], seed, 69), kind="stable").tolist():
        beside = {}
        for other, much in zip(near[i], against[i]):
            if other < len(some) and has[other] is not None:
                beside[has[other]] = beside.get(has[other], 0.0) + much
        found, look, _ = max(((one, look, common + chance - beside.get(look, 0.0)) for (one, look, common), chance in zip(can[int(trees.kind[mine[i]])], luck[i])), key=lambda one: one[2])
        kind[mine[i]], has[where[i]] = found, look
    trees.kind = kind


def below(share):
    """What a fractal noise of two octaves is below on this [share] of the land: it is as good as normal, and 0.24 wide."""
    from scipy.special import ndtri
    return 0.24 * ndtri(np.clip(share, 1e-6, 1.0 - 1e-6))


def _nearest_room(standing, found, free):
    """Which of [found] have room beside all that is [standing]."""
    tree = cKDTree(standing.places())
    room = free[standing.kind] * standing.size
    clear = np.ones(len(found), bool)
    away, nearest = tree.query(found.places(), k=min(6, len(standing)))
    away, nearest = (values.reshape(len(found), -1) for values in (away, nearest))
    clear &= (away >= room[nearest] + (free[found.kind] * found.size)[:, None]).all(axis=1)
    return clear


def _apart(trees, crown, free, first):
    """Which of [trees] stay so that none is nearer to another than their crowns, or their free ground, allow; the one whose
    [first] is highest stays."""
    count = len(trees)
    if not count:
        return np.zeros(0, bool)
    pairs = cKDTree(trees.places()).query_pairs(2.0 * float(np.maximum(crown, free).max()), output_type="ndarray")
    one, other = pairs[:, 0], pairs[:, 1]
    away = np.hypot(trees.x[one] - trees.x[other], trees.z[one] - trees.z[other])
    near = away < np.maximum(crown[one] + crown[other], free[one] + free[other])
    one, other = one[near], other[near]
    swap = first[one] < first[other]
    better, worse = np.where(swap, other, one), np.where(swap, one, other)
    stays, open_still = np.zeros(count, bool), np.ones(count, bool)
    for _ in range(ROUNDS):
        waits = np.zeros(count, bool)
        waits[worse[open_still[better] & open_still[worse]]] = True
        now = open_still & ~waits
        stays |= now
        open_still &= ~now
        gone = worse[now[better]]
        open_still[gone] = False
        if not open_still.any():
            break
    return stays


class Lines:
    """The rivers, brooks or roads: how far a place is from the edge of the nearest."""

    def __init__(self, lines):
        """[lines], each an array with x, z and how wide it is."""
        parts = [(line[:-1, :3], line[1:, :3]) for line in lines if len(line) > 1]
        self.sizes = []
        if not parts:
            return
        start, end = (np.concatenate(some) for some in zip(*parts))
        reaches = np.hypot(*(end - start)[:, :2].T) / 2 + np.maximum(start[:, 2], end[:, 2]) / 2
        # Those of about one size together, or a wide river would have every place look through all the brooks a long way round.
        size = np.ceil(np.log2(np.maximum(reaches, 2.0))).astype(int)
        for one in np.unique(size):
            some = size == one
            self.sizes.append((cKDTree((start[some, :2] + end[some, :2]) / 2), float(reaches[some].max()), start[some], end[some]))

    def beside(self, x, z, reach):
        """Metres from the edge, below 0 on it; infinity when it is farther than [reach]."""
        found = np.full(len(x), np.inf)
        places = np.column_stack([x, z])
        for tree, longest, start, end in self.sizes:
            near = tree.sparse_distance_matrix(cKDTree(places), reach + longest, output_type="ndarray") if len(places) else []
            if not len(near):
                continue
            a, b, which = start[near["i"]], end[near["i"]], near["j"]
            way = b[:, :2] - a[:, :2]
            off = places[which] - a[:, :2]
            along = np.clip((off * way).sum(axis=1) / np.maximum((way * way).sum(axis=1), 1e-9), 0.0, 1.0)
            away = np.hypot(*(off - along[:, None] * way).T) - (a[:, 2] + along * (b[:, 2] - a[:, 2])) / 2
            np.minimum.at(found, which, away)
        return np.where(found <= reach, found, np.inf)

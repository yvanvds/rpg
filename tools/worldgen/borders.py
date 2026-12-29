"""How a wood goes over into what lies round it, and one part of it into the next (#440; docs/design/world-building.md, "The borders"), for build_trees.py and paint.py.
It needs scipy.

A Thinning says how much of a wood is gone at each place, from 0 where it stands as it is to 1 where nothing of it is left. It gives way toward() a shape, over as many metres as one
asks for: toward the open land at the edge of a forest (edge_of()), and as well toward anything else that has a shape. Old trees go first, then the young ones, and the bushes
last, each by a noise of its own that leaves them in groups, so that nothing ends at the same line. Past where nothing closed is left stand groups and single trees yet.

The parts of a forest mix over up to REACH metres to both sides of a border: a tree goes by the part of a place that far away, by chance and by a noise (aside()). How far it is
differs from place to place, and what people made, as a felled ground, has a sharp border.

A forest grows first as if its borders were sharp (stands.py), with all that is settled for the whole of it at once: which trees are hollow or rare, and where the dead wood lies. Then it grows once
more with these borders, and near() them it is that second wood that counts (regrown.py). So nothing moves away from a border, and the hollow and the rare trees stay everywhere, with what stands
right round them.
"""

import json
import os
import zlib

import numpy as np
from scipy import ndimage
from scipy.special import ndtr, ndtri

import causes
import grids
from noise import _hash as hashed
from noise import fractal, smoothstep

REACH = 60.0  # metres to both sides of a border between two parts over which they mix, where that is widest
NARROW = 11.0  # and where it is sharp: a tree still goes by a place so far away
UNEVEN = (290.0, 0.55, 1.0)  # how that changes along the border: metres from a wide place to the next, and between which shares of REACH
TONGUES = (46.0, 3)  # the noise that makes tongues of the one part in the other: metres long, and octaves
FARTHEST = 1.2  # times the reach that a place can lie away by whose part something goes, at most
ROUGH = (13.0, 3)  # and the one that makes the borders on the ground ragged besides
BY_CHANCE = 0.5  # how much of the reach is up to the chance of each tree, and not to that noise

EDGE = {"inside": 75.0, "outside": 60.0, "strays": 150.0, "grounds": {"leaf_wood": 1.0, "fir_wood": 1.0, "grassland": 1.0, "plains": 0.8, "heath": 0.8, "earth": 0.8, "marsh": 0.5},
        "lasts": {}, "smaller": 0.25, "rim": {}}
RIM = (0.06, 0.4)  # from how much of the wood is gone on, here and there, and from where on everywhere, the layers are as "rim" says
AT_EDGE = 0.35  # and from where on what likes the edge of the wood finds it there
LASTS = (0.0, 0.95)  # from where on, of what is gone, trees of a layer go, and where the last is gone, unless "lasts" says so
WIDTHS = (430.0, 0.6, 1.35)  # how wide the edge is, against what the forest says: metres along it from a wide place to the next, the least and the most
BAYS = ((230.0, 2, 165.0), (62.0, 2, 60.0))  # the noises that make bays and tongues in it: metres long, octaves, and how strong
CLOSED = (10.0, 0.3)  # metres round a place, and how much of that has to bear trees, for it to be in the wood
GAP, HOLE, ISLAND = 24.0, 5.0e4, 1.0e4  # what is narrower than twice so many metres, as a river, or a hole of fewer square metres, is no edge; and a smaller wood by itself is none
AS_IT_WAS = (0.08, 0.3)  # how open the land beside it is, up to where the wood stays as it is there, and from where on it thins out: by a cliff, on scree, by a lake or the sea it doesn't
BESIDE = 26.0  # metres along which the width of an edge changes
OF_OTHERS = 40.0  # metres before the land of another forest over which it thins out at least
CLUMP = (27.0, 0.8)  # what is left stands in groups: metres from one to the next, and how much that counts against chance
GROUPS = (58.0, 0.22)  # past the end of the wood there are still groups: metres from one to the next, and on how much of the land
STRAYS = (0.65, 0.05)  # how much is left of the wood in those, and between them, where they begin
IN_GROUPS = 0.5  # how much the ground in such a group is that of the wood
GROUND, FILE = ("thinned", "wooded"), "edges.json"  # what of it the ground goes by, and the file in world_build/parts/ that says where
OPEN = 255  # ForestParts.OPEN: what the game's map has where the land is open at the edge of a forest
GONE = 0.01  # so much of it gone is as good as none


class Thinning:
    """How much of a wood is [gone] at each place of a [grid], from 0 to 1."""

    def __init__(self, grid, seed):
        self.grid, self.seed = grid, seed
        self.gone, self.strays = np.zeros(grid.shape, np.float32), np.ones(grid.shape, np.float32)

    def toward(self, outside, begins, ends, last=None):
        """Has the wood give way toward a shape: [outside] is how many metres each place lies outside that. At [begins] metres it starts to, and at [ends], which is nearer or in it, nothing is left
        but a few groups and single trees, which go on up to the [last] metre; none if that is not given. All four can be another at each place."""
        self.gone = np.maximum(self.gone, smoothstep((begins - outside) / np.maximum(begins - ends, 1e-3))).astype(np.float32)
        still = smoothstep((outside - last) / np.maximum(ends - last, 1e-3)) if last is not None else outside > ends
        self.strays = np.minimum(self.strays, still).astype(np.float32)

    def at(self, x, z):
        return value_at(self.grid, self.gone, x, z)

    def strays_at(self, x, z):
        """How much is left of the wood past its end, in groups and between them, 0 to 1."""
        noise = fractal(x, z, self.seed, "groups_outside", GROUPS[0], 2) / 0.24
        in_group = smoothstep((noise + ndtri(GROUPS[1])) / 0.3 + 0.5)
        return value_at(self.grid, self.strays, x, z) * (STRAYS[1] + (STRAYS[0] - STRAYS[1]) * in_group)

    def stays(self, x, z, channel, lasts=LASTS, clump=CLUMP):
        """Which of what stands at those places is left; what has another [channel] is left elsewhere."""
        lost = np.clip((self.at(x, z) - lasts[0]) / max(lasts[1] - lasts[0], 1e-3), 0.0, 1.0)
        chance = ndtri(np.clip(_chances(x, z, self.seed, 80 + zlib.crc32(channel.encode()) % 9973), 1e-6, 1.0 - 1e-6))
        # A fractal noise of two octaves is as good as normal, and 0.24 wide.
        grouped = fractal(x, z, self.seed, f"left_{channel}", clump[0], 2) / 0.24
        # Those past the end of the wood are up to a chance of their own.
        strays = _chances(x, z, self.seed, 81 + zlib.crc32(channel.encode()) % 9973) < self.strays_at(x, z)
        return (ndtr(clump[1] * grouped + np.sqrt(1.0 - clump[1] ** 2) * chance) > lost) | strays


def value_at(grid, values, x, z, order=1):
    return ndimage.map_coordinates(values, [(z - grid.z0) / grid.pixel, (x - grid.x0) / grid.pixel], output=np.float64, order=order, mode="nearest")


def _chances(x, z, seed, which):
    """A chance from 0 to 1 for each place, to the centimetre, as stands.chances() has it; another for each [which]."""
    columns, rows = (np.rint(v * 100.0).astype(np.int64).astype(np.uint32) for v in (x, z))
    return hashed(columns, rows, (seed * 7919 + which * 104729) & 0xFFFFFFFF) / 4294967296.0


def edge_of(how, bears, opens, mine, grid, seed):
    """(The Thinning of a forest toward the open land; where outside its old edge there is some of it now, 0 to 1), by the "edge" [how] of its settings. On [grid] are given: how much each
    place [bears] trees by what is painted there, how much of it is open land that could, and which places are the forest's own ([mine])."""
    pixel = grid.pixel
    wood = ndimage.gaussian_filter(bears.astype(np.float32), CLOSED[0] / pixel) > CLOSED[1]
    wood = _without_small(_closed(wood, round(GAP / pixel)), ISLAND / pixel ** 2)
    wood = ~_without_small(~wood, HOLE / pixel ** 2)
    thinning = Thinning(grid, seed)
    if not wood.any():
        return thinning, np.zeros(grid.shape, np.float32)
    x, z = grid.places()
    if wood.all():
        inside = np.full(grid.shape, 1e4)
        wide = np.ones(grid.shape)
    else:
        far, to_open = ndimage.distance_transform_edt(wood, return_indices=True)
        out, to_wood = ndimage.distance_transform_edt(~wood, return_indices=True)
        inside = (np.where(wood, far, -out) - np.where(wood, 0.5, -0.5)) * pixel
        # How open the land is right beside the edge; of a place in the wood that at the nearest of it.
        beside = ndimage.gaussian_filter(np.where(wood, 0.0, opens).astype(np.float32), 12.0 / pixel) / np.maximum(ndimage.gaussian_filter((~wood).astype(np.float32), 12.0 / pixel), 1e-3)
        beside = np.where(wood, beside[tuple(to_open)], beside[tuple(_past(to_wood, wood))])
        wide = ndimage.gaussian_filter(np.clip(1.25 * beside, 0.0, 1.0).astype(np.float32), BESIDE / pixel)
        even = 0.5 + 1.4 * fractal(x, z, seed, "edge_wide", WIDTHS[0], 2)
        wide = wide * (WIDTHS[1] + (WIDTHS[2] - WIDTHS[1]) * np.clip(even, 0.0, 1.0))
    bays = sum(strong * fractal(x, z, seed, f"edge_{i}", long, octaves) for i, (long, octaves, strong) in enumerate(BAYS))
    thinning.toward(inside + bays * wide, how["inside"] * wide, -how["outside"] * wide, -how["strays"] * wide)
    is_open = causes.between(wide, AS_IT_WAS).astype(np.float32)
    outside = is_open * (thinning.strays > 0.0) * smoothstep((8.0 - inside) / 16.0)
    thinning.gone *= is_open
    if not mine.all():
        thinning.toward(ndimage.distance_transform_edt(mine) * pixel, OF_OTHERS, pixel)
    return thinning, outside.astype(np.float32)


def _past(nearest, wood):
    """Of places outside the [wood], whose [nearest] in it is given: the place at its edge outside it."""
    rows, columns = nearest
    here = np.indices(wood.shape)
    way = [here[0] - rows, here[1] - columns]
    size = np.maximum(np.hypot(*way), 1e-6)
    return [np.clip(np.rint(start + 2.0 * step / size).astype(int), 0, wood.shape[0] - 1) for start, step in zip((rows, columns), way)]


def _closed(mask, steps):
    """[mask] with what is narrower than twice so many [steps] filled in."""
    grown = np.pad(mask, steps + 1)
    if not mask.any():
        return mask
    grown = ndimage.distance_transform_edt(~grown) <= steps
    return mask | (ndimage.distance_transform_edt(grown) > steps)[steps + 1:-steps - 1, steps + 1:-steps - 1]


def _without_small(mask, count):
    """[mask] without its pieces of fewer places than [count]."""
    pieces, _ = ndimage.label(mask)
    size = np.bincount(pieces.ravel())
    size[0] = 0
    return (size >= count)[pieces]


def _between(numbers, which=None):
    """The places at both sides of a border between two of the [numbers]; of a border only of [which] of the places, if that is given."""
    found = np.zeros(numbers.shape, bool)
    for one, other in ((np.s_[:-1, :], np.s_[1:, :]), (np.s_[:, :-1], np.s_[:, 1:])):
        step = numbers[one] != numbers[other]
        if which is not None:
            step &= which[one] | which[other]
        found[one] |= step
        found[other] |= step
    return found


def reach_of(numbers, sharp, grid, seed):
    """How many metres to both sides the parts mix at each place, by the [numbers] of the parts, of which those in [sharp] have a sharp border."""
    x, z = grid.places()
    _, least, most = UNEVEN
    even = np.clip(0.5 + 1.4 * fractal(x, z, seed, "border_wide", UNEVEN[0], 2), 0.0, 1.0)
    reach = REACH * (least + (most - least) * even)
    made = _between(numbers, np.isin(numbers, list(sharp))) if sharp else np.zeros(numbers.shape, bool)
    if made.any():
        # Near the border of such a part none reaches over it.
        away = ndimage.distance_transform_edt(~made) * grid.pixel
        reach = np.minimum(reach, np.maximum(NARROW, (away - grid.pixel) / FARTHEST))
    return reach.astype(np.float32)


def tongues(x, z, seed):
    """Which way, and how far of the reach, a noise moves the place by which each place goes: the same for all that grows and for the ground."""
    return tuple(np.clip(fractal(x, z, seed, f"border_{way}", *TONGUES) / 0.42, -1.0, 1.0) for way in ("east", "south"))


def aside(x, z, reach, seed, channel):
    """The places by whose part what stands at [x] and [z] goes: up to [reach] metres away."""
    away, turn = np.sqrt(_chances(x, z, channel, 60)), 2.0 * np.pi * _chances(x, z, channel, 61)
    east, south = tongues(x, z, seed)
    much = BY_CHANCE + (1.0 - BY_CHANCE) * smoothstep((NARROW + 6.0 - reach) / 6.0)
    return x + reach * (much * away * np.cos(turn) + (1.0 - much) * east), z + reach * (much * away * np.sin(turn) + (1.0 - much) * south)


class Soft:
    """What stands.py asks when a forest grows with gradual borders: the [thinning] at its edge, or None, with its [settings] of that; the [reach] of the borders of its parts on
    their [grid], and its [seed]. [fellings] say what else goes from it: what people take (clearings.py), and what withered (forsaken.py)."""

    def __init__(self, thinning, settings, grid, reach, seed, fellings=()):
        self.thinning, self.settings, self.grid, self.reach, self.seed, self.fellings = thinning, settings, grid, reach, seed, list(fellings)

    def aside(self, x, z, channel):
        return aside(x, z, value_at(self.grid, self.reach, x, z) if self.reach is not None else np.full(len(x), NARROW), self.seed, channel)

    def gone(self, x, z):
        return self.thinning.at(x, z) if self.thinning is not None else np.zeros(len(x))

    def over(self, grid):
        """How much of the wood is gone at the places of another [grid]."""
        return grids.Layer(self.grid, self.thinning.gone).at(grid, 1) if self.thinning is not None else np.zeros(grid.shape, np.float32)

    def stays(self, x, z, layer):
        """Which of those trees of the [layer] are left of a wood that thins out."""
        return self.thinning.stays(x, z, layer, self.settings["lasts"].get(layer, LASTS)) if self.thinning is not None else np.ones(len(x), bool)


def ground_aside(x, z, reach, seed):
    """The same for what is painted at [x] and [z]: in the same tongues, with ragged edges instead of the chance of each tree."""
    east, south = tongues(x, z, seed)
    rough = [np.clip(fractal(x, z, seed, f"border_rough_{way}", *ROUGH) / 0.42, -1.0, 1.0) for way in ("east", "south")]
    return x + reach * (0.55 * east + 0.6 * rough[0]), z + reach * (0.55 * south + 0.6 * rough[1])


def near(numbers, reach, thinning, grid):
    """Which places of [grid] are so near to a border that the wood is another there: between two of the parts with those [numbers], or where it thins out."""
    found = thinning.gone > GONE if thinning is not None else np.zeros(grid.shape, bool)
    if numbers is not None:
        differs = _between(numbers)
        if differs.any():
            found |= ndimage.distance_transform_edt(~differs) * grid.pixel <= FARTHEST * reach + grid.pixel
    return found


def check(name, forest, filled, grounds, check_layers, error):
    """Fills in what a [forest] of the settings says of its edge, and says what is wrong with it."""
    if not forest["edge"]:
        return
    what = f"the edge of {name}"
    edge = forest["edge"] = filled(what, forest["edge"], EDGE)
    check_layers(what, edge["rim"])
    unknown = set(edge["lasts"]) - {layer["id"] for layer in forest["layers"]} | set(edge["grounds"]) - set(grounds)
    if unknown:
        raise error(f"forests.json: {what} has an unknown {', '.join(sorted(unknown))}")
    if not all(len(some) == 2 and 0.0 <= some[0] < some[1] <= 1.0 for some in edge["lasts"].values()):
        raise error(f"forests.json: \"lasts\" in {what} needs two numbers from 0 to 1 for each layer, the second larger")


class Edges:
    """What the ground goes by at the edges of the forests: forest -> (the grid, how much of the wood is gone, how much of it there is outside its old edge), both 0 to 1."""

    def __init__(self, maps, seed):
        self.maps, self.seed = maps, seed

    def on(self, grid):
        """How much the ground of the wood gives way at the places of [grid] ("thinned"), and how much of it lies in the open land ("wooded"), in patches; nothing where neither is."""
        x, z = grid.places()
        found = {name: np.zeros(grid.shape, np.float32) for name in GROUND}
        for own, *layers in self.maps.values():
            last_x, last_z = (start + (own.count - 1) * own.pixel for start in (own.x0, own.z0))
            if x[0, -1] < own.x0 or x[0, 0] > last_x or z[-1, 0] < own.z0 or z[0, 0] > last_z:
                continue
            inside = (x >= own.x0) & (x <= last_x) & (z >= own.z0) & (z <= last_z)
            for name, layer in zip(GROUND, layers):
                found[name] = np.maximum(found[name], np.where(inside, value_at(own, layer, x, z), 0.0))
        return {name: ragged(much, x, z, self.seed).astype(np.float32) for name, much in found.items() if much.max() > GONE}

    def is_open(self, grid, forest):
        """Where on [grid] there grows what grows in the open land, and not what does in the [forest]: where its ground has given way."""
        if forest not in self.maps:
            return np.zeros(grid.shape, bool)
        x, z = grid.places()
        thinned, wooded = (ragged(value_at(self.maps[forest][0], layer, x, z), x, z, self.seed) for layer in self.maps[forest][1:])
        return (thinned > 0.5) & (wooded < 0.5)

    def gone_at(self, x, z):
        """How much of the wood is gone at those places; 0 in and far from the forests that thin out, and never where another forest lies."""
        found = np.zeros(np.shape(x))
        for grid, gone, _ in self.maps.values():
            inside = (x >= grid.x0) & (z >= grid.z0) & (x <= grid.x0 + (grid.count - 1) * grid.pixel) & (z <= grid.z0 + (grid.count - 1) * grid.pixel)
            found[inside] = np.maximum(found[inside], value_at(grid, gone, x[inside], z[inside]))
        return found

    def write(self, folder):
        os.makedirs(os.path.join(folder, "parts"), exist_ok=True)
        facts = []
        for forest, (grid, *layers) in self.maps.items():
            np.save(os.path.join(folder, "parts", f"{forest}_edge.npy"), np.stack([np.rint(255.0 * layer).astype(np.uint8) for layer in layers]))
            facts.append({"forest": forest, "x": grid.x0, "z": grid.z0, "cell": grid.pixel, "count": grid.count})
        with open(os.path.join(folder, "parts", FILE), "w", encoding="utf-8") as f:
            json.dump(facts, f, indent=1)
            f.write("\n")


def read(folder, seed):
    """The Edges in the world in [folder], or None when none are built there."""
    path = os.path.join(folder, "parts", FILE)
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8") as f:
        facts = json.load(f)
    return Edges({one["forest"]: (grids.Grid(one["x"], one["z"], one["cell"], one["count"]),
                                  *(np.load(os.path.join(folder, "parts", f"{one['forest']}_edge.npy")).astype(np.float32) / 255.0)) for one in facts}, seed)


def ragged(much, x, z, seed):
    """[much] as the ground shows it: in patches, of which there are more the more it is."""
    noise = 0.62 * fractal(x, z, seed, "thin_ground", 27.0, 3) / 0.24 + 0.4 * fractal(x, z, seed, "thin_ground_near", 7.0, 2) / 0.24
    return causes.between(much + 0.26 * noise * np.minimum(6.0 * much * (1.0 - much) + 0.05, 1.0), (0.38, 0.62)) * (much > GONE)

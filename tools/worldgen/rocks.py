"""The rocks outside the forests that have trees (#417; docs/design/world-building.md, "The rocks"), for build_rocks.py: which lie where, and how each rests
on the ground. It needs scipy.

data/world/rocks.json says what there is. The continent has regions, each with rock of its own family, and each region has parts of its own
character: one is all fallen blocks, another has a tor on every rise, and in some lies hardly anything. Rocks lie in sets: a block with the
stones round it that came down with it, plates that lean one way, a tower among what fell off it. For each set, in the order of the file, so that the
large ones have their place first:

- it lies by the part that it is in and by the causes that decide on the ground too (causes.py), in patches, and only on the land that it "needs";
- what fell lies down the slope from the first of it, and the plates and the ribs of one region all point the same way;
- it is tried a few times, turned and moved, until each of its rocks has a place: not on a road, by the water, in a settlement or at the mouth of
  a cave, and with room to walk past what is there already, or touching it so that there is no gap;
- each is let down into the ground until no side of its foot is above it. Where that takes too much of it, it does not lie there.

The landmarks, such as an arch, are put down by hand ("landmarks"), and everything else keeps clear of them.

Everything follows from the place and the seed: the same input gives the same.
"""

import json
import math
import os

import numpy as np

import causes
import stands
from fallen import TOUCHES, Lying, _chances, _quaternion
from noise import fractal, smoothstep

HERE = os.path.dirname(os.path.abspath(__file__))
SETTINGS = os.path.join(HERE, "..", "..", "data", "world", "rocks.json")
SIZES = os.path.join(HERE, "..", "..", "assets", "rocks", "sizes.json")
# Beside the causes of the ground: how much of a place is bare rock or scree, snow, sand, and the rock of a coast; and how steep and how level it is.
LAYERS = (*causes.NAMES, "rocky", "snowy", "sandy", "sea_rock", "steep", "level")
KIND = {"tilt": 0.75, "sink": [0.0, 0.15], "steep": 47.0, "high": [0.9, 1.12], "turns": True, "soft": False}
SET = {"likes": {}, "needs": {}, "patches": None, "lies": "any", "in_sea": False, "above_sea": None, "seed": 0, "pieces": None}
PIECE = {"kinds": None, "count": [1, 1], "at": [0.0, 0.0], "size": None, "small": 1.6, "touches": 0.5}
REGION = {"seed": None, "area": None, "needs": {}, "way": [0.0, 180.0], "cover": None, "tone": [1.0, 1.0, 1.0], "parts_metres": 420.0, "forest": None, "feet": [], "grows_in": [], "over": False, "parts": None}
PART = {"strength": 0.0, "likes": {}, "moss": [0.0, 0.2], "sets": {}}
LANDMARK = {"id": None, "name": None, "kind": None, "at": None, "way": 0.0, "size": 1.0, "from": None, "clear": 40.0, "in_sea": False}
LIES = ("any", "down", "way", "faces", "ring")
NUMBERS = 12  # of each rock in the file: x, y, z, size; how it is turned, a quaternion; how high it is, light, moss below the point and before it how many centimetres it is in the ground, and what _packed() makes
RAGGED = 90.0  # metres by which the edge of a region goes in and out
BORDER = 45.0  # metres from a set up to which the place lies whose region it goes by, so that one goes over into the next
TRIES = 5
BURIED = 0.5  # the most of its height that a rock sinks into a slope
LEAST_SEEN = 0.05  # metres of it that are above the ground
STEPPED_OVER = 0.16  # metres: what is lower is not solid (scripts/world/rock_field.gd)
OFF_FOREST = 25.0  # metres that they stay away from a forest that has trees
OFF_TREES = 1.4  # and from a tree
LARGE = 1.0  # metres: what covers more round it stays farther away from a tree that is to be seen against the sky, a windharp (#457)
OFF_OPEN = 13.0  # by so many metres


def read_settings(path=SETTINGS, sizes=SIZES, more=()):
    """The settings in the file [path], for the kinds whose [sizes] are in that file. The names in [more] can be in it too, and are given as they are."""
    file, folder = os.path.basename(path), os.path.basename(os.path.dirname(os.path.abspath(sizes)))
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
    with open(sizes, encoding="utf-8") as f:
        measured = json.load(f)
    if set(settings) - {"_comment"} != {"kinds", "sets", "regions", "landmarks", *more}:
        raise stands.SettingsError(f"{file} must have " + ", ".join(f'"{name}"' for name in ("kinds", "sets", "regions", "landmarks", *more)))

    def filled(what, found, keys, may_be_none=()):
        missing = {key for key, value in keys.items() if value is None and key not in may_be_none} - set(found)
        if missing or set(found) - set(keys):
            raise stands.SettingsError(f"{file}: {what} needs {', '.join(sorted(missing)) or 'nothing more'}, and can't have {', '.join(sorted(set(found) - set(keys))) or 'nothing it has'}")
        return {**keys, **found}

    def known(what, found, names):
        if set(found) - set(names):
            raise stands.SettingsError(f"{file}: {what} has an unknown {', '.join(sorted(set(found) - set(names)))}")

    for name, kind in settings["kinds"].items():
        if name not in measured:
            raise stands.SettingsError(f"{file}: there is no {name} in assets/{folder}/sizes.json")
        settings["kinds"][name] = {**filled(f"the kind {name}", kind, KIND), **{("top" if key == "high" else key): value for key, value in measured[name].items()}}
        settings["kinds"][name]["covers"] = _circles(measured[name]["foot"])
    for name, one in settings["sets"].items():
        one = settings["sets"][name] = filled(f"the set {name}", one, SET, ("patches", "above_sea"))
        known(f"the set {name}", {**one["likes"], **one["needs"]}, LAYERS)
        known(f"the set {name}, in \"lies\",", [one["lies"]], LIES)
        for i, piece in enumerate(one["pieces"]):
            piece = one["pieces"][i] = filled(f"a piece of {name}", piece, PIECE)
            known(f"a piece of {name}", piece["kinds"], settings["kinds"])
    for name, region in settings["regions"].items():
        region = settings["regions"][name] = filled(f"the region {name}", region, REGION, ("cover", "forest"))
        known(f"the region {name}", {**region["needs"], **({region["cover"]: 0} if region["cover"] else {})}, LAYERS)
        for part, one in region["parts"].items():
            one = region["parts"][part] = filled(f"{part} of {name}", one, PART)
            known(f"{part} of {name}", one["likes"], LAYERS)
            known(f"{part} of {name}", one["sets"], settings["sets"])
    laid_over = {name for region in settings["regions"].values() if region["over"] for part in region["parts"].values() for name in part["sets"]}
    twice = laid_over & {name for region in settings["regions"].values() if not region["over"] for part in region["parts"].values() for name in part["sets"]}
    if twice:
        raise stands.SettingsError(f"{file}: {', '.join(sorted(twice))} can't be in a region that lies over others and in one that does not")
    for name, one in settings["sets"].items():
        one["over"] = name in laid_over
    for i, landmark in enumerate(settings["landmarks"]):
        landmark = settings["landmarks"][i] = filled(f"the landmark {landmark.get('id')}", landmark, LANDMARK)
        known(f"the landmark {landmark['id']}", [landmark["kind"]], settings["kinds"])
    return settings


# -- Which region a place is in ----------------------------------------------------

def off_line(x, z, line):
    """How far each place is from a line of points."""
    away = np.full(np.shape(x), np.inf)
    for (ax, az), (bx, bz) in zip(line[:-1], line[1:]):
        way = np.array([bx - ax, bz - az], np.float64)
        along = np.clip(((x - ax) * way[0] + (z - az) * way[1]) / max(way @ way, 1e-9), 0.0, 1.0)
        away = np.minimum(away, np.hypot(x - ax - along * way[0], z - az - along * way[1]))
    return away


def inside_outline(x, z, outline):
    """How many metres each place is inside an outline, below 0 outside it."""
    away = off_line(x, z, [*outline, outline[0]])
    odd = np.zeros(np.shape(x), bool)
    for (ax, az), (bx, bz) in zip(outline, [*outline[1:], outline[0]]):
        if az != bz:
            odd ^= ((az > z) != (bz > z)) & (x < (bx - ax) * (z - az) / (bz - az) + ax)
    return np.where(odd, away, -away)


class Regions:
    """The regions on the continent of a [layout]; [off_coast](x, z) says how many metres a place is from the coast."""

    def __init__(self, settings, layout, off_coast):
        self.regions, self.off_coast = settings["regions"], off_coast
        self.small_lakes = None  # small_lakes.Built, for the regions that are those round some
        self.border = BORDER
        self.features = {feature["id"]: feature for feature in layout["features"]}

    def _depth(self, area, x, z):
        """How many metres each place is inside an "area"."""
        if isinstance(area, list):
            return np.max([self._depth(one, x, z) for one in area], axis=0)
        if "coast" in area:
            return area["coast"] - np.abs(self.off_coast(x, z))
        if "lakes" in area:
            return self._round_lakes(area, x, z)
        if "line" in area:
            return area["within"] - off_line(x, z, area["line"])
        feature = self.features.get(area["feature"])
        if feature is None:
            return np.full(np.shape(x), -np.inf)
        if "outline" in feature:
            return inside_outline(x, z, feature["outline"]) + area.get("within", 0.0)
        line = [point[:2] for point in feature.get("course") or feature["line"]]
        return area.get("within", feature.get("width", 0.0) / 2) - off_line(x, z, line)

    def _round_lakes(self, area, x, z):
        """How many metres each place is inside the ring round the small lakes of the kinds in an "area", which goes on "within" metres from their shores."""
        found = np.full(np.shape(x), -np.inf)
        for number, here, inside in self.small_lakes.near(x, z, area["within"]) if self.small_lakes is not None else ():
            if self.small_lakes.lakes[number]["kind"] in area["lakes"]:
                found[here] = np.maximum(found[here], np.where(inside > 0.0, -np.inf, inside + area["within"]))
        return found

    def at(self, x, z, over=False):
        """The number of the region of each place, or -1: of those that lie [over] the others, or of the others."""
        found = np.full(np.shape(x), -1)
        for number, region in enumerate(self.regions.values()):
            free = found < 0
            if free.any() and region["over"] == over:
                ragged = RAGGED * fractal(x[free], z[free], region["seed"], "rocks_edge", 260.0, 3)
                found[free] = np.where(self._depth(region["area"], x[free], z[free]) + (ragged if not _is_by_water(region) else 0.0) > 0.0, number, -1)
        return found

    def parts(self, number, land, x, z):
        """The number of the part of that region that each place is in."""
        region = list(self.regions.values())[number]
        scores = []
        for name, part in region["parts"].items():
            score = part["strength"] + fractal(x, z, region["seed"], f"rocks_{name}", region["parts_metres"], 2) * 1.6
            scores.append(score + sum(much * land.at(land.broad[layer], x, z) for layer, much in part["likes"].items()))
        return np.argmax(scores, axis=0)


def _is_by_water(region):
    return isinstance(region["area"], dict) and ("coast" in region["area"] or "lakes" in region["area"])


# -- Where the sets lie --------------------------------------------------------------

def lay(settings, regions, land, box, may_stand, lying):
    """The sets whose middle is in the [box] (x0, z0, x1, z1), on that [land], which goes on far enough round it: of each its number among the sets, two numbers of
    its own, and its rocks, each a dictionary with its "kind", its "numbers", its "circles", how "wide" those are and whether it is "loose". [may_stand](x, z,
    free, in_sea) says where one can be; [lying] is a Lying with what is there already, which this fills."""
    found = []
    all_parts = [part for region in settings["regions"].values() for part in region["parts"].values()]
    firsts = np.cumsum([0] + [len(region["parts"]) for region in settings["regions"].values()])
    for number, (name, how) in enumerate(settings["sets"].items()):
        each = np.array([part["sets"].get(name, 0.0) for part in all_parts])
        if each.max(initial=0.0) <= 0.0:
            continue
        seed = [settings.get("seed", 417), how["seed"] or number]
        middles = _middles(settings, regions, name, how, each, firsts, land, box, seed)
        for attempt in range(TRIES):
            if not middles:
                break
            proposals = [_propose(middle, how, settings, all_parts, land, [*seed, *middle[4], attempt]) for middle in middles]
            pieces = [piece for proposal in proposals for piece in proposal]
            rest(pieces, land)
            good = np.array([piece["numbers"] is not None for piece in pieces])
            circles, wide = np.concatenate([piece["circles"] for piece in pieces]), np.concatenate([piece["wide"] for piece in pieces])
            of_piece = np.repeat(np.arange(len(pieces)), [len(piece["circles"]) for piece in pieces])
            good[of_piece[~may_stand(circles[:, 0], circles[:, 1], wide + 0.2, how["in_sea"])]] = False
            left, first = [], 0
            for middle, proposal in zip(middles, proposals):
                mine = range(first, first + len(proposal))
                first += len(proposal)
                set_of, done = (number, *middle[4]), []
                # At first most of it has to fit; later what fits, but not without the first of it.
                if good[mine[0]] and (attempt >= 1 or good[mine].mean() > 0.7):
                    for i in mine:
                        piece = pieces[i]
                        if not good[i]:
                            continue
                        if not lying.clear(piece["circles"], piece["wide"], piece["loose"], set_of):
                            if i == mine[0]:
                                break
                            continue
                        lying.add(piece["circles"], piece["wide"], piece["loose"], set_of, i)
                        done.append(piece)
                if done:
                    found.append((number, middle[4], done))
                else:
                    left.append(middle)
            middles = left
    return found


def _middles(settings, regions, name, how, each, firsts, land, box, seed):
    """Where the sets of that [name] are to lie: of each x, z, the number of its part, that of its region, and two numbers of its own."""
    pitch = float(np.clip(np.sqrt(5000.0 / each.max()), 5.0, 64.0))
    columns, rows = (values.ravel() for values in np.meshgrid(*(np.arange(np.floor(start / pitch) - 1, np.ceil(end / pitch) + 1) for start, end in ((box[0], box[2]), (box[1], box[3])))))
    own = np.column_stack([columns, rows]).astype(np.int64) & 0xFFFFFFFF
    x, z = (columns + _chances(own, [*seed, 1])) * pitch, (rows + _chances(own, [*seed, 2])) * pitch
    here = (x >= box[0]) & (x < box[2]) & (z >= box[1]) & (z < box[3])
    x, z, own = x[here], z[here], own[here]
    chance = _chances(own, [*seed, 3])
    region = regions.at(x, z, how["over"])
    if regions.border and not how["over"]:
        away, turn = regions.border * np.sqrt(_chances(own, [*seed, 4])), 2.0 * np.pi * _chances(own, [*seed, 5])
        by = regions.at(x + away * np.cos(turn), z + away * np.sin(turn))
        # By the water a region ends at its edge.
        soft = np.array([not _is_by_water(one) for one in settings["regions"].values()] + [True])
        region = np.where(soft[region] & soft[by], by, region)
    part = np.full(len(x), -1)
    for one in np.unique(region[region >= 0]):
        some = region == one
        part[some] = firsts[one] + regions.parts(one, land, x[some], z[some])
    share = np.where(part >= 0, each[part], 0.0) * pitch * pitch / 10000.0
    # Not where the first of it can't lie anyway.
    share = share * (np.degrees(np.arctan(land.at(land.tangent, x, z))) < max(settings["kinds"][kind]["steep"] for kind in how["pieces"][0]["kinds"]) + 3.0)
    share = share * np.exp(sum(much * land.at(land.causes[layer], x, z) for layer, much in how["likes"].items()))
    for one, some in enumerate(settings["regions"].values()):
        for layer, limits in some["needs"].items():
            share = np.where(region == one, share * causes.between(land.at(land.broad[layer], x, z), limits), share)
    for layer, limits in how["needs"].items():
        share = share * causes.between(land.at(land.broad[layer], x, z), limits)
    if how["above_sea"]:
        height = land.at(land.height, x, z)
        share = share * ((height > how["above_sea"][0]) & (height < how["above_sea"][1]))
    if how["patches"]:
        metres, covers, strays = how["patches"]
        inside = smoothstep((fractal(x, z, seed[0], f"rocks_{name}", metres, 2) + stands.below(covers)) / 0.1 + 0.5)
        share = share * (strays + (1.0 - strays) * inside) / (strays + (1.0 - strays) * covers)
    return [(x[i], z[i], part[i], region[i], tuple(int(some) for some in own[i])) for i in np.flatnonzero(chance < share)]


def _propose(middle, how, settings, all_parts, land, seed):
    """The rocks of a set round that [middle]: of each its kind, where it is, the way it points, its size, and the circles that it covers."""
    chance = np.random.default_rng(seed)
    x, z, part, number, _ = middle
    region = list(settings["regions"].values())[number]
    away, turn = 2.5 * np.sqrt(chance.random()) * (seed[-1] > 0), chance.uniform(0.0, 2.0 * np.pi)
    x, z = x + away * np.cos(turn), z + away * np.sin(turn)
    step = 4.0
    east, south = (float(land.at(land.height, np.array([x + dx]), np.array([z + dz]))[0] - land.at(land.height, np.array([x - dx]), np.array([z - dz]))[0]) / (2 * step) for dx, dz in ((step, 0.0), (0.0, step)))
    down = np.arctan2(-south, -east)
    steep = np.degrees(np.arctan(np.hypot(east, south)))
    way = np.radians(region["way"][0] + region["way"][1] * np.clip(chance.normal(), -2.0, 2.0)) if how["lies"] == "way" else chance.uniform(0.0, 2.0 * np.pi)
    moss, light = chance.uniform(*all_parts[part]["moss"]), chance.uniform(0.86, 1.04)
    if how["lies"] == "faces":
        # The z axis of the first of it down the slope.
        way = down - np.pi / 2.0
    ring = [chance.uniform(*how["pieces"][0]["at"]), chance.uniform(0.0, 2.0 * np.pi)] if how["lies"] == "ring" else None
    found = []
    for piece in how["pieces"]:
        names, weights = list(piece["kinds"]), np.cumsum(list(piece["kinds"].values()))
        count = chance.integers(piece["count"][0], piece["count"][1] + 1)
        for one in range(count):
            kind = names[int(np.searchsorted(weights / weights[-1], chance.random()))]
            about = settings["kinds"][kind]
            low, high = piece["size"]
            size = low * (high / low) ** (chance.random() ** piece["small"])
            points = way + chance.normal() * 0.06 if how["lies"] == "way" or how["lies"] == "faces" and not found else chance.uniform(0.0, 2.0 * np.pi)
            circles, wide = covered(about, size, points)
            off = np.zeros(2)
            if ring and piece is how["pieces"][0]:
                # Evenly round, but not quite, and none of it in the middle.
                turn = ring[1] + 2.0 * np.pi * (one + chance.uniform(-0.3, 0.3)) / count
                off = ring[0] * chance.uniform(0.93, 1.07) * np.array([np.cos(turn), np.sin(turn)])
            elif found:
                away = chance.uniform(*piece["at"])
                turn = chance.uniform(0.0, 2.0 * np.pi)
                if how["lies"] == "down":
                    # The steeper it is, the more of it came down from the first.
                    turn = down + chance.normal() * np.interp(steep, [5.0, 30.0], [2.2, 0.5])
                    away *= np.interp(steep, [5.0, 35.0], [1.0, 1.7])
                off = away * np.array([np.cos(turn), np.sin(turn)])
                if chance.random() < piece["touches"]:
                    # Against one that lies there, so that there is no gap.
                    other = found[int(chance.random() ** 2 * len(found))]
                    against = int(chance.integers(len(other["circles"])))
                    off = other["circles"][against] - (x, z) + TOUCHES * 0.96 * (other["wide"][against] + wide[0]) * np.array([np.cos(turn), np.sin(turn)]) - circles[0]
            found.append(_rock(kind, about, x + off[0], z + off[1], points, size, chance,
                               light=light * chance.uniform(0.92, 1.08), moss=moss + chance.uniform(-0.08, 0.08), cover=region["cover"]))
    return found


def _rock(kind, about, x, z, way, size, chance, light, moss, cover):
    circles, wide = covered(about, size, way)
    high = chance.uniform(*about["high"])
    return {"kind": kind, "about": about, "x": x, "z": z, "way": way, "size": size, "high": high, "sink": chance.uniform(*about["sink"]), "light": light, "moss": moss,
            "cover": cover, "circles": circles + (x, z), "wide": wide, "loose": about["soft"] or about["top"] * size * high <= STEPPED_OVER}


def covered(about, size, way):
    """The circles that a rock covers near the ground, from its origin, and how wide each is."""
    at, wide = about["covers"]
    c, s = math.cos(way), math.sin(way)
    return at @ np.array([[c, s], [-s, c]]) * size, np.full(len(at), wide * size)


def _circles(foot):
    """The circles that cover a [foot], which is how far a rock reaches in ways that go evenly round: a long one has a few along it."""
    foot = np.array(foot)
    half = len(foot) // 2
    lengths = foot[:half] + foot[half:]
    along = int(np.argmax(lengths))
    across = (along + half // 2) % half
    wide = max(lengths[across] / 2.0, 0.02)
    turn = np.pi * along / half
    axes = np.array([[np.cos(turn), np.sin(turn)], [np.cos(np.pi * across / half), np.sin(np.pi * across / half)]])
    offs = (foot[across] - foot[across + half]) / 2.0
    count = max(int(math.ceil((lengths[along] - 2.0 * wide) / wide)), 0) + 1
    if count == 1:
        wide = (lengths[along] / 2.0 + wide) / 2.0
        places = np.array([(foot[along] - foot[along + half]) / 2.0])
    else:
        places = np.linspace(-foot[along + half] + wide, foot[along] - wide, count)
        # The middle first: that is what others lie against.
        places = places[np.argsort(np.abs(places - places.mean()), kind="stable")]
    return places[:, None] * axes[0] + offs * axes[1], wide


def rest(pieces, land):
    """Gives each of [pieces] its "numbers", how it rests on the ground, or None where it can't."""
    ways = len(pieces[0]["about"]["foot"])
    foot = np.array([piece["about"]["foot"] for piece in pieces]) * np.array([piece["size"] for piece in pieces])[:, None]
    x, z, way = (np.array([piece[key] for piece in pieces]) for key in ("x", "z", "way"))
    turns = way[:, None] + 2.0 * np.pi * np.arange(ways) / ways
    off_x, off_z = np.maximum(foot, 0.05) * np.cos(turns), np.maximum(foot, 0.05) * np.sin(turns)
    ground = land.at(land.height, (x[:, None] + off_x).ravel(), (z[:, None] + off_z).ravel()).reshape(foot.shape)
    # Half way in too: a hollow or a bump under a large one.
    within = land.at(land.height, (x[:, None] + 0.5 * off_x).ravel(), (z[:, None] + 0.5 * off_z).ravel()).reshape(foot.shape)
    middle, centre = ground.mean(axis=1), land.at(land.height, x, z)
    # The plane through it: the ways go evenly round, but not equally far.
    xx, zz, xz = (off_x**2).sum(1), (off_z**2).sum(1), (off_x * off_z).sum(1)
    xh, zh = (off_x * (ground - middle[:, None])).sum(1), (off_z * (ground - middle[:, None])).sum(1)
    det = np.maximum(xx * zz - xz * xz, 1e-9)
    east, south = (xh * zz - zh * xz) / det, (zh * xx - xh * xz) / det
    slope = np.degrees(np.arctan(np.hypot(east, south)))
    layers = {name: land.at(land.causes[name], x, z) for name in ("wet", "north", *{piece["cover"] for piece in pieces if piece["cover"]})}
    ends = np.zeros((len(pieces), ways, 3))  # where the ends of its foot are, below, from its origin
    for i, piece in enumerate(pieces):
        about, size, piece["numbers"] = piece["about"], piece["size"], None
        if slope[i] > about["steep"]:
            continue
        tilt = about["tilt"]
        gone = tilt * (east[i] * off_x[i] + south[i] * off_z[i])
        tall = about["top"] * size * piece["high"]
        wanted = min((ground[i] - gone).mean(), (within[i] - 0.5 * gone).mean()) - piece["sink"] * tall
        # Its lowest side may not hang above the ground.
        y = min(wanted, (ground[i] - gone).min() + 0.85 * about["deep"] * size * piece["high"])
        if (ground[i] - gone).mean() - y > BURIED * tall or centre[i] - y > 0.75 * tall:
            continue
        up = np.array([-east[i] * tilt, 1.0, -south[i] * tilt])
        up /= np.linalg.norm(up)
        ahead = np.array([np.cos(piece["way"]), 0.0, np.sin(piece["way"])])
        ahead = ahead - up * (up @ ahead)
        ahead /= np.linalg.norm(ahead)
        moss = np.clip(piece["moss"] + 0.2 * layers["wet"][i] + 0.12 * layers["north"][i], 0.0, 1.0) if piece["moss"] > 0.0 else 0.0
        cover = layers[piece["cover"]][i] if piece["cover"] else 0.0
        axes = np.column_stack([ahead, up, np.cross(ahead, up)])
        piece["numbers"] = [piece["x"], y, piece["z"], size, *_quaternion(axes), piece["high"], piece["light"], moss, _packed(cover, east[i], south[i])]
        turned = 2.0 * np.pi * np.arange(ways) / ways
        ends[i] = np.column_stack([foot[i] * np.cos(turned), np.full(ways, -about["deep"] * size * piece["high"]), foot[i] * np.sin(turned)]) @ axes.T
    # Where the ground bends away under it, it hangs there after all as it is turned: a little lower, or it does not lie there.
    below = land.at(land.height, (x[:, None] + ends[:, :, 0]).ravel(), (z[:, None] + ends[:, :, 2]).ravel()).reshape(foot.shape)
    for i, piece in enumerate(pieces):
        if piece["numbers"] is not None:
            tall = piece["about"]["top"] * piece["size"] * piece["high"]
            piece["numbers"][1] -= max((piece["numbers"][1] + ends[i, :, 1] - below[i]).max(), 0.0)
            if piece["numbers"][1] + tall - centre[i] < max(0.2 * tall, LEAST_SEEN):
                piece["numbers"] = None
            else:
                # How many whole centimetres the ground is above its origin, for the earth at its foot.
                piece["numbers"][10] = max(round(100.0 * (middle[i] - piece["numbers"][1])), 0) + min(piece["numbers"][10], 0.99)


def _packed(cover, east, south):
    """How much snow or sand lies on it and how the ground slopes, from -2 to 2, a byte each, as the bits of a number (scenes/world/trees.glsl)."""
    some = [int(np.clip(round(value * 255.0), 0, 255)) for value in (cover, (east + 2.0) / 4.0, (south + 2.0) / 4.0)]
    return float(np.array([some[0] | some[1] << 8 | some[2] << 16 | 0x3F << 24], "<u4").view("<f4")[0])


def landmarks(settings, height_at, may_stand, near=lambda x, z: True):
    """The rocks that are put down by hand, as lay() gives those of a set. [height_at] is a land there, and only those that are [near] count."""
    found = []
    for number, one in enumerate(settings["landmarks"]):
        if not near(*one["at"]):
            continue
        about = settings["kinds"][one["kind"]]
        x, z = one["at"]
        land = height_at(x, z)
        rock = _rock(one["kind"], {**about, "steep": 90.0}, x, z, np.radians(one["way"]), one["size"], np.random.default_rng([417, 1000, number]), 0.97, 0.0 if one["kind"].startswith("sand") else 0.12,
                     None if one["in_sea"] else "sandy" if one["kind"].startswith("sand") else "snowy")
        rock["high"], rock["sink"] = 1.0, 0.0
        rest([rock], land)
        if rock["numbers"] is None or not may_stand(land, rock["circles"][:, 0], rock["circles"][:, 1], rock["wide"], one["in_sea"]).all():
            raise stands.SettingsError(f"rocks.json: the landmark {one['id']} can't stand at {x}, {z}: it is {'too steep there' if rock['numbers'] is None else 'by a road, in water or in a settlement'}")
        found.append((-1 - number, (0, 0), [rock]))
    return found

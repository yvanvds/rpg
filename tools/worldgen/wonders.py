"""The mushrooms, the crystals and the ice (#419; docs/design/world-building.md, "Mushrooms, crystals and ice"), for build_wonders.py: which stand where. It needs scipy.

data/world/wonders.json says what there is, in the way that rocks.json does for the rocks, and rocks.py lays it. What is different:

- a region can be a "forest": then its parts are those that the forest really has there (forest_parts.py), and "glade_<kind>" those of its glades; "*" is every other
  one. While that forest has no trees, there is nothing of it there. "by_<kind>" is what lies round the edge of such a glade, and "foot" what lies at the foot of the
  trees that the region names as its "feet", between their roots too;
- a set can lie in a "ring", round a middle in which there is nothing, or be one that "faces" down the slope, as a frozen fall does;
- a region that lies "over" the others has only sets of its own, which lie there beside those of the others: so the plants of the desert grow where the crystals of a
  mountain lie too;
- "places": what is put down by hand, a few pieces together, with what stands "round" it. One that "lies" somewhere, as the gardens by the water of the desert do (#450), has
  all its places in metres from there, to the right and ahead, for who looks that way. A piece that is a signpost tree has "signs" (signposts.py), and an umbrella tree says in "opens" whether it
  does that in the "rain", as they do, or when it is "dry" (#463); what has plates of brass "says" what stands on each (#466). "why" is a line of its story;
- "brackets": how many of the old trees and of the fallen trunks of a part have shelves of fungus, and which. Where a trunk is, only its mesh says, so place_on_wood.gd
  finds that out. A forest can have several of these, and one with "top" grows on top of what fell.

The guard trees of guard_trees.json beside it are places too (guards.py, #460), and so are the resting places of resting_places.json (rests.py, #465).
"""

import os

import numpy as np
from scipy.spatial import cKDTree

import fallen
import glades as open_places
import guards
import rests
import rocks
import stands

HERE = os.path.dirname(os.path.abspath(__file__))
SETTINGS = os.path.join(HERE, "..", "..", "data", "world", "wonders.json")
SIZES = os.path.join(HERE, "..", "..", "assets", "wonders", "sizes.json")
PLACE = {"ring": 0.0, "guards": "", "id": None, "name": None, "why": "", "from": None, "lies": [], "clear": 6.0, "seed": 0, "cover": "snowy", "trodden": 0.0, "pieces": None, "round": []}
OF_PLACE = {"kind": None, "at": None, "way": 0.0, "size": 1.0, "signs": {}, "opens": "rain", "boils": "gently", "says": []}
SIGNS = {"roads": False, "arms": []}
OF_ARM = {"says": None, "points": None, "arm": "", "letters": 0.0}
ROUND = {"kinds": None, "count": None, "at": None, "size": None}
BRACKETS = {"trees": [], "fallen": [], "kinds": None, "glowing": None, "count": [1, 1], "size": None, "high": None, "parts": None, "from": 2.6, "top": False}
GLADE, BY, FOOT = "glade_", "by_", "foot"
BY_GLADE = 7.0  # metres round a glade that are by it
DEAD_ROUND = 3.0  # metres round a forsaken place where nothing grows either
ASIDE = 0.75  # bark that faces up or down more than this is on top (place_on_wood.gd)
AT_FOOT = 3.4  # and from the roots of a tree that are its foot
OF_WOOD = 10  # numbers of a try to place a bracket: whether on something fallen, the number of that tree or trunk, where to, x, y and z, and from which side, x, y and z, from how far, and a chance


def read_settings(path=SETTINGS, sizes=SIZES):
    settings = rocks.read_settings(path, sizes, more=("seed", "places", "brackets"))
    file = os.path.basename(path)

    def filled(what, found, keys):
        missing = {key for key, value in keys.items() if value is None} - set(found)
        if missing or set(found) - set(keys):
            raise stands.SettingsError(f"{file}: {what} needs {', '.join(sorted(missing)) or 'nothing more'}, and can't have {', '.join(sorted(set(found) - set(keys))) or 'nothing it has'}")
        return {**keys, **found}

    def known(what, found):
        if set(found) - set(settings["kinds"]):
            raise stands.SettingsError(f"{file}: {what} has an unknown {', '.join(sorted(set(found) - set(settings['kinds'])))}")

    settings["places"] += guards.places(os.path.dirname(os.path.abspath(path)), sizes) + rests.places(os.path.dirname(os.path.abspath(path)))
    for i, place in enumerate(settings["places"]):
        place = settings["places"][i] = filled(f"the place {place.get('id')}", place, PLACE)
        place["pieces"] = [filled(f"a piece of {place['id']}", piece, OF_PLACE) for piece in place["pieces"]]
        for piece in place["pieces"]:
            if piece["opens"] not in ("rain", "dry"):
                raise stands.SettingsError(f"{file}: the {piece['kind']} of {place['id']} opens when it is \"rain\" or \"dry\", and not {piece['opens']}")
            if piece["boils"] not in rests.BOILS:
                raise stands.SettingsError(f"{file}: the {piece['kind']} of {place['id']} boils \"gently\" or \"over\", and not {piece['boils']}")
            if len(piece["says"]) != rests.PLATES.get(piece["kind"], 0):
                raise stands.SettingsError(f"{file}: the {piece['kind']} of {place['id']} \"says\" {len(piece['says'])} texts, and has {rests.PLATES.get(piece['kind'], 0)} plates")
            if piece["signs"]:
                piece["signs"] = filled(f"the signs of {place['id']}", piece["signs"], SIGNS)
                # What is not said about an arm the game chooses (scripts/world/sign_tree.gd).
                piece["signs"]["arms"] = [{key: value for key, value in filled(f"an arm of {place['id']}", arm, OF_ARM).items() if value not in ("", 0.0) or key == "points"} for arm in piece["signs"]["arms"]]
                known(f"the signs of {place['id']}", [arm["arm"] for arm in piece["signs"]["arms"] if "arm" in arm])
        place["round"] = [filled(f"what is round {place['id']}", piece, ROUND) for piece in place["round"]]
        if place["cover"] not in rocks.LAYERS:
            raise stands.SettingsError(f"{file}: the place {place['id']} is covered by an unknown {place['cover']}")
        _put_where_it_lies(place)
        known(f"the place {place['id']}", [piece["kind"] for piece in place["pieces"]] + [kind for piece in place["round"] for kind in piece["kinds"]])
    for forest, some in settings["brackets"].items():
        settings["brackets"][forest] = [filled(f"the brackets of {forest}", one, BRACKETS) for one in (some if isinstance(some, list) else [some])]
        for one in settings["brackets"][forest]:
            known(f"the brackets of {forest}", [*one["kinds"], *one["glowing"]])
    return settings


def _put_where_it_lies(place):
    """Turns a [place] that "lies" at x, z, and looks so many degrees from north over east, into one of the world: from there its "from" and the "at" of its pieces are metres to the
    right and ahead, and a "way" of 0 is to the right."""
    if not place["lies"]:
        return
    x, z, look = place["lies"]
    c, s = np.cos(np.radians(look)), np.sin(np.radians(look))

    def there(at):
        right, ahead = at
        return [round(float(x + right * c + ahead * s), 3), round(float(z + right * s - ahead * c), 3)]

    place["from"] = there(place["from"])
    for piece in place["pieces"]:
        piece["at"], piece["way"] = there(piece["at"]), piece["way"] + look


class Regions(rocks.Regions):
    """As those of the rocks, with the forests that have trees: [parts] and [glades] are theirs."""

    def __init__(self, settings, layout, off_coast, parts, glades):
        super().__init__(settings, layout, off_coast)
        self.of_forest, self.glades = parts, glades
        self.border = 0.0  # a part of a forest is known by them
        self.roots = None  # those of the trees that are "feet", when build_wonders.py has measured them

    def at(self, x, z, over=False):
        found = super().at(x, z, over)
        for number, region in enumerate(self.regions.values()):
            if region["forest"] is not None and region["forest"] not in self.of_forest.maps:
                found[found == number] = -1
        return found

    def parts(self, number, land, x, z):
        region = list(self.regions.values())[number]
        if region["forest"] is None:
            return super().parts(number, land, x, z)
        return self.part_of(region["forest"], list(region["parts"]), x, z)

    def part_of(self, forest, names, x, z):
        """Which of [names], the parts of a [forest] and its glades as the settings have them, each place is in."""
        found = np.full(np.shape(x), names.index("*") if "*" in names else -1)
        numbers = self.of_forest.at(forest, x, z)
        for one, name in enumerate(names):
            if (forest, name) in self.of_forest.names:
                found[numbers == self.of_forest.number(forest, name)] = one
        for glade in self.glades.list:
            name = GLADE + glade["kind"]
            if glade["forest"] == forest and (name in names or GLADE + "*" in names):
                near = np.hypot(x - glade["x"], z - glade["z"]) < 0.62 * glade["size"]
                if "forsaken" in glade:
                    # All of it is dead, up to its uneven outline (#454).
                    around = np.flatnonzero(np.hypot(x - glade["x"], z - glade["z"]) < open_places.furthest(glade) + open_places.EDGE[2] + BY_GLADE)
                    near = around[open_places.outside_of(glade, x[around], z[around]) < DEAD_ROUND]
                found[near] = names.index(name if name in names else GLADE + "*")
            if glade["forest"] == forest and BY + glade["kind"] in names:
                near = np.flatnonzero(np.hypot(x - glade["x"], z - glade["z"]) < open_places.furthest(glade) + open_places.EDGE[2] + BY_GLADE)
                outside = open_places.outside_of(glade, x[near], z[near])
                found[near[(outside > 0.0) & (outside < BY_GLADE)]] = names.index(BY + glade["kind"])
        if FOOT in names and self.roots is not None and len(x):
            away = self.roots.away(x, z)
            found[(away > 0.0) & (away < AT_FOOT)] = names.index(FOOT)
        if (found < 0).any():
            raise stands.SettingsError(f"wonders.json: the parts of {forest} need a \"*\" for those that are not named")
        return found


class Roots:
    """Where the roots of some trees are, which one can walk between: of each kind the [outlines] as place_on_wood.gd measured them, how far they reach in ways
    that go evenly round; and of each tree the kind, where it stands, how it is turned and how wide it is."""

    def __init__(self, outlines, kind, x, z, turn, wide):
        self.outlines, self.kind, self.x, self.z, self.turn, self.wide = outlines, kind, x, z, turn, wide
        self.reach = float((outlines.max(axis=1)[kind] * wide).max())
        self.trees = cKDTree(np.column_stack([x, z]))
        ways = 2.0 * np.pi * np.arange(outlines.shape[1]) / outlines.shape[1]
        edges = []
        for outline in outlines:
            ends = np.column_stack([np.cos(ways), np.sin(ways)]) * outline[:, None]
            edges.append(np.concatenate([np.linspace(start, end, max(int(np.hypot(*(end - start)) / 0.15), 1), endpoint=False) for start, end in zip(ends, np.roll(ends, -1, axis=0))]))
        places = []
        for i in range(len(x)):
            c, s = np.cos(turn[i]), np.sin(turn[i])
            places.append(edges[kind[i]] @ np.array([[c, -s], [s, c]]) * wide[i] + (x[i], z[i]))
        self.edges = cKDTree(np.concatenate(places))

    def away(self, x, z):
        """How many metres each place is from the nearest root, about; below 0 in the tree. Beyond 30 it is inf."""
        at = np.column_stack([x, z])
        away = self.edges.query(at, distance_upper_bound=30.0)[0]
        off, tree = self.trees.query(at, k=min(3, len(self.x)), distance_upper_bound=self.reach)
        off, tree = off.reshape(len(at), -1), tree.reshape(len(at), -1)
        for one, there in zip(off.T, tree.T):
            near = np.flatnonzero(np.isfinite(one))
            which = there[near]
            way = np.arctan2(z[near] - self.z[which], x[near] - self.x[which]) + self.turn[which]
            many = self.outlines.shape[1]
            on = (way / (2.0 * np.pi) * many) % many
            first = np.floor(on).astype(int) % many
            outline = self.outlines[self.kind[which]]
            line = np.arange(len(near))
            edge = (outline[line, first] * (1.0 - on % 1.0) + outline[line, (first + 1) % many] * (on % 1.0)) * self.wide[which]
            within = near[one[near] < edge]
            away[within] = -np.abs(away[within])
        return away


def places(settings, land_at, may_stand, near=lambda x, z: True):
    """What is put down by hand, as rocks.landmarks() gives it, of what is [near]. What is only "round" something stands there when it can. A guard tree that has no
    room for itself and its ring is "left_out", and printed; and so is a resting place when one of its pieces has none."""
    found = []
    for number, place in enumerate(settings["places"]):
        x, z = place["pieces"][0]["at"]
        if not near(x, z):
            continue
        land = land_at(x, z)
        chance = np.random.default_rng([settings["seed"], 2000, place["seed"] or number])
        some, lying = [], fallen.Lying()

        def put(kind, at, way, size, high):
            about = settings["kinds"][kind]
            piece = rocks._rock(kind, about, at[0], at[1], way, size, chance, chance.uniform(0.94, 1.04), 0.15 if place["cover"] == "snowy" else 0.0, place["cover"])
            if high is not None:
                piece["high"], piece["sink"] = high, 0.0
            rocks.rest([piece], land)
            return piece

        if place["ring"]:
            ring = guards.within(x, z, place["ring"])
            taken = ~may_stand(land, *ring, guards.COVERS, False)
            tree = put(place["pieces"][0]["kind"], (x, z), np.radians(place["pieces"][0]["way"]), place["pieces"][0]["size"], 1.0)
            if tree["numbers"] is None or taken.any() or not may_stand(land, tree["circles"][:, 0], tree["circles"][:, 1], tree["wide"], False).all():
                place["left_out"] = True
                print(f"NO ROOM: the guard tree {place['id']} is left out, at {x:.0f}, {z:.0f}: "
                      + ("it is too steep there" if tree["numbers"] is None else f"a tree, a rock, a road, water or a settlement is in {taken.mean():.0%} of its ring"), flush=True)
                continue
        for piece in place["pieces"]:
            made = put(piece["kind"], piece["at"], np.radians(piece["way"]), piece["size"], 1.0)
            if made["numbers"] is None or not may_stand(land, made["circles"][:, 0], made["circles"][:, 1], made["wide"], False).all():
                why = "it is too steep there" if made["numbers"] is None else "there is a tree or a rock, or it is by a road, in water or in a settlement"
                if not place["trodden"]:
                    raise stands.SettingsError(f"wonders.json: the {piece['kind']} of {place['id']} can't stand at {piece['at']}: {why}")
                place["left_out"] = True
                print(f"NO ROOM: the resting place {place['id']} is left out, at {x:.0f}, {z:.0f}: its {piece['kind']} can't stand at {piece['at']}: {why}", flush=True)
                break
            lying.add(made["circles"], made["wide"], made["loose"], (0,), len(some))
            some.append(made)
        if place.get("left_out"):
            continue
        for how in place["round"]:
            names, weights = list(how["kinds"]), np.cumsum(list(how["kinds"].values()))
            for _ in range(chance.integers(how["count"][0], how["count"][1] + 1)):
                for _ in range(6):
                    about, turn = place["pieces"][int(chance.integers(len(place["pieces"])))], chance.uniform(0.0, 2.0 * np.pi)
                    away = chance.uniform(*how["at"])
                    low, high = how["size"]
                    made = put(names[int(np.searchsorted(weights / weights[-1], chance.random()))], (about["at"][0] + away * np.cos(turn), about["at"][1] + away * np.sin(turn)),
                               chance.uniform(0.0, 2.0 * np.pi), low * (high / low) ** (chance.random() ** 1.6), None)
                    if made["numbers"] is not None and lying.clear(made["circles"], made["wide"], made["loose"], (len(some) + 1,)) \
                            and may_stand(land, made["circles"][:, 0], made["circles"][:, 1], made["wide"], False).all():
                        lying.add(made["circles"], made["wide"], made["loose"], (len(some) + 1,), 0)
                        some.append(made)
                        break
        found.append((-1 - number, (0, 0), some))
    return found


def tries(settings, regions, wood):
    """Where brackets can grow: for each forest that has some and stands, the kind of each and its size, and OF_WOOD numbers of where to look for the bark. [wood] is of the trees,
    and then of what fell: the kinds, the number of the kind of each, and its numbers."""
    kinds, sizes, looks = [], [], []
    for number, forest in enumerate(settings["brackets"]):
        if forest not in regions.of_forest.maps:
            continue
        for more, how in enumerate(settings["brackets"][forest]):
            _tries_of(how, forest, [number, more] if more else [number], settings, regions, wood, kinds, sizes, looks)
    return kinds, np.array(sizes, np.float64), np.array(looks, np.float64).reshape(-1, OF_WOOD)


def _tries_of(how, forest, number, settings, regions, wood, kinds, sizes, looks):
    names = list(how["parts"])
    for is_fallen, (names_of_wood, kind, numbers) in enumerate(wood):
        may = np.flatnonzero(np.isin(np.array(names_of_wood)[kind], how["fallen" if is_fallen else "trees"]))
        x, z = numbers[may, 0], numbers[may, 2]
        inside = rocks.inside_outline(x, z, regions.features[forest]["outline"]) > -200.0
        may, x, z = may[inside], x[inside], z[inside]
        share = np.array([how["parts"][name] for name in names], np.float64).reshape(-1, 2)[regions.part_of(forest, names, x, z)]
        own = np.column_stack([np.rint(x * 100.0), np.rint(z * 100.0)]).astype(np.int64) & 0xFFFFFFFF
        # On what fell there is more of it.
        chosen = fallen._chances(own, [settings["seed"], 3000, *number, is_fallen]) < share[:, 0] * (1.6 if is_fallen else 1.0)
        for tree, glows in zip(may[chosen], (fallen._chances(own, [settings["seed"], 3001, *number, is_fallen]) < share[:, 1])[chosen]):
            # By where it stands, and not by which number it has: that changes when another forest gets its trees.
            draw = np.random.default_rng([settings["seed"], 3002, *number, is_fallen, *(int(round(float(numbers[tree, i]) * 100.0)) & 0xFFFFFFFF for i in (0, 2))])
            some = how["glowing"] if glows else how["kinds"]
            weights = np.cumsum(list(some.values()))
            side, at = draw.uniform(0.0, 2.0 * np.pi), draw.uniform(*how["high"])
            for _ in range(draw.integers(how["count"][0], how["count"][1] + 1)):
                turn, up = side + 0.45 * draw.normal(), 0.0
                to, y = np.array([numbers[tree, 0], numbers[tree, 2]]), numbers[tree, 1] + at
                if is_fallen:
                    name = names_of_wood[kind[tree]]
                    if name in settings["courses"]:
                        to, y, turn = _along_course(numbers[tree], settings["courses"][name], draw)
                    else:
                        to, y, turn = _along(numbers[tree], settings["wood"][name], draw, turn, at)
                if how["top"]:
                    # From above, a little to one side.
                    up = np.cos(0.5 * np.clip(draw.normal(), -1.3, 1.3))
                aside = np.sqrt(1.0 - up * up)
                kinds.append(list(some)[int(np.searchsorted(weights / weights[-1], draw.random()))])
                low, high = how["size"]
                sizes.append(low * (high / low) ** draw.random())
                looks.append([is_fallen, tree, to[0], y, to[1], aside * np.cos(turn), up, aside * np.sin(turn), how["from"], draw.random()])
                # The next one is higher up, or begins again below.
                at += draw.uniform(0.22, 0.5)
                if at > how["high"][1]:
                    at = how["high"][0] + draw.uniform(0.0, 0.3)


def in_world(numbers, places):
    """Where [places] of something that lies there, by those [numbers], are in the world."""
    x, y, z, w = numbers[4:8]
    axes = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    return places @ axes.T * numbers[3] + numbers[:3]


def _along_course(numbers, course, draw):
    """As _along(), in a long trunk that is not straight."""
    course = course[course[:, 2] > course[:, 1]]
    x = draw.uniform(0.06, 0.92) * course[-1, 0]
    start, end, top = (np.interp(x, course[:, 0], course[:, one]) for one in (1, 2, 3))
    (at_x, y, at_z), here, further = in_world(numbers, np.array([[x, max(0.55 * top, 0.3), 0.5 * (start + end)], [x, 0.0, 0.0], [x + 1.0, 0.0, 0.0]]))
    ahead = further - here
    side = 0.5 if draw.random() < 0.5 else -0.5
    return np.array([at_x, at_z]), y, np.arctan2(ahead[2], ahead[0]) + side * np.pi + 0.12 * draw.normal()


def _along(numbers, about, draw, turn, at):
    """A place in the middle of a trunk that lies there, or of one that still stands, and the side of it to look from."""
    to = np.array([numbers[0], numbers[2]])
    if about["stands"] or about["long"] == [0.0, 0.0]:
        return to, numbers[1] + min(at, 0.55 * about["wide"] * numbers[3] if not about["stands"] else at), turn
    x, y, z, w = numbers[4:8]
    ahead = np.array([1.0 - 2.0 * (y * y + z * z), 2.0 * (x * y + z * w), 2.0 * (x * z - y * w)])
    start, end = np.array(about["long"]) * numbers[3]
    along = start + (end - start) * draw.uniform(0.1, 0.75)
    across = np.arctan2(ahead[2], ahead[0]) + (0.5 if draw.random() < 0.5 else -0.5) * np.pi
    return to + along * ahead[[0, 2]], numbers[1] + along * ahead[1] + 0.45 * about["wide"] * numbers[3], across + 0.12 * draw.normal()


def on_wood(kinds, sizes, found, settings, chances):
    """The numbers of the brackets of those [kinds] and [sizes], for the places [found] on the bark: x, y, z and the way it faces, three numbers more."""
    numbers = []
    for size, one, chance in zip(sizes, found, chances):
        # On top of a trunk it points any way.
        out = np.array([one[3], 0.0, one[5]]) if abs(one[4]) < ASIDE else np.array([np.cos(40.0 * chance), 0.0, np.sin(40.0 * chance)])
        out /= np.linalg.norm(out)
        up = np.array([0.0, 1.0, 0.0])
        axes = np.column_stack([np.cross(up, out), up, out])
        numbers.append([*one[:3], size, *fallen._quaternion(axes), 1.0, 0.88 + 0.2 * chance, 0.0, rocks._packed(0.0, 0.0, 0.0)])
    return np.array(numbers, np.float64).reshape(-1, rocks.NUMBERS)

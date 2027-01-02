"""How a town is laid out (#497; docs/design/towns.md, "How a town is laid out"): what data/world/towns/<settlement>.json says of it, beside its houses, and how much land each of those takes with the plot of
data/plots/ round it. The farmland leaves that land to the town, the regions paint its streets, build_towns.py puts its houses there, and walk_towns.gd walks it.

    {"streets": [{"id": "the_road", "line": [[x, z], ...], "width": 4.4, "surface": "earth"}],     # the line is bent through those places, and wavers
     "houses": [{"house": "hobday", "at": [x, z], "faces": 61}],                                     # with the plot of that name round it, or of its "plot", if there is one; "on" as below
     "plots": [{"id": "museum", "plot": "beehive_museum", "at": [x, z], "faces": 180}],              # one of data/plots/ that has no house; "at" is its middle, and x east and z south when it faces 180. With "on": the id of a piece of "free" land, it lies on that
     "greens": [{"id": "green", "around": [[x, z], ...]}],                                           # common land, which geese keep short
     "free": [{"id": "museum", "around": [[x, z], ...]}],                                            # land that is kept for what comes later
     "ditches": [{"id": "the_drain", "line": [[x, z], ...], "wide": 4.6, "deep": 0.7}],               # dug into the ground; so is a place where beasts drink, which is short and wide
     "bridges": [{"from": [x, z], "to": [x, z]}],                                                    # for who walks
     "decks": [{"line": [[x, z], ...], "wide": 1.8}],                                                 # over a lake, as high over it as DECK: each as in a plot, with what stands on them (planks())
     "things": [], "edges": [], "paths": [], "ground": [], "patches": [], "trees": [],                            # what belongs to nobody, each as in a plot (tools/plots/), but where it is in the world
     "places": [{"id": "honeywell_green", "name": "...", "at": [x, z], "looks": 40}]}                # where one can start, for the walk; "looks" is in degrees from north over east

What belongs to nobody has "dice" too, as in a plot, and a deck (town_dice.py). A street, a green, a house or a plot can have those of before #607, for what was made of it then.
"""

import json
import os

import numpy as np

import town_dice
from stands import SettingsError

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
PLOTS = os.path.join(REPO, "data", "plots")
# What a street can be made of: a ground of data/world/ground_causes.json, "roads", and how much of it one sees (paint.py).
SURFACES = ("earth", "trail", "track")
COMMON = ("things", "edges", "paths", "ground", "patches", "trees")  # as in a plot
DECK = 0.55  # metres that the planks of a town are over its lake
ON_DECK = 3.6  # and how near the middle of one a thing is that belongs to them: it stands there, or is moored
KEYS = {"_comment", "houses", "plots", "streets", "greens", "free", "ditches", "bridges", "places", "decks", *COMMON}
NEEDS = {"streets": {"id", "line", "width", "surface"}, "greens": {"id", "around"}, "free": {"id", "around"}, "plots": {"id", "plot", "at", "faces"}, "ditches": {"id", "line", "wide", "deep"}, "bridges": {"from", "to"}, "places": {"id", "name", "at", "looks"}}
MAY = {"streets": {"dice"}, "greens": {"dice"}, "plots": {"on", "dice"}}  # and what it can have beside that
STEP = 1.0  # metres between two places of a street's line
WAVERS = 0.35  # metres that it is off a smooth line, at most
FADES = 9.0  # over how many metres the ground beyond the town becomes that of the land
CELL = 0.5  # metres, of the map of a plot
ROUND_THING = 0.9  # metres round what stands on a plot that go with it
OVER_A_CART = 2.6  # from so high on a line of washing takes no land, only its two posts do: it can hang over a lane
BESIDE = 1.4  # metres beside a street that go with it
LOW = {"hoops", "string", "rope", "parts", "limed"}  # edges of a plot that one steps over: those that don't stop anybody in KINDS (tools/plots/plot_edges.gd)
YARD = 250.0  # square metres that are more than a kitchen garden
JOINS = 0.8  # metres between the ends of two pieces of such an edge that are one
GAP = 7.0  # what is closed in between plots and streets by less than twice this is the town's too
SQUARE = 44.0  # metres on a side of the pieces in which the common land is built
PIECE = 26.0  # metres of a street at most in one of those
IN_OTHER = 6.0  # square metres that two pieces of land may share: where a gate is on the street, or two hedges are one
APPROACH = 30.0  # metres from a gate at which the nearest street is still the one that leads to it
MOWN = 0.62  # how high the grass of a green is, against what it is elsewhere
BANK = 2.6  # metres over which the bank of a ditch goes down, where it is wide enough
RIM = (2.0, 5.5)  # and so is a strip round all of it, so many metres wide


def _is_place(value):
    return isinstance(value, list) and len(value) == 2 and all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in value)


def check(name, about):
    """Says what is wrong with a town's file, except with its houses (towns.py)."""
    if set(about) - KEYS:
        raise SettingsError(f"{name} has {', '.join(sorted(set(about) - KEYS))}; it can have {', '.join(sorted(KEYS))}")
    for key, needs in NEEDS.items():
        known = set()
        for one in about.get(key, []):
            one = {name_: value for name_, value in one.items() if name_ != "_comment"} if isinstance(one, dict) else {}
            what = f"{name}: \"{key}\": {one.get('id', one)}"
            if set(one) - MAY.get(key, set()) != needs:
                raise SettingsError(f"{what} needs {', '.join(sorted(needs))}, and nothing else")
            for at in ("at", "from", "to"):
                if at in one and not _is_place(one[at]):
                    raise SettingsError(f"{what}: \"{at}\" is x and z")
            for line, least in (("line", 2), ("around", 3)):
                if line in one and not (isinstance(one[line], list) and len(one[line]) >= least and all(map(_is_place, one[line]))):
                    raise SettingsError(f"{what}: \"{line}\" is a list of at least {least} places, each x and z")
            if one.get("surface", SURFACES[0]) not in SURFACES or not 0.5 <= one.get("width", 1.0) <= 12.0:
                raise SettingsError(f"{what}: a street is 0.5 to 12 metres wide, of {', '.join(SURFACES)}")
            if key == "ditches" and not (2.5 <= one["wide"] <= 16.0 and 0.1 <= one["deep"] <= 1.2):
                raise SettingsError(f"{what}: a ditch is 2.5 to 16 metres wide and 0.1 to 1.2 deep")
            if "on" in one and one["on"] not in [free.get("id") for free in about.get("free", [])]:
                raise SettingsError(f"{what}: \"on\" is the id of a piece of \"free\" land")
            if "id" in one:
                if one["id"] in known:
                    raise SettingsError(f"{what} is there twice")
                known.add(one["id"])
    for key in (*COMMON, "decks"):
        for one in about.get(key, []):
            places = [one.get("at")] if isinstance(one, dict) and "at" in one else one.get("line", one.get("around")) if isinstance(one, dict) else None
            if not places or not all(map(_is_place, places)):
                raise SettingsError(f"{name}: \"{key}\": {one} has no \"at\", \"line\" or \"around\" of x and z")
    for problem in town_dice.wrong_in(about):
        raise SettingsError(f"{name}: {problem}")


def street(one, seed=0):
    """The line of a street of the settings: [x, z, width] each metre. It is bent through its places; between them it wavers, and it is nowhere quite as wide as elsewhere, as feet and wheels make it."""
    through = np.array(one["line"], float)
    ends = np.vstack([2 * through[0] - through[1], through, 2 * through[-1] - through[-2]])
    line = [through[0]]
    for i in range(1, len(ends) - 2):
        a, b, c, d = ends[i - 1:i + 3]
        # Centripetal: it makes no loops where two places are close together.
        t = np.cumsum([0.0, *(np.sqrt(max(np.hypot(*(q - p)), 1e-6)) for p, q in ((a, b), (b, c), (c, d)))])
        for s in np.linspace(t[1], t[2], max(int(np.hypot(*(c - b)) / 0.5), 1) + 1)[1:]:
            ab, bc, cd = (a * (t[1] - s) + b * (s - t[0])) / (t[1] - t[0]), (b * (t[2] - s) + c * (s - t[1])) / (t[2] - t[1]), (c * (t[3] - s) + d * (s - t[2])) / (t[3] - t[2])
            abc, bcd = (ab * (t[2] - s) + bc * (s - t[0])) / (t[2] - t[0]), (bc * (t[3] - s) + cd * (s - t[1])) / (t[3] - t[1])
            line.append((abc * (t[2] - s) + bcd * (s - t[1])) / (t[2] - t[1]))
    line = np.array(line)
    along = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(line, axis=0).T))])
    at = np.linspace(0.0, along[-1], max(int(round(along[-1] / STEP)), 1) + 1)
    line = np.column_stack([np.interp(at, along, line[:, 0]), np.interp(at, along, line[:, 1])])
    way = np.gradient(line, axis=0)
    aside = np.column_stack([-way[:, 1], way[:, 0]]) / np.maximum(np.hypot(*way.T), 1e-9)[:, None]
    chance = np.random.default_rng([seed, sum(map(ord, one["id"]))]).uniform(0, 2 * np.pi, 4)
    waver = 0.6 * np.sin(at / 3.1 + chance[0]) + 0.4 * np.sin(at / 1.7 + chance[1])
    waver *= WAVERS * np.minimum(1.0, np.minimum(at, at[-1] - at) / 4.0)
    wide = one["width"] * (1.0 + 0.09 * np.sin(at / 5.3 + chance[2]) + 0.06 * np.sin(at / 2.3 + chance[3]))
    return np.column_stack([line + aside * waver[:, None], wide])


def filled(outline, x, z):
    """Which places are in a polygon."""
    found = np.zeros(np.shape(x), bool)
    outline = np.asarray(outline, float)
    for (ax, az), (bx, bz) in zip(outline, np.roll(outline, -1, axis=0)):
        crosses = (az > z) != (bz > z)
        found ^= crosses & (x < ax + (bx - ax) * (z - az) / np.where(crosses, bz - az, 1.0))
    return found


def kept_free(folder):
    """[(the town, the id, the outline)] of all the land that the towns of that folder keep "free" for what comes later: no tree of the open land grows there either (build_groves.py)."""
    found = []
    for name in sorted(os.listdir(folder)) if os.path.isdir(folder) else []:
        if name.endswith(".json"):
            with open(os.path.join(folder, name), encoding="utf-8") as f:
                try:
                    about = json.load(f)
                except ValueError as error:
                    raise SettingsError(f"{name}: {error}") from error
            check(name, about)
            found += [(name[:-5], one["id"], one["around"]) for one in about.get("free", [])]
    return found


def near_line(line, x, z, half, closed=False):
    """Which places are at most [half] metres from a line; that can differ along it."""
    line = np.asarray(line, float)[:, :2]
    halves = np.broadcast_to(np.asarray(half, float), len(line))
    found = np.zeros(np.shape(x), bool)
    # A road can go over the whole continent, and the places are those of one town.
    low, high = (x.min(), z.min()), (x.max(), z.max())
    for i in range(len(line) if closed else len(line) - 1):
        a, b = line[i], line[(i + 1) % len(line)]
        most = max(halves[i], halves[(i + 1) % len(line)])
        if max(a[0], b[0]) + most < low[0] or min(a[0], b[0]) - most > high[0] or max(a[1], b[1]) + most < low[1] or min(a[1], b[1]) - most > high[1]:
            continue
        close = (x >= min(a[0], b[0]) - most) & (x <= max(a[0], b[0]) + most) & (z >= min(a[1], b[1]) - most) & (z <= max(a[1], b[1]) + most)
        if close.any():
            way, px, pz = b - a, x[close] - a[0], z[close] - a[1]
            share = np.clip((px * way[0] + pz * way[1]) / max(way @ way, 1e-9), 0.0, 1.0)
            found[close] |= np.hypot(px - share * way[0], pz - share * way[1]) <= most
    return found


def _shapes(of, one):
    """What a part of a plot takes of the land: each a line or a place, how far round it, and whether all within it goes with it."""
    if of == "land":
        yield np.array(one["around"] + one["around"][:1], float), 0.6, True
    elif "around" in one:
        yield np.array(one["around"], float), 0.0, True
    elif "line" in one:
        line = np.array(one["line"], float)
        wide = one.get("wide", 0.0)
        yield line, 0.6 if of == "edge" else max(wide if isinstance(wide, list) else [wide]) / 2, bool(one.get("closed", False))
        if one.get("closed", False):
            yield line[[-1, 0]], 0.6, False
    elif "groups" in one:
        for group in one["groups"]:
            yield np.array([group["at"][:2]], float), one.get("apart", 1.0) * np.sqrt(group["count"]) / 2 + ROUND_THING, False
    elif "at" in one:
        at, how = np.array(one["at"][:2], float), one.get("how", {})
        faces = np.radians(one.get("faces", 0.0))
        if isinstance(one.get("size"), list):
            turn, half = np.radians(one.get("turn", 0.0)), np.array(one["size"]) / 2
            round_ = np.linspace(0.0, 2 * np.pi, 20, endpoint=False)
            x, z = half[0] * np.cos(round_), half[1] * np.sin(round_)
            yield at + np.column_stack([x * np.cos(turn) - z * np.sin(turn), x * np.sin(turn) + z * np.cos(turn)]), 0.3, True
        elif one.get("thing") == "washing" and how.get("high", 0.0) >= OVER_A_CART:
            for side in (-0.5, 0.5):
                yield (at + np.array([np.cos(faces), -np.sin(faces)]) * side * how.get("long", 4.2))[None], 0.3, False
        elif one.get("thing") == "pond" and how.get("brook", False):
            # A bay of a brook that runs behind it: only the half on this side is land of the plot.
            turns = np.linspace(0.0, np.pi, 12)
            x, z = np.cos(turns) * how["wide"] / 2, np.sin(turns) * how["deep"] / 2
            yield at + np.column_stack([x * np.cos(faces) + z * np.sin(faces), z * np.cos(faces) - x * np.sin(faces)]), 0.3, True
        else:
            yield at[None], 1.5 if of == "trees" else max(how.get("long", 0.0), how.get("wide", 0.0), 4.4 if one.get("thing") == "cart" else 0.0) / 2 + ROUND_THING, False


class Plot:
    """The land of the plot [id], seen from its house: x to the right as seen from before the front door, z to the front. [land] is a map of it, from the place [first] on, each CELL."""

    def __init__(self, id, folder=PLOTS):
        with open(os.path.join(folder, f"{id}.json"), encoding="utf-8") as f:
            about = json.load(f)
        self.id, self.about = id, about
        shapes = [shape for one in ([about["land"]] if "land" in about else []) for shape in _shapes("land", one)]
        # With a "land" of its own it is that, whatever stands round it: a rail may go on to the fence of the field.
        shapes += [shape for of in ("decks", *([] if "land" in about else ["edge"]), "ground", "patches", "things", "beds", "trees") for one in about.get(of, []) for shape in _shapes(of, one)]
        points = np.concatenate([[[-9.0, -9.0], [9.0, 9.0]], *(line for line, *_ in shapes)])
        self.first = np.floor(points.min(axis=0) - 5.0)
        wide, deep = np.ceil((points.max(axis=0) + 5.0 - self.first) / CELL).astype(int)
        x, z = np.meshgrid(self.first[0] + (np.arange(wide) + 0.5) * CELL, self.first[1] + (np.arange(deep) + 0.5) * CELL)
        land = np.zeros(x.shape, bool)
        for line, half, is_closed in shapes:
            land |= near_line(line, x, z, half) if len(line) > 1 else np.hypot(x - line[0, 0], z - line[0, 1]) <= half
            if is_closed:
                land |= filled(line, x, z)
        self.x, self.z, self.land = x, z, land
        self.gates = [np.array(gate["at"], float) for one in about.get("edge", []) for gate in one.get("gates", [])]
        self.stands = {name: np.array(at[:2], float) for name, at in about.get("stands", {}).items()}

    def places(self):
        """The places of its land, x and z."""
        return np.column_stack([self.x[self.land], self.z[self.land]])


class Plan:
    """The town [id], as its file says. [place_of] makes of "at" and "faces" what turns places of a house into those of the world (towns.Place)."""

    def __init__(self, id, about, place_of, plots=PLOTS):
        self.id, self.about = id, town_dice.numbered(about)
        self.streets = [{**one, "line": street(one)} for one in about.get("streets", [])]
        self.ditches = [{**one, "line": street({**one, "width": one["wide"]})} for one in about.get("ditches", [])]
        self.greens, self.free = about.get("greens", []), about.get("free", [])
        self.places = [(one, place_of(one["at"], one["faces"])) for one in about.get("houses", [])]
        self.plots = {}
        for one, _ in self.places:
            name = one.get("plot", one["house"])
            if os.path.exists(os.path.join(plots, f"{name}.json")):
                self.plots[one.get("id", one["house"])] = Plot(name, plots)
        # Of each plot, with a house or without one: its id and where it lies.
        self.on = {(one.get("id", one.get("house")), one["on"]) for kind in ("plots", "houses") for one in about.get(kind, []) if "on" in one}  # which plot lies on which free land
        self.lots = [(one.get("id", one["house"]), place) for one, place in self.places if one.get("id", one["house"]) in self.plots]
        for one in about.get("plots", []):
            if one["id"] in {house.get("id", house["house"]) for house, _ in self.places}:
                raise SettingsError(f"{id}: \"plots\": {one['id']} is a house too")
            if not os.path.exists(os.path.join(plots, f"{one['plot']}.json")):
                raise SettingsError(f"{id}: \"plots\": there is no plot {one['plot']} in {plots}")
            self.plots[one["id"]] = Plot(one["plot"], plots)
            self.lots.append((one["id"], place_of(one["at"], one["faces"])))

    def is_laid_out(self):
        """Whether this is more than some houses in a field."""
        return bool(self.streets)

    def approaches(self):
        """What people have trodden between the gate of each plot and the nearest street, where that does not pass it: {the id of the plot: a line of x and z, a little bent}."""
        found = {}
        for id, place in self.lots:
            plot = self.plots[id]
            if "gate" not in plot.stands or not self.streets:
                continue
            gate = place.out(plot.stands["gate"])
            points = np.concatenate([street["line"] for street in self.streets])
            nearest = points[np.argmin(np.hypot(*(points[:, :2] - gate).T))]
            way = nearest[:2] - gate
            far = float(np.hypot(*way))
            if nearest[2] / 2 < far < APPROACH:
                aside = np.array([-way[1], way[0]]) * (0.16 if (gate[0] * 7.3 + gate[1] * 3.1) % 2.0 < 1.0 else -0.13)
                found[id] = np.array([gate + share * way + aside * np.sin(np.pi * share ** 0.8) for share in np.linspace(0.0, 1.0, max(int(far / 1.2), 2) + 1)])
        return found

    def rings(self):
        """What goes all round a yard, so that no beast gets in or out: lines of x and z. Pieces that begin where another ends are one, and what is only round a bed of cabbages is none."""
        found = []
        for id, place in self.lots:
            lines = []
            for one in self.plots[id].about.get("edge", []):
                if one["kind"] not in LOW:
                    lines.append(np.array(one["line"] + (one["line"][:1] if one.get("closed") else []), float))
            while lines:
                line = lines.pop()
                while np.hypot(*(line[0] - line[-1])) > JOINS:
                    after = next((i for i, other in enumerate(lines) if min(np.hypot(*(other[end] - line[-1])) for end in (0, -1)) <= JOINS), None)
                    if after is None:
                        break
                    other = lines.pop(after)
                    line = np.vstack([line, other if np.hypot(*(other[0] - line[-1])) <= JOINS else other[::-1]])
                x, z = line.T
                if np.hypot(*(line[0] - line[-1])) <= JOINS and abs(x @ np.roll(z, 1) - z @ np.roll(x, 1)) / 2 > YARD:
                    found.append(place.out(line))
        return found

    def dug(self, x, z):
        """How much lower the ground of each of those places is made for the ditches, 0 or less: a bank goes down over BANK metres, and a ditch that is narrower than two of those has no flat bottom. It is
        nowhere as deep as elsewhere, and its ends come up."""
        found = np.zeros(np.shape(x))
        for one in self.ditches:
            line, half = one["line"], one["wide"] / 2
            along = np.arange(len(line)) * STEP
            waves = sum(map(ord, one["id"]))
            for i, (px, pz, wide) in enumerate(line):
                ends = np.clip((min(along[i], along[-1] - along[i]) + 1.0) / 3.0, 0.0, 1.0)
                down = np.clip((wide / 2 - np.hypot(x - px, z - pz)) / min(half, BANK), 0.0, 1.0)
                deep = one["deep"] * ends * (1.0 + 0.16 * np.sin(along[i] / 4.1 + waves) + 0.1 * np.sin(along[i] / 1.9))
                found = np.minimum(found, -deep * down * down * (3.0 - 2.0 * down))
        return found

    def map_of(self, places, x0, z0, count, cell):
        """Which squares of a map have one of those places."""
        found = np.zeros((count, count), bool)
        at = np.floor((places - (x0, z0)) / cell).astype(int)
        at = at[((at >= 0) & (at < count)).all(axis=1)]
        found[at[:, 1], at[:, 0]] = True
        return found

    def taken(self, x, z):
        """{what: which of those places it takes}: each plot, "streets", and each green and piece of free land. [x] and [z] are of a map whose squares are all as large."""
        cell, found = float(x[0, 1] - x[0, 0]), {}
        for id, place in self.lots:
            # Each place of the plot's own map, a few times, so that none of the other is missed between them.
            own = self.plots[id].places()
            own = np.concatenate([own + (a, b) for a in (-0.17, 0.17) for b in (-0.17, 0.17)])
            found[id] = self.map_of(place.out(own), x[0, 0] - cell / 2, z[0, 0] - cell / 2, x.shape[0], cell)
        streets = np.zeros(x.shape, bool)
        for one in self.streets:
            streets |= near_line(one["line"], x, z, one["line"][:, 2] / 2)
        found["streets"] = streets
        for one in self.greens + self.free:
            found[one["id"]] = filled(one["around"], x, z)
        return found

    def land(self, x, z, noise):
        """Which of those places are the town's: its plots, streets and greens, what they close in, and a strip round them, by the [noise] (0 to 1) wider or narrower."""
        from scipy import ndimage

        cell = float(x[0, 1] - x[0, 0])
        mine = np.zeros(x.shape, bool)
        for what, there in self.taken(x, z).items():
            mine |= ndimage.distance_transform_edt(~there) * cell <= BESIDE if what == "streets" and there.any() else there
        near = ndimage.distance_transform_edt(~mine) * cell <= GAP
        mine |= ndimage.distance_transform_edt(near) * cell > GAP
        mine = ndimage.binary_fill_holes(mine)
        return ndimage.distance_transform_edt(~mine) * cell <= RIM[0] + (RIM[1] - RIM[0]) * noise

    def kept(self, x, z, noise):
        """How much each of those places is the town's, 0 to 1: less and less over some metres beyond its edge. For the ground, which is painted by it."""
        from scipy import ndimage

        return np.clip(1.0 - ndimage.distance_transform_edt(~self.land(x, z, noise)) * float(x[0, 1] - x[0, 0]) / FADES, 0.0, 1.0).astype("<f4")

    def planks(self):
        """The decks of the town over its lake, with what stands on them or is moored to them, as one plot that is as high as they are: (its name, where its middle is, the plot seen from there), or None."""
        decks = self.about.get("decks", [])
        if not decks:
            return None
        middle = np.round(np.mean(np.concatenate([np.array(one["line"], float) for one in decks]), axis=0))

        def here(places):
            return np.round(np.asarray(places, float) - middle, 3).tolist()

        name = f"{self.id}_planks"
        plot = {"household": f"{self.id}_common", "town": self.id, "tidy": 0.2, "decks": [{"up": 0.0, **one, "line": here(one["line"])} for one in decks],
                "things": [{**one, "at": here(one["at"])} for one in self.about.get("things", []) if self.is_on_deck(one)]}
        return name, middle, plot

    def is_on_deck(self, thing):
        return any(near_line(one["line"], *np.array(thing["at"], float)[:, None], ON_DECK)[0] for one in self.about.get("decks", []))

    def commons(self):
        """The common land as plots without a house, for tools/plots/plot_builder.gd: [(its name, where its middle is, the plot seen from there)]. The narrow lanes are among it, because on the map of the
        ground, which has a place every 2 m, they would be blurs. Each is named by its square of the world, so that none has another name when something comes to stand in a square that had nothing (#607)."""
        pieces = {}

        def add(key, one, at):
            pieces.setdefault(tuple(np.floor(np.asarray(at, float) / SQUARE).astype(int)), {}).setdefault(key, []).append(one)

        for one in self.streets:
            line, wide = one["line"][:, :2], one["width"]
            parts = max(int(np.ceil((len(line) - 1) * STEP / PIECE)), 1)
            for i, part in enumerate(np.array_split(np.arange(len(line) - 1), parts)):
                some = line[part[0]:part[-1] + 2]
                path = {"of": "worn", "line": some, "wide": wide * 0.8, "much": 0.9 if wide < 2.0 else 0.55,
                        "dice": one["dice"][i] if i < len(one.get("dice", [])) else town_dice.by(f"street {one['id']} {i}")}
                if wide > 2.5:
                    path["ruts"] = 1.36
                add("paths", path, some[len(some) // 2])
        dice = {one.get("id", one.get("house")): one["dice"] for key in ("houses", "plots") for one in self.about.get(key, []) if "dice" in one}
        for id, line in self.approaches().items():
            add("paths", {"of": "worn", "line": line, "wide": 1.0, "much": 0.85, "dice": dice.get(id, town_dice.by(f"approach {id}"))}, line[len(line) // 2])
        for one in self.greens:
            add("ground", {"around": one["around"], "grass": MOWN, "wild": 1.4, "dice": one.get("dice", town_dice.by(f"green {one['id']}"))}, np.mean(one["around"], axis=0))
        for key in COMMON:
            for one in self.about.get(key, []):
                if key == "things" and self.is_on_deck(one):
                    continue
                add(key, one, one["at"] if "at" in one else np.mean(one.get("line", one.get("around")), axis=0))

        found = []
        for square, plot in sorted(pieces.items()):
            middle = (np.array(square) + 0.5) * SQUARE

            def here(places):
                return np.round(np.asarray(places, float) - middle, 3).tolist()

            name = f"{self.id}_common_{square[0]}_{square[1]}"
            moved = {key: [{**one, **{of: here(one[of]) for of in ("at", "line", "around") if of in one}} for one in some] for key, some in plot.items()}
            found.append((name, middle, {"household": f"{self.id}_common", "town": self.id, "tidy": 0.2, "edge": moved.pop("edges", []), **moved}))
        return found

    def in_the_way(self, houses, trees, rocks, roads, water, fields):
        """What is in what, in words, each once: of what is laid out here, with what else is there. [houses]: the outlines of each, by its id; [trees] and [rocks]: x, z and how wide each is; [roads] and
        [water]: lines of x, z and width; [fields] says of places whether a field is there."""
        points = np.concatenate([place.out(self.plots[id].places()) for id, place in self.lots] + [one["line"][:, :2] for one in self.streets])
        low = np.floor(points.min(axis=0)) - 4.0
        count = int(np.ceil((points.max(axis=0) + 4.0 - low).max() / CELL))
        x, z = np.meshgrid(low[0] + (np.arange(count) + 0.5) * CELL, low[1] + (np.arange(count) + 0.5) * CELL)
        taken, found = self.taken(x, z), []
        open_ = {one["id"] for one in self.greens}
        ids = [id for id in taken if id not in open_]

        def say(what, other, there, most):
            if there.sum() * CELL ** 2 > most:
                row, column = np.argwhere(there)[there.sum() // 2]
                found.append(f"{what} and {other} are in each other for {there.sum() * CELL ** 2:.1f} square metres, at {x[row, column]:.1f}, {z[row, column]:.1f}")

        for i, id in enumerate(ids):
            for other in ids[:i]:
                if (id, other) in self.on or (other, id) in self.on:
                    continue
                say(id if id == "streets" else f"the land of {id}", other if other == "streets" else f"that of {other}", taken[id] & taken[other], IN_OTHER)
        wet = np.zeros(x.shape, bool)
        for line in water:
            wet |= near_line(line, x, z, line[:, 2] / 2)
        road = np.zeros(x.shape, bool)
        for line in roads:
            road |= near_line(line, x, z, line[:, 2] / 2)
        field = fields(x, z)
        for id in ids:
            if id != "streets":
                say(id, "the water", taken[id] & wet, 0.5)
                say(id, "a road", taken[id] & road, IN_OTHER)
            say(id, "a field", taken[id] & field, IN_OTHER)
        built = np.zeros(x.shape, bool)
        ditch = np.zeros(x.shape, bool)
        for one in self.ditches:
            ditch |= near_line(one["line"], x, z, one["line"][:, 2] / 2)
        say("a ditch", "the streets", ditch & taken["streets"], IN_OTHER)
        for id, outlines in houses.items():
            mine = np.logical_or.reduce([filled(outline, x, z) for outline in outlines])
            say(f"the house {id}", "the streets", mine & taken["streets"], 0.0)
            say(f"the house {id}", "a ditch", mine & ditch, 0.0)
            built |= mine
        solid = np.logical_or.reduce([taken[id] for id in ids])

        def at(point):
            column, row = np.floor((np.asarray(point, float) - low) / CELL).astype(int)
            return (row, column) if 0 <= row < count and 0 <= column < count else None

        for what, points in (("a tree", trees), ("a rock", rocks)):
            for px, pz, _ in points:
                if at((px, pz)) and solid[at((px, pz))]:
                    found.append(f"{what} stands at {px:.1f}, {pz:.1f}, in {next(id for id in ids if taken[id][at((px, pz))])}")
        for key, room in (("trees", 0.7), ("things", 0.6)):
            for one in self.about.get(key, []):
                px, pz = one["at"]
                near = np.hypot(x - px, z - pz) < room
                for name, there in (("on a street", taken["streets"]), ("in a house", built), ("in the water", wet), ("in a field", field), ("in a garden", np.logical_or.reduce([taken[id] for id in ids if id != "streets"]))):
                    if (near & there).any():
                        found.append(f"the {one.get('tree', one.get('thing'))} at {px}, {pz} stands {name}")
        return found

    def ends(self):
        """Where its streets end: there the footpaths begin."""
        return np.array([one["line"][end, :2] for one in self.streets for end in (0, -1)]).reshape(-1, 2)

"""The magical trees of a forest (#455; docs/design/world-building.md, "The magical trees"), for build_trees.py. It needs scipy.

They come after all else, when the wood has its borders, its forsaken places and its lakes, and nothing moves for them. data/world/forests.json says of a forest, under "magical", what rarities.py
reads under "rare", and beside that:

- "one_way": those of a group look the same way, about, as if they were going somewhere together;
- "over_ways": for a tree that one walks through: it stands over one of the ways into a glade (glades.py), so many metres outside that, and faces along it. One looks for a place where both its trunks fit
  between those that are there, and where the way goes on before and behind it;
- "stones": what lies in a row on both sides of that way: the "kinds" of boulders, their "size", how far one is from the next ("step"), how far from the middle of the way ("off"), how far they
  go on from the tree into the wood and towards the glade ("run"), and which share of them is "gone".

- "round": the id of a tree with a name, which can be of another kind: one of the groups stands round that.

A tree with a name whose kind is one of these, or that has such a group round it, is put down here too, before the others.
"""

import numpy as np
from scipy.spatial import cKDTree

import fallen
import forsaken
import glades
import hollows
import rarities
import stands

MAGICAL = {**rarities.RARE, "over_ways": [], "stones": {}, "round": ""}
STONES = {"kinds": None, "size": None, "step": None, "off": None, "run": None, "gone": 0.0}
FEET = 5.4  # metres round an old tree that becomes a striderwood in which there is no water, no road and no settlement: so far its roots reach
TRUNK = 1.95  # metres from the middle of a gate to each of its trunks, for one of size 1, and how much ground a trunk needs round it
ROOM = 0.95
WAY = (1.15, 7.5)  # metres to both sides of the way that are free, and how far before and behind the gate
UNEVEN = 0.4  # metres that one trunk can stand higher than the other
TRIES = 14  # places that are looked at in each way into a glade
LIFTS = 6.0  # metres from its middle within which there is no old trunk, for there its own crown begins
NAMED_WITHIN = 200.0  # metres from where one with a name was put to the nearest way that has room for it


def check(settings, filled):
    rarities.check(settings, filled, "magical", MAGICAL)
    for name, forest in settings["forests"].items():
        for id, how in forest["magical"].items():
            what = f"the magical {id} of {name}"
            if how["stones"]:
                how["stones"] = filled(f"the stones of {what}", how["stones"], STONES)
            if how["over_ways"] and not (forest["glades"].get("ways_in") or [0])[0]:
                raise stands.SettingsError(f"forests.json: {what} stand over the ways into the glades, and there are none")
            if how["round"] and how["round"] not in [one["id"] for one in forest["named"]]:
                raise stands.SettingsError(f"forests.json: {what} stand round {how['round']}, and there is no tree with that id")
            if how["stones"] and not how["over_ways"]:
                raise stands.SettingsError(f"forests.json: {what} have stones, but don't stand over a way")


def kinds_of(forest):
    round_them = [how["round"] for how in forest["magical"].values()]
    return {kind for how in forest["magical"].values() for kind in how["kinds"]} | {one["kind"] for one in forest["named"] if one["id"] in round_them}


def without(forest):
    """The [forest] as it is before these come."""
    return {**forest, "named": [one for one in forest["named"] if one["kind"] not in kinds_of(forest)]}


def make(forest, kinds, land, trees, kind, numbers, pieces, may_stand, by_water, there=()):
    """The [trees] of a [forest] with the magical ones among them, and (the kinds, the numbers) of what lies there, as fallen.lay() has them, with their stones; and those with a name, as rarities.make()
    has them, whose arguments these are. Those with a name that are [there] already stay what they are."""
    named = [one for one in forest["named"] if one["kind"] in kinds_of(forest)]
    making = _Making({**forest, "rare": forest["magical"], "named": named}, kinds, land, trees, kind, numbers, pieces, may_stand, by_water)
    for one in there:
        making.taken[np.hypot(trees.x - one["x"], trees.z - one["z"]) < 0.1] = True
    trees, named = making.all()
    of_stones, stones = making.stones()
    return trees, (np.concatenate([kind, of_stones]), np.concatenate([numbers, stones])), named


class _Making(rarities._Making):
    OWN = 455

    def __init__(self, forest, kinds, land, trees, kind, numbers, pieces, *others):
        super().__init__(forest, kinds, land, trees, kind, numbers, pieces, *others)
        self.what_lies, self.laid, self.places, self.with_name = pieces, [], None, []

    def _become(self, tree, name, size, turn=np.nan):
        super()._become(tree, name, size, turn)
        # It needs more ground than the tree that stood there.
        self.round.free[tree] = self.kinds[name]["free"] * size

    def _old(self, becomes, *others):
        which = super()._old(becomes, *others)
        return which[self.may_stand(self.trees.x[which], self.trees.z[which], np.full(len(which), FEET))]

    def _named(self, one):
        self.with_name.append(self._put_named(one))
        return self.with_name[-1]

    def _put_named(self, one):
        how = next(how for how in self.forest["rare"].values() if one["kind"] in how["kinds"] or one["id"] == how["round"])
        if not how["over_ways"]:
            return super()._named(one)
        chance = np.random.default_rng([self.forest["seed"], self.OWN, 77])
        near = sorted((np.hypot(x - one["at"][0], z - one["at"][1]), x, z, way) for x, z, way in self._over_ways(how))
        for away, x, z, way in near:
            if away > NAMED_WITHIN:
                break
            if self._gate_fits(x, z, way, one["size"]):
                self._put_gate(one["kind"], x, z, way, one["size"], how, chance)
                return {**{key: one[key] for key in ("id", "name", "why", "kind")}, "x": round(float(x), 2), "z": round(float(z), 2), "way": way}
        raise stands.SettingsError(f"forests.json: there is no way into a glade that has room for {one['id']} within {NAMED_WITHIN:.0f} m of {one['at']}")

    def _seen_from(self, one, trees):
        way = one.pop("way", None)
        if way is None:
            return super()._seen_from(one, trees)
        # On the way that goes through it, from the wood.
        return [round(float(one["x"] + 11.0 * np.cos(way)), 1), round(float(one["z"] + 11.0 * np.sin(way)), 1)]

    def _join(self, rare, chance):
        """Puts a group round the tree with a name that it goes with: one less than there are in others, for that one is of it."""
        named = next(one for one in self.with_name if one["id"] == rare["round"])
        x, z, own = named["x"], named["z"], self.kinds[named["kind"]]
        kinds, count = list(rare["kinds"]), rare["count"][1] - 1
        heads, mine = chance.random() * 2.0 * np.pi if rare["one_way"] else np.nan, [(x, z, own["crown"])]
        for attempt in range(400):
            away, turn = rare["within"] * np.sqrt(chance.random()), 2.0 * np.pi * chance.random()
            name, there = kinds[attempt % len(kinds)], (x + away * np.cos(turn), z + away * np.sin(turn))
            size = self._size(name, chance)
            if min(np.hypot(there[0] - a, there[1] - b) - 0.8 * (crown + self.kinds[name]["crown"]) for a, b, crown in mine) < 0.0:
                continue
            if self._has_room(np.array(there[:1]), np.array(there[1:]), self.kinds[name]["free"] * size)[0]:
                self.added.append((*there, self.names.index(name), size, heads))
                mine.append((*there, self.kinds[name]["crown"]))
                if len(mine) > count:
                    break
        if len(mine) < rare["count"][0]:
            raise stands.SettingsError(f"forests.json: there is no room for a group round {rare['round']}")
        self.found += [(kinds[0], a, b) for a, b, _ in mine]

    def _rare(self, rare, chance):
        if rare["round"]:
            self._join(rare, chance)
        if not rare["over_ways"]:
            super()._rare(rare, chance)
            return
        kinds, common = list(rare["kinds"]), np.array(list(rare["kinds"].values()), np.float64)
        x, z, way = np.array(self._over_ways(rare)).reshape(-1, 3).T
        if not len(x):
            return
        strength = self._strength(rare, x, z, chance)
        groups = [(there_x, there_z) for name, there_x, there_z in self.found if name in kinds]
        left, last = rare["groups"], -1
        for i in np.argsort(-strength, kind="stable"):
            if not left or not np.isfinite(strength[i]):
                break
            if groups and np.hypot(*(np.array(groups) - (x[i], z[i])).T).min() < rare["apart"]:
                continue
            order = [kind for kind in chance.permutation(len(kinds)) if kind != last or len(kinds) == 1]
            kind = order[int(np.searchsorted(np.cumsum(common[order]) / common[order].sum(), chance.random()))]
            size = self._size(kinds[kind], chance)
            if not self._gate_fits(x[i], z[i], way[i], size):
                continue
            self._put_gate(kinds[kind], x[i], z[i], way[i], size, rare, chance)
            groups.append((x[i], z[i]))
            left, last = left - 1, kind

    def _over_ways(self, how):
        """Places on the ways into the glades, and the way that each goes there: x, z, radians from east over south."""
        if self.places is None:
            self.places = []
            for glade in self.land.glades:
                # What people made, and where the spirits have left, has no old way.
                if forsaken.is_one(glade) or "grove" in glade:
                    continue
                chance = np.random.default_rng([glade["seed"], self.OWN])
                for turn in glades.ways_of(glade, self.forest["glades"]["ways_in"][0]):
                    out, side = np.array([np.cos(turn), np.sin(turn)]), np.array([-np.sin(turn), np.cos(turn)])
                    along = np.arange(0.3 * glade["size"], glades.furthest(glade) + 4.0, 0.5)
                    outside = glades.outside_of(glade, glade["x"] + along * out[0], glade["z"] + along * out[1])
                    edge = along[np.flatnonzero(outside > 0.0)[0]] if (outside > 0.0).any() else along[-1]
                    for _ in range(TRIES):
                        at = np.array([glade["x"], glade["z"]]) + out * (edge + chance.uniform(*how["over_ways"])) + side * chance.uniform(-2.2, 2.2)
                        self.places.append((*at, turn + chance.uniform(-0.3, 0.3)))
        return self.places

    def _gate_fits(self, x, z, way, size):
        """Whether both trunks of a gate have room there, and one can walk up to it and on."""
        ahead, side = np.array([np.cos(way), np.sin(way)]), np.array([-np.sin(way), np.cos(way)])
        at = np.array([x, z])
        feet = at + np.outer([-TRUNK * size, TRUNK * size], side)
        both, land = np.vstack([at[None], feet]), self.land
        if not (land.at(land.slope, both[:, 0], both[:, 1]) < 11.0).all() or not (land.at(land.outside_glade, both[:, 0], both[:, 1]) > 0.0).all():
            return False
        # The way itself is even too.
        steps = at + np.outer(np.arange(-WAY[1], WAY[1] + 0.1, 1.5), ahead)
        if not (land.at(land.slope, steps[:, 0], steps[:, 1]) < 15.0).all() or np.ptp(land.at(land.height, feet[:, 0], feet[:, 1])) > UNEVEN:
            return False
        if not self.may_stand(both[:, 0], both[:, 1], np.full(3, ROOM * size + 0.3)).all() or not self.clear(both[:, 0], both[:, 1], np.full(3, 2.5)).all():
            return False
        near = np.array(self.standing.query_ball_point(at, WAY[1] + 4.0), int)
        places, free = self.trees.places()[near].reshape(-1, 2), self.round.free[near]
        if self.added:
            others = np.array(self.added)
            places, free = np.vstack([places, others[:, :2]]), np.append(free, self.free[others[:, 2].astype(int)] * others[:, 3])
            large = np.append(self.crown[self.trees.kind[near]] > rarities.ROOF, np.zeros(len(others), bool))
        else:
            large = self.crown[self.trees.kind[near]] > rarities.ROOF
        if len(places):
            if (hollows._to_lines(places, steps[:1], steps[-1:])[:, 0] < WAY[0] + 0.45 * free).any():
                return False
            if (np.hypot(*(places[:, None] - feet).transpose(2, 0, 1)) < ROOM * size + free[:, None]).any() or (np.hypot(*(places[large] - at).T) < LIFTS).any():
                return False
        lying = self.round.lying.query_ball_point(at, WAY[1] + 2.0 + self.round.longest) if self.round.lying is not None else []
        if lying:
            start, end, wide, loose = (values[lying] for values in (self.round.start, self.round.end, self.round.wide, self.round.loose))
            for foot in feet:
                if (hollows._to_lines(foot[None], start, end)[0] < ROOM * size + wide).any():
                    return False
            solid = np.flatnonzero(~loose)
            if len(solid) and (hollows._to_lines(steps, start[solid], end[solid]) < WAY[0] + wide[solid]).any():
                return False
        return True

    def _put_gate(self, name, x, z, way, size, how, chance):
        # It is made to face along z.
        self.added.append((x, z, self.names.index(name), size, np.pi / 2.0 - way))
        self.found.append((name, x, z))
        if not how["stones"]:
            return
        stones, ahead, side = how["stones"], np.array([np.cos(way), np.sin(way)]), np.array([-np.sin(way), np.cos(way)])
        kinds, common = list(stones["kinds"]), np.cumsum(list(stones["kinds"].values()))
        for to, run in zip((1.0, -1.0), stones["run"]):
            for hand in (-1.0, 1.0):
                away = 1.9 * size + 0.4
                while away < run:
                    if chance.random() >= stones["gone"]:
                        at = np.array([x, z]) + ahead * to * (away + chance.uniform(-0.25, 0.25)) + side * hand * (chance.uniform(*stones["off"]))
                        self.laid.append((kinds[int(np.searchsorted(common / common[-1], chance.random()))], *at, chance.uniform(*stones["size"]), chance.uniform(0.0, 2.0 * np.pi), chance.uniform(0.95, 1.5), chance.uniform(0.72, 1.0), chance.uniform(0.35, 0.85)))
                    away += chance.uniform(*stones["step"])

    def stones(self):
        """(The kinds, the numbers) of the stones by the gates, as fallen.lay() has them."""
        names, found = list(self.what_lies), []
        pieces = [{"kind": name, "x": x, "z": z, "way": turn, "size": size, "circles": np.array([[x, z]]), "wide": np.array([self.what_lies[name]["wide"] * size]), "along": np.zeros(1), "high": high,
                   "light": light, "moss": moss, "stands": False, "even": self.what_lies[name]["even"]} for name, x, z, size, turn, high, light, moss in self.laid]
        if not pieces:
            return np.zeros(0, np.int64), np.zeros((0, fallen.NUMBERS))
        fallen._rest(pieces, self.land, {"fits": {}}, rarities.STEEPEST)
        everything = self.trees.places() if not self.added else np.vstack([self.trees.places(), np.array(self.added)[:, :2]])
        free = self.round.free if not self.added else np.append(self.round.free, 0.5 * self.free[np.array(self.added)[:, 2].astype(int)])
        standing = cKDTree(everything)
        for piece in pieces:
            at, wide = piece["circles"][0], piece["wide"][0]
            near = standing.query_ball_point(at, 5.0)
            lying = self.round.lying.query_ball_point(at, 2.0 + self.round.longest) if self.round.lying is not None else []
            if piece["at"] is None or not self.may_stand(at[:1], at[1:], np.array([wide]))[0] or (np.hypot(*(everything[near] - at).T) < 0.6 * free[near] + wide).any():
                continue
            if len(lying) and (hollows._to_lines(at[None], self.round.start[lying], self.round.end[lying])[0] < self.round.wide[lying] + wide).any():
                continue
            found.append((names.index(piece["kind"]), piece["at"]))
        return np.array([kind for kind, _ in found], np.int64), np.array([numbers for _, numbers in found], np.float64).reshape(-1, fallen.NUMBERS)

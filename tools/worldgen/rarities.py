"""The rare trees of a forest, and those with a name (#410; docs/design/world-building.md, "Rare trees"), for build_trees.py. It needs scipy.

They come last of all, when everything else stands and lies, and nothing of that moves for them. data/world/forests.json says of a forest, under "rare", which there
are, in how many groups, and where they belong: near lines and places on the map, in which parts, and by which causes. There are two ways to come into a wood:

- a kind with "becomes" takes the place of old trees that stood there: those trees are of its kind now;
- any other is added where there is room for it, as much in the light as there is.

Not in a glade, nor where the way into a hollow tree would be closed. What grows at the foot of a rare tree ("with") comes with it.

Those with a name, under "named", are each put at a place by hand: there, or as near to it as one can stand. In a wood each takes the place of an old tree near by, but
where it says "here" none is looked for, as in a glade. Everything follows from the places and the seed.
"""


import numpy as np
from scipy.spatial import cKDTree

import causes
import hollows
import stands

STEEPEST = 24.0  # degrees
RARE = {"kinds": None, "groups": None, "apart": None, "count": [1, 1], "within": 0.0, "near": [], "parts": {}, "likes": {}, "beside": {}, "becomes": [], "with": {}, "steepest": STEEPEST, "one_way": False, "whole": False}
NEAR = {"line": None, "within": None}
WITH = {"kind": None, "count": None, "within": None}
NAMED = {"id": None, "name": None, "why": None, "kind": None, "at": None, "size": 1.0, "here": False}
# What one that is added can go by, beside the causes: how light it is there, how near to the edge of the wood or of a glade.
OF_PLACE = ("edge", "light", "by_glade", "by_water")
BY_WATER = 14.0  # metres from a brook or a river up to which a place is by the water
PITCH = 5.0  # metres from place to place that is looked at for those that are added
BEARS = 0.3  # how much of the ground there has to bear trees at least
ROOF = 3.5  # metres: a crown that reaches as far makes it dark below
GLADE_RIM = 9.0  # metres from a glade up to which a place is by it
BY_THING = 9.0  # and from a piece that it goes "beside"
NEARER = 1.6  # how much better a place is right on a line than at the end of its reach
SEEN_FROM = (15.0, 22.0)  # metres from one with a name to where the walk's list of places (world_walk.gd) has one stand
MOVES = 30.0  # metres that one with a name can stand from where it was put


def known(what, found, there):
    if set(found) - set(there):
        raise stands.SettingsError(f"forests.json: {what} has an unknown {', '.join(sorted(set(found) - set(there)))}")


def check(settings, filled, under="rare", keys=RARE):
    """Fills in what the forests in the [settings] say [under] that key of rare trees, whose settings are those [keys], and of those with a name, and says what is wrong with it."""
    for forest_name, forest in settings["forests"].items():
        for name, rare in forest[under].items():
            what = f"the {under} {name} of {forest_name}"
            rare = forest[under][name] = filled(what, rare, keys)
            known(what, [*rare["kinds"], *rare["becomes"]], settings["kinds"])
            known(what, rare["parts"], forest["parts"])
            known(what, rare["likes"], [*causes.NAMES, *OF_PLACE])
            for i, near in enumerate(rare["near"]):
                rare["near"][i] = filled(f"a place of {what}", near, NEAR)
            if rare["whole"] and rare["becomes"]:
                raise stands.SettingsError(f"forests.json: {what} can't be whole groups and become another tree")
            if rare["with"]:
                rare["with"] = filled(f"what is with {what}", rare["with"], WITH)
                known(what, [rare["with"]["kind"]], settings["kinds"])
        for i, named in enumerate(forest["named"]):
            named = forest["named"][i] = filled(f"a tree with a name of {forest_name}", named, NAMED)
            known(f"the tree {named['id']}", [named["kind"]], settings["kinds"])


def make(forest, kinds, land, trees, kind, numbers, pieces, may_stand):
    """The [trees] of a [forest] of the settings with the rare ones and those with a name among them, and of each of the latter its "id", "name", "why" and "kind", where it
    stands, x and z, and "from" where one sees it well. Of what lies there [kind] and [numbers] are as fallen.lay() has them, of the kinds [pieces] of its settings; [may_stand](x, z, free) says where a tree can."""
    if not forest["rare"] and not forest["named"]:
        return trees, []
    return _Making(forest, kinds, land, trees, kind, numbers, pieces, may_stand).all()


class _Making:
    OWN = 410  # Its chances are of its own.

    def __init__(self, forest, kinds, land, trees, kind, numbers, pieces, may_stand, by_water=None):
        import fallen
        self.by_water = by_water
        self.forest, self.kinds, self.names, self.land, self.may_stand = forest, kinds, list(kinds), land, may_stand
        self.free, self.crown = (np.array([kinds[name][key] for name in self.names], np.float64) for key in ("free", "crown"))
        self.trees = trees
        # Of the kinds that are here: one of another forest changes nothing.
        self.widest = self.free[np.unique(trees.kind)].max(initial=0.0)
        self.clear = hollows.clear_of(trees, kinds)
        self.round = hollows._Round(trees, self.free[trees.kind] * trees.size, fallen.lines(kind, numbers, pieces))
        self.standing = cKDTree(trees.places())
        self.is_hollow = np.isin(trees.kind, [self.names.index(name) for name in hollows.of_species(self.names)])
        self.pieces = {name: numbers[kind == i][:, [0, 2]] for i, name in enumerate(pieces)}
        self.taken = np.zeros(len(trees), bool)
        self.added = []  # Of each its x, z, kind, size and how it is turned.
        self.found = []  # Where one of each rare kind stands, for the next to stay away from.

    def all(self):
        named = [self._named(one) for one in self.forest["named"]]
        for number, rare in enumerate(self.forest["rare"].values()):
            self._rare(rare, np.random.default_rng([self.forest["seed"], self.OWN, number]))
        x, z, kind, size, turn = np.array(self.added, np.float64).reshape(-1, 5).T
        trees = self.trees.and_also(stands.Trees(x, z, kind.astype(self.trees.kind.dtype), size, turn))
        for one in named:
            one["from"] = self._seen_from(one, trees)
        return trees, named

    def _seen_from(self, one, trees):
        """Where to stand to see that one with a name whole: from where the least is in the way."""
        x, z = one["x"], one["z"]
        near = np.flatnonzero((np.hypot(trees.x - x, trees.z - z) < SEEN_FROM[1] + 6.0) & (np.hypot(trees.x - x, trees.z - z) > 0.1) & (self.crown[trees.kind] > 0.7))
        places, best = trees.places()[near], None
        for turn in np.arange(24) * np.pi / 12.0:
            for away in np.linspace(*SEEN_FROM, 4):
                at = np.array([x + away * np.cos(turn), z + away * np.sin(turn)])
                room = hollows._to_lines(places, at[None], np.array([[x, z]])).min() if len(near) else 9.0
                lying = self.round.lying.query_ball_point(at, 2.0 + self.round.longest) if self.round.lying is not None else []
                blocked = not self.may_stand(at[:1], at[1:], np.array([0.5]))[0] or (len(lying) and (hollows._to_lines(at[None], self.round.start[lying], self.round.end[lying])[0] < self.round.wide[lying] + 0.6).any())
                if not blocked and (best is None or room > best[0] + 0.05):
                    best = (room, at)
        return [round(float(v), 1) for v in (best[1] if best else (x, z + SEEN_FROM[0]))]

    def _size(self, name, chance):
        least, most = self.kinds[name]["size"]
        return least + (most - least) * chance.random()

    def _old(self, becomes, steepest=STEEPEST):
        """Those of the trees that can become another."""
        trees, land = self.trees, self.land
        can = np.isin(trees.kind, [self.names.index(name) for name in becomes]) & ~self.taken & ~self.is_hollow
        return np.flatnonzero(can & (land.at(land.slope, trees.x, trees.z) < steepest) & (land.at(land.outside_glade, trees.x, trees.z) > 1.0))

    def _has_room(self, x, z, free):
        """Which places have so many metres [free] of all that stands and lies there, and of what was added."""
        places = np.column_stack([x, z])
        good = self.may_stand(x, z, np.full(len(x), free)) & self.clear(x, z, np.full(len(x), free))
        if len(self.trees):
            near = self.standing.sparse_distance_matrix(cKDTree(places), free + self.round.free.max(), output_type="ndarray")
            good[near["j"][near["v"] < free + self.round.free[near["i"]]]] = False
        if self.added:
            others = np.array(self.added)
            away = np.hypot(places[:, None, 0] - others[:, 0], places[:, None, 1] - others[:, 1]) if len(places) * len(others) < 2e7 else cKDTree(others[:, :2]).query(places)[0][:, None]
            good &= (away > free + self.widest).all(axis=1)
        for i in np.flatnonzero(good):
            lying = self.round.lying.query_ball_point(places[i], free + 5.0 + self.round.longest) if self.round.lying is not None else []
            if lying:
                away = hollows._to_lines(places[i][None], self.round.start[lying], self.round.end[lying])[0]
                good[i] = not (away < free + self.round.wide[lying]).any()
        return good

    def _become(self, tree, name, size, turn=np.nan):
        if not np.isnan(turn):
            self.trees.turn[tree] = turn
        self.trees.kind[tree], self.trees.size[tree], self.taken[tree] = self.names.index(name), size, True

    def _named(self, one):
        """Puts one with a name where it is to stand."""
        x, z = one["at"]
        needs = self.kinds[one["kind"]]["free"] * one["size"]
        old = self._old([name for name in self.names if self.kinds[name]["crown"] >= ROOF]) if not one["here"] else np.zeros(0, int)
        away = np.hypot(self.trees.x[old] - x, self.trees.z[old] - z)
        for i in np.argsort(away):
            if away[i] > MOVES:
                break
            if self.round.has_room(old[i], needs):
                self._become(old[i], one["kind"], one["size"])
                x, z = self.trees.x[old[i]], self.trees.z[old[i]]
                break
        else:
            i = None
        if i is None or not len(old) or away[i] > MOVES:
            off = np.concatenate([[0.0], np.repeat(np.arange(1.0, MOVES), 12)])
            turn = np.arange(len(off)) * 2.399963
            there_x, there_z = x + off * np.cos(turn), z + off * np.sin(turn)
            good = np.flatnonzero(self._has_room(there_x, there_z, needs))
            if not len(good):
                raise stands.SettingsError(f"forests.json: there is no room for the tree {one['id']} within {MOVES:.0f} m of {one['at']}")
            x, z = there_x[good[0]], there_z[good[0]]
            self.added.append((x, z, self.names.index(one["kind"]), one["size"], np.nan))
        self.found.append((one["kind"], x, z))
        return {**{key: one[key] for key in ("id", "name", "why", "kind")}, "x": round(float(x), 2), "z": round(float(z), 2)}

    def _strength(self, rare, x, z, chance):
        """How good each place is for a group; -inf where it can't be."""
        land = self.land
        strength = -np.log(-np.log(np.clip(chance.random(len(x)), 1e-9, 1.0 - 1e-9)))
        if rare["near"]:
            nearest = np.full(len(x), np.inf)
            for near in rare["near"]:
                line = np.array(near["line"], np.float64).reshape(-1, 2)
                start, end = (line, line) if len(line) == 1 else (line[:-1], line[1:])
                nearest = np.minimum(nearest, hollows._to_lines(np.column_stack([x, z]), start, end).min(axis=1) / near["within"])
            strength += np.where(nearest < 1.0, NEARER * (1.0 - nearest), -np.inf)
        if rare["parts"]:
            common = np.zeros(len(self.forest["parts"]) + 1)
            for name, much in rare["parts"].items():
                common[list(self.forest["parts"]).index(name) + 1] = much
            with np.errstate(divide="ignore"):
                strength += np.log(common)[land.part(x, z)]
        for cause, much in rare["likes"].items():
            strength += much * self._cause(cause, x, z)
        for piece, much in rare["beside"].items():
            if len(self.pieces.get(piece, ())):
                strength += much * (cKDTree(self.pieces[piece]).query(np.column_stack([x, z]))[0] < BY_THING)
        return strength

    def _cause(self, name, x, z):
        if name == "by_glade":
            outside = self.land.at(self.land.outside_glade, x, z)
            return np.clip(1.5 - outside / GLADE_RIM, 0.0, 1.0)
        if name == "by_water":
            return np.clip(1.0 - self.by_water(x, z, BY_WATER) / BY_WATER, 0.0, 1.0) if self.by_water else np.zeros(len(x))
        if name == "light":
            roof = self.crown[self.trees.kind] * self.trees.size
            high = roof >= ROOF
            if not high.any():
                return np.ones(len(x))
            away, nearest = cKDTree(self.trees.places()[high]).query(np.column_stack([x, z]), k=min(4, int(high.sum())))
            under = (away.reshape(len(x), -1) / roof[high][nearest].reshape(len(x), -1)).min(axis=1)
            return np.clip((under - 0.5) / 0.7, 0.0, 1.0)
        return self.land.at(self.land.causes[name], x, z)

    def _rare(self, rare, chance):
        kinds, common = list(rare["kinds"]), np.array(list(rare["kinds"].values()), np.float64)
        needs = max(self.kinds[name]["free"] * self.kinds[name]["size"][1] for name in kinds)
        land = self.land
        if rare["becomes"]:
            which = self._old(rare["becomes"], rare["steepest"])
            x, z = self.trees.x[which], self.trees.z[which]
        else:
            steps = np.arange(0.0, (land.grid.count - 1) * land.grid.pixel, PITCH)
            x, z = (values.ravel() for values in np.meshgrid(land.grid.x0 + steps, land.grid.z0 + steps))
            x, z = x + PITCH * chance.random(len(x)), z + PITCH * chance.random(len(z))
            good = (land.at(land.bears, x, z) > BEARS) & (land.at(land.slope, x, z) < rare["steepest"]) & (land.at(land.outside_glade, x, z) > 1.0) & ~land.in_way(x, z)
            x, z, which = x[good], z[good], None
        strength = self._strength(rare, x, z, chance)
        can = np.flatnonzero(np.isfinite(strength))
        x, z, strength = x[can], z[can], strength[can]
        which = which[can] if which is not None else None
        if not len(x):
            return
        around = cKDTree(np.column_stack([x, z]))
        groups = [(there_x, there_z) for name, there_x, there_z in self.found if name in kinds]
        left, last = rare["groups"], -1
        for i in np.argsort(-strength):
            if not left:
                break
            if groups and np.hypot(*(np.array(groups) - (x[i], z[i])).T).min() < rare["apart"]:
                continue
            count = int(chance.integers(rare["count"][0], rare["count"][1] + 1))
            near = np.array([i] if count == 1 else around.query_ball_point((x[i], z[i]), rare["within"]))
            near = near[np.argsort(np.hypot(x[near] - x[i], z[near] - z[i]))]
            mine = []
            # Those of a group that go one way do so about.
            heads = chance.random() * 2.0 * np.pi if rare["one_way"] else np.nan
            for one in near:
                if len(mine) == count:
                    break
                # Not the same shape twice in a row.
                order = [kind for kind in chance.permutation(len(kinds)) if kind != last or len(kinds) == 1]
                kind = order[int(np.searchsorted(np.cumsum(common[order]) / common[order].sum(), chance.random()))]
                size = self._size(kinds[kind], chance)
                if which is not None:
                    if self.taken[which[one]] or not self.round.has_room(which[one], needs):
                        if not mine:
                            break
                        continue
                    self._become(which[one], kinds[kind], size, heads + (chance.uniform(-0.25, 0.25) if rare["one_way"] else 0.0))
                else:
                    if mine and min(np.hypot(x[one] - a, z[one] - b) for a, b in mine) < 0.8 * 2.0 * self.kinds[kinds[kind]]["crown"]:
                        continue
                    if not self._has_room(x[one:one + 1], z[one:one + 1], self.kinds[kinds[kind]]["free"] * size)[0]:
                        if not mine:
                            break
                        continue
                    self.added.append((x[one], z[one], self.names.index(kinds[kind]), size, heads))
                last = kind
                mine.append((x[one], z[one]))
            if rare["whole"] and len(mine) < rare["count"][0]:
                # Too few of them are no group.
                del self.added[len(self.added) - len(mine):]
                mine = []
            if mine:
                groups.append((x[i], z[i]))
                self.found += [(kinds[0], *place) for place in mine]
                left -= 1
                if rare["with"]:
                    self._with(rare["with"], mine, chance)
        if rare["with"]:
            self._with(rare["with"], [(there_x, there_z) for name, there_x, there_z in self.found[:len(self.forest["named"])] if name in kinds], chance)

    def _with(self, how, places, chance):
        """Puts what grows at the foot of a rare tree round each of the [places]."""
        kind = self.names.index(how["kind"])
        for x, z in places:
            count = int(chance.integers(how["count"][0], how["count"][1] + 1))
            away, turn = how["within"][0] + (how["within"][1] - how["within"][0]) * chance.random(4 * count) ** 1.5, 2.0 * np.pi * chance.random(4 * count)
            there_x, there_z = x + away * np.cos(turn), z + away * np.sin(turn)
            good = self.may_stand(there_x, there_z, np.full(4 * count, self.free[kind]))
            near = self.standing.sparse_distance_matrix(cKDTree(np.column_stack([there_x, there_z])), 3.0, output_type="ndarray")
            good[near["j"][near["v"] < np.maximum(0.45 * self.round.free[near["i"]], 0.8)]] = False
            put = []
            for i in np.flatnonzero(good):
                if len(put) == count:
                    break
                lying = self.round.lying.query_ball_point((there_x[i], there_z[i]), 1.0 + self.round.longest + 4.0) if self.round.lying is not None else []
                if lying and (hollows._to_lines(np.array([[there_x[i], there_z[i]]]), self.round.start[lying], self.round.end[lying])[0] < self.round.wide[lying] + 0.25).any():
                    continue
                if put and min(np.hypot(there_x[i] - a, there_z[i] - b) for a, b in put) < 2.0 * self.crown[kind]:
                    continue
                put.append((there_x[i], there_z[i]))
                self.added.append((there_x[i], there_z[i], kind, self._size(how["kind"], chance), np.nan))
